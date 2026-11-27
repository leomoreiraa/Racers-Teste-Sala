class_name TrackMinimap
extends Control

## Minimapa Dinâmico gerado automaticamente a partir da pista (TrackSpline) criada pelo aluno!
## Mostra o traçado exato, a linha de largada, os checkpoints e a seta do carro em tempo real.

@export var road_color: Color = Color(0.92, 0.96, 1.0, 0.95)
@export var road_outline_color: Color = Color(0.02, 0.03, 0.06, 0.9)
@export var start_color: Color = Color(0.83, 1.0, 0.0, 1.0)
@export var car_color: Color = Color(1.0, 0.18, 0.36, 1.0)
@export var checkpoint_color: Color = Color(0.0, 0.90, 1.0, 1.0)
@export var checkpoint_done_color: Color = Color(0.22, 0.98, 0.35, 1.0)
@export var draw_background_card: bool = true

var _world_points: PackedVector2Array = PackedVector2Array()
var _cached_map_pts: PackedVector2Array = PackedVector2Array()
var _cached_map_size: Vector2 = Vector2.ZERO
var _redraw_accum: float = 0.0
var _is_closed: bool = false
var _bounds_min: Vector2 = Vector2(-50, -50)
var _bounds_max: Vector2 = Vector2(50, 50)

var _car: Node3D = null
var _bot_cars: Array[Dictionary] = [] # { "node": Node3D, "color": Color }
var _start_pos_2d: Vector2 = Vector2.ZERO
var _has_start: bool = false
var _checkpoints: Array[Dictionary] = [] # { "pos": Vector2, "index": int, "passed": bool }

func set_bot_cars(bots: Array[Dictionary]) -> void:
	_bot_cars = bots
	queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup_live(spline: TrackSpline, car_node: Node3D, start_line: Node3D = null, cp_nodes: Array[TrackCheckpoint] = []) -> void:
	_car = car_node
	_world_points.clear()
	_checkpoints.clear()
	_has_start = false
	
	if spline and spline.curve and spline.curve.point_count >= 2:
		_extract_from_curve(spline.curve, spline.global_transform, spline.closed_loop)
	elif car_node:
		_world_points.append(Vector2(car_node.global_position.x, car_node.global_position.z))
		_recompute_bounds()
		
	if start_line:
		_start_pos_2d = Vector2(start_line.global_position.x, start_line.global_position.z)
		_has_start = true
	elif not _world_points.is_empty():
		_start_pos_2d = _world_points[0]
		_has_start = true
		
	for cp in cp_nodes:
		if cp:
			_checkpoints.append({
				"pos": Vector2(cp.global_position.x, cp.global_position.z),
				"index": cp.checkpoint_index,
				"passed": false
			})
	queue_redraw()

## Carrega apenas o contorno da pista de um arquivo .tscn (para mostrar no card do Menu Principal!)
func setup_preview_from_scene(scene_path: String, accent: Color = Color(0.0, 0.90, 1.0, 1.0)) -> void:
	draw_background_card = false
	road_color = accent
	_world_points.clear()
	_has_start = false
	if not ResourceLoader.exists(scene_path):
		return
	var packed = load(scene_path)
	if packed is PackedScene:
		var inst: Node = (packed as PackedScene).instantiate()
		var spline := _find_spline(inst)
		if spline and spline.curve and spline.curve.point_count >= 2:
			_extract_from_curve(spline.curve, Transform3D.IDENTITY, spline.closed_loop)
			if not _world_points.is_empty():
				_start_pos_2d = _world_points[0]
				_has_start = true
		inst.free()
	queue_redraw()

func mark_checkpoint_passed(cp_index: int) -> void:
	for cp in _checkpoints:
		if cp["index"] == cp_index:
			cp["passed"] = true
	queue_redraw()

func reset_checkpoints() -> void:
	for cp in _checkpoints:
		cp["passed"] = false
	queue_redraw()

func _find_spline(node: Node) -> TrackSpline:
	if node is TrackSpline:
		return node as TrackSpline
	for c in node.get_children():
		var found := _find_spline(c)
		if found:
			return found
	return null

func _extract_from_curve(c: Curve3D, xform: Transform3D, closed: bool) -> void:
	_is_closed = closed
	var bake: Curve3D = c.duplicate()
	if closed and bake.point_count >= 3:
		var p0 := bake.get_point_position(0)
		var pn := bake.get_point_position(bake.point_count - 1)
		if p0.distance_to(pn) > 0.25:
			bake.add_point(p0, bake.get_point_in(0), bake.get_point_out(0))
	var total_len: float = bake.get_baked_length()
	if total_len < 1.0:
		return
	var count: int = clampi(int(total_len / 2.5), 24, 180)
	for i in range(count + 1):
		var d: float = (float(i) / float(count)) * total_len
		var wp: Vector3 = xform * bake.sample_baked(d, true)
		_world_points.append(Vector2(wp.x, wp.z))
	_recompute_bounds()

func _recompute_bounds() -> void:
	if _world_points.is_empty():
		return
	var min_v := Vector2(INF, INF)
	var max_v := Vector2(-INF, -INF)
	for p in _world_points:
		min_v = min_v.min(p)
		max_v = max_v.max(p)
	var sz := max_v - min_v
	if sz.x < 10.0:
		min_v.x -= 10.0; max_v.x += 10.0
	if sz.y < 10.0:
		min_v.y -= 10.0; max_v.y += 10.0
	_bounds_min = min_v
	_bounds_max = max_v

func _process(delta: float) -> void:
	if _car != null:
		_redraw_accum += delta
		if _redraw_accum >= 0.05: # 20 Hz suave (3x menos custo de CPU 2D!)
			_redraw_accum = 0.0
			queue_redraw()

func _world_to_map(wp: Vector2) -> Vector2:
	var pad: float = 18.0
	var avail: Vector2 = size - Vector2(pad * 2.0, pad * 2.0)
	if avail.x <= 4.0 or avail.y <= 4.0:
		return size * 0.5
	var span: Vector2 = _bounds_max - _bounds_min
	var scale_f: float = minf(avail.x / maxf(span.x, 1.0), avail.y / maxf(span.y, 1.0))
	var drawn_size: Vector2 = span * scale_f
	var offset: Vector2 = (size - drawn_size) * 0.5
	return offset + (wp - _bounds_min) * scale_f

func _draw() -> void:
	if draw_background_card:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.04, 0.05, 0.08, 0.80), true)
		draw_rect(rect, Color(0.0, 0.90, 1.0, 0.45), false, 1.5)
		
	if _world_points.size() >= 2:
		if _cached_map_size != size or _cached_map_pts.size() != _world_points.size():
			_cached_map_size = size
			_cached_map_pts.resize(_world_points.size())
			for i in range(_world_points.size()):
				_cached_map_pts[i] = _world_to_map(_world_points[i])
			
		# Sombra/contorno escuro do asfalto
		draw_polyline(_cached_map_pts, road_outline_color, 9.0, true)
		# Traçado luminoso da pista
		draw_polyline(_cached_map_pts, road_color, 4.5, true)
		
	# Marcação da Largada
	if _has_start:
		var sp := _world_to_map(_start_pos_2d)
		draw_circle(sp, 5.5, Color(0.02, 0.03, 0.05, 1.0))
		draw_circle(sp, 3.8, start_color)
		
	# Checkpoints
	for cp in _checkpoints:
		var cp_p := _world_to_map(cp["pos"])
		var col := checkpoint_done_color if cp["passed"] else checkpoint_color
		draw_circle(cp_p, 4.2, Color(0.02, 0.03, 0.05, 1.0))
		draw_circle(cp_p, 2.8, col)
		
	# Marcadores dos Bots de Corrida (Drivatars)
	for b in _bot_cars:
		var bn: Node3D = b.get("node", null)
		if bn and is_instance_valid(bn):
			var bp := _world_to_map(Vector2(bn.global_position.x, bn.global_position.z))
			var bcol: Color = b.get("color", Color(0.0, 0.88, 1.0, 1.0))
			draw_circle(bp, 5.2, Color(0.02, 0.03, 0.06, 0.95))
			draw_circle(bp, 3.6, bcol)
			draw_arc(bp, 4.6, 0.0, TAU, 16, Color(1.0, 1.0, 1.0, 0.72), 1.1, true)
		
	# Seta direcional do Carro em tempo real
	if _car and is_instance_valid(_car):
		var c_pos := _world_to_map(Vector2(_car.global_position.x, _car.global_position.z))
		var fwd3: Vector3 = -_car.global_transform.basis.z
		var angle: float = atan2(fwd3.z, fwd3.x)
		var dir := Vector2(cos(angle), sin(angle))
		var right := Vector2(-dir.y, dir.x)
		
		var tip := c_pos + dir * 9.5
		var back_l := c_pos - dir * 6.0 - right * 5.5
		var back_r := c_pos - dir * 6.0 + right * 5.5
		var tri := PackedVector2Array([tip, back_r, back_l])
		draw_colored_polygon(tri, car_color)
		draw_polyline(PackedVector2Array([tip, back_r, back_l, tip]), Color.WHITE, 1.5, true)
