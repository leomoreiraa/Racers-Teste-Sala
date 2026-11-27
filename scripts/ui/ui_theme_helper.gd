class_name UIThemeHelper
extends RefCounted

## Design System AAA Motorsport (Forza / Gran Turismo style)
## Tipografia: Google Fonts Orbitron & Rajdhani | Ícones: Lucide SVG

const FONT_DISPLAY_PATH := "res://assets/fonts/Orbitron-Variable.ttf"
const FONT_BOLD_PATH := "res://assets/fonts/Rajdhani-Bold.ttf"
const FONT_SEMI_PATH := "res://assets/fonts/Rajdhani-SemiBold.ttf"
const ICONS_DIR := "res://assets/ui/icons/"

const COL_BG_GLASS := Color(0.04, 0.05, 0.075, 0.84)
const COL_BG_CARD := Color(0.06, 0.075, 0.11, 0.90)
const COL_BG_DARK := Color(0.025, 0.03, 0.05, 0.96)
const COL_BORDER_SUBTLE := Color(1.0, 1.0, 1.0, 0.13)
const COL_ACCENT_LIME := Color(0.83, 1.0, 0.0, 1.0)
const COL_ACCENT_CYAN := Color(0.0, 0.88, 1.0, 1.0)
const COL_ACCENT_RED := Color(1.0, 0.18, 0.34, 1.0)
const COL_ACCENT_GOLD := Color(1.0, 0.76, 0.15, 1.0)
const COL_TEXT_MAIN := Color(0.96, 0.97, 1.0, 1.0)
const COL_TEXT_MUTED := Color(0.62, 0.69, 0.80, 0.92)

static var _font_display: Font = null
static var _font_bold: Font = null
static var _font_semi: Font = null
static var _icon_cache: Dictionary = {}

static func font_display() -> Font:
	if _font_display == null and ResourceLoader.exists(FONT_DISPLAY_PATH):
		_font_display = load(FONT_DISPLAY_PATH)
	return _font_display

static func font_bold() -> Font:
	if _font_bold == null and ResourceLoader.exists(FONT_BOLD_PATH):
		_font_bold = load(FONT_BOLD_PATH)
	return _font_bold

static func font_semi() -> Font:
	if _font_semi == null and ResourceLoader.exists(FONT_SEMI_PATH):
		_font_semi = load(FONT_SEMI_PATH)
	return _font_semi

static func get_icon(icon_name: String) -> Texture2D:
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name]
	var path := ICONS_DIR + icon_name + ".svg"
	if ResourceLoader.exists(path):
		var tex = load(path)
		if tex is Texture2D:
			_icon_cache[icon_name] = tex
			return tex
	return null

static func make_glass_panel(border_color: Color = COL_BORDER_SUBTLE, left_accent: bool = false, radius: int = 12, pad_h: int = 20, pad_v: int = 16) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = COL_BG_GLASS
	st.border_color = border_color
	st.border_width_left = 4 if left_accent else 1
	st.border_width_top = 1
	st.border_width_right = 1
	st.border_width_bottom = 1
	st.corner_radius_top_left = radius
	st.corner_radius_top_right = radius
	st.corner_radius_bottom_left = radius
	st.corner_radius_bottom_right = radius
	st.content_margin_left = pad_h
	st.content_margin_right = pad_h
	st.content_margin_top = pad_v
	st.content_margin_bottom = pad_v
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.52)
	st.shadow_size = 18
	st.shadow_offset = Vector2(0, 8)
	return st

static func make_hud_glass(border_color: Color = Color(1.0, 1.0, 1.0, 0.32), left_accent: bool = false, radius: int = 10, pad_h: int = 16, pad_v: int = 10) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.14, 0.17, 0.22, 0.32)
	st.border_color = border_color
	st.border_width_left = 4 if left_accent else 1
	st.border_width_top = 1
	st.border_width_right = 1
	st.border_width_bottom = 1
	st.corner_radius_top_left = radius
	st.corner_radius_top_right = radius
	st.corner_radius_bottom_left = radius
	st.corner_radius_bottom_right = radius
	st.content_margin_left = pad_h
	st.content_margin_right = pad_h
	st.content_margin_top = pad_v
	st.content_margin_bottom = pad_v
	return st

static func make_pill_panel(bg_col: Color = Color(0.14, 0.17, 0.22, 0.34), border_col: Color = Color(1.0, 1.0, 1.0, 0.26)) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = border_col
	st.border_width_left = 1
	st.border_width_top = 1
	st.border_width_right = 1
	st.border_width_bottom = 1
	st.corner_radius_top_left = 20
	st.corner_radius_top_right = 20
	st.corner_radius_bottom_left = 20
	st.corner_radius_bottom_right = 20
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 6
	st.content_margin_bottom = 6
	return st

static func style_button(btn: Button, accent: Color = COL_ACCENT_CYAN, primary: bool = false, icon_name: String = "", pill: bool = false) -> void:
	var f := font_display() if primary else font_bold()
	if f:
		btn.add_theme_font_override("font", f)
	btn.add_theme_font_size_override("font_size", 14 if primary else 13)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT if (not primary and not pill and not icon_name.is_empty()) else HORIZONTAL_ALIGNMENT_CENTER
	
	if not icon_name.is_empty():
		var ic := get_icon(icon_name)
		if ic:
			btn.icon = ic
			btn.expand_icon = false
			btn.add_theme_constant_override("h_separation", 10)
			
	var rad := 20 if pill else 8
	var st_norm := StyleBoxFlat.new()
	st_norm.bg_color = accent if primary else Color(0.075, 0.095, 0.14, 0.88)
	st_norm.border_color = accent if primary else Color(accent.r, accent.g, accent.b, 0.35)
	st_norm.border_width_left = 3 if (not primary and not pill) else 1
	st_norm.border_width_top = 1
	st_norm.border_width_right = 1
	st_norm.border_width_bottom = 1
	st_norm.corner_radius_top_left = rad
	st_norm.corner_radius_top_right = rad
	st_norm.corner_radius_bottom_left = rad
	st_norm.corner_radius_bottom_right = rad
	st_norm.content_margin_left = 18
	st_norm.content_margin_right = 18
	st_norm.content_margin_top = 10
	st_norm.content_margin_bottom = 10
	if primary:
		st_norm.shadow_color = Color(accent.r, accent.g, accent.b, 0.28)
		st_norm.shadow_size = 12
		
	var st_hover := st_norm.duplicate() as StyleBoxFlat
	st_hover.bg_color = accent.lightened(0.12) if primary else Color(accent.r, accent.g, accent.b, 0.22)
	st_hover.border_color = accent
	st_hover.border_width_left = 4 if (not primary and not pill) else 1
	
	var st_press := st_norm.duplicate() as StyleBoxFlat
	st_press.bg_color = accent.darkened(0.12) if primary else Color(accent.r, accent.g, accent.b, 0.36)
	
	btn.add_theme_stylebox_override("normal", st_norm)
	btn.add_theme_stylebox_override("hover", st_hover)
	btn.add_theme_stylebox_override("pressed", st_press)
	btn.add_theme_stylebox_override("focus", st_hover)
	
	var txt_col := Color(0.03, 0.04, 0.06, 1.0) if primary else COL_TEXT_MAIN
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col if primary else Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	btn.add_theme_color_override("icon_normal_color", txt_col if primary else accent)
	btn.add_theme_color_override("icon_hover_color", txt_col if primary else Color.WHITE)
	btn.add_theme_color_override("icon_pressed_color", txt_col if primary else accent)

static func make_color_swatch(color: Color, tooltip: String) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(36, 36)
	btn.tooltip_text = tooltip
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	
	var st := StyleBoxFlat.new()
	st.bg_color = color
	st.border_color = Color(1, 1, 1, 0.45)
	st.border_width_left = 2; st.border_width_top = 2; st.border_width_right = 2; st.border_width_bottom = 2
	st.corner_radius_top_left = 18; st.corner_radius_top_right = 18
	st.corner_radius_bottom_left = 18; st.corner_radius_bottom_right = 18
	
	var st_h := st.duplicate() as StyleBoxFlat
	st_h.border_color = Color.WHITE
	st_h.border_width_left = 3; st_h.border_width_top = 3; st_h.border_width_right = 3; st_h.border_width_bottom = 3
	st_h.shadow_color = Color(color.r, color.g, color.b, 0.55)
	st_h.shadow_size = 8
	
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", st_h)
	btn.add_theme_stylebox_override("pressed", st_h)
	btn.add_theme_stylebox_override("focus", st_h)
	return btn

static func make_keycap(key_text: String, action_text: String) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.14, 0.17, 0.24, 0.92)
	st.border_color = Color(1, 1, 1, 0.25)
	st.border_width_left = 1; st.border_width_top = 1; st.border_width_right = 1; st.border_width_bottom = 2
	st.corner_radius_top_left = 4; st.corner_radius_top_right = 4; st.corner_radius_bottom_left = 4; st.corner_radius_bottom_right = 4
	st.content_margin_left = 7; st.content_margin_right = 7; st.content_margin_top = 2; st.content_margin_bottom = 2
	cap.add_theme_stylebox_override("panel", st)
	
	var k_lbl := Label.new()
	k_lbl.text = key_text
	style_label(k_lbl, 10, COL_ACCENT_LIME, true)
	cap.add_child(k_lbl)
	hb.add_child(cap)
	
	var a_lbl := Label.new()
	a_lbl.text = action_text
	style_label(a_lbl, 11, COL_TEXT_MUTED, false)
	hb.add_child(a_lbl)
	return hb

static func style_label(lbl: Label, size: int = 14, color: Color = COL_TEXT_MAIN, display: bool = false) -> void:
	var f := font_display() if display else font_bold()
	if f:
		lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)

## Retorna métricas responsivas combinando viewport virtual + tamanho real da janela!
static func get_responsive_metrics(node: Node) -> Dictionary:
	var virt_sz := Vector2(1280.0, 720.0)
	var eff_sz := virt_sz
	if node and node.is_inside_tree():
		var vp := node.get_viewport()
		if vp:
			var r := vp.get_visible_rect().size
			if r.x > 100.0 and r.y > 100.0:
				virt_sz = r
				eff_sz = r
		var win := node.get_window()
		if win and win.size.x > 100 and win.size.y > 100:
			eff_sz = Vector2(minf(virt_sz.x, float(win.size.x)), minf(virt_sz.y, float(win.size.y)))
	var scale_f: float = clampf(minf(eff_sz.x / 1280.0, eff_sz.y / 720.0), 0.72, 1.15)
	var is_compact: bool = (eff_sz.x < 1180.0 or eff_sz.y < 690.0)
	var is_narrow: bool = (eff_sz.x < 1000.0)
	var is_short: bool = (eff_sz.y < 660.0)
	return {
		"size": eff_sz,
		"virtual_size": virt_sz,
		"scale": scale_f,
		"is_compact": is_compact,
		"is_narrow": is_narrow,
		"is_short": is_short,
		"margin_h": 14 if is_narrow else (20 if is_compact else 26),
		"margin_v": 10 if is_short else (14 if is_compact else 18)
	}
