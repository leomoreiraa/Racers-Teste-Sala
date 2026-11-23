@tool
class_name CarData
extends Resource

## Recurso de configuração de carro para o projeto Racers.
## Crie ou duplique este arquivo em res://content/cars/ para adicionar novos carros ao jogo automaticamente!

enum HandlingPreset {
	CUSTOM,
	DRIFT_BALANCED,
	GRIP_RACE,
	MUSCLE_HEAVY,
	SUPERCAR,
	OFFROAD_TRUCK
}

@export_group("Identidade do Carro")
@export var car_id: String = "custom_car"
@export var display_name: String = "NOVO CARRO"
@export var subtitle: String = "CUSTOM DRIFT SPEC"
@export_multiline var description: String = "Carro personalizado criado no Racers Studio."
@export var default_paint_color: Color = Color(0.85, 0.08, 0.12, 1.0)

@export_group("Modelo 3D & Alinhamento")
## Arraste aqui seu arquivo .glb, .gltf, .fbx ou .tscn!
@export var model_scene: PackedScene
## Caminho alternativo caso o modelo seja carregado dinamicamente (ex: res://assets/meu_carro/scene.gltf)
@export_file("*.glb", "*.gltf", "*.fbx", "*.tscn") var model_path: String = ""
## Escala geral do modelo 3D. Use para ajustar carros muito grandes ou pequenos.
@export_range(0.05, 10.0, 0.01) var model_scale: float = 1.0
## Rotação em Y (graus). A frente do carro deve apontar para a seta azul (-Z)! Tente 0, 90, 180 ou -90.
@export_range(-180.0, 180.0, 1.0) var model_rotation_y_deg: float = 180.0
## Ajuste fino da posição do modelo 3D em relação ao chassi.
@export var model_offset: Vector3 = Vector3.ZERO
## Aplica automaticamente o estilo Toon/Cartoon do jogo preservando as texturas originais do modelo.
@export var apply_toon_shader: bool = true
@export var toon_rim_color: Color = Color(0.0, 0.96, 1.0, 1.0)

@export_group("Rodas & Pintura (Detecção Automática)")
## Procura automaticamente nós com nomes de roda (wheel, tire, rim, roda, pneu).
@export var auto_detect_wheels: bool = true
@export var wheel_name_keywords: PackedStringArray = PackedStringArray(["wheel", "tire", "rim", "roda", "pneu"])
## Opcional: nomes exatos dos MeshInstance3D das rodas (deixe vazio para detecção automática).
@export var explicit_wheel_nodes: PackedStringArray = PackedStringArray()
## Palavras-chave para encontrar a lataria que muda de cor na Garagem.
@export var paint_node_keywords: PackedStringArray = PackedStringArray(["body", "paint", "chassis", "lataria", "carroceria", "hull", "frame"])
@export var explicit_paint_nodes: PackedStringArray = PackedStringArray()
@export var explicit_accent_nodes: PackedStringArray = PackedStringArray()
@export var explicit_glass_nodes: PackedStringArray = PackedStringArray()
## Se o modelo 3D não tiver rodas separadas, gera 4 rodas esportivas automaticamente!
@export var use_procedural_wheel_fallback: bool = true
## Opcional: arraste uma malha de roda personalizada.
@export var wheel_mesh_override: Mesh
@export_range(0.2, 3.0, 0.01) var wheel_visual_scale: float = 1.0
@export var flip_left_wheels: bool = true

@export_group("Dimensões & Posição das Rodas")
@export_range(0.15, 0.85, 0.005) var wheel_radius: float = 0.293
@export_range(-2.5, -0.4, 0.01) var wheel_front_z: float = -1.25
@export_range(0.4, 2.5, 0.01) var wheel_rear_z: float = 1.25
@export_range(0.35, 1.4, 0.005) var wheel_track_x: float = 0.655
@export_range(0.15, 1.2, 0.005) var wheel_mount_y: float = 0.566
@export var chassis_collision_size: Vector3 = Vector3(1.56, 0.72, 4.05)
@export var chassis_collision_offset_y: float = 0.62

@export_group("Preset Rápido de Dirigibilidade")
## Escolha um estilo pronto para preencher automaticamente motor, drift e suspensão!
@export var handling_preset: HandlingPreset = HandlingPreset.CUSTOM:
	set(value):
		handling_preset = value
		if value != HandlingPreset.CUSTOM:
			apply_handling_preset(value)

@export_group("Motor & Velocidade")
@export_range(600.0, 3500.0, 10.0) var mass_kg: float = 1200.0
@export_range(80.0, 380.0, 5.0) var top_speed_kmh: float = 210.0
@export_range(4000.0, 28000.0, 100.0) var max_engine_force: float = 11500.0
@export_range(1.0, 2.2, 0.05) var clutch_kick_boost: float = 1.45
@export_range(4000.0, 20000.0, 100.0) var max_brake_force: float = 9500.0
@export_range(2500.0, 14000.0, 100.0) var reverse_force: float = 6500.0

@export_group("Drift, Pneus & Direção")
@export_range(20.0, 60.0, 1.0) var max_steer_angle_deg: float = 42.0
@export_range(3.0, 14.0, 0.1) var steer_speed: float = 7.5
@export_range(0.0, 1.0, 0.02) var caster_self_align: float = 0.68
@export_range(0.6, 2.5, 0.02) var front_tire_grip: float = 1.48
@export_range(0.6, 2.5, 0.02) var rear_tire_grip_base: float = 1.38
@export_range(0.2, 1.5, 0.02) var rear_tire_grip_drifting: float = 0.48
@export_range(500.0, 5000.0, 50.0) var drift_yaw_stability: float = 2200.0

@export_group("Suspensão")
@export_range(0.15, 0.85, 0.01) var suspension_rest_dist: float = 0.35
@export_range(15000.0, 80000.0, 500.0) var spring_stiffness: float = 38000.0
@export_range(1500.0, 10000.0, 100.0) var spring_damper_bump: float = 4200.0
@export_range(1500.0, 10000.0, 100.0) var spring_damper_rebound: float = 3600.0

@export_group("Efeitos Visuais")
@export var smoke_color: Color = Color(0.98, 0.85, 0.96, 1.0)
@export var exhaust_offset: Vector3 = Vector3(0.0, 0.25, 2.0)

## Aplica valores balanceados de acordo com o estilo escolhido pelo aluno.
func apply_handling_preset(preset: HandlingPreset) -> void:
	match preset:
		HandlingPreset.DRIFT_BALANCED:
			mass_kg = 1200.0
			top_speed_kmh = 210.0
			max_engine_force = 11500.0
			clutch_kick_boost = 1.45
			max_brake_force = 9500.0
			max_steer_angle_deg = 44.0
			front_tire_grip = 1.48
			rear_tire_grip_base = 1.35
			rear_tire_grip_drifting = 0.46
			drift_yaw_stability = 2200.0
			suspension_rest_dist = 0.35
			spring_stiffness = 38000.0
		HandlingPreset.GRIP_RACE:
			mass_kg = 1150.0
			top_speed_kmh = 250.0
			max_engine_force = 13500.0
			clutch_kick_boost = 1.25
			max_brake_force = 12500.0
			max_steer_angle_deg = 34.0
			front_tire_grip = 1.85
			rear_tire_grip_base = 1.80
			rear_tire_grip_drifting = 0.92
			drift_yaw_stability = 2800.0
			suspension_rest_dist = 0.28
			spring_stiffness = 46000.0
		HandlingPreset.MUSCLE_HEAVY:
			mass_kg = 1550.0
			top_speed_kmh = 225.0
			max_engine_force = 16500.0
			clutch_kick_boost = 1.55
			max_brake_force = 11000.0
			max_steer_angle_deg = 40.0
			front_tire_grip = 1.45
			rear_tire_grip_base = 1.25
			rear_tire_grip_drifting = 0.42
			drift_yaw_stability = 2500.0
			suspension_rest_dist = 0.38
			spring_stiffness = 44000.0
		HandlingPreset.SUPERCAR:
			mass_kg = 1180.0
			top_speed_kmh = 295.0
			max_engine_force = 17800.0
			clutch_kick_boost = 1.35
			max_brake_force = 14500.0
			max_steer_angle_deg = 36.0
			front_tire_grip = 1.95
			rear_tire_grip_base = 1.75
			rear_tire_grip_drifting = 0.72
			drift_yaw_stability = 2700.0
			suspension_rest_dist = 0.26
			spring_stiffness = 50000.0
		HandlingPreset.OFFROAD_TRUCK:
			mass_kg = 1650.0
			top_speed_kmh = 175.0
			max_engine_force = 15500.0
			clutch_kick_boost = 1.35
			max_brake_force = 10500.0
			max_steer_angle_deg = 42.0
			front_tire_grip = 1.42
			rear_tire_grip_base = 1.32
			rear_tire_grip_drifting = 0.55
			drift_yaw_stability = 2400.0
			suspension_rest_dist = 0.48
			spring_stiffness = 42000.0
	emit_changed()

## Retorna estatísticas normalizadas (0.0 a 1.0) para mostrar barras na Garagem.
func get_stats_normalized() -> Dictionary:
	return {
		"speed": clampf((top_speed_kmh - 100.0) / 220.0, 0.1, 1.0),
		"accel": clampf((max_engine_force / maxf(mass_kg, 500.0)) / 16.0, 0.1, 1.0),
		"drift": clampf(1.0 - ((rear_tire_grip_drifting - 0.3) / 0.9), 0.15, 1.0),
		"handling": clampf((front_tire_grip - 0.8) / 1.3, 0.15, 1.0)
	}
