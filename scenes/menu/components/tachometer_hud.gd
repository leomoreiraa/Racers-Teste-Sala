@tool
extends Control

@export var current_rpm: float = 1250.0
@export var target_rpm: float = 1250.0
@export var idle_rpm: float = 1250.0
@export var max_rpm: float = 9000.0
@export var redline_rpm: float = 7500.0
@export var external_telemetry: bool = false

var needle_rpm: float = 1250.0
var boost_pressure: float = 0.0
var flash_timer: float = 0.0
var shift_light_on: bool = false
var gear: String = "N"
var speed_kmh: float = 0.0
var drift_angle_deg: float = 0.0
var gear_change_flash: float = 0.0
var _last_gear: String = "N"

func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(340, 340)

func set_target_rpm(rpm: float) -> void:
	target_rpm = rpm
	if rpm > redline_rpm:
		gear = "1"
	elif rpm > 3000:
		gear = "1"
	else:
		gear = "N"

func reset_to_idle() -> void:
	target_rpm = idle_rpm
	gear = "N"

func _process(delta: float) -> void:
	if not external_telemetry:
		var jitter = (randf() - 0.5) * 80.0
		needle_rpm = move_toward(needle_rpm, target_rpm + jitter, delta * 12000.0)
		current_rpm = clampf(needle_rpm, 0.0, max_rpm)
		
		var target_boost = clampf((current_rpm - 3000.0) / (max_rpm - 3000.0) * 1.8, 0.0, 1.8)
		boost_pressure = lerpf(boost_pressure, target_boost, delta * 6.0)
		
		var target_speed = (current_rpm / max_rpm) * 180.0 if gear != "N" else 0.0
		speed_kmh = lerpf(speed_kmh, target_speed, delta * 4.0)
	
	if gear != _last_gear:
		_last_gear = gear
		gear_change_flash = 1.0
	gear_change_flash = move_toward(gear_change_flash, 0.0, delta * 4.0)
	
	if current_rpm >= redline_rpm:
		flash_timer += delta * 18.0
		shift_light_on = fmod(flash_timer, 2.0) < 1.0
	else:
		shift_light_on = false
		flash_timer = 0.0
		
	queue_redraw()

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.41
	var font: Font = ThemeDB.fallback_font
	
	var start_angle: float = 135.0
	var total_span: float = 270.0
	var current_frac: float = clampf(current_rpm / max_rpm, 0.0, 1.0)
	
	# 1. Sombra Externa e Aro Metálico Carbono/Vaporwave
	draw_circle(center + Vector2(0, 4), radius + 22.0, Color(0.01, 0.01, 0.03, 0.72))
	draw_circle(center, radius + 18.0, Color(0.05, 0.04, 0.10, 0.94))
	draw_arc(center, radius + 18.0, deg_to_rad(125.0), deg_to_rad(415.0), 64, Color(0.24, 0.16, 0.42, 0.9), 2.5)
	draw_arc(center, radius + 14.0, deg_to_rad(start_angle), deg_to_rad(start_angle + total_span), 64, Color(0.0, 0.92, 1.0, 0.35), 1.5)
	
	# Fundo interno do mostrador com anéis concêntricos
	draw_circle(center, radius + 4.0, Color(0.03, 0.025, 0.06, 0.97))
	draw_circle(center, radius * 0.72, Color(0.045, 0.035, 0.085, 0.95))
	draw_arc(center, radius * 0.72, 0.0, TAU, 48, Color(0.18, 0.12, 0.32, 0.7), 1.2)
	
	# 2. Arco de 42 Segmentos de LED de RPM (Estilo Defi / JDM Tuner)
	var num_leds: int = 42
	var led_outer_r: float = radius + 1.0
	var led_inner_r: float = radius - 9.0
	for i in range(num_leds):
		var seg_frac: float = float(i) / float(num_leds - 1)
		var a0: float = deg_to_rad(start_angle + seg_frac * total_span - 1.6)
		var a1: float = deg_to_rad(start_angle + seg_frac * total_span + 1.6)
		
		var is_lit: bool = current_frac >= seg_frac and current_rpm > 100.0
		var seg_col := Color(0.10, 0.09, 0.16, 0.75)
		if is_lit:
			if seg_frac >= (redline_rpm / max_rpm):
				seg_col = Color(1.0, 0.12, 0.42, 1.0) if not shift_light_on else Color(1.0, 0.55, 0.85, 1.0)
			elif seg_frac >= 0.62:
				seg_col = Color(0.83, 1.0, 0.0, 1.0)
			else:
				seg_col = Color(0.0, 0.94, 1.0, 1.0)
				
		var p1: Vector2 = center + Vector2(cos(a0), sin(a0)) * led_inner_r
		var p2: Vector2 = center + Vector2(cos(a0), sin(a0)) * led_outer_r
		var p3: Vector2 = center + Vector2(cos(a1), sin(a1)) * led_outer_r
		var p4: Vector2 = center + Vector2(cos(a1), sin(a1)) * led_inner_r
		draw_colored_polygon(PackedVector2Array([p1, p2, p3, p4]), seg_col)
	
	# 3. Marcações de Escala (0 a 9 x1000 RPM)
	for i in range(10):
		var frac: float = float(i) / 9.0
		var deg: float = start_angle + frac * total_span
		var rad: float = deg_to_rad(deg)
		var dir := Vector2(cos(rad), sin(rad))
		
		var is_red: bool = (i * 1000) >= redline_rpm
		var tick_col: Color = Color(1.0, 0.16, 0.45, 1.0) if is_red else (Color(0.83, 1.0, 0.0, 1.0) if i >= 6 else Color(0.82, 0.88, 0.98, 0.9))
		
		var p_outer: Vector2 = center + dir * (radius - 12.0)
		var p_inner: Vector2 = center + dir * (radius - 23.0)
		draw_line(p_inner, p_outer, tick_col, 2.5)
		
		var p_text: Vector2 = center + dir * (radius - 36.0)
		draw_string(font, p_text + Vector2(-5.0, 5.0), str(i), HORIZONTAL_ALIGNMENT_CENTER, -1, 13, tick_col)
		
	draw_string(font, center + Vector2(-28.0, -radius * 0.28), "x1000 RPM", HORIZONTAL_ALIGNMENT_CENTER, -1, 9, Color(0.55, 0.62, 0.78, 0.85))
	
	# 4. Barra Sequencial de 5 Shift Lights no Topo do Painel
	var shift_y: float = center.y - radius * 0.48
	for s_idx in range(5):
		var sx: float = center.x + (float(s_idx) - 2.0) * 13.0
		var thresh_rpm: float = 5800.0 + float(s_idx) * 450.0
		var active: bool = current_rpm >= thresh_rpm
		if current_rpm >= redline_rpm:
			active = shift_light_on
		var s_col := Color(0.14, 0.12, 0.22, 0.8)
		if active:
			if s_idx < 2:
				s_col = Color(0.0, 0.95, 1.0, 1.0)
			elif s_idx < 4:
				s_col = Color(0.83, 1.0, 0.0, 1.0)
			else:
				s_col = Color(1.0, 0.12, 0.38, 1.0)
		draw_circle(Vector2(sx, shift_y), 4.2, s_col)
		if active:
			draw_circle(Vector2(sx, shift_y), 7.5, Color(s_col.r, s_col.g, s_col.b, 0.28))
			
	# 5. Mostrador Central de Marcha (Hexágono / Baia Digital)
	var gear_box := Rect2(center + Vector2(-22.0, -18.0), Vector2(44.0, 38.0))
	var gear_bg := Color(0.08, 0.06, 0.16, 0.95).lerp(Color(0.35, 0.12, 0.48, 1.0), gear_change_flash)
	var gear_border := Color(0.0, 0.92, 1.0, 0.85).lerp(Color(0.83, 1.0, 0.0, 1.0), gear_change_flash)
	if current_rpm >= redline_rpm and shift_light_on:
		gear_border = Color(1.0, 0.15, 0.42, 1.0)
	draw_rect(gear_box, gear_bg)
	draw_rect(gear_box, gear_border, false, 2.0)
	
	var gear_text_col := Color(0.83, 1.0, 0.0, 1.0) if gear != "N" else Color(0.65, 0.72, 0.88, 0.9)
	if gear == "R":
		gear_text_col = Color(1.0, 0.22, 0.42, 1.0)
	draw_string(font, center + Vector2(-7.0 if gear.length() == 1 else -13.0, 9.0), gear, HORIZONTAL_ALIGNMENT_CENTER, -1, 22, gear_text_col)
	
	# 6. Agulha Analógica Luminosa (Desenhada com Sombra e Pivô Anodizado)
	var needle_deg: float = start_angle + current_frac * total_span
	var needle_rad: float = deg_to_rad(needle_deg)
	var needle_dir := Vector2(cos(needle_rad), sin(needle_rad))
	var perp := Vector2(-needle_dir.y, needle_dir.x)
	
	var n_inner: Vector2 = center + needle_dir * 26.0
	var n_tip: Vector2 = center + needle_dir * (radius - 10.0)
	var n_b1: Vector2 = n_inner + perp * 3.8
	var n_b2: Vector2 = n_inner - perp * 3.8
	
	# Sombra da agulha
	var sh_off := Vector2(3.0, 4.0)
	draw_colored_polygon(PackedVector2Array([n_b1 + sh_off, n_tip + sh_off, n_b2 + sh_off]), Color(0, 0, 0, 0.55))
	
	# Corpo da agulha
	var needle_col: Color = Color(1.0, 0.15, 0.45, 1.0) if current_rpm >= redline_rpm else Color(0.95, 0.25, 0.78, 1.0)
	draw_colored_polygon(PackedVector2Array([n_b1, n_tip, n_b2]), needle_col)
	draw_line(n_inner, n_tip, Color(1.0, 0.85, 0.98, 0.9), 1.4)
	
	# 7. Painel Digital Inferior: Velocímetro (KM/H), RPM Digital e Barra de Turbo/Slip
	var panel_rect := Rect2(center + Vector2(-68.0, 32.0), Vector2(136.0, 62.0))
	draw_rect(panel_rect, Color(0.04, 0.03, 0.08, 0.96))
	draw_rect(panel_rect, Color(0.0, 0.92, 1.0, 0.65), false, 1.5)
	
	var spd_str: String = "%03d" % int(speed_kmh)
	draw_string(font, center + Vector2(-46.0, 64.0), spd_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.96, 0.98, 1.0, 1.0))
	draw_string(font, center + Vector2(14.0, 54.0), "KM/H", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.0, 0.94, 1.0, 0.95))
	
	var rpm_str: String = "%04d" % int(current_rpm)
	draw_string(font, center + Vector2(14.0, 66.0), rpm_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.83, 1.0, 0.0, 0.9))
	
	# Barra de Pressão de Turbo / Tração Traseira dentro do painel digital
	var boost_bar_rect := Rect2(center + Vector2(-58.0, 74.0), Vector2(116.0, 8.0))
	draw_rect(boost_bar_rect, Color(0.08, 0.06, 0.14, 1.0))
	var boost_frac: float = clampf(boost_pressure / 1.8, 0.0, 1.0)
	if boost_frac > 0.01:
		var b_col: Color = Color(0.0, 0.92, 1.0, 1.0).lerp(Color(1.0, 0.16, 0.62, 1.0), boost_frac)
		draw_rect(Rect2(boost_bar_rect.position, Vector2(116.0 * boost_frac, 8.0)), b_col)
	draw_rect(boost_bar_rect, Color(0.3, 0.22, 0.48, 0.85), false, 1.0)
	
	var boost_lbl: String = "TURBO BOOST +%.1f BAR" % boost_pressure
	draw_string(font, center + Vector2(-54.0, 108.0), boost_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.78, 0.68, 0.96, 0.9))
	
	# 8. Indicador de Ângulo de Drift no Arco Superior (Apenas durante o Drift no Jogo!)
	if external_telemetry and absf(drift_angle_deg) > 10.0:
		var drift_alpha: float = clampf((absf(drift_angle_deg) - 10.0) / 10.0, 0.0, 1.0)
		var pill_rect := Rect2(center + Vector2(-64.0, -radius - 36.0), Vector2(128.0, 24.0))
		draw_rect(pill_rect, Color(0.08, 0.03, 0.18, 0.92 * drift_alpha))
		draw_rect(pill_rect, Color(1.0, 0.18, 0.65, 0.95 * drift_alpha), false, 2.0)
		var d_txt: String = "DRIFT // %02d°" % int(absf(drift_angle_deg))
		draw_string(font, pill_rect.position + Vector2(20.0, 17.0), d_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.83, 1.0, 0.0, drift_alpha))
