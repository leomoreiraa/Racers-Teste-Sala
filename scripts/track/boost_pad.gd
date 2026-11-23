class_name BoostPad
extends Area3D

## Placa de Nitro / Boost arrastável para qualquer pista!

@export_range(1.1, 3.0, 0.05) var boost_multiplier: float = 1.75
@export_range(0.3, 4.0, 0.1) var boost_duration: float = 1.35
@export var cooldown_seconds: float = 1.0

var _cooldown: float = 0.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta

func _on_body_entered(body: Node3D) -> void:
	if _cooldown > 0.0:
		return
	if body and body.has_method("apply_boost"):
		body.apply_boost(boost_multiplier, boost_duration)
		_cooldown = cooldown_seconds
