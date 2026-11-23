extends Node3D

# ==============================================================================
# PRO 4-BAND SEAMLESS MOTORSPORT AUDIO CONTROLLER (GODOT 4)
# - 4 bandas contínuas sem emenda (Idle / Low / Mid / High) + Decel + Wind + Skid + Turbo
# - Corte de Giro (Rev Limiter) via ECU Spark-Cut orgânico com jitter (ZERO loop perceptível!)
# - Blow-Off Valve (BOV), Troca de Marchas, Backfires e Impacto de Colisão
# ==============================================================================

@export var master_gain_db: float = -8.0

var car: RigidBody3D = null

var p_idle: AudioStreamPlayer
var p_low: AudioStreamPlayer
var p_mid: AudioStreamPlayer
var p_high: AudioStreamPlayer
var p_decel: AudioStreamPlayer
var p_skid: AudioStreamPlayer
var p_turbo: AudioStreamPlayer
var p_wind: AudioStreamPlayer

var p_bov: AudioStreamPlayer
var p_shift: AudioStreamPlayer
var p_backfire: AudioStreamPlayer
var p_impact: AudioStreamPlayer

var s_shift_up: AudioStream
var s_shift_down: AudioStream
var s_backfires: Array[AudioStream] = []

var prev_gear: int = 1
var prev_throttle: float = 0.0
var prev_vel: Vector3 = Vector3.ZERO
var bov_cooldown: float = 0.0
var impact_cooldown: float = 0.0
var limiter_pop_cooldown: float = 0.0

# Estado do Corte de Giro (ECU Spark-Cut orgânico com tempo aleatório - impossível notar loop!)
var limiter_cut_active: bool = false
var limiter_phase_timer: float = 0.0
var limiter_cut_env: float = 0.0

var smooth_throttle: float = 0.0
var smooth_rpm: float = 1100.0

func setup(target_car: RigidBody3D) -> void:
	car = target_car
	if car:
		prev_gear = car.current_gear
		prev_vel = car.linear_velocity
	_init_players()

func _load_wav(res_path: String, make_loop: bool) -> AudioStream:
	var stream: AudioStream = null
	if ResourceLoader.exists(res_path):
		stream = load(res_path) as AudioStream
	if not stream:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			stream = AudioStreamWAV.load_from_file(abs_path)
	if stream is AudioStreamWAV and make_loop:
		var wav := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		var bytes_per_sample: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		if wav.stereo:
			bytes_per_sample *= 2
		if bytes_per_sample > 0 and wav.data.size() > bytes_per_sample:
			wav.loop_begin = 0
			wav.loop_end = int(wav.data.size() / bytes_per_sample) - 1
		return wav
	return stream

func _create_player(stream: AudioStream, autoplay_loop: bool, bus_name: String = "Engine") -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus_name if AudioServer.get_bus_index(bus_name) != -1 else "Master"
	p.volume_db = -80.0 if autoplay_loop else master_gain_db
	add_child(p)
	if autoplay_loop and stream:
		p.play()
	return p

func _init_players() -> void:
	p_idle  = _create_player(_load_wav("res://assets/audio/processed/engine_idle_loop.wav", true), true, "Engine")
	p_low   = _create_player(_load_wav("res://assets/audio/processed/engine_low_loop.wav", true), true, "Engine")
	p_mid   = _create_player(_load_wav("res://assets/audio/processed/engine_mid_loop.wav", true), true, "Engine")
	p_high  = _create_player(_load_wav("res://assets/audio/processed/engine_high_loop.wav", true), true, "Engine")
	p_decel = _create_player(_load_wav("res://assets/audio/processed/engine_decel_loop.wav", true), true, "Engine")
	p_skid  = _create_player(_load_wav("res://assets/audio/processed/skid_loop.wav", true), true, "SFX")
	p_turbo = _create_player(_load_wav("res://assets/audio/processed/turbo_loop.wav", true), true, "Engine")
	p_wind  = _create_player(_load_wav("res://assets/audio/processed/wind_loop.wav", true), true, "Ambience")
	
	p_bov      = _create_player(_load_wav("res://assets/audio/bov.wav", false), false, "SFX")
	p_shift    = _create_player(null, false, "SFX")
	p_backfire = _create_player(null, false, "SFX")
	p_impact   = _create_player(_load_wav("res://assets/audio/processed/impact.wav", false), false, "SFX")
	
	s_shift_up = _load_wav("res://assets/audio/shift_up.wav", false)
	s_shift_down = _load_wav("res://assets/audio/shift_down.wav", false)
	
	for bf_path in [
		"res://assets/audio/backfire_1.wav",
		"res://assets/audio/backfire_2.wav",
		"res://assets/audio/backfire_3.wav"
	]:
		var s := _load_wav(bf_path, false)
		if s:
			s_backfires.append(s)

func _band_weight(rpm: float, center: float, half_width: float) -> float:
	var dist: float = absf(rpm - center)
	var t: float = clampf(1.0 - (dist / half_width), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t) # smoothstep

func _process(delta: float) -> void:
	if not car or not p_idle:
		return
		
	bov_cooldown = maxf(0.0, bov_cooldown - delta)
	impact_cooldown = maxf(0.0, impact_cooldown - delta)
	limiter_pop_cooldown = maxf(0.0, limiter_pop_cooldown - delta)
	
	smooth_rpm = lerpf(smooth_rpm, car.current_rpm, clampf(delta * 20.0, 0.0, 1.0))
	smooth_throttle = lerpf(smooth_throttle, car.throttle_input, clampf(delta * 16.0, 0.0, 1.0))
	var rpm_norm: float = clampf((smooth_rpm - 1100.0) / (8500.0 - 1100.0), 0.0, 1.0)
	
	for loop_p in [p_idle, p_low, p_mid, p_high, p_decel, p_skid, p_turbo, p_wind]:
		if loop_p and loop_p.stream and not loop_p.playing:
			loop_p.play()
			
	# ==========================================================================
	# 1. CORTE DE GIRO ORGÂNICO (ECU SPARK-CUT COM JITTER — SEM LOOP QUEBRADO!)
	# ==========================================================================
	var hitting_limiter: bool = (car.current_rpm >= 7950.0 and car.throttle_input > 0.30)
	if hitting_limiter:
		limiter_phase_timer -= delta
		if limiter_phase_timer <= 0.0:
			limiter_cut_active = not limiter_cut_active
			if limiter_cut_active:
				# Duração curta do corte de ignição com micro-variação orgânica (26..42ms)
				limiter_phase_timer = randf_range(0.026, 0.042)
				if limiter_pop_cooldown <= 0.0 and randf() < 0.45:
					limiter_pop_cooldown = randf_range(0.18, 0.45)
					_trigger_backfire(randf_range(-5.5, -2.5))
			else:
				# Pulso de combustão entre cortes (42..64ms)
				limiter_phase_timer = randf_range(0.042, 0.064)
	else:
		limiter_cut_active = false
		limiter_phase_timer = 0.0
		
	# Rampa ultra-rápida (6ms) para evitar estalos digitais no corte
	var target_cut: float = 1.0 if limiter_cut_active else 0.0
	limiter_cut_env = move_toward(limiter_cut_env, target_cut, delta * 150.0)
	var spark_gain: float = 1.0 - limiter_cut_env * 0.82
	var spark_pitch_dip: float = -limiter_cut_env * 0.065
	
	# ==========================================================================
	# 2. MIXAGEM DE 4 BANDAS CONTÍNUAS DO MOTOR + FREIO MOTOR (DECEL)
	# ==========================================================================
	var w_idle: float = clampf(1.0 - (smooth_rpm - 1100.0) / 1700.0, 0.0, 1.0)
	var w_low: float  = _band_weight(smooth_rpm, 2500.0, 2100.0)
	var w_mid: float  = _band_weight(smooth_rpm, 4900.0, 2600.0)
	var w_high: float = clampf((smooth_rpm - 5000.0) / 2600.0, 0.0, 1.0)
	
	var load_gain: float = lerpf(0.45, 1.0, smooth_throttle) * spark_gain
	var decel_gain: float = clampf((1.0 - smooth_throttle) * rpm_norm * 1.1 + limiter_cut_env * 0.42, 0.0, 1.0)
	
	p_idle.volume_db  = linear_to_db(maxf(w_idle * 0.58, 0.0005)) + master_gain_db
	p_low.volume_db   = linear_to_db(maxf(w_low * load_gain * 0.68, 0.0005)) + master_gain_db
	p_mid.volume_db   = linear_to_db(maxf(w_mid * load_gain * 0.72, 0.0005)) + master_gain_db
	p_high.volume_db  = linear_to_db(maxf(w_high * load_gain * 0.78, 0.0005)) + master_gain_db
	p_decel.volume_db = linear_to_db(maxf(decel_gain * 0.50, 0.0005)) + master_gain_db
	
	# Pitch calibrado à rotação nativa de cada banda (sem distorção extrema!)
	p_idle.pitch_scale  = clampf(smooth_rpm / 1150.0, 0.85, 1.55)
	p_low.pitch_scale   = clampf(smooth_rpm / 2500.0, 0.55, 1.65) + spark_pitch_dip * 0.5
	p_mid.pitch_scale   = clampf(smooth_rpm / 4800.0, 0.55, 1.55) + spark_pitch_dip
	p_high.pitch_scale  = clampf(smooth_rpm / 7500.0, 0.65, 1.24) + spark_pitch_dip
	p_decel.pitch_scale = clampf(lerpf(0.68, 1.48, rpm_norm), 0.65, 1.52)
	
	# ==========================================================================
	# 3. TURBO, VENTO AERODINÂMICO E PNEU CANTANDO (SKID)
	# ==========================================================================
	var turbo_w: float = rpm_norm * smooth_throttle * (1.2 if car.clutch_kick_input else 0.7) * spark_gain
	p_turbo.volume_db = linear_to_db(maxf(turbo_w * 0.22, 0.0005)) + master_gain_db
	p_turbo.pitch_scale = lerpf(0.85, 1.55, rpm_norm)
	
	var wind_w: float = clampf((car.speed_kmh - 45.0) / 180.0, 0.0, 1.0)
	p_wind.volume_db = linear_to_db(maxf(wind_w * 0.28, 0.0005)) + master_gain_db
	p_wind.pitch_scale = lerpf(0.80, 1.35, wind_w)
	
	var skid_intensity: float = 0.0
	if car.grounded_wheels_count >= 2 and car.speed_kmh > 6.0:
		var angle_factor: float = clampf((absf(car.drift_angle_deg) - 10.0) / 30.0, 0.0, 1.0)
		var wheelspin_factor: float = clampf((car.rear_slip_intensity - 0.32) / 0.68, 0.0, 1.0)
		skid_intensity = maxf(angle_factor, wheelspin_factor) * clampf(car.speed_kmh / 35.0, 0.2, 1.0)
	p_skid.volume_db = linear_to_db(maxf(skid_intensity * 0.52, 0.0005)) + master_gain_db
	p_skid.pitch_scale = lerpf(0.88, 1.18, clampf(car.rear_slip_intensity, 0.0, 1.0))
	
	# ==========================================================================
	# 4. BOV (ESPIRRO DO TURBO), TROCA DE MARCHA & IMPACTO DE COLISÃO
	# ==========================================================================
	if prev_throttle > 0.65 and car.throttle_input < 0.15 and rpm_norm > 0.48 and bov_cooldown <= 0.0:
		bov_cooldown = 0.65
		if p_bov and p_bov.stream:
			p_bov.volume_db = master_gain_db - 2.0 + rpm_norm * 3.0
			p_bov.pitch_scale = randf_range(0.94, 1.08)
			p_bov.play()
		if rpm_norm > 0.62:
			_trigger_backfire(-1.5)
	prev_throttle = car.throttle_input
	
	if car.current_gear != prev_gear:
		var upshift: bool = car.current_gear > prev_gear
		prev_gear = car.current_gear
		if p_shift:
			p_shift.stream = s_shift_up if upshift else s_shift_down
			if p_shift.stream:
				p_shift.volume_db = master_gain_db - 1.5
				p_shift.pitch_scale = randf_range(0.95, 1.05)
				p_shift.play()
		if upshift and rpm_norm > 0.55 and car.throttle_input > 0.4:
			_trigger_backfire(-1.0)
			
	# Detecção de colisão com guardrails/obstáculos pela variação brusca de velocidade
	var dv: float = car.linear_velocity.distance_to(prev_vel)
	prev_vel = car.linear_velocity
	if dv > 5.5 and impact_cooldown <= 0.0 and p_impact and p_impact.stream:
		impact_cooldown = 0.35
		var hit_strength: float = clampf((dv - 5.5) / 18.0, 0.25, 1.0)
		p_impact.volume_db = linear_to_db(hit_strength * 0.85) + master_gain_db + 3.0
		p_impact.pitch_scale = randf_range(0.85, 1.15)
		p_impact.play()

func _trigger_backfire(extra_db: float = -1.0) -> void:
	if not p_backfire or s_backfires.is_empty():
		return
	p_backfire.stream = s_backfires[randi() % s_backfires.size()]
	p_backfire.volume_db = master_gain_db + extra_db
	p_backfire.pitch_scale = randf_range(0.86, 1.18)
	p_backfire.play()
