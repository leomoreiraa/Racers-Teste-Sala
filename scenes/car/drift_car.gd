@tool
extends RigidBody3D

# ==============================================================================
# CUSTOM RAYCAST RWD DRIFT VEHICLE PHYSICS (GODOT 4 + JOLT PHYSICS)
# Dinâmico via CarData (.tres) — funciona com qualquer carro importado (.glb/.gltf/.tscn)!
# ==============================================================================

@export_group("Configuração Dinâmica (CarData)")
## Arraste qualquer recurso CarData (.tres) aqui para trocar o carro e toda a física ao vivo!
@export var car_data: CarData = null:
	set(value):
		if car_data and car_data.changed.is_connected(_on_car_data_changed):
			car_data.changed.disconnect(_on_car_data_changed)
		car_data = value
		if car_data and not car_data.changed.is_connected(_on_car_data_changed):
			car_data.changed.connect(_on_car_data_changed)
		if is_inside_tree():
			apply_car_data(car_data)
## Se ligado, carrega automaticamente o carro e a cor escolhidos na Garagem ao iniciar o jogo.
@export var use_selected_car_from_garage: bool = true
## Se ligado, este carro é controlado por IA (Bot de Corrida) ou Piloto Automático pós-corrida.
@export var ai_controlled: bool = false
## Se ligado, preserva `active_paint_color` em vez de sobrescrever com `default_paint_color` do CarData.
@export var use_custom_paint_color: bool = false
## Mostra seta azul da frente (-Z) e posição das rodas no Editor da Godot para ajudar no alinhamento.
@export var show_editor_guides: bool = true:
	set(value):
		show_editor_guides = value
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild_editor_guides()
## Clique aqui no Inspector se quiser recarregar o modelo 3D após editar o CarData.
@export var refresh_preview_now: bool = false:
	set(value):
		refresh_preview_now = false
		if is_inside_tree():
			apply_car_data(car_data)

@export_group("Visual Model & Toon Shader")
@export var base_toon_material: ShaderMaterial

@export_group("Suspension (Spring-Damper)")
@export var suspension_rest_dist: float = 0.35
@export var wheel_radius: float = 0.293
@export var spring_stiffness: float = 38000.0
@export var spring_damper_bump: float = 4200.0
@export var spring_damper_rebound: float = 3600.0
@export var roll_influence: float = 0.08

@export_group("Steering & Caster (Drift Kit)")
@export var max_steer_angle_deg: float = 42.0
@export var steer_speed: float = 7.5
@export var caster_self_align: float = 0.68
@export var ackermann_factor: float = 0.15

@export_group("Engine & RWD Drivetrain (Tração Traseira)")
@export var max_engine_force: float = 11500.0
@export var clutch_kick_boost: float = 1.45
@export var max_brake_force: float = 9500.0
@export var reverse_force: float = 6500.0
@export var top_speed_kmh: float = 210.0

@export_group("Tire Model (Pacejka & Friction Circle)")
@export var front_tire_grip: float = 1.48
@export var rear_tire_grip_base: float = 1.38
@export var rear_tire_grip_drifting: float = 0.48
@export var pacejka_B: float = 10.5
@export var pacejka_C: float = 1.85
@export var pacejka_E: float = 0.95
@export var drift_yaw_stability: float = 2200.0

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var visual_chassis: Node3D = $VisualChassis
@onready var wheel_fl: RayCast3D = $Wheels/WheelFL
@onready var wheel_fr: RayCast3D = $Wheels/WheelFR
@onready var wheel_rl: RayCast3D = $Wheels/WheelRL
@onready var wheel_rr: RayCast3D = $Wheels/WheelRR
@onready var smoke_rl: CPUParticles3D = $SmokeParticles/SmokeRL
@onready var smoke_rr: CPUParticles3D = $SmokeParticles/SmokeRR

# Estado dinâmico da direção e transmissão
var current_steer_rad: float = 0.0
var player_steer_input: float = 0.0
var throttle_input: float = 0.0
var brake_input: float = 0.0
var handbrake_input: bool = false
var clutch_kick_input: bool = false

# Controles externos (IA / Bot / Largada travada)
var controls_locked: bool = false
var ai_steer_input: float = 0.0
var ai_throttle_input: float = 0.0
var ai_brake_input: float = 0.0
var ai_handbrake_input: bool = false
var ai_clutch_kick_input: bool = false
var ai_reverse_input: bool = false

# Boost de placas da pista (BoostPad) e aderência de clima (Chuva)
var external_boost_timer: float = 0.0
var external_boost_mult: float = 1.0
var weather_grip_multiplier: float = 1.0

# Telemetria do motor, câmbio de 6 marchas e rodas traseiras (RWD)
var current_rpm: float = 1100.0
var idle_rpm: float = 1100.0
var max_rpm: float = 8500.0
var redline_rpm: float = 7800.0
var limiter_rpm: float = 8150.0
var current_gear: int = 1
var gear_ratios: Array[float] = [3.35, 2.18, 1.56, 1.20, 0.96, 0.79]
var final_drive: float = 4.10
var is_reversing: bool = false
var manual_transmission: bool = false
var shift_cut_timer: float = 0.0
var shift_cooldown: float = 0.0
var manual_override_timer: float = 0.0
var limiter_cut_timer: float = 0.0
var clutch_kick_impulse: float = 0.0
var was_clutch_kicking: bool = false

# Velocidade superficial das rodas traseiras (m/s)
var rear_wheel_surface_speed: float = 0.0
var front_wheel_surface_speed: float = 0.0
var rear_slip_intensity: float = 0.0

# Telemetria de Drift exposta para o HUD e Câmera
var speed_kmh: float = 0.0
var drift_angle_deg: float = 0.0
var is_drifting: bool = false
var grounded_wheels_count: int = 0
var rear_contact_points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var rear_wheels_grounded: Array[bool] = [false, false]

# Rotação acumulada das rodas
var spin_angle_front: float = 0.0
var spin_angle_rear: float = 0.0

var spawn_transform: Transform3D
var active_paint_color: Color = Color(0.85, 0.08, 0.12, 1.0)

func _ready() -> void:
	if Engine.is_editor_hint():
		var data_to_show := car_data if car_data else _load_default_car_data()
		apply_car_data(data_to_show)
		_rebuild_editor_guides()
		return
		
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.25, -0.06)
	linear_damp = 0.05
	angular_damp = 0.6
	continuous_cd = true
	spawn_transform = global_transform
	add_to_group("race_car")
	
	# Decide qual CarData carregar em jogo
	var chosen_data: CarData = car_data
	var chosen_paint: Color = active_paint_color
	var registry := get_node_or_null("/root/GameRegistry")
	if use_selected_car_from_garage and not ai_controlled and registry and registry.selected_car != null:
		chosen_data = registry.selected_car
		chosen_paint = registry.selected_paint_color
	elif chosen_data != null:
		if not use_custom_paint_color:
			chosen_paint = chosen_data.default_paint_color
	else:
		chosen_data = _load_default_car_data()
		if chosen_data and not use_custom_paint_color:
			chosen_paint = chosen_data.default_paint_color
			
	active_paint_color = chosen_paint
	apply_car_data(chosen_data, chosen_paint)
	
	for w in [wheel_fl, wheel_fr, wheel_rl, wheel_rr]:
		if w:
			w.add_exception(self)

func _on_car_data_changed() -> void:
	if is_inside_tree():
		apply_car_data(car_data)

func _load_default_car_data() -> CarData:
	if ResourceLoader.exists("res://content/cars/skoda_ferat.tres"):
		var res = load("res://content/cars/skoda_ferat.tres")
		if res is CarData:
			return res as CarData
	var fallback := CarData.new()
	fallback.car_id = "skoda_ferat"
	fallback.display_name = "SKODA 110 FERAT"
	fallback.model_path = "res://assets/skoda_ferat/scene.gltf"
	fallback.model_rotation_y_deg = 180.0
	return fallback

func apply_car_data(data: CarData, override_paint: Color = Color(-1, -1, -1, -1)) -> void:
	if not data:
		return
		
	# 1. Aplica parâmetros de física
	mass = data.mass_kg
	suspension_rest_dist = data.suspension_rest_dist
	wheel_radius = data.wheel_radius
	spring_stiffness = data.spring_stiffness
	spring_damper_bump = data.spring_damper_bump
	spring_damper_rebound = data.spring_damper_rebound
	max_steer_angle_deg = data.max_steer_angle_deg
	steer_speed = data.steer_speed
	caster_self_align = data.caster_self_align
	max_engine_force = data.max_engine_force
	clutch_kick_boost = data.clutch_kick_boost
	max_brake_force = data.max_brake_force
	reverse_force = data.reverse_force
	top_speed_kmh = data.top_speed_kmh
	front_tire_grip = data.front_tire_grip
	rear_tire_grip_base = data.rear_tire_grip_base
	rear_tire_grip_drifting = data.rear_tire_grip_drifting
	drift_yaw_stability = data.drift_yaw_stability
	
	# 2. Reposiciona colisão e os 4 RayCasts das rodas
	if collision_shape:
		if collision_shape.shape is BoxShape3D:
			var box := (collision_shape.shape as BoxShape3D).duplicate() as BoxShape3D
			box.size = data.chassis_collision_size
			collision_shape.shape = box
		collision_shape.position = Vector3(0.0, data.chassis_collision_offset_y, 0.0)
		
	var ray_len: float = -(suspension_rest_dist + wheel_radius)
	if wheel_fl:
		wheel_fl.position = Vector3(-data.wheel_track_x, data.wheel_mount_y, data.wheel_front_z)
		wheel_fl.target_position = Vector3(0.0, ray_len, 0.0)
	if wheel_fr:
		wheel_fr.position = Vector3(data.wheel_track_x, data.wheel_mount_y, data.wheel_front_z)
		wheel_fr.target_position = Vector3(0.0, ray_len, 0.0)
	if wheel_rl:
		wheel_rl.position = Vector3(-data.wheel_track_x, data.wheel_mount_y, data.wheel_rear_z)
		wheel_rl.target_position = Vector3(0.0, ray_len, 0.0)
	if wheel_rr:
		wheel_rr.position = Vector3(data.wheel_track_x, data.wheel_mount_y, data.wheel_rear_z)
		wheel_rr.target_position = Vector3(0.0, ray_len, 0.0)
		
	# 3. Cor da fumaça dos pneus
	for smoke in [smoke_rl, smoke_rr]:
		if smoke and smoke.mesh is PrimitiveMesh:
			var pm := smoke.mesh as PrimitiveMesh
			if pm.material is ShaderMaterial:
				var sm := pm.material.duplicate() as ShaderMaterial
				sm.set_shader_parameter("albedo_color", data.smoke_color)
				pm.material = sm
				
	# 4. Instancia modelo 3D e rodas visuais
	var paint_col: Color = override_paint if override_paint.r >= 0.0 else data.default_paint_color
	_setup_visual_model(data, paint_col)
	
	if Engine.is_editor_hint():
		_rebuild_editor_guides()

func _setup_visual_model(data: CarData, paint_col: Color) -> void:
	if not visual_chassis:
		return
		
	# Limpa chassi antigo
	for child in visual_chassis.get_children():
		visual_chassis.remove_child(child)
		child.queue_free()
		
	var model_inst := CarModelLoader.instantiate_model(data)
	if not model_inst:
		return
	visual_chassis.add_child(model_inst)
	
	var vis_info := CarModelLoader.apply_car_visuals(model_inst, data, base_toon_material, paint_col, true)
	
	# Escolhe a malha das 4 rodas físicas (override -> extraída do 3D -> procedural fallback)
	var wheel_mesh: Mesh = data.wheel_mesh_override
	var wheel_mat: Material = vis_info["wheel_material"]
	var using_extracted: bool = false
	
	if wheel_mesh == null and vis_info["extracted_wheel_mesh"] != null:
		wheel_mesh = vis_info["extracted_wheel_mesh"]
		using_extracted = true
	elif wheel_mesh == null and data.use_procedural_wheel_fallback:
		wheel_mesh = CarModelLoader.create_procedural_wheel_mesh(data.wheel_radius, 0.24)
		wheel_mat = CarModelLoader.create_default_wheel_material(base_toon_material)
		
	var wheel_rays: Array[RayCast3D] = [wheel_fl, wheel_fr, wheel_rl, wheel_rr]
	var is_left_side: Array[bool] = [true, false, true, false]
	for i in range(4):
		if not wheel_rays[i]:
			continue
		var visual_node: Node3D = wheel_rays[i].get_node_or_null("WheelVisual")
		if visual_node and Engine.is_editor_hint():
			visual_node.position.y = -suspension_rest_dist * 0.78
		var spin_pivot: Node3D = wheel_rays[i].get_node_or_null("WheelVisual/SpinPivot")
		if spin_pivot:
			for c in spin_pivot.get_children():
				spin_pivot.remove_child(c)
				c.queue_free()
			if wheel_mesh:
				var w_mi := MeshInstance3D.new()
				w_mi.name = "WheelMesh"
				w_mi.mesh = wheel_mesh
				if wheel_mat:
					w_mi.material_override = wheel_mat
				var final_wheel_scale: float = data.wheel_visual_scale
				if using_extracted:
					final_wheel_scale *= data.model_scale
				w_mi.scale = Vector3.ONE * final_wheel_scale
				if is_left_side[i] and data.flip_left_wheels:
					w_mi.rotation = Vector3(0.0, PI, 0.0)
				spin_pivot.add_child(w_mi)

func _rebuild_editor_guides() -> void:
	var old := get_node_or_null("_EditorGuides")
	if old:
		remove_child(old)
		old.queue_free()
	if not Engine.is_editor_hint() or not show_editor_guides:
		return
		
	var guides := Node3D.new()
	guides.name = "_EditorGuides"
	add_child(guides)
	
	# Seta azul apontando para a FRENTE (-Z)
	var arrow_mat := StandardMaterial3D.new()
	arrow_mat.albedo_color = Color(0.0, 0.94, 1.0, 0.85)
	arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	
	var shaft := MeshInstance3D.new()
	var shaft_box := BoxMesh.new()
	shaft_box.size = Vector3(0.14, 0.06, 1.6)
	shaft.mesh = shaft_box
	shaft.material_override = arrow_mat
	shaft.position = Vector3(0.0, 0.12, -2.9)
	guides.add_child(shaft)
	
	var tip := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.32
	cone.height = 0.7
	tip.mesh = cone
	tip.material_override = arrow_mat
	tip.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	tip.position = Vector3(0.0, 0.12, -3.9)
	guides.add_child(tip)

func apply_boost(multiplier: float = 1.75, duration: float = 1.4) -> void:
	external_boost_mult = maxf(external_boost_mult, multiplier)
	external_boost_timer = maxf(external_boost_timer, duration)
	# Impulso instantâneo para dar sensação imediata de nitro!
	var fwd: Vector3 = -global_transform.basis.z
	apply_central_impulse(fwd * mass * 5.5)

func reset_car() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = spawn_transform
	rear_wheel_surface_speed = 0.0
	front_wheel_surface_speed = 0.0
	rear_slip_intensity = 0.0
	current_rpm = idle_rpm
	current_gear = 1
	shift_cut_timer = 0.0
	shift_cooldown = 0.0
	limiter_cut_timer = 0.0
	clutch_kick_impulse = 0.0
	external_boost_timer = 0.0
	external_boost_mult = 1.0

func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or ai_controlled or controls_locked:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E, KEY_PAGEUP:
				manual_override_timer = 2.5
				shift_up()
			KEY_Q, KEY_PAGEDOWN:
				manual_override_timer = 2.5
				shift_down()

func shift_up() -> void:
	if is_reversing:
		is_reversing = false
		current_gear = 1
		shift_cut_timer = 0.14
		shift_cooldown = 0.38
		return
	if current_gear < gear_ratios.size():
		current_gear += 1
		shift_cut_timer = 0.14
		shift_cooldown = 0.42

func shift_down() -> void:
	if is_reversing:
		return
	if current_gear > 1:
		current_gear -= 1
		shift_cut_timer = 0.11
		shift_cooldown = 0.38
		var new_gear_max_spd: float = _get_gear_max_speed_mps(current_gear)
		var matched_rpm: float = clampf((absf(rear_wheel_surface_speed) / new_gear_max_spd) * redline_rpm, idle_rpm, max_rpm - 200.0)
		current_rpm = maxf(current_rpm, matched_rpm + 450.0)
		if speed_kmh > 25.0 and current_rpm > 4600.0:
			rear_slip_intensity = maxf(rear_slip_intensity, 0.72)

func _get_gear_max_speed_mps(gear_idx: int) -> float:
	var g: int = clampi(gear_idx, 1, gear_ratios.size())
	var ratio: float = gear_ratios[g - 1]
	var max_wheel_rad_per_sec: float = ((redline_rpm * TAU) / 60.0) / (ratio * final_drive)
	return maxf(max_wheel_rad_per_sec * wheel_radius, 5.0)

func _read_inputs() -> void:
	if ai_controlled:
		if controls_locked:
			player_steer_input = 0.0
			throttle_input = ai_throttle_input
			brake_input = 1.0
			handbrake_input = true
			clutch_kick_input = false
			is_reversing = false
			return
		player_steer_input = clampf(ai_steer_input, -1.0, 1.0)
		handbrake_input = ai_handbrake_input
		clutch_kick_input = ai_clutch_kick_input
		is_reversing = ai_reverse_input
		throttle_input = clampf(ai_throttle_input, 0.0, 1.0)
		brake_input = clampf(ai_brake_input, 0.0, 1.0)
		return

	var fwd: float = 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or Input.is_action_pressed("ui_up"):
		fwd += 1.0
	
	if controls_locked:
		# Na contagem regressiva (3-2-1), permite acelerar o motor em ponto morto enquanto segura o carro no grid!
		player_steer_input = 0.0
		throttle_input = fwd
		brake_input = 1.0
		handbrake_input = true
		clutch_kick_input = false
		is_reversing = false
		return
	
	var bwd: float = 0.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or Input.is_action_pressed("ui_down"):
		bwd += 1.0
		
	var left: float = 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) or Input.is_action_pressed("ui_left"):
		left += 1.0
		
	var right: float = 0.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) or Input.is_action_pressed("ui_right"):
		right += 1.0
		
	player_steer_input = left - right
	handbrake_input = Input.is_key_pressed(KEY_SPACE)
	clutch_kick_input = Input.is_key_pressed(KEY_SHIFT)
	
	var forward_dir: Vector3 = -global_transform.basis.z
	var forward_speed: float = linear_velocity.dot(forward_dir)
	
	if bwd > 0.1 and forward_speed < 1.5 and fwd < 0.1:
		is_reversing = true
		throttle_input = bwd
		brake_input = 0.0
	elif is_reversing and fwd > 0.1:
		is_reversing = false
		throttle_input = fwd
		brake_input = 0.0
	else:
		if forward_speed > 0.5:
			is_reversing = false
		throttle_input = fwd
		brake_input = bwd

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
		
	if external_boost_timer > 0.0:
		external_boost_timer -= delta
		if external_boost_timer <= 0.0:
			external_boost_mult = 1.0
			
	_read_inputs()
	
	var car_forward: Vector3 = -global_transform.basis.z
	var car_right: Vector3 = global_transform.basis.x
	var car_up: Vector3 = global_transform.basis.y
	
	var horiz_vel: Vector3 = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var horiz_speed: float = horiz_vel.length()
	var forward_speed: float = linear_velocity.dot(car_forward)
	speed_kmh = horiz_speed * 3.6
	
	if horiz_speed > 2.0 and forward_speed > -1.0:
		var local_vel_x: float = linear_velocity.dot(car_right)
		var local_vel_z: float = maxf(forward_speed, 0.5)
		drift_angle_deg = rad_to_deg(atan2(local_vel_x, local_vel_z))
	else:
		drift_angle_deg = move_toward(drift_angle_deg, 0.0, delta * 90.0)
	
	var max_steer_rad: float = deg_to_rad(max_steer_angle_deg)
	var target_steer: float = player_steer_input * max_steer_rad
	
	var speed_factor: float = clampf(speed_kmh / 180.0, 0.0, 1.0)
	if absf(drift_angle_deg) < 10.0:
		target_steer *= lerpf(1.0, 0.65, speed_factor)
	
	if horiz_speed > 3.5 and forward_speed > 1.0:
		var slip_rad: float = deg_to_rad(drift_angle_deg)
		var caster_angle: float = clampf(-slip_rad * caster_self_align, -max_steer_rad * 0.85, max_steer_rad * 0.85)
		target_steer = clampf(target_steer + caster_angle * (1.0 - absf(player_steer_input) * 0.35), -max_steer_rad, max_steer_rad)
	
	current_steer_rad = move_toward(current_steer_rad, target_steer, steer_speed * delta)
	
	_update_rwd_drivetrain(delta, forward_speed, horiz_speed)
	
	grounded_wheels_count = 0
	
	var steer_fl: float = current_steer_rad * (1.0 + ackermann_factor if current_steer_rad > 0.0 else 1.0 - ackermann_factor)
	var steer_fr: float = current_steer_rad * (1.0 + ackermann_factor if current_steer_rad < 0.0 else 1.0 - ackermann_factor)
	
	_process_single_wheel(wheel_fl, steer_fl, false, 0, delta)
	_process_single_wheel(wheel_fr, steer_fr, false, 1, delta)
	_process_single_wheel(wheel_rl, 0.0, true, 2, delta)
	_process_single_wheel(wheel_rr, 0.0, true, 3, delta)
	
	is_drifting = ( grounded_wheels_count >= 2 ) and ( (absf(drift_angle_deg) > 12.0 and speed_kmh > 15.0) or (rear_slip_intensity > 0.45 and throttle_input > 0.2) )
	var emit_smoke: bool = is_drifting or (rear_slip_intensity > 0.38 and speed_kmh > 4.0)
	if smoke_rl:
		smoke_rl.emitting = emit_smoke and rear_wheels_grounded[0]
		if rear_wheels_grounded[0]:
			smoke_rl.global_position = rear_contact_points[0] + Vector3(0.0, 0.12, 0.0)
	if smoke_rr:
		smoke_rr.emitting = emit_smoke and rear_wheels_grounded[1]
		if rear_wheels_grounded[1]:
			smoke_rr.global_position = rear_contact_points[1] + Vector3(0.0, 0.12, 0.0)
	
	_apply_drift_stabilization_and_visual_roll(delta, car_up, car_right, car_forward)
	
	front_wheel_surface_speed = forward_speed
	spin_angle_front = fmod(spin_angle_front - (front_wheel_surface_speed / maxf(wheel_radius, 0.1)) * delta, TAU)
	spin_angle_rear = fmod(spin_angle_rear - (rear_wheel_surface_speed / maxf(wheel_radius, 0.1)) * delta, TAU)
	_update_wheel_visual_transforms(steer_fl, steer_fr)

func _update_rwd_drivetrain(delta: float, forward_speed: float, _horiz_speed: float) -> void:
	var fwd_kmh: float = maxf(0.0, forward_speed * 3.6)
	var speed_ratio: float = clampf(fwd_kmh / maxf(top_speed_kmh, 50.0), 0.0, 1.0)
	if not is_reversing:
		var desired_gear: int = clampi(int(speed_ratio * 5.0) + 1, 1, 5)
		if absf(drift_angle_deg) < 18.0 or desired_gear < current_gear:
			current_gear = desired_gear
	
	var gear_mult: float = gear_ratios[current_gear - 1] if not is_reversing else 3.2
	
	if handbrake_input:
		rear_wheel_surface_speed = 0.0
		rear_slip_intensity = 1.0
	elif throttle_input > 0.05:
		var boost_mult: float = (clutch_kick_boost if clutch_kick_input else 1.0) * external_boost_mult
		var dir_sign: float = -1.0 if is_reversing else 1.0
		
		var turn_preload: float = absf(current_steer_rad) / deg_to_rad(max_steer_angle_deg)
		var slide_preload: float = clampf(absf(drift_angle_deg) / 22.0, 0.0, 1.0)
		var wheelspin_potential: float = throttle_input * boost_mult * (0.48 + 0.58 * maxf(turn_preload, slide_preload) + (0.48 if clutch_kick_input else 0.0))
		
		var effective_drift_mult: float = maxf(gear_mult, 2.35)
		var target_excess_speed: float = (12.5 * effective_drift_mult * 0.45) * clampf(wheelspin_potential, 0.0, 1.45)
		var target_wheel_speed: float = forward_speed + dir_sign * target_excess_speed
		rear_wheel_surface_speed = move_toward(rear_wheel_surface_speed, target_wheel_speed, delta * 68.0)
		
		var slip_diff: float = absf(rear_wheel_surface_speed - forward_speed)
		rear_slip_intensity = move_toward(rear_slip_intensity, clampf(slip_diff / 9.5, 0.0, 1.0), delta * 9.5)
	else:
		rear_wheel_surface_speed = move_toward(rear_wheel_surface_speed, forward_speed, delta * 28.0)
		rear_slip_intensity = move_toward(rear_slip_intensity, 0.0, delta * 4.5)
	
	var wheel_rpm_factor: float = clampf(absf(rear_wheel_surface_speed) / (38.0 / gear_mult), 0.0, 1.0)
	var target_rpm: float = lerpf(idle_rpm, max_rpm, maxf(wheel_rpm_factor, throttle_input * (0.85 if not clutch_kick_input else 0.98)))
	if handbrake_input and throttle_input < 0.1:
		target_rpm = idle_rpm
	current_rpm = move_toward(current_rpm, target_rpm + (randf() - 0.5) * 90.0, delta * 14000.0)
	current_rpm = clampf(current_rpm, idle_rpm, max_rpm)

func _process_single_wheel(ray: RayCast3D, steer_angle: float, is_rear_rwd: bool, wheel_index: int, _delta: float) -> void:
	if not ray:
		return
		
	ray.force_raycast_update()
	if not ray.is_colliding():
		if is_rear_rwd:
			rear_wheels_grounded[wheel_index - 2] = false
		return
		
	grounded_wheels_count += 1
	var hit_point: Vector3 = ray.get_collision_point()
	var hit_normal: Vector3 = ray.get_collision_normal()
	
	if is_rear_rwd:
		rear_wheels_grounded[wheel_index - 2] = true
		rear_contact_points[wheel_index - 2] = hit_point
	
	var dist: float = ray.global_position.distance_to(hit_point)
	var spring_len: float = clampf(dist - wheel_radius, 0.0, suspension_rest_dist)
	var compression: float = suspension_rest_dist - spring_len
	
	var com_world: Vector3 = to_global(center_of_mass)
	var vel_at_wheel: Vector3 = linear_velocity + angular_velocity.cross(hit_point - com_world)
	var vertical_vel: float = hit_normal.dot(vel_at_wheel)
	
	var damper: float = spring_damper_bump if vertical_vel < 0.0 else spring_damper_rebound
	var normal_load: float = maxf(0.0, compression * spring_stiffness - vertical_vel * damper)
	
	var susp_force: Vector3 = hit_normal * normal_load
	var susp_offset: Vector3 = ray.global_position - global_position
	apply_force(susp_force, susp_offset)
	
	var visual_node: Node3D = ray.get_node_or_null("WheelVisual")
	if visual_node:
		visual_node.position.y = -spring_len
	
	var wheel_basis: Basis = global_transform.basis.rotated(global_transform.basis.y, steer_angle)
	var wheel_forward: Vector3 = (-wheel_basis.z).slide(hit_normal).normalized()
	var wheel_right: Vector3 = (wheel_basis.x).slide(hit_normal).normalized()
	
	var v_long: float = wheel_forward.dot(vel_at_wheel)
	var v_lat: float = wheel_right.dot(vel_at_wheel)
	
	var car_up: Vector3 = global_transform.basis.y
	var horiz_wheel_offset: Vector3 = (hit_point - com_world).slide(car_up)
	var tire_force_pos: Vector3 = (com_world - global_position) + horiz_wheel_offset - car_up * roll_influence
	
	var slip_angle: float = 0.0
	if absf(v_long) > 0.4 or absf(v_lat) > 0.4:
		slip_angle = -atan2(v_lat, maxf(absf(v_long), 1.15))
	
	var effective_grip: float = front_tire_grip * weather_grip_multiplier
	if is_rear_rwd:
		effective_grip = lerpf(rear_tire_grip_base, rear_tire_grip_drifting, rear_slip_intensity) * weather_grip_multiplier
	
	var pacejka_lat: float = _compute_pacejka(slip_angle, normal_load * effective_grip)
	
	var low_speed_blend: float = clampf(vel_at_wheel.length() / 1.5, 0.0, 1.0)
	var static_lat_lock: float = -v_lat * normal_load * 1.8
	var final_lat_force_mag: float = lerpf(static_lat_lock, pacejka_lat, low_speed_blend)
	
	apply_force(wheel_right * final_lat_force_mag, tire_force_pos)
	
	var long_force_mag: float = 0.0
	
	if controls_locked:
		long_force_mag = -v_long * 6000.0
		apply_force(wheel_forward * long_force_mag, tire_force_pos)
		return
	
	if is_rear_rwd:
		if handbrake_input:
			long_force_mag = -clampf(v_long * 1800.0, -max_brake_force, max_brake_force)
		elif throttle_input > 0.01 or external_boost_timer > 0.0:
			var boost: float = (clutch_kick_boost if clutch_kick_input else 1.0) * external_boost_mult
			var eff_top: float = top_speed_kmh * (1.25 if external_boost_timer > 0.0 else 1.0)
			var speed_limiter: float = 1.0 - clampf(speed_kmh / maxf(eff_top, 50.0), 0.0, 1.0)
			var eff_throttle: float = maxf(throttle_input, 0.85 if external_boost_timer > 0.0 else 0.0)
			if is_reversing:
				long_force_mag = -throttle_input * reverse_force * 0.5
			else:
				long_force_mag = eff_throttle * max_engine_force * 0.5 * boost * maxf(speed_limiter, 0.15)
	
	if brake_input > 0.01 and not is_reversing:
		var brake_bias: float = 0.35 if is_rear_rwd else 0.65
		var pedal_brake: float = -signf(v_long) * brake_input * max_brake_force * brake_bias
		if absf(v_long) < 0.5:
			pedal_brake = -v_long * 4000.0
		long_force_mag += pedal_brake
	
	if throttle_input < 0.01 and brake_input < 0.01 and not handbrake_input and external_boost_timer <= 0.0:
		long_force_mag -= v_long * 140.0
		
	apply_force(wheel_forward * long_force_mag, tire_force_pos)

func _compute_pacejka(slip_angle: float, peak_load_force: float) -> float:
	var bx: float = pacejka_B * slip_angle
	var inner: float = bx - pacejka_E * (bx - atan(bx))
	return peak_load_force * sin(pacejka_C * atan(inner))

func _apply_drift_stabilization_and_visual_roll(delta: float, car_up: Vector3, car_right: Vector3, _car_forward: Vector3) -> void:
	if grounded_wheels_count >= 2:
		var yaw_rate: float = angular_velocity.dot(car_up)
		var abs_drift: float = absf(drift_angle_deg)
		var damping_mult: float = 1.0 + clampf((abs_drift - 25.0) / 35.0, 0.0, 2.2)
		apply_torque(-car_up * yaw_rate * drift_yaw_stability * damping_mult)
	
	if visual_chassis:
		var lat_vel: float = linear_velocity.dot(car_right)
		var target_roll: float = clampf(-lat_vel * 0.012, deg_to_rad(-5.5), deg_to_rad(5.5))
		var target_pitch: float = clampf((throttle_input * 0.02) - (brake_input * 0.035), deg_to_rad(-3.5), deg_to_rad(3.5))
		visual_chassis.rotation.z = lerpf(visual_chassis.rotation.z, target_roll, delta * 8.0)
		visual_chassis.rotation.x = lerpf(visual_chassis.rotation.x, target_pitch, delta * 8.0)

func _update_wheel_visual_transforms(steer_fl: float, steer_fr: float) -> void:
	var wheels: Array[RayCast3D] = [wheel_fl, wheel_fr, wheel_rl, wheel_rr]
	var steers: Array[float] = [steer_fl, steer_fr, 0.0, 0.0]
	var spins: Array[float] = [spin_angle_front, spin_angle_front, spin_angle_rear, spin_angle_rear]
	
	for i in range(4):
		if not wheels[i]:
			continue
		var visual: Node3D = wheels[i].get_node_or_null("WheelVisual")
		if visual:
			visual.rotation.y = steers[i]
			var spin_pivot: Node3D = visual.get_node_or_null("SpinPivot")
			if spin_pivot:
				spin_pivot.rotation.x = spins[i]
