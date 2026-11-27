class_name RaceBotAI
extends Node

## Controlador de IA (Drivatar estilo Forza) para carros DriftCar em qualquer TrackSpline.
## Segue o traçado com antecipação de curvas, ultrapassagem dinâmica, estabilidade de drift,
## recuperação automática caso trave/saia da pista e modo "Victory Cruise" para pós-corrida!

var car: RigidBody3D = null
var driver_name: String = "BOT"
var paint_color: Color = Color.WHITE

# Dados pré-amostrados da pista (em coordenadas globais)
var _samples: Array[Dictionary] = []
var _total_length: float = 100.0
var _closed_loop: bool = true
var _road_width: float = 15.0
var _sample_step: float = 3.0

# Personalidade / habilidade do bot
var skill_factor: float = 0.95        # 0.78..1.08 (afeta velocidade alvo em curvas e retas)
var aggression: float = 0.5           # 0.0..1.0 (o quanto arrisca ultrapassagens)
var preferred_lane: float = 0.0       # Deslocamento lateral preferido (-1..1 * max_lane)
var current_lane_offset: float = 0.0
var _lane_change_timer: float = 0.0

# Modos especiais
var cruise_mode: bool = false         # Pós-corrida: dirige suavemente mantendo o carro na pista
var pace_multiplier: float = 1.0      # Ajuste fino dinâmico (rubber-banding leve e justo)
var _other_cars: Array[RigidBody3D] = []

# Índice atual na lista de amostras (busca local ultra-rápida!)
var current_sample_idx: int = 0
var current_spline_dist: float = 0.0

# Recuperação de travamento / saída de pista
var _stuck_timer: float = 0.0
var _reverse_timer: float = 0.0
var _reverse_steer: float = 0.0
var _offtrack_timer: float = 0.0

# Visual 3D opcional (Tag Drivatar acima do carro) e áudio espacial leve
var _name_label: Label3D = null
var _engine_audio: AudioStreamPlayer3D = null
var _ai_tuned: bool = false
var _last_badge_rank: int = -1

func setup(
	target_car: RigidBody3D,
	track_data: Dictionary,
	p_driver_name: String,
	p_paint_color: Color,
	p_skill: float,
	p_preferred_lane: float,
	other_cars: Array[RigidBody3D],
	create_badge_and_audio: bool = true
) -> void:
	car = target_car
	driver_name = p_driver_name
	paint_color = p_paint_color
	skill_factor = p_skill
	preferred_lane = p_preferred_lane
	current_lane_offset = p_preferred_lane
	_other_cars = other_cars
	aggression = clampf((p_skill - 0.80) * 2.4 + randf_range(-0.15, 0.2), 0.15, 0.95)

	_samples = track_data.get("samples", [])
	_total_length = maxf(float(track_data.get("total_length", 100.0)), 10.0)
	_closed_loop = bool(track_data.get("closed", true))
	_road_width = maxf(float(track_data.get("road_width", 15.0)), 8.0)
	if _samples.size() >= 2:
		_sample_step = maxf(_total_length / float(_samples.size()), 0.5)

	if car:
		_find_closest_sample_full()
		if create_badge_and_audio:
			_tune_car_for_ai()
			_create_drivatar_label()
			_create_spatial_engine_audio()

func set_other_cars(cars_list: Array[RigidBody3D]) -> void:
	_other_cars = cars_list

func enable_victory_cruise() -> void:
	cruise_mode = true
	preferred_lane = 0.0
	if car:
		car.ai_controlled = true
		car.controls_locked = false
		_find_closest_sample_full()

func update_badge_position(pos_rank: int) -> void:
	if pos_rank == _last_badge_rank:
		return
	_last_badge_rank = pos_rank
	if _name_label and is_instance_valid(_name_label):
		_name_label.text = "P%d  •  %s" % [pos_rank, driver_name]
		if pos_rank == 1:
			_name_label.modulate = Color(1.0, 0.84, 0.22, 0.95)
		elif pos_rank <= 3:
			_name_label.modulate = Color(0.95, 0.98, 1.0, 0.92)
		else:
			_name_label.modulate = Color(0.78, 0.84, 0.94, 0.84)

func reset_ai_state() -> void:
	_stuck_timer = 0.0
	_reverse_timer = 0.0
	_offtrack_timer = 0.0
	current_lane_offset = preferred_lane
	if car:
		car.ai_steer_input = 0.0
		car.ai_throttle_input = 0.0
		car.ai_brake_input = 0.0
		car.ai_handbrake_input = false
		car.ai_clutch_kick_input = false
		car.ai_reverse_input = false
		_find_closest_sample_full()

func _tune_car_for_ai() -> void:
	if not car or _ai_tuned:
		return
	_ai_tuned = true
	# Garante que bots tenham traseira firme o bastante para correr rápido sem rodar em curvas fechadas
	if "rear_tire_grip_drifting" in car:
		car.rear_tire_grip_drifting = maxf(float(car.rear_tire_grip_drifting), 0.88)
	if "rear_tire_grip_base" in car:
		car.rear_tire_grip_base = maxf(float(car.rear_tire_grip_base), 1.55)
	if "front_tire_grip" in car:
		car.front_tire_grip = maxf(float(car.front_tire_grip), 1.62)
	if "drift_yaw_stability" in car:
		car.drift_yaw_stability = maxf(float(car.drift_yaw_stability) * 1.25, 2800.0)
	if "steer_speed" in car:
		car.steer_speed = maxf(float(car.steer_speed), 8.5)

func _create_drivatar_label() -> void:
	if not car:
		return
	_name_label = Label3D.new()
	_name_label.name = "DrivatarTag"
	_name_label.text = driver_name
	_name_label.position = Vector3(0.0, 2.25, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = false
	_name_label.fixed_size = false
	_name_label.pixel_size = 0.0065
	_name_label.font_size = 40
	_name_label.outline_size = 10
	_name_label.outline_modulate = Color(0.03, 0.04, 0.07, 0.92)
	_name_label.modulate = Color(0.95, 0.97, 1.0, 0.90)
	var f := UIThemeHelper.font_display()
	if f:
		_name_label.font = f
	car.add_child(_name_label)

func _create_spatial_engine_audio() -> void:
	if not car:
		return
	var reg := get_node_or_null("/root/GameRegistry")
	if reg and "graphics_quality" in reg and int(reg.graphics_quality) == 0:
		return # Modo Celeron: economiza mixagem de áudio 3D de múltiplos bots!
	var wav_path := "res://assets/audio/processed/engine_mid_loop.wav"
	if not ResourceLoader.exists(wav_path):
		return
	var raw := load(wav_path)
	if not (raw is AudioStreamWAV):
		return
	var wav := (raw as AudioStreamWAV).duplicate() as AudioStreamWAV
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var bps: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
	if wav.stereo:
		bps *= 2
	if bps > 0 and wav.data.size() > bps:
		wav.loop_begin = 0
		wav.loop_end = int(wav.data.size() / bps) - 1

	_engine_audio = AudioStreamPlayer3D.new()
	_engine_audio.name = "BotEngineAudio"
	_engine_audio.stream = wav
	_engine_audio.bus = "Engine" if AudioServer.get_bus_index("Engine") != -1 else "Master"
	_engine_audio.unit_size = 5.5
	_engine_audio.max_distance = 42.0
	_engine_audio.volume_db = -14.0
	_engine_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	car.add_child(_engine_audio)
	_engine_audio.play()

func _physics_process(delta: float) -> void:
	if not car or not is_instance_valid(car) or _samples.size() < 3:
		return
	if not car.ai_controlled:
		return

	_update_spatial_audio()

	if car.controls_locked:
		car.ai_steer_input = 0.0
		car.ai_throttle_input = 0.65 if not cruise_mode else 0.0
		car.ai_brake_input = 1.0
		car.ai_handbrake_input = true
		car.ai_reverse_input = false
		return

	_update_closest_sample()
	var cur_sample: Dictionary = _samples[current_sample_idx]
	current_spline_dist = float(cur_sample["dist"])

	# Checagem de saída severa da pista ou carro capotado
	var car_pos: Vector3 = car.global_position
	var car_up: Vector3 = car.global_transform.basis.y
	var car_fwd: Vector3 = -car.global_transform.basis.z
	var to_spline: Vector3 = cur_sample["pos"] - car_pos
	var lateral_err_vec: Vector3 = to_spline - cur_sample["fwd"] * to_spline.dot(cur_sample["fwd"])
	var dist_from_center: float = lateral_err_vec.length()
	var height_diff: float = car_pos.y - cur_sample["pos"].y

	if car_up.y < 0.35 or height_diff < -6.5 or dist_from_center > _road_width * 1.45:
		_offtrack_timer += delta
		if _offtrack_timer > 1.6:
			_recover_car_to_track()
			return
	else:
		_offtrack_timer = maxf(0.0, _offtrack_timer - delta * 2.0)

	# Checagem de carro travado contra guardrail ou outro carro
	if _reverse_timer > 0.0:
		_reverse_timer -= delta
		car.ai_reverse_input = true
		car.ai_throttle_input = 0.72
		car.ai_brake_input = 0.0
		car.ai_handbrake_input = false
		car.ai_steer_input = _reverse_steer
		return

	if car.speed_kmh < 6.5 and not cruise_mode:
		_stuck_timer += delta
		if _stuck_timer > 2.8:
			_recover_car_to_track()
			return
		elif _stuck_timer > 1.35:
			# Tenta dar uma pequena ré esterçando pro lado oposto do guardrail
			var sample_right: Vector3 = cur_sample["right"]
			var side_from_center: float = (car_pos - cur_sample["pos"]).dot(sample_right)
			_reverse_steer = -1.0 if side_from_center > 0.0 else 1.0
			_reverse_timer = 0.75
			return
	else:
		_stuck_timer = maxf(0.0, _stuck_timer - delta * 2.5)

	# 1. Planejamento de faixa & ultrapassagem de outros carros
	var max_lane: float = maxf(_road_width * 0.30, 1.5)
	var desired_lane: float = clampf(preferred_lane, -max_lane, max_lane)
	var blocking_slowdown: float = 0.0

	if not cruise_mode:
		_lane_change_timer -= delta
		if _lane_change_timer <= 0.0:
			_lane_change_timer = randf_range(3.5, 7.5)
			preferred_lane = clampf(preferred_lane + randf_range(-1.4, 1.4), -max_lane * 0.85, max_lane * 0.85)

		for other in _other_cars:
			if other == car or not is_instance_valid(other):
				continue
			var rel: Vector3 = other.global_position - car_pos
			var dist_sq: float = rel.length_squared()
			if dist_sq > 256.0 or dist_sq < 0.01: # 16m
				continue
			var ahead: float = rel.dot(car_fwd)
			if ahead > 0.5 and ahead < 15.0:
				var lat: float = rel.dot(car.global_transform.basis.x)
				if absf(lat) < 3.0:
					# Desvia para o lado mais livre da pista
					var other_lane: float = (other.global_position - cur_sample["pos"]).dot(cur_sample["right"])
					var avoid_dir: float = -1.0 if other_lane > 0.0 else 1.0
					if absf(other_lane) < 0.8:
						avoid_dir = -1.0 if lat >= 0.0 else 1.0
					desired_lane = clampf(other_lane + avoid_dir * 3.4, -max_lane, max_lane)
					if ahead < 5.2 and absf(lat) < 1.9:
						blocking_slowdown = maxf(blocking_slowdown, clampf((5.2 - ahead) / 3.5, 0.0, 0.75))

	current_lane_offset = move_toward(current_lane_offset, desired_lane, delta * 3.2)

	# 2. Pure-Pursuit Lookahead na pista
	var speed_mps: float = maxf(car.speed_kmh / 3.6, 0.0)
	var lookahead_m: float = clampf(9.5 + speed_mps * 0.48, 10.0, 32.0)
	if cruise_mode:
		lookahead_m = clampf(11.0 + speed_mps * 0.42, 11.0, 24.0)

	var target_sample: Dictionary = _sample_ahead(lookahead_m)
	var target_pos: Vector3 = target_sample["pos"] + target_sample["right"] * current_lane_offset

	var local_target: Vector3 = car.global_transform.affine_inverse() * target_pos
	# +X = direita, -X = esquerda, -Z = frente.
	# Em drift_car.gd: steer > 0 vira para ESQUERDA (-X), steer < 0 vira para DIREITA (+X).
	var heading_err: float = atan2(-local_target.x, maxf(-local_target.z, 0.25))
	if local_target.z > 0.5:
		# Alvo ficou atrás: esterço máximo para girar de volta
		heading_err = PI * 0.5 * (-1.0 if local_target.x > 0.0 else 1.0)

	# Correção suave de contra-esterço se a traseira escorregar demais
	var drift_rad: float = deg_to_rad(car.drift_angle_deg)
	var counter_steer: float = 0.0
	if absf(car.drift_angle_deg) > 14.0 and car.speed_kmh > 30.0:
		counter_steer = clampf(-drift_rad * 0.48, -0.55, 0.55)

	var max_steer_rad: float = deg_to_rad(maxf(float(car.max_steer_angle_deg), 20.0))
	var raw_steer: float = clampf((heading_err / (max_steer_rad * 0.85)) + counter_steer, -1.0, 1.0)
	car.ai_steer_input = lerpf(car.ai_steer_input, raw_steer, clampf(delta * 12.0, 0.0, 1.0))

	# 3. Antecipação de velocidade para curvas à frente
	var target_speed_kmh: float = float(car.top_speed_kmh) * skill_factor * pace_multiplier
	var scan_end: float = clampf(22.0 + speed_mps * 1.15, 24.0, 68.0)
	var d_scan: float = 8.0
	while d_scan <= scan_end:
		var s_ahead: Dictionary = _sample_ahead(d_scan)
		var curve_spd: float = float(s_ahead["target_speed_kmh"]) * skill_factor * pace_multiplier
		target_speed_kmh = minf(target_speed_kmh, curve_spd)
		d_scan += 7.0

	if cruise_mode:
		target_speed_kmh = minf(target_speed_kmh, 88.0)
	else:
		target_speed_kmh = clampf(target_speed_kmh, 48.0, float(car.top_speed_kmh) * 1.04)

	# Reduz levemente a velocidade alvo se estiver muito perto de outro carro ou com ângulo de direção alto
	if blocking_slowdown > 0.05:
		target_speed_kmh *= (1.0 - blocking_slowdown * 0.35)
	if absf(raw_steer) > 0.72:
		target_speed_kmh *= 0.88

	# 4. Controle suave de acelerador e freio
	car.ai_reverse_input = false
	car.ai_handbrake_input = false
	car.ai_clutch_kick_input = false

	var speed_err: float = target_speed_kmh - car.speed_kmh
	if speed_err > 4.0:
		var thr: float = clampf(speed_err / 24.0, 0.25, 1.0)
		if absf(car.drift_angle_deg) > 22.0:
			thr *= 0.55
		car.ai_throttle_input = thr
		car.ai_brake_input = 0.0
	elif speed_err < -8.0:
		car.ai_throttle_input = 0.0
		car.ai_brake_input = clampf((-speed_err - 6.0) / 38.0, 0.15, 0.92)
	else:
		car.ai_throttle_input = clampf(0.35 + speed_err * 0.04, 0.0, 0.55)
		car.ai_brake_input = 0.0

	# Se o carro ficou apontando quase na contramão, freia e manobra
	var align_dot: float = car_fwd.dot(cur_sample["fwd"])
	if align_dot < -0.25 and car.speed_kmh > 15.0:
		car.ai_throttle_input = 0.0
		car.ai_brake_input = 0.9

func _update_spatial_audio() -> void:
	if not _engine_audio or not is_instance_valid(_engine_audio) or not car:
		return
	var rpm_norm: float = clampf((car.current_rpm - 1100.0) / 7400.0, 0.0, 1.0)
	_engine_audio.pitch_scale = lerpf(0.62, 1.58, rpm_norm)
	var load_vol: float = lerpf(-20.0, -11.5, clampf(car.throttle_input * 0.65 + rpm_norm * 0.35, 0.0, 1.0))
	_engine_audio.volume_db = load_vol
	if not _engine_audio.playing:
		_engine_audio.play()

func _recover_car_to_track() -> void:
	if not car or _samples.is_empty():
		return
	_stuck_timer = 0.0
	_offtrack_timer = 0.0
	_reverse_timer = 0.0
	var s: Dictionary = _samples[current_sample_idx]
	var right_v: Vector3 = s["right"]
	var up_v: Vector3 = s["up"]
	var fwd_v: Vector3 = s["fwd"]
	var basis_align := Basis(right_v, up_v, -fwd_v).orthonormalized()
	var lane_clamped: float = clampf(preferred_lane, -_road_width * 0.25, _road_width * 0.25)
	var pos: Vector3 = s["pos"] + right_v * lane_clamped + up_v * 0.65
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.global_transform = Transform3D(basis_align, pos)

func _find_closest_sample_full() -> void:
	if not car or _samples.is_empty():
		return
	var p: Vector3 = car.global_position
	var best_idx: int = 0
	var best_d2: float = INF
	for i in range(_samples.size()):
		var d2: float = p.distance_squared_to(_samples[i]["pos"])
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	current_sample_idx = best_idx
	current_spline_dist = float(_samples[best_idx]["dist"])

func _update_closest_sample() -> void:
	var n: int = _samples.size()
	if n == 0 or not car:
		return
	var p: Vector3 = car.global_position
	var best_idx: int = current_sample_idx
	var best_d2: float = p.distance_squared_to(_samples[best_idx]["pos"])

	# Busca em janela local (-6..+18 amostras) para evitar pular para outra pista em viadutos/cruzamentos!
	for offset in range(-6, 19):
		var idx: int = current_sample_idx + offset
		if _closed_loop:
			idx = posmod(idx, n)
		else:
			idx = clampi(idx, 0, n - 1)
		var sp: Vector3 = _samples[idx]["pos"]
		# Penaliza diferença grande de altura Y (fundamental em pontes/viadutos!)
		var dy: float = absf(p.y - sp.y)
		var d2: float = p.distance_squared_to(sp) + dy * dy * 4.0
		if d2 < best_d2:
			best_d2 = d2
			best_idx = idx

	# Fallback global apenas se ficou muito longe da janela local
	if best_d2 > 2200.0:
		_find_closest_sample_full()
	else:
		current_sample_idx = best_idx

func _sample_ahead(meters: float) -> Dictionary:
	var n: int = _samples.size()
	var step_idx: int = maxi(int(round(meters / maxf(_sample_step, 0.5))), 1)
	var idx: int = current_sample_idx + step_idx
	if _closed_loop:
		idx = posmod(idx, n)
	else:
		idx = clampi(idx, 0, n - 1)
	return _samples[idx]
