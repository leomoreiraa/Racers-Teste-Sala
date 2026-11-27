class_name RaceTrackController
extends "res://scenes/game/game.gd"

## Controlador universal de corridas com Bots de Corrida (Drivatars), HUD Motorsport estilo Forza
## e Finalização Cinematográfica estilo Forza Horizon que leva à Seleção de Pista após as estatísticas!

@export_group("Regras da Corrida")
@export var track_title: String = "CIRCUITO CUSTOMIZADO"
@export_range(1, 20, 1) var total_laps: int = 3
@export var show_race_hud: bool = true
@export var initial_weather: WeatherController.WeatherType = WeatherController.WeatherType.ENSOLARADO

@export_group("Bots de Corrida (Drivatars)")
@export var enable_bots: bool = true
@export_range(0, 11, 1) var default_bot_count: int = 5

const DRIFT_CAR_SCENE_PATH := "res://scenes/car/drift_car.tscn"
const BOT_DRIVER_NAMES: Array[String] = [
	"M. TAKAHASHI",
	"L. ROSSI",
	"K. VANCE",
	"R. SILVA",
	"S. KOVACS",
	"A. MOREIRA",
	"J. SATO",
	"E. VERSTAPPEN",
	"N. LINDQVIST",
	"C. MENDEZ",
	"D. PETROV"
]
const BOT_PAINT_PALETTE: Array[Color] = [
	Color(0.0, 0.86, 1.0, 1.0),   # Horizon Cyan
	Color(1.0, 0.46, 0.08, 1.0),  # Solar Orange
	Color(0.75, 1.0, 0.05, 1.0),  # Acid Lime
	Color(0.66, 0.16, 0.98, 1.0), # Ultra Violet
	Color(0.12, 0.42, 0.98, 1.0), # Racing Blue
	Color(1.0, 0.78, 0.12, 1.0),  # Racing Yellow
	Color(0.96, 0.14, 0.46, 1.0), # Hot Magenta
	Color(0.94, 0.96, 0.99, 1.0), # Pearl White
	Color(0.14, 0.88, 0.56, 1.0), # Emerald Mint
	Color(0.95, 0.20, 0.18, 1.0), # Crimson
	Color(0.22, 0.24, 0.30, 1.0)  # Stealth Gunmetal
]

var weather_ctrl: WeatherController = null
var start_line: StartLine = null
var track_spline: TrackSpline = null
var checkpoints: Array[TrackCheckpoint] = []
var passed_checkpoints: Dictionary = {}

# Dados da pista pré-amostrados para IA, grid e progresso
var _track_race_data: Dictionary = {}
var _start_spline_dist: float = 8.0
var _track_total_length: float = 100.0

# Corredores (Jogador + Bots + Jogadores Remotos LAN)
var _racers: Array[Dictionary] = []
var _bot_cars: Array[RigidBody3D] = []
var _remote_cars: Dictionary = {} # net_id (int) -> RemoteLanCar
var _net_racers: Dictionary = {}  # net_id (int) -> racer Dictionary
var _player_racer: Dictionary = {}
var _player_autopilot: RaceBotAI = null

# Estado de Multiplayer LAN Local (até 12 jogadores)
var _is_lan_race: bool = false
var _lan_mgr: Node = null
var _lan_car_sync_accum: float = 0.0
var _lan_prog_sync_accum: float = 0.0
var _waiting_lan_sync: bool = false

# Estado da Corrida e Contagem Regressiva
var current_lap: int = 1
var race_finished: bool = false
var race_started: bool = false
var _countdown_active: bool = false
var _countdown_timer: float = 0.0
var _countdown_last_sec: int = 4
var lap_time: float = 0.0
var total_time: float = 0.0
var best_lap_time: float = -1.0
var _start_line_cooldown: float = 2.0

# Estatísticas da Corrida do Jogador (Forza Telemetry)
var _stat_top_speed_kmh: float = 0.0
var _stat_speed_sum: float = 0.0
var _stat_speed_samples: int = 0
var _stat_drift_time: float = 0.0
var _stat_max_drift_angle: float = 0.0
var _stat_drift_score: float = 0.0

# Sequência de Finalização Forza (Slow-mo + Câmera Orbital Cinematográfica)
var _finish_overlay: RaceFinishOverlay = null
var _finish_elapsed_real: float = 0.0
var _finish_cam_angle: float = 0.45
var _sfx_helper: Node = null

# Elementos do HUD Motorsport AAA (100% Responsivo)
var _hud_root: MarginContainer = null
var _hud_lap_card: PanelContainer = null
var _hud_mini_lb: PanelContainer = null
var _hud_map_card: Control = null
var _hud_keys_card: PanelContainer = null
var _hud_extra_keycaps: Array[Control] = []
var minimap: TrackMinimap = null
var speedo: MotorsportSpeedometer = null
var lbl_position: Label = null
var lbl_position_total: Label = null
var lbl_lap: Label = null
var lbl_time: Label = null
var lbl_best: Label = null
var lbl_banner: Label = null
var lbl_weather: Label = null
var _mini_lb_rows: Array[Label] = []
var _banner_timer: float = 0.0
var _hud_text_accum: float = 0.0
var _last_hud_pos: int = -1
var _last_hud_lap: int = -1

func _ready() -> void:
	Engine.time_scale = 1.0
	_init_sfx_helper()
	_lan_mgr = get_node_or_null("/root/LanManager")
	_is_lan_race = (_lan_mgr != null and bool(_lan_mgr.is_lan_active))

	_discover_track_elements()
	_prepare_track_race_data()
	if _is_lan_race:
		_setup_lan_grid_and_players()
	else:
		_setup_starting_grid_and_bots()

	super._ready()
	_setup_weather_system()
	_apply_weather_to_bots()

	if show_race_hud:
		_build_modern_race_hud()
		_update_weather_hud_label()
		_sync_minimap_bots()

	if _is_lan_race:
		_connect_lan_race_signals()
		_waiting_lan_sync = true
		_set_all_cars_locked(true)
		_show_banner("AGUARDANDO JOGADORES LAN...", UIThemeHelper.COL_ACCENT_CYAN, 6.0)
		_lan_mgr.notify_race_scene_loaded()
	else:
		_begin_start_countdown()

func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_disconnect_lan_race_signals()

func _init_sfx_helper() -> void:
	var sm_script = load("res://scripts/sound_manager.gd")
	if sm_script:
		_sfx_helper = sm_script.new()
		add_child(_sfx_helper)

func _prepare_track_race_data() -> void:
	_track_race_data = {}
	_start_spline_dist = 8.0
	_track_total_length = 100.0
	if not track_spline:
		return
	_track_race_data = track_spline.build_race_samples(3.0)
	if _track_race_data.is_empty():
		return
	_track_total_length = float(_track_race_data.get("total_length", 100.0))
	var bake_curve: Curve3D = _track_race_data.get("curve", null)
	if bake_curve and start_line:
		var local_start: Vector3 = track_spline.to_local(start_line.global_position)
		_start_spline_dist = bake_curve.get_closest_offset(local_start)

func _get_desired_bot_count() -> int:
	if not enable_bots or _track_race_data.is_empty():
		return 0
	var reg := get_node_or_null("/root/GameRegistry")
	if reg:
		return clampi(int(reg.bot_count), 0, 11)
	return default_bot_count

func _get_difficulty_skill_range() -> Vector2:
	var reg := get_node_or_null("/root/GameRegistry")
	var diff: int = int(reg.bot_difficulty) if reg else 1
	match diff:
		0: return Vector2(0.76, 0.88) # FÁCIL
		2: return Vector2(0.95, 1.07) # DIFÍCIL
		_: return Vector2(0.85, 0.98) # MÉDIO

func _get_grid_transform(slot_index: int) -> Transform3D:
	# Grid escalonado 2x2 estilo Motorsport / Forza atrás da linha de largada!
	var row: int = slot_index / 2
	var col_sign: float = -1.0 if (slot_index % 2 == 0) else 1.0
	var road_w: float = float(_track_race_data.get("road_width", 15.0))
	var lat_offset: float = clampf(road_w * 0.21, 1.8, 3.1) * col_sign
	var back_dist: float = 4.6 + float(row) * 7.2 + (2.0 if (slot_index % 2 == 1) else 0.0)

	if not _track_race_data.is_empty():
		var bake_curve: Curve3D = _track_race_data["curve"]
		var closed: bool = bool(_track_race_data["closed"])
		var d: float = _start_spline_dist - back_dist
		if closed:
			d = fposmod(d, _track_total_length)
		else:
			d = clampf(d, 2.0, maxf(_track_total_length - 4.0, 2.0))
		var local_xf: Transform3D = bake_curve.sample_baked_with_rotation(d, true, true)
		var world_xf: Transform3D = track_spline.global_transform * local_xf
		var right_v: Vector3 = world_xf.basis.x.normalized()
		var up_v: Vector3 = world_xf.basis.y.normalized()
		world_xf.origin += right_v * lat_offset + up_v * 0.45
		return world_xf

	if start_line:
		var t := start_line.get_spawn_transform()
		t.origin += t.basis.x * lat_offset + t.basis.z * back_dist
		return t

	return Transform3D(Basis.IDENTITY, Vector3(lat_offset, 0.55, back_dist))

func _find_car_data_by_id(car_id: String, all_cars: Array[CarData]) -> CarData:
	for c in all_cars:
		if c and c.car_id == car_id:
			return c
	return all_cars[0] if not all_cars.is_empty() else null

func _setup_lan_grid_and_players() -> void:
	_racers.clear()
	_bot_cars.clear()
	_remote_cars.clear()
	_net_racers.clear()

	if not _lan_mgr:
		return

	var reg := get_node_or_null("/root/GameRegistry")
	var all_cars: Array[CarData] = reg.get_all_cars() if reg else []
	var my_id: int = _lan_mgr.get_my_peer_id()
	var base_toon: ShaderMaterial = car.base_toon_material if (car and "base_toon_material" in car) else null

	# Ordena todos os jogadores humanos conectados por slot (0..11)
	var peer_list: Array[Dictionary] = []
	for pid in _lan_mgr.players.keys():
		peer_list.append(_lan_mgr.players[pid])
	peer_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("slot", 0)) < int(b.get("slot", 0))
	)

	var all_collision_bodies: Array[Node3D] = []

	for p in peer_list:
		var pid: int = int(p.get("peer_id", 1))
		var slot: int = int(p.get("slot", 0))
		var drv_name: String = str(p.get("name", "PILOTO"))
		var cid: String = str(p.get("car_id", "skoda_ferat"))
		var cname: String = str(p.get("car_name", "SKODA 110 FERAT"))
		var pcol: Color = p.get("paint_color", Color(0.85, 0.08, 0.12, 1.0))
		var xf: Transform3D = _get_grid_transform(slot)

		if pid == my_id:
			if car:
				car.global_transform = xf
				car.spawn_transform = xf
				all_collision_bodies.append(car)
			_player_racer = _create_racer_record(car, null, true, drv_name, cname, pcol, slot + 1)
			_player_racer["net_id"] = pid
			_player_racer["is_remote"] = false
			_racers.append(_player_racer)
			_net_racers[pid] = _player_racer
		else:
			var rcar := RemoteLanCar.new()
			rcar.name = "RemotePlayer_%d" % pid
			add_child(rcar)
			var cdata := _find_car_data_by_id(cid, all_cars)
			rcar.setup(pid, drv_name, cdata, pcol, base_toon, xf)
			_remote_cars[pid] = rcar
			all_collision_bodies.append(rcar)

			var rec := _create_racer_record(null, null, false, drv_name, cname, pcol, slot + 1)
			rec["net_id"] = pid
			rec["is_remote"] = true
			rec["remote_car"] = rcar
			_racers.append(rec)
			_net_racers[pid] = rec

	# Bots extras configurados pelo Host na sala LAN (total humanos + bots <= 12)
	var max_extra_bots: int = maxi(LanManager.MAX_PLAYERS - peer_list.size(), 0)
	var extra_bots: int = clampi(int(_lan_mgr.lobby_bot_count), 0, max_extra_bots)
	if extra_bots > 0 and not _track_race_data.is_empty():
		var car_packed := load(DRIFT_CAR_SCENE_PATH) as PackedScene if ResourceLoader.exists(DRIFT_CAR_SCENE_PATH) else null
		var skill_range := _get_difficulty_skill_range()
		for i in range(extra_bots):
			var bot_net_id: int = -(i + 1)
			var slot: int = peer_list.size() + i
			var xf: Transform3D = _get_grid_transform(slot)
			var chosen_car: CarData = all_cars[(i + 1) % all_cars.size()] if not all_cars.is_empty() else null
			var paint_col: Color = BOT_PAINT_PALETTE[i % BOT_PAINT_PALETTE.size()]
			var drv_name: String = BOT_DRIVER_NAMES[i % BOT_DRIVER_NAMES.size()]
			var b_car_name: String = chosen_car.display_name if chosen_car else "SKODA 110 FERAT"

			if _lan_mgr.is_host and car_packed:
				var bot_node := car_packed.instantiate() as RigidBody3D
				bot_node.name = "BotCar_%02d" % (i + 1)
				bot_node.ai_controlled = true
				bot_node.use_selected_car_from_garage = false
				bot_node.use_custom_paint_color = true
				if base_toon:
					bot_node.base_toon_material = base_toon
				bot_node.active_paint_color = paint_col
				if chosen_car:
					bot_node.car_data = chosen_car
				bot_node.transform = xf
				add_child(bot_node)
				bot_node.global_transform = xf
				bot_node.spawn_transform = xf

				var ai := RaceBotAI.new()
				ai.name = "BotAI_%02d" % (i + 1)
				add_child(ai)
				var t_skill: float = float(i) / float(maxi(extra_bots - 1, 1))
				var bot_skill: float = lerpf(skill_range.y, skill_range.x, t_skill * 0.85)
				var pref_lane: float = (-1.0 if (i % 2 == 0) else 1.0) * 1.4
				ai.setup(bot_node, _track_race_data, drv_name, paint_col, bot_skill, pref_lane, [], true)

				var rec := _create_racer_record(bot_node, ai, false, drv_name, b_car_name, paint_col, slot + 1)
				rec["net_id"] = bot_net_id
				rec["is_remote"] = false
				_racers.append(rec)
				_net_racers[bot_net_id] = rec
				_bot_cars.append(bot_node)
				all_collision_bodies.append(bot_node)
			else:
				var rbot := RemoteLanCar.new()
				rbot.name = "RemoteBot_%02d" % (i + 1)
				add_child(rbot)
				rbot.setup(bot_net_id, drv_name, chosen_car, paint_col, base_toon, xf)
				_remote_cars[bot_net_id] = rbot
				all_collision_bodies.append(rbot)

				var rec := _create_racer_record(null, null, false, drv_name, b_car_name, paint_col, slot + 1)
				rec["net_id"] = bot_net_id
				rec["is_remote"] = true
				rec["remote_car"] = rbot
				_racers.append(rec)
				_net_racers[bot_net_id] = rec

	# Compartilha corpos locais com as IAs do Host e adiciona exceções de RayCast das rodas entre todos os carros
	var rigid_list: Array[RigidBody3D] = []
	if car:
		rigid_list.append(car)
	for bc in _bot_cars:
		rigid_list.append(bc)
	for r in _racers:
		var ai_n: RaceBotAI = r["ai"]
		if ai_n:
			ai_n.set_other_cars(rigid_list)

	for body_a in rigid_list:
		var rays := [
			body_a.get_node_or_null("Wheels/WheelFL") as RayCast3D,
			body_a.get_node_or_null("Wheels/WheelFR") as RayCast3D,
			body_a.get_node_or_null("Wheels/WheelRL") as RayCast3D,
			body_a.get_node_or_null("Wheels/WheelRR") as RayCast3D
		]
		for body_b in all_collision_bodies:
			if body_a == body_b or not (body_b is CollisionObject3D):
				continue
			for ray in rays:
				if ray:
					ray.add_exception(body_b as CollisionObject3D)

func _connect_lan_race_signals() -> void:
	if not _lan_mgr:
		return
	if not _lan_mgr.all_peers_loaded_race.is_connected(_on_lan_all_peers_loaded):
		_lan_mgr.all_peers_loaded_race.connect(_on_lan_all_peers_loaded)
	if not _lan_mgr.remote_car_state_received.is_connected(_on_lan_remote_car_state):
		_lan_mgr.remote_car_state_received.connect(_on_lan_remote_car_state)
	if not _lan_mgr.remote_racer_progress_received.is_connected(_on_lan_remote_racer_progress):
		_lan_mgr.remote_racer_progress_received.connect(_on_lan_remote_racer_progress)
	if not _lan_mgr.peer_left_race.is_connected(_on_lan_peer_left_race):
		_lan_mgr.peer_left_race.connect(_on_lan_peer_left_race)
	if not _lan_mgr.disconnected_from_lan.is_connected(_on_lan_disconnected):
		_lan_mgr.disconnected_from_lan.connect(_on_lan_disconnected)

func _disconnect_lan_race_signals() -> void:
	if not _lan_mgr:
		return
	if _lan_mgr.all_peers_loaded_race.is_connected(_on_lan_all_peers_loaded):
		_lan_mgr.all_peers_loaded_race.disconnect(_on_lan_all_peers_loaded)
	if _lan_mgr.remote_car_state_received.is_connected(_on_lan_remote_car_state):
		_lan_mgr.remote_car_state_received.disconnect(_on_lan_remote_car_state)
	if _lan_mgr.remote_racer_progress_received.is_connected(_on_lan_remote_racer_progress):
		_lan_mgr.remote_racer_progress_received.disconnect(_on_lan_remote_racer_progress)
	if _lan_mgr.peer_left_race.is_connected(_on_lan_peer_left_race):
		_lan_mgr.peer_left_race.disconnect(_on_lan_peer_left_race)
	if _lan_mgr.disconnected_from_lan.is_connected(_on_lan_disconnected):
		_lan_mgr.disconnected_from_lan.disconnect(_on_lan_disconnected)

func _on_lan_all_peers_loaded() -> void:
	if not _waiting_lan_sync:
		return
	_waiting_lan_sync = false
	_begin_start_countdown()

func _on_lan_remote_car_state(net_id: int, state: Dictionary) -> void:
	if _remote_cars.has(net_id):
		var rc: RemoteLanCar = _remote_cars[net_id]
		if rc and is_instance_valid(rc):
			rc.apply_network_state(state)

func _on_lan_remote_racer_progress(net_id: int, prog: Dictionary) -> void:
	if _net_racers.has(net_id):
		var rec: Dictionary = _net_racers[net_id]
		rec["lap"] = int(prog.get("lap", rec["lap"]))
		rec["race_distance"] = float(prog.get("race_distance", rec["race_distance"]))
		rec["best_lap"] = float(prog.get("best_lap", rec["best_lap"]))
		rec["total_time"] = float(prog.get("total_time", rec["total_time"]))
		rec["finished"] = bool(prog.get("finished", rec["finished"]))
		rec["finish_time"] = float(prog.get("finish_time", rec["finish_time"]))

func _on_lan_peer_left_race(peer_id: int, pname: String) -> void:
	if _remote_cars.has(peer_id):
		var rc: RemoteLanCar = _remote_cars[peer_id]
		if rc and is_instance_valid(rc):
			rc.queue_free()
		_remote_cars.erase(peer_id)
	if _net_racers.has(peer_id):
		var rec: Dictionary = _net_racers[peer_id]
		_racers.erase(rec)
		_net_racers.erase(peer_id)
	_sync_minimap_bots()
	_show_banner("%s SAIU DA CORRIDA" % pname.to_upper(), UIThemeHelper.COL_ACCENT_RED, 2.2)

func _on_lan_disconnected(_reason: String) -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	var reg := get_node_or_null("/root/GameRegistry")
	if reg:
		reg.initial_menu_tab = 2
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")

func _sync_lan_network_tick(delta: float) -> void:
	if not _is_lan_race or not _lan_mgr or not _lan_mgr.is_lan_active:
		return
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
	_lan_car_sync_accum += real_delta
	_lan_prog_sync_accum += real_delta

	if _lan_car_sync_accum >= 0.04: # 25 Hz
		_lan_car_sync_accum = 0.0
		if car and is_instance_valid(car):
			var q: Quaternion = car.global_transform.basis.orthonormalized().get_rotation_quaternion()
			_lan_mgr.send_local_car_state(
				car.global_position, q, car.linear_velocity,
				car.current_steer_rad, car.current_rpm, car.speed_kmh,
				car.drift_angle_deg, car.is_drifting, car.rear_slip_intensity
			)
		if _lan_mgr.is_host:
			for r in _racers:
				if not r["is_player"] and not bool(r.get("is_remote", false)):
					var bc: RigidBody3D = r["car"]
					if bc and is_instance_valid(bc):
						var bq: Quaternion = bc.global_transform.basis.orthonormalized().get_rotation_quaternion()
						_lan_mgr.host_send_bot_car_state(
							int(r.get("net_id", -1)), bc.global_position, bq, bc.linear_velocity,
							bc.current_steer_rad, bc.current_rpm, bc.speed_kmh,
							bc.drift_angle_deg, bc.is_drifting, bc.rear_slip_intensity
						)

	if _lan_prog_sync_accum >= 0.20: # 5 Hz
		_lan_prog_sync_accum = 0.0
		_broadcast_local_progress_now()

func _broadcast_local_progress_now() -> void:
	if not _is_lan_race or not _lan_mgr or not _lan_mgr.is_lan_active:
		return
	if not _player_racer.is_empty():
		_lan_mgr.send_local_race_progress(
			int(_player_racer["lap"]), float(_player_racer["race_distance"]),
			float(_player_racer["best_lap"]), float(_player_racer["total_time"]),
			bool(_player_racer["finished"]), float(_player_racer["finish_time"])
		)
	if _lan_mgr.is_host:
		for r in _racers:
			if not r["is_player"] and not bool(r.get("is_remote", false)):
				_lan_mgr.host_send_bot_race_progress(
					int(r.get("net_id", -1)), int(r["lap"]), float(r["race_distance"]),
					float(r["best_lap"]), float(r["total_time"]),
					bool(r["finished"]), float(r["finish_time"])
				)

func _setup_starting_grid_and_bots() -> void:
	_racers.clear()
	_bot_cars.clear()

	var desired_bots: int = _get_desired_bot_count()
	var total_grid: int = 1 + desired_bots
	# Jogador larga nas últimas filas (como no Forza Horizon!) para ultrapassar rivais desde a largada
	var player_slot: int = maxi(total_grid - 1, 0) if desired_bots > 0 else 0

	var reg := get_node_or_null("/root/GameRegistry")
	var all_cars: Array[CarData] = reg.get_all_cars() if reg else []
	var player_car_name: String = "SKODA 110 FERAT"
	var player_paint: Color = Color(0.85, 0.08, 0.12, 1.0)
	if reg and reg.selected_car:
		player_car_name = reg.selected_car.display_name
		player_paint = reg.selected_paint_color
	elif car and car.car_data:
		player_car_name = car.car_data.display_name
		player_paint = car.car_data.default_paint_color

	# Posiciona o carro do jogador no slot do grid
	if car:
		var p_xf: Transform3D = _get_grid_transform(player_slot) if desired_bots > 0 else (
			start_line.get_spawn_transform() if (start_line and start_line.spawn_car_here_on_start)
			else (track_spline.get_start_transform(0.55) if track_spline else car.global_transform)
		)
		car.global_transform = p_xf
		car.spawn_transform = p_xf

	_player_racer = _create_racer_record(car, null, true, "VOCÊ", player_car_name, player_paint, player_slot + 1)
	_racers.append(_player_racer)

	# Instancia os Bots de Corrida
	if desired_bots > 0 and ResourceLoader.exists(DRIFT_CAR_SCENE_PATH):
		var car_packed := load(DRIFT_CAR_SCENE_PATH) as PackedScene
		var skill_range := _get_difficulty_skill_range()
		var base_toon: ShaderMaterial = car.base_toon_material if (car and "base_toon_material" in car) else null
		var bot_slot := 0

		for i in range(desired_bots):
			if bot_slot == player_slot:
				bot_slot += 1
			var bot_node := car_packed.instantiate() as RigidBody3D
			if not bot_node:
				continue
			bot_node.name = "BotCar_%02d" % (i + 1)
			bot_node.ai_controlled = true
			bot_node.use_selected_car_from_garage = false
			bot_node.use_custom_paint_color = true
			if base_toon:
				bot_node.base_toon_material = base_toon

			var chosen_car: CarData = null
			if not all_cars.is_empty():
				chosen_car = all_cars[(i + 1) % all_cars.size()]
			var paint_col: Color = BOT_PAINT_PALETTE[i % BOT_PAINT_PALETTE.size()]
			bot_node.active_paint_color = paint_col
			if chosen_car:
				bot_node.car_data = chosen_car

			var b_xf := _get_grid_transform(bot_slot)
			bot_node.transform = b_xf
			add_child(bot_node)
			bot_node.global_transform = b_xf
			bot_node.spawn_transform = b_xf

			# Cria o cérebro de IA (RaceBotAI)
			var ai := RaceBotAI.new()
			ai.name = "BotAI_%02d" % (i + 1)
			add_child(ai)

			var drv_name: String = BOT_DRIVER_NAMES[i % BOT_DRIVER_NAMES.size()]
			var t_skill: float = float(i) / float(maxi(desired_bots - 1, 1))
			# Distribui habilidades da ponta do grid até o pelotão intermediário
			var bot_skill: float = lerpf(skill_range.y, skill_range.x, t_skill * 0.85) + randf_range(-0.02, 0.02)
			var pref_lane: float = (-1.0 if (i % 2 == 0) else 1.0) * randf_range(0.6, 2.4)
			ai.setup(bot_node, _track_race_data, drv_name, paint_col, bot_skill, pref_lane, [], true)

			var b_car_name: String = chosen_car.display_name if chosen_car else "SKODA 110 FERAT"
			var rec := _create_racer_record(bot_node, ai, false, drv_name, b_car_name, paint_col, bot_slot + 1)
			_racers.append(rec)
			_bot_cars.append(bot_node)
			bot_slot += 1

	# Compartilha a lista de carros entre todas as IAs e adiciona exceções de RayCast das rodas entre carros
	var all_bodies: Array[RigidBody3D] = []
	if car:
		all_bodies.append(car)
	for bc in _bot_cars:
		all_bodies.append(bc)

	for r in _racers:
		var ai_node: RaceBotAI = r["ai"]
		if ai_node:
			ai_node.set_other_cars(all_bodies)

	for body_a in all_bodies:
		var rays := [
			body_a.get_node_or_null("Wheels/WheelFL") as RayCast3D,
			body_a.get_node_or_null("Wheels/WheelFR") as RayCast3D,
			body_a.get_node_or_null("Wheels/WheelRL") as RayCast3D,
			body_a.get_node_or_null("Wheels/WheelRR") as RayCast3D
		]
		for body_b in all_bodies:
			if body_a == body_b:
				continue
			for ray in rays:
				if ray:
					ray.add_exception(body_b)

func _create_racer_record(
	body: RigidBody3D,
	ai_node: RaceBotAI,
	is_player: bool,
	drv_name: String,
	car_name: String,
	paint_col: Color,
	grid_pos: int
) -> Dictionary:
	return {
		"car": body,
		"ai": ai_node,
		"is_player": is_player,
		"name": drv_name,
		"car_name": car_name,
		"paint_color": paint_col,
		"lap": 1,
		"lap_time": 0.0,
		"best_lap": -1.0,
		"total_time": 0.0,
		"lap_times": [] as Array[float],
		"passed_checkpoints": {},
		"max_sector": 0,
		"spline_dist": 0.0,
		"last_rel_dist": 0.0,
		"race_distance": -float(grid_pos) * 5.0,
		"finished": false,
		"finish_time": -1.0,
		"start_cooldown": 2.5,
		"position": grid_pos,
		"start_position": grid_pos
	}

func _begin_start_countdown() -> void:
	race_started = false
	race_finished = false
	_countdown_active = true
	_countdown_timer = 2.6
	_countdown_last_sec = 4
	_set_all_cars_locked(true)
	_show_banner("PREPARE-SE...", UIThemeHelper.COL_ACCENT_CYAN, 1.0)

func _set_all_cars_locked(locked: bool) -> void:
	for r in _racers:
		var b: RigidBody3D = r["car"]
		if b and is_instance_valid(b) and "controls_locked" in b:
			b.controls_locked = locked

func _sync_minimap_bots() -> void:
	if not minimap:
		return
	var bot_markers: Array[Dictionary] = []
	for r in _racers:
		if r["is_player"]:
			continue
		var target_node: Node3D = r.get("remote_car", null) if bool(r.get("is_remote", false)) else r.get("car", null)
		if target_node and is_instance_valid(target_node):
			bot_markers.append({
				"node": target_node,
				"color": r["paint_color"]
			})
	minimap.set_bot_cars(bot_markers)

func _setup_weather_system() -> void:
	weather_ctrl = WeatherController.new()
	weather_ctrl.name = "WeatherController"
	weather_ctrl.current_weather = initial_weather
	add_child(weather_ctrl)
	weather_ctrl.setup(world_env, sun_light, car, track_spline, camera)
	weather_ctrl.weather_changed.connect(func(_w, w_name: String):
		_update_weather_hud_label()
		_apply_weather_to_bots()
		if pause_menu:
			pause_menu.update_weather_button_label(w_name)
		_show_banner("CLIMA: " + w_name, UIThemeHelper.COL_ACCENT_CYAN, 1.8)
	)
	if pause_menu:
		pause_menu.update_weather_button_label(weather_ctrl.get_weather_label())
		pause_menu.weather_cycle_requested.connect(func():
			if weather_ctrl:
				weather_ctrl.cycle_weather()
		)

func _on_graphics_quality_changed(q: int) -> void:
	# Reconstrói a pista (árvores FBX/low-poly, terreno texturizado, materiais) ANTES de aplicar ToonWorldHelper!
	if track_spline and track_spline.has_method("rebuild_track"):
		track_spline.rebuild_track()
	for bc in _bot_cars:
		if bc and is_instance_valid(bc) and bc.has_method("apply_car_data"):
			var bdata: CarData = bc.car_data if bc.car_data else bc._load_default_car_data()
			bc.apply_car_data(bdata, bc.active_paint_color)
	super._on_graphics_quality_changed(q)
	if weather_ctrl and weather_ctrl.has_method("_apply_weather"):
		weather_ctrl._apply_weather()

func _apply_weather_to_bots() -> void:
	if not weather_ctrl:
		return
	var grip: float = 1.0
	match weather_ctrl.current_weather:
		WeatherController.WeatherType.NUBLADO: grip = 0.97
		WeatherController.WeatherType.CHUVA: grip = 0.88
		WeatherController.WeatherType.TEMPESTADE: grip = 0.82
	for bc in _bot_cars:
		if bc and is_instance_valid(bc) and "weather_grip_multiplier" in bc:
			bc.weather_grip_multiplier = grip

func _on_pause_restart() -> void:
	if _is_lan_race:
		if car and car.has_method("reset_car"):
			car.reset_car()
			cam_dist_spring = 0.0
			cam_dist_vel = 0.0
		return
	Engine.time_scale = 1.0
	custom_camera_active = false
	if _finish_overlay and is_instance_valid(_finish_overlay):
		_finish_overlay.queue_free()
		_finish_overlay = null
	if _player_autopilot and is_instance_valid(_player_autopilot):
		_player_autopilot.queue_free()
		_player_autopilot = null
	if pause_menu:
		pause_menu.can_open = true
	if _hud_root:
		_hud_root.visible = true
		_hud_root.modulate.a = 1.0
	if audio_ctrl and "master_gain_db" in audio_ctrl:
		audio_ctrl.master_gain_db = -8.0

	current_lap = 1
	race_finished = false
	lap_time = 0.0
	total_time = 0.0
	best_lap_time = -1.0
	_start_line_cooldown = 2.5
	passed_checkpoints.clear()
	_stat_top_speed_kmh = 0.0
	_stat_speed_sum = 0.0
	_stat_speed_samples = 0
	_stat_drift_time = 0.0
	_stat_max_drift_angle = 0.0
	_stat_drift_score = 0.0

	for cp in checkpoints:
		cp.set_visual_passed(false)
	if minimap:
		minimap.reset_checkpoints()

	# Reseta jogador e todos os bots para seus slots iniciais no grid
	for r in _racers:
		var body: RigidBody3D = r["car"]
		var grid_slot: int = int(r["start_position"]) - 1
		var fallback_xf: Transform3D = body.spawn_transform if (body and "spawn_transform" in body) else Transform3D.IDENTITY
		var xf: Transform3D = _get_grid_transform(grid_slot) if not _bot_cars.is_empty() else (
			start_line.get_spawn_transform() if start_line else (track_spline.get_start_transform(0.55) if track_spline else fallback_xf)
		)
		r["lap"] = 1
		r["lap_time"] = 0.0
		r["best_lap"] = -1.0
		r["total_time"] = 0.0
		r["lap_times"] = [] as Array[float]
		r["passed_checkpoints"] = {}
		r["max_sector"] = 0
		r["last_rel_dist"] = 0.0
		r["race_distance"] = -float(r["start_position"]) * 5.0
		r["finished"] = false
		r["finish_time"] = -1.0
		r["start_cooldown"] = 2.5
		r["position"] = r["start_position"]
		if body and is_instance_valid(body):
			if r["is_player"]:
				body.ai_controlled = false
			body.spawn_transform = xf
			body.reset_car()
		var ai_n: RaceBotAI = r["ai"]
		if ai_n and is_instance_valid(ai_n):
			ai_n.cruise_mode = false
			ai_n.reset_ai_state()

	cam_dist_spring = 0.0
	cam_dist_vel = 0.0
	if car:
		cam_look_dir = -car.global_transform.basis.z
		cam_focus_pos = car.global_position
	_begin_start_countdown()

func _unhandled_input(event: InputEvent) -> void:
	if race_finished:
		return
	super._unhandled_input(event)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_V and weather_ctrl:
			weather_ctrl.cycle_weather()

func _update_weather_hud_label() -> void:
	if lbl_weather and weather_ctrl:
		lbl_weather.text = "CLIMA: " + weather_ctrl.get_weather_label() + "  [V]"

func _discover_track_elements() -> void:
	checkpoints.clear()
	_collect_elements(self)
	checkpoints.sort_custom(func(a: TrackCheckpoint, b: TrackCheckpoint): return a.checkpoint_index < b.checkpoint_index)
	if start_line:
		start_line.car_crossed_start_line.connect(_on_start_line_crossed)
	for cp in checkpoints:
		cp.checkpoint_passed.connect(_on_checkpoint_passed)

func _collect_elements(node: Node) -> void:
	if node is StartLine and start_line == null:
		start_line = node as StartLine
	elif node is TrackSpline and track_spline == null:
		track_spline = node as TrackSpline
	elif node is TrackCheckpoint:
		checkpoints.append(node as TrackCheckpoint)
	for c in node.get_children():
		_collect_elements(c)

func _process(delta: float) -> void:
	super._process(delta)

	if weather_ctrl:
		var mult: float = 1.0
		match weather_ctrl.current_weather:
			WeatherController.WeatherType.NUBLADO: mult = 0.55
			WeatherController.WeatherType.CHUVA: mult = 0.32
			WeatherController.WeatherType.TEMPESTADE: mult = 0.16
		if sun_light and weather_ctrl._lightning_flash <= 0.01:
			sun_light.light_energy *= mult
		if world_env and world_env.environment and weather_ctrl._lightning_flash <= 0.01:
			world_env.environment.ambient_light_energy = clampf(world_env.environment.ambient_light_energy * maxf(mult, 0.48), 0.35, 1.1)

	if _countdown_active:
		_process_countdown(delta)

	if _start_line_cooldown > 0.0:
		_start_line_cooldown -= delta

	if race_started and not race_finished:
		lap_time += delta
		total_time += delta
		_track_player_stats(delta)

	if race_started:
		_update_all_racers_progress(delta)

	if _is_lan_race:
		_sync_lan_network_tick(delta)
		# Em modo LAN, abrir o menu de pausa trava apenas o carro local (sem pausar o SceneTree/rede!)
		if car and not _countdown_active and not _waiting_lan_sync and not race_finished and pause_menu:
			car.controls_locked = pause_menu.is_open

	if race_finished:
		_update_forza_finish_camera(delta)

	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0 and lbl_banner:
			lbl_banner.visible = false

	_hud_text_accum += delta
	if _hud_text_accum >= 0.065: # 15 Hz para textos do HUD (economiza CPU de layout/fontes em Celeron!)
		_hud_text_accum = 0.0
		_update_modern_hud()
	elif car and speedo:
		speedo.speed_kmh = car.speed_kmh
		speedo.rpm = car.current_rpm
		speedo.gear_text = "R" if car.is_reversing else str(car.current_gear)
		speedo.throttle = car.throttle_input
		speedo.brake = car.brake_input
		speedo.drift_deg = car.drift_angle_deg
		speedo.is_drifting = car.is_drifting

func _process_countdown(delta: float) -> void:
	_countdown_timer -= delta
	var sec_left: int = int(ceil(_countdown_timer))
	if sec_left != _countdown_last_sec and sec_left > 0 and sec_left <= 3:
		_countdown_last_sec = sec_left
		var col := UIThemeHelper.COL_ACCENT_RED if sec_left == 3 else (Color(1.0, 0.62, 0.1) if sec_left == 2 else UIThemeHelper.COL_ACCENT_GOLD)
		_show_banner("%d" % sec_left, col, 0.95)
		if _sfx_helper and _sfx_helper.has_method("play_toggle"):
			_sfx_helper.play_toggle()
	if _countdown_timer <= 0.0:
		_countdown_active = false
		race_started = true
		_set_all_cars_locked(false)
		_show_banner("VALENDO!  •  VOLTA 1 / %d" % total_laps, UIThemeHelper.COL_ACCENT_LIME, 2.0)
		if _sfx_helper and _sfx_helper.has_method("play_click"):
			_sfx_helper.play_click()

func _track_player_stats(delta: float) -> void:
	if not car:
		return
	var spd: float = float(car.speed_kmh)
	_stat_top_speed_kmh = maxf(_stat_top_speed_kmh, spd)
	_stat_speed_sum += spd
	_stat_speed_samples += 1

	var abs_drift: float = absf(float(car.drift_angle_deg))
	if car.is_drifting and spd > 18.0:
		_stat_drift_time += delta
		_stat_max_drift_angle = maxf(_stat_max_drift_angle, abs_drift)
		_stat_drift_score += delta * (abs_drift * 14.0 + spd * 3.8)

func _update_all_racers_progress(delta: float) -> void:
	var has_spline: bool = not _track_race_data.is_empty()
	var bake_curve: Curve3D = _track_race_data.get("curve", null) if has_spline else null

	for r in _racers:
		if bool(r.get("is_remote", false)):
			continue
		var body: RigidBody3D = r["car"]
		if not body or not is_instance_valid(body):
			continue
		if r["start_cooldown"] > 0.0:
			r["start_cooldown"] = maxf(0.0, float(r["start_cooldown"]) - delta)

		if not r["finished"]:
			r["lap_time"] = float(r["lap_time"]) + delta
			r["total_time"] = float(r["total_time"]) + delta

		if has_spline and bake_curve:
			var s_dist: float = 0.0
			var ai_n: RaceBotAI = r["ai"]
			if ai_n and is_instance_valid(ai_n) and not r["is_player"]:
				s_dist = ai_n.current_spline_dist
			else:
				var local_p: Vector3 = track_spline.to_local(body.global_position)
				s_dist = bake_curve.get_closest_offset(local_p)

			r["spline_dist"] = s_dist
			var rel_dist: float = fposmod(s_dist - _start_spline_dist, _track_total_length)
			var prev_rel: float = float(r["last_rel_dist"])
			var progress_frac: float = rel_dist / maxf(_track_total_length, 1.0)

			# Setores virtuais (0.20, 0.45, 0.70) validam a volta mesmo em pistas sem TrackCheckpoint manual!
			if progress_frac > 0.20 and progress_frac < 0.45 and int(r["max_sector"]) == 0:
				r["max_sector"] = 1
			elif progress_frac >= 0.45 and progress_frac < 0.72 and int(r["max_sector"]) >= 1:
				r["max_sector"] = maxi(int(r["max_sector"]), 2)
			elif progress_frac >= 0.72 and int(r["max_sector"]) >= 2:
				r["max_sector"] = 3

			# Backup de detecção de volta por wrap da spline (garante que bots sempre contam volta!)
			if not r["finished"] and float(r["start_cooldown"]) <= 0.0:
				if prev_rel > _track_total_length * 0.78 and rel_dist < _track_total_length * 0.22 and int(r["max_sector"]) >= 2:
					if checkpoints.is_empty() or (r["passed_checkpoints"] as Dictionary).size() >= checkpoints.size():
						_complete_lap_for_racer(r)

			r["last_rel_dist"] = rel_dist

			# Corrige a posição de largada (carros atrás da linha têm rel_dist perto de total_length na volta 1 antes de cruzar)
			var effective_rel: float = rel_dist
			if int(r["lap"]) == 1 and int(r["max_sector"]) == 0 and rel_dist > _track_total_length * 0.70:
				effective_rel = rel_dist - _track_total_length

			if r["finished"]:
				r["race_distance"] = float(total_laps) * _track_total_length + maxf(0.0, 10000.0 - float(r["finish_time"]))
			else:
				r["race_distance"] = float(int(r["lap"]) - 1) * _track_total_length + effective_rel

	# Ordena classificação ao vivo
	var sorted := _racers.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["finished"] and b["finished"]:
			return float(a["finish_time"]) < float(b["finish_time"])
		if a["finished"] != b["finished"]:
			return bool(a["finished"])
		return float(a["race_distance"]) > float(b["race_distance"])
	)

	var player_dist: float = float(_player_racer.get("race_distance", 0.0))
	for i in range(sorted.size()):
		var r: Dictionary = sorted[i]
		r["position"] = i + 1
		var rcar: RemoteLanCar = r.get("remote_car", null)
		if rcar and is_instance_valid(rcar):
			rcar.update_badge_position(i + 1)
		var ai_n: RaceBotAI = r["ai"]
		if ai_n and is_instance_valid(ai_n):
			ai_n.update_badge_position(i + 1)
			# Rubber-banding bem sutil e justo para manter o pelotão empolgante (desligado em LAN!)
			if not _is_lan_race and not r["is_player"] and not r["finished"] and not race_finished:
				var gap_m: float = float(r["race_distance"]) - player_dist
				if gap_m > 95.0:
					ai_n.pace_multiplier = 0.93
				elif gap_m < -85.0:
					ai_n.pace_multiplier = 1.05
				else:
					ai_n.pace_multiplier = 1.0

func _find_racer_by_body(body: Node3D) -> Dictionary:
	for r in _racers:
		if r["car"] == body:
			return r
	return {}

func _on_checkpoint_passed(cp: TrackCheckpoint, body: Node3D) -> void:
	if not race_started:
		return
	var r := _find_racer_by_body(body)
	if r.is_empty() or r["finished"]:
		return
	var cp_dict: Dictionary = r["passed_checkpoints"]
	if not cp_dict.has(cp.checkpoint_index):
		cp_dict[cp.checkpoint_index] = true
		if r["is_player"]:
			passed_checkpoints[cp.checkpoint_index] = true
			cp.set_visual_passed(true)
			if minimap:
				minimap.mark_checkpoint_passed(cp.checkpoint_index)
			if car:
				car.spawn_transform = cp.get_respawn_transform()
			_show_banner("CHECKPOINT %d / %d" % [passed_checkpoints.size(), checkpoints.size()], UIThemeHelper.COL_ACCENT_CYAN, 1.4)

func _on_start_line_crossed(body: Node3D) -> void:
	if not race_started:
		return
	var r := _find_racer_by_body(body)
	if r.is_empty() or r["finished"]:
		return
	if float(r["start_cooldown"]) > 0.0:
		return

	# Valida se deu uma volta real (checkpoints manuais OU setores virtuais da spline)
	if not checkpoints.is_empty():
		if (r["passed_checkpoints"] as Dictionary).size() < checkpoints.size():
			return
	elif not _track_race_data.is_empty():
		if int(r["max_sector"]) < 2:
			return

	_complete_lap_for_racer(r)

func _complete_lap_for_racer(r: Dictionary) -> void:
	r["start_cooldown"] = 3.5
	var finished_lap_time: float = float(r["lap_time"])
	(r["lap_times"] as Array[float]).append(finished_lap_time)
	if float(r["best_lap"]) < 0.0 or finished_lap_time < float(r["best_lap"]):
		r["best_lap"] = finished_lap_time

	if r["is_player"]:
		_start_line_cooldown = 3.5
		if best_lap_time < 0.0 or lap_time < best_lap_time:
			best_lap_time = lap_time

	if int(r["lap"]) >= total_laps:
		r["finished"] = true
		r["finish_time"] = float(r["total_time"])
		if _is_lan_race:
			_broadcast_local_progress_now()
		if r["is_player"]:
			_trigger_forza_race_finish()
		else:
			var ai_n: RaceBotAI = r["ai"]
			if ai_n and is_instance_valid(ai_n):
				ai_n.enable_victory_cruise()
	else:
		r["lap"] = int(r["lap"]) + 1
		r["lap_time"] = 0.0
		r["max_sector"] = 0
		(r["passed_checkpoints"] as Dictionary).clear()
		if _is_lan_race:
			_broadcast_local_progress_now()
		if r["is_player"]:
			current_lap = int(r["lap"])
			lap_time = 0.0
			passed_checkpoints.clear()
			for cp in checkpoints:
				cp.set_visual_passed(false)
			if minimap:
				minimap.reset_checkpoints()
			if start_line and car:
				car.spawn_transform = start_line.get_spawn_transform()
			var lap_msg := "VOLTA FINAL!  (%d / %d)" % [current_lap, total_laps] if current_lap == total_laps else "VOLTA %d / %d" % [current_lap, total_laps]
			var lap_col := Color(1.0, 0.78, 0.14) if current_lap == total_laps else UIThemeHelper.COL_ACCENT_LIME
			_show_banner(lap_msg, lap_col, 2.4)

# ==============================================================================
# FINALIZAÇÃO CINEMATOGRÁFICA ESTILO FORZA HORIZON 5!
# ==============================================================================
func _trigger_forza_race_finish() -> void:
	if race_finished:
		return
	race_finished = true
	_finish_elapsed_real = 0.0
	_finish_cam_angle = 0.42

	if pause_menu:
		pause_menu.set_open(false)
		pause_menu.can_open = false

	# 1. Slow-motion dramático no cruzamento da linha de chegada (como no Forza!)
	Engine.time_scale = 0.30
	var tw_ts := create_tween()
	tw_ts.set_ignore_time_scale(true)
	tw_ts.tween_interval(0.95)
	tw_ts.tween_property(Engine, "time_scale", 0.72, 1.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# 2. Piloto automático suave no carro do jogador para cruzar a chegada com estilo sem bater no muro
	if car and not _track_race_data.is_empty():
		_player_autopilot = RaceBotAI.new()
		_player_autopilot.name = "PlayerVictoryCruiseAI"
		add_child(_player_autopilot)
		var all_bodies: Array[RigidBody3D] = [car]
		for bc in _bot_cars:
			all_bodies.append(bc)
		_player_autopilot.setup(car, _track_race_data, "VOCÊ", _player_racer.get("paint_color", Color.RED), 0.78, 0.0, all_bodies, false)
		_player_autopilot.enable_victory_cruise()
	elif car:
		car.controls_locked = true

	# 3. Câmera Orbital Cinematográfica Forza + Fade do HUD de corrida + Redução suave do volume do motor
	custom_camera_active = true
	if _hud_root:
		var tw_hud := create_tween()
		tw_hud.set_ignore_time_scale(true)
		tw_hud.tween_property(_hud_root, "modulate:a", 0.0, 0.45)
	if audio_ctrl and "master_gain_db" in audio_ctrl:
		var tw_aud := create_tween()
		tw_aud.set_ignore_time_scale(true)
		tw_aud.tween_property(audio_ctrl, "master_gain_db", -17.0, 1.4)

	# 4. Monta tabela final completa (com projeção realista para bots que ainda não cruzaram)
	var summary := _build_race_finish_summary()

	# 5. Abre a sequência de chegada Forza -> Estatísticas -> Seleção de Pista!
	_finish_overlay = RaceFinishOverlay.new()
	_finish_overlay.name = "RaceFinishOverlay"
	add_child(_finish_overlay)
	_finish_overlay.track_selection_requested.connect(_go_to_track_selection)
	_finish_overlay.restart_requested.connect(_on_pause_restart)
	_finish_overlay.show_finish_sequence(summary)

func _update_forza_finish_camera(delta: float) -> void:
	if not camera or not car or not is_instance_valid(car):
		return
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
	_finish_elapsed_real += real_delta
	_finish_cam_angle += real_delta * 0.42

	var car_pos: Vector3 = car.global_position
	var car_fwd: Vector3 = -car.global_transform.basis.z
	var base_yaw: float = atan2(car_fwd.x, car_fwd.z)
	var orbit_yaw: float = base_yaw + _finish_cam_angle

	var dist: float = lerpf(4.9, 6.1, clampf(_finish_elapsed_real / 3.0, 0.0, 1.0))
	var height: float = 1.65 + sin(_finish_elapsed_real * 0.8) * 0.25
	var offset := Vector3(sin(orbit_yaw) * dist, height, cos(orbit_yaw) * dist)
	var desired_pos: Vector3 = car_pos + offset

	camera.global_position = camera.global_position.lerp(desired_pos, clampf(real_delta * 5.0, 0.0, 1.0))
	camera.fov = lerpf(camera.fov, 54.0, clampf(real_delta * 3.0, 0.0, 1.0))
	camera.look_at(car_pos + Vector3.UP * 0.72, Vector3.UP)

func _build_race_finish_summary() -> Dictionary:
	var total_race_len: float = float(total_laps) * maxf(_track_total_length, 100.0)
	var entries: Array[Dictionary] = []

	for r in _racers:
		var fin_t: float = float(r["finish_time"])
		if not r["finished"]:
			var rem_dist: float = maxf(total_race_len - float(r["race_distance"]), 6.0)
			var cur_kmh: float = 115.0
			if bool(r.get("is_remote", false)):
				var rc: RemoteLanCar = r.get("remote_car", null)
				if rc and is_instance_valid(rc):
					cur_kmh = rc.speed_kmh
			else:
				var body: RigidBody3D = r["car"]
				if body and is_instance_valid(body):
					cur_kmh = float(body.speed_kmh)
			var cur_mps: float = maxf(cur_kmh / 3.6, 26.0)
			var avg_mps: float = maxf(float(r["race_distance"]) / maxf(total_time, 1.0), 26.0)
			var est_mps: float = lerpf(avg_mps, cur_mps, 0.35)
			fin_t = total_time + rem_dist / maxf(est_mps, 22.0)

		var bl: float = float(r["best_lap"])
		if bl < 0.0 and total_laps > 0:
			bl = fin_t / float(total_laps) * randf_range(0.95, 1.01)

		entries.append({
			"name": r["name"],
			"car_name": r["car_name"],
			"is_player": r["is_player"],
			"paint_color": r["paint_color"],
			"total_time": fin_t,
			"best_lap": bl,
			"finished": r["finished"],
			"position": 1,
			"gap_sec": 0.0
		})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["total_time"]) < float(b["total_time"])
	)

	var leader_time: float = float(entries[0]["total_time"]) if not entries.is_empty() else total_time
	var final_pos: int = 1
	for i in range(entries.size()):
		entries[i]["position"] = i + 1
		entries[i]["gap_sec"] = maxf(0.0, float(entries[i]["total_time"]) - leader_time)
		if entries[i]["is_player"]:
			final_pos = i + 1

	var avg_spd: float = (_stat_speed_sum / float(_stat_speed_samples)) if _stat_speed_samples > 0 else 0.0
	var drift_pts: int = int(round(_stat_drift_score))

	# Recompensas estilo Forza Horizon (CR + XP)
	var pos_bonus_cr: int = maxi(15000 - (final_pos - 1) * 2200, 3500)
	var lap_bonus_cr: int = total_laps * 1200
	var drift_bonus_cr: int = mini(int(drift_pts / 3), 8000)
	var total_cr: int = pos_bonus_cr + lap_bonus_cr + drift_bonus_cr
	var total_xp: int = maxi(1200 - (final_pos - 1) * 140, 450) + total_laps * 200 + mini(int(drift_pts / 12), 600)

	var rewards := {
		"credits_total": total_cr,
		"xp_earned": total_xp,
		"prev_level": 1,
		"new_level": 1,
		"xp_progress_from": 0.0,
		"xp_progress_to": 0.5
	}
	var reg := get_node_or_null("/root/GameRegistry")
	if reg and reg.has_method("award_race_rewards"):
		rewards = reg.award_race_rewards(total_cr, total_xp)

	return {
		"is_lan": _is_lan_race,
		"track_title": track_title,
		"total_laps": total_laps,
		"weather_label": weather_ctrl.get_weather_label() if weather_ctrl else "ENSOLARADO",
		"final_position": final_pos,
		"start_position": int(_player_racer.get("start_position", final_pos)),
		"total_racers": entries.size(),
		"total_time": total_time,
		"best_lap_time": best_lap_time if best_lap_time > 0.0 else total_time,
		"top_speed_kmh": _stat_top_speed_kmh,
		"avg_speed_kmh": avg_spd,
		"total_drift_time": _stat_drift_time,
		"max_drift_angle_deg": _stat_max_drift_angle,
		"drift_score": drift_pts,
		"player_car_name": _player_racer.get("car_name", "CARRO"),
		"standings": entries,
		"rewards": rewards
	}

func _go_to_track_selection() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	var reg := get_node_or_null("/root/GameRegistry")
	if _is_lan_race:
		if _lan_mgr and _lan_mgr.has_method("notify_returned_to_lobby"):
			_lan_mgr.notify_returned_to_lobby()
		if reg:
			reg.initial_menu_tab = 2 # Volta direto para o Lobby LAN ainda conectado!
	else:
		if reg:
			reg.initial_menu_tab = 1 # Abre diretamente na aba CORRIDA (Seleção de Pista)!
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")

func _return_to_menu() -> void:
	Engine.time_scale = 1.0
	if _is_lan_race and _lan_mgr and _lan_mgr.has_method("leave_room"):
		_lan_mgr.leave_room(false)
	super._return_to_menu()

# ==============================================================================
# HUD MOTORSPORT MODERNO (POSIÇÃO AO VIVO + TELEMETRIA + MINI-LEADERBOARD + MINIMAPA)
# ==============================================================================
func _build_modern_race_hud() -> void:
	var hud_layer := get_node_or_null("HUD")
	if not hud_layer:
		return

	if tacho_hud:
		tacho_hud.visible = false
	var purple_ov := hud_layer.get_node_or_null("PurpleFilterOverlay")
	if purple_ov:
		purple_ov.visible = false

	var root := MarginContainer.new()
	root.name = "ModernRaceHUD"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("margin_left", 18)
	root.add_theme_constant_override("margin_right", 18)
	root.add_theme_constant_override("margin_top", 16)
	root.add_theme_constant_override("margin_bottom", 14)
	hud_layer.add_child(root)
	_hud_root = root

	# Banner central flutuante independente (nunca espreme o card de voltas nem o minimapa!)
	var banner_holder := HBoxContainer.new()
	banner_holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	banner_holder.offset_top = 34
	banner_holder.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(banner_holder)

	lbl_banner = Label.new()
	lbl_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(lbl_banner, 26, Color.WHITE, true)
	lbl_banner.visible = false
	banner_holder.add_child(lbl_banner)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vb)

	# TOP ROW: POSIÇÃO & VOLTAS (ESQ) + ESPAÇO + MINIMAPA (DIR)
	var top_hb := HBoxContainer.new()
	top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top_hb)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 6)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hb.add_child(left_col)

	# Card principal de Posição + Voltas & Tempo (Estilo Forza Horizon 5 compacto e responsivo)
	_hud_lap_card = PanelContainer.new()
	_hud_lap_card.custom_minimum_size = Vector2(228, 0)
	_hud_lap_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_hud_lap_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_lap_card.add_theme_stylebox_override("panel", UIThemeHelper.make_hud_glass(Color(1.0, 0.14, 0.36, 0.95), true, 10, 14, 10))
	left_col.add_child(_hud_lap_card)

	var lc_vb := VBoxContainer.new()
	lc_vb.add_theme_constant_override("separation", 2)
	_hud_lap_card.add_child(lc_vb)

	var top_info_hb := HBoxContainer.new()
	top_info_hb.add_theme_constant_override("separation", 8)
	lc_vb.add_child(top_info_hb)

	var pos_hb := HBoxContainer.new()
	pos_hb.add_theme_constant_override("separation", 2)
	top_info_hb.add_child(pos_hb)

	lbl_position = Label.new()
	lbl_position.text = "1º"
	UIThemeHelper.style_label(lbl_position, 26, UIThemeHelper.COL_ACCENT_LIME, true)
	pos_hb.add_child(lbl_position)

	lbl_position_total = Label.new()
	lbl_position_total.text = "/%d" % maxi(_racers.size(), 1)
	lbl_position_total.size_flags_vertical = Control.SIZE_SHRINK_END
	UIThemeHelper.style_label(lbl_position_total, 13, Color(0.85, 0.90, 0.96, 0.85), true)
	pos_hb.add_child(lbl_position_total)

	var vsep := ColorRect.new()
	vsep.custom_minimum_size = Vector2(2, 24)
	vsep.color = Color(1.0, 1.0, 1.0, 0.25)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_info_hb.add_child(vsep)

	var title_lap_vb := VBoxContainer.new()
	title_lap_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lap_vb.add_theme_constant_override("separation", 0)
	top_info_hb.add_child(title_lap_vb)

	var lbl_tr := Label.new()
	lbl_tr.text = track_title.to_upper()
	lbl_tr.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(lbl_tr, 10, Color(1.0, 1.0, 1.0, 0.82), true)
	title_lap_vb.add_child(lbl_tr)

	lbl_lap = Label.new()
	UIThemeHelper.style_label(lbl_lap, 16, Color.WHITE, true)
	title_lap_vb.add_child(lbl_lap)

	lbl_time = Label.new()
	UIThemeHelper.style_label(lbl_time, 14, Color(0.96, 0.98, 1.0), false)
	lc_vb.add_child(lbl_time)

	lbl_best = Label.new()
	UIThemeHelper.style_label(lbl_best, 11, Color(0.85, 0.90, 0.96, 0.92), false)
	lc_vb.add_child(lbl_best)

	lbl_weather = Label.new()
	UIThemeHelper.style_label(lbl_weather, 10, Color(1.0, 0.84, 0.25), true)
	lc_vb.add_child(lbl_weather)

	# Mini-Leaderboard ao vivo (compacto)
	_mini_lb_rows.clear()
	_hud_mini_lb = null
	if _racers.size() > 1:
		_hud_mini_lb = PanelContainer.new()
		_hud_mini_lb.custom_minimum_size = Vector2(204, 0)
		_hud_mini_lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud_mini_lb.add_theme_stylebox_override("panel", UIThemeHelper.make_hud_glass(Color(1.0, 1.0, 1.0, 0.22), false, 8, 10, 6))
		left_col.add_child(_hud_mini_lb)

		var mlb_vb := VBoxContainer.new()
		mlb_vb.add_theme_constant_override("separation", 1)
		_hud_mini_lb.add_child(mlb_vb)

		var show_rows: int = mini(_racers.size(), 6)
		for _i in range(show_rows):
			var rl := Label.new()
			rl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			UIThemeHelper.style_label(rl, 11, Color.WHITE, false)
			mlb_vb.add_child(rl)
			_mini_lb_rows.append(rl)

	var top_sp := Control.new()
	top_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hb.add_child(top_sp)

	# Direita: Minimapa Flutuante Transparente (tamanho responsivo!)
	_hud_map_card = Control.new()
	_hud_map_card.custom_minimum_size = Vector2(180, 180)
	_hud_map_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_hud_map_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hb.add_child(_hud_map_card)

	minimap = TrackMinimap.new()
	minimap.draw_background_card = false
	minimap.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap.setup_live(track_spline, car, start_line, checkpoints)
	_hud_map_card.add_child(minimap)

	var mid_sp := Control.new()
	mid_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(mid_sp)

	# BOTTOM ROW: KEYCAPS RESPONSIVOS (ESQ) + CLUSTER RADIAL PROPORCIONAL (DIR)
	var bot_hb := HBoxContainer.new()
	bot_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bot_hb)

	_hud_keys_card = PanelContainer.new()
	_hud_keys_card.size_flags_vertical = Control.SIZE_SHRINK_END
	_hud_keys_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_keys_card.add_theme_stylebox_override("panel", UIThemeHelper.make_pill_panel())
	var keys_hb := HBoxContainer.new()
	keys_hb.add_theme_constant_override("separation", 10)
	keys_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_keys_card.add_child(keys_hb)
	_hud_extra_keycaps.clear()
	keys_hb.add_child(UIThemeHelper.make_keycap("WASD", "DIRIGIR"))
	keys_hb.add_child(UIThemeHelper.make_keycap("ESPAÇO", "DRIFT"))
	var k_cam := UIThemeHelper.make_keycap("C", "CÂMERA")
	var k_wea := UIThemeHelper.make_keycap("V", "CLIMA")
	var k_rst := UIThemeHelper.make_keycap("R", "RESET")
	keys_hb.add_child(k_cam)
	keys_hb.add_child(k_wea)
	keys_hb.add_child(k_rst)
	keys_hb.add_child(UIThemeHelper.make_keycap("ESC", "PAUSA"))
	_hud_extra_keycaps = [k_wea, k_rst]
	bot_hb.add_child(_hud_keys_card)

	var bot_sp := Control.new()
	bot_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_hb.add_child(bot_sp)

	speedo = MotorsportSpeedometer.new()
	speedo.custom_minimum_size = Vector2(192, 192)
	bot_hb.add_child(speedo)

	_apply_hud_responsive_layout()
	var vp := get_viewport()
	if vp and not vp.size_changed.is_connected(_apply_hud_responsive_layout):
		vp.size_changed.connect(_apply_hud_responsive_layout)

func _apply_hud_responsive_layout() -> void:
	var m := UIThemeHelper.get_responsive_metrics(self)
	var is_compact: bool = bool(m["is_compact"])
	var is_narrow: bool = bool(m["is_narrow"])
	var is_short: bool = bool(m["is_short"])
	var sz: Vector2 = m["size"]
	if _hud_root:
		_hud_root.add_theme_constant_override("margin_left", int(m["margin_h"]))
		_hud_root.add_theme_constant_override("margin_right", int(m["margin_h"]))
		_hud_root.add_theme_constant_override("margin_top", int(m["margin_v"]))
		_hud_root.add_theme_constant_override("margin_bottom", int(m["margin_v"]))
	if _hud_lap_card:
		_hud_lap_card.custom_minimum_size = Vector2(196 if is_narrow else 224, 0)
	if _hud_map_card:
		var map_sz: float = 136.0 if is_narrow else (162.0 if is_compact else 188.0)
		_hud_map_card.custom_minimum_size = Vector2(map_sz, map_sz)
	if speedo:
		var sp_sz: float = 148.0 if is_narrow else (172.0 if is_compact else 198.0)
		speedo.custom_minimum_size = Vector2(sp_sz, sp_sz)
	if _hud_keys_card:
		_hud_keys_card.visible = sz.x >= 720.0
	for ek in _hud_extra_keycaps:
		if ek and is_instance_valid(ek):
			ek.visible = not is_narrow
	if _hud_mini_lb:
		_hud_mini_lb.visible = sz.y >= 560.0
		_hud_mini_lb.custom_minimum_size = Vector2(184 if is_narrow else 204, 0)
		var max_rows: int = 4 if is_short else 6
		for i in range(_mini_lb_rows.size()):
			_mini_lb_rows[i].set_meta("allow_show", i < max_rows)

func _update_modern_hud() -> void:
	var p_pos: int = int(_player_racer.get("position", 1))
	if lbl_position:
		lbl_position.text = "%dº" % p_pos
		var pcol := UIThemeHelper.COL_ACCENT_GOLD if p_pos == 1 else (UIThemeHelper.COL_ACCENT_LIME if p_pos <= 3 else Color.WHITE)
		lbl_position.add_theme_color_override("font_color", pcol)
	if lbl_position_total:
		lbl_position_total.text = "/%d" % maxi(_racers.size(), 1)
	if lbl_lap:
		lbl_lap.text = "VOLTA %d / %d" % [current_lap, total_laps]
	if lbl_time:
		lbl_time.text = "TEMPO   %s" % _fmt_time(lap_time)
	if lbl_best:
		lbl_best.text = "MELHOR  %s" % (_fmt_time(best_lap_time) if best_lap_time > 0.0 else "--:--.--")

	if not _mini_lb_rows.is_empty():
		var sorted := _racers.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["position"]) < int(b["position"])
		)
		for i in range(_mini_lb_rows.size()):
			var lbl := _mini_lb_rows[i]
			var allowed: bool = bool(lbl.get_meta("allow_show", true))
			if allowed and i < sorted.size():
				var r: Dictionary = sorted[i]
				var tag := "★ " if r["is_player"] else "   "
				lbl.text = "%dº  %s%s" % [int(r["position"]), tag, str(r["name"])]
				lbl.add_theme_color_override("font_color", UIThemeHelper.COL_ACCENT_LIME if r["is_player"] else Color(0.90, 0.93, 0.98, 0.88))
				lbl.visible = true
			else:
				lbl.visible = false

	if not car:
		return
	if speedo:
		speedo.speed_kmh = car.speed_kmh
		speedo.rpm = car.current_rpm
		speedo.gear_text = "R" if car.is_reversing else str(car.current_gear)
		speedo.throttle = car.throttle_input
		speedo.brake = car.brake_input
		speedo.drift_deg = car.drift_angle_deg
		speedo.is_drifting = car.is_drifting

func _show_banner(msg: String, col: Color, duration: float) -> void:
	if not lbl_banner:
		return
	lbl_banner.text = msg
	lbl_banner.add_theme_color_override("font_color", col)
	lbl_banner.visible = true
	_banner_timer = duration

func _fmt_time(sec: float) -> String:
	var mins: int = int(sec) / 60
	var rem: float = fmod(sec, 60.0)
	return "%02d:%05.2f" % [mins, rem]
