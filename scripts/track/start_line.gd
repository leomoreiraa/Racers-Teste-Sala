class_name StartLine
extends Area3D

## Linha de Largada / Chegada arrastável para qualquer pista.
## Posicione na pista apontando a seta -Z para a direção da corrida!

signal car_crossed_start_line(car: Node3D)

@export var spawn_car_here_on_start: bool = true
@export var spawn_height_offset: float = 0.38

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if body is RigidBody3D and body.has_method("reset_car"):
		car_crossed_start_line.emit(body)

func get_spawn_transform() -> Transform3D:
	var t := global_transform
	t.origin += Vector3.UP * spawn_height_offset
	return t
