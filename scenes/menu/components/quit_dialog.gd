@tool
extends PanelContainer

signal closed

@onready var btn_confirm: Button = $VBox/BottomRow/BtnConfirm
@onready var btn_cancel: Button = $VBox/BottomRow/BtnCancel

var sound_manager: Node = null

func _ready() -> void:
	_setup_styling()
	if btn_confirm:
		btn_confirm.pressed.connect(_on_confirm_pressed)
	if btn_cancel:
		btn_cancel.pressed.connect(_on_cancel_pressed)

func set_sound_manager(sm: Node) -> void:
	sound_manager = sm

func _setup_styling() -> void:
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.98)
	style.border_color = Color(1.0, 0.2, 0.2, 0.9) # Red warning
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 3
	add_theme_stylebox_override("panel", style)

func _on_confirm_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_click"):
		sound_manager.play_click()
	get_tree().quit()

func _on_cancel_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_back"):
		sound_manager.play_back()
	visible = false
	closed.emit()
