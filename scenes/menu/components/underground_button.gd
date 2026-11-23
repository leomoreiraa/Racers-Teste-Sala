@tool
extends Control

signal pressed
signal hovered
signal unhovered

@export var number_prefix: String = "// 01":
	set(v):
		number_prefix = v
		queue_redraw()

@export var title_text: String = "INICIAR":
	set(v):
		title_text = v
		queue_redraw()

@export var button_text: String = "":
	get:
		return title_text
	set(v):
		if v != "":
			title_text = v
		queue_redraw()

@export var subtitle_text: String = "MODO CORRIDA":
	set(v):
		subtitle_text = v
		queue_redraw()

@export var sub_text: String = "":
	get:
		return subtitle_text
	set(v):
		if v != "":
			subtitle_text = v
		queue_redraw()

@export var slant_pixels: float = 20.0:
	set(v):
		slant_pixels = v
		queue_redraw()

@export var accent_color: Color = Color(0.0, 0.94, 1.0, 1.0):
	set(v):
		accent_color = v
		queue_redraw()

@export var target_rpm: float = 6500.0

var is_hovered: bool = false
var is_pressed: bool = false
var hover_anim: float = 0.0

var sound_manager: Node = null

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(370, 66)
	
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_on_mouse_entered)
	focus_exited.connect(_on_mouse_exited)

func set_sound_manager(sm: Node) -> void:
	sound_manager = sm

func _process(delta: float) -> void:
	var target: float = 1.0 if (is_hovered or has_focus()) else 0.0
	if not is_equal_approx(hover_anim, target):
		hover_anim = move_toward(hover_anim, target, delta * 9.5)
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			is_pressed = true
			queue_redraw()
		else:
			if is_pressed:
				is_pressed = false
				queue_redraw()
				_trigger_press()
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
			_trigger_press()

func _trigger_press() -> void:
	if sound_manager and sound_manager.has_method("play_click"):
		sound_manager.play_click()
	pressed.emit()

func _on_mouse_entered() -> void:
	is_hovered = true
	if sound_manager and sound_manager.has_method("play_hover"):
		sound_manager.play_hover()
	hovered.emit()

func _on_mouse_exited() -> void:
	is_hovered = false
	is_pressed = false
	unhovered.emit()

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var s: float = slant_pixels
	var shift_x: float = hover_anim * 12.0
	
	var p0 := Vector2(s + shift_x, 0.0)
	var p1 := Vector2(w + shift_x, 0.0)
	var p2 := Vector2(w - s + shift_x, h)
	var p3 := Vector2(shift_x, h)
	var poly := PackedVector2Array([p0, p1, p2, p3])
	
	# Sombra deslocada estilo Comic / Underground
	var sh_off := Vector2(5.0, 5.0)
	var sh_poly := PackedVector2Array([p0 + sh_off, p1 + sh_off, p2 + sh_off, p3 + sh_off])
	draw_colored_polygon(sh_poly, Color(0.02, 0.01, 0.05, 0.78))
	
	# Cores Vaporwave / Street Tuner
	var col_bg_normal := Color(0.06, 0.04, 0.12, 0.90)
	var col_bg_hover := Color(0.14, 0.06, 0.28, 0.96)
	var cur_bg: Color = col_bg_normal.lerp(col_bg_hover, hover_anim)
	if is_pressed:
		cur_bg = Color(0.83, 1.0, 0.0, 0.95)
		
	draw_colored_polygon(poly, cur_bg)
	
	# Barra lateral inclinada neon (expande no hover)
	var bar_w: float = lerpf(5.0, 11.0, hover_anim)
	var bar_col: Color = accent_color.lerp(Color(0.83, 1.0, 0.0, 1.0), hover_anim)
	var bp0 := Vector2(s + shift_x, 0.0)
	var bp1 := Vector2(s + shift_x + bar_w, 0.0)
	var bp2 := Vector2(shift_x + bar_w, h)
	var bp3 := Vector2(shift_x, h)
	draw_colored_polygon(PackedVector2Array([bp0, bp1, bp2, bp3]), bar_col)
	
	# Borda dupla estilizada
	var border_col: Color = Color(0.28, 0.18, 0.46, 0.85).lerp(bar_col, hover_anim)
	draw_line(p0, p1, border_col, 2.0)
	draw_line(p1, p2, Color(1.0, 0.18, 0.65, 0.85).lerp(Color(1, 1, 1, 1), hover_anim), 2.0)
	draw_line(p2, p3, border_col, 2.0)
	draw_line(p3, p0, bar_col, 2.0)
	
	var font: Font = ThemeDB.fallback_font
	var start_x: float = s + shift_x + 18.0
	
	var col_num: Color = accent_color.lerp(Color(0.83, 1.0, 0.0, 1.0), hover_anim)
	var col_title: Color = Color(0.95, 0.96, 1.0, 1.0).lerp(Color(1.0, 1.0, 1.0, 1.0), hover_anim)
	var col_sub: Color = Color(0.62, 0.56, 0.78, 1.0).lerp(Color(0.0, 0.94, 1.0, 1.0), hover_anim)
	if is_pressed:
		col_num = Color(0.05, 0.05, 0.08, 1.0)
		col_title = Color(0.05, 0.05, 0.08, 1.0)
		col_sub = Color(0.15, 0.15, 0.2, 1.0)
		
	var num_y: float = clampf(h * 0.38, 16.0, 22.0)
	var title_y: float = clampf(h * 0.58, 26.0, 33.0)
	var sub_y: float = clampf(h * 0.88, 38.0, 48.0)
	
	draw_string(font, Vector2(start_x, num_y), number_prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col_num)
	draw_string(font, Vector2(start_x + 44.0, title_y), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col_title)
	draw_string(font, Vector2(start_x + 44.0, sub_y), subtitle_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col_sub)
	
	if hover_anim > 0.05:
		var arr_x: float = w + shift_x - s - 28.0
		draw_string(font, Vector2(arr_x, h * 0.5 + 4.0), "///", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.83, 1.0, 0.0, hover_anim))
