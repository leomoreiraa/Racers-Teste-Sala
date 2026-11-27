extends Node3D

@onready var car: RigidBody3D = $DriftCar
@onready var camera: Camera3D = $Camera3D
@onready var skid_mesh_instance: MeshInstance3D = $SkidMarks
@onready var tacho_hud: Control = $HUD/Margin/BottomRow/TachometerHUD
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var moon_light: DirectionalLight3D = $MoonLight
@onready var world_env: WorldEnvironment = $WorldEnvironment

# Ciclo de Dia e Noite: 30 minutos da vida real (1800 segundos) para completar 24h
@export var day_duration_seconds: float = 1800.0
@export var time_of_day: float = 16.8

# ==============================================================================
# JUICY DRIFT CAMERA STATE
# 0 = Juicy Street Drift Cam (Padrão)
# 1 = Fender / Wheel Action Cam (GoPro Lateral Dinâmica)
# 2 = Drone / Touge Sweep Cam (Pêndulo Cinematográfico)
# 3 = Hood / Speed Sense Cam (Capô com G-Force)
# ==============================================================================
var camera_mode: int = 0
var cam_look_dir: Vector3 = Vector3.FORWARD
var cam_focus_pos: Vector3 = Vector3.ZERO
var cam_current_fov: float = 68.0
var cam_current_roll: float = 0.0
var cam_dist_spring: float = 0.0
var cam_dist_vel: float = 0.0
var cam_side_swing: float = 0.0
var cam_pitch_kick: float = 0.0
var gear_kick_impulse: float = 0.0
var prev_gear: int = 1
var prev_forward_speed: float = 0.0
var shake_clock: float = 0.0
var fender_side_smooth: float = 1.0

# Marcas de Pneu no Asfalto (Skid Marks Otimizadas)
var imm_mesh: ImmediateMesh
var skid_segments: Array[Dictionary] = []
const MAX_SKID_SEGMENTS: int = 160
var prev_rl_pos: Vector3 = Vector3.ZERO
var prev_rr_pos: Vector3 = Vector3.ZERO
var had_prev_rl: bool = false
var had_prev_rr: bool = false

var pause_menu: PauseMenu = null
var cartoon_quad_mat: ShaderMaterial = null
var audio_ctrl: Node = null
var custom_camera_active: bool = false
var _perf_quality: int = 0

func _ready() -> void:
	_setup_skid_marks()
	_setup_pause_menu()
	_setup_cartoon_camera_shader()
	_setup_performance_profile()
	if car:
		cam_look_dir = -car.global_transform.basis.z
		cam_focus_pos = car.global_position
		prev_gear = car.current_gear
		var audio_ctrl_script = load("res://scripts/car_audio_controller.gd")
		if audio_ctrl_script:
			audio_ctrl = audio_ctrl_script.new()
			add_child(audio_ctrl)
			audio_ctrl.setup(car)
	_update_day_night_cycle(0.0)

func _setup_performance_profile() -> void:
	var reg := get_node_or_null("/root/GameRegistry")
	_perf_quality = int(reg.graphics_quality) if (reg and "graphics_quality" in reg) else 0
	_apply_game_performance(_perf_quality)
	if reg and reg.has_signal("graphics_quality_changed") and not reg.graphics_quality_changed.is_connected(_on_graphics_quality_changed):
		reg.graphics_quality_changed.connect(_on_graphics_quality_changed)

func _on_graphics_quality_changed(q: int) -> void:
	_perf_quality = q
	_apply_game_performance(q)
	if car and car.has_method("apply_car_data"):
		var cdata: CarData = car.car_data if car.car_data else car._load_default_car_data()
		var reg_c := get_node_or_null("/root/GameRegistry")
		if car.use_selected_car_from_garage and not car.ai_controlled and reg_c and reg_c.selected_car:
			cdata = reg_c.selected_car
		car.apply_car_data(cdata, car.active_paint_color)
	var reg := get_node_or_null("/root/GameRegistry")
	ToonWorldHelper.apply_toon_to_scene(self, reg.cartoon_shader_enabled if reg else true)

func _apply_game_performance(q: int) -> void:
	if camera:
		camera.far = 165.0 if q == 0 else (240.0 if q == 1 else 420.0)
	if sun_light:
		sun_light.shadow_enabled = (q >= 1)
		sun_light.directional_shadow_max_distance = 45.0 if q == 1 else 75.0
	if world_env and world_env.environment:
		world_env.environment.glow_enabled = false
		world_env.environment.ssao_enabled = false
		world_env.environment.fog_enabled = true
		world_env.environment.fog_density = 0.0022 if q == 0 else 0.0009
	if car:
		var smoke_amt: int = 6 if q == 0 else (10 if q == 1 else 16)
		if "smoke_rl" in car and car.smoke_rl:
			car.smoke_rl.amount = smoke_amt
		if "smoke_rr" in car and car.smoke_rr:
			car.smoke_rr.amount = smoke_amt
	if skid_mesh_instance:
		skid_mesh_instance.visible = (q >= 1)

func _setup_cartoon_camera_shader() -> void:
	var reg := get_node_or_null("/root/GameRegistry")
	var is_on: bool = reg.cartoon_shader_enabled if reg else true
	call_deferred("_apply_world_toon_shader", is_on)
	if reg and not reg.cartoon_shader_changed.is_connected(_on_cartoon_shader_toggled):
		reg.cartoon_shader_changed.connect(_on_cartoon_shader_toggled)

func _apply_world_toon_shader(enabled: bool) -> void:
	ToonWorldHelper.apply_toon_to_scene(self, enabled)

func _on_cartoon_shader_toggled(enabled: bool) -> void:
	ToonWorldHelper.apply_toon_to_scene(self, enabled)

func _setup_pause_menu() -> void:
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	pause_menu.restart_requested.connect(_on_pause_restart)
	pause_menu.main_menu_requested.connect(_return_to_menu)

func _on_pause_restart() -> void:
	if car and car.has_method("reset_car"):
		car.reset_car()
		cam_dist_spring = 0.0
		cam_dist_vel = 0.0

func _setup_skid_marks() -> void:
	imm_mesh = ImmediateMesh.new()
	if skid_mesh_instance:
		skid_mesh_instance.mesh = imm_mesh
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.02, 0.02, 0.025, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		skid_mesh_instance.material_override = mat

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R:
				if car and car.has_method("reset_car"):
					car.reset_car()
					cam_dist_spring = 0.0
					cam_dist_vel = 0.0
			KEY_C:
				camera_mode = (camera_mode + 1) % 4
				gear_kick_impulse = 0.65 # Dá um punch visual ao trocar de câmera

func _process(delta: float) -> void:
	_update_day_night_cycle(delta)
	if not car:
		return
	if not custom_camera_active:
		_update_juicy_camera(delta)
	_update_tacho_hud()
	_update_skid_marks()

func _update_day_night_cycle(delta: float) -> void:
	var time_speed_mult: float = 20.0 if Input.is_key_pressed(KEY_T) else 1.0
	if day_duration_seconds > 0.0:
		time_of_day = fmod(time_of_day + (24.0 / day_duration_seconds) * delta * time_speed_mult, 24.0)
	
	var sun_angle: float = ((time_of_day - 6.0) / 24.0) * TAU
	var sun_elevation: float = sin(sun_angle)
	
	if sun_light:
		sun_light.rotation = Vector3(-sun_angle, deg_to_rad(-25.0), 0.0)
		var day_factor: float = clampf(sun_elevation * 2.5 + 0.15, 0.0, 1.0)
		var sunset_factor: float = clampf(1.0 - absf(sun_elevation) * 3.0, 0.0, 1.0)
		sun_light.light_energy = day_factor * 1.4
		sun_light.light_color = Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.58, 0.28), sunset_factor)
		sun_light.shadow_enabled = (_perf_quality >= 1) and (sun_elevation > -0.05)
		
	if moon_light:
		var moon_angle: float = sun_angle + PI - deg_to_rad(28.0)
		moon_light.rotation = Vector3(-moon_angle, deg_to_rad(15.0), 0.0)
		var night_factor: float = clampf(-sun_elevation * 2.5 + 0.1, 0.0, 1.0)
		moon_light.light_energy = night_factor * 0.45
		moon_light.light_color = Color(0.62, 0.76, 0.96)
		moon_light.shadow_enabled = false
		
	if world_env and world_env.environment:
		var amb_factor: float = clampf(sun_elevation * 0.5 + 0.5, 0.0, 1.0)
		world_env.environment.ambient_light_energy = lerpf(0.45, 1.15, amb_factor)

func _update_juicy_camera(delta: float) -> void:
	if not camera or not car:
		return
		
	var car_pos: Vector3 = car.global_position
	var car_fwd: Vector3 = -car.global_transform.basis.z
	var car_right: Vector3 = car.global_transform.basis.x
	var car_up: Vector3 = car.global_transform.basis.y
	var vel_horiz: Vector3 = Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	var speed_mps: float = vel_horiz.length()
	var forward_speed: float = car.linear_velocity.dot(car_fwd)
	
	# 1. Detecta troca de marcha para dar o "Gear-Shift Whiplash Kick"
	if car.current_gear != prev_gear:
		if car.current_gear > prev_gear and car.throttle_input > 0.3:
			gear_kick_impulse = 1.0
		prev_gear = car.current_gear
	gear_kick_impulse = move_toward(gear_kick_impulse, 0.0, delta * 3.2)
	
	# 2. Aceleração longitudinal G-Force (Mola elástica de distância da câmera)
	var accel_g: float = clampf((forward_speed - prev_forward_speed) / maxf(delta, 0.001), -25.0, 25.0)
	prev_forward_speed = forward_speed
	
	var target_dist_offset: float = clampf(accel_g * 0.038, -0.65, 0.85)
	if car.clutch_kick_input and car.throttle_input > 0.2:
		target_dist_offset += 0.55
	if car.handbrake_input:
		target_dist_offset -= 0.55
	target_dist_offset += gear_kick_impulse * 0.42
	
	# Sistema massa-mola para o recuo/avanço elástico da câmera
	var spring_force: float = (target_dist_offset - cam_dist_spring) * 42.0 - cam_dist_vel * 8.5
	cam_dist_vel += spring_force * delta
	cam_dist_spring += cam_dist_vel * delta
	
	# 3. Ângulo de Drift e Swing Lateral (Rule-of-Thirds Hero Framing)
	var signed_drift: float = clampf(car.drift_angle_deg, -65.0, 65.0)
	var drift_norm: float = clampf(absf(signed_drift) / 42.0, 0.0, 1.0)
	var drift_sign: float = signf(signed_drift)
	
	# Quando o carro sai de lado, a câmera desliza para o lado externo da curva para mostrar a lateral do Škoda
	var target_side_swing: float = (signed_drift / 42.0) * 1.45
	cam_side_swing = lerpf(cam_side_swing, target_side_swing, delta * 5.5)
	
	# 4. Vibração / Camera Shake Procedural (Redline + Pneu Destracionando + Clutch Kick)
	shake_clock += delta * (24.0 + car.speed_kmh * 0.25)
	var rpm_shake: float = clampf((car.current_rpm - 6800.0) / 1700.0, 0.0, 1.0) * 0.015
	var drift_shake: float = car.rear_slip_intensity * clampf(car.speed_kmh / 60.0, 0.0, 1.0) * 0.028
	var boost_shake: float = (0.025 if (car.clutch_kick_input and car.throttle_input > 0.2) else 0.0) + gear_kick_impulse * 0.035
	var total_shake: float = rpm_shake + drift_shake + boost_shake
	
	var shake_offset := Vector3(
		sin(shake_clock * 1.7) * cos(shake_clock * 0.9),
		sin(shake_clock * 2.3 + 1.2),
		cos(shake_clock * 1.3)
	) * total_shake
	
	# 5. FOV Dinâmico (Warp Speed + Drift Wide Lens + Gear Kick)
	var speed_ratio: float = clampf(car.speed_kmh / 165.0, 0.0, 1.0)
	var base_fov: float = 65.0
	if camera_mode == 1:
		base_fov = 86.0 # Lente grande-angular estilo GoPro Action Cam
	elif camera_mode == 2:
		base_fov = 58.0 # Lente teleobjetiva cinematográfica
	elif camera_mode == 3:
		base_fov = 78.0
		
	var target_fov: float = base_fov + speed_ratio * 22.0 + drift_norm * 7.5 + gear_kick_impulse * 7.0
	if car.clutch_kick_input and car.throttle_input > 0.2:
		target_fov += 8.5
	if car.handbrake_input or car.brake_input > 0.4:
		target_fov -= 6.5
	target_fov = clampf(target_fov, 52.0, 104.0)
	cam_current_fov = lerpf(cam_current_fov, target_fov, delta * 9.0)
	camera.fov = cam_current_fov
	
	# 6. Dutch Angle / Roll Tilt (Inclição da lente na curva e no contra-esterço)
	var steer_tilt: float = -car.player_steer_input * deg_to_rad(3.2)
	var drift_tilt: float = deg_to_rad(-signed_drift * 0.18)
	var target_roll: float = clampf(steer_tilt + drift_tilt, deg_to_rad(-12.0), deg_to_rad(12.0))
	cam_current_roll = lerpf(cam_current_roll, target_roll, delta * 7.5)
	
	cam_pitch_kick = lerpf(cam_pitch_kick, gear_kick_impulse * 0.18 - car.brake_input * 0.12, delta * 10.0)
	
	# --------------------------------------------------------------------------
	# MODO 3: CÂMERA DO CAPÔ / COCKPIT COM G-FORCE
	# --------------------------------------------------------------------------
	if camera_mode == 3:
		var hood_pos: Vector3 = car_pos + car_up * 1.08 + car_fwd * 0.35 + shake_offset * 0.6
		camera.global_position = hood_pos
		var look_target: Vector3 = hood_pos + car_fwd * 20.0 + car_right * (-signed_drift * 0.18) + Vector3.UP * cam_pitch_kick
		camera.look_at(look_target, car_up)
		camera.rotate_object_local(Vector3.FORWARD, cam_current_roll * 0.85)
		return
		
	# --------------------------------------------------------------------------
	# MODO 1: FENDER / WHEEL ACTION CAM (GoPro colada no para-lama traseiro!)
	# Muda dinamicamente para o lado de fora do drift para focar na roda fumegando!
	# --------------------------------------------------------------------------
	if camera_mode == 1:
		var desired_side: float = fender_side_smooth
		if absf(signed_drift) > 8.0:
			desired_side = -drift_sign if drift_sign != 0.0 else 1.0
		fender_side_smooth = lerpf(fender_side_smooth, desired_side, delta * 3.8)
		
		var action_pos: Vector3 = (
			car_pos
			+ car_right * (1.28 * fender_side_smooth)
			- car_fwd * (2.15 + cam_dist_spring * 0.45)
			+ car_up * 0.64
			+ shake_offset * 1.15
		)
		camera.global_position = camera.global_position.lerp(action_pos, delta * 18.0)
		var action_look: Vector3 = (
			car_pos
			+ car_fwd * 1.65
			+ car_right * (0.25 * fender_side_smooth)
			+ car_up * (0.48 + cam_pitch_kick * 0.5)
		)
		camera.look_at(action_look, Vector3.UP)
		camera.rotate_object_local(Vector3.FORWARD, cam_current_roll * 1.25)
		return
		
	# --------------------------------------------------------------------------
	# MODO 0 (JUICY STREET DRIFT CAM) & MODO 2 (DRONE / TOUGE SWEEP CAM)
	# --------------------------------------------------------------------------
	var desired_dir: Vector3 = car_fwd
	if speed_mps > 2.5 and forward_speed > -0.5:
		# No drift, a câmera orbita mais para o vetor de velocidade para revelar toda a lateral do carro
		var vel_weight: float = lerpf(0.62, 0.84, drift_norm)
		if camera_mode == 2:
			vel_weight = 0.88
		desired_dir = (car_fwd * (1.0 - vel_weight) + vel_horiz.normalized() * vel_weight).normalized()
	
	var orbit_speed: float = 7.5 if camera_mode == 0 else 4.2
	cam_look_dir = cam_look_dir.slerp(desired_dir, delta * orbit_speed).normalized()
	var cam_right_vec: Vector3 = cam_look_dir.cross(Vector3.UP).normalized()
	
	# Quando o drift é forte, a câmera abaixa mais perto do asfalto e chega mais perto da traseira!
	var base_dist: float = lerpf(4.65, 3.85, drift_norm) if camera_mode == 0 else lerpf(8.8, 7.2, drift_norm)
	var final_dist: float = clampf(base_dist + cam_dist_spring, 2.9, 12.0)
	var base_height: float = lerpf(1.52, 1.08, drift_norm) if camera_mode == 0 else lerpf(3.8, 2.4, drift_norm)
	
	var side_mult: float = 1.0 if camera_mode == 0 else 1.85
	var target_cam_pos: Vector3 = (
		car_pos
		- cam_look_dir * final_dist
		+ Vector3.UP * base_height
		+ cam_right_vec * (cam_side_swing * side_mult)
		+ shake_offset
	)
	
	# Suavização elástica da posição da câmera (rápida no acompanhamento, solta na rotação)
	var follow_stiffness: float = 15.0 if camera_mode == 0 else 9.5
	camera.global_position = camera.global_position.lerp(target_cam_pos, 1.0 - exp(-follow_stiffness * delta))
	
	# O ponto para onde a câmera olha fica à frente do carro na direção da curva (descentrando o carro na tela com estilo)
	var lead_forward: Vector3 = (car_fwd * 0.5 + cam_look_dir * 0.5).normalized()
	var target_focus: Vector3 = (
		car_pos
		+ Vector3.UP * (0.68 + cam_pitch_kick - drift_norm * 0.14)
		+ lead_forward * (1.45 + speed_ratio * 1.1)
		- cam_right_vec * (cam_side_swing * 0.48)
	)
	cam_focus_pos = cam_focus_pos.lerp(target_focus, 1.0 - exp(-18.0 * delta))
	
	camera.look_at(cam_focus_pos + shake_offset * 0.5, Vector3.UP)
	camera.rotate_object_local(Vector3.FORWARD, cam_current_roll)

func _update_tacho_hud() -> void:
	if not tacho_hud or not car:
		return
	var rpm: float = car.current_rpm
	tacho_hud.target_rpm = rpm
	tacho_hud.needle_rpm = rpm
	tacho_hud.current_rpm = rpm
	tacho_hud.speed_kmh = car.speed_kmh
	var gear_prefix: String = "M" if car.manual_transmission else ""
	tacho_hud.gear = "R" if car.is_reversing else (gear_prefix + str(car.current_gear))
	tacho_hud.boost_pressure = car.rear_slip_intensity * 1.8
	tacho_hud.drift_angle_deg = car.drift_angle_deg

func _update_skid_marks() -> void:
	if _perf_quality == 0 or not car or not imm_mesh:
		return
		
	var leave_marks: bool = (car.rear_slip_intensity > 0.42 or absf(car.drift_angle_deg) > 14.0) and car.speed_kmh > 5.0
	var added_segment: bool = false
	
	if leave_marks and car.rear_wheels_grounded[0]:
		var cur_rl: Vector3 = car.rear_contact_points[0] + Vector3(0, 0.015, 0)
		if had_prev_rl and prev_rl_pos.distance_to(cur_rl) > 0.25:
			if prev_rl_pos.distance_to(cur_rl) < 3.0:
				_add_skid_quad(prev_rl_pos, cur_rl)
				added_segment = true
			prev_rl_pos = cur_rl
		elif not had_prev_rl:
			prev_rl_pos = cur_rl
			had_prev_rl = true
	else:
		had_prev_rl = false
		
	if leave_marks and car.rear_wheels_grounded[1]:
		var cur_rr: Vector3 = car.rear_contact_points[1] + Vector3(0, 0.015, 0)
		if had_prev_rr and prev_rr_pos.distance_to(cur_rr) > 0.25:
			if prev_rr_pos.distance_to(cur_rr) < 3.0:
				_add_skid_quad(prev_rr_pos, cur_rr)
				added_segment = true
			prev_rr_pos = cur_rr
		elif not had_prev_rr:
			prev_rr_pos = cur_rr
			had_prev_rr = true
	else:
		had_prev_rr = false
		
	if added_segment:
		_rebuild_skid_mesh()

func _add_skid_quad(p1: Vector3, p2: Vector3) -> void:
	var dir: Vector3 = (p2 - p1).normalized()
	var side: Vector3 = dir.cross(Vector3.UP).normalized() * 0.14
	skid_segments.append({
		"a": p1 - side,
		"b": p1 + side,
		"c": p2 + side,
		"d": p2 - side
	})
	if skid_segments.size() > MAX_SKID_SEGMENTS:
		skid_segments.pop_front()

func _rebuild_skid_mesh() -> void:
	imm_mesh.clear_surfaces()
	if skid_segments.is_empty():
		return
	imm_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for seg in skid_segments:
		imm_mesh.surface_add_vertex(seg["a"])
		imm_mesh.surface_add_vertex(seg["b"])
		imm_mesh.surface_add_vertex(seg["c"])
		
		imm_mesh.surface_add_vertex(seg["a"])
		imm_mesh.surface_add_vertex(seg["c"])
		imm_mesh.surface_add_vertex(seg["d"])
	imm_mesh.surface_end()

func _return_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
