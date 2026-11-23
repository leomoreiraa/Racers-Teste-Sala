@tool
extends PanelContainer

signal closed
signal scanline_toggled(enabled: bool)

@onready var tab_audio_btn: Button = $VBox/TabButtons/BtnAudio
@onready var tab_video_btn: Button = $VBox/TabButtons/BtnVideo
@onready var tab_controls_btn: Button = $VBox/TabButtons/BtnControls

@onready var content_audio: VBoxContainer = $VBox/ContentPanel/AudioContent
@onready var content_video: VBoxContainer = $VBox/ContentPanel/VideoContent
@onready var content_controls: VBoxContainer = $VBox/ContentPanel/ControlsContent

# Audio controls
@onready var slider_master: HSlider = $VBox/ContentPanel/AudioContent/MasterRow/Slider
@onready var label_master_val: Label = $VBox/ContentPanel/AudioContent/MasterRow/ValLabel
@onready var slider_sfx: HSlider = $VBox/ContentPanel/AudioContent/SfxRow/Slider
@onready var label_sfx_val: Label = $VBox/ContentPanel/AudioContent/SfxRow/ValLabel
@onready var slider_music: HSlider = $VBox/ContentPanel/AudioContent/MusicRow/Slider
@onready var label_music_val: Label = $VBox/ContentPanel/AudioContent/MusicRow/ValLabel
@onready var check_shift_beep: CheckBox = $VBox/ContentPanel/AudioContent/BeepRow/Check

# Video controls
@onready var opt_window_mode: OptionButton = $VBox/ContentPanel/VideoContent/WindowRow/Option
@onready var check_vsync: CheckBox = $VBox/ContentPanel/VideoContent/VsyncRow/Check
@onready var opt_fps: OptionButton = $VBox/ContentPanel/VideoContent/FpsRow/Option
@onready var check_crt: CheckBox = $VBox/ContentPanel/VideoContent/CrtRow/Check

# Bottom buttons
@onready var btn_close: Button = $VBox/BottomRow/BtnClose
@onready var btn_reset: Button = $VBox/BottomRow/BtnReset

var sound_manager: Node = null

func _ready() -> void:
	_setup_styling()
	_populate_options()
	_sync_audio_sliders_from_registry()
	_connect_signals()
	_switch_tab(0)

func _sync_audio_sliders_from_registry() -> void:
	if Engine.is_editor_hint():
		return
	var reg := get_node_or_null("/root/GameRegistry")
	if not reg:
		return
	if slider_master:
		slider_master.set_value_no_signal(reg.master_volume * 100.0)
		label_master_val.text = "%d%%" % int(round(reg.master_volume * 100.0))
	if slider_sfx:
		slider_sfx.set_value_no_signal(reg.sfx_volume * 100.0)
		label_sfx_val.text = "%d%%" % int(round(reg.sfx_volume * 100.0))
	if slider_music:
		slider_music.set_value_no_signal(reg.engine_volume * 100.0)
		label_music_val.text = "%d%%" % int(round(reg.engine_volume * 100.0))

func set_sound_manager(sm: Node) -> void:
	sound_manager = sm

func _setup_styling() -> void:
	# Add dark industrial panel style
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.98)
	style.border_color = Color(0.83, 1.0, 0.0, 0.85)
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 3
	style.corner_radius_top_left = 0
	style.corner_radius_top_right = 0
	style.corner_radius_bottom_right = 0
	style.corner_radius_bottom_left = 0
	add_theme_stylebox_override("panel", style)

func _populate_options() -> void:
	if not opt_window_mode:
		return
	
	opt_window_mode.clear()
	opt_window_mode.add_item("JANELA (1280x720)", 0)
	opt_window_mode.add_item("TELA CHEIA EXCLUSIVA", 1)
	opt_window_mode.add_item("JANELA SEM BORDAS", 2)
	
	var cur_mode := DisplayServer.window_get_mode()
	match cur_mode:
		DisplayServer.WINDOW_MODE_WINDOWED:
			opt_window_mode.selected = 0
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			opt_window_mode.selected = 1
		DisplayServer.WINDOW_MODE_FULLSCREEN:
			opt_window_mode.selected = 2
		_:
			opt_window_mode.selected = 1
	
	opt_fps.clear()
	opt_fps.add_item("ILIMITADO", 0)
	opt_fps.add_item("60 FPS", 1)
	opt_fps.add_item("120 FPS", 2)
	opt_fps.add_item("144 FPS", 3)
	opt_fps.add_item("240 FPS", 4)

func _connect_signals() -> void:
	if tab_audio_btn:
		tab_audio_btn.pressed.connect(func(): _switch_tab(0))
	if tab_video_btn:
		tab_video_btn.pressed.connect(func(): _switch_tab(1))
	if tab_controls_btn:
		tab_controls_btn.pressed.connect(func(): _switch_tab(2))
		
	if slider_master:
		slider_master.value_changed.connect(_on_master_changed)
	if slider_sfx:
		slider_sfx.value_changed.connect(_on_sfx_changed)
	if slider_music:
		slider_music.value_changed.connect(_on_music_changed)
		
	if opt_window_mode:
		opt_window_mode.item_selected.connect(_on_window_mode_selected)
	if check_vsync:
		check_vsync.toggled.connect(_on_vsync_toggled)
	if opt_fps:
		opt_fps.item_selected.connect(_on_fps_selected)
	if check_crt:
		check_crt.toggled.connect(_on_crt_toggled)
		
	if btn_close:
		btn_close.pressed.connect(_on_close_pressed)
	if btn_reset:
		btn_reset.pressed.connect(_on_reset_pressed)

func _switch_tab(idx: int) -> void:
	if sound_manager and sound_manager.has_method("play_toggle"):
		sound_manager.play_toggle()
		
	content_audio.visible = (idx == 0)
	content_video.visible = (idx == 1)
	content_controls.visible = (idx == 2)
	
	_highlight_tab(tab_audio_btn, idx == 0)
	_highlight_tab(tab_video_btn, idx == 1)
	_highlight_tab(tab_controls_btn, idx == 2)

func _highlight_tab(btn: Button, active: bool) -> void:
	if not btn:
		return
	if active:
		btn.modulate = Color(0.83, 1.0, 0.0, 1.0)
	else:
		btn.modulate = Color(0.6, 0.65, 0.75, 1.0)

func _on_master_changed(val: float) -> void:
	label_master_val.text = "%d%%" % int(val)
	var reg := get_node_or_null("/root/GameRegistry")
	if reg and reg.has_method("set_master_volume"):
		reg.set_master_volume(val / 100.0)
	if sound_manager:
		sound_manager.master_volume = val / 100.0

func _on_sfx_changed(val: float) -> void:
	label_sfx_val.text = "%d%%" % int(val)
	var reg := get_node_or_null("/root/GameRegistry")
	if reg and reg.has_method("set_sfx_volume"):
		reg.set_sfx_volume(val / 100.0)
	if sound_manager:
		sound_manager.sfx_volume = val / 100.0
		sound_manager.play_hover()

func _on_music_changed(val: float) -> void:
	label_music_val.text = "%d%%" % int(val)
	var reg := get_node_or_null("/root/GameRegistry")
	if reg and reg.has_method("set_engine_volume"):
		reg.set_engine_volume(val / 100.0)
		reg.set_ambience_volume(val / 100.0)

func _on_window_mode_selected(idx: int) -> void:
	if sound_manager and sound_manager.has_method("play_toggle"):
		sound_manager.play_toggle()
	var reg := get_node_or_null("/root/GameRegistry")
	match idx:
		0:
			if reg: reg.set_fullscreen(false)
			else: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		1:
			if reg: reg.set_fullscreen(true, true)
			else: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		2:
			if reg: reg.set_fullscreen(true, false)
			else: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _on_vsync_toggled(btn_pressed: bool) -> void:
	if sound_manager and sound_manager.has_method("play_toggle"):
		sound_manager.play_toggle()
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if btn_pressed else DisplayServer.VSYNC_DISABLED
	)

func _on_fps_selected(idx: int) -> void:
	if sound_manager and sound_manager.has_method("play_toggle"):
		sound_manager.play_toggle()
	match idx:
		0:
			Engine.max_fps = 0
		1:
			Engine.max_fps = 60
		2:
			Engine.max_fps = 120
		3:
			Engine.max_fps = 144
		4:
			Engine.max_fps = 240

func _on_crt_toggled(btn_pressed: bool) -> void:
	if sound_manager and sound_manager.has_method("play_toggle"):
		sound_manager.play_toggle()
	scanline_toggled.emit(btn_pressed)

func _on_close_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_back"):
		sound_manager.play_back()
	visible = false
	closed.emit()

func _on_reset_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_click"):
		sound_manager.play_click()
	slider_master.value = 100
	slider_sfx.value = 85
	slider_music.value = 75
	check_shift_beep.button_pressed = true
	opt_window_mode.selected = 2
	var reg := get_node_or_null("/root/GameRegistry")
	if reg: reg.set_fullscreen(true, false)
	else: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	check_vsync.button_pressed = true
	opt_fps.selected = 0
	check_crt.button_pressed = true
	scanline_toggled.emit(true)
