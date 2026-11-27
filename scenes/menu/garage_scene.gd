extends Node3D

signal car_revved(rpm: float)
signal paint_changed(color: Color)
signal headlights_toggled(enabled: bool)
signal race_launch_started(scene_path: String)
signal race_launch_completed(scene_path: String)

enum CameraMode {
	SHOWROOM,
	INSPECT,
	FRONT,
	REAR,
	WHEEL,
	DRIVE_OUT
}

enum State {
	IDLE,
	INSPECT,
	LAUNCHING
}

@export var auto_rotate: bool = true
@export var auto_rotate_speed: float = 0.1

# Referências de nós
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera_arm: Node3D = $CameraPivot/CameraArm
@onready var camera: Camera3D = $CameraPivot/CameraArm/Camera3D

@onready var car_anchor: Node3D = $CarAnchor
@onready var turntable: Node3D = $Environment/Turntable
@onready var shutter_door: Node3D = $Environment/GarageDoor/ShutterDoor
@onready var door_light: OmniLight3D = $Environment/GarageDoor/WarningLight

# Efeitos do Carro
@onready var exhaust_flash: OmniLight3D = $CarAnchor/ExhaustFlash
@onready var exhaust_flame: MeshInstance3D = $CarAnchor/ExhaustFlame
@onready var head_left: SpotLight3D = $CarAnchor/Headlights/HeadLeft
@onready var head_right: SpotLight3D = $CarAnchor/Headlights/HeadRight
@onready var tail_left: OmniLight3D = $CarAnchor/Taillights/TailLeft
@onready var tail_right: OmniLight3D = $CarAnchor/Taillights/TailRight
@onready var lens_head_l: MeshInstance3D = $CarAnchor/Headlights/LensL
@onready var lens_head_r: MeshInstance3D = $CarAnchor/Headlights/LensR
@onready var lens_tail_l: MeshInstance3D = $CarAnchor/Taillights/LensL
@onready var lens_tail_r: MeshInstance3D = $CarAnchor/Taillights/LensR

# Áudios
@onready var audio_idle: AudioStreamPlayer = $AudioIdle
@onready var audio_sfx: AudioStreamPlayer = $AudioSFX
@onready var audio_skid: AudioStreamPlayer = $AudioSkid
@onready var audio_door: AudioStreamPlayer = $AudioDoor

# Estado
var current_state: State = State.IDLE
var headlights_active: bool = true
var pending_target_scene: String = ""
var launch_timer: float = 0.0
var car_drive_speed: float = 0.0

# Materiais dinâmicos de pintura
var body_paint_materials: Array[ShaderMaterial] = []
var secondary_paint_materials: Array[ShaderMaterial] = []
var std_paint_materials: Array[StandardMaterial3D] = []
var current_paint_color: Color = Color(0.85, 0.08, 0.12, 1.0) # Ferat Blood Crimson default
var current_car_node: Node3D = null
var current_car_data: CarData = null

# Câmera Orbital
var cam_mode: CameraMode = CameraMode.SHOWROOM
var target_pivot: Vector3 = Vector3(0.0, 0.42, 0.0)
var target_yaw: float = -0.45
var target_pitch: float = 0.20
var target_dist: float = 4.4

var current_yaw: float = -0.45
var current_pitch: float = 0.20
var current_dist: float = 4.4
var current_pivot: Vector3 = Vector3(0.0, 0.42, 0.0)

var is_dragging: bool = false
var last_mouse_pos: Vector2 = Vector2.ZERO
var drag_velocity: Vector2 = Vector2.ZERO
var idle_timer: float = 0.0

# Física do Carro na Garagem
var car_torque_roll: float = 0.0
var car_squat_pitch: float = 0.0
var flame_timer: float = 0.0
var turntable_angle: float = 0.0
var wheel_instances: Array[MeshInstance3D] = []
var wheel_spin_angle: float = 0.0

const PAINT_PALETTE: Dictionary = {
	"ferat_blood": Color(0.85, 0.08, 0.12, 1.0),
	"midnight": Color(0.12, 0.13, 0.16, 1.0),
	"neon_cyan": Color(0.0, 0.88, 1.0, 1.0),
	"acid_lime": Color(0.22, 0.95, 0.18, 1.0),
	"ultra_violet": Color(0.68, 0.08, 0.98, 1.0),
	"pearl_white": Color(0.92, 0.93, 0.96, 1.0)
}

func _ready() -> void:
	_setup_audio()
	_setup_garage_cartoon_shader()
	set_headlights(true)
	var registry := get_node_or_null("/root/GameRegistry")
	if registry and registry.selected_car != null:
		current_paint_color = registry.selected_paint_color
		load_car(registry.selected_car)
	else:
		_load_skoda_model()
		set_paint_color(PAINT_PALETTE["ferat_blood"])
	set_camera_mode(CameraMode.SHOWROOM)

func _process(delta: float) -> void:
	match current_state:
		State.IDLE, State.INSPECT:
			_update_camera(delta)
			_update_turntable(delta)
			_update_car_idle_physics(delta)
			_update_exhaust_effects(delta)
		State.LAUNCHING:
			_update_launch_sequence(delta)

func _update_camera(delta: float) -> void:
	if not is_dragging:
		idle_timer += delta
		if auto_rotate and idle_timer > 1.2:
			target_yaw += auto_rotate_speed * delta
			
		target_yaw += drag_velocity.x * delta
		target_pitch += drag_velocity.y * delta
		drag_velocity = drag_velocity.lerp(Vector2.ZERO, delta * 6.0)
	else:
		idle_timer = 0.0
		
	target_pitch = clamp(target_pitch, 0.03, 0.72)
	target_dist = clamp(target_dist, 2.0, 6.8)
	
	current_yaw = lerp_angle(current_yaw, target_yaw, delta * 8.0)
	current_pitch = lerpf(current_pitch, target_pitch, delta * 8.0)
	current_dist = lerpf(current_dist, target_dist, delta * 8.0)
	current_pivot = current_pivot.lerp(target_pivot, delta * 5.0)
	
	camera_pivot.position = current_pivot
	camera_pivot.rotation = Vector3(0.0, current_yaw, 0.0)
	camera_arm.rotation = Vector3(-current_pitch, 0.0, 0.0)
	camera.position = Vector3(0.0, 0.0, current_dist)

func _update_turntable(delta: float) -> void:
	if turntable and auto_rotate and not is_dragging and current_state == State.IDLE:
		turntable_angle += delta * 0.08
		turntable.rotation.y = turntable_angle

func _update_car_idle_physics(delta: float) -> void:
	if car_anchor:
		car_torque_roll = lerpf(car_torque_roll, 0.0, delta * 8.0)
		car_squat_pitch = lerpf(car_squat_pitch, 0.0, delta * 8.0)
		
		car_anchor.rotation.z = car_torque_roll
		car_anchor.rotation.x = car_squat_pitch
		
		var breathe: float = sin(Time.get_ticks_msec() * 0.0022) * 0.002
		car_anchor.position.y = 0.04 + breathe

func _update_exhaust_effects(delta: float) -> void:
	if flame_timer > 0.0:
		flame_timer -= delta
		if flame_timer <= 0.0:
			if exhaust_flash: exhaust_flash.visible = false
			if exhaust_flame: exhaust_flame.visible = false
		else:
			var flicker: float = randf_range(0.8, 1.2)
			if exhaust_flash: exhaust_flash.light_energy = 2.5 * flicker
			if exhaust_flame: exhaust_flame.scale = Vector3(1.0, 1.0, randf_range(0.8, 1.3))

func _update_launch_sequence(delta: float) -> void:
	launch_timer += delta
	
	# Fase 1: Portão abre suavemente
	if shutter_door and shutter_door.position.y < 6.8:
		shutter_door.position.y = lerpf(shutter_door.position.y, 7.0, delta * 3.2)
		if door_light:
			door_light.visible = int(launch_timer * 8.0) % 2 == 0
			
	# Fase 2: Carro arranca para frente
	if launch_timer > 0.4:
		car_drive_speed += delta * 18.0
		car_anchor.position.z -= car_drive_speed * delta
		
		car_squat_pitch = lerpf(car_squat_pitch, 0.045, delta * 6.0)
		car_anchor.rotation.x = car_squat_pitch
		
		wheel_spin_angle += car_drive_speed * delta * 5.0
		for w in wheel_instances:
			if w:
				w.rotation.x = wheel_spin_angle
				
		var cam_target := car_anchor.position + Vector3(0.0, 1.1, 4.2)
		camera_pivot.position = camera_pivot.position.lerp(cam_target, delta * 7.0)
		camera.position = Vector3(0.0, 0.0, 3.8)
		camera_pivot.rotation.y = lerp_angle(camera_pivot.rotation.y, 0.0, delta * 6.0)
		camera_arm.rotation.x = lerpf(camera_arm.rotation.x, -0.12, delta * 6.0)
		
	# Fase 3: Transição para a pista
	if launch_timer >= 2.1:
		current_state = State.IDLE
		race_launch_completed.emit(pending_target_scene)
		get_tree().change_scene_to_file(pending_target_scene)

func handle_orbit_input(event: InputEvent) -> bool:
	if current_state == State.LAUNCHING:
		return false
		
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				is_dragging = true
				last_mouse_pos = mb.position
				drag_velocity = Vector2.ZERO
				_try_pick_car(mb.position)
				return true
			else:
				is_dragging = false
				return true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			target_dist -= 0.35
			return true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			target_dist += 0.35
			return true
	elif event is InputEventMouseMotion and is_dragging:
		var mm := event as InputEventMouseMotion
		var delta_pos: Vector2 = mm.relative
		var rot_sensitivity: float = 0.0055
		target_yaw -= delta_pos.x * rot_sensitivity
		target_pitch -= delta_pos.y * rot_sensitivity
		drag_velocity = Vector2(-delta_pos.x * rot_sensitivity * 15.0, -delta_pos.y * rot_sensitivity * 15.0)
		return true
	elif event is InputEventKey and event.pressed:
		var ke := event as InputEventKey
		if ke.keycode == KEY_SPACE:
			rev_engine()
			return true
		elif ke.keycode == KEY_L:
			toggle_headlights()
			return true
	return false

func _try_pick_car(mouse_pos: Vector2) -> void:
	if not camera:
		return
	var from: Vector3 = camera.project_ray_origin(mouse_pos)
	var dir: Vector3 = camera.project_ray_normal(mouse_pos)
	
	var car_pos: Vector3 = car_anchor.global_position + Vector3(0.0, 0.45, 0.0)
	var to_car: Vector3 = car_pos - from
	var proj: float = to_car.dot(dir)
	if proj > 0.0:
		var closest: Vector3 = from + dir * proj
		var dist_to_center: float = closest.distance_to(car_pos)
		if dist_to_center < 1.8:
			var local_hit: Vector3 = car_anchor.to_local(closest)
			if local_hit.z < -1.0:
				toggle_headlights()
			else:
				rev_engine()

func set_camera_mode(mode: CameraMode) -> void:
	cam_mode = mode
	match mode:
		CameraMode.SHOWROOM:
			target_pivot = Vector3(0.0, 0.42, 0.0)
			target_dist = 4.4
			target_yaw = -0.45
			target_pitch = 0.20
			auto_rotate = true
		CameraMode.INSPECT:
			target_pivot = Vector3(0.0, 0.45, 0.0)
			target_dist = 3.6
			target_yaw = -0.95
			target_pitch = 0.26
			auto_rotate = false
		CameraMode.FRONT:
			target_pivot = Vector3(0.0, 0.38, -0.6)
			target_dist = 2.7
			target_yaw = 0.15
			target_pitch = 0.16
			auto_rotate = false
		CameraMode.REAR:
			target_pivot = Vector3(0.0, 0.42, 0.6)
			target_dist = 2.8
			target_yaw = PI - 0.2
			target_pitch = 0.18
			auto_rotate = false
		CameraMode.WHEEL:
			target_pivot = Vector3(-0.73, 0.32, -1.15)
			target_dist = 1.6
			target_yaw = -1.35
			target_pitch = 0.10
			auto_rotate = false
		CameraMode.DRIVE_OUT:
			target_pivot = car_anchor.position + Vector3(0.0, 1.1, 4.0)
			target_dist = 3.8
			target_yaw = 0.0
			target_pitch = 0.12
			auto_rotate = false

func set_paint_color(color: Color) -> void:
	current_paint_color = color
	for mat in body_paint_materials:
		if mat:
			mat.set_shader_parameter("albedo_color", color)
			
	var sec_color := color.darkened(0.28)
	for mat in secondary_paint_materials:
		if mat:
			mat.set_shader_parameter("albedo_color", sec_color)
			
	for smat in std_paint_materials:
		if smat:
			smat.albedo_color = color
			
	var registry := get_node_or_null("/root/GameRegistry")
	if registry and registry.has_method("set_paint_color"):
		registry.set_paint_color(color)
		
	paint_changed.emit(color)

func load_car(car_data: CarData) -> void:
	if not car_anchor or not car_data:
		return
	current_car_data = car_data
	
	# Remove o carro anterior sem apagar luzes/escapamento que são filhos de CarAnchor
	if current_car_node and is_instance_valid(current_car_node):
		car_anchor.remove_child(current_car_node)
		current_car_node.queue_free()
		current_car_node = null
		
	var model_inst := CarModelLoader.instantiate_model(car_data)
	if not model_inst:
		return
	current_car_node = model_inst
	car_anchor.add_child(model_inst)
	
	var base_toon := _make_toon_material(Color.WHITE, null, null, 0.85)
	var vis := CarModelLoader.apply_car_visuals(model_inst, car_data, base_toon, car_data.default_paint_color, false)
	
	body_paint_materials.clear()
	secondary_paint_materials.clear()
	std_paint_materials.clear()
	wheel_instances.clear()
	
	for m in vis["paint_materials"]:
		body_paint_materials.append(m)
	for m in vis["accent_materials"]:
		secondary_paint_materials.append(m)
	for m in vis["std_paint_materials"]:
		std_paint_materials.append(m)
	for w in vis["wheel_meshes"]:
		wheel_instances.append(w)
		
	current_paint_color = car_data.default_paint_color
	set_paint_color(current_paint_color)

func set_paint_preset(preset_key: String) -> void:
	if PAINT_PALETTE.has(preset_key):
		set_paint_color(PAINT_PALETTE[preset_key])

func toggle_headlights() -> void:
	set_headlights(not headlights_active)

func set_headlights(enabled: bool) -> void:
	headlights_active = enabled
	if head_left: head_left.visible = enabled
	if head_right: head_right.visible = enabled
	if tail_left: tail_left.visible = enabled
	if tail_right: tail_right.visible = enabled
	
	var head_energy: float = 3.5 if enabled else 0.0
	var tail_energy: float = 2.2 if enabled else 0.0
	
	if lens_head_l and lens_head_l.material_override is StandardMaterial3D:
		(lens_head_l.material_override as StandardMaterial3D).emission_energy_multiplier = head_energy
	if lens_head_r and lens_head_r.material_override is StandardMaterial3D:
		(lens_head_r.material_override as StandardMaterial3D).emission_energy_multiplier = head_energy
	if lens_tail_l and lens_tail_l.material_override is StandardMaterial3D:
		(lens_tail_l.material_override as StandardMaterial3D).emission_energy_multiplier = tail_energy
	if lens_tail_r and lens_tail_r.material_override is StandardMaterial3D:
		(lens_tail_r.material_override as StandardMaterial3D).emission_energy_multiplier = tail_energy
		
	headlights_toggled.emit(enabled)

func rev_engine() -> void:
	car_torque_roll = randf_range(0.03, 0.045) * (-1.0 if randf() > 0.5 else 1.0)
	car_squat_pitch = -0.02
	
	flame_timer = 0.16
	if exhaust_flash:
		exhaust_flash.visible = true
		exhaust_flash.light_color = Color(1.0, 0.45, 0.12) if randf() > 0.25 else Color(0.0, 0.88, 1.0)
		exhaust_flash.light_energy = 2.8
	if exhaust_flame:
		exhaust_flame.visible = true
		
	_play_backfire_sfx()
	
	var rev_rpm: float = randf_range(7200.0, 8400.0)
	car_revved.emit(rev_rpm)

func launch_race(target_scene_path: String) -> void:
	if current_state == State.LAUNCHING:
		return
		
	current_state = State.LAUNCHING
	pending_target_scene = target_scene_path
	launch_timer = 0.0
	car_drive_speed = 0.0
	
	set_headlights(true)
	
	if audio_skid:
		audio_skid.play()
	if audio_door:
		audio_door.play()
		
	rev_engine()
	set_camera_mode(CameraMode.DRIVE_OUT)
	race_launch_started.emit(target_scene_path)

func _setup_garage_cartoon_shader() -> void:
	var reg := get_node_or_null("/root/GameRegistry")
	var is_on: bool = reg.cartoon_shader_enabled if reg else true
	var q: int = int(reg.graphics_quality) if (reg and "graphics_quality" in reg) else 0
	call_deferred("_apply_garage_toon_shader", is_on)
	call_deferred("_apply_garage_performance", q)
	if reg and not reg.cartoon_shader_changed.is_connected(_apply_garage_toon_shader):
		reg.cartoon_shader_changed.connect(_apply_garage_toon_shader)
	if reg and reg.has_signal("graphics_quality_changed") and not reg.graphics_quality_changed.is_connected(_on_garage_quality_changed):
		reg.graphics_quality_changed.connect(_on_garage_quality_changed)

func _on_garage_quality_changed(q: int) -> void:
	_apply_garage_performance(q)
	var reg := get_node_or_null("/root/GameRegistry")
	_apply_garage_toon_shader(reg.cartoon_shader_enabled if reg else true)

func _apply_garage_performance(quality: int) -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		we.environment.glow_enabled = (quality >= 2)
	var key_l := get_node_or_null("KeyLight") as DirectionalLight3D
	if key_l:
		key_l.shadow_enabled = (quality >= 1)
	var extra_lights := [
		get_node_or_null("TurntableSpot"),
		get_node_or_null("CarUnderglow"),
		get_node_or_null("Environment/GarageDoor/WarningLight"),
		tail_left,
		tail_right
	]
	for nl in extra_lights:
		if nl is Light3D:
			(nl as Light3D).visible = (quality >= 1)
	if head_left: head_left.visible = headlights_active and (quality >= 1)
	if head_right: head_right.visible = headlights_active and (quality >= 1)
	if tail_left: tail_left.visible = headlights_active and (quality >= 1)
	if tail_right: tail_right.visible = headlights_active and (quality >= 1)
	# Reconstrói materiais do carro na garagem para refletir outlines/normals ao trocar de perfil!
	if current_car_data:
		var saved_paint := current_paint_color
		load_car(current_car_data)
		set_paint_color(saved_paint)

func _apply_garage_toon_shader(enabled: bool) -> void:
	ToonWorldHelper.apply_toon_to_scene(self, enabled)

func _setup_audio() -> void:
	if audio_idle:
		var idle_path: String = "res://assets/audio/idle.wav"
		if ResourceLoader.exists(idle_path):
			audio_idle.stream = load(idle_path)
			audio_idle.volume_db = -14.0
			audio_idle.bus = &"Master"
			audio_idle.play()
			
	if audio_skid:
		var skid_path: String = "res://assets/audio/skid_road.wav"
		if ResourceLoader.exists(skid_path):
			audio_skid.stream = load(skid_path)
			audio_skid.volume_db = -7.0

func _play_backfire_sfx() -> void:
	if audio_sfx:
		var backfire_idx: int = randi_range(1, 3)
		var sfx_path: String = "res://assets/audio/backfire_%d.wav" % backfire_idx
		if ResourceLoader.exists(sfx_path):
			audio_sfx.stream = load(sfx_path)
			audio_sfx.pitch_scale = randf_range(0.95, 1.05)
			audio_sfx.volume_db = -4.0
			audio_sfx.play()

func _load_skoda_model() -> void:
	if not car_anchor:
		return
		
	var skoda_path: String = "res://assets/skoda_ferat/scene.gltf"
	var skoda_inst: Node3D = null
	
	if ResourceLoader.exists(skoda_path):
		var packed = load(skoda_path)
		if packed is PackedScene:
			skoda_inst = packed.instantiate() as Node3D
			
	if not skoda_inst:
		var abs_gltf: String = ProjectSettings.globalize_path(skoda_path)
		if FileAccess.file_exists(abs_gltf):
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if doc.append_from_file(abs_gltf, state) == OK:
				skoda_inst = doc.generate_scene(state) as Node3D
				
	if not skoda_inst:
		return
		
	car_anchor.add_child(skoda_inst)
	skoda_inst.rotation = Vector3(0.0, PI, 0.0)
	skoda_inst.position = Vector3.ZERO
	
	var tex_body_base := _load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_Fer_Body_baseColor.png")
	var tex_body_norm := _load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_Fer_Body_normal.png")
	var tex_int_base := _load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_SS_Interior_baseColor.png")
	var tex_int_norm := _load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_SS_Interior_normal.png")
	var tex_wheel_base := _load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_SS_Wheel_baseColor.png")
	var tex_wheel_norm := _load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_SS_Wheel_normal.png")
	
	var mat_paint_main := _make_toon_material(current_paint_color, null, null, 0.88)
	var mat_paint_accent := _make_toon_material(current_paint_color.darkened(0.28), null, null, 0.82)
	var mat_body := _make_toon_material(Color.WHITE, tex_body_base, tex_body_norm, 0.5)
	var mat_interior := _make_toon_material(Color.WHITE, tex_int_base, tex_int_norm, 0.3)
	var mat_wheel := _make_toon_material(Color.WHITE, tex_wheel_base, tex_wheel_norm, 0.45)
	
	var mat_glass := StandardMaterial3D.new()
	mat_glass.albedo_color = Color(0.05, 0.08, 0.12, 0.42)
	mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_glass.roughness = 0.05
	mat_glass.metallic = 0.92
	mat_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	body_paint_materials.clear()
	secondary_paint_materials.clear()
	body_paint_materials.append(mat_paint_main)
	secondary_paint_materials.append(mat_paint_accent)
	
	var all_meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(skoda_inst, all_meshes)
	
	wheel_instances.clear()
	for mi in all_meshes:
		var n_name: String = String(mi.name)
		if n_name in ["Object_9", "Object_13", "Object_38", "Object_43"]:
			mi.material_override = mat_wheel
			mi.visible = true
			wheel_instances.append(mi)
		elif n_name in ["Object_16", "Object_22", "Object_29", "Object_45"]:
			mi.material_override = mat_paint_main
		elif n_name in ["Object_17", "Object_30", "Object_46"]:
			mi.material_override = mat_paint_accent
		elif n_name in ["Object_18", "Object_19", "Object_31", "Object_47", "Object_48"]:
			mi.material_override = mat_body
		elif n_name in ["Object_25", "Object_52"]:
			mi.material_override = mat_interior
		elif n_name in ["Object_33", "Object_50"]:
			mi.material_override = mat_glass
		else:
			mi.material_override = mat_body

func _collect_mesh_instances(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_mesh_instances(child, out_list)

func _make_toon_material(color: Color, tex: Texture2D, norm: Texture2D, specular_val: float) -> ShaderMaterial:
	var shader = load("res://shaders/toon_car.gdshader")
	if not shader:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("albedo_color", color)
	if tex: mat.set_shader_parameter("albedo_texture", tex)
	if norm:
		mat.set_shader_parameter("normal_texture", norm)
		mat.set_shader_parameter("normal_strength", 0.6)
	mat.set_shader_parameter("use_stepped", true)
	mat.set_shader_parameter("steps", 3.0)
	mat.set_shader_parameter("shadow_tint", Color(0.12, 0.06, 0.22, 1.0))
	mat.set_shader_parameter("shadow_tint_amount", 0.45)
	mat.set_shader_parameter("use_rim", true)
	mat.set_shader_parameter("rim_color", Color(0.0, 0.94, 1.0, 1.0))
	mat.set_shader_parameter("rim_amount", 1.8)
	mat.set_shader_parameter("specular", specular_val)
	mat.set_shader_parameter("use_pattern", false)
	return mat

func _load_texture_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var tex = load(res_path)
		if tex is Texture2D:
			return tex
	var abs_p: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null
