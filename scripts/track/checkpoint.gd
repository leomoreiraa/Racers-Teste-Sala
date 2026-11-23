class_name TrackCheckpoint
extends Area3D

## Checkpoint numerado para validar voltas e salvar ponto de respawn (tecla R).

signal checkpoint_passed(checkpoint: TrackCheckpoint, car: Node3D)

@export var checkpoint_index: int = 1
@export var active_color: Color = Color(0.0, 0.94, 1.0, 0.45)
@export var passed_color: Color = Color(0.22, 0.98, 0.28, 0.35)

@onready var gate_mesh: MeshInstance3D = get_node_or_null("GateVisual")

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	set_visual_passed(false)

func _on_body_entered(body: Node3D) -> void:
	if body is RigidBody3D and body.has_method("reset_car"):
		checkpoint_passed.emit(self, body)

func set_visual_passed(passed: bool) -> void:
	if gate_mesh and gate_mesh.material_override is StandardMaterial3D:
		var mat := (gate_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		var col := passed_color if passed else active_color
		mat.albedo_color = col
		mat.emission = Color(col.r, col.g, col.b)
		gate_mesh.material_override = mat

func get_respawn_transform() -> Transform3D:
	var t := global_transform
	t.origin += Vector3.UP * 0.4
	return t
