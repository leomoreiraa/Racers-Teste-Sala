class_name MotorsportSpeedometer
extends Control

## Cluster Radial Motorsport AAA 100% Responsivo (escala proporcional a `size`)!
## Arco segmentado de 30 LEDs de RPM, Velocímetro Orbitron, Marcha em destaque e Pedais.

var speed_kmh: float = 0.0
var rpm: float = 1100.0
var max_rpm: float = 8500.0
var gear_text: String = "1"
var throttle: float = 0.0
var brake: float = 0.0
var drift_deg: float = 0.0
var is_drifting: bool = false

var _display_rpm: float = 1100.0
var _redline_blink: float = 0.0
var _redraw_accum: float = 0.0

func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(196, 196)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_display_rpm = lerpf(_display_rpm, rpm, clampf(delta * 18.0, 0.0, 1.0))
	if _display_rpm > 7700.0:
		_redline_blink += delta * 18.0
	else:
		_redline_blink = 0.0
	_redraw_accum += delta
	if _redraw_accum >= 0.033: # 30 Hz suave
		_redraw_accum = 0.0
		queue_redraw()

func _draw() -> void:
	var min_dim: float = minf(size.x, size.y)
	if min_dim < 40.0:
		return
	var s: float = min_dim / 236.0
	var center := size * 0.5
	var radius: float = min_dim * 0.45

	# 1. Fundo circular translúcido proporcional
	draw_circle(center, radius + 5.0 * s, Color(0.12, 0.15, 0.20, 0.36))
	draw_arc(center, radius + 5.0 * s, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.32), maxf(1.2, 1.5 * s), true)
	draw_arc(center, radius - 18.0 * s, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.12), 1.0, true)

	# 2. Arco de RPM com 30 segmentos LED (135° até 405°)
	var start_deg: float = 135.0
	var end_deg: float = 405.0
	var segments: int = 30
	var rpm_norm: float = clampf((_display_rpm - 800.0) / (max_rpm - 800.0), 0.0, 1.0)
	var lit_count: int = int(round(rpm_norm * float(segments)))
	var blink_on: bool = sin(_redline_blink) > -0.2

	for i in range(segments):
		var t0: float = float(i) / float(segments)
		var t1: float = (float(i) + 0.72) / float(segments)
		var a0: float = deg_to_rad(lerpf(start_deg, end_deg, t0))
		var a1: float = deg_to_rad(lerpf(start_deg, end_deg, t1))

		var seg_col := Color(1.0, 1.0, 1.0, 0.18)
		if i < lit_count:
			if t0 >= 0.84:
				seg_col = UIThemeHelper.COL_ACCENT_RED if blink_on else Color(1.0, 0.18, 0.34, 0.45)
			elif t0 >= 0.65:
				seg_col = Color(1.0, 0.82, 0.22, 0.98)
			else:
				seg_col = Color(0.97, 0.98, 1.0, 0.96)
		elif t0 >= 0.84:
			seg_col = Color(1.0, 0.18, 0.34, 0.32)

		draw_arc(center, radius - 6.0 * s, a0, a1, 3, seg_col, maxf(4.0, 9.2 * s), true)

	# 3. Barras laterais inferiores de Acelerador (dir) e Freio (esq)
	var bar_y: float = center.y + radius * 0.60
	var bar_w: float = 50.0 * s
	var bar_h: float = maxf(4.0, 6.0 * s)
	var bar_gap: float = 7.0 * s
	draw_rect(Rect2(center.x - bar_w - bar_gap, bar_y, bar_w, bar_h), Color(1, 1, 1, 0.18), true)
	if brake > 0.02:
		var bw := bar_w * clampf(brake, 0.0, 1.0)
		draw_rect(Rect2(center.x - bar_gap - bw, bar_y, bw, bar_h), UIThemeHelper.COL_ACCENT_RED, true)
	draw_rect(Rect2(center.x + bar_gap, bar_y, bar_w, bar_h), Color(1, 1, 1, 0.18), true)
	if throttle > 0.02:
		var tw := bar_w * clampf(throttle, 0.0, 1.0)
		draw_rect(Rect2(center.x + bar_gap, bar_y, tw, bar_h), Color(0.25, 0.96, 0.48), true)

	# 4. Caixa de Marcha proporcional
	var g_w: float = 38.0 * s
	var g_h: float = 30.0 * s
	var gear_rect := Rect2(center.x - g_w * 0.5, center.y - 56.0 * s, g_w, g_h)
	var gear_bg := UIThemeHelper.COL_ACCENT_RED if _display_rpm > 7800.0 else Color(1.0, 1.0, 1.0, 0.18)
	draw_rect(gear_rect, gear_bg, true)
	draw_rect(gear_rect, Color.WHITE, false, maxf(1.0, 1.5 * s))

	var f_disp := UIThemeHelper.font_display()
	var f_bold := UIThemeHelper.font_bold()
	var fs_gear: int = maxi(12, int(round(21.0 * s)))
	var fs_spd: int = maxi(20, int(round(40.0 * s)))
	var fs_unit: int = maxi(9, int(round(13.0 * s)))
	if f_disp:
		draw_string(f_disp, Vector2(center.x - g_w * 0.5 + 1.0, center.y - 33.0 * s), gear_text, HORIZONTAL_ALIGNMENT_CENTER, g_w, fs_gear, Color(0, 0, 0, 0.45))
		draw_string(f_disp, Vector2(center.x - g_w * 0.5, center.y - 34.0 * s), gear_text, HORIZONTAL_ALIGNMENT_CENTER, g_w, fs_gear, Color.WHITE)
		var spd_w: float = 150.0 * s
		var spd_str := "%03d" % int(round(speed_kmh))
		draw_string(f_disp, Vector2(center.x - spd_w * 0.5 + 1.5, center.y + 19.0 * s), spd_str, HORIZONTAL_ALIGNMENT_CENTER, spd_w, fs_spd, Color(0, 0, 0, 0.50))
		draw_string(f_disp, Vector2(center.x - spd_w * 0.5, center.y + 17.5 * s), spd_str, HORIZONTAL_ALIGNMENT_CENTER, spd_w, fs_spd, Color.WHITE)
	if f_bold:
		var uw: float = 90.0 * s
		draw_string(f_bold, Vector2(center.x - uw * 0.5, center.y + 36.0 * s), "KM/H", HORIZONTAL_ALIGNMENT_CENTER, uw, fs_unit, Color(0.92, 0.96, 1.0, 0.9))
		if is_drifting and absf(drift_deg) > 14.0:
			var dw: float = 120.0 * s
			var d_str := "DRIFT %d°" % int(absf(drift_deg))
			draw_string(f_bold, Vector2(center.x - dw * 0.5 + 1.0, center.y + 86.0 * s), d_str, HORIZONTAL_ALIGNMENT_CENTER, dw, fs_unit, Color(0, 0, 0, 0.55))
			draw_string(f_bold, Vector2(center.x - dw * 0.5, center.y + 85.0 * s), d_str, HORIZONTAL_ALIGNMENT_CENTER, dw, fs_unit, UIThemeHelper.COL_ACCENT_LIME)
