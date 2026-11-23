@tool
extends Control

@export var stripe_width: float = 18.0
@export var stripe_gap: float = 14.0
@export var stripe_color_1: Color = Color(0.06, 0.07, 0.09, 1.0)
@export var stripe_color_2: Color = Color(0.83, 1.0, 0.0, 0.9) # Acid Neon Yellow/Lime
@export var angle_degrees: float = 45.0
@export var scroll_speed: float = 20.0
@export var auto_scroll: bool = true

var offset: float = 0.0

func _process(delta: float) -> void:
	if auto_scroll:
		offset = fmod(offset + scroll_speed * delta, stripe_width + stripe_gap)
		queue_redraw()

func _draw() -> void:
	var total_w = size.x
	var h = size.y
	var step = stripe_width + stripe_gap
	var rad = deg_to_rad(angle_degrees)
	var x_slant = h * tan(rad)
	
	# Background
	draw_rect(Rect2(Vector2.ZERO, size), stripe_color_1)
	
	# Diagonal stripes
	var start_x = -abs(x_slant) - step + offset
	var end_x = total_w + abs(x_slant) + step
	
	var current_x = start_x
	while current_x < end_x:
		var p1 = Vector2(current_x, 0.0)
		var p2 = Vector2(current_x + stripe_width, 0.0)
		var p3 = Vector2(current_x + stripe_width + x_slant, h)
		var p4 = Vector2(current_x + x_slant, h)
		
		var points = PackedVector2Array([p1, p2, p3, p4])
		draw_colored_polygon(points, stripe_color_2)
		current_x += step
