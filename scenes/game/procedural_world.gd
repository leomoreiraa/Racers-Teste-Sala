extends Node3D

# ==============================================================================
# MUNDO PROCEDURAL DE DRIFT (ESTRADA INFINITA + TERRENO + VEGETAÇÃO TOON)
# Gera trechos contínuos de estrada sinuosa com curvas de drift, zebras,
# colinas laterais, árvores estilizadas com Toon Shader, rochas e postes neon.
# ==============================================================================

@onready var car: RigidBody3D = $DriftCar
@onready var camera: Camera3D = $Camera3D
@onready var skid_mesh_instance: MeshInstance3D = $SkidMarks
@onready var tacho_hud: Control = $HUD/Margin/BottomRow/TachometerHUD
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var moon_light: DirectionalLight3D = $MoonLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var chunks_root: Node3D = $RoadChunks

@export var day_duration_seconds: float = 1800.0
@export var time_of_day: float = 16.8

# Parâmetros da Geração Procedural de Estrada e Vegetação
const STEPS_PER_CHUNK: int = 20
const STEP_LENGTH: float = 4.0 # 80m por chunk
const ROAD_HALF_WIDTH: float = 7.5 # 15m de largura total de asfalto para drift amplo
const CURB_WIDTH: float = 1.1
const TERRAIN_WIDTH: float = 65.0
const CHUNKS_AHEAD: int = 6
const CHUNKS_BEHIND: int = 2

var active_chunks: Dictionary = {} # chunk_idx -> Node3D
var current_player_chunk: int = 0

# Materiais compartilhados para otimização (0 alocação duplicada por chunk)
var mat_road: StandardMaterial3D
var mat_curb: StandardMaterial3D
var mat_lane_line: StandardMaterial3D
var mat_terrain: ShaderMaterial
var mat_trunk: ShaderMaterial
var mat_foliage_1: ShaderMaterial
var mat_foliage_2: ShaderMaterial
var mat_rock: ShaderMaterial
var mat_neon_post: StandardMaterial3D

# Meshes compartilhadas para árvores, rochas e postes (Instanciadas super rápido)
var mesh_trunk: CylinderMesh
var mesh_crown_cone: CylinderMesh
var mesh_crown_sphere: SphereMesh
var mesh_rock: SphereMesh
var mesh_post: BoxMesh
var mesh_post_lamp: BoxMesh

# Estado da Juicy Drift Camera
var camera_mode: int = 0
var cam_look_dir: Vector3 = Vector3.FORWARD
var cam_focus_pos: Vector3 = Vector3.ZERO
var cam_current_fov: float = 68.0
var cam_current_roll: float = 0.0
var cam_dist_spring: float = 0.0
var cam_dist_vel: float = 0.0
var cam_side_swing: float = 0.0
var cam_pitch_kick: float = 0.0
var gear_kick_impulse: float = 0.0
var prev_gear: int = 1
var prev_forward_speed: float = 0.0
var shake_clock: float = 0.0
var fender_side_smooth: float = 1.0

# Marcas de Pneu
var imm_mesh: ImmediateMesh
var skid_segments: Array[Dictionary] = []
const MAX_SKID_SEGMENTS: int = 500
var prev_rl_pos: Vector3 = Vector3.ZERO
var prev_rr_pos: Vector3 = Vector3.ZERO
var had_prev_rl: bool = false
var had_prev_rr: bool = false

func _ready() -> void:
	_init_procedural_materials_and_meshes()
	_setup_skid_marks()
	_update_chunks(0, true)
	
	if car:
		var start_pt: Dictionary = _sample_road_transform(4.0)
		car.global_transform = Transform3D(start_pt["basis"], start_pt["pos"] + Vector3(0.0, 0.22, 0.0))
		car.spawn_transform = car.global_transform
		cam_look_dir = -car.global_transform.basis.z
		cam_focus_pos = car.global_position
		prev_gear = car.current_gear
		var audio_ctrl_script = load("res://scripts/car_audio_controller.gd")
		if audio_ctrl_script:
			var audio_ctrl = audio_ctrl_script.new()
			add_child(audio_ctrl)
			audio_ctrl.setup(car)
			
	_update_day_night_cycle(0.0)

func _init_procedural_materials_and_meshes() -> void:
	var toon_shader: Shader = load("res://shaders/toon_car.gdshader")
	var outline_shader: Shader = load("res://shaders/toon_outline.gdshader")
	
	var outline_mat := ShaderMaterial.new()
	outline_mat.shader = outline_shader
	outline_mat.set_shader_parameter("outline_color", Color(0.02, 0.01, 0.04, 1.0))
	outline_mat.set_shader_parameter("outline_width", 0.035)
	
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0, 0, 0, 1)])
	var pat_tex := GradientTexture2D.new()
	pat_tex.gradient = grad
	pat_tex.width = 64
	pat_tex.height = 64
	pat_tex.fill = GradientTexture2D.FILL_RADIAL
	pat_tex.fill_from = Vector2(0.5, 0.5)
	pat_tex.fill_to = Vector2(0.95, 0.05)
	
	# Asfalto da Estrada
	mat_road = StandardMaterial3D.new()
	mat_road.albedo_color = Color(0.09, 0.07, 0.14, 1.0)
	mat_road.roughness = 0.85
	mat_road.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat_road.specular_mode = BaseMaterial3D.SPECULAR_TOON
	mat_road.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	# Zebras laterais da pista (Rosa Neon / Ciano)
	mat_curb = StandardMaterial3D.new()
	mat_curb.albedo_color = Color(0.95, 0.16, 0.62, 1.0)
	mat_curb.emission_enabled = true
	mat_curb.emission = Color(0.95, 0.16, 0.62, 1.0)
	mat_curb.emission_energy_multiplier = 0.65
	mat_curb.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat_curb.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	# Faixa central da pista (Ciano Neon)
	mat_lane_line = StandardMaterial3D.new()
	mat_lane_line.albedo_color = Color(0.0, 0.95, 1.0, 1.0)
	mat_lane_line.emission_enabled = true
	mat_lane_line.emission = Color(0.0, 0.95, 1.0, 1.0)
	mat_lane_line.emission_energy_multiplier = 1.2
	mat_lane_line.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	# Terreno / Grama Estilizada com Ultimate Toon Shader
	mat_terrain = _build_toon_mat(toon_shader, null, pat_tex, Color(0.16, 0.34, 0.38, 1.0), Color(0.08, 0.05, 0.22, 1.0), Color(0.0, 0.9, 0.85, 1.0))
	mat_trunk = _build_toon_mat(toon_shader, outline_mat, pat_tex, Color(0.32, 0.18, 0.26, 1.0), Color(0.12, 0.04, 0.16, 1.0), Color(0.9, 0.5, 0.8, 1.0))
	mat_foliage_1 = _build_toon_mat(toon_shader, outline_mat, pat_tex, Color(0.12, 0.72, 0.68, 1.0), Color(0.18, 0.06, 0.38, 1.0), Color(0.0, 1.0, 0.95, 1.0))
	mat_foliage_2 = _build_toon_mat(toon_shader, outline_mat, pat_tex, Color(0.88, 0.24, 0.68, 1.0), Color(0.24, 0.04, 0.42, 1.0), Color(1.0, 0.65, 0.95, 1.0))
	mat_rock = _build_toon_mat(toon_shader, outline_mat, pat_tex, Color(0.28, 0.24, 0.42, 1.0), Color(0.10, 0.04, 0.22, 1.0), Color(0.6, 0.8, 1.0, 1.0))
	
	mat_neon_post = StandardMaterial3D.new()
	mat_neon_post.albedo_color = Color(0.0, 0.95, 1.0, 1.0)
	mat_neon_post.emission_enabled = true
	mat_neon_post.emission = Color(0.0, 0.95, 1.0, 1.0)
	mat_neon_post.emission_energy_multiplier = 2.2
	
	mesh_trunk = CylinderMesh.new()
	mesh_trunk.top_radius = 0.22
	mesh_trunk.bottom_radius = 0.38
	mesh_trunk.height = 3.2
	mesh_trunk.radial_segments = 8
	mesh_trunk.material = mat_trunk
	
	mesh_crown_cone = CylinderMesh.new()
	mesh_crown_cone.top_radius = 0.05
	mesh_crown_cone.bottom_radius = 2.1
	mesh_crown_cone.height = 4.2
	mesh_crown_cone.radial_segments = 10
	mesh_crown_cone.material = mat_foliage_1
	
	mesh_crown_sphere = SphereMesh.new()
	mesh_crown_sphere.radius = 1.85
	mesh_crown_sphere.height = 3.2
	mesh_crown_sphere.radial_segments = 12
	mesh_crown_sphere.rings = 6
	mesh_crown_sphere.material = mat_foliage_2
	
	mesh_rock = SphereMesh.new()
	mesh_rock.radius = 1.2
	mesh_rock.height = 1.8
	mesh_rock.radial_segments = 7
	mesh_rock.rings = 4
	mesh_rock.material = mat_rock
	
	mesh_post = BoxMesh.new()
	mesh_post.size = Vector3(0.18, 4.5, 0.18)
	mesh_post.material = mat_trunk
	
	mesh_post_lamp = BoxMesh.new()
	mesh_post_lamp.size = Vector3(1.1, 0.22, 0.35)
	mesh_post_lamp.material = mat_neon_post

func _build_toon_mat(shader: Shader, outline: ShaderMaterial, pat_tex: Texture2D, albedo: Color, shadow: Color, rim: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.next_pass = outline
	m.set_shader_parameter("albedo_color", albedo)
	m.set_shader_parameter("use_stepped", true)
	m.set_shader_parameter("steps", 3.0)
	m.set_shader_parameter("step_smoothness", 0.08)
	m.set_shader_parameter("shadow_tint", shadow)
	m.set_shader_parameter("shadow_tint_amount", 0.78)
	m.set_shader_parameter("specular", 0.35)
	m.set_shader_parameter("use_rim", true)
	m.set_shader_parameter("rim_color", rim)
	m.set_shader_parameter("rim_amount", 2.4)
	m.set_shader_parameter("rim_smoothness", 0.14)
	m.set_shader_parameter("rim_mask_shadow", 0.85)
	m.set_shader_parameter("rim_blend", 0.65)
	m.set_shader_parameter("use_pattern", false)
	m.set_shader_parameter("pattern_texture", pat_tex)
	m.set_shader_parameter("pattern_uv_mode", 2)
	m.set_shader_parameter("pattern_tiling", 7.0)
	m.set_shader_parameter("pattern_amount", 0.45)
	m.set_shader_parameter("pattern_smoothness", 0.05)
	m.set_shader_parameter("pattern_blend", 0.72)
	return m

# ==============================================================================
# CURVA MATEMÁTICA CONTÍNUA DA ESTRADA DE DRIFT
# ==============================================================================
func _get_road_center_point(step_index: int) -> Vector3:
	var s: float = float(step_index) * STEP_LENGTH
	# Curvas S sinuosas estilo Touge para encaixar drifts longos e transições
	var x: float = (
		sin(s * 0.011) * 42.0
		+ cos(s * 0.024) * 18.0
		+ sin(s * 0.0045) * 75.0
		- cos(0.0) * 18.0
	)
	var y: float = (
		sin(s * 0.008) * 3.8
		+ cos(s * 0.019) * 1.6
		- cos(0.0) * 1.6
	)
	var z: float = -s
	return Vector3(x, y, z)

func _sample_road_transform(step_f: float) -> Dictionary:
	var idx0: int = int(floor(step_f))
	var p0: Vector3 = _get_road_center_point(idx0)
	var p1: Vector3 = _get_road_center_point(idx0 + 1)
	var fwd: Vector3 = (p1 - p0).normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var up: Vector3 = right.cross(fwd).normalized()
	var b := Basis(right, up, -fwd)
	return {"pos": p0, "basis": b, "fwd": fwd, "right": right, "up": up}

func _update_chunks(center_chunk: int, force: bool = false) -> void:
	if not force and center_chunk == current_player_chunk:
		return
	current_player_chunk = center_chunk
	
	var min_c: int = center_chunk - CHUNKS_BEHIND
	var max_c: int = center_chunk + CHUNKS_AHEAD
	
	# Remove chunks antigos que ficaram muito para trás
	var to_remove: Array[int] = []
	for c_idx in active_chunks.keys():
		if c_idx < min_c or c_idx > max_c:
			to_remove.append(c_idx)
	for c_idx in to_remove:
		var old_node: Node3D = active_chunks[c_idx]
		if is_instance_valid(old_node):
			old_node.queue_free()
		active_chunks.erase(c_idx)
		
	# Gera novos chunks à frente
	for c_idx in range(min_c, max_c + 1):
		if not active_chunks.has(c_idx):
			active_chunks[c_idx] = _generate_single_chunk(c_idx)

func _generate_single_chunk(chunk_idx: int) -> Node3D:
	var chunk_node := Node3D.new()
	chunk_node.name = "Chunk_" + str(chunk_idx)
	chunks_root.add_child(chunk_node)
	
	var start_step: int = chunk_idx * STEPS_PER_CHUNK
	
	var st_road := SurfaceTool.new()
	st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var st_curb := SurfaceTool.new()
	st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var st_line := SurfaceTool.new()
	st_line.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var st_terrain := SurfaceTool.new()
	st_terrain.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var col_faces := PackedVector3Array()
	
	for i in range(STEPS_PER_CHUNK):
		var s0: int = start_step + i
		var s1: int = s0 + 1
		
		var p0: Vector3 = _get_road_center_point(s0)
		var p1: Vector3 = _get_road_center_point(s1)
		var p2: Vector3 = _get_road_center_point(s1 + 1)
		var p_prev: Vector3 = _get_road_center_point(s0 - 1)
		
		var fwd0: Vector3 = (p1 - p_prev).normalized()
		var fwd1: Vector3 = (p2 - p0).normalized()
		
		var right0: Vector3 = fwd0.cross(Vector3.UP).normalized()
		var right1: Vector3 = fwd1.cross(Vector3.UP).normalized()
		
		# Pontos da seção transversal 0 e 1
		var r0_l: Vector3 = p0 - right0 * ROAD_HALF_WIDTH
		var r0_r: Vector3 = p0 + right0 * ROAD_HALF_WIDTH
		var r1_l: Vector3 = p1 - right1 * ROAD_HALF_WIDTH
		var r1_r: Vector3 = p1 + right1 * ROAD_HALF_WIDTH
		
		# 1. Asfalto da Estrada
		_add_quad_with_col(st_road, col_faces, r0_l, r0_r, r1_r, r1_l, Vector3.UP)
		
		# 2. Faixa central tracejada neon
		if (s0 % 2) == 0:
			var l0_l: Vector3 = p0 - right0 * 0.18 + Vector3(0, 0.02, 0)
			var l0_r: Vector3 = p0 + right0 * 0.18 + Vector3(0, 0.02, 0)
			var l1_l: Vector3 = p1 - right1 * 0.18 + Vector3(0, 0.02, 0)
			var l1_r: Vector3 = p1 + right1 * 0.18 + Vector3(0, 0.02, 0)
			_add_quad_visual(st_line, l0_l, l0_r, l1_r, l1_l, Vector3.UP)
			
		# 3. Zebras Laterais (Curbs)
		var c0_ll: Vector3 = r0_l - right0 * CURB_WIDTH + Vector3(0, 0.06, 0)
		var c1_ll: Vector3 = r1_l - right1 * CURB_WIDTH + Vector3(0, 0.06, 0)
		var c0_rr: Vector3 = r0_r + right0 * CURB_WIDTH + Vector3(0, 0.06, 0)
		var c1_rr: Vector3 = r1_r + right1 * CURB_WIDTH + Vector3(0, 0.06, 0)
		
		_add_quad_with_col(st_curb, col_faces, c0_ll, r0_l, r1_l, c1_ll, Vector3.UP)
		_add_quad_with_col(st_curb, col_faces, r0_r, c0_rr, c1_rr, r1_r, Vector3.UP)
		
		# 4. Terreno e Colinas nas laterais da estrada
		var h_left_0: float = sin(float(s0) * 0.25) * 2.5 + 1.8
		var h_left_1: float = sin(float(s1) * 0.25) * 2.5 + 1.8
		var h_right_0: float = cos(float(s0) * 0.22) * 2.5 + 1.8
		var h_right_1: float = cos(float(s1) * 0.22) * 2.5 + 1.8
		
		var t0_l_mid: Vector3 = c0_ll - right0 * 14.0 + Vector3(0, -0.35, 0)
		var t1_l_mid: Vector3 = c1_ll - right1 * 14.0 + Vector3(0, -0.35, 0)
		var t0_l_far: Vector3 = c0_ll - right0 * TERRAIN_WIDTH + Vector3(0, h_left_0, 0)
		var t1_l_far: Vector3 = c1_ll - right1 * TERRAIN_WIDTH + Vector3(0, h_left_1, 0)
		
		var t0_r_mid: Vector3 = c0_rr + right0 * 14.0 + Vector3(0, -0.35, 0)
		var t1_r_mid: Vector3 = c1_rr + right1 * 14.0 + Vector3(0, -0.35, 0)
		var t0_r_far: Vector3 = c0_rr + right0 * TERRAIN_WIDTH + Vector3(0, h_right_0, 0)
		var t1_r_far: Vector3 = c1_rr + right1 * TERRAIN_WIDTH + Vector3(0, h_right_1, 0)
		
		_add_quad_with_col(st_terrain, col_faces, t0_l_mid, c0_ll, c1_ll, t1_l_mid, Vector3.UP)
		_add_quad_with_col(st_terrain, col_faces, t0_l_far, t0_l_mid, t1_l_mid, t1_l_far, Vector3.UP)
		_add_quad_with_col(st_terrain, col_faces, c0_rr, t0_r_mid, t1_r_mid, c1_rr, Vector3.UP)
		_add_quad_with_col(st_terrain, col_faces, t0_r_mid, t0_r_far, t1_r_far, t1_r_mid, Vector3.UP)
		
		# 5. Vegetação Procedural (Árvores Toon, Rochas e Postes Neon nas margens)
		_spawn_scenery_at_step(chunk_node, s0, p0, right0, fwd0)
		
	var mi_road := MeshInstance3D.new()
	mi_road.mesh = st_road.commit()
	mi_road.material_override = mat_road
	chunk_node.add_child(mi_road)
	
	var mi_curb := MeshInstance3D.new()
	mi_curb.mesh = st_curb.commit()
	mi_curb.material_override = mat_curb
	chunk_node.add_child(mi_curb)
	
	var mi_line := MeshInstance3D.new()
	mi_line.mesh = st_line.commit()
	mi_line.material_override = mat_lane_line
	chunk_node.add_child(mi_line)
	
	var mi_terrain := MeshInstance3D.new()
	mi_terrain.mesh = st_terrain.commit()
	mi_terrain.material_override = mat_terrain
	chunk_node.add_child(mi_terrain)
	
	# Colisão Física Estática do Chunk (Asfalto + Zebras + Terreno)
	var static_body := StaticBody3D.new()
	var col_shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(col_faces)
	col_shape.shape = concave
	static_body.add_child(col_shape)
	chunk_node.add_child(static_body)
	
	return chunk_node

func _add_quad_visual(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, norm: Vector3) -> void:
	# Winding horário visto de cima (a -> d -> c e a -> c -> b) para que a face frontal aponte para +Y (cima)
	st.set_normal(norm)
	st.set_uv(Vector2(0, 0)); st.add_vertex(a)
	st.set_uv(Vector2(0, 1)); st.add_vertex(d)
	st.set_uv(Vector2(1, 1)); st.add_vertex(c)
	
	st.set_uv(Vector2(0, 0)); st.add_vertex(a)
	st.set_uv(Vector2(1, 1)); st.add_vertex(c)
	st.set_uv(Vector2(1, 0)); st.add_vertex(b)

func _add_quad_with_col(st: SurfaceTool, col_faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, norm: Vector3) -> void:
	_add_quad_visual(st, a, b, c, d, norm)
	col_faces.append(a); col_faces.append(d); col_faces.append(c)
	col_faces.append(a); col_faces.append(c); col_faces.append(b)

func _hash_step(seed_val: int) -> float:
	var n: int = (seed_val * 1664525 + 1013904223) & 0x7fffffff
	return float(n) / float(0x7fffffff)

func _spawn_scenery_at_step(parent: Node3D, step_idx: int, center: Vector3, right: Vector3, _fwd: Vector3) -> void:
	# Postes Neon de Iluminação a cada 4 passos (~16m) alternando lados
	if (step_idx % 4) == 0:
		var post_side: float = -1.0 if ((step_idx / 4) % 2 == 0) else 1.0
		var post_pos: Vector3 = center + right * (post_side * (ROAD_HALF_WIDTH + CURB_WIDTH + 0.6))
		var post_mi := MeshInstance3D.new()
		post_mi.mesh = mesh_post
		post_mi.position = post_pos + Vector3(0, 2.25, 0)
		parent.add_child(post_mi)
		
		var lamp_mi := MeshInstance3D.new()
		lamp_mi.mesh = mesh_post_lamp
		lamp_mi.position = post_pos + Vector3(0, 4.4, 0) - right * (post_side * 0.45)
		parent.add_child(lamp_mi)
		
	# Árvores e Rochas Toon nas duas margens da estrada
	for side_idx in range(2):
		var side_sign: float = -1.0 if side_idx == 0 else 1.0
		var h1: float = _hash_step(step_idx * 31 + side_idx * 97)
		if h1 > 0.32:
			var dist_from_road: float = ROAD_HALF_WIDTH + CURB_WIDTH + 3.5 + _hash_step(step_idx * 73 + side_idx * 19) * 32.0
			var tree_pos: Vector3 = center + right * (side_sign * dist_from_road) + Vector3(0, -0.2, 0)
			var scale_f: float = 0.8 + _hash_step(step_idx * 43 + side_idx * 53) * 0.85
			_create_toon_tree(parent, tree_pos, scale_f, (step_idx + side_idx) % 2 == 0)
			
		# Rochas estilizadas ocasionais
		var h2: float = _hash_step(step_idx * 61 + side_idx * 131)
		if h2 > 0.72:
			var rock_dist: float = ROAD_HALF_WIDTH + CURB_WIDTH + 2.5 + _hash_step(step_idx * 89 + side_idx * 41) * 24.0
			var rock_pos: Vector3 = center + right * (side_sign * rock_dist) + Vector3(0, 0.25, 0)
			var rock_mi := MeshInstance3D.new()
			rock_mi.mesh = mesh_rock
			rock_mi.position = rock_pos
			var rs: float = 0.65 + h2 * 0.9
			rock_mi.scale = Vector3(rs * 1.3, rs * 0.75, rs)
			parent.add_child(rock_mi)

func _create_toon_tree(parent: Node3D, pos: Vector3, scale_f: float, is_pine: bool) -> void:
	var tree_root := Node3D.new()
	tree_root.position = pos
	tree_root.scale = Vector3.ONE * scale_f
	parent.add_child(tree_root)
	
	var trunk_mi := MeshInstance3D.new()
	trunk_mi.mesh = mesh_trunk
	trunk_mi.position = Vector3(0, 1.6, 0)
	tree_root.add_child(trunk_mi)
	
	var crown_mi := MeshInstance3D.new()
	crown_mi.mesh = mesh_crown_cone if is_pine else mesh_crown_sphere
	crown_mi.position = Vector3(0, 4.3 if is_pine else 3.8, 0)
	tree_root.add_child(crown_mi)

func _setup_skid_marks() -> void:
	imm_mesh = ImmediateMesh.new()
	if skid_mesh_instance:
		skid_mesh_instance.mesh = imm_mesh
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.02, 0.02, 0.025, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		skid_mesh_instance.material_override = mat

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				_return_to_menu()
			KEY_R:
				if car:
					# Reseta o carro de volta para o centro do trecho atual da estrada!
					var cur_step: float = maxf(2.0, -car.global_position.z / STEP_LENGTH)
					var road_pt: Dictionary = _sample_road_transform(cur_step)
					car.linear_velocity = Vector3.ZERO
					car.angular_velocity = Vector3.ZERO
					car.global_transform = Transform3D(road_pt["basis"], road_pt["pos"] + Vector3(0, 0.45, 0))
			KEY_C:
				camera_mode = (camera_mode + 1) % 4
				gear_kick_impulse = 0.65

func _process(delta: float) -> void:
	_update_day_night_cycle(delta)
	if not car:
		return
		
	# Atualiza geração procedural de chunks conforme o carro avança pela estrada
	var approx_step: int = int(floor(-car.global_position.z / STEP_LENGTH))
	var approx_chunk: int = int(floor(float(approx_step) / float(STEPS_PER_CHUNK)))
	_update_chunks(approx_chunk)
	
	_update_juicy_camera(delta)
	_update_tacho_hud()
	_update_skid_marks()

func _update_day_night_cycle(delta: float) -> void:
	var time_speed_mult: float = 20.0 if Input.is_key_pressed(KEY_T) else 1.0
	if day_duration_seconds > 0.0:
		time_of_day = fmod(time_of_day + (24.0 / day_duration_seconds) * delta * time_speed_mult, 24.0)
	
	var sun_angle: float = ((time_of_day - 6.0) / 24.0) * TAU
	var sun_elevation: float = sin(sun_angle)
	
	if sun_light:
		sun_light.rotation = Vector3(-sun_angle, deg_to_rad(-25.0), 0.0)
		var day_factor: float = clampf(sun_elevation * 2.5 + 0.15, 0.0, 1.0)
		var sunset_factor: float = clampf(1.0 - absf(sun_elevation) * 3.0, 0.0, 1.0)
		sun_light.light_energy = day_factor * 1.35
		sun_light.light_color = Color(0.95, 0.86, 1.0).lerp(Color(0.92, 0.38, 0.82), sunset_factor)
		sun_light.shadow_enabled = sun_elevation > -0.05
		
	if moon_light:
		var moon_angle: float = sun_angle + PI - deg_to_rad(28.0)
		moon_light.rotation = Vector3(-moon_angle, deg_to_rad(15.0), 0.0)
		var night_factor: float = clampf(-sun_elevation * 2.5 + 0.1, 0.0, 1.0)
		moon_light.light_energy = night_factor * 0.6
		moon_light.light_color = Color(0.68, 0.45, 1.0)
		moon_light.shadow_enabled = sun_elevation <= -0.05
		
	if world_env and world_env.environment:
		var amb_factor: float = clampf(sun_elevation * 0.5 + 0.5, 0.0, 1.0)
		world_env.environment.ambient_light_energy = lerpf(0.45, 1.15, amb_factor)

func _update_juicy_camera(delta: float) -> void:
	if not camera or not car:
		return
		
	var car_pos: Vector3 = car.global_position
	var car_fwd: Vector3 = -car.global_transform.basis.z
	var car_right: Vector3 = car.global_transform.basis.x
	var car_up: Vector3 = car.global_transform.basis.y
	var vel_horiz: Vector3 = Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	var speed_mps: float = vel_horiz.length()
	var forward_speed: float = car.linear_velocity.dot(car_fwd)
	
	if car.current_gear != prev_gear:
		if car.current_gear > prev_gear and car.throttle_input > 0.3:
			gear_kick_impulse = 1.0
		prev_gear = car.current_gear
	gear_kick_impulse = move_toward(gear_kick_impulse, 0.0, delta * 3.2)
	
	var accel_g: float = clampf((forward_speed - prev_forward_speed) / maxf(delta, 0.001), -25.0, 25.0)
	prev_forward_speed = forward_speed
	
	var target_dist_offset: float = clampf(accel_g * 0.038, -0.65, 0.85)
	if car.clutch_kick_input and car.throttle_input > 0.2:
		target_dist_offset += 0.55
	if car.handbrake_input:
		target_dist_offset -= 0.55
	target_dist_offset += gear_kick_impulse * 0.42
	
	var spring_force: float = (target_dist_offset - cam_dist_spring) * 42.0 - cam_dist_vel * 8.5
	cam_dist_vel += spring_force * delta
	cam_dist_spring += cam_dist_vel * delta
	
	var signed_drift: float = clampf(car.drift_angle_deg, -65.0, 65.0)
	var drift_norm: float = clampf(absf(signed_drift) / 42.0, 0.0, 1.0)
	var drift_sign: float = signf(signed_drift)
	
	var target_side_swing: float = (signed_drift / 42.0) * 1.45
	cam_side_swing = lerpf(cam_side_swing, target_side_swing, delta * 5.5)
	
	shake_clock += delta * (24.0 + car.speed_kmh * 0.25)
	var rpm_shake: float = clampf((car.current_rpm - 6800.0) / 1700.0, 0.0, 1.0) * 0.015
	var drift_shake: float = car.rear_slip_intensity * clampf(car.speed_kmh / 60.0, 0.0, 1.0) * 0.028
	var boost_shake: float = (0.025 if (car.clutch_kick_input and car.throttle_input > 0.2) else 0.0) + gear_kick_impulse * 0.035
	var total_shake: float = rpm_shake + drift_shake + boost_shake
	
	var shake_offset := Vector3(
		sin(shake_clock * 1.7) * cos(shake_clock * 0.9),
		sin(shake_clock * 2.3 + 1.2),
		cos(shake_clock * 1.3)
	) * total_shake
	
	var speed_ratio: float = clampf(car.speed_kmh / 165.0, 0.0, 1.0)
	var base_fov: float = 65.0
	if camera_mode == 1:
		base_fov = 86.0
	elif camera_mode == 2:
		base_fov = 58.0
	elif camera_mode == 3:
		base_fov = 78.0
		
	var target_fov: float = base_fov + speed_ratio * 22.0 + drift_norm * 7.5 + gear_kick_impulse * 7.0
	if car.clutch_kick_input and car.throttle_input > 0.2:
		target_fov += 8.5
	if car.handbrake_input or car.brake_input > 0.4:
		target_fov -= 6.5
	target_fov = clampf(target_fov, 52.0, 104.0)
	cam_current_fov = lerpf(cam_current_fov, target_fov, delta * 9.0)
	camera.fov = cam_current_fov
	
	var steer_tilt: float = -car.player_steer_input * deg_to_rad(3.2)
	var drift_tilt: float = deg_to_rad(-signed_drift * 0.18)
	var target_roll: float = clampf(steer_tilt + drift_tilt, deg_to_rad(-12.0), deg_to_rad(12.0))
	cam_current_roll = lerpf(cam_current_roll, target_roll, delta * 7.5)
	cam_pitch_kick = lerpf(cam_pitch_kick, gear_kick_impulse * 0.18 - car.brake_input * 0.12, delta * 10.0)
	
	if camera_mode == 3:
		var hood_pos: Vector3 = car_pos + car_up * 1.08 + car_fwd * 0.35 + shake_offset * 0.6
		camera.global_position = hood_pos
		var look_target: Vector3 = hood_pos + car_fwd * 20.0 + car_right * (-signed_drift * 0.18) + Vector3.UP * cam_pitch_kick
		camera.look_at(look_target, car_up)
		camera.rotate_object_local(Vector3.FORWARD, cam_current_roll * 0.85)
		return
		
	if camera_mode == 1:
		var desired_side: float = fender_side_smooth
		if absf(signed_drift) > 8.0:
			desired_side = -drift_sign if drift_sign != 0.0 else 1.0
		fender_side_smooth = lerpf(fender_side_smooth, desired_side, delta * 3.8)
		
		var action_pos: Vector3 = (
			car_pos
			+ car_right * (1.28 * fender_side_smooth)
			- car_fwd * (2.15 + cam_dist_spring * 0.45)
			+ car_up * 0.64
			+ shake_offset * 1.15
		)
		camera.global_position = camera.global_position.lerp(action_pos, delta * 18.0)
		var action_look: Vector3 = (
			car_pos
			+ car_fwd * 1.65
			+ car_right * (0.25 * fender_side_smooth)
			+ car_up * (0.48 + cam_pitch_kick * 0.5)
		)
		camera.look_at(action_look, Vector3.UP)
		camera.rotate_object_local(Vector3.FORWARD, cam_current_roll * 1.25)
		return
		
	var desired_dir: Vector3 = car_fwd
	if speed_mps > 2.5 and forward_speed > -0.5:
		var vel_weight: float = lerpf(0.62, 0.84, drift_norm)
		if camera_mode == 2:
			vel_weight = 0.88
		desired_dir = (car_fwd * (1.0 - vel_weight) + vel_horiz.normalized() * vel_weight).normalized()
	
	var orbit_speed: float = 7.5 if camera_mode == 0 else 4.2
	cam_look_dir = cam_look_dir.slerp(desired_dir, delta * orbit_speed).normalized()
	var cam_right_vec: Vector3 = cam_look_dir.cross(Vector3.UP).normalized()
	
	var base_dist: float = lerpf(4.65, 3.85, drift_norm) if camera_mode == 0 else lerpf(8.8, 7.2, drift_norm)
	var final_dist: float = clampf(base_dist + cam_dist_spring, 2.9, 12.0)
	var base_height: float = lerpf(1.52, 1.08, drift_norm) if camera_mode == 0 else lerpf(3.8, 2.4, drift_norm)
	
	var side_mult: float = 1.0 if camera_mode == 0 else 1.85
	var target_cam_pos: Vector3 = (
		car_pos
		- cam_look_dir * final_dist
		+ Vector3.UP * base_height
		+ cam_right_vec * (cam_side_swing * side_mult)
		+ shake_offset
	)
	
	var follow_stiffness: float = 15.0 if camera_mode == 0 else 9.5
	camera.global_position = camera.global_position.lerp(target_cam_pos, 1.0 - exp(-follow_stiffness * delta))
	
	var lead_forward: Vector3 = (car_fwd * 0.5 + cam_look_dir * 0.5).normalized()
	var target_focus: Vector3 = (
		car_pos
		+ Vector3.UP * (0.68 + cam_pitch_kick - drift_norm * 0.14)
		+ lead_forward * (1.45 + speed_ratio * 1.1)
		- cam_right_vec * (cam_side_swing * 0.48)
	)
	cam_focus_pos = cam_focus_pos.lerp(target_focus, 1.0 - exp(-18.0 * delta))
	
	camera.look_at(cam_focus_pos + shake_offset * 0.5, Vector3.UP)
	camera.rotate_object_local(Vector3.FORWARD, cam_current_roll)

func _update_tacho_hud() -> void:
	if not tacho_hud or not car:
		return
	var rpm: float = car.current_rpm
	tacho_hud.target_rpm = rpm
	tacho_hud.needle_rpm = rpm
	tacho_hud.current_rpm = rpm
	tacho_hud.speed_kmh = car.speed_kmh
	tacho_hud.gear = "R" if car.is_reversing else str(car.current_gear)
	tacho_hud.boost_pressure = car.rear_slip_intensity * 1.8
	tacho_hud.drift_angle_deg = car.drift_angle_deg

func _update_skid_marks() -> void:
	if not car or not imm_mesh:
		return
		
	var leave_marks: bool = (car.rear_slip_intensity > 0.42 or absf(car.drift_angle_deg) > 14.0) and car.speed_kmh > 5.0
	var added_segment: bool = false
	
	if leave_marks and car.rear_wheels_grounded[0]:
		var cur_rl: Vector3 = car.rear_contact_points[0] + Vector3(0, 0.02, 0)
		if had_prev_rl and prev_rl_pos.distance_to(cur_rl) > 0.25:
			if prev_rl_pos.distance_to(cur_rl) < 3.0:
				_add_skid_quad(prev_rl_pos, cur_rl)
				added_segment = true
			prev_rl_pos = cur_rl
		elif not had_prev_rl:
			prev_rl_pos = cur_rl
			had_prev_rl = true
	else:
		had_prev_rl = false
		
	if leave_marks and car.rear_wheels_grounded[1]:
		var cur_rr: Vector3 = car.rear_contact_points[1] + Vector3(0, 0.02, 0)
		if had_prev_rr and prev_rr_pos.distance_to(cur_rr) > 0.25:
			if prev_rr_pos.distance_to(cur_rr) < 3.0:
				_add_skid_quad(prev_rr_pos, cur_rr)
				added_segment = true
			prev_rr_pos = cur_rr
		elif not had_prev_rr:
			prev_rr_pos = cur_rr
			had_prev_rr = true
	else:
		had_prev_rr = false
		
	if added_segment:
		_rebuild_skid_mesh()

func _add_skid_quad(p1: Vector3, p2: Vector3) -> void:
	var dir: Vector3 = (p2 - p1).normalized()
	var side: Vector3 = dir.cross(Vector3.UP).normalized() * 0.14
	skid_segments.append({
		"a": p1 - side,
		"b": p1 + side,
		"c": p2 + side,
		"d": p2 - side
	})
	if skid_segments.size() > MAX_SKID_SEGMENTS:
		skid_segments.pop_front()

func _rebuild_skid_mesh() -> void:
	imm_mesh.clear_surfaces()
	if skid_segments.is_empty():
		return
	imm_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for seg in skid_segments:
		imm_mesh.surface_add_vertex(seg["a"])
		imm_mesh.surface_add_vertex(seg["b"])
		imm_mesh.surface_add_vertex(seg["c"])
		
		imm_mesh.surface_add_vertex(seg["a"])
		imm_mesh.surface_add_vertex(seg["c"])
		imm_mesh.surface_add_vertex(seg["d"])
	imm_mesh.surface_end()

func _return_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
