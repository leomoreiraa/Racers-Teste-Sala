@tool
class_name TrackSpline
extends Path3D

## Construtor Modular de Pistas por Linha (estilo Curva Bezier do Blender)!
## O aluno começa com uma reta inicial curta e constrói o traçado inteiro
## puxando pontos/alças Bezier no viewport 3D ou usando os botões do Racers Studio!

enum TrackTheme {
	ASFALTO_CLASSICO,
	MONTANHA_TOUGE,
	TERRA_RALLY
}

@export_group("Configuração da Pista")
## Ligue quando terminar de desenhar os pontos e quiser fechar o circuito em loop!
@export var closed_loop: bool = false:
	set(v):
		closed_loop = v
		_schedule_rebuild()
@export_range(8.0, 32.0, 0.5) var road_width: float = 15.0:
	set(v):
		road_width = v
		_schedule_rebuild()
@export_range(0.4, 2.5, 0.05) var road_thickness: float = 0.85:
	set(v):
		road_thickness = v
		_schedule_rebuild()
@export_range(0.0, 3.0, 0.1) var curb_width: float = 1.2:
	set(v):
		curb_width = v
		_schedule_rebuild()
@export_range(1.5, 6.0, 0.5) var step_length: float = 2.5:
	set(v):
		step_length = v
		_schedule_rebuild()

@export_group("Módulos ao Longo da Linha")
@export var add_guardrails: bool = true:
	set(v):
		add_guardrails = v
		_schedule_rebuild()
@export_range(0.6, 2.5, 0.1) var guardrail_height: float = 1.15:
	set(v):
		guardrail_height = v
		_schedule_rebuild()
@export_range(0.0, 4.0, 0.2) var guardrail_margin: float = 0.5:
	set(v):
		guardrail_margin = v
		_schedule_rebuild()
@export var add_light_poles: bool = true:
	set(v):
		add_light_poles = v
		_schedule_rebuild()
@export_range(12.0, 60.0, 2.0) var pole_spacing: float = 24.0:
	set(v):
		pole_spacing = v
		_schedule_rebuild()

@export_group("Terreno & Natureza (Automático)")
@export var generate_terrain: bool = true:
	set(v):
		generate_terrain = v
		_schedule_rebuild()
@export_range(40.0, 220.0, 10.0) var terrain_margin: float = 110.0:
	set(v):
		terrain_margin = v
		_schedule_rebuild()
@export_range(0.0, 45.0, 1.0) var hill_height: float = 18.0:
	set(v):
		hill_height = v
		_schedule_rebuild()
@export var generate_trees: bool = true:
	set(v):
		generate_trees = v
		_schedule_rebuild()
@export_range(0.0, 2.0, 0.1) var tree_density: float = 1.0:
	set(v):
		tree_density = v
		_schedule_rebuild()
@export var world_seed: int = 42:
	set(v):
		world_seed = v
		_schedule_rebuild()

@export_group("Pontes, Suportes & Iluminação de Passagem")
## Gera pilares de concreto PBR automaticamente em qualquer trecho elevado (ponte/viaduto).
@export var generate_bridge_pillars: bool = true:
	set(v):
		generate_bridge_pillars = v
		_schedule_rebuild()
@export_range(12.0, 45.0, 2.0) var pillar_spacing: float = 22.0:
	set(v):
		pillar_spacing = v
		_schedule_rebuild()
## Adiciona luminárias automáticas embaixo de pontes e dentro de túneis onde uma pista passa por cima da outra!
@export var add_underpass_lights: bool = true:
	set(v):
		add_underpass_lights = v
		_schedule_rebuild()

@export_group("Estilo Visual")
@export var theme: TrackTheme = TrackTheme.ASFALTO_CLASSICO:
	set(v):
		theme = v
		_schedule_rebuild()
@export var rebuild_now: bool = false:
	set(v):
		rebuild_now = false
		rebuild_track()

var _rebuild_pending: bool = false

func _ready() -> void:
	if not curve_changed.is_connected(_schedule_rebuild):
		curve_changed.connect(_schedule_rebuild)
	if curve == null or curve.point_count < 2:
		reset_to_starter_straight()
	else:
		rebuild_track()

## Começa com apenas uma reta inicial de largada (2 pontos) para o aluno construir a pista do zero!
func reset_to_starter_straight() -> void:
	closed_loop = false
	var c := Curve3D.new()
	c.add_point(Vector3(0, 0, 8), Vector3(0, 0, 8), Vector3(0, 0, -8))
	c.add_point(Vector3(0, 0, -24), Vector3(0, 0, 8), Vector3(0, 0, -8))
	curve = c
	_schedule_rebuild()

## Helpers estilo Blender para estender a linha modularmente pelo Dock Racers Studio
func _get_end_frame() -> Dictionary:
	if curve == null or curve.point_count < 2:
		reset_to_starter_straight()
	var n: int = curve.point_count
	var last_pos: Vector3 = curve.get_point_position(n - 1)
	var prev_pos: Vector3 = curve.get_point_position(n - 2)
	var out_h: Vector3 = curve.get_point_out(n - 1)
	var fwd: Vector3 = out_h if out_h.length() > 0.5 else (last_pos - prev_pos)
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	return {"pos": last_pos, "fwd": fwd}

func extend_straight(length: float = 24.0) -> void:
	var f := _get_end_frame()
	var new_pos: Vector3 = f["pos"] + f["fwd"] * length
	var handle: Vector3 = f["fwd"] * (length * 0.35)
	curve.add_point(new_pos, -handle, handle)
	_schedule_rebuild()

func extend_turn(angle_deg: float = 45.0, radius: float = 30.0) -> void:
	var f := _get_end_frame()
	var fwd: Vector3 = f["fwd"]
	var rad: float = deg_to_rad(angle_deg)
	# Rotaciona a direção em Y (+angle = esquerda, -angle = direita)
	var new_fwd: Vector3 = fwd.rotated(Vector3.UP, rad).normalized()
	var mid_dir: Vector3 = (fwd + new_fwd).normalized()
	var chord: float = 2.0 * radius * sin(absf(rad) * 0.5)
	var new_pos: Vector3 = f["pos"] + mid_dir * chord
	var h_len: float = chord * 0.38
	curve.set_point_out(curve.point_count - 1, fwd * h_len)
	curve.add_point(new_pos, -new_fwd * h_len, new_fwd * h_len)
	_schedule_rebuild()

func extend_elevation(delta_y: float = 4.5, length: float = 28.0) -> void:
	var f := _get_end_frame()
	var new_pos: Vector3 = f["pos"] + f["fwd"] * length + Vector3(0.0, delta_y, 0.0)
	var h: Vector3 = f["fwd"] * (length * 0.38)
	curve.set_point_out(curve.point_count - 1, h)
	curve.add_point(new_pos, -h, h)
	_schedule_rebuild()

func remove_last_point() -> void:
	if curve and curve.point_count > 2:
		curve.remove_point(curve.point_count - 1)
		_schedule_rebuild()

## Fecha a pista de forma inteligente:
## - Remove ponto final duplicado se estiver muito perto da largada (< 12m)
## - Insere curva intermediária suave se o fim estiver apontando para longe da largada
## - Alinha automaticamente as alças Bezier (continuidade C1) para eliminar degraus ou quinas!
func smart_close_loop() -> void:
	if curve == null or curve.point_count < 3:
		closed_loop = true
		return
		
	var start_pos: Vector3 = curve.get_point_position(0)
	var next_pos: Vector3 = curve.get_point_position(1)
	var start_fwd: Vector3 = curve.get_point_out(0)
	if start_fwd.length_squared() < 0.25:
		start_fwd = next_pos - start_pos
	start_fwd = start_fwd.normalized()
	
	# 1. Se o último ponto foi colocado em cima/muito perto da largada, funde com o ponto 0
	while curve.point_count > 3 and curve.get_point_position(curve.point_count - 1).distance_to(start_pos) < 12.0:
		curve.remove_point(curve.point_count - 1)
		
	var last_idx: int = curve.point_count - 1
	var last_pos: Vector3 = curve.get_point_position(last_idx)
	var prev_pos: Vector3 = curve.get_point_position(last_idx - 1)
	var end_fwd: Vector3 = curve.get_point_out(last_idx)
	if end_fwd.length_squared() < 0.25:
		end_fwd = last_pos - prev_pos
	end_fwd = end_fwd.normalized()
	
	var to_start: Vector3 = start_pos - last_pos
	var gap_dist: float = to_start.length()
	var to_start_dir: Vector3 = to_start.normalized() if gap_dist > 0.01 else start_fwd
	
	# 2. Se o final está apontando para longe da largada (ou muito distante), adiciona um ponto de retorno suave
	if gap_dist > 28.0 and (end_fwd.dot(to_start_dir) < 0.35 or to_start_dir.dot(start_fwd) < 0.25):
		var approach_dist: float = clampf(gap_dist * 0.42, 18.0, 48.0)
		var entry_pt: Vector3 = start_pos - start_fwd * approach_dist
		# Interpola suavemente a altura Y entre o fim e a largada
		entry_pt.y = lerpf(last_pos.y, start_pos.y, 0.65)
		var h_entry: Vector3 = start_fwd * (approach_dist * 0.42)
		curve.add_point(entry_pt, -h_entry, h_entry)
		last_idx = curve.point_count - 1
		last_pos = entry_pt
		prev_pos = curve.get_point_position(last_idx - 1)
		
	# 3. Alinha alças Bezier (Catmull-Rom) no último ponto e no ponto 0 para emenda 100% lisa!
	var dist_last_to_start: float = maxf(last_pos.distance_to(start_pos), 4.0)
	var tan_last: Vector3 = (start_pos - prev_pos).normalized()
	var h_last_in: float = clampf(last_pos.distance_to(prev_pos) * 0.35, 3.0, 32.0)
	var h_last_out: float = clampf(dist_last_to_start * 0.38, 3.0, 32.0)
	curve.set_point_in(last_idx, -tan_last * h_last_in)
	curve.set_point_out(last_idx, tan_last * h_last_out)
	
	# Ponto 0: alça 'in' alinhada exatamente oposta à direção de saída da largada!
	var tan_start: Vector3 = (next_pos - last_pos).normalized()
	# Preserva alinhamento horizontal suave na largada
	if start_fwd.dot(tan_start) > 0.35:
		tan_start = start_fwd.lerp(tan_start, 0.5).normalized()
	else:
		tan_start = start_fwd
	var h_start_in: float = clampf(dist_last_to_start * 0.38, 3.0, 32.0)
	var h_start_out: float = clampf(start_pos.distance_to(next_pos) * 0.35, 3.0, 32.0)
	curve.set_point_in(0, -tan_start * h_start_in)
	curve.set_point_out(0, tan_start * h_start_out)
	curve.set_point_tilt(last_idx, lerpf(curve.get_point_tilt(last_idx), curve.get_point_tilt(0), 0.5))
	
	closed_loop = true
	rebuild_track()

func get_start_transform(height_offset: float = 0.55) -> Transform3D:
	if curve == null or curve.point_count < 2:
		return global_transform.translated(Vector3.UP * height_offset)
	var total_len: float = curve.get_baked_length()
	if total_len < 1.0:
		return global_transform.translated(Vector3.UP * height_offset)
	var xform := curve.sample_baked_with_rotation(minf(4.0, total_len * 0.25), true, true)
	var world_xform := global_transform * xform
	world_xform.origin += world_xform.basis.y * height_offset
	return world_xform

## Retorna uma cópia da curva já fechada (quando closed_loop = true) para IA, grid e medição de progresso.
func get_baked_race_curve() -> Curve3D:
	if curve == null or curve.point_count < 2:
		return null
	var bake_curve: Curve3D = curve.duplicate()
	bake_curve.bake_interval = 0.5
	if closed_loop and bake_curve.point_count >= 3:
		var first_pt := bake_curve.get_point_position(0)
		var last_pt := bake_curve.get_point_position(bake_curve.point_count - 1)
		if first_pt.distance_to(last_pt) > 0.25:
			bake_curve.add_point(first_pt, bake_curve.get_point_in(0), bake_curve.get_point_out(0))
			bake_curve.set_point_tilt(bake_curve.point_count - 1, bake_curve.get_point_tilt(0))
	return bake_curve

## Gera amostras em coordenadas globais (pos, fwd, right, up, dist, curvature, target_speed_kmh)
## usadas pelos Bots de Corrida e pelo rastreador de posição/voltas!
func build_race_samples(sample_step_m: float = 3.0) -> Dictionary:
	var bake_curve := get_baked_race_curve()
	if bake_curve == null:
		return {}
	var total_len: float = bake_curve.get_baked_length()
	if total_len < 5.0:
		return {}
	var count: int = maxi(int(round(total_len / maxf(sample_step_m, 1.0))), 12)
	var step_m: float = total_len / float(count)
	var samples: Array[Dictionary] = []
	samples.resize(count)

	for i in range(count):
		var d: float = float(i) * step_m
		var local_xf: Transform3D = bake_curve.sample_baked_with_rotation(d, true, true)
		var world_xf: Transform3D = global_transform * local_xf
		var pos: Vector3 = world_xf.origin
		var right_v: Vector3 = world_xf.basis.x.normalized()
		var up_v: Vector3 = world_xf.basis.y.normalized()
		var fwd_v: Vector3 = (-world_xf.basis.z).normalized()
		samples[i] = {
			"pos": pos,
			"fwd": fwd_v,
			"right": right_v,
			"up": up_v,
			"dist": d,
			"curvature": 0.0,
			"target_speed_kmh": 240.0
		}

	# Calcula curvatura horizontal em cada ponto e velocidade segura de contorno de curva
	for i in range(count):
		var i_prev: int = posmod(i - 2, count) if closed_loop else clampi(i - 2, 0, count - 1)
		var i_next: int = posmod(i + 2, count) if closed_loop else clampi(i + 2, 0, count - 1)
		var f_prev: Vector3 = samples[i_prev]["fwd"]
		var f_next: Vector3 = samples[i_next]["fwd"]
		var f0 := Vector2(f_prev.x, f_prev.z).normalized()
		var f1 := Vector2(f_next.x, f_next.z).normalized()
		var angle_rad: float = absf(f0.angle_to(f1))
		var span_m: float = maxf(step_m * 4.0, 2.0)
		var curv: float = angle_rad / span_m # rad/metro (0 = reta, ~0.045 = curva fechada R=22m)
		samples[i]["curvature"] = curv
		# Física de curva: v_max = sqrt(a_lat / curv), com a_lat ~ 16.5 m/s^2 para carros de drift rápidos
		var target_mps: float = 75.0
		if curv > 0.0025:
			target_mps = sqrt(16.5 / curv)
		samples[i]["target_speed_kmh"] = clampf(target_mps * 3.6, 56.0, 260.0)

	return {
		"curve": bake_curve,
		"total_length": total_len,
		"closed": closed_loop,
		"road_width": road_width,
		"samples": samples
	}

func _schedule_rebuild() -> void:
	if not is_inside_tree():
		return
	if not _rebuild_pending:
		_rebuild_pending = true
		call_deferred("_do_deferred_rebuild")

func _do_deferred_rebuild() -> void:
	_rebuild_pending = false
	rebuild_track()

func _get_runtime_quality() -> int:
	if Engine.is_editor_hint():
		return 2
	var reg := get_node_or_null("/root/GameRegistry")
	if reg and "graphics_quality" in reg:
		return int(reg.graphics_quality)
	return 0

func rebuild_track() -> void:
	if not is_inside_tree() or curve == null or curve.point_count < 2:
		return
	var quality := _get_runtime_quality()
		
	var container := get_node_or_null("_GeneratedTrack")
	if container:
		remove_child(container)
		container.queue_free()
		
	container = Node3D.new()
	container.name = "_GeneratedTrack"
	add_child(container)
	
	var bake_curve: Curve3D = curve.duplicate()
	bake_curve.bake_interval = 0.4 if quality >= 2 else (0.7 if quality == 1 else 1.0)
	if closed_loop and bake_curve.point_count >= 3:
		var first_pt := bake_curve.get_point_position(0)
		var last_pt := bake_curve.get_point_position(bake_curve.point_count - 1)
		if first_pt.distance_to(last_pt) > 0.25:
			bake_curve.add_point(first_pt, bake_curve.get_point_in(0), bake_curve.get_point_out(0))
			bake_curve.set_point_tilt(bake_curve.point_count - 1, bake_curve.get_point_tilt(0))
			
	var total_len: float = bake_curve.get_baked_length()
	if total_len < 2.0:
		return
		
	var eff_step: float = step_length
	if quality == 0:
		eff_step = maxf(step_length, 4.5)
	elif quality == 1:
		eff_step = maxf(step_length, 3.5)
	var steps: int = maxi(int(total_len / maxf(eff_step, 1.0)), 8)
	var samples: Array[Dictionary] = []
	for i in range(steps + 1):
		var dist: float = (float(i) / float(steps)) * total_len
		var xf: Transform3D = bake_curve.sample_baked_with_rotation(dist, true, true)
		var pos: Vector3 = xf.origin
		var right: Vector3 = xf.basis.x.normalized()
		var up: Vector3 = xf.basis.y.normalized()
		var fwd: Vector3 = (-xf.basis.z).normalized()
		samples.append({"pos": pos, "right": right, "up": up, "fwd": fwd, "dist": dist})
		
	# Costura matemática perfeita da emenda em circuitos fechados (0mm de degrau ou torção!)
	if closed_loop and samples.size() >= 3:
		var s_first := samples[0]
		var s_last := samples[steps]
		var up0: Vector3 = s_first["up"]
		var up_end: Vector3 = s_last["up"]
		var fwd_end: Vector3 = s_last["fwd"]
		var roll_err: float = up_end.signed_angle_to(up0, fwd_end)
		if absf(roll_err) > 0.0001:
			for i in range(1, steps):
				var t: float = float(i) / float(steps)
				var rot := Basis(samples[i]["fwd"], roll_err * t)
				samples[i]["right"] = (rot * samples[i]["right"]).normalized()
				samples[i]["up"] = (rot * samples[i]["up"]).normalized()
		samples[steps]["pos"] = s_first["pos"]
		samples[steps]["right"] = s_first["right"]
		samples[steps]["up"] = s_first["up"]
		samples[steps]["fwd"] = s_first["fwd"]
		
	var half_w: float = road_width * 0.5
	var full_half_w: float = half_w + curb_width
	var col_faces := PackedVector3Array()
	
	# 1. ASFALTO SUPERIOR + ESTRUTURA 3D (DECK/PONTE)
	var st_road := SurfaceTool.new()
	st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var st_under := SurfaceTool.new()
	st_under.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	for i in range(steps):
		var s0 := samples[i]
		var s1 := samples[i + 1]
		var l0: Vector3 = s0["pos"] - s0["right"] * half_w
		var r0: Vector3 = s0["pos"] + s0["right"] * half_w
		var l1: Vector3 = s1["pos"] - s1["right"] * half_w
		var r1: Vector3 = s1["pos"] + s1["right"] * half_w
		var v0: float = s0["dist"] * 0.12
		var v1: float = s1["dist"] * 0.12
		
		_add_quad_cw(st_road, l0, l1, r1, r0, s0["up"], s1["up"], v0, v1)
		_append_quad_cw(col_faces, l0, l1, r1, r0)
		
		# Corpo 3D do deck/ponte
		var deck_w: float = full_half_w + (guardrail_margin if add_guardrails else 0.0)
		var dl0: Vector3 = s0["pos"] - s0["right"] * deck_w
		var dr0: Vector3 = s0["pos"] + s0["right"] * deck_w
		var dl1: Vector3 = s1["pos"] - s1["right"] * deck_w
		var dr1: Vector3 = s1["pos"] + s1["right"] * deck_w
		var bl0: Vector3 = dl0 - s0["up"] * road_thickness
		var br0: Vector3 = dr0 - s0["up"] * road_thickness
		var bl1: Vector3 = dl1 - s1["up"] * road_thickness
		var br1: Vector3 = dr1 - s1["up"] * road_thickness
		
		_add_quad_cw(st_under, bl0, bl1, dl1, dl0, -s0["right"], -s1["right"], v0, v1)
		_add_quad_cw(st_under, dr0, dr1, br1, br0, s0["right"], s1["right"], v0, v1)
		_add_quad_cw(st_under, br0, br1, bl1, bl0, -s0["up"], -s1["up"], v0, v1)
		
		if add_guardrails and guardrail_margin > 0.05:
			var cl0: Vector3 = s0["pos"] - s0["right"] * full_half_w
			var cl1: Vector3 = s1["pos"] - s1["right"] * full_half_w
			var cr0: Vector3 = s0["pos"] + s0["right"] * full_half_w
			var cr1: Vector3 = s1["pos"] + s1["right"] * full_half_w
			_add_quad_cw(st_under, dl0, dl1, cl1, cl0, s0["up"], s1["up"], v0, v1)
			_append_quad_cw(col_faces, dl0, dl1, cl1, cl0)
			_add_quad_cw(st_under, cr0, cr1, dr1, dr0, s0["up"], s1["up"], v0, v1)
			_append_quad_cw(col_faces, cr0, cr1, dr1, dr0)
		
	st_road.generate_tangents()
	var road_mi := MeshInstance3D.new()
	road_mi.name = "RoadMesh"
	road_mi.mesh = st_road.commit()
	road_mi.material_override = _make_road_material()
	container.add_child(road_mi)
	
	st_under.generate_tangents()
	var under_mi := MeshInstance3D.new()
	under_mi.name = "DeckStructureMesh"
	under_mi.mesh = st_under.commit()
	under_mi.material_override = _make_deck_material()
	container.add_child(under_mi)
	
	# 2. ZEBRAS (CURBS)
	if curb_width > 0.05:
		var st_curb_a := SurfaceTool.new()
		var st_curb_b := SurfaceTool.new()
		st_curb_a.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_curb_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		
		for i in range(steps):
			var s0 := samples[i]
			var s1 := samples[i + 1]
			var target_st := st_curb_a if (i % 2 == 0) else st_curb_b
			var lift0: Vector3 = s0["up"] * 0.03
			var lift1: Vector3 = s1["up"] * 0.03
			
			var ol0: Vector3 = s0["pos"] - s0["right"] * full_half_w + lift0
			var il0: Vector3 = s0["pos"] - s0["right"] * half_w + lift0
			var ol1: Vector3 = s1["pos"] - s1["right"] * full_half_w + lift1
			var il1: Vector3 = s1["pos"] - s1["right"] * half_w + lift1
			_add_quad_cw(target_st, ol0, ol1, il1, il0, s0["up"], s1["up"], 0.0, 1.0)
			_append_quad_cw(col_faces, ol0, ol1, il1, il0)
			
			var ir0: Vector3 = s0["pos"] + s0["right"] * half_w + lift0
			var or0: Vector3 = s0["pos"] + s0["right"] * full_half_w + lift0
			var ir1: Vector3 = s1["pos"] + s1["right"] * half_w + lift1
			var or1: Vector3 = s1["pos"] + s1["right"] * full_half_w + lift1
			_add_quad_cw(target_st, ir0, ir1, or1, or0, s0["up"], s1["up"], 0.0, 1.0)
			_append_quad_cw(col_faces, ir0, ir1, or1, or0)
			
		var mi_ca := MeshInstance3D.new()
		mi_ca.name = "CurbPrimary"
		mi_ca.mesh = st_curb_a.commit()
		mi_ca.material_override = _make_curb_material(true)
		container.add_child(mi_ca)
		
		var mi_cb := MeshInstance3D.new()
		mi_cb.name = "CurbSecondary"
		mi_cb.mesh = st_curb_b.commit()
		mi_cb.material_override = _make_curb_material(false)
		container.add_child(mi_cb)
		
	# 3. FAIXA CENTRAL TRACEJADA
	var st_line := SurfaceTool.new()
	st_line.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(steps):
		if i % 2 != 0:
			continue
		var s0 := samples[i]
		var s1 := samples[i + 1]
		var w := 0.24
		var l0: Vector3 = s0["pos"] - s0["right"] * w + s0["up"] * 0.03
		var r0: Vector3 = s0["pos"] + s0["right"] * w + s0["up"] * 0.03
		var l1: Vector3 = s1["pos"] - s1["right"] * w + s1["up"] * 0.03
		var r1: Vector3 = s1["pos"] + s1["right"] * w + s1["up"] * 0.03
		_add_quad_cw(st_line, l0, l1, r1, r0, s0["up"], s1["up"], 0.0, 1.0)
	var line_mi := MeshInstance3D.new()
	line_mi.name = "CenterLine"
	line_mi.mesh = st_line.commit()
	line_mi.material_override = _make_center_line_material()
	container.add_child(line_mi)
	
	# 4. GUARDRAILS 3D SÓLIDOS
	if add_guardrails:
		var st_rail := SurfaceTool.new()
		st_rail.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rail_in: float = full_half_w + guardrail_margin
		var rail_out: float = rail_in + 0.35
		for i in range(steps):
			var s0 := samples[i]
			var s1 := samples[i + 1]
			var h0: Vector3 = s0["up"] * guardrail_height
			var h1: Vector3 = s1["up"] * guardrail_height
			
			# Esquerdo
			var lib0: Vector3 = s0["pos"] - s0["right"] * rail_in
			var lit0: Vector3 = lib0 + h0
			var lib1: Vector3 = s1["pos"] - s1["right"] * rail_in
			var lit1: Vector3 = lib1 + h1
			var lob0: Vector3 = s0["pos"] - s0["right"] * rail_out
			var lot0: Vector3 = lob0 + h0
			var lob1: Vector3 = s1["pos"] - s1["right"] * rail_out
			var lot1: Vector3 = lob1 + h1
			
			_add_quad_cw(st_rail, lit0, lit1, lib1, lib0, s0["right"], s1["right"], 0.0, 1.0)
			_add_quad_cw(st_rail, lot0, lot1, lit1, lit0, s0["up"], s1["up"], 0.0, 1.0)
			_add_quad_cw(st_rail, lob0, lob1, lot1, lot0, -s0["right"], -s1["right"], 0.0, 1.0)
			_append_quad_cw(col_faces, lit0, lit1, lib1, lib0)
			
			# Direito
			var rib0: Vector3 = s0["pos"] + s0["right"] * rail_in
			var rit0: Vector3 = rib0 + h0
			var rib1: Vector3 = s1["pos"] + s1["right"] * rail_in
			var rit1: Vector3 = rib1 + h1
			var rob0: Vector3 = s0["pos"] + s0["right"] * rail_out
			var rot0: Vector3 = rob0 + h0
			var rob1: Vector3 = s1["pos"] + s1["right"] * rail_out
			var rot1: Vector3 = rob1 + h1
			
			_add_quad_cw(st_rail, rib0, rib1, rit1, rit0, -s0["right"], -s1["right"], 0.0, 1.0)
			_add_quad_cw(st_rail, rit0, rit1, rot1, rot0, s0["up"], s1["up"], 0.0, 1.0)
			_add_quad_cw(st_rail, rot0, rot1, rob1, rob0, s0["right"], s1["right"], 0.0, 1.0)
			_append_quad_cw(col_faces, rib0, rib1, rit1, rit0)
			
		var rail_mi := MeshInstance3D.new()
		rail_mi.name = "Guardrails"
		rail_mi.mesh = st_rail.commit()
		rail_mi.material_override = _make_guardrail_material()
		container.add_child(rail_mi)
		
	# 5. POSTES RODOVIÁRIOS MODERNOS VIA MULTIMESH (ULTRA-OTIMIZADO: 3 DRAW CALLS PARA TODA A PISTA!)
	if add_light_poles and pole_spacing >= 8.0:
		var pole_transforms: Array[Transform3D] = []
		var arm_transforms: Array[Transform3D] = []
		var head_transforms: Array[Transform3D] = []
		
		var pole_offset: float = full_half_w + guardrail_margin + 0.65
		var d: float = 0.0
		var idx: int = 0
		while d < total_len - 4.0:
			var xf: Transform3D = bake_curve.sample_baked_with_rotation(d, true, true)
			var side_sign: float = -1.0 if (idx % 2 == 0) else 1.0
			var base_xf := xf
			base_xf.origin += xf.basis.x * (pole_offset * side_sign)
			
			pole_transforms.append(base_xf.translated_local(Vector3(0, 3.7, 0)))
			var arm_xf := base_xf.translated_local(Vector3(-1.1 * side_sign, 7.45, 0))
			arm_xf.basis = arm_xf.basis.rotated(arm_xf.basis.z, (PI * 0.42) * side_sign)
			arm_transforms.append(arm_xf)
			head_transforms.append(base_xf.translated_local(Vector3(-2.3 * side_sign, 7.72, 0)))
			d += pole_spacing
			idx += 1
			
		if not pole_transforms.is_empty():
			var steel_mat := StandardMaterial3D.new()
			steel_mat.albedo_color = Color(0.56, 0.59, 0.63)
			steel_mat.metallic = 0.72
			steel_mat.roughness = 0.36
			
			var head_mat := StandardMaterial3D.new()
			head_mat.albedo_color = Color(0.95, 0.94, 0.88)
			head_mat.emission_enabled = true
			head_mat.emission = Color(1.0, 0.95, 0.84)
			head_mat.emission_energy_multiplier = 2.0
			
			var m_pole := CylinderMesh.new()
			m_pole.top_radius = 0.085; m_pole.bottom_radius = 0.14; m_pole.height = 7.4; m_pole.radial_segments = 6; m_pole.rings = 1
			m_pole.material = steel_mat
			_spawn_fast_multimesh(container, "PolesShaft", m_pole, pole_transforms, false, 240.0)
			
			var m_arm := CylinderMesh.new()
			m_arm.top_radius = 0.055; m_arm.bottom_radius = 0.075; m_arm.height = 2.5; m_arm.radial_segments = 6; m_arm.rings = 1
			m_arm.material = steel_mat
			_spawn_fast_multimesh(container, "PolesArms", m_arm, arm_transforms, false, 220.0)
			
			var m_head := BoxMesh.new()
			m_head.size = Vector3(0.9, 0.16, 0.35)
			m_head.material = head_mat
			_spawn_fast_multimesh(container, "PolesHeads", m_head, head_transforms, false, 220.0)
		
	# 6. COLISÃO FÍSICA SÓLIDA (JOLT PHYSICS)
	var body := StaticBody3D.new()
	body.name = "TrackCollision"
	var col_shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(col_faces)
	col_shape.shape = concave
	body.add_child(col_shape)
	container.add_child(body)
	
	# 7. TERRENO 3D COM COLINAS + ÁRVORES & ROCHAS AO REDOR DA PISTA
	if generate_terrain:
		_build_surrounding_terrain_and_nature(container, samples, full_half_w + (guardrail_margin if add_guardrails else 0.0))

func _build_surrounding_terrain_and_nature(container: Node3D, samples: Array[Dictionary], road_clear_half_w: float) -> void:
	if samples.is_empty():
		return
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	for s in samples:
		var p: Vector3 = s["pos"]
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
		
	min_x -= terrain_margin
	max_x += terrain_margin
	min_z -= terrain_margin
	max_z += terrain_margin
	
	var span_x: float = max_x - min_x
	var span_z: float = max_z - min_z
	var q_terr := _get_runtime_quality()
	var max_grid: int = 20 if q_terr == 0 else (28 if q_terr == 1 else 38)
	var cell: float = clampf(maxf(span_x, span_z) / float(max_grid), 7.5, 22.0)
	var cols: int = clampi(int(ceil(span_x / cell)), 12, max_grid)
	var rows: int = clampi(int(ceil(span_z / cell)), 12, max_grid)
	var dx: float = span_x / float(cols)
	var dz: float = span_z / float(rows)
	
	var noise := FastNoiseLite.new()
	noise.seed = world_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.0085
	noise.fractal_octaves = 3
	
	# Pré-amostra pontos da pista com passo fino (a cada ~3m) para nunca falhar em cruzamentos/viadutos!
	var track_pts: PackedVector3Array = PackedVector3Array()
	for i in range(samples.size()):
		track_pts.append(samples[i]["pos"])
	
	var grid_verts: Array[Vector3] = []
	var grid_dists: PackedFloat32Array = PackedFloat32Array()
	grid_verts.resize((cols + 1) * (rows + 1))
	grid_dists.resize((cols + 1) * (rows + 1))
	
	var blend_start: float = road_clear_half_w + 4.0
	var blend_end: float = blend_start + 34.0
	var blend_end_sq: float = blend_end * blend_end
	var clear_sq: float = (blend_start + 4.0) * (blend_start + 4.0)
	
	for r in range(rows + 1):
		var wz: float = min_z + float(r) * dz
		for c in range(cols + 1):
			var wx: float = min_x + float(c) * dx
			var best_d2: float = INF
			var best_y: float = 0.0
			var lowest_nearby_y: float = INF
			var has_nearby: bool = false
			
			for tp in track_pts:
				var ddx: float = wx - tp.x
				var ddz: float = wz - tp.z
				var d2: float = ddx * ddx + ddz * ddz
				if d2 < best_d2:
					best_d2 = d2
					best_y = tp.y
				# Em cruzamentos (pista por cima de pista), SEMPRE escava pela pista MAIS BAIXA!
				if d2 < clear_sq:
					has_nearby = true
					if tp.y < lowest_nearby_y:
						lowest_nearby_y = tp.y
				elif not has_nearby and d2 < blend_end_sq:
					if tp.y < lowest_nearby_y:
						lowest_nearby_y = tp.y
						
			var dist_road: float = sqrt(best_d2)
			var ref_road_y: float = lowest_nearby_y if lowest_nearby_y < INF * 0.5 else best_y
			var road_base_y: float = ref_road_y - road_thickness - 0.25
			var t_blend: float = clampf((dist_road - blend_start) / (blend_end - blend_start), 0.0, 1.0)
			t_blend = t_blend * t_blend * (3.0 - 2.0 * t_blend) # smoothstep
			
			var n_val: float = noise.get_noise_2d(wx, wz) # -1..1
			var hill_y: float = (n_val * 0.65 + 0.35) * hill_height
			var edge_boost: float = clampf((dist_road - blend_end) / 90.0, 0.0, 1.0) * hill_height * 0.65
			var natural_y: float = minf(ref_road_y, 0.0) + hill_y + edge_boost - 0.6
			
			# Se a pista é uma ponte alta (ref_road_y > natural_y + 2.5), o terreno fica embaixo natural para os pilares apoiarem!
			var target_under_road_y: float = minf(road_base_y, natural_y) if (ref_road_y > natural_y + 2.5) else road_base_y
			var final_y: float = lerpf(target_under_road_y, natural_y, t_blend)
			
			var idx: int = r * (cols + 1) + c
			grid_verts[idx] = Vector3(wx, final_y, wz)
			grid_dists[idx] = dist_road
			
	var st_terr := SurfaceTool.new()
	st_terr.begin(Mesh.PRIMITIVE_TRIANGLES)
	var terr_col_faces := PackedVector3Array()
	
	var col_low := Color(0.16, 0.34, 0.14)
	var col_high := Color(0.22, 0.40, 0.17)
	var col_peak := Color(0.32, 0.34, 0.30)
	if theme == TrackTheme.TERRA_RALLY:
		col_low = Color(0.34, 0.25, 0.15)
		col_high = Color(0.45, 0.32, 0.18)
		col_peak = Color(0.54, 0.42, 0.28)
			
	for r in range(rows):
		for c in range(cols):
			var i00: int = r * (cols + 1) + c
			var i10: int = i00 + 1
			var i01: int = (r + 1) * (cols + 1) + c
			var i11: int = i01 + 1
			
			var v00: Vector3 = grid_verts[i00]
			var v10: Vector3 = grid_verts[i10]
			var v01: Vector3 = grid_verts[i01]
			var v11: Vector3 = grid_verts[i11]
			
			# Ordem CW olhando de +Y: (v00, v10, v11) e (v00, v11, v01)
			_add_terrain_tri(st_terr, v00, v10, v11, col_low, col_high, col_peak)
			_add_terrain_tri(st_terr, v00, v11, v01, col_low, col_high, col_peak)
			
			terr_col_faces.append(v00); terr_col_faces.append(v10); terr_col_faces.append(v11)
			terr_col_faces.append(v00); terr_col_faces.append(v11); terr_col_faces.append(v01)
			
	st_terr.generate_normals()
	st_terr.generate_tangents()
	var terr_mesh := st_terr.commit()
	
	var terr_mi := MeshInstance3D.new()
	terr_mi.name = "TerrainMesh"
	terr_mi.mesh = terr_mesh
	terr_mi.material_override = _make_terrain_material()
	if q_terr < 2:
		terr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	container.add_child(terr_mi)
	
	var terr_body := StaticBody3D.new()
	terr_body.name = "TerrainCollision"
	var terr_cs := CollisionShape3D.new()
	var terr_shape := ConcavePolygonShape3D.new()
	terr_shape.set_faces(terr_col_faces)
	terr_cs.shape = terr_shape
	terr_body.add_child(terr_cs)
	container.add_child(terr_body)
	
	if generate_trees and tree_density > 0.05:
		_scatter_nature_multimesh(container, grid_verts, grid_dists, road_clear_half_w + 7.0)
		
	if generate_bridge_pillars or add_underpass_lights:
		_build_bridge_pillars_and_underpass_lights(container, samples, track_pts, grid_verts, cols, rows, min_x, min_z, dx, dz, road_clear_half_w)

func _sample_terrain_height(wx: float, wz: float, grid_verts: Array[Vector3], cols: int, rows: int, min_x: float, min_z: float, dx: float, dz: float) -> float:
	var c: int = clampi(int(round((wx - min_x) / dx)), 0, cols)
	var r: int = clampi(int(round((wz - min_z) / dz)), 0, rows)
	return grid_verts[r * (cols + 1) + c].y

func _is_point_over_lower_road(px: float, py: float, pz: float, track_pts: PackedVector3Array, clearance_radius: float) -> bool:
	var r2: float = clearance_radius * clearance_radius
	for tp in track_pts:
		if tp.y < py - 2.2:
			var ddx: float = px - tp.x
			var ddz: float = pz - tp.z
			if (ddx * ddx + ddz * ddz) < r2:
				return true
	return false

func _build_bridge_pillars_and_underpass_lights(
	container: Node3D,
	samples: Array[Dictionary],
	track_pts: PackedVector3Array,
	grid_verts: Array[Vector3],
	cols: int,
	rows: int,
	min_x: float,
	min_z: float,
	dx: float,
	dz: float,
	road_clear_half_w: float
) -> void:
	var quality := _get_runtime_quality()
	var concrete_mat := _make_deck_material()
	var pillar_root := Node3D.new()
	pillar_root.name = "BridgePillarsAndLights"
	container.add_child(pillar_root)
	
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.96, 0.85)
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	
	var last_pillar_dist: float = -999.0
	var last_light_dist: float = -999.0
	var pillar_offset_x: float = road_width * 0.42
	var underpass_lights_spawned: int = 0
	var max_underpass_lights: int = 0 if quality == 0 else (4 if quality == 1 else 16)
	
	var cap_transforms: Array[Transform3D] = []
	var col_transforms: Array[Transform3D] = []
	var lamp_transforms: Array[Transform3D] = []
	
	for s in samples:
		var pos: Vector3 = s["pos"]
		var right: Vector3 = s["right"]
		var dist: float = s["dist"]
		var deck_bottom_y: float = pos.y - road_thickness
		var terr_y: float = _sample_terrain_height(pos.x, pos.z, grid_verts, cols, rows, min_x, min_z, dx, dz)
		var clearance: float = deck_bottom_y - terr_y
		
		# 1. ILUMINAÇÃO AUTOMÁTICA EMBAIXO DE VIADUTOS (batched MultiMesh + limite de OmniLights!)
		if add_underpass_lights and (dist - last_light_dist) >= 12.0:
			if _is_point_over_lower_road(pos.x, pos.y, pos.z, track_pts, road_clear_half_w + 2.0):
				last_light_dist = dist
				var fwd_v: Vector3 = s["fwd"] if s.has("fwd") else Vector3.FORWARD
				var lamp_b := Basis(right, Vector3.UP, -fwd_v).orthonormalized()
				lamp_transforms.append(Transform3D(lamp_b, Vector3(pos.x, deck_bottom_y - 0.08, pos.z)))
				if underpass_lights_spawned < max_underpass_lights:
					underpass_lights_spawned += 1
					var light := OmniLight3D.new()
					light.position = Vector3(pos.x, deck_bottom_y - 0.65, pos.z)
					light.light_color = Color(1.0, 0.94, 0.82)
					light.light_energy = 3.2
					light.omni_range = 18.0
					light.shadow_enabled = false
					pillar_root.add_child(light)
				
		# 2. PILARES DE CONCRETO PARA PONTES (BATCHED VIA MULTIMESH = 2 DRAW CALLS NO TOTAL!)
		if generate_bridge_pillars and clearance > 1.8 and (dist - last_pillar_dist) >= pillar_spacing:
			var left_p: Vector3 = pos - right * pillar_offset_x
			var right_p: Vector3 = pos + right * pillar_offset_x
			var left_blocked := _is_point_over_lower_road(left_p.x, pos.y, left_p.z, track_pts, road_clear_half_w + 1.5)
			var right_blocked := _is_point_over_lower_road(right_p.x, pos.y, right_p.z, track_pts, road_clear_half_w + 1.5)
			if left_blocked and right_blocked:
				continue
			last_pillar_dist = dist
			var fwd_v: Vector3 = s["fwd"] if s.has("fwd") else Vector3.FORWARD
			var cap_b := Basis(right, Vector3.UP, -fwd_v).orthonormalized()
			cap_transforms.append(Transform3D(cap_b, Vector3(pos.x, deck_bottom_y - 0.42, pos.z)))
			
			for side_info in [[left_p, left_blocked], [right_p, right_blocked]]:
				if side_info[1]:
					continue
				var sp_pos: Vector3 = side_info[0]
				var ground_y: float = _sample_terrain_height(sp_pos.x, sp_pos.z, grid_verts, cols, rows, min_x, min_z, dx, dz)
				var h: float = maxf((deck_bottom_y - 0.3) - (ground_y - 2.0), 2.0)
				var col_center := Vector3(sp_pos.x, (deck_bottom_y - 0.3) - h * 0.5, sp_pos.z)
				col_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, h, 1.0)), col_center))
				
				var col_body := StaticBody3D.new()
				col_body.position = col_center
				var cs := CollisionShape3D.new()
				var cs_cyl := CylinderShape3D.new()
				cs_cyl.radius = 0.82
				cs_cyl.height = h
				cs.shape = cs_cyl
				col_body.add_child(cs)
				pillar_root.add_child(col_body)

	var draw_dist: float = 175.0 if quality == 0 else (240.0 if quality == 1 else 420.0)
	var bridge_shadows: bool = (quality >= 2)
	if not cap_transforms.is_empty():
		var cap_box := BoxMesh.new()
		cap_box.size = Vector3(road_width + 1.2, 0.85, 1.5)
		cap_box.material = concrete_mat
		_spawn_fast_multimesh(pillar_root, "BridgeCapsMM", cap_box, cap_transforms, bridge_shadows, draw_dist)
	if not col_transforms.is_empty():
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.72
		cyl.bottom_radius = 0.88
		cyl.height = 1.0
		cyl.radial_segments = 8 if quality == 0 else 12
		cyl.rings = 1
		cyl.material = concrete_mat
		_spawn_fast_multimesh(pillar_root, "BridgeColumnsMM", cyl, col_transforms, bridge_shadows, draw_dist)
	if not lamp_transforms.is_empty():
		var fbox := BoxMesh.new()
		fbox.size = Vector3(road_width * 0.55, 0.16, 0.55)
		fbox.material = lamp_mat
		_spawn_fast_multimesh(pillar_root, "UnderpassLampsMM", fbox, lamp_transforms, false, draw_dist)

func _add_terrain_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, c_low: Color, c_high: Color, c_peak: Color) -> void:
	for v in [a, b, c]:
		var h_norm: float = clampf((v.y + 2.0) / maxf(hill_height + 4.0, 6.0), 0.0, 1.0)
		var col: Color = c_low.lerp(c_high, clampf(h_norm * 1.4, 0.0, 1.0))
		if h_norm > 0.72:
			col = col.lerp(c_peak, clampf((h_norm - 0.72) / 0.28, 0.0, 1.0))
		st.set_uv(Vector2(v.x * 0.075, v.z * 0.075))
		st.set_color(col)
		st.add_vertex(v)

func _scatter_nature_multimesh(container: Node3D, grid_verts: Array[Vector3], grid_dists: PackedFloat32Array, min_road_dist: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 1337
	
	# 1. Coleta TODOS os pontos válidos do terreno fora da pista e EMBARALHA (Fisher-Yates)
	#    para distribuir a floresta uniformemente em 360° ao redor de toda a pista!
	var valid_indices: Array[int] = []
	for i in range(grid_verts.size()):
		if grid_dists[i] >= min_road_dist:
			valid_indices.append(i)
	if valid_indices.is_empty():
		return
	for i in range(valid_indices.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = valid_indices[i]
		valid_indices[i] = valid_indices[j]
		valid_indices[j] = tmp
		
	var quality := _get_runtime_quality()
	var pine_buckets: Array[Array] = [[], [], []]
	var celeron_tree_transforms: Array[Transform3D] = []
	var shrub_transforms: Array[Transform3D] = []
	var rock_transforms: Array[Transform3D] = []
	
	var base_tree_cap: float = 95.0 if quality == 0 else (160.0 if quality == 1 else 360.0)
	var max_trees: int = clampi(int(base_tree_cap * tree_density), 0, 520)
	var max_shrubs: int = 0 if quality == 0 else (50 if quality == 1 else 200)
	var max_rocks: int = 20 if quality == 0 else (35 if quality == 1 else 80)
	var total_trees: int = 0
	
	for vi in valid_indices:
		var base_p: Vector3 = grid_verts[vi]
		if total_trees < max_trees:
			var p := base_p + Vector3(rng.randf_range(-4.5, 4.5), -0.35, rng.randf_range(-4.5, 4.5))
			var s: float = rng.randf_range(1.0, 1.55) if quality == 0 else rng.randf_range(2.2, 3.8)
			var h_s: float = s * rng.randf_range(0.92, 1.25)
			var rot_y: float = rng.randf_range(0.0, TAU)
			var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(s, h_s, s))
			if quality == 0:
				celeron_tree_transforms.append(Transform3D(basis, p))
			else:
				var bucket_idx: int = rng.randi_range(0, 2)
				pine_buckets[bucket_idx].append(Transform3D(basis, p))
			total_trees += 1
			
		if shrub_transforms.size() < max_shrubs and rng.randf() < 0.25 * tree_density:
			var sp := base_p + Vector3(rng.randf_range(-3.8, 3.8), -0.18, rng.randf_range(-3.8, 3.8))
			var ss: float = rng.randf_range(1.1, 2.2)
			var sb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ss, ss * 0.68, ss))
			shrub_transforms.append(Transform3D(sb, sp))
			
		if rock_transforms.size() < max_rocks and rng.randf() < 0.10:
			var rp := base_p + Vector3(rng.randf_range(-3.2, 3.2), -0.25, rng.randf_range(-3.2, 3.2))
			var rs: float = rng.randf_range(0.9, 2.3)
			var rb := Basis.from_euler(Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(0.0, TAU), rng.randf_range(-0.25, 0.25)))
			rb = rb.scaled(Vector3(rs, rs * rng.randf_range(0.55, 0.9), rs))
			rock_transforms.append(Transform3D(rb, rp))
			
	if quality == 0:
		# MODO CELERON: Árvores low-poly sólidas (1 único Draw Call, ZERO alpha-scissor discard, ZERO sombra!)
		if not celeron_tree_transforms.is_empty():
			var canopy_mesh := _build_merged_pine_canopy_mesh()
			_spawn_fast_multimesh(container, "ForestPineFast", canopy_mesh, celeron_tree_transforms, false, 155.0)
			var trunk_mesh := CylinderMesh.new()
			trunk_mesh.top_radius = 0.26; trunk_mesh.bottom_radius = 0.42; trunk_mesh.height = 3.2; trunk_mesh.radial_segments = 5; trunk_mesh.rings = 1
			var tmat := StandardMaterial3D.new()
			tmat.albedo_color = Color(0.32, 0.20, 0.12)
			tmat.roughness = 0.95
			trunk_mesh.material = tmat
			var trunk_xforms: Array[Transform3D] = []
			for tx in celeron_tree_transforms:
				trunk_xforms.append(tx.translated_local(Vector3(0.0, 1.5, 0.0)))
			_spawn_fast_multimesh(container, "ForestTrunksFast", trunk_mesh, trunk_xforms, false, 150.0)
	else:
		# Materiais dos pinheiros FBX (sem normal map no modo Leve e sem sombra nas árvores no modo Leve!)
		var bark_mat := StandardMaterial3D.new()
		bark_mat.albedo_texture = _load_tex_safe("res://assets/realistic/textures/bark/Diffuse.jpg")
		if quality >= 2:
			bark_mat.normal_texture = _load_tex_safe("res://assets/realistic/textures/bark/nor_gl.jpg")
			bark_mat.normal_enabled = bark_mat.normal_texture != null
		bark_mat.albedo_color = Color(0.36, 0.22, 0.13, 1.0)
		bark_mat.roughness = 0.95
		bark_mat.metallic = 0.0
		
		var leaves_mat := StandardMaterial3D.new()
		leaves_mat.albedo_texture = _load_tex_safe("res://assets/realistic/models/pine_trees/textures/PineTree_Leaves.png")
		leaves_mat.albedo_color = Color(0.13, 0.32, 0.14)
		leaves_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		leaves_mat.alpha_scissor_threshold = 0.45
		leaves_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		leaves_mat.roughness = 0.88
		
		var pine_paths: Array[String] = [
			"res://assets/realistic/models/pine_trees/PineTree_1.fbx",
			"res://assets/realistic/models/pine_trees/PineTree_2.fbx",
			"res://assets/realistic/models/pine_trees/PineTree_3.fbx"
		]
		var tree_shadows: bool = (quality >= 2)
		var tree_dist: float = 195.0 if quality == 1 else 320.0
		for b_idx in range(3):
			var xforms: Array[Transform3D] = []
			for t in pine_buckets[b_idx]:
				xforms.append(t as Transform3D)
			if xforms.is_empty():
				continue
			_spawn_pine_fbx_multimesh(container, "ForestPine_%d" % (b_idx + 1), pine_paths[b_idx], xforms, bark_mat, leaves_mat, tree_shadows, tree_dist)
		
	# Arbustos Low-Poly (1 Draw Call, sem sombra)
	if not shrub_transforms.is_empty():
		var bush_mesh := SphereMesh.new()
		bush_mesh.radius = 0.95
		bush_mesh.height = 1.4
		bush_mesh.radial_segments = 6
		bush_mesh.rings = 3
		var bush_mat := StandardMaterial3D.new()
		bush_mat.albedo_color = Color(0.14, 0.30, 0.13)
		bush_mat.roughness = 0.95
		bush_mesh.material = bush_mat
		_spawn_fast_multimesh(container, "ForestShrubs", bush_mesh, shrub_transforms, false, 160.0)
		
	# Rochas Low-Poly com textura PBR real (1 Draw Call, sem sombra)
	if not rock_transforms.is_empty():
		var rock_mesh := SphereMesh.new()
		rock_mesh.radius = 1.0
		rock_mesh.height = 1.5
		rock_mesh.radial_segments = 6
		rock_mesh.rings = 3
		var rock_mat := StandardMaterial3D.new()
		rock_mat.albedo_texture = _load_tex_safe("res://assets/realistic/textures/concrete/Diffuse.jpg")
		rock_mat.albedo_color = Color(0.55, 0.56, 0.58)
		rock_mat.roughness = 0.94
		rock_mesh.material = rock_mat
		_spawn_fast_multimesh(container, "ForestRocks", rock_mesh, rock_transforms, false, 180.0)

func _spawn_pine_fbx_multimesh(container: Node3D, node_name: String, fbx_path: String, transforms: Array[Transform3D], bark_mat: Material, leaves_mat: Material, cast_shadows: bool = false, max_dist: float = 200.0) -> void:
	var packed := _load_scene_safe(fbx_path)
	if not packed:
		return
	var temp := packed.instantiate()
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(temp, meshes)
	for m_idx in range(meshes.size()):
		var mi := meshes[m_idx]
		if not mi.mesh:
			continue
		var mesh_copy: Mesh = mi.mesh.duplicate(true) as Mesh
		for s_idx in range(mesh_copy.get_surface_count()):
			var surf_mat := mesh_copy.surface_get_material(s_idx)
			var m_name := surf_mat.resource_name.to_lower() if surf_mat else ""
			if s_idx == 0 or m_name.contains("bark") or m_name.contains("trunk"):
				mesh_copy.surface_set_material(s_idx, bark_mat)
			else:
				mesh_copy.surface_set_material(s_idx, leaves_mat)
		_spawn_fast_multimesh(container, "%s_%d" % [node_name, m_idx], mesh_copy, transforms, cast_shadows, max_dist)
	temp.free()

func _build_merged_pine_canopy_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers: Array[Dictionary] = [
		{"y": 3.5, "r": 2.6, "h": 3.2, "col": Color(0.09, 0.24, 0.11)},
		{"y": 5.5, "r": 1.95, "h": 3.0, "col": Color(0.12, 0.29, 0.13)},
		{"y": 7.4, "r": 1.25, "h": 2.6, "col": Color(0.15, 0.34, 0.16)}
	]
	for td in tiers:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.04
		cone.bottom_radius = td["r"]
		cone.height = td["h"]
		cone.radial_segments = 6
		cone.rings = 1
		var arrays := cone.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var y_off := Vector3(0, td["y"], 0)
		var col: Color = td["col"]
		for idx in indices:
			st.set_color(col)
			st.set_normal(norms[idx])
			st.add_vertex(verts[idx] + y_off)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mesh.surface_set_material(0, mat)
	return mesh

func _spawn_fast_multimesh(container: Node3D, node_name: String, mesh: Mesh, transforms: Array[Transform3D], cast_shadows: bool, max_dist: float) -> void:
	if transforms.is_empty() or not mesh:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = max_dist
	container.add_child(mmi)

func _add_multimesh_from_gltf(container: Node3D, node_name: String, gltf_path: String, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var packed := _load_scene_safe(gltf_path)
	if not packed:
		return
	var temp := packed.instantiate()
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(temp, meshes)
	
	for m_idx in range(meshes.size()):
		var mi := meshes[m_idx]
		if not mi.mesh:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mi.mesh
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i] * mi.transform)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d" % [node_name, m_idx]
		mmi.multimesh = mm
		if mi.material_override:
			mmi.material_override = mi.material_override
		container.add_child(mmi)
	temp.free()

func _collect_meshes(n: Node, out_list: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out_list.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out_list)

func _load_scene_safe(res_path: String) -> PackedScene:
	if ResourceLoader.exists(res_path):
		var res = load(res_path)
		if res is PackedScene:
			return res as PackedScene
	return null

func _load_tex_safe(res_path: String) -> Texture2D:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	if ResourceLoader.exists(res_path):
		var res = ResourceLoader.load(res_path, "Texture2D", ResourceLoader.CACHE_MODE_REUSE)
		if res is Texture2D:
			return res as Texture2D
	var img := Image.load_from_file(abs_path)
	if img and not img.is_empty():
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return null

func _add_quad_cw(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n_start: Vector3, n_end: Vector3, v0: float, v1: float) -> void:
	st.set_normal(n_start); st.set_uv(Vector2(0, v0)); st.add_vertex(a)
	st.set_normal(n_end);   st.set_uv(Vector2(0, v1)); st.add_vertex(b)
	st.set_normal(n_end);   st.set_uv(Vector2(1, v1)); st.add_vertex(c)
	
	st.set_normal(n_start); st.set_uv(Vector2(0, v0)); st.add_vertex(a)
	st.set_normal(n_end);   st.set_uv(Vector2(1, v1)); st.add_vertex(c)
	st.set_normal(n_start); st.set_uv(Vector2(1, v0)); st.add_vertex(d)

func _append_quad_cw(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append(a); faces.append(b); faces.append(c)
	faces.append(a); faces.append(c); faces.append(d)

func _make_road_material() -> StandardMaterial3D:
	var quality := _get_runtime_quality()
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = _load_tex_safe("res://assets/realistic/textures/asphalt/Diffuse.jpg")
	if quality >= 2:
		m.normal_texture = _load_tex_safe("res://assets/realistic/textures/asphalt/nor_gl.jpg")
		m.normal_enabled = m.normal_texture != null
		m.normal_scale = 1.15
		m.roughness_texture = _load_tex_safe("res://assets/realistic/textures/asphalt/Rough.jpg")
	m.uv1_scale = Vector3(2.2, 2.2, 1.0)
	match theme:
		TrackTheme.ASFALTO_CLASSICO:
			m.albedo_color = Color(0.82, 0.84, 0.86, 1.0)
			m.roughness = 0.88
		TrackTheme.MONTANHA_TOUGE:
			m.albedo_color = Color(0.72, 0.74, 0.76, 1.0)
			m.roughness = 0.86
		TrackTheme.TERRA_RALLY:
			m.albedo_texture = _load_tex_safe("res://assets/realistic/textures/terrain/Diffuse.jpg")
			if quality >= 2:
				m.normal_texture = _load_tex_safe("res://assets/realistic/textures/terrain/nor_gl.jpg")
			m.albedo_color = Color(0.74, 0.58, 0.42, 1.0)
			m.roughness = 0.96
	return m

func _make_terrain_material() -> StandardMaterial3D:
	var quality := _get_runtime_quality()
	var m := StandardMaterial3D.new()
	if quality >= 1:
		m.albedo_texture = _load_tex_safe("res://assets/realistic/textures/terrain/Diffuse.jpg")
	else:
		m.vertex_color_use_as_albedo = true
	if quality >= 2:
		m.normal_texture = _load_tex_safe("res://assets/realistic/textures/terrain/nor_gl.jpg")
		m.normal_enabled = m.normal_texture != null
		m.normal_scale = 1.25
		m.roughness_texture = _load_tex_safe("res://assets/realistic/textures/terrain/Rough.jpg")
	m.roughness = 0.95
	match theme:
		TrackTheme.TERRA_RALLY:
			m.albedo_color = Color(0.84, 0.70, 0.54, 1.0) if quality >= 1 else Color.WHITE
		_:
			m.albedo_color = Color(0.54, 0.72, 0.46, 1.0) if quality >= 1 else Color.WHITE
	return m

func _make_deck_material() -> StandardMaterial3D:
	var quality := _get_runtime_quality()
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if quality >= 1:
		m.albedo_texture = _load_tex_safe("res://assets/realistic/textures/concrete/Diffuse.jpg")
	if quality >= 2:
		m.normal_texture = _load_tex_safe("res://assets/realistic/textures/concrete/nor_gl.jpg")
		m.normal_enabled = m.normal_texture != null
		m.roughness_texture = _load_tex_safe("res://assets/realistic/textures/concrete/Rough.jpg")
	m.uv1_scale = Vector3(1.5, 1.5, 1.0)
	m.albedo_color = Color(0.76, 0.78, 0.80, 1.0) if quality >= 1 else Color(0.54, 0.56, 0.59, 1.0)
	m.roughness = 0.88
	return m

func _make_curb_material(is_primary: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.85
	match theme:
		TrackTheme.ASFALTO_CLASSICO:
			m.albedo_color = Color(0.76, 0.14, 0.14) if is_primary else Color(0.86, 0.86, 0.85)
		TrackTheme.MONTANHA_TOUGE:
			m.albedo_color = Color(0.42, 0.44, 0.46) if is_primary else Color(0.55, 0.56, 0.58)
		TrackTheme.TERRA_RALLY:
			m.albedo_color = Color(0.68, 0.52, 0.24) if is_primary else Color(0.32, 0.26, 0.18)
	return m

func _make_center_line_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.85
	match theme:
		TrackTheme.ASFALTO_CLASSICO:
			m.albedo_color = Color(0.88, 0.88, 0.86)
		TrackTheme.MONTANHA_TOUGE:
			m.albedo_color = Color(0.88, 0.68, 0.14)
		TrackTheme.TERRA_RALLY:
			m.albedo_color = Color(0.82, 0.68, 0.28)
	return m

func _make_guardrail_material() -> StandardMaterial3D:
	var quality := _get_runtime_quality()
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if quality >= 1:
		m.albedo_texture = _load_tex_safe("res://assets/realistic/textures/concrete/Diffuse.jpg")
	if quality >= 2:
		m.normal_texture = _load_tex_safe("res://assets/realistic/textures/concrete/nor_gl.jpg")
		m.normal_enabled = m.normal_texture != null
		m.roughness_texture = _load_tex_safe("res://assets/realistic/textures/concrete/Rough.jpg")
	match theme:
		TrackTheme.ASFALTO_CLASSICO:
			m.albedo_color = Color(0.82, 0.84, 0.87)
			m.metallic = 0.30
			m.roughness = 0.55
		TrackTheme.MONTANHA_TOUGE:
			m.albedo_color = Color(0.70, 0.73, 0.77)
			m.metallic = 0.55
			m.roughness = 0.42
		TrackTheme.TERRA_RALLY:
			m.albedo_color = Color(0.52, 0.38, 0.24)
			m.roughness = 0.90
	return m

func _make_lamp_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.96, 0.85)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.95, 0.80)
	m.emission_energy_multiplier = 2.2
	return m
