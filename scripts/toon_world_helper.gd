class_name ToonWorldHelper
extends RefCounted

## Aplica o MESMO shader toon do carro (toon_car.gdshader + halftone dots + rim + toon_outline.gdshader)
## em todos os objetos 3D do cenário (pista, terreno, árvores, pontes, postes, obstáculos, garagem),
## respeitando transparência alpha-scissor (folhas) e SEM outline no asfalto/terreno!

static var _toon_shader: Shader = null
static var _toon_shader_cull_disabled: Shader = null
static var _outline_shader: Shader = null
static var _halftone_tex: GradientTexture2D = null
static var _outline_mat_cache: Dictionary = {}

static func _ensure_resources() -> void:
	if not _toon_shader:
		_toon_shader = load("res://shaders/toon_car.gdshader") as Shader
	if not _toon_shader_cull_disabled:
		_toon_shader_cull_disabled = load("res://shaders/toon_world_cull_disabled.gdshader") as Shader
	if not _outline_shader:
		_outline_shader = load("res://shaders/toon_outline.gdshader") as Shader
	if not _halftone_tex:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0, 0, 0, 1)])
		_halftone_tex = GradientTexture2D.new()
		_halftone_tex.gradient = grad
		_halftone_tex.width = 128
		_halftone_tex.height = 128
		_halftone_tex.fill = GradientTexture2D.FILL_RADIAL
		_halftone_tex.fill_from = Vector2(0.5, 0.5)
		_halftone_tex.fill_to = Vector2(0.95, 0.05)

static func _get_outline_mat(width: float = 0.025) -> ShaderMaterial:
	_ensure_resources()
	var key := int(round(width * 1000.0))
	if _outline_mat_cache.has(key):
		return _outline_mat_cache[key]
	var om := ShaderMaterial.new()
	om.shader = _outline_shader
	om.set_shader_parameter("outline_color", Color(0.015, 0.015, 0.03, 1.0))
	om.set_shader_parameter("outline_width", width)
	_outline_mat_cache[key] = om
	return om

static func _get_quality_level(root: Node = null) -> int:
	if Engine.is_editor_hint():
		return 2
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		var reg := tree.root.get_node_or_null("GameRegistry")
		if reg and "graphics_quality" in reg:
			return int(reg.graphics_quality)
	if root and root.is_inside_tree():
		var reg2 := root.get_node_or_null("/root/GameRegistry")
		if reg2 and "graphics_quality" in reg2:
			return int(reg2.graphics_quality)
	return 0

static func make_toon_from_standard(src: StandardMaterial3D, allow_outline: bool = true, outline_width: float = 0.022, is_ground: bool = false) -> ShaderMaterial:
	_ensure_resources()
	var quality := _get_quality_level()
	var is_alpha_scissor: bool = (src != null and src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
	var is_double_sided: bool = (src != null and src.cull_mode == BaseMaterial3D.CULL_DISABLED) or is_alpha_scissor or is_ground
	
	var mat := ShaderMaterial.new()
	mat.shader = _toon_shader_cull_disabled if is_double_sided else _toon_shader
	
	# Copia albedo, textura e uv_scale (desliga normal map em modo Celeron/Leve para economizar 50% de banda de textura!)
	if src:
		mat.set_shader_parameter("albedo_color", src.albedo_color)
		if src.albedo_texture:
			mat.set_shader_parameter("albedo_texture", src.albedo_texture)
		if quality >= 2 and src.normal_enabled and src.normal_texture:
			mat.set_shader_parameter("normal_texture", src.normal_texture)
			mat.set_shader_parameter("normal_strength", clampf(src.normal_scale * 0.35, 0.0, 0.55))
		else:
			mat.set_shader_parameter("normal_strength", 0.0)
		mat.set_shader_parameter("uv_scale", Vector2(src.uv1_scale.x, src.uv1_scale.y))
		mat.set_shader_parameter("specular", clampf((1.0 - src.roughness) * 0.65, 0.0, 0.85) if quality >= 1 else 0.0)
		if is_alpha_scissor:
			mat.set_shader_parameter("use_alpha_scissor", true)
			mat.set_shader_parameter("alpha_scissor_threshold", src.alpha_scissor_threshold)
	else:
		mat.set_shader_parameter("albedo_color", Color(0.75, 0.78, 0.82, 1.0))
		mat.set_shader_parameter("normal_strength", 0.0)
		mat.set_shader_parameter("specular", 0.0)
	
	mat.set_shader_parameter("use_stepped", true)
	mat.set_shader_parameter("steps", 3.0)
	mat.set_shader_parameter("step_smoothness", 0.08)
	mat.set_shader_parameter("shadow_tint", Color(0.32, 0.04, 0.48, 1.0))
	mat.set_shader_parameter("shadow_tint_amount", 0.48 if is_ground else 0.68)
	
	mat.set_shader_parameter("use_rim", (not is_ground) and quality >= 1)
	mat.set_shader_parameter("rim_color", Color(0.0, 0.96, 1.0, 1.0))
	mat.set_shader_parameter("rim_amount", 2.4)
	mat.set_shader_parameter("rim_smoothness", 0.14)
	mat.set_shader_parameter("rim_mask_shadow", 0.85)
	mat.set_shader_parameter("rim_blend", 0.12 if is_ground else 0.45)
	
	mat.set_shader_parameter("use_pattern", false)
	
	# Outline no cenário só no modo ALTO (evita dobrar draw calls e vértices em PCs fracos!)
	if quality >= 2 and allow_outline and not is_ground and not is_alpha_scissor:
		mat.next_pass = _get_outline_mat(outline_width)
	return mat

static func apply_toon_to_scene(root: Node, enabled: bool = true) -> void:
	if not root:
		return
	var quality := _get_quality_level(root)
	# No modo ULTRA LEVE (CELERON), usa StandardMaterial3D nativo no cenário (até 3x mais leve em iGPUs antigas!)
	var eff_enabled := enabled and (quality >= 1)
	_ensure_resources()
	_traverse_and_apply(root, eff_enabled)

static func _should_skip_node(node: Node) -> bool:
	var n := String(node.name)
	if n == "DriftCar" or n.begins_with("BotCar") or n == "SkidMarks" or n == "CartoonOutlinePostProcess" or n == "WeatherController":
		return true
	if node.is_in_group("race_car"):
		return true
	if node is CPUParticles3D or node is GPUParticles3D or node is Label3D:
		return true
	return false

static func _is_no_outline_mesh(node_name: String) -> bool:
	var low := node_name.to_lower()
	return (
		"road" in low
		or "asphalt" in low
		or "terrain" in low
		or "ground" in low
		or "floor" in low
		or "lane" in low
		or "curb" in low
		or "deck" in low
		or "sky" in low
	)

static func _traverse_and_apply(node: Node, enabled: bool) -> void:
	if _should_skip_node(node):
		return
		
	if node is MeshInstance3D:
		_process_mesh_instance(node as MeshInstance3D, enabled)
	elif node is MultiMeshInstance3D:
		_process_multimesh_instance(node as MultiMeshInstance3D, enabled)
		
	for child in node.get_children():
		_traverse_and_apply(child, enabled)

static func _is_skippable_material(mat: Material) -> bool:
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		if sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			return true
		if sm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			return true
		if sm.emission_enabled and sm.emission_energy_multiplier >= 1.5:
			return true
	elif mat is ShaderMaterial:
		return true
	return false

static func _process_mesh_instance(mi: MeshInstance3D, enabled: bool) -> void:
	if not mi.mesh:
		return
	var cur_q := _get_quality_level(mi)
	var is_ground := _is_no_outline_mesh(mi.name)
	var allow_outline := not is_ground
	var outline_w := 0.032 if ("pillar" in mi.name.to_lower() or "arch" in mi.name.to_lower()) else 0.018
	
	# 1. Caso material_override
	if mi.has_meta("_toon_orig_override"):
		var orig_ov: Material = mi.get_meta("_toon_orig_override")
		if enabled:
			if int(mi.get_meta("_toon_quality", -1)) != cur_q and orig_ov is StandardMaterial3D:
				mi.set_meta("_toon_mat_override", make_toon_from_standard(orig_ov as StandardMaterial3D, allow_outline, outline_w, is_ground))
				mi.set_meta("_toon_quality", cur_q)
			mi.material_override = mi.get_meta("_toon_mat_override")
		else:
			mi.material_override = orig_ov
		return
		
	if mi.material_override != null:
		if not _is_skippable_material(mi.material_override) and mi.material_override is StandardMaterial3D:
			var orig_ov := mi.material_override as StandardMaterial3D
			var toon_ov := make_toon_from_standard(orig_ov, allow_outline, outline_w, is_ground)
			mi.set_meta("_toon_orig_override", orig_ov)
			mi.set_meta("_toon_mat_override", toon_ov)
			mi.set_meta("_toon_quality", cur_q)
			if enabled:
				mi.material_override = toon_ov
		return
		
	# 2. Caso materiais por superfície
	var surf_count := mi.mesh.get_surface_count()
	if mi.has_meta("_toon_orig_surfs"):
		var orig_surfs: Dictionary = mi.get_meta("_toon_orig_surfs")
		var toon_surfs: Dictionary = mi.get_meta("_toon_mat_surfs")
		if enabled and int(mi.get_meta("_toon_quality", -1)) != cur_q:
			for idx in orig_surfs.keys():
				var base_m: Material = orig_surfs[idx] if orig_surfs[idx] != null else mi.mesh.surface_get_material(idx)
				toon_surfs[idx] = make_toon_from_standard(base_m as StandardMaterial3D if base_m is StandardMaterial3D else null, allow_outline, outline_w, is_ground)
			mi.set_meta("_toon_mat_surfs", toon_surfs)
			mi.set_meta("_toon_quality", cur_q)
		for idx in orig_surfs.keys():
			mi.set_surface_override_material(idx, toon_surfs[idx] if enabled else orig_surfs[idx])
		return
		
	var orig_map: Dictionary = {}
	var toon_map: Dictionary = {}
	for i in range(surf_count):
		var cur_mat := mi.get_active_material(i)
		if cur_mat == null:
			var tmat := make_toon_from_standard(null, allow_outline, outline_w, is_ground)
			orig_map[i] = null
			toon_map[i] = tmat
		elif not _is_skippable_material(cur_mat) and cur_mat is StandardMaterial3D:
			var tmat := make_toon_from_standard(cur_mat as StandardMaterial3D, allow_outline, outline_w, is_ground)
			orig_map[i] = mi.get_surface_override_material(i)
			toon_map[i] = tmat
	if not orig_map.is_empty():
		mi.set_meta("_toon_orig_surfs", orig_map)
		mi.set_meta("_toon_mat_surfs", toon_map)
		mi.set_meta("_toon_quality", cur_q)
		if enabled:
			for idx in toon_map.keys():
				mi.set_surface_override_material(idx, toon_map[idx])

static func _process_multimesh_instance(mmi: MultiMeshInstance3D, enabled: bool) -> void:
	if not mmi.multimesh or not mmi.multimesh.mesh:
		return
	var cur_q := _get_quality_level(mmi)
	var is_ground := _is_no_outline_mesh(mmi.name)
	var allow_outline := not is_ground
	var outline_w := 0.025
	
	# 1. Caso material_override
	if mmi.has_meta("_toon_orig_override"):
		var orig_ov: Material = mmi.get_meta("_toon_orig_override")
		if enabled and int(mmi.get_meta("_toon_quality", -1)) != cur_q and orig_ov is StandardMaterial3D:
			mmi.set_meta("_toon_mat_override", make_toon_from_standard(orig_ov as StandardMaterial3D, allow_outline, outline_w, is_ground))
			mmi.set_meta("_toon_quality", cur_q)
		mmi.material_override = mmi.get_meta("_toon_mat_override") if enabled else orig_ov
		return
		
	if mmi.material_override != null:
		if not _is_skippable_material(mmi.material_override) and mmi.material_override is StandardMaterial3D:
			var orig_ov := mmi.material_override as StandardMaterial3D
			var toon_ov := make_toon_from_standard(orig_ov, allow_outline, outline_w, is_ground)
			mmi.set_meta("_toon_orig_override", orig_ov)
			mmi.set_meta("_toon_mat_override", toon_ov)
			mmi.set_meta("_toon_quality", cur_q)
			if enabled:
				mmi.material_override = toon_ov
		return
		
	# 2. Caso superfícies do multimesh.mesh (ex: PineTree com tronco + folhas!)
	if mmi.has_meta("_toon_orig_mm_surfs"):
		var orig_surfs: Dictionary = mmi.get_meta("_toon_orig_mm_surfs")
		var toon_surfs: Dictionary = mmi.get_meta("_toon_mat_mm_surfs")
		if enabled and int(mmi.get_meta("_toon_quality", -1)) != cur_q:
			for idx in orig_surfs.keys():
				var bm: Material = orig_surfs[idx]
				toon_surfs[idx] = make_toon_from_standard(bm as StandardMaterial3D if bm is StandardMaterial3D else null, allow_outline, outline_w, is_ground)
			mmi.set_meta("_toon_mat_mm_surfs", toon_surfs)
			mmi.set_meta("_toon_quality", cur_q)
		for idx in orig_surfs.keys():
			mmi.multimesh.mesh.surface_set_material(idx, toon_surfs[idx] if enabled else orig_surfs[idx])
		return
		
	var mesh := mmi.multimesh.mesh
	var surf_count := mesh.get_surface_count()
	var orig_map: Dictionary = {}
	var toon_map: Dictionary = {}
	for i in range(surf_count):
		var cur_mat := mesh.surface_get_material(i)
		if cur_mat != null and not _is_skippable_material(cur_mat) and cur_mat is StandardMaterial3D:
			var tmat := make_toon_from_standard(cur_mat as StandardMaterial3D, allow_outline, outline_w, is_ground)
			orig_map[i] = cur_mat
			toon_map[i] = tmat
	if not orig_map.is_empty():
		var dup_mesh := mesh.duplicate(false) as Mesh
		mmi.multimesh.mesh = dup_mesh
		mmi.set_meta("_toon_orig_mm_surfs", orig_map)
		mmi.set_meta("_toon_mat_mm_surfs", toon_map)
		mmi.set_meta("_toon_quality", cur_q)
		if enabled:
			for idx in toon_map.keys():
				dup_mesh.surface_set_material(idx, toon_map[idx])
