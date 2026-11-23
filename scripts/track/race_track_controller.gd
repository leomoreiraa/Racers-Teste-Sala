class_name RaceTrackController
extends "res://scenes/game/game.gd"

## Controlador universal de corridas com HUD Motorsport moderno + Minimapa Dinâmico!

@export_group("Regras da Corrida")
@export var track_title: String = "CIRCUITO CUSTOMIZADO"
@export_range(1, 20, 1) var total_laps: int = 3
@export var show_race_hud: bool = true
@export var initial_weather: WeatherController.WeatherType = WeatherController.WeatherType.ENSOLARADO

var weather_ctrl: WeatherController = null
var start_line: StartLine = null
var track_spline: TrackSpline = null
var checkpoints: Array[TrackCheckpoint] = []
var passed_checkpoints: Dictionary = {}

var current_lap: int = 1
var race_finished: bool = false
var lap_time: float = 0.0
var total_time: float = 0.0
var best_lap_time: float = -1.0
var _start_line_cooldown: float = 2.0

# Elementos do HUD Motorsport AAA
var minimap: TrackMinimap = null
var speedo: MotorsportSpeedometer = null
var lbl_lap: Label = null
var lbl_time: Label = null
var lbl_best: Label = null
var lbl_banner: Label = null
var lbl_weather: Label = null
var _banner_timer: float = 0.0

func _ready() -> void:
	_discover_track_elements()
	if car:
		if start_line and start_line.spawn_car_here_on_start:
			car.global_transform = start_line.get_spawn_transform()
		elif track_spline:
			car.global_transform = track_spline.get_start_transform(0.55)
	super._ready()
	_setup_weather_system()
	if show_race_hud:
		_build_modern_race_hud()
		_update_weather_hud_label()
		_show_banner("VOLTA 1 / %d  —  VALENDO!" % total_laps, UIThemeHelper.COL_ACCENT_LIME, 2.4)

func _setup_weather_system() -> void:
	weather_ctrl = WeatherController.new()
	weather_ctrl.name = "WeatherController"
	weather_ctrl.current_weather = initial_weather
	add_child(weather_ctrl)
	weather_ctrl.setup(world_env, sun_light, car, track_spline, camera)
	weather_ctrl.weather_changed.connect(func(_w, w_name: String):
		_update_weather_hud_label()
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

func _on_pause_restart() -> void:
	current_lap = 1
	race_finished = false
	lap_time = 0.0
	total_time = 0.0
	passed_checkpoints.clear()
	for cp in checkpoints:
		cp.set_visual_passed(false)
	if minimap:
		minimap.reset_checkpoints()
	if car:
		if start_line:
			car.spawn_transform = start_line.get_spawn_transform()
		elif track_spline:
			car.spawn_transform = track_spline.get_start_transform(0.55)
	super._on_pause_restart()
	_show_banner("VOLTA 1 / %d  —  REINICIADO!" % total_laps, UIThemeHelper.COL_ACCENT_LIME, 2.0)

func _unhandled_input(event: InputEvent) -> void:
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
		# Mantém a intensidade do sol/ambiente coerente com o clima atual (Chuva / Tempestade)
		var mult: float = 1.0
		match weather_ctrl.current_weather:
			WeatherController.WeatherType.NUBLADO: mult = 0.55
			WeatherController.WeatherType.CHUVA: mult = 0.32
			WeatherController.WeatherType.TEMPESTADE: mult = 0.16
		if sun_light and weather_ctrl._lightning_flash <= 0.01:
			sun_light.light_energy *= mult
		if world_env and world_env.environment and weather_ctrl._lightning_flash <= 0.01:
			world_env.environment.ambient_light_energy = clampf(world_env.environment.ambient_light_energy * maxf(mult, 0.48), 0.35, 1.1)
	if _start_line_cooldown > 0.0:
		_start_line_cooldown -= delta
	if not race_finished:
		lap_time += delta
		total_time += delta
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0 and lbl_banner:
			lbl_banner.visible = false
	_update_modern_hud()

func _on_checkpoint_passed(cp: TrackCheckpoint, _body: Node3D) -> void:
	if race_finished:
		return
	if not passed_checkpoints.has(cp.checkpoint_index):
		passed_checkpoints[cp.checkpoint_index] = true
		cp.set_visual_passed(true)
		if minimap:
			minimap.mark_checkpoint_passed(cp.checkpoint_index)
		if car:
			car.spawn_transform = cp.get_respawn_transform()
		_show_banner("CHECKPOINT %d / %d" % [passed_checkpoints.size(), checkpoints.size()], UIThemeHelper.COL_ACCENT_CYAN, 1.4)

func _on_start_line_crossed(_body: Node3D) -> void:
	if race_finished or _start_line_cooldown > 0.0:
		return
	if not checkpoints.is_empty() and passed_checkpoints.size() < checkpoints.size():
		return
		
	_start_line_cooldown = 3.0
	if best_lap_time < 0.0 or lap_time < best_lap_time:
		best_lap_time = lap_time
		
	if current_lap >= total_laps:
		race_finished = true
		_show_banner("CHEGADA! TEMPO TOTAL: %s   [ESC = MENU]" % _fmt_time(total_time), UIThemeHelper.COL_ACCENT_LIME, 12.0)
	else:
		current_lap += 1
		lap_time = 0.0
		passed_checkpoints.clear()
		for cp in checkpoints:
			cp.set_visual_passed(false)
		if minimap:
			minimap.reset_checkpoints()
		if start_line and car:
			car.spawn_transform = start_line.get_spawn_transform()
		_show_banner("VOLTA %d / %d" % [current_lap, total_laps], UIThemeHelper.COL_ACCENT_LIME, 2.0)

func _build_modern_race_hud() -> void:
	var hud_layer := get_node_or_null("HUD")
	if not hud_layer:
		return
		
	# Esconde o conta-giros antigo para usar o novo cluster digital limpo
	if tacho_hud:
		tacho_hud.visible = false
	var purple_ov := hud_layer.get_node_or_null("PurpleFilterOverlay")
	if purple_ov:
		purple_ov.visible = false
		
	var root := MarginContainer.new()
	root.name = "ModernRaceHUD"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("margin_left", 24)
	root.add_theme_constant_override("margin_right", 24)
	root.add_theme_constant_override("margin_top", 20)
	root.add_theme_constant_override("margin_bottom", 20)
	hud_layer.add_child(root)
	
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vb)
	
	# ==========================================================================
	# TOP ROW: TELEMETRIA DE VOLTA (ESQ) + BANNER (CENTRO) + MINIMAPA (DIR)
	# ==========================================================================
	var top_hb := HBoxContainer.new()
	top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top_hb)
	
	# Card de Voltas & Tempo (Claro, translúcido estilo Forza Horizon 5)
	var lap_card := PanelContainer.new()
	lap_card.custom_minimum_size = Vector2(238, 0)
	lap_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	lap_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lap_card.add_theme_stylebox_override("panel", UIThemeHelper.make_hud_glass(Color(1.0, 0.14, 0.36, 0.95), true, 10, 16, 12))
	top_hb.add_child(lap_card)
	
	var lc_vb := VBoxContainer.new()
	lc_vb.add_theme_constant_override("separation", 2)
	lap_card.add_child(lc_vb)
	
	var lbl_tr := Label.new()
	lbl_tr.text = track_title.to_upper()
	UIThemeHelper.style_label(lbl_tr, 11, Color(1.0, 1.0, 1.0, 0.85), true)
	lc_vb.add_child(lbl_tr)
	
	lbl_lap = Label.new()
	UIThemeHelper.style_label(lbl_lap, 22, Color.WHITE, true)
	lc_vb.add_child(lbl_lap)
	
	lbl_time = Label.new()
	UIThemeHelper.style_label(lbl_time, 16, Color(0.96, 0.98, 1.0), false)
	lc_vb.add_child(lbl_time)
	
	lbl_best = Label.new()
	UIThemeHelper.style_label(lbl_best, 12, Color(0.85, 0.90, 0.96, 0.92), false)
	lc_vb.add_child(lbl_best)
	
	lbl_weather = Label.new()
	UIThemeHelper.style_label(lbl_weather, 11, Color(1.0, 0.84, 0.25), true)
	lc_vb.add_child(lbl_weather)
	
	# Centro: Banner animado de voltas/checkpoints
	var center_vb := VBoxContainer.new()
	center_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_vb.add_theme_constant_override("separation", 8)
	top_hb.add_child(center_vb)
	
	lbl_banner = Label.new()
	lbl_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(lbl_banner, 24, Color.WHITE, true)
	lbl_banner.visible = false
	center_vb.add_child(lbl_banner)
	
	# Direita: Minimapa Flutuante Transparente estilo Forza Horizon!
	var map_card := Control.new()
	map_card.custom_minimum_size = Vector2(210, 210)
	map_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	map_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hb.add_child(map_card)
	
	minimap = TrackMinimap.new()
	minimap.draw_background_card = false
	minimap.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap.setup_live(track_spline, car, start_line, checkpoints)
	map_card.add_child(minimap)
	
	var mid_sp := Control.new()
	mid_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(mid_sp)
	
	# ==========================================================================
	# BOTTOM ROW: KEYCAPS ESTILIZADOS (ESQ) + CLUSTER RADIAL MOTORSPORT (DIR)
	# ==========================================================================
	var bot_hb := HBoxContainer.new()
	bot_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bot_hb)
	
	var keys_card := PanelContainer.new()
	keys_card.size_flags_vertical = Control.SIZE_SHRINK_END
	keys_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys_card.add_theme_stylebox_override("panel", UIThemeHelper.make_pill_panel())
	var keys_hb := HBoxContainer.new()
	keys_hb.add_theme_constant_override("separation", 14)
	keys_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys_card.add_child(keys_hb)
	keys_hb.add_child(UIThemeHelper.make_keycap("WASD", "DIRIGIR"))
	keys_hb.add_child(UIThemeHelper.make_keycap("ESPAÇO", "DRIFT"))
	keys_hb.add_child(UIThemeHelper.make_keycap("C", "CÂMERA"))
	keys_hb.add_child(UIThemeHelper.make_keycap("V", "CLIMA"))
	keys_hb.add_child(UIThemeHelper.make_keycap("R", "RESET"))
	keys_hb.add_child(UIThemeHelper.make_keycap("ESC", "PAUSA"))
	bot_hb.add_child(keys_card)
	
	var bot_sp := Control.new()
	bot_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_hb.add_child(bot_sp)
	
	# Cluster Radial Motorsport (Arco de 30 LEDs de RPM + Velocidade + Marcha + Pedais)
	speedo = MotorsportSpeedometer.new()
	bot_hb.add_child(speedo)

func _update_modern_hud() -> void:
	if lbl_lap:
		lbl_lap.text = "VOLTA %d / %d" % [current_lap, total_laps]
	if lbl_time:
		lbl_time.text = "TEMPO   %s" % _fmt_time(lap_time)
	if lbl_best:
		lbl_best.text = "MELHOR  %s" % (_fmt_time(best_lap_time) if best_lap_time > 0.0 else "--:--.--")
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
