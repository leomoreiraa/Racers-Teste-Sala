extends Control

## ==============================================================================
## FORZA HORIZON STYLE MOTORSPORT UI (GODOT 4)
## - Barra superior de abas (INÍCIO | CORRIDA | GARAGEM | CONFIGURAÇÕES)
## - Badge oficial de Classe & PI (A / S1 / S2) calculado pelo CarData
## - Grade de Tiles Assimétricos com animação suave de hover (Tween)
## - Configurações reais de Áudio & Vídeo integradas + Modal de Saída Forza
## ==============================================================================

@onready var garage_vp_container: SubViewportContainer = $GarageViewportContainer
@onready var garage_scene: Node3D = $GarageViewportContainer/SubViewport/GarageScene
@onready var crt_overlay: ColorRect = $CrtOverlay
@onready var legacy_margin: Control = $MarginContainer
@onready var legacy_ticker: Control = $BottomTickerBar
@onready var legacy_paint_bar: Control = $FloatingPaintBar
@onready var modals_layer: CanvasLayer = $Modals
@onready var dialog_settings: PanelContainer = $Modals/SettingsDialog
@onready var dialog_credits: PanelContainer = $Modals/CreditsDialog
@onready var dialog_quit: PanelContainer = $Modals/QuitDialog

const FORZA_CORAL := Color(1.0, 0.14, 0.36, 1.0)
const FORZA_ORANGE := Color(1.0, 0.45, 0.08, 1.0)
const FORZA_WHITE := Color(0.97, 0.98, 1.0, 1.0)
const FORZA_CARD := Color(0.055, 0.065, 0.095, 0.88)
const FORZA_DARK := Color(0.025, 0.03, 0.048, 0.94)

const PAINT_OPTIONS: Array[Dictionary] = [
	{"name": "Crimson Red", "color": Color(0.88, 0.10, 0.16, 1.0)},
	{"name": "Obsidian Black", "color": Color(0.11, 0.12, 0.16, 1.0)},
	{"name": "Horizon Cyan", "color": Color(0.0, 0.86, 1.0, 1.0)},
	{"name": "Acid Lime", "color": Color(0.75, 1.0, 0.05, 1.0)},
	{"name": "Ultra Violet", "color": Color(0.66, 0.12, 0.98, 1.0)},
	{"name": "Pearl White", "color": Color(0.94, 0.96, 0.99, 1.0)},
	{"name": "Solar Orange", "color": Color(1.0, 0.46, 0.08, 1.0)},
	{"name": "Racing Blue", "color": Color(0.10, 0.36, 0.95, 1.0)}
]

var sound_manager: Node = null
var ui_root: Control = null
var _outer_margin: MarginContainer = null
var _home_tiles_hb: HBoxContainer = null
var _topbar_hb: HBoxContainer = null
var _garage_spec_panel: PanelContainer = null
var _settings_grid: HBoxContainer = null
var _footer_keycaps_box: HFlowContainer = null
var current_tab: int = 0
var tab_buttons: Array[Button] = []
var tab_pages: Array[Control] = []
var quit_overlay: ColorRect = null

# Header PI Badge & Profile
var lbl_hdr_class: Label = null
var lbl_hdr_pi: Label = null
var lbl_hdr_car: Label = null
var lbl_hdr_profile: Label = null
var class_box_style: StyleBoxFlat = null

# Race Setup Buttons (Bots & Dificuldade na aba CORRIDA)
var bot_count_buttons: Array[Button] = []
var bot_diff_buttons: Array[Button] = []
var lan_panel: LanLobbyPanel = null

# Garage Spec Labels/Bars
var lbl_g_name: Label = null
var lbl_g_sub: Label = null
var lbl_g_count: Label = null
var bar_speed: ProgressBar = null
var bar_accel: ProgressBar = null
var bar_drift: ProgressBar = null
var bar_handling: ProgressBar = null

# Settings Controls
var sl_master: HSlider
var sl_engine: HSlider
var sl_sfx: HSlider
var sl_amb: HSlider
var sl_scale3d: HSlider
var quality_buttons: Array[Button] = []
var chk_fullscreen: CheckBox
var chk_vsync: CheckBox
var chk_cartoon: CheckBox
var chk_fps: CheckBox

func _ready() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	_init_sound_manager()
	_hide_legacy_ui()
	_build_forza_ui()
	_setup_garage_integration()
	_refresh_car_info()
	var reg := get_node_or_null("/root/GameRegistry")
	var start_tab: int = reg.consume_initial_menu_tab() if (reg and reg.has_method("consume_initial_menu_tab")) else 0
	_switch_tab(start_tab)
	_apply_menu_responsive_layout()
	var vp := get_viewport()
	if vp and not vp.size_changed.is_connected(_apply_menu_responsive_layout):
		vp.size_changed.connect(_apply_menu_responsive_layout)

func _apply_menu_responsive_layout() -> void:
	var m := UIThemeHelper.get_responsive_metrics(self)
	var is_compact: bool = bool(m["is_compact"])
	var is_narrow: bool = bool(m["is_narrow"])
	var sz: Vector2 = m["size"]
	if _outer_margin:
		_outer_margin.add_theme_constant_override("margin_left", int(m["margin_h"]))
		_outer_margin.add_theme_constant_override("margin_right", int(m["margin_h"]))
		_outer_margin.add_theme_constant_override("margin_top", int(m["margin_v"]) + 10)
		_outer_margin.add_theme_constant_override("margin_bottom", int(m["margin_v"]))
	if _topbar_hb:
		_topbar_hb.add_theme_constant_override("separation", 10 if is_compact else 16)
	if lbl_hdr_car:
		lbl_hdr_car.visible = sz.x >= 1180.0
	if _home_tiles_hb:
		_home_tiles_hb.custom_minimum_size = Vector2(0, 132 if bool(m["is_short"]) else (148 if is_compact else 166))
	if _garage_spec_panel:
		_garage_spec_panel.custom_minimum_size = Vector2(clampf(sz.x * 0.27, 250.0, 325.0), 0.0)
	if _footer_keycaps_box:
		_footer_keycaps_box.visible = sz.x >= 820.0
	for b in tab_buttons:
		b.add_theme_font_size_override("font_size", 11 if is_compact else 12)
		b.custom_minimum_size = Vector2(0, 32 if is_compact else 36)

func _hide_legacy_ui() -> void:
	for n in [legacy_margin, legacy_ticker, legacy_paint_bar, dialog_settings, dialog_credits, dialog_quit, crt_overlay]:
		if n:
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	var reg := get_node_or_null("/root/GameRegistry")
	var q: int = int(reg.graphics_quality) if (reg and "graphics_quality" in reg) else 0
	_apply_menu_viewport_quality(q)
	if reg and reg.has_signal("graphics_quality_changed") and not reg.graphics_quality_changed.is_connected(_apply_menu_viewport_quality):
		reg.graphics_quality_changed.connect(_apply_menu_viewport_quality)

func _apply_menu_viewport_quality(q: int) -> void:
	if garage_vp_container:
		# No modo Celeron, renderiza a garagem 3D em 50% (4x menos pixels!) mantendo a UI 100% nítida!
		garage_vp_container.stretch_shrink = 2 if q == 0 else 1

func _init_sound_manager() -> void:
	var sm_script = load("res://scripts/sound_manager.gd")
	if sm_script:
		sound_manager = sm_script.new()
		add_child(sound_manager)

func _setup_garage_integration() -> void:
	if garage_scene:
		garage_scene.race_launch_started.connect(func(_scene_path: String):
			if ui_root: ui_root.visible = false
			if quit_overlay: quit_overlay.visible = false
		)

# ==============================================================================
# CONSTRUÇÃO DA INTERFACE ESTILO FORZA HORIZON 5
# ==============================================================================
func _build_forza_ui() -> void:
	ui_root = Control.new()
	ui_root.name = "ForzaHorizonUI"
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui_root)
	move_child(ui_root, get_child_count() - 2)
	
	# Vinheta inferior sutil para os tiles se destacarem sobre o 3D
	var grad_rect := TextureRect.new()
	grad_rect.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	grad_rect.offset_top = -320
	grad_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.02, 0.025, 0.04, 0.0), Color(0.02, 0.025, 0.04, 0.82)])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	grad_rect.texture = gtex
	ui_root.add_child(grad_rect)
	
	_outer_margin = MarginContainer.new()
	_outer_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_outer_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outer_margin.add_theme_constant_override("margin_left", 24)
	_outer_margin.add_theme_constant_override("margin_right", 24)
	_outer_margin.add_theme_constant_override("margin_top", 22)
	_outer_margin.add_theme_constant_override("margin_bottom", 16)
	ui_root.add_child(_outer_margin)
	
	var root_vb := VBoxContainer.new()
	root_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vb.add_theme_constant_override("separation", 12)
	_outer_margin.add_child(root_vb)
	
	# 1. BARRA SUPERIOR FORZA (LOGO + ABAS + BADGE PI DO CARRO)
	root_vb.add_child(_build_forza_topbar())
	
	# 2. CONTAINER DAS 5 PÁGINAS (INÍCIO | CORRIDA | LAN LOCAL | GARAGEM | CONFIGURAÇÕES)
	var pages_holder := Control.new()
	pages_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vb.add_child(pages_holder)
	
	var p_home := _build_page_home()
	var p_race := _build_page_race()
	lan_panel = LanLobbyPanel.new()
	lan_panel.open_garage_requested.connect(func(): _switch_tab(3))
	var p_garage := _build_page_garage()
	var p_settings := _build_page_settings()
	tab_pages = [p_home, p_race, lan_panel, p_garage, p_settings]
	for p in tab_pages:
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		pages_holder.add_child(p)
		
	# 3. RODAPÉ FORZA RESPONSIVO COM KEYCAPS EM HFLOW
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 12)
	root_vb.add_child(footer)
	
	_footer_keycaps_box = HFlowContainer.new()
	_footer_keycaps_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_keycaps_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer_keycaps_box.add_theme_constant_override("h_separation", 14)
	_footer_keycaps_box.add_theme_constant_override("v_separation", 4)
	footer.add_child(_footer_keycaps_box)
	_footer_keycaps_box.add_child(UIThemeHelper.make_keycap("MOUSE", "GIRAR CÂMERA"))
	_footer_keycaps_box.add_child(UIThemeHelper.make_keycap("SCROLL", "ZOOM"))
	_footer_keycaps_box.add_child(UIThemeHelper.make_keycap("ESPAÇO", "ACELERAR"))
	_footer_keycaps_box.add_child(UIThemeHelper.make_keycap("F3", "FPS"))
	_footer_keycaps_box.add_child(UIThemeHelper.make_keycap("F11", "TELA CHEIA"))
	
	var btn_quit_sm := Button.new()
	btn_quit_sm.text = "SAIR"
	UIThemeHelper.style_button(btn_quit_sm, FORZA_CORAL, false, "log-out", true)
	btn_quit_sm.pressed.connect(func(): _show_quit_modal(true))
	footer.add_child(btn_quit_sm)
	
	_build_quit_modal()

func _build_forza_topbar() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(Color(1, 1, 1, 0.12), false, 10, 14, 8))
	
	_topbar_hb = HBoxContainer.new()
	_topbar_hb.add_theme_constant_override("separation", 14)
	bar.add_child(_topbar_hb)
	var hb := _topbar_hb
	
	# Logo RACERS estilo Forza
	var logo_hb := HBoxContainer.new()
	logo_hb.add_theme_constant_override("separation", 8)
	hb.add_child(logo_hb)
	
	var slash := ColorRect.new()
	slash.custom_minimum_size = Vector2(5, 24)
	slash.color = FORZA_CORAL
	logo_hb.add_child(slash)
	
	var logo := Label.new()
	logo.text = "RACERS"
	UIThemeHelper.style_label(logo, 20, Color.WHITE, true)
	logo_hb.add_child(logo)
	
	# Abas Horizontais Forza (compactas e responsivas — cabem até em 1024px!)
	var tabs_hb := HBoxContainer.new()
	tabs_hb.add_theme_constant_override("separation", 4)
	hb.add_child(tabs_hb)
	
	var tab_defs := [
		{"label": "INÍCIO", "icon": "play"},
		{"label": "CORRIDA", "icon": "flag"},
		{"label": "LAN", "icon": "car"},
		{"label": "GARAGEM", "icon": "palette"},
		{"label": "OPÇÕES", "icon": "settings"}
	]
	tab_buttons.clear()
	for i in range(tab_defs.size()):
		var btn := Button.new()
		btn.text = tab_defs[i]["label"]
		btn.custom_minimum_size = Vector2(0, 34)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var ic := UIThemeHelper.get_icon(tab_defs[i]["icon"])
		if ic:
			btn.icon = ic
			btn.add_theme_constant_override("h_separation", 6)
		var f := UIThemeHelper.font_display()
		if f: btn.add_theme_font_override("font", f)
		btn.add_theme_font_size_override("font_size", 11)
		var idx := i
		btn.pressed.connect(func():
			if sound_manager and sound_manager.has_method("play_toggle"):
				sound_manager.play_toggle()
			_switch_tab(idx)
		)
		tabs_hb.add_child(btn)
		tab_buttons.append(btn)
		
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)
	
	# Forza Profile (Nível + Créditos) & Car Class / PI Badge
	var pi_hb := HBoxContainer.new()
	pi_hb.add_theme_constant_override("separation", 12)
	hb.add_child(pi_hb)
	
	lbl_hdr_profile = Label.new()
	UIThemeHelper.style_label(lbl_hdr_profile, 12, Color(1.0, 0.84, 0.22), true)
	pi_hb.add_child(lbl_hdr_profile)
	
	var sep_v := ColorRect.new()
	sep_v.custom_minimum_size = Vector2(1, 20)
	sep_v.color = Color(1, 1, 1, 0.2)
	sep_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pi_hb.add_child(sep_v)
	
	lbl_hdr_car = Label.new()
	UIThemeHelper.style_label(lbl_hdr_car, 13, Color.WHITE, true)
	pi_hb.add_child(lbl_hdr_car)
	
	var pi_badge := HBoxContainer.new()
	pi_badge.add_theme_constant_override("separation", 0)
	pi_hb.add_child(pi_badge)
	
	var cls_panel := PanelContainer.new()
	class_box_style = StyleBoxFlat.new()
	class_box_style.bg_color = FORZA_CORAL
	class_box_style.content_margin_left = 10; class_box_style.content_margin_right = 10
	class_box_style.content_margin_top = 4; class_box_style.content_margin_bottom = 4
	class_box_style.corner_radius_top_left = 4; class_box_style.corner_radius_bottom_left = 4
	cls_panel.add_theme_stylebox_override("panel", class_box_style)
	lbl_hdr_class = Label.new()
	lbl_hdr_class.text = "S1"
	UIThemeHelper.style_label(lbl_hdr_class, 13, Color.WHITE, true)
	cls_panel.add_child(lbl_hdr_class)
	pi_badge.add_child(cls_panel)
	
	var num_panel := PanelContainer.new()
	var nst := StyleBoxFlat.new()
	nst.bg_color = FORZA_WHITE
	nst.content_margin_left = 10; nst.content_margin_right = 10
	nst.content_margin_top = 4; nst.content_margin_bottom = 4
	nst.corner_radius_top_right = 4; nst.corner_radius_bottom_right = 4
	num_panel.add_theme_stylebox_override("panel", nst)
	lbl_hdr_pi = Label.new()
	lbl_hdr_pi.text = "820"
	UIThemeHelper.style_label(lbl_hdr_pi, 13, Color(0.05, 0.06, 0.09), true)
	num_panel.add_child(lbl_hdr_pi)
	pi_badge.add_child(num_panel)
	
	return bar

# ==============================================================================
# PÁGINA 0: INÍCIO (FORZA BENTO TILE GRID NA PARTE INFERIOR — CARRO 3D EM DESTAQUE!)
# ==============================================================================
func _build_page_home() -> Control:
	var page := VBoxContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var top_sp := Control.new()
	top_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(top_sp)
	
	# Grade Assimétrica Forza responsiva
	_home_tiles_hb = HBoxContainer.new()
	_home_tiles_hb.custom_minimum_size = Vector2(0, 158)
	_home_tiles_hb.add_theme_constant_override("separation", 12)
	page.add_child(_home_tiles_hb)
	var tiles_hb := _home_tiles_hb
	
	# HERO TILE 1: INICIAR CORRIDA (Forza Coral destaque total!)
	var hero_play := _make_forza_tile(
		"INICIAR CORRIDA",
		"SOLO & BOTS  •  ESCOLHER CIRCUITO",
		"flag",
		FORZA_CORAL,
		true
	)
	hero_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_play.size_flags_stretch_ratio = 1.45
	hero_play.pressed.connect(func(): _switch_tab(1))
	tiles_hb.add_child(hero_play)
	
	# TILE 2: MULTIPLAYER LAN LOCAL (ATÉ 12 JOGADORES!)
	var tile_lan := _make_forza_tile(
		"LAN LOCAL",
		"ATÉ 12 JOGADORES NA REDE",
		"car",
		UIThemeHelper.COL_ACCENT_LIME,
		false
	)
	tile_lan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile_lan.size_flags_stretch_ratio = 1.05
	tile_lan.pressed.connect(func(): _switch_tab(2))
	tiles_hb.add_child(tile_lan)
	
	# TILE 3: GARAGEM & PINTURA
	var tile_garage := _make_forza_tile(
		"GARAGEM",
		"CARROS, PINTURA & CÂMERAS",
		"palette",
		UIThemeHelper.COL_ACCENT_CYAN,
		false
	)
	tile_garage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile_garage.size_flags_stretch_ratio = 1.05
	tile_garage.pressed.connect(func(): _switch_tab(3))
	tiles_hb.add_child(tile_garage)
	
	# COLUNA DIREITA DE MINI-TILES (TROCAR CARRO + SHOWROOM + CONFIG)
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_stretch_ratio = 1.25
	right_vb.add_theme_constant_override("separation", 10)
	tiles_hb.add_child(right_vb)
	
	var row_top := HBoxContainer.new()
	row_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row_top.add_theme_constant_override("separation", 10)
	right_vb.add_child(row_top)
	
	var t_prev := _make_forza_tile("ANTERIOR", "TROCAR CARRO", "chevron-left", UIThemeHelper.COL_ACCENT_LIME, false)
	t_prev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_prev.pressed.connect(_on_prev_car_pressed)
	row_top.add_child(t_prev)
	
	var t_next := _make_forza_tile("PRÓXIMO", "TROCAR CARRO", "chevron-right", UIThemeHelper.COL_ACCENT_LIME, false)
	t_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_next.pressed.connect(_on_next_car_pressed)
	row_top.add_child(t_next)
	
	var row_bot := HBoxContainer.new()
	row_bot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row_bot.add_theme_constant_override("separation", 10)
	right_vb.add_child(row_bot)
	
	var t_rev := _make_forza_tile("ACELERAR", "OUVIR MOTOR", "zap", FORZA_ORANGE, false)
	t_rev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_rev.pressed.connect(_on_rev_pressed)
	row_bot.add_child(t_rev)
	
	var t_lights := _make_forza_tile("FARÓIS", "LIGAR / DESLIGAR", "lightbulb", UIThemeHelper.COL_ACCENT_CYAN, false)
	t_lights.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lights.pressed.connect(_on_headlights_pressed)
	row_bot.add_child(t_lights)
	
	return page

# ==============================================================================
# PÁGINA 1: CORRIDA (GRADE FORZA DE EVENTOS / CIRCUITOS + CONFIGURAÇÃO DE BOTS)
# ==============================================================================
func _build_page_race() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	
	# Cabeçalho + Barra de Configuração de Bots & Dificuldade em HFlow (quebra linha automaticamente em telas menores!)
	var top_bar := HFlowContainer.new()
	top_bar.add_theme_constant_override("h_separation", 14)
	top_bar.add_theme_constant_override("v_separation", 8)
	page.add_child(top_bar)
	
	var hdr := Label.new()
	hdr.text = "EVENTOS & CIRCUITOS"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_label(hdr, 18, Color.WHITE, true)
	top_bar.add_child(hdr)
	
	var cfg_panel := PanelContainer.new()
	cfg_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(Color(1, 1, 1, 0.16), false, 8, 14, 8))
	top_bar.add_child(cfg_panel)
	
	var cfg_hb := HBoxContainer.new()
	cfg_hb.add_theme_constant_override("separation", 16)
	cfg_panel.add_child(cfg_hb)
	
	# Seletor de Quantidade de Bots
	var bots_hb := HBoxContainer.new()
	bots_hb.add_theme_constant_override("separation", 6)
	cfg_hb.add_child(bots_hb)
	
	var lbl_bots := Label.new()
	lbl_bots.text = "BOTS:"
	UIThemeHelper.style_label(lbl_bots, 11, UIThemeHelper.COL_TEXT_MUTED, true)
	bots_hb.add_child(lbl_bots)
	
	bot_count_buttons.clear()
	for cnt in [0, 3, 5, 7]:
		var b := Button.new()
		b.text = "SOLO" if cnt == 0 else "%d" % cnt
		b.custom_minimum_size = Vector2(46 if cnt > 0 else 56, 30)
		b.set_meta("bot_count", cnt)
		var c_val: int = cnt
		b.pressed.connect(func():
			if sound_manager and sound_manager.has_method("play_toggle"):
				sound_manager.play_toggle()
			var reg := get_node_or_null("/root/GameRegistry")
			if reg and reg.has_method("set_bot_count"):
				reg.set_bot_count(c_val)
			_refresh_bot_selector_styles()
		)
		bots_hb.add_child(b)
		bot_count_buttons.append(b)
	
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(1, 22)
	div.color = Color(1, 1, 1, 0.18)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cfg_hb.add_child(div)
	
	# Seletor de Dificuldade dos Drivatars
	var diff_hb := HBoxContainer.new()
	diff_hb.add_theme_constant_override("separation", 6)
	cfg_hb.add_child(diff_hb)
	
	var lbl_diff := Label.new()
	lbl_diff.text = "IA:"
	UIThemeHelper.style_label(lbl_diff, 11, UIThemeHelper.COL_TEXT_MUTED, true)
	diff_hb.add_child(lbl_diff)
	
	bot_diff_buttons.clear()
	var diff_names := ["FÁCIL", "MÉDIO", "DIFÍCIL"]
	for i in range(diff_names.size()):
		var b := Button.new()
		b.text = diff_names[i]
		b.custom_minimum_size = Vector2(68, 30)
		b.set_meta("bot_diff", i)
		var d_val: int = i
		b.pressed.connect(func():
			if sound_manager and sound_manager.has_method("play_toggle"):
				sound_manager.play_toggle()
			var reg := get_node_or_null("/root/GameRegistry")
			if reg and reg.has_method("set_bot_difficulty"):
				reg.set_bot_difficulty(d_val)
			_refresh_bot_selector_styles()
		)
		diff_hb.add_child(b)
		bot_diff_buttons.append(b)
	
	_refresh_bot_selector_styles()
	
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(hb)
	
	var registry := get_node_or_null("/root/GameRegistry")
	var tracks: Array[TrackData] = registry.get_all_tracks() if registry else []
	
	if not tracks.is_empty():
		for td in tracks:
			hb.add_child(_build_forza_track_tile(td))
	else:
		var empty := PanelContainer.new()
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
		empty.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_CORAL, true, 12))
		var elbl := Label.new()
		elbl.text = "NENHUMA PISTA CRIADA AINDA\n\nABRA O PAINEL 'RACERS STUDIO' NA GODOT (ABA PISTAS)\nE CRIE SEU PRIMEIRO CIRCUITO!"
		elbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UIThemeHelper.style_label(elbl, 16, Color.WHITE, true)
		empty.add_child(elbl)
		hb.add_child(empty)
		
	return page

func _refresh_bot_selector_styles() -> void:
	var reg := get_node_or_null("/root/GameRegistry")
	var cur_cnt: int = int(reg.bot_count) if reg else 5
	var cur_diff: int = int(reg.bot_difficulty) if reg else 1
	for b in bot_count_buttons:
		var active: bool = int(b.get_meta("bot_count")) == cur_cnt
		UIThemeHelper.style_button(b, FORZA_CORAL if active else FORZA_WHITE, active, "", true)
		b.add_theme_font_size_override("font_size", 11)
	for b in bot_diff_buttons:
		var active: bool = int(b.get_meta("bot_diff")) == cur_diff
		UIThemeHelper.style_button(b, UIThemeHelper.COL_ACCENT_CYAN if active else FORZA_WHITE, active, "", true)
		b.add_theme_font_size_override("font_size", 11)

func _build_forza_track_tile(td: TrackData) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(276, 0)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_WHITE, false, 10, 15, 13))
	
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	
	var top_strip := ColorRect.new()
	top_strip.custom_minimum_size = Vector2(0, 4)
	top_strip.color = FORZA_CORAL
	vb.add_child(top_strip)
	
	var head_hb := HBoxContainer.new()
	vb.add_child(head_hb)
	
	var lbl_t := Label.new()
	lbl_t.text = td.display_name.to_upper()
	lbl_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(lbl_t, 16, Color.WHITE, true)
	head_hb.add_child(lbl_t)
	
	var laps_lbl := Label.new()
	laps_lbl.text = "%d VOLTAS" % td.total_laps
	UIThemeHelper.style_label(laps_lbl, 11, FORZA_CORAL, true)
	head_hb.add_child(laps_lbl)
	
	var map_box := PanelContainer.new()
	map_box.custom_minimum_size = Vector2(0, 148)
	map_box.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(Color(1, 1, 1, 0.1), false, 8, 8, 8))
	var minimap := TrackMinimap.new()
	minimap.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap.setup_preview_from_scene(td.scene_path, FORZA_WHITE)
	map_box.add_child(minimap)
	vb.add_child(map_box)
	
	var lbl_d := Label.new()
	lbl_d.text = td.description.replace("\n", " • ")
	lbl_d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIThemeHelper.style_label(lbl_d, 12, UIThemeHelper.COL_TEXT_MUTED, false)
	vb.add_child(lbl_d)
	
	var btn_go := Button.new()
	btn_go.text = "INICIAR EVENTO"
	btn_go.custom_minimum_size = Vector2(0, 46)
	UIThemeHelper.style_button(btn_go, FORZA_CORAL, true, "flag", false)
	var target_scene := td.scene_path
	var track_res := td
	btn_go.pressed.connect(func():
		var reg := get_node_or_null("/root/GameRegistry")
		if reg:
			reg.selected_track = track_res
		_start_race_with_garage_exit(target_scene)
	)
	vb.add_child(btn_go)
	
	return card

# ==============================================================================
# PÁGINA 2: GARAGEM FORZA (AUTOSHOW, PINTURA CIRCULAR, CÂMERAS & TELEMETRIA)
# ==============================================================================
func _build_page_garage() -> Control:
	var page := VBoxContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var mid_hb := HBoxContainer.new()
	mid_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(mid_hb)
	
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_hb.add_child(sp)
	
	# Card lateral direito de Especificações do Carro (responsivo)
	_garage_spec_panel = PanelContainer.new()
	_garage_spec_panel.custom_minimum_size = Vector2(300, 0)
	_garage_spec_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_garage_spec_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_CORAL, true, 10, 18, 14))
	mid_hb.add_child(_garage_spec_panel)
	var spec := _garage_spec_panel
	
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 10)
	spec.add_child(svb)
	
	var nav_hb := HBoxContainer.new()
	nav_hb.add_theme_constant_override("separation", 8)
	svb.add_child(nav_hb)
	
	var bp := Button.new()
	bp.custom_minimum_size = Vector2(38, 34)
	UIThemeHelper.style_button(bp, FORZA_WHITE, false, "chevron-left", true)
	bp.pressed.connect(_on_prev_car_pressed)
	nav_hb.add_child(bp)
	
	lbl_g_count = Label.new()
	lbl_g_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_g_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(lbl_g_count, 11, FORZA_CORAL, true)
	nav_hb.add_child(lbl_g_count)
	
	var bn := Button.new()
	bn.custom_minimum_size = Vector2(38, 34)
	UIThemeHelper.style_button(bn, FORZA_WHITE, false, "chevron-right", true)
	bn.pressed.connect(_on_next_car_pressed)
	nav_hb.add_child(bn)
	
	lbl_g_name = Label.new()
	UIThemeHelper.style_label(lbl_g_name, 22, Color.WHITE, true)
	svb.add_child(lbl_g_name)
	
	lbl_g_sub = Label.new()
	UIThemeHelper.style_label(lbl_g_sub, 12, UIThemeHelper.COL_TEXT_MUTED, false)
	svb.add_child(lbl_g_sub)
	
	svb.add_child(HSeparator.new())
	
	bar_speed = _add_stat_row(svb, "VELOCIDADE", FORZA_CORAL)
	bar_accel = _add_stat_row(svb, "ACELERAÇÃO", FORZA_ORANGE)
	bar_drift = _add_stat_row(svb, "DRIFT", UIThemeHelper.COL_ACCENT_LIME)
	bar_handling = _add_stat_row(svb, "CONTROLE", UIThemeHelper.COL_ACCENT_CYAN)
	
	# Barra inferior de Pintura & Câmeras em HFlow (quebra linha com elegância em telas menores!)
	var dock := PanelContainer.new()
	dock.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(Color(1, 1, 1, 0.16), false, 10, 16, 10))
	page.add_child(dock)
	
	var dhb := HFlowContainer.new()
	dhb.add_theme_constant_override("h_separation", 16)
	dhb.add_theme_constant_override("v_separation", 8)
	dock.add_child(dhb)
	
	var paint_hb := HBoxContainer.new()
	paint_hb.add_theme_constant_override("separation", 8)
	dhb.add_child(paint_hb)
	
	var plbl := Label.new()
	plbl.text = "PINTURA"
	UIThemeHelper.style_label(plbl, 11, UIThemeHelper.COL_TEXT_MUTED, true)
	paint_hb.add_child(plbl)
	
	for item in PAINT_OPTIONS:
		var c: Color = item["color"]
		var sw := UIThemeHelper.make_color_swatch(c, item["name"])
		sw.custom_minimum_size = Vector2(30, 30)
		sw.pressed.connect(func():
			if sound_manager and sound_manager.has_method("play_toggle"): sound_manager.play_toggle()
			if garage_scene: garage_scene.set_paint_color(c)
			var lm := get_node_or_null("/root/LanManager")
			if lm and lm.is_lan_active: lm.sync_local_player_profile()
		)
		paint_hb.add_child(sw)
		
	var cam_hb := HBoxContainer.new()
	cam_hb.add_theme_constant_override("separation", 6)
	dhb.add_child(cam_hb)
	
	var views := [
		{"name": "3/4", "mode": garage_scene.CameraMode.SHOWROOM if garage_scene else 0},
		{"name": "INSPEÇÃO", "mode": garage_scene.CameraMode.INSPECT if garage_scene else 1},
		{"name": "FRENTE", "mode": garage_scene.CameraMode.FRONT if garage_scene else 2},
		{"name": "TRASEIRA", "mode": garage_scene.CameraMode.REAR if garage_scene else 3},
		{"name": "RODAS", "mode": garage_scene.CameraMode.WHEEL if garage_scene else 4}
	]
	for v in views:
		var btn := Button.new()
		btn.text = v["name"]
		UIThemeHelper.style_button(btn, FORZA_WHITE, false, "camera", true)
		var mv = v["mode"]
		btn.pressed.connect(func():
			if sound_manager and sound_manager.has_method("play_click"): sound_manager.play_click()
			if garage_scene: garage_scene.set_camera_mode(mv)
		)
		cam_hb.add_child(btn)
		
	return page

# ==============================================================================
# PÁGINA 3: CONFIGURAÇÕES FORZA (RESPONSIVO COM SCROLL PARA TELAS MENORES)
# ==============================================================================
func _build_page_settings() -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	
	_settings_grid = HBoxContainer.new()
	_settings_grid.add_theme_constant_override("separation", 16)
	center.add_child(_settings_grid)
	var grid := _settings_grid
	
	# Coluna 1: Áudio
	var card_audio := PanelContainer.new()
	card_audio.custom_minimum_size = Vector2(345, 0)
	card_audio.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_CORAL, true, 12, 20, 16))
	grid.add_child(card_audio)
	
	var avb := VBoxContainer.new()
	avb.add_theme_constant_override("separation", 14)
	card_audio.add_child(avb)
	
	var la := Label.new()
	la.text = "ÁUDIO"
	UIThemeHelper.style_label(la, 20, Color.WHITE, true)
	avb.add_child(la)
	
	sl_master = _add_audio_slider(avb, "VOLUME GERAL", func(v: float):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_master_volume(v / 100.0)
	)
	sl_engine = _add_audio_slider(avb, "MOTOR & TURBO", func(v: float):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_engine_volume(v / 100.0)
	)
	sl_sfx = _add_audio_slider(avb, "EFEITOS (PNEUS / BOV / ESCAPE)", func(v: float):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_sfx_volume(v / 100.0)
	)
	sl_amb = _add_audio_slider(avb, "AMBIENTE (CHUVA / VENTO)", func(v: float):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_ambience_volume(v / 100.0)
	)
	
	# Coluna 2: Vídeo & Desempenho
	var card_vid := PanelContainer.new()
	card_vid.custom_minimum_size = Vector2(355, 0)
	card_vid.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(UIThemeHelper.COL_ACCENT_CYAN, true, 12, 20, 16))
	grid.add_child(card_vid)
	
	var vvb := VBoxContainer.new()
	vvb.add_theme_constant_override("separation", 11)
	card_vid.add_child(vvb)
	
	var lv := Label.new()
	lv.text = "VÍDEO & DESEMPENHO"
	UIThemeHelper.style_label(lv, 20, Color.WHITE, true)
	vvb.add_child(lv)
	
	# Presets de Qualidade Gráfica (CELERON / LEVE / ALTO)
	var qlbl := Label.new()
	qlbl.text = "PERFIL GRÁFICO (OTIMIZAÇÃO)"
	UIThemeHelper.style_label(qlbl, 11, UIThemeHelper.COL_TEXT_MUTED, true)
	vvb.add_child(qlbl)
	
	var qhb := HBoxContainer.new()
	qhb.add_theme_constant_override("separation", 8)
	vvb.add_child(qhb)
	quality_buttons.clear()
	var q_names := ["CELERON", "LEVE", "ALTO"]
	for i in range(q_names.size()):
		var qb := Button.new()
		qb.text = q_names[i]
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.custom_minimum_size = Vector2(0, 34)
		qb.set_meta("quality", i)
		var qi := i
		qb.pressed.connect(func():
			var reg := get_node_or_null("/root/GameRegistry")
			if reg and reg.has_method("set_graphics_quality"):
				reg.set_graphics_quality(qi)
			_sync_settings_ui()
		)
		qhb.add_child(qb)
		quality_buttons.append(qb)
	
	sl_scale3d = _add_audio_slider(vvb, "RESOLUÇÃO 3D (UI SEMPRE HD)", func(v: float):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg and reg.has_method("set_render_scale_3d"):
			reg.set_render_scale_3d(v / 100.0)
	)
	sl_scale3d.min_value = 50.0
	sl_scale3d.max_value = 100.0
	sl_scale3d.step = 5.0
	
	var fb := UIThemeHelper.font_bold()
	chk_fullscreen = CheckBox.new()
	chk_fullscreen.text = "  TELA CHEIA [F11]"
	if fb: chk_fullscreen.add_theme_font_override("font", fb)
	chk_fullscreen.toggled.connect(func(on: bool):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_fullscreen(on)
	)
	vvb.add_child(chk_fullscreen)
	var reg_fs := get_node_or_null("/root/GameRegistry")
	if reg_fs and not reg_fs.fullscreen_changed.is_connected(_on_fullscreen_changed):
		reg_fs.fullscreen_changed.connect(_on_fullscreen_changed)
	
	chk_vsync = CheckBox.new()
	chk_vsync.text = "  V-SYNC (SINCRONIA VERTICAL)"
	if fb: chk_vsync.add_theme_font_override("font", fb)
	chk_vsync.toggled.connect(func(on: bool):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)
	)
	vvb.add_child(chk_vsync)
	
	chk_cartoon = CheckBox.new()
	chk_cartoon.text = "  SHADER CARTOON & OUTLINES"
	if fb: chk_cartoon.add_theme_font_override("font", fb)
	chk_cartoon.toggled.connect(func(on: bool):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg: reg.set_cartoon_shader_enabled(on)
	)
	vvb.add_child(chk_cartoon)
	
	chk_fps = CheckBox.new()
	chk_fps.text = "  MOSTRAR CONTADOR DE FPS [F3]"
	if fb: chk_fps.add_theme_font_override("font", fb)
	chk_fps.toggled.connect(func(on: bool):
		var reg := get_node_or_null("/root/GameRegistry")
		if reg and reg.has_method("set_show_fps"):
			reg.set_show_fps(on)
	)
	vvb.add_child(chk_fps)
	
	return scroll

func _add_audio_slider(parent: VBoxContainer, title: String, cb: Callable) -> HSlider:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	parent.add_child(vb)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_label(lbl, 12, UIThemeHelper.COL_TEXT_MAIN, false)
	hb.add_child(lbl)
	var vlbl := Label.new()
	vlbl.text = "85%"
	UIThemeHelper.style_label(vlbl, 12, FORZA_CORAL, true)
	hb.add_child(vlbl)
	var sl := HSlider.new()
	sl.min_value = 0.0; sl.max_value = 100.0; sl.step = 1.0; sl.value = 85.0
	sl.value_changed.connect(func(v: float):
		vlbl.text = "%d%%" % int(v)
		cb.call(v)
	)
	vb.add_child(sl)
	return sl

func _on_fullscreen_changed(enabled: bool) -> void:
	if chk_fullscreen:
		chk_fullscreen.set_pressed_no_signal(enabled)

func _sync_settings_ui() -> void:
	var reg := get_node_or_null("/root/GameRegistry")
	if reg:
		sl_master.value = reg.master_volume * 100.0
		sl_engine.value = reg.engine_volume * 100.0
		sl_sfx.value = reg.sfx_volume * 100.0
		sl_amb.value = reg.ambience_volume * 100.0
		chk_cartoon.set_pressed_no_signal(reg.cartoon_shader_enabled)
		chk_fullscreen.set_pressed_no_signal(reg.is_fullscreen())
		if chk_fps and "show_fps" in reg:
			chk_fps.set_pressed_no_signal(reg.show_fps)
		if sl_scale3d and "render_scale_3d" in reg:
			sl_scale3d.value = round(reg.render_scale_3d * 100.0)
		var cur_q: int = int(reg.graphics_quality) if "graphics_quality" in reg else 0
		for qb in quality_buttons:
			var act: bool = int(qb.get_meta("quality")) == cur_q
			UIThemeHelper.style_button(qb, UIThemeHelper.COL_ACCENT_LIME if act else FORZA_WHITE, act, "", true)
			qb.add_theme_font_size_override("font_size", 11)
	else:
		var mode := DisplayServer.window_get_mode()
		chk_fullscreen.set_pressed_no_signal(mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_FULLSCREEN)
	chk_vsync.set_pressed_no_signal(DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED)

# ==============================================================================
# FORZA TILE COMPONENT + ANIMAÇÃO SUAVE DE HOVER (TWEEN)
# ==============================================================================
func _make_forza_tile(title: String, subtitle: String, icon_name: String, accent: Color, is_hero: bool) -> Button:
	var btn := Button.new()
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.clip_contents = true
	
	var st_norm := StyleBoxFlat.new()
	st_norm.bg_color = accent if is_hero else FORZA_CARD
	st_norm.border_color = Color(1, 1, 1, 0.25) if is_hero else Color(1, 1, 1, 0.14)
	st_norm.border_width_left = 1; st_norm.border_width_top = 3 if not is_hero else 1
	st_norm.border_width_right = 1; st_norm.border_width_bottom = 1
	if not is_hero:
		st_norm.border_color = Color(accent.r, accent.g, accent.b, 0.75)
	st_norm.corner_radius_top_left = 8; st_norm.corner_radius_top_right = 8
	st_norm.corner_radius_bottom_left = 8; st_norm.corner_radius_bottom_right = 8
	st_norm.shadow_color = Color(0, 0, 0, 0.45)
	st_norm.shadow_size = 14
	
	var st_hover := st_norm.duplicate() as StyleBoxFlat
	st_hover.bg_color = accent.lightened(0.12) if is_hero else Color(0.11, 0.13, 0.19, 0.96)
	st_hover.border_color = FORZA_WHITE
	st_hover.border_width_left = 2; st_hover.border_width_top = 3; st_hover.border_width_right = 2; st_hover.border_width_bottom = 2
	
	btn.add_theme_stylebox_override("normal", st_norm)
	btn.add_theme_stylebox_override("hover", st_hover)
	btn.add_theme_stylebox_override("pressed", st_hover)
	btn.add_theme_stylebox_override("focus", st_hover)
	
	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	btn.add_child(pad)
	
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_END
	vb.add_theme_constant_override("separation", 3)
	pad.add_child(vb)
	
	var ic_tex := UIThemeHelper.get_icon(icon_name)
	if ic_tex:
		var ic_rect := TextureRect.new()
		ic_rect.texture = ic_tex
		ic_rect.custom_minimum_size = Vector2(24 if is_hero else 18, 24 if is_hero else 18)
		ic_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic_rect.modulate = Color.WHITE if is_hero else accent
		ic_rect.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		ic_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(ic_rect)
		
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sp)
	
	var l_title := Label.new()
	l_title.text = title
	l_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(l_title, 18 if is_hero else 13, Color.WHITE, true)
	vb.add_child(l_title)
	
	var l_sub := Label.new()
	l_sub.text = subtitle
	l_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(l_sub, 10, Color(1, 1, 1, 0.85) if is_hero else UIThemeHelper.COL_TEXT_MUTED, false)
	vb.add_child(l_sub)
	
	# Animação de hover suave estilo Forza
	btn.mouse_entered.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2(1.025, 1.025), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func():
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	return btn

func _add_stat_row(parent: VBoxContainer, title: String, col: Color) -> ProgressBar:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = title
	UIThemeHelper.style_label(lbl, 11, UIThemeHelper.COL_TEXT_MUTED, false)
	row.add_child(lbl)
	var pb := ProgressBar.new()
	pb.min_value = 0.0; pb.max_value = 100.0; pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 7)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.09)
	bg.corner_radius_top_left = 3; bg.corner_radius_top_right = 3; bg.corner_radius_bottom_left = 3; bg.corner_radius_bottom_right = 3
	pb.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.corner_radius_top_left = 3; fill.corner_radius_top_right = 3; fill.corner_radius_bottom_left = 3; fill.corner_radius_bottom_right = 3
	pb.add_theme_stylebox_override("fill", fill)
	row.add_child(pb)
	return pb

func _build_quit_modal() -> void:
	quit_overlay = ColorRect.new()
	quit_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	quit_overlay.color = Color(0.02, 0.025, 0.04, 0.78)
	quit_overlay.visible = false
	add_child(quit_overlay)
	
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	quit_overlay.add_child(cc)
	
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(380, 0)
	panel.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_CORAL, true, 12, 24, 20))
	cc.add_child(panel)
	
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	panel.add_child(vb)
	
	var lt := Label.new()
	lt.text = "SAIR DO JOGO?"
	UIThemeHelper.style_label(lt, 22, Color.WHITE, true)
	vb.add_child(lt)
	
	var ls := Label.new()
	ls.text = "Tem certeza que deseja encerrar o Racers?"
	UIThemeHelper.style_label(ls, 13, UIThemeHelper.COL_TEXT_MUTED, false)
	vb.add_child(ls)
	
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	vb.add_child(hb)
	
	var bc := Button.new()
	bc.text = "CANCELAR"
	bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(bc, FORZA_WHITE, false)
	bc.pressed.connect(func(): _show_quit_modal(false))
	hb.add_child(bc)
	
	var bq := Button.new()
	bq.text = "SAIR AGORA"
	bq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(bq, FORZA_CORAL, true)
	bq.pressed.connect(func(): get_tree().quit())
	hb.add_child(bq)

func _show_quit_modal(show_flag: bool) -> void:
	if quit_overlay:
		quit_overlay.visible = show_flag

# ==============================================================================
# NAVEGAÇÃO DE ABAS & DADOS DO CARRO
# ==============================================================================
func _switch_tab(idx: int) -> void:
	current_tab = idx
	for i in range(tab_pages.size()):
		tab_pages[i].visible = (i == idx)
	for i in range(tab_buttons.size()):
		var b := tab_buttons[i]
		var active := (i == idx)
		var st := StyleBoxFlat.new()
		st.bg_color = FORZA_WHITE if active else Color(0, 0, 0, 0)
		st.border_color = FORZA_CORAL if active else Color(0, 0, 0, 0)
		st.border_width_bottom = 3 if active else 0
		st.corner_radius_top_left = 4; st.corner_radius_top_right = 4
		st.content_margin_left = 14; st.content_margin_right = 14
		var st_h := st.duplicate() as StyleBoxFlat
		if not active:
			st_h.bg_color = Color(1, 1, 1, 0.1)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st_h)
		b.add_theme_stylebox_override("pressed", st_h)
		b.add_theme_stylebox_override("focus", st)
		var tc := Color(0.04, 0.05, 0.08) if active else Color(0.85, 0.88, 0.94)
		b.add_theme_color_override("font_color", tc)
		b.add_theme_color_override("font_hover_color", tc if active else Color.WHITE)
		b.add_theme_color_override("icon_normal_color", FORZA_CORAL if active else Color(0.75, 0.80, 0.90))
		b.add_theme_color_override("icon_hover_color", FORZA_CORAL if active else Color.WHITE)
		
	if idx == 2 and lan_panel:
		lan_panel.on_tab_activated()
	elif lan_panel:
		lan_panel.on_tab_deactivated()
	if idx == 3 and garage_scene:
		garage_scene.set_camera_mode(garage_scene.CameraMode.INSPECT)
	elif garage_scene:
		garage_scene.set_camera_mode(garage_scene.CameraMode.SHOWROOM)
	if idx == 4:
		_sync_settings_ui()

func _refresh_car_info() -> void:
	var registry := get_node_or_null("/root/GameRegistry")
	if not registry or not registry.selected_car:
		return
	var c: CarData = registry.selected_car
	var st := c.get_stats_normalized()
	var pi: int = clampi(int(round(520.0 + (st["speed"] * 0.35 + st["accel"] * 0.35 + st["handling"] * 0.30) * 450.0)), 500, 999)
	var cls := "A"
	var cls_col := Color(0.95, 0.25, 0.25)
	if pi >= 901:
		cls = "S2"; cls_col = Color(0.15, 0.42, 0.98)
	elif pi >= 801:
		cls = "S1"; cls_col = Color(0.62, 0.22, 0.92)
	elif pi >= 701:
		cls = "A"; cls_col = FORZA_CORAL
	else:
		cls = "B"; cls_col = FORZA_ORANGE
		
	if lbl_hdr_class: lbl_hdr_class.text = cls
	if class_box_style: class_box_style.bg_color = cls_col
	if lbl_hdr_pi: lbl_hdr_pi.text = str(pi)
	if lbl_hdr_car: lbl_hdr_car.text = c.display_name.to_upper()
	if lbl_hdr_profile:
		lbl_hdr_profile.text = "NVL %d  •  %d CR" % [int(registry.player_level), int(registry.player_credits)]
	
	if lbl_g_count: lbl_g_count.text = "GARAGEM  %02d / %02d" % [registry.selected_car_index + 1, registry.cars.size()]
	if lbl_g_name: lbl_g_name.text = c.display_name.to_upper()
	if lbl_g_sub: lbl_g_sub.text = "%s  •  %d KM/H  •  %d KG" % [c.subtitle.to_upper(), int(c.top_speed_kmh), int(c.mass_kg)]
	if bar_speed: bar_speed.value = st["speed"] * 100.0
	if bar_accel: bar_accel.value = st["accel"] * 100.0
	if bar_drift: bar_drift.value = st["drift"] * 100.0
	if bar_handling: bar_handling.value = st["handling"] * 100.0

func _gui_input(event: InputEvent) -> void:
	if garage_scene and garage_scene.has_method("handle_orbit_input"):
		if garage_scene.handle_orbit_input(event):
			accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			if quit_overlay and quit_overlay.visible:
				_show_quit_modal(false)
			elif current_tab != 0:
				_switch_tab(0)
			else:
				_show_quit_modal(true)
			get_viewport().set_input_as_handled()
			return
	if garage_scene and garage_scene.has_method("handle_orbit_input"):
		garage_scene.handle_orbit_input(event)

func _on_prev_car_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_click"): sound_manager.play_click()
	var registry := get_node_or_null("/root/GameRegistry")
	if registry:
		var c: CarData = registry.select_prev_car()
		if c and garage_scene and garage_scene.has_method("load_car"):
			garage_scene.load_car(c)
		_refresh_car_info()
		var lm := get_node_or_null("/root/LanManager")
		if lm and lm.is_lan_active: lm.sync_local_player_profile()

func _on_next_car_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_click"): sound_manager.play_click()
	var registry := get_node_or_null("/root/GameRegistry")
	if registry:
		var c: CarData = registry.select_next_car()
		if c and garage_scene and garage_scene.has_method("load_car"):
			garage_scene.load_car(c)
		_refresh_car_info()
		var lm := get_node_or_null("/root/LanManager")
		if lm and lm.is_lan_active: lm.sync_local_player_profile()

func _on_headlights_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_toggle"): sound_manager.play_toggle()
	if garage_scene: garage_scene.toggle_headlights()

func _on_rev_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_rev"): sound_manager.play_rev(1.0)
	if garage_scene: garage_scene.rev_engine()

func _start_race_with_garage_exit(target_scene: String) -> void:
	if garage_scene and garage_scene.has_method("launch_race"):
		garage_scene.launch_race(target_scene)
	else:
		get_tree().change_scene_to_file(target_scene)
