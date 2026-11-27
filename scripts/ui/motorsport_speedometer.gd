class_name MotorsportSpeedometer
extends Control

## Cluster Radial Motorsport AAA (estilo Gran Turismo / Forza Horizon)
## Arco segmentado de 30 LEDs de RPM, Velocímetro Orbitron, Marcha em destaque,
## Barras de Acelerador (Verde) e Freio (Vermelho) em tempo real!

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
	custom_minimum_size = Vector2(236, 236)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_display_rpm = lerpf(_display_rpm, rpm, clampf(delta * 18.0, 0.0, 1.0))
	if _display_rpm > 7700.0:
		_redline_blink += delta * 18.0
	else:
		_redline_blink = 0.0
	_redraw_accum += delta
	if _redraw_accum >= 0.033: # 30 Hz suave (economiza CPU 2D em Celeron!)
		_redraw_accum = 0.0
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius: float = minf(size.x, size.y) * 0.46
	
	# 1. Fundo circular claro e translúcido (estilo Forza Horizon 5)
	draw_circle(center, radius + 6.0, Color(0.12, 0.15, 0.20, 0.34))
	draw_arc(center, radius + 6.0, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.32), 1.5, true)
	draw_arc(center, radius - 18.0, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.12), 1.0, true)
	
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
			
		draw_arc(center, radius - 6.0, a0, a1, 4, seg_col, 9.5, true)
		
	# 3. Barras laterais inferiores de Acelerador (dir) e Freio (esq)
	var bar_y: float = center.y + radius * 0.62
	var bar_w: float = 52.0
	var bar_h: float = 6.0
	draw_rect(Rect2(center.x - bar_w - 8.0, bar_y, bar_w, bar_h), Color(1, 1, 1, 0.18), true)
	if brake > 0.02:
		var bw := bar_w * clampf(brake, 0.0, 1.0)
		draw_rect(Rect2(center.x - 8.0 - bw, bar_y, bw, bar_h), UIThemeHelper.COL_ACCENT_RED, true)
	draw_rect(Rect2(center.x + 8.0, bar_y, bar_w, bar_h), Color(1, 1, 1, 0.18), true)
	if throttle > 0.02:
		var tw := bar_w * clampf(throttle, 0.0, 1.0)
		draw_rect(Rect2(center.x + 8.0, bar_y, tw, bar_h), Color(0.25, 0.96, 0.48), true)
		
	# 4. Caixa de Marcha translúcida com destaque Forza Coral
	var gear_rect := Rect2(center.x - 20.0, center.y - 58.0, 40.0, 32.0)
	var gear_bg := UIThemeHelper.COL_ACCENT_RED if _display_rpm > 7800.0 else Color(1.0, 1.0, 1.0, 0.18)
	draw_rect(gear_rect, gear_bg, true)
	draw_rect(gear_rect, Color.WHITE, false, 1.5)
	
	var f_disp := UIThemeHelper.font_display()
	var f_bold := UIThemeHelper.font_bold()
	if f_disp:
		draw_string(f_disp, Vector2(center.x - 19.0, center.y - 33.0), gear_text, HORIZONTAL_ALIGNMENT_CENTER, 40.0, 22, Color(0, 0, 0, 0.45))
		draw_string(f_disp, Vector2(center.x - 20.0, center.y - 34.0), gear_text, HORIZONTAL_ALIGNMENT_CENTER, 40.0, 22, Color.WHITE)
		var spd_str := "%03d" % int(round(speed_kmh))
		draw_string(f_disp, Vector2(center.x - 73.0, center.y + 20.0), spd_str, HORIZONTAL_ALIGNMENT_CENTER, 150.0, 42, Color(0, 0, 0, 0.50))
		draw_string(f_disp, Vector2(center.x - 75.0, center.y + 18.0), spd_str, HORIZONTAL_ALIGNMENT_CENTER, 150.0, 42, Color.WHITE)
	if f_bold:
		draw_string(f_bold, Vector2(center.x - 45.0, center.y + 38.0), "KM/H", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 13, Color(0.92, 0.96, 1.0, 0.9))
		if is_drifting and absf(drift_deg) > 14.0:
			var d_str := "DRIFT %d°" % int(absf(drift_deg))
			draw_string(f_bold, Vector2(center.x - 59.0, center.y + 89.0), d_str, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, Color(0, 0, 0, 0.55))
			draw_string(f_bold, Vector2(center.x - 60.0, center.y + 88.0), d_str, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, UIThemeHelper.COL_ACCENT_LIME)
