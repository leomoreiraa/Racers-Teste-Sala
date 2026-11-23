@tool
extends EditorPlugin

var dock: Control = null

func _enter_tree() -> void:
	var dock_script = load("res://addons/racers_studio/racers_studio_dock.gd")
	if dock_script:
		dock = dock_script.new()
		dock.name = "Racers Studio"
		dock.editor_interface = get_editor_interface()
		add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)

func _exit_tree() -> void:
	if dock:
		remove_control_from_docks(dock)
		dock.queue_free()
		dock = null
