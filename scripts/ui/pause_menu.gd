class_name PauseMenu
extends CanvasLayer

## Menu de Pausa In-Game (ESC) com estilo Motorsport Glassmorphism + Configurações de Áudio ao vivo!

signal resume_requested
signal restart_requested
signal weather_cycle_requested
signal main_menu_requested

var backdrop: ColorRect
var main_panel: PanelContainer
var audio_panel: PanelContainer
var audio_scroll: ScrollContainer
var _root_hbox: HBoxContainer
var btn_weather: Button

var slider_master: HSlider
var lbl_master: Label
var slider_engine: HSlider
var lbl_engine: Label
var slider_sfx: HSlider
var lbl_sfx: Label
var slider_amb: HSlider
var lbl_amb: Label
var chk_fullscreen: CheckBox
var chk_cartoon: CheckBox
var chk_fps: CheckBox
var quality_buttons: Array[Button] = []

var is_open: bool = false
var can_open: bool = true

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_apply_responsive_layout()
	var vp := get_viewport()
	if vp and not vp.size_changed.is_connected(_apply_responsive_layout):
		vp.size_changed.connect(_apply_responsive_layout)
	set_open(false)

func _apply_responsive_layout() -> void:
	var m := UIThemeHelper.get_responsive_metrics(self)
	var sz: Vector2 = m["size"]
	var max_h: float = maxf(sz.y - 56.0, 320.0)
	if main_panel:
		main_panel.custom_minimum_size = Vector2(clampf(sz.x * 0.28, 260.0, 330.0), 0.0)
	if audio_panel:
		audio_panel.custom_minimum_size = Vector2(clampf(sz.x * 0.30, 280.0, 355.0), 0.0)
	if audio_scroll:
		audio_scroll.custom_minimum_size = Vector2(0.0, minf(430.0, max_h - 48.0))
	if _root_hbox:
		_root_hbox.add_theme_constant_override("separation", 12 if m["is_compact"] else 18)

func _build_ui() -> void:
	backdrop = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.045, 0.72)
	add_child(backdrop)
	
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)
	
	_root_hbox = HBoxContainer.new()
	_root_hbox.add_theme_constant_override("separation", 16)
	center.add_child(_root_hbox)
	
	# ==========================================================================
	# PAINEL PRINCIPAL DE PAUSA
	# ==========================================================================
	main_panel = PanelContainer.new()
	main_panel.custom_minimum_size = Vector2(310, 0)
	main_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(UIThemeHelper.COL_ACCENT_LIME, true, 12, 18, 14))
	_root_hbox.add_child(main_panel)
	
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	main_panel.add_child(vb)
	
	var lbl_title := Label.new()
	lbl_title.text = "PAUSADO"
	UIThemeHelper.style_label(lbl_title, 26, Color.WHITE, true)
	vb.add_child(lbl_title)
	
	var lbl_sub := Label.new()
	lbl_sub.text = "PRESSIONE ESC PARA CONTINUAR"
	UIThemeHelper.style_label(lbl_sub, 11, UIThemeHelper.COL_ACCENT_CYAN, true)
	vb.add_child(lbl_sub)
	
	vb.add_child(HSeparator.new())
	
	var btn_resume := Button.new()
	btn_resume.text = "CONTINUAR CORRIDA"
	btn_resume.custom_minimum_size = Vector2(0, 48)
	UIThemeHelper.style_button(btn_resume, UIThemeHelper.COL_ACCENT_LIME, true, "play", false)
	btn_resume.pressed.connect(func():
		set_open(false)
		resume_requested.emit()
	)
	vb.add_child(btn_resume)
	
	var btn_restart := Button.new()
	btn_restart.text = "REINICIAR PISTA"
	btn_restart.custom_minimum_size = Vector2(0, 44)
	UIThemeHelper.style_button(btn_restart, UIThemeHelper.COL_ACCENT_CYAN, false, "rotate-ccw", false)
	btn_restart.pressed.connect(func():
		set_open(false)
		restart_requested.emit()
	)
	vb.add_child(btn_restart)
	
	btn_weather = Button.new()
	btn_weather.text = "TROCAR CLIMA"
	btn_weather.custom_minimum_size = Vector2(0, 44)
	UIThemeHelper.style_button(btn_weather, Color(0.55, 0.85, 1.0), false, "sun", false)
	btn_weather.pressed.connect(func(): weather_cycle_requested.emit())
	vb.add_child(btn_weather)
	
	var btn_audio := Button.new()
	btn_audio.text = "ÁUDIO & VÍDEO"
	btn_audio.custom_minimum_size = Vector2(0, 44)
	UIThemeHelper.style_button(btn_audio, Color(0.75, 0.80, 0.90), false, "sliders-horizontal", false)
	btn_audio.pressed.connect(func():
		audio_panel.visible = not audio_panel.visible
		if audio_panel.visible:
			_sync_from_registry()
	)
	vb.add_child(btn_audio)
	
	vb.add_child(HSeparator.new())
	
	var btn_menu := Button.new()
	btn_menu.text = "VOLTAR AO MENU PRINCIPAL"
	btn_menu.custom_minimum_size = Vector2(0, 44)
	UIThemeHelper.style_button(btn_menu, UIThemeHelper.COL_ACCENT_RED, false, "log-out", false)
	btn_menu.pressed.connect(func():
		set_open(false)
		main_menu_requested.emit()
	)
	vb.add_child(btn_menu)
	
	# ==========================================================================
	# PAINEL LATERAL DE ÁUDIO & VÍDEO AO VIVO (COM SCROLL RESPONSIVO)
	# ==========================================================================
	audio_panel = PanelContainer.new()
	audio_panel.visible = false
	audio_panel.custom_minimum_size = Vector2(330, 0)
	audio_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(UIThemeHelper.COL_ACCENT_CYAN, false, 12, 18, 14))
	_root_hbox.add_child(audio_panel)
	
	audio_scroll = ScrollContainer.new()
	audio_scroll.custom_minimum_size = Vector2(0, 410)
	audio_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	audio_panel.add_child(audio_scroll)
	
	var avb := VBoxContainer.new()
	avb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	avb.add_theme_constant_override("separation", 10)
	audio_scroll.add_child(avb)
	
	var lbl_a := Label.new()
	lbl_a.text = "ÁUDIO & VÍDEO"
	UIThemeHelper.style_label(lbl_a, 20, UIThemeHelper.COL_ACCENT_CYAN, true)
	avb.add_child(lbl_a)
	
	var r1 := _add_slider_row(avb, "VOLUME GERAL")
	slider_master = r1[0]; lbl_master = r1[1]
	slider_master.value_changed.connect(func(v: float):
		lbl_master.text = "%d%%" % int(v)
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_master_volume(v / 100.0)
	)
	
	var r2 := _add_slider_row(avb, "MOTOR & TURBO")
	slider_engine = r2[0]; lbl_engine = r2[1]
	slider_engine.value_changed.connect(func(v: float):
		lbl_engine.text = "%d%%" % int(v)
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_engine_volume(v / 100.0)
	)
	
	var r3 := _add_slider_row(avb, "EFEITOS (PNEUS / BOV / ESCAPE)")
	slider_sfx = r3[0]; lbl_sfx = r3[1]
	slider_sfx.value_changed.connect(func(v: float):
		lbl_sfx.text = "%d%%" % int(v)
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_sfx_volume(v / 100.0)
	)
	
	var r4 := _add_slider_row(avb, "AMBIENTE (CHUVA / VENTO)")
	slider_amb = r4[0]; lbl_amb = r4[1]
	slider_amb.value_changed.connect(func(v: float):
		lbl_amb.text = "%d%%" % int(v)
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_ambience_volume(v / 100.0)
	)
	
	avb.add_child(HSeparator.new())
	
	chk_fullscreen = CheckBox.new()
	chk_fullscreen.text = "  TELA CHEIA [F11]"
	var fb := UIThemeHelper.font_bold()
	if fb: chk_fullscreen.add_theme_font_override("font", fb)
	chk_fullscreen.toggled.connect(func(on: bool):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_fullscreen(on)
	)
	avb.add_child(chk_fullscreen)
	var reg_fs := get_node_or_null("/root/GameRegistry")
	if reg_fs and not reg_fs.fullscreen_changed.is_connected(_on_fullscreen_changed):
		reg_fs.fullscreen_changed.connect(_on_fullscreen_changed)
	
	chk_cartoon = CheckBox.new()
	chk_cartoon.text = "  SHADER CARTOON & OUTLINES"
	if fb: chk_cartoon.add_theme_font_override("font", fb)
	chk_cartoon.toggled.connect(func(on: bool):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_cartoon_shader_enabled(on)
	)
	avb.add_child(chk_cartoon)
	
	chk_fps = CheckBox.new()
	chk_fps.text = "  MOSTRAR FPS [F3]"
	if fb: chk_fps.add_theme_font_override("font", fb)
	chk_fps.toggled.connect(func(on: bool):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg and reg.has_method("set_show_fps"):
			reg.set_show_fps(on)
	)
	avb.add_child(chk_fps)
	
	var ql := Label.new()
	ql.text = "PERFIL GRÁFICO"
	UIThemeHelper.style_label(ql, 11, UIThemeHelper.COL_TEXT_MUTED, true)
	avb.add_child(ql)
	
	var qhb := HBoxContainer.new()
	qhb.add_theme_constant_override("separation", 6)
	avb.add_child(qhb)
	quality_buttons.clear()
	var q_names := ["CELERON", "LEVE", "ALTO"]
	for i in range(q_names.size()):
		var qb := Button.new()
		qb.text = q_names[i]
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.custom_minimum_size = Vector2(0, 32)
		qb.set_meta("quality", i)
		var qi := i
		qb.pressed.connect(func():
			var reg := get_node_or_null("/root/GameRegistry")
			if reg and reg.has_method("set_graphics_quality"):
				reg.set_graphics_quality(qi)
			_sync_from_registry()
		)
		qhb.add_child(qb)
		quality_buttons.append(qb)

func _add_slider_row(parent: VBoxContainer, title: String) -> Array:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	parent.add_child(box)
	
	var hb := HBoxContainer.new()
	box.add_child(hb)
	
	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_label(lbl, 12, UIThemeHelper.COL_TEXT_MAIN, false)
	hb.add_child(lbl)
	
	var val_lbl := Label.new()
	val_lbl.text = "85%"
	UIThemeHelper.style_label(val_lbl, 12, UIThemeHelper.COL_ACCENT_LIME, true)
	hb.add_child(val_lbl)
	
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 100.0
	sl.step = 1.0
	sl.value = 85.0
	box.add_child(sl)
	return [sl, val_lbl]

func _on_fullscreen_changed(enabled: bool) -> void:
	if chk_fullscreen:
		chk_fullscreen.set_pressed_no_signal(enabled)

func _sync_from_registry() -> void:
	var reg := get_node_or_null("/root/GameRegistry")
	if reg:
		slider_master.set_value_no_signal(reg.master_volume * 100.0)
		lbl_master.text = "%d%%" % int(round(reg.master_volume * 100.0))
		slider_engine.set_value_no_signal(reg.engine_volume * 100.0)
		lbl_engine.text = "%d%%" % int(round(reg.engine_volume * 100.0))
		slider_sfx.set_value_no_signal(reg.sfx_volume * 100.0)
		lbl_sfx.text = "%d%%" % int(round(reg.sfx_volume * 100.0))
		slider_amb.set_value_no_signal(reg.ambience_volume * 100.0)
		lbl_amb.text = "%d%%" % int(round(reg.ambience_volume * 100.0))
		if chk_cartoon:
			chk_cartoon.set_pressed_no_signal(reg.cartoon_shader_enabled)
		if chk_fullscreen:
			chk_fullscreen.set_pressed_no_signal(reg.is_fullscreen())
		if chk_fps and "show_fps" in reg:
			chk_fps.set_pressed_no_signal(reg.show_fps)
		var cur_q: int = int(reg.graphics_quality) if "graphics_quality" in reg else 0
		for qb in quality_buttons:
			var act: bool = int(qb.get_meta("quality")) == cur_q
			UIThemeHelper.style_button(qb, UIThemeHelper.COL_ACCENT_LIME if act else Color.WHITE, act, "", true)
			qb.add_theme_font_size_override("font_size", 11)
	else:
		var mode := DisplayServer.window_get_mode()
		chk_fullscreen.set_pressed_no_signal(
			mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		)

func update_weather_button_label(weather_name: String) -> void:
	if btn_weather:
		btn_weather.text = "CLIMA: %s" % weather_name
		var ic_name := "cloud-rain" if (weather_name == "CHUVA" or weather_name == "TEMPESTADE") else "sun"
		var ic := UIThemeHelper.get_icon(ic_name)
		if ic: btn_weather.icon = ic

func toggle() -> void:
	if not is_open and not can_open:
		return
	set_open(not is_open)

func set_open(open: bool) -> void:
	is_open = open
	visible = open
	if backdrop:
		backdrop.visible = open
	if not open and audio_panel:
		audio_panel.visible = false
	if open:
		_sync_from_registry()
	if is_inside_tree():
		var lan := get_node_or_null("/root/LanManager")
		var in_lan: bool = (lan != null and bool(lan.is_lan_active))
		get_tree().paused = open and not in_lan

func _unhandled_input(event: InputEvent) -> void:
	if not can_open and not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			toggle()
			get_viewport().set_input_as_handled()
