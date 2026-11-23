@tool
extends PanelContainer

signal closed
signal paint_selected(color: Color)
signal camera_mode_requested(mode_name: String)
signal rev_requested

@onready var btn_close: Button = $VBox/BottomRow/BtnClose
@onready var btn_rev: Button = $VBox/BottomRow/BtnRev

# Cores disponíveis
const COLORS: Array[Dictionary] = [
	{"name": "MIDNIGHT", "color": Color(0.12, 0.13, 0.16, 1.0)},
	{"name": "FERAT BLOOD", "color": Color(0.85, 0.08, 0.12, 1.0)},
	{"name": "CYBER CYAN", "color": Color(0.0, 0.88, 1.0, 1.0)},
	{"name": "ACID LIME", "color": Color(0.22, 0.95, 0.18, 1.0)},
	{"name": "ULTRA VIOLET", "color": Color(0.68, 0.08, 0.98, 1.0)},
	{"name": "PEARL WHITE", "color": Color(0.92, 0.93, 0.96, 1.0)}
]

var sound_manager: Node = null

func _ready() -> void:
	_setup_styling()
	if btn_close:
		btn_close.pressed.connect(_on_close_pressed)
	if btn_rev:
		btn_rev.pressed.connect(_on_rev_pressed)
	_setup_color_buttons()
	_setup_camera_buttons()

func set_sound_manager(sm: Node) -> void:
	sound_manager = sm

func _setup_styling() -> void:
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.03, 0.08, 0.94)
	style.border_color = Color(0.0, 0.92, 1.0, 0.95)
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 3
	add_theme_stylebox_override("panel", style)

func _setup_color_buttons() -> void:
	var color_row = get_node_or_null("VBox/Content/VBox/ColorPaletteRow/ColorsHBox")
	if not color_row:
		return
		
	# Limpa botões antigos se houver
	for c in color_row.get_children():
		c.queue_free()
		
	for item in COLORS:
		var btn := Button.new()
		btn.text = item["name"]
		btn.custom_minimum_size = Vector2(75, 30)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		
		var b_style := StyleBoxFlat.new()
		b_style.bg_color = item["color"]
		b_style.border_color = Color(0.9, 0.9, 1.0, 0.7)
		b_style.border_width_left = 1
		b_style.border_width_top = 1
		b_style.border_width_right = 1
		b_style.border_width_bottom = 1
		b_style.corner_radius_top_left = 2
		b_style.corner_radius_bottom_right = 2
		
		btn.add_theme_stylebox_override("normal", b_style)
		btn.add_theme_font_size_override("font_size", 9)
		btn.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		
		var chosen_color: Color = item["color"]
		btn.pressed.connect(func():
			if sound_manager and sound_manager.has_method("play_toggle"):
				sound_manager.play_toggle()
			paint_selected.emit(chosen_color)
		)
		color_row.add_child(btn)

func _setup_camera_buttons() -> void:
	var cam_row = get_node_or_null("VBox/Content/VBox/CameraViewsRow/ViewsHBox")
	if not cam_row:
		return
		
	var views: Array[Dictionary] = [
		{"name": "3/4 INSPECT", "mode": "inspect"},
		{"name": "FRENTE", "mode": "front"},
		{"name": "TRASEIRA", "mode": "rear"},
		{"name": "RODAS", "mode": "wheel"}
	]
	
	for c in cam_row.get_children():
		c.queue_free()
		
	for v in views:
		var btn := Button.new()
		btn.text = v["name"]
		btn.custom_minimum_size = Vector2(80, 28)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 10)
		
		var mode_name: String = v["mode"]
		btn.pressed.connect(func():
			if sound_manager and sound_manager.has_method("play_click"):
				sound_manager.play_click()
			camera_mode_requested.emit(mode_name)
		)
		cam_row.add_child(btn)

func _on_rev_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_rev"):
		sound_manager.play_rev()
	rev_requested.emit()

func _on_close_pressed() -> void:
	if sound_manager and sound_manager.has_method("play_back"):
		sound_manager.play_back()
	visible = false
	closed.emit()
