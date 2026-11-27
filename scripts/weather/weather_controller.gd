class_name WeatherController
extends Node3D

## Sistema Dinâmico e Ultra-Leve de Céu Realista + Clima (Sol, Nublado, Chuva, Tempestade).
## Otimizado para rodar liso em qualquer PC (1 único emissor de partículas leve seguindo o carro).

enum WeatherType {
	ENSOLARADO,
	NUBLADO,
	CHUVA,
	TEMPESTADE
}

signal weather_changed(new_weather: WeatherType, weather_name: String)

@export var current_weather: WeatherType = WeatherType.ENSOLARADO:
	set(v):
		current_weather = v
		if is_inside_tree():
			_apply_weather()

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _car: Node3D = null
var _camera: Camera3D = null
var _track_spline: TrackSpline = null
var _sky_mat: ProceduralSkyMaterial = null

var _rain_particles: CPUParticles3D = null
var _rain_splashes: CPUParticles3D = null
var _water_spray_rl: CPUParticles3D = null
var _water_spray_rr: CPUParticles3D = null
var _rain_audio: AudioStreamPlayer = null
var _thunder_audio: AudioStreamPlayer = null
var _lightning_timer: float = 4.0
var _lightning_flash: float = 0.0
var _base_sun_energy: float = 1.35

func _get_quality() -> int:
	var reg := get_node_or_null("/root/GameRegistry")
	if reg and "graphics_quality" in reg:
		return int(reg.graphics_quality)
	return 0

func setup(world_env: WorldEnvironment, sun_light: DirectionalLight3D, car: Node3D, track_spline: TrackSpline = null, cam: Camera3D = null) -> void:
	_world_env = world_env
	_sun_light = sun_light
	_car = car
	_track_spline = track_spline
	_camera = cam
	_ensure_realistic_sky()
	_create_rain_particles()
	_create_water_spray_particles()
	_create_weather_audio()
	_apply_weather()
	var reg := get_node_or_null("/root/GameRegistry")
	if reg and reg.has_signal("graphics_quality_changed") and not reg.graphics_quality_changed.is_connected(_on_quality_changed):
		reg.graphics_quality_changed.connect(_on_quality_changed)

func _on_quality_changed(_q: int) -> void:
	_apply_weather()

func _create_weather_audio() -> void:
	var amb_bus := "Ambience" if AudioServer.get_bus_index("Ambience") != -1 else "Master"
	if not _rain_audio:
		_rain_audio = AudioStreamPlayer.new()
		_rain_audio.bus = amb_bus
		var rain_path := "res://assets/audio/processed/rain_loop.wav"
		if ResourceLoader.exists(rain_path):
			var wav := (load(rain_path) as AudioStreamWAV).duplicate() as AudioStreamWAV
			if wav:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				wav.loop_end = int(wav.data.size() / 2) - 1
				_rain_audio.stream = wav
		_rain_audio.volume_db = -80.0
		add_child(_rain_audio)
		if _rain_audio.stream:
			_rain_audio.play()
			
	if not _thunder_audio:
		_thunder_audio = AudioStreamPlayer.new()
		_thunder_audio.bus = amb_bus
		var th_path := "res://assets/audio/processed/thunder.wav"
		if ResourceLoader.exists(th_path):
			_thunder_audio.stream = load(th_path) as AudioStream
		_thunder_audio.volume_db = -6.0
		add_child(_thunder_audio)

func cycle_weather() -> void:
	var next_idx: int = (int(current_weather) + 1) % 4
	current_weather = next_idx as WeatherType

func get_weather_label() -> String:
	match current_weather:
		WeatherType.ENSOLARADO: return "ENSOLARADO"
		WeatherType.NUBLADO: return "NUBLADO"
		WeatherType.CHUVA: return "CHUVA"
		WeatherType.TEMPESTADE: return "TEMPESTADE"
	return "ENSOLARADO"

func _ensure_realistic_sky() -> void:
	if not _world_env:
		return
	if not _world_env.environment:
		_world_env.environment = Environment.new()
	var env: Environment = _world_env.environment
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ssao_enabled = false
	env.glow_enabled = false
	env.fog_enabled = true
	
	# Substitui o céu estilizado rosa antigo por ProceduralSkyMaterial realista!
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sun_angle_max = 14.0
	_sky_mat.sun_curve = 0.08
	sky.sky_material = _sky_mat
	env.sky = sky

func _create_rain_particles() -> void:
	if _rain_particles and is_instance_valid(_rain_particles):
		return
	_rain_particles = CPUParticles3D.new()
	_rain_particles.name = "RainParticles"
	_rain_particles.emitting = false
	_rain_particles.amount = 320
	_rain_particles.lifetime = 0.55
	_rain_particles.preprocess = 0.35
	_rain_particles.local_coords = false
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(11.0, 4.0, 12.0)
	_rain_particles.direction = Vector3(-0.08, -1.0, 0.0)
	_rain_particles.spread = 3.0
	_rain_particles.gravity = Vector3(0.0, -38.0, 0.0)
	_rain_particles.initial_velocity_min = 24.0
	_rain_particles.initial_velocity_max = 32.0
	_rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	
	# Gotas estilizadas bem visíveis na frente da câmera (render_priority = 12 para ficar acima do shader cartoon!)
	var drop := BoxMesh.new()
	drop.size = Vector3(0.036, 1.25, 0.036)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.84, 0.94, 1.0, 0.72)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.no_depth_test = false
	dmat.render_priority = 12
	drop.material = dmat
	_rain_particles.mesh = drop
	add_child(_rain_particles)
	
	# Respingos de gotas batendo no asfalto molhado ao redor do carro
	_rain_splashes = CPUParticles3D.new()
	_rain_splashes.name = "RainSplashes"
	_rain_splashes.emitting = false
	_rain_splashes.amount = 55
	_rain_splashes.lifetime = 0.24
	_rain_splashes.local_coords = false
	_rain_splashes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_splashes.emission_box_extents = Vector3(7.0, 0.08, 9.0)
	_rain_splashes.direction = Vector3(0.0, 1.0, 0.0)
	_rain_splashes.spread = 55.0
	_rain_splashes.gravity = Vector3(0.0, -14.0, 0.0)
	_rain_splashes.initial_velocity_min = 1.4
	_rain_splashes.initial_velocity_max = 2.8
	_rain_splashes.scale_amount_min = 0.6
	_rain_splashes.scale_amount_max = 1.3
	_rain_splashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	
	var sp_mesh := SphereMesh.new()
	sp_mesh.radius = 0.055
	sp_mesh.height = 0.11
	sp_mesh.radial_segments = 6
	sp_mesh.rings = 3
	var sp_mat := StandardMaterial3D.new()
	sp_mat.albedo_color = Color(0.85, 0.95, 1.0, 0.65)
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.render_priority = 10
	sp_mesh.material = sp_mat
	_rain_splashes.mesh = sp_mesh
	add_child(_rain_splashes)

func _create_water_spray_particles() -> void:
	if _water_spray_rl and is_instance_valid(_water_spray_rl):
		return
	var spray_mesh := SphereMesh.new()
	spray_mesh.radius = 0.22
	spray_mesh.height = 0.44
	spray_mesh.radial_segments = 7
	spray_mesh.rings = 4
	
	var spray_mat := StandardMaterial3D.new()
	spray_mat.albedo_color = Color(0.84, 0.93, 1.0, 0.48)
	spray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spray_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spray_mat.vertex_color_use_as_albedo = true
	spray_mat.render_priority = 11
	spray_mesh.material = spray_mat
	
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.45))
	scale_curve.add_point(Vector2(0.45, 1.35))
	scale_curve.add_point(Vector2(1.0, 2.2))
	
	var col_grad := Gradient.new()
	col_grad.set_color(0, Color(0.92, 0.97, 1.0, 0.72))
	col_grad.set_color(1, Color(0.72, 0.84, 0.96, 0.0))
	
	for side_idx in range(2):
		var sp := CPUParticles3D.new()
		sp.name = "WaterSprayRL" if side_idx == 0 else "WaterSprayRR"
		sp.emitting = false
		sp.amount = 42
		sp.lifetime = 0.48
		sp.local_coords = false
		sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		sp.emission_sphere_radius = 0.16
		sp.direction = Vector3(0.0, 0.55, 1.0)
		sp.spread = 28.0
		sp.gravity = Vector3(0.0, -5.5, 0.0)
		sp.initial_velocity_min = 3.2
		sp.initial_velocity_max = 6.8
		sp.damping_min = 2.0
		sp.damping_max = 3.5
		sp.scale_amount_curve = scale_curve
		sp.color_ramp = col_grad
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.mesh = spray_mesh
		add_child(sp)
		if side_idx == 0:
			_water_spray_rl = sp
		else:
			_water_spray_rr = sp

func _apply_weather() -> void:
	var env: Environment = _world_env.environment if _world_env else null
	var wet_roughness: float = 0.88
	var grip_mult: float = 1.0
	
	match current_weather:
		WeatherType.ENSOLARADO:
			_base_sun_energy = 1.45
			if _sky_mat:
				_sky_mat.sky_top_color = Color(0.18, 0.42, 0.82)
				_sky_mat.sky_horizon_color = Color(0.68, 0.80, 0.92)
				_sky_mat.ground_bottom_color = Color(0.16, 0.20, 0.14)
				_sky_mat.ground_horizon_color = Color(0.56, 0.65, 0.70)
			if env:
				env.fog_light_color = Color(0.70, 0.80, 0.90)
				env.fog_density = 0.0008
				env.ambient_light_energy = 1.05
			if _rain_particles:
				_rain_particles.emitting = false
			if _rain_splashes:
				_rain_splashes.emitting = false
			if _water_spray_rl: _water_spray_rl.emitting = false
			if _water_spray_rr: _water_spray_rr.emitting = false
			wet_roughness = 0.88
			grip_mult = 1.0
			
		WeatherType.NUBLADO:
			_base_sun_energy = 0.72
			if _sky_mat:
				_sky_mat.sky_top_color = Color(0.36, 0.42, 0.48)
				_sky_mat.sky_horizon_color = Color(0.62, 0.67, 0.72)
				_sky_mat.ground_bottom_color = Color(0.18, 0.20, 0.18)
				_sky_mat.ground_horizon_color = Color(0.50, 0.54, 0.58)
			if env:
				env.fog_light_color = Color(0.60, 0.65, 0.70)
				env.fog_density = 0.0022
				env.ambient_light_energy = 0.90
			if _rain_particles:
				_rain_particles.emitting = false
			if _rain_splashes:
				_rain_splashes.emitting = false
			if _water_spray_rl: _water_spray_rl.emitting = false
			if _water_spray_rr: _water_spray_rr.emitting = false
			wet_roughness = 0.82
			grip_mult = 0.96
			
		WeatherType.CHUVA:
			var q_c := _get_quality()
			_base_sun_energy = 0.42
			if _sky_mat:
				_sky_mat.sky_top_color = Color(0.20, 0.26, 0.34)
				_sky_mat.sky_horizon_color = Color(0.42, 0.48, 0.55)
				_sky_mat.ground_bottom_color = Color(0.12, 0.15, 0.14)
				_sky_mat.ground_horizon_color = Color(0.34, 0.39, 0.44)
			if env:
				env.fog_light_color = Color(0.44, 0.50, 0.58)
				env.fog_density = 0.0042
				env.ambient_light_energy = 0.72
			if _rain_particles:
				_rain_particles.amount = 65 if q_c == 0 else (140 if q_c == 1 else 260)
				_rain_particles.direction = Vector3(-0.10, -1.0, 0.0)
				_rain_particles.emitting = true
			if _rain_splashes:
				_rain_splashes.amount = 24 if q_c == 1 else 45
				_rain_splashes.emitting = q_c >= 1
			wet_roughness = 0.24
			grip_mult = 0.78
			
		WeatherType.TEMPESTADE:
			var q_t := _get_quality()
			_base_sun_energy = 0.22
			if _sky_mat:
				_sky_mat.sky_top_color = Color(0.08, 0.11, 0.17)
				_sky_mat.sky_horizon_color = Color(0.22, 0.26, 0.34)
				_sky_mat.ground_bottom_color = Color(0.07, 0.09, 0.10)
				_sky_mat.ground_horizon_color = Color(0.18, 0.22, 0.28)
			if env:
				env.fog_light_color = Color(0.24, 0.29, 0.36)
				env.fog_density = 0.0062
				env.ambient_light_energy = 0.52
			if _rain_particles:
				_rain_particles.amount = 95 if q_t == 0 else (200 if q_t == 1 else 420)
				_rain_particles.direction = Vector3(-0.24, -1.0, 0.08)
				_rain_particles.emitting = true
			if _rain_splashes:
				_rain_splashes.amount = 36 if q_t == 1 else 80
				_rain_splashes.emitting = q_t >= 1
			wet_roughness = 0.14
			grip_mult = 0.68
			
	if _sun_light:
		_sun_light.light_energy = _base_sun_energy
		
	# Volume da chuva ambiente sem emenda
	if _rain_audio:
		if current_weather == WeatherType.CHUVA:
			_rain_audio.volume_db = -14.0
		elif current_weather == WeatherType.TEMPESTADE:
			_rain_audio.volume_db = -9.0
		else:
			_rain_audio.volume_db = -80.0
			
	# Aplica brilho e escurecimento real de piso molhado no asfalto do TrackSpline (Standard OU Toon Shader!)
	if _track_spline:
		var road_mi := _track_spline.get_node_or_null("_GeneratedTrack/RoadMesh") as MeshInstance3D
		if road_mi and road_mi.material_override is StandardMaterial3D:
			var rmat := road_mi.material_override as StandardMaterial3D
			rmat.roughness = wet_roughness
			if current_weather == WeatherType.TEMPESTADE:
				rmat.albedo_color = Color(0.36, 0.39, 0.45, 1.0)
				rmat.metallic = 0.36
			elif current_weather == WeatherType.CHUVA:
				rmat.albedo_color = Color(0.48, 0.51, 0.56, 1.0)
				rmat.metallic = 0.25
			else:
				rmat.albedo_color = Color(0.82, 0.84, 0.86, 1.0)
				rmat.metallic = 0.0
		elif road_mi and road_mi.material_override is ShaderMaterial:
			var smat := road_mi.material_override as ShaderMaterial
			if current_weather == WeatherType.TEMPESTADE:
				smat.set_shader_parameter("albedo_color", Color(0.36, 0.40, 0.48, 1.0))
				smat.set_shader_parameter("specular", 0.95)
				smat.set_shader_parameter("use_rim", true)
				smat.set_shader_parameter("rim_blend", 0.48)
			elif current_weather == WeatherType.CHUVA:
				smat.set_shader_parameter("albedo_color", Color(0.48, 0.52, 0.58, 1.0))
				smat.set_shader_parameter("specular", 0.78)
				smat.set_shader_parameter("use_rim", true)
				smat.set_shader_parameter("rim_blend", 0.32)
			else:
				smat.set_shader_parameter("albedo_color", Color(0.82, 0.84, 0.86, 1.0))
				smat.set_shader_parameter("specular", 0.12)
				smat.set_shader_parameter("use_rim", false)
				smat.set_shader_parameter("rim_blend", 0.10)
			
	# Aplica aderência de pista molhada na física do carro!
	if _car and "weather_grip_multiplier" in _car:
		_car.weather_grip_multiplier = grip_mult
		
	weather_changed.emit(current_weather, get_weather_label())

func _process(delta: float) -> void:
	var is_raining: bool = (current_weather == WeatherType.CHUVA or current_weather == WeatherType.TEMPESTADE)
	# Mantém a cortina de chuva sempre visível ao redor da câmera / carro
	if _rain_particles and _rain_particles.emitting:
		if _camera and is_instance_valid(_camera):
			var fwd: Vector3 = -_camera.global_transform.basis.z
			_rain_particles.global_position = _camera.global_position + fwd * 8.0 + Vector3(0.0, 7.0, 0.0)
		elif _car and is_instance_valid(_car):
			var fwd: Vector3 = -_car.global_transform.basis.z
			_rain_particles.global_position = _car.global_position + fwd * 7.0 + Vector3(0.0, 9.0, 0.0)
			
	if _rain_splashes and _rain_splashes.emitting and _car and is_instance_valid(_car):
		var fwd_c: Vector3 = -_car.global_transform.basis.z
		_rain_splashes.global_position = _car.global_position + fwd_c * 4.5 + Vector3(0.0, 0.06, 0.0)
			
	# Spray de água dedicado nas rodas traseiras quando chove e o carro se move!
	if is_raining and _car and is_instance_valid(_car):
		var spd: float = float(_car.speed_kmh) if ("speed_kmh" in _car) else 0.0
		var active_spray: bool = spd > 12.0
		var back_dir: Vector3 = (_car.global_transform.basis.z + Vector3(0.0, 0.42, 0.0)).normalized()
		var speed_scale: float = clampf(spd / 90.0, 0.35, 1.8)
		if _water_spray_rl:
			var grounded_rl: bool = active_spray and ("rear_wheels_grounded" in _car) and _car.rear_wheels_grounded[0]
			_water_spray_rl.emitting = grounded_rl
			if grounded_rl:
				_water_spray_rl.global_position = _car.rear_contact_points[0] + Vector3(0.0, 0.14, 0.0)
				_water_spray_rl.direction = back_dir
				_water_spray_rl.initial_velocity_min = 3.0 * speed_scale
				_water_spray_rl.initial_velocity_max = 6.5 * speed_scale
		if _water_spray_rr:
			var grounded_rr: bool = active_spray and ("rear_wheels_grounded" in _car) and _car.rear_wheels_grounded[1]
			_water_spray_rr.emitting = grounded_rr
			if grounded_rr:
				_water_spray_rr.global_position = _car.rear_contact_points[1] + Vector3(0.0, 0.14, 0.0)
				_water_spray_rr.direction = back_dir
				_water_spray_rr.initial_velocity_min = 3.0 * speed_scale
				_water_spray_rr.initial_velocity_max = 6.5 * speed_scale
	else:
		if _water_spray_rl: _water_spray_rl.emitting = false
		if _water_spray_rr: _water_spray_rr.emitting = false
		
	# Relâmpagos realistas na tempestade
	if current_weather == WeatherType.TEMPESTADE:
		_lightning_timer -= delta
		if _lightning_timer <= 0.0:
			_lightning_timer = randf_range(4.5, 11.0)
			_lightning_flash = 1.0
			if _thunder_audio and _thunder_audio.stream:
				_thunder_audio.pitch_scale = randf_range(0.85, 1.15)
				_thunder_audio.play()
		if _lightning_flash > 0.0:
			_lightning_flash = move_toward(_lightning_flash, 0.0, delta * 5.5)
			if _sun_light:
				_sun_light.light_energy = _base_sun_energy + _lightning_flash * 3.8
			if _world_env and _world_env.environment:
				_world_env.environment.ambient_light_energy = 0.52 + _lightning_flash * 1.6
