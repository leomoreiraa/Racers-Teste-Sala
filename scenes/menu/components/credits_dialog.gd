@tool
extends PanelContainer

signal closed

@onready var btn_close: Button = $VBox/BottomRow/BtnClose

var sound_manager: Node = null

func _ready() -> void:
	_setup_styling()
	if btn_close:
		btn_close.pressed.connect(_on_close_pressed)

func set_sound_manager(sm: Node) -> void:
	sound_manager = sm

func _setup_styling() -> void:
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.98)
	style.border_color = Color(1.0, 0.25, 0.35, 0.85) # Crimson alert border
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 3
	add_theme_stylebox_override("panel", style)

func _on_close_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_back"):
		sound_manager.play_back()
	visible = false
	closed.emit()
