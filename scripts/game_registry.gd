extends Node

## Autoload GameRegistry: escaneia automaticamente res://content/cars/ e res://content/tracks/
## Qualquer CarData (.tres) ou TrackData (.tres) criado pelos alunos entra no jogo automaticamente!

signal catalog_reloaded
signal selected_car_changed(car_data: CarData)
signal selected_paint_changed(color: Color)
signal cartoon_shader_changed(enabled: bool)
signal fullscreen_changed(enabled: bool)

const CARS_DIR := "res://content/cars"
const TRACKS_DIR := "res://content/tracks"
const SETTINGS_PATH := "user://racers_settings.cfg"

var cars: Array[CarData] = []
var tracks: Array[TrackData] = []

var selected_car_index: int = 0
var selected_car: CarData = null
var selected_paint_color: Color = Color(0.85, 0.08, 0.12, 1.0)
var selected_track: TrackData = null

# Navegação de retorno ao Menu Principal (0 = INÍCIO, 1 = CORRIDA / SELEÇÃO DE PISTA)
var initial_menu_tab: int = 0

# Configuração de Bots de Corrida (Drivatars)
var bot_count: int = 5
var bot_difficulty: int = 1 # 0 = FÁCIL, 1 = MÉDIO, 2 = DIFÍCIL

# Progressão do Jogador (Créditos & XP estilo Forza)
var player_credits: int = 0
var player_xp: int = 0
var player_level: int = 1

# Configurações globais de áudio e visual
var master_volume: float = 0.85
var engine_volume: float = 0.90
var sfx_volume: float = 0.85
var ambience_volume: float = 0.80
var cartoon_shader_enabled: bool = true
var fullscreen_enabled: bool = true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_audio_buses()
	load_audio_settings()
	reload_catalog()
	call_deferred("_apply_initial_fullscreen")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_F11 or (ke.keycode == KEY_ENTER and ke.alt_pressed):
			toggle_fullscreen()
			get_viewport().set_input_as_handled()

func _apply_initial_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if is_fullscreen() != fullscreen_enabled:
		set_fullscreen(fullscreen_enabled)

func is_fullscreen() -> bool:
	var win := get_window()
	if win:
		return win.mode == Window.MODE_FULLSCREEN or win.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

func set_fullscreen(enabled: bool, exclusive: bool = false) -> void:
	fullscreen_enabled = enabled
	if DisplayServer.get_name() != "headless":
		var win := get_window()
		if enabled:
			var target_win_mode := Window.MODE_EXCLUSIVE_FULLSCREEN if exclusive else Window.MODE_FULLSCREEN
			var target_ds_mode := DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN if exclusive else DisplayServer.WINDOW_MODE_FULLSCREEN
			if win:
				win.mode = target_win_mode
			DisplayServer.window_set_mode(target_ds_mode)
		else:
			if win:
				win.mode = Window.MODE_WINDOWED
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var scr := DisplayServer.window_get_current_screen()
			var scr_pos := DisplayServer.screen_get_position(scr)
			var scr_size := DisplayServer.screen_get_size(scr)
			var win_size := Vector2i(mini(1280, scr_size.x - 80), mini(720, scr_size.y - 100))
			if win_size.x > 320 and win_size.y > 240:
				DisplayServer.window_set_size(win_size)
				DisplayServer.window_set_position(scr_pos + (scr_size - win_size) / 2)
	save_audio_settings()
	fullscreen_changed.emit(enabled)

func toggle_fullscreen() -> void:
	set_fullscreen(not is_fullscreen())

func _setup_audio_buses() -> void:
	for bus_name in ["Engine", "SFX", "Ambience"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")

func _apply_bus_vol(bus_name: String, linear_val: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped := clampf(linear_val, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, clamped <= 0.005)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.0001)))

func set_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	_apply_bus_vol("Master", master_volume)
	save_audio_settings()

func set_engine_volume(val: float) -> void:
	engine_volume = clampf(val, 0.0, 1.0)
	_apply_bus_vol("Engine", engine_volume)
	save_audio_settings()

func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	_apply_bus_vol("SFX", sfx_volume)
	save_audio_settings()

func set_ambience_volume(val: float) -> void:
	ambience_volume = clampf(val, 0.0, 1.0)
	_apply_bus_vol("Ambience", ambience_volume)
	save_audio_settings()

func apply_all_audio_volumes() -> void:
	_apply_bus_vol("Master", master_volume)
	_apply_bus_vol("Engine", engine_volume)
	_apply_bus_vol("SFX", sfx_volume)
	_apply_bus_vol("Ambience", ambience_volume)

func set_cartoon_shader_enabled(enabled: bool) -> void:
	cartoon_shader_enabled = enabled
	cartoon_shader_changed.emit(enabled)
	save_audio_settings()

func save_audio_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "engine", engine_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "ambience", ambience_volume)
	cfg.set_value("video", "cartoon_shader", cartoon_shader_enabled)
	cfg.set_value("video", "fullscreen", fullscreen_enabled)
	cfg.set_value("race", "bot_count", bot_count)
	cfg.set_value("race", "bot_difficulty", bot_difficulty)
	cfg.set_value("profile", "credits", player_credits)
	cfg.set_value("profile", "xp", player_xp)
	cfg.set_value("profile", "level", player_level)
	cfg.save(SETTINGS_PATH)

func load_audio_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		master_volume = float(cfg.get_value("audio", "master", 0.85))
		engine_volume = float(cfg.get_value("audio", "engine", 0.90))
		sfx_volume = float(cfg.get_value("audio", "sfx", 0.85))
		ambience_volume = float(cfg.get_value("audio", "ambience", 0.80))
		cartoon_shader_enabled = bool(cfg.get_value("video", "cartoon_shader", true))
		fullscreen_enabled = bool(cfg.get_value("video", "fullscreen", true))
		bot_count = clampi(int(cfg.get_value("race", "bot_count", 5)), 0, 11)
		bot_difficulty = clampi(int(cfg.get_value("race", "bot_difficulty", 1)), 0, 2)
		player_credits = maxi(int(cfg.get_value("profile", "credits", 0)), 0)
		player_xp = maxi(int(cfg.get_value("profile", "xp", 0)), 0)
		player_level = maxi(int(cfg.get_value("profile", "level", 1)), 1)
	apply_all_audio_volumes()

func set_bot_count(count: int) -> void:
	bot_count = clampi(count, 0, 11)
	save_audio_settings()

func set_bot_difficulty(diff: int) -> void:
	bot_difficulty = clampi(diff, 0, 2)
	save_audio_settings()

func consume_initial_menu_tab() -> int:
	var tab := initial_menu_tab
	initial_menu_tab = 0
	return tab

func get_xp_for_level(lvl: int) -> int:
	return 1500 + (maxi(lvl, 1) - 1) * 650

func award_race_rewards(credits_earned: int, xp_earned: int) -> Dictionary:
	var prev_lvl: int = player_level
	var prev_req: int = get_xp_for_level(prev_lvl)
	var progress_from: float = clampf(float(player_xp) / float(maxf(prev_req, 1)), 0.0, 1.0)

	player_credits += maxi(credits_earned, 0)
	player_xp += maxi(xp_earned, 0)

	var req: int = get_xp_for_level(player_level)
	while player_xp >= req:
		player_xp -= req
		player_level += 1
		req = get_xp_for_level(player_level)

	var progress_to: float = clampf(float(player_xp) / float(maxf(req, 1)), 0.0, 1.0)
	save_audio_settings()
	return {
		"credits_total": credits_earned,
		"xp_earned": xp_earned,
		"prev_level": prev_lvl,
		"new_level": player_level,
		"xp_progress_from": progress_from,
		"xp_progress_to": progress_to,
		"total_credits": player_credits
	}

func reload_catalog() -> void:
	cars.clear()
	tracks.clear()
	
	_scan_cars()
	_scan_tracks()
	
	if not cars.is_empty():
		selected_car_index = clampi(selected_car_index, 0, cars.size() - 1)
		selected_car = cars[selected_car_index]
		selected_paint_color = selected_car.default_paint_color
	else:
		selected_car = null
		
	if not tracks.is_empty():
		selected_track = tracks[0]
		
	catalog_reloaded.emit()

func _scan_cars() -> void:
	var dir := DirAccess.open(CARS_DIR)
	if not dir:
		return
	var files: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir():
			var clean := fname.replace(".remap", "")
			if clean.ends_with(".tres") or clean.ends_with(".res"):
				if not files.has(clean):
					files.append(clean)
		fname = dir.get_next()
	dir.list_dir_end()
	files.sort()
	
	# Garante que o skoda_ferat fique primeiro se existir
	var skoda_idx := files.find("skoda_ferat.tres")
	if skoda_idx > 0:
		files.remove_at(skoda_idx)
		files.insert(0, "skoda_ferat.tres")
		
	for f in files:
		var path := CARS_DIR + "/" + f
		if ResourceLoader.exists(path):
			var res = load(path)
			if res is CarData:
				cars.append(res as CarData)

func _scan_tracks() -> void:
	var dir := DirAccess.open(TRACKS_DIR)
	if not dir:
		return
	var files: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir():
			var clean := fname.replace(".remap", "")
			if clean.ends_with(".tres") or clean.ends_with(".res"):
				if not files.has(clean):
					files.append(clean)
		fname = dir.get_next()
	dir.list_dir_end()
	files.sort()
	
	for f in files:
		var path := TRACKS_DIR + "/" + f
		if ResourceLoader.exists(path):
			var res = load(path)
			if res is TrackData:
				tracks.append(res as TrackData)
				
	tracks.sort_custom(func(a: TrackData, b: TrackData): return a.sort_order < b.sort_order)

func select_car_by_index(idx: int) -> CarData:
	if cars.is_empty():
		return null
	selected_car_index = posmod(idx, cars.size())
	selected_car = cars[selected_car_index]
	selected_paint_color = selected_car.default_paint_color
	selected_car_changed.emit(selected_car)
	selected_paint_changed.emit(selected_paint_color)
	return selected_car

func select_next_car() -> CarData:
	return select_car_by_index(selected_car_index + 1)

func select_prev_car() -> CarData:
	return select_car_by_index(selected_car_index - 1)

func set_paint_color(col: Color) -> void:
	selected_paint_color = col
	selected_paint_changed.emit(col)

func get_all_cars() -> Array[CarData]:
	if cars.is_empty():
		reload_catalog()
	return cars

func get_all_tracks() -> Array[TrackData]:
	if tracks.is_empty():
		reload_catalog()
	return tracks
