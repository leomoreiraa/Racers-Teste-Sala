class_name RemoteLanCar
extends AnimatableBody3D

## Representação 3D interpolada de um jogador remoto (ou bot sincronizado) no modo LAN até 12 jogadores!
## Usa o mesmo modelo 3D/pintura/Toon Shader do CarModelLoader, rodas girando e esterçando,
## fumaça de drift, som espacial 3D, colisão sólida com o jogador e tag flutuante estilo Forza!

var net_id: int = 0
var driver_name: String = "PILOTO"
var paint_color: Color = Color(0.0, 0.88, 1.0, 1.0)
var speed_kmh: float = 0.0
var current_rpm: float = 1100.0
var drift_angle_deg: float = 0.0
var is_drifting: bool = false

var _target_pos: Vector3 = Vector3.ZERO
var _target_rot: Quaternion = Quaternion.IDENTITY
var _target_vel: Vector3 = Vector3.ZERO
var _target_steer: float = 0.0
var _target_rpm: float = 1100.0
var _has_snapshot: bool = false
var _last_snapshot_age: float = 0.0

var _wheel_radius: float = 0.30
var _spin_angle: float = 0.0
var _wheel_visuals: Array[Node3D] = []
var _wheel_spin_pivots: Array[Node3D] = []
var _smoke_rl: CPUParticles3D = null
var _smoke_rr: CPUParticles3D = null
var _name_label: Label3D = null
var _engine_audio: AudioStreamPlayer3D = null
var _last_badge_rank: int = -1

func setup(
	p_net_id: int,
	p_driver_name: String,
	car_data: CarData,
	p_paint_color: Color,
	base_toon_material: ShaderMaterial,
	initial_xform: Transform3D
) -> void:
	net_id = p_net_id
	driver_name = p_driver_name
	paint_color = p_paint_color
	sync_to_physics = false
	add_to_group("race_car")

	global_transform = initial_xform
	_target_pos = initial_xform.origin
	_target_rot = initial_xform.basis.orthonormalized().get_rotation_quaternion()

	var data: CarData = car_data
	if data == null:
		if ResourceLoader.exists("res://content/cars/skoda_ferat.tres"):
			data = load("res://content/cars/skoda_ferat.tres") as CarData
	if data:
		_wheel_radius = maxf(data.wheel_radius, 0.15)

	# 1. Colisão sólida para batidas roda-a-roda no multiplayer
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = data.chassis_collision_size if data else Vector3(1.56, 0.72, 4.05)
	cs.shape = box
	cs.position = Vector3(0.0, data.chassis_collision_offset_y if data else 0.62, 0.0)
	add_child(cs)

	# 2. Modelo 3D + Rodas via CarModelLoader
	var visual_chassis := Node3D.new()
	visual_chassis.name = "VisualChassis"
	add_child(visual_chassis)

	var wheel_mesh: Mesh = null
	var wheel_mat: Material = null
	var using_extracted: bool = false
	if data:
		var model_inst := CarModelLoader.instantiate_model(data)
		if model_inst:
			visual_chassis.add_child(model_inst)
			var vis_info := CarModelLoader.apply_car_visuals(model_inst, data, base_toon_material, paint_color, true)
			wheel_mesh = data.wheel_mesh_override
			wheel_mat = vis_info["wheel_material"]
			if wheel_mesh == null and vis_info["extracted_wheel_mesh"] != null:
				wheel_mesh = vis_info["extracted_wheel_mesh"]
				using_extracted = true
			elif wheel_mesh == null and data.use_procedural_wheel_fallback:
				wheel_mesh = CarModelLoader.create_procedural_wheel_mesh(data.wheel_radius, 0.24)
				wheel_mat = CarModelLoader.create_default_wheel_material(base_toon_material)

	var wheels_root := Node3D.new()
	wheels_root.name = "Wheels"
	add_child(wheels_root)

	var wx: float = data.wheel_track_x if data else 0.655
	var wy: float = (data.wheel_mount_y - data.suspension_rest_dist * 0.72) if data else 0.30
	var wfz: float = data.wheel_front_z if data else -1.25
	var wrz: float = data.wheel_rear_z if data else 1.25
	var wheel_positions: Array[Vector3] = [
		Vector3(-wx, wy, wfz),
		Vector3(wx, wy, wfz),
		Vector3(-wx, wy, wrz),
		Vector3(wx, wy, wrz)
	]
	var is_left: Array[bool] = [true, false, true, false]
	_wheel_visuals.clear()
	_wheel_spin_pivots.clear()

	for i in range(4):
		var w_vis := Node3D.new()
		w_vis.position = wheel_positions[i]
		wheels_root.add_child(w_vis)
		var spin_piv := Node3D.new()
		w_vis.add_child(spin_piv)
		if wheel_mesh:
			var mi := MeshInstance3D.new()
			mi.mesh = wheel_mesh
			if wheel_mat:
				mi.material_override = wheel_mat
			var wscale: float = data.wheel_visual_scale if data else 1.0
			if using_extracted and data:
				wscale *= data.model_scale
			mi.scale = Vector3.ONE * wscale
			if is_left[i] and (data == null or data.flip_left_wheels):
				mi.rotation = Vector3(0.0, PI, 0.0)
			spin_piv.add_child(mi)
		_wheel_visuals.append(w_vis)
		_wheel_spin_pivots.append(spin_piv)

	# 3. Fumaça de drift leve
	_smoke_rl = _make_smoke_emitter(Vector3(-wx, 0.14, wrz + 0.1))
	_smoke_rr = _make_smoke_emitter(Vector3(wx, 0.14, wrz + 0.1))

	# 4. Tag 3D Forza acima do carro (destacada em ciano/ouro para jogadores humanos!)
	_name_label = Label3D.new()
	_name_label.name = "LanPlayerTag"
	_name_label.text = driver_name
	_name_label.position = Vector3(0.0, 2.32, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.pixel_size = 0.0068
	_name_label.font_size = 42
	_name_label.outline_size = 11
	_name_label.outline_modulate = Color(0.02, 0.03, 0.06, 0.95)
	_name_label.modulate = Color(0.0, 0.94, 1.0, 0.96) if net_id > 0 else Color(0.90, 0.93, 0.98, 0.85)
	var f := UIThemeHelper.font_display()
	if f:
		_name_label.font = f
	add_child(_name_label)

	# 5. Áudio espacial 3D do motor
	_create_spatial_engine_audio()

func _make_smoke_emitter(local_pos: Vector3) -> CPUParticles3D:
	var sp := CPUParticles3D.new()
	sp.position = local_pos
	sp.emitting = false
	sp.amount = 10
	sp.lifetime = 0.75
	sp.local_coords = false
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.16
	sp.direction = Vector3(0.0, 0.4, 1.0)
	sp.spread = 28.0
	sp.gravity = Vector3(0.0, 0.8, 0.0)
	sp.initial_velocity_min = 1.0
	sp.initial_velocity_max = 2.4
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := SphereMesh.new()
	sm.radius = 0.24; sm.height = 0.48; sm.radial_segments = 6; sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.88, 0.90, 0.94, 0.48)
	sm.material = mat
	sp.mesh = sm
	add_child(sp)
	return sp

func _create_spatial_engine_audio() -> void:
	var reg := get_node_or_null("/root/GameRegistry")
	if reg and "graphics_quality" in reg and int(reg.graphics_quality) == 0:
		return # Modo Celeron: economiza CPU de áudio 3D com até 11 carros remotos!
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
	_engine_audio.stream = wav
	_engine_audio.bus = "Engine" if AudioServer.get_bus_index("Engine") != -1 else "Master"
	_engine_audio.unit_size = 6.0
	_engine_audio.max_distance = 46.0
	_engine_audio.volume_db = -13.0
	_engine_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_engine_audio)
	_engine_audio.play()

func apply_network_state(state: Dictionary) -> void:
	_target_pos = state.get("pos", _target_pos)
	_target_rot = (state.get("rot", _target_rot) as Quaternion).normalized()
	_target_vel = state.get("vel", Vector3.ZERO)
	_target_steer = float(state.get("steer", 0.0))
	_target_rpm = float(state.get("rpm", 1100.0))
	speed_kmh = float(state.get("speed_kmh", 0.0))
	drift_angle_deg = float(state.get("drift_deg", 0.0))
	is_drifting = bool(state.get("is_drifting", false))
	_last_snapshot_age = 0.0

	if not _has_snapshot:
		_has_snapshot = true
		global_transform = Transform3D(Basis(_target_rot), _target_pos)

func update_badge_position(pos_rank: int) -> void:
	if pos_rank == _last_badge_rank:
		return
	_last_badge_rank = pos_rank
	if _name_label and is_instance_valid(_name_label):
		var prefix := "★ " if net_id > 0 else ""
		_name_label.text = "P%d  •  %s%s" % [pos_rank, prefix, driver_name]
		if pos_rank == 1:
			_name_label.modulate = Color(1.0, 0.84, 0.22, 0.98)
		elif net_id > 0:
			_name_label.modulate = Color(0.0, 0.94, 1.0, 0.96)
		else:
			_name_label.modulate = Color(0.84, 0.88, 0.95, 0.86)

func _physics_process(delta: float) -> void:
	if not _has_snapshot:
		return

	_last_snapshot_age = minf(_last_snapshot_age + delta, 0.22)
	var predicted_pos: Vector3 = _target_pos + _target_vel * _last_snapshot_age
	var dist_err: float = global_position.distance_to(predicted_pos)

	if dist_err > 14.0:
		# Teleporte imediato (ex: jogador remoto apertou R / reset)
		global_transform = Transform3D(Basis(_target_rot), _target_pos)
	else:
		var t_pos: float = 1.0 - exp(-16.0 * delta)
		var t_rot: float = 1.0 - exp(-14.0 * delta)
		var new_pos: Vector3 = global_position.lerp(predicted_pos, t_pos)
		var cur_q: Quaternion = global_transform.basis.orthonormalized().get_rotation_quaternion()
		var new_q: Quaternion = cur_q.slerp(_target_rot, t_rot)
		global_transform = Transform3D(Basis(new_q), new_pos)

	# Anima rodas (giro + esterço)
	var mps: float = speed_kmh / 3.6
	_spin_angle = fmod(_spin_angle - (mps / maxf(_wheel_radius, 0.15)) * delta, TAU)
	for i in range(_wheel_visuals.size()):
		if i < 2:
			_wheel_visuals[i].rotation.y = lerpf(_wheel_visuals[i].rotation.y, _target_steer, clampf(delta * 14.0, 0.0, 1.0))
		_wheel_spin_pivots[i].rotation.x = _spin_angle

	# Fumaça de drift
	var emit: bool = is_drifting and speed_kmh > 12.0
	if _smoke_rl:
		_smoke_rl.emitting = emit
	if _smoke_rr:
		_smoke_rr.emitting = emit

	# Áudio espacial do motor
	current_rpm = lerpf(current_rpm, _target_rpm, clampf(delta * 12.0, 0.0, 1.0))
	if _engine_audio and is_instance_valid(_engine_audio):
		var rpm_norm: float = clampf((current_rpm - 1100.0) / 7400.0, 0.0, 1.0)
		_engine_audio.pitch_scale = lerpf(0.62, 1.60, rpm_norm)
		if not _engine_audio.playing:
			_engine_audio.play()
