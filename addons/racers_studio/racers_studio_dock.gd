@tool
extends MarginContainer

## Painel lateral "Racers Studio" dentro do Editor da Godot.
## Permite que alunos importem carros 3D, criem pistas e insiram componentes de corrida com 1 clique!

var editor_interface: EditorInterface = null

# Controles da aba Carros
var car_model_edit: LineEdit
var car_name_edit: LineEdit
var car_sub_edit: LineEdit
var car_preset_opt: OptionButton
var car_color_btn: ColorPickerButton
var car_toon_chk: CheckBox
var car_auto_chk: CheckBox
var car_status_lbl: Label

# Controles da aba Pistas
var track_name_edit: LineEdit
var track_desc_edit: LineEdit
var track_type_opt: OptionButton
var track_theme_opt: OptionButton
var track_laps_spin: SpinBox
var track_color_btn: ColorPickerButton
var track_status_lbl: Label

# Controles da aba Meu Jogo
var catalog_cars_box: VBoxContainer
var catalog_tracks_box: VBoxContainer

var file_dialog: EditorFileDialog

func _ready() -> void:
	add_theme_constant_override("margin_left", 8)
	add_theme_constant_override("margin_right", 8)
	add_theme_constant_override("margin_top", 8)
	add_theme_constant_override("margin_bottom", 8)
	
	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 8)
	add_child(root_vb)
	
	var header := Label.new()
	header.text = "RACERS STUDIO // CRIADOR"
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override("font_color", Color(0.0, 0.94, 1.0))
	root_vb.add_child(header)
	
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_child(tabs)
	
	tabs.add_child(_build_cars_tab())
	tabs.add_child(_build_tracks_tab())
	tabs.add_child(_build_catalog_tab())
	
	file_dialog = EditorFileDialog.new()
	file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	file_dialog.filters = PackedStringArray(["*.glb, *.gltf, *.fbx, *.tscn ; Modelos 3D de Carro"])
	file_dialog.file_selected.connect(_on_car_model_selected)
	add_child(file_dialog)
	
	_refresh_catalog_lists()

# ==============================================================================
# ABA 1: IMPORTAR & CONFIGURAR CARROS
# ==============================================================================
func _build_cars_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Carros"
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)
	
	var tip := Label.new()
	tip.text = "1. Arraste seu arquivo .glb/.gltf para a pasta assets/.\n2. Escolha o modelo abaixo e clique em Criar!"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 11)
	vb.add_child(tip)
	
	var model_row := HBoxContainer.new()
	car_model_edit = LineEdit.new()
	car_model_edit.placeholder_text = "res://assets/.../meu_carro.glb"
	car_model_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	model_row.add_child(car_model_edit)
	
	var btn_browse := Button.new()
	btn_browse.text = "Escolher..."
	btn_browse.pressed.connect(func(): file_dialog.popup_centered_ratio(0.6))
	model_row.add_child(btn_browse)
	vb.add_child(model_row)
	
	car_name_edit = LineEdit.new()
	car_name_edit.placeholder_text = "Nome do Carro (ex: Skyline R34)"
	vb.add_child(car_name_edit)
	
	car_sub_edit = LineEdit.new()
	car_sub_edit.placeholder_text = "Subtítulo (ex: STREET DRIFT)"
	car_sub_edit.text = "CUSTOM DRIFT SPEC"
	vb.add_child(car_sub_edit)
	
	var preset_lbl := Label.new()
	preset_lbl.text = "Estilo de Física (Preset):"
	vb.add_child(preset_lbl)
	
	car_preset_opt = OptionButton.new()
	car_preset_opt.add_item("Drift Balanceado", CarData.HandlingPreset.DRIFT_BALANCED)
	car_preset_opt.add_item("Corrida (Muito Grip)", CarData.HandlingPreset.GRIP_RACE)
	car_preset_opt.add_item("Muscle Pesado", CarData.HandlingPreset.MUSCLE_HEAVY)
	car_preset_opt.add_item("Superesportivo (Rápido)", CarData.HandlingPreset.SUPERCAR)
	car_preset_opt.add_item("Pickup / Rally Off-Road", CarData.HandlingPreset.OFFROAD_TRUCK)
	vb.add_child(car_preset_opt)
	
	var col_row := HBoxContainer.new()
	var col_lbl := Label.new()
	col_lbl.text = "Cor Padrão:"
	col_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_row.add_child(col_lbl)
	car_color_btn = ColorPickerButton.new()
	car_color_btn.color = Color(0.0, 0.88, 1.0, 1.0)
	car_color_btn.custom_minimum_size = Vector2(72, 26)
	col_row.add_child(car_color_btn)
	vb.add_child(col_row)
	
	car_auto_chk = CheckBox.new()
	car_auto_chk.text = "Auto-ajustar escala, rodas e colisão"
	car_auto_chk.button_pressed = true
	vb.add_child(car_auto_chk)
	
	car_toon_chk = CheckBox.new()
	car_toon_chk.text = "Aplicar estilo Toon Shader do jogo"
	car_toon_chk.button_pressed = true
	vb.add_child(car_toon_chk)
	
	var btn_create := Button.new()
	btn_create.text = "Criar Carro & Adicionar ao Jogo"
	btn_create.custom_minimum_size = Vector2(0, 36)
	btn_create.pressed.connect(_on_create_car_pressed)
	vb.add_child(btn_create)
	
	var btn_workshop := Button.new()
	btn_workshop.text = "Abrir Oficina de Preview 3D"
	btn_workshop.pressed.connect(_on_open_workshop_pressed)
	vb.add_child(btn_workshop)
	
	car_status_lbl = Label.new()
	car_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	car_status_lbl.add_theme_font_size_override("font_size", 11)
	vb.add_child(car_status_lbl)
	
	return scroll

func _on_car_model_selected(path: String) -> void:
	car_model_edit.text = path
	if car_name_edit.text.strip_edges().is_empty():
		var base := path.get_file().get_basename().replace("_", " ").replace("-", " ")
		car_name_edit.text = base.capitalize()

func _on_create_car_pressed() -> void:
	var model_path := car_model_edit.text.strip_edges()
	var display := car_name_edit.text.strip_edges()
	if model_path.is_empty():
		car_status_lbl.text = "Escolha primeiro um arquivo 3D (.glb, .gltf, .fbx ou .tscn)!"
		return
	if display.is_empty():
		display = model_path.get_file().get_basename().capitalize()
		
	var slug := _slugify(display)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://content/cars"))
	var save_path := "res://content/cars/%s.tres" % slug
	
	var data := CarData.new()
	data.car_id = slug
	data.display_name = display.to_upper()
	data.subtitle = car_sub_edit.text.strip_edges().to_upper()
	data.default_paint_color = car_color_btn.color
	data.model_path = model_path
	data.apply_toon_shader = car_toon_chk.button_pressed
	
	var preset_id: int = car_preset_opt.get_selected_id()
	data.apply_handling_preset(preset_id as CarData.HandlingPreset)
	data.handling_preset = CarData.HandlingPreset.CUSTOM
	
	var info_msg := ""
	if car_auto_chk.button_pressed:
		var analysis := CarModelLoader.analyze_model_bounds(model_path)
		if analysis["ok"]:
			data.model_scale = analysis["suggested_scale"]
			data.model_rotation_y_deg = analysis["suggested_rotation_y_deg"]
			data.model_offset = analysis["suggested_offset"]
			data.wheel_radius = analysis["wheel_radius"]
			data.wheel_front_z = analysis["wheel_front_z"]
			data.wheel_rear_z = analysis["wheel_rear_z"]
			data.wheel_track_x = analysis["wheel_track_x"]
			data.wheel_mount_y = analysis["wheel_mount_y"]
			data.chassis_collision_size = analysis["collision_size"]
			data.chassis_collision_offset_y = analysis["collision_offset_y"]
			info_msg = " (Escala %.2fx, %d rodas detectadas)" % [data.model_scale, analysis["detected_wheels"]]
			
	var err := ResourceSaver.save(data, save_path)
	if err == OK:
		car_status_lbl.text = "SUCESSO! Criado em %s%s.\nEle já aparece na Garagem do jogo!" % [save_path, info_msg]
		if editor_interface:
			editor_interface.get_resource_filesystem().scan()
			var reloaded := load(save_path)
			if reloaded:
				editor_interface.inspect_object(reloaded)
		_refresh_catalog_lists()
	else:
		car_status_lbl.text = "Erro ao salvar CarData (%d)." % err

func _on_open_workshop_pressed() -> void:
	if editor_interface:
		editor_interface.open_scene_from_path("res://scenes/tools/car_workshop.tscn")

# ==============================================================================
# ABA 2: CRIAR PISTAS & COMPONENTES DE CORRIDA
# ==============================================================================
func _build_tracks_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Pistas"
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)
	
	var lbl1 := Label.new()
	lbl1.text = "1. Criar Nova Pista em Branco (Comece do Zero):"
	lbl1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl1)
	
	track_name_edit = LineEdit.new()
	track_name_edit.placeholder_text = "Nome da Pista (ex: Circuito Tokyo)"
	vb.add_child(track_name_edit)
	
	track_desc_edit = LineEdit.new()
	track_desc_edit.placeholder_text = "Descrição curta"
	track_desc_edit.text = "PISTA CRIADA DO ZERO POR LINHA"
	vb.add_child(track_desc_edit)
	
	var lbl_theme := Label.new()
	lbl_theme.text = "Tema Visual da Pista:"
	vb.add_child(lbl_theme)
	
	track_theme_opt = OptionButton.new()
	track_theme_opt.add_item("Autódromo Clássico (Asfalto + Floresta)", TrackSpline.TrackTheme.ASFALTO_CLASSICO)
	track_theme_opt.add_item("Estrada de Serra (Touge + Floresta)", TrackSpline.TrackTheme.MONTANHA_TOUGE)
	track_theme_opt.add_item("Terra / Rally Florestal", TrackSpline.TrackTheme.TERRA_RALLY)
	vb.add_child(track_theme_opt)
	
	var laps_row := HBoxContainer.new()
	var laps_lbl := Label.new()
	laps_lbl.text = "Voltas:"
	laps_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	laps_row.add_child(laps_lbl)
	track_laps_spin = SpinBox.new()
	track_laps_spin.min_value = 1
	track_laps_spin.max_value = 20
	track_laps_spin.value = 3
	laps_row.add_child(track_laps_spin)
	vb.add_child(laps_row)
	
	var col_row := HBoxContainer.new()
	var col_lbl := Label.new()
	col_lbl.text = "Cor do Card:"
	col_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_row.add_child(col_lbl)
	track_color_btn = ColorPickerButton.new()
	track_color_btn.color = Color(0.0, 0.94, 1.0, 1.0)
	track_color_btn.custom_minimum_size = Vector2(72, 26)
	col_row.add_child(track_color_btn)
	vb.add_child(col_row)
	
	var btn_new_track := Button.new()
	btn_new_track.text = "Criar Pista em Branco & Abrir"
	btn_new_track.custom_minimum_size = Vector2(0, 36)
	btn_new_track.pressed.connect(_on_create_track_pressed)
	vb.add_child(btn_new_track)
	
	vb.add_child(HSeparator.new())
	
	var lbl_build := Label.new()
	lbl_build.text = "2. Montar a Linha da Pista (ou puxe pontos no 3D!):"
	lbl_build.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl_build)
	
	var btn_str := Button.new()
	btn_str.text = "+ Reta (24m)"
	btn_str.pressed.connect(func(): _edit_active_spline("straight"))
	vb.add_child(btn_str)
	
	var turn_row := HBoxContainer.new()
	var btn_left := Button.new()
	btn_left.text = "+ Curva Esq"
	btn_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_left.pressed.connect(func(): _edit_active_spline("left"))
	turn_row.add_child(btn_left)
	var btn_right := Button.new()
	btn_right.text = "+ Curva Dir"
	btn_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_right.pressed.connect(func(): _edit_active_spline("right"))
	turn_row.add_child(btn_right)
	vb.add_child(turn_row)
	
	var elev_row := HBoxContainer.new()
	var btn_up := Button.new()
	btn_up.text = "+ Subida"
	btn_up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_up.pressed.connect(func(): _edit_active_spline("up"))
	elev_row.add_child(btn_up)
	var btn_down := Button.new()
	btn_down.text = "+ Descida"
	btn_down.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_down.pressed.connect(func(): _edit_active_spline("down"))
	elev_row.add_child(btn_down)
	vb.add_child(elev_row)
	
	var util_row := HBoxContainer.new()
	var btn_loop := Button.new()
	btn_loop.text = "Fechar Pista (Auto)"
	btn_loop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_loop.pressed.connect(func(): _edit_active_spline("smart_close"))
	util_row.add_child(btn_loop)
	var btn_undo := Button.new()
	btn_undo.text = "Desfazer Ponto"
	btn_undo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_undo.pressed.connect(func(): _edit_active_spline("undo"))
	util_row.add_child(btn_undo)
	vb.add_child(util_row)
	
	vb.add_child(HSeparator.new())
	
	var lbl2 := Label.new()
	lbl2.text = "3. Inserir Objetos na Pista Aberta:"
	vb.add_child(lbl2)
	
	var btn_add_start := Button.new()
	btn_add_start.text = "+ Linha de Largada (StartLine)"
	btn_add_start.pressed.connect(func(): _add_component_to_current_scene("res://scenes/track_components/start_line.tscn"))
	vb.add_child(btn_add_start)
	
	var btn_add_cp := Button.new()
	btn_add_cp.text = "+ Checkpoint"
	btn_add_cp.pressed.connect(func(): _add_component_to_current_scene("res://scenes/track_components/checkpoint.tscn"))
	vb.add_child(btn_add_cp)
	
	var btn_add_boost := Button.new()
	btn_add_boost.text = "+ Placa de Nitro (BoostPad)"
	btn_add_boost.pressed.connect(func(): _add_component_to_current_scene("res://scenes/track_components/boost_pad.tscn"))
	vb.add_child(btn_add_boost)
	
	var btn_add_spline := Button.new()
	btn_add_spline.text = "+ Pista por Curva (TrackSpline)"
	btn_add_spline.pressed.connect(_add_spline_to_current_scene)
	vb.add_child(btn_add_spline)
	
	track_status_lbl = Label.new()
	track_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	track_status_lbl.add_theme_font_size_override("font_size", 11)
	vb.add_child(track_status_lbl)
	
	return scroll

func _on_create_track_pressed() -> void:
	var t_name := track_name_edit.text.strip_edges()
	if t_name.is_empty():
		track_status_lbl.text = "Digite um nome para a pista!"
		return
		
	var slug := _slugify(t_name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://content/tracks"))
	
	var template_path := "res://scenes/templates/spline_track_template.tscn"
	var new_scene_path := "res://content/tracks/%s.tscn" % slug
	var new_tres_path := "res://content/tracks/%s.tres" % slug
	
	# Instancia o template, aplica o traçado e tema escolhidos, e salva a nova cena .tscn
	var tpl_packed = load(template_path)
	if not (tpl_packed is PackedScene):
		track_status_lbl.text = "Template não encontrado: " + template_path
		return
	var root_node: Node3D = (tpl_packed as PackedScene).instantiate() as Node3D
	root_node.name = slug.capitalize().replace(" ", "")
	if root_node is RaceTrackController:
		(root_node as RaceTrackController).track_title = t_name.to_upper()
		(root_node as RaceTrackController).total_laps = int(track_laps_spin.value)
		
	var spline: TrackSpline = root_node.get_node_or_null("TrackSpline") as TrackSpline
	if spline:
		spline.theme = track_theme_opt.get_selected_id() as TrackSpline.TrackTheme
		spline.reset_to_starter_straight()
		
	var packed_out := PackedScene.new()
	packed_out.pack(root_node)
	var save_err := ResourceSaver.save(packed_out, new_scene_path)
	root_node.free()
	if save_err != OK:
		track_status_lbl.text = "Erro ao salvar cena da pista (%d)." % save_err
		return
	
	# Cria o TrackData .tres
	var td := TrackData.new()
	td.track_id = slug
	td.display_name = t_name.to_upper()
	td.description = track_desc_edit.text.strip_edges().to_upper()
	td.accent_color = track_color_btn.color
	td.scene_path = new_scene_path
	td.total_laps = int(track_laps_spin.value)
	td.sort_order = 20
	ResourceSaver.save(td, new_tres_path)
	
	track_status_lbl.text = "Pista criada! Selecione 'TrackSpline' e arraste os pontos da linha no 3D!"
	if editor_interface:
		editor_interface.get_resource_filesystem().scan()
		editor_interface.open_scene_from_path(new_scene_path)
		var opened_root := editor_interface.get_edited_scene_root()
		if opened_root:
			var opened_spline := opened_root.get_node_or_null("TrackSpline")
			if opened_spline:
				editor_interface.get_selection().clear()
				editor_interface.get_selection().add_node(opened_spline)
	_refresh_catalog_lists()

func _edit_active_spline(action: String) -> void:
	if not editor_interface:
		return
	var root := editor_interface.get_edited_scene_root()
	if not root:
		track_status_lbl.text = "Abra ou crie uma pista primeiro!"
		return
	var spline: TrackSpline = null
	for n in editor_interface.get_selection().get_selected_nodes():
		if n is TrackSpline:
			spline = n as TrackSpline
			break
	if not spline:
		spline = root.get_node_or_null("TrackSpline") as TrackSpline
	if not spline:
		track_status_lbl.text = "Nenhum TrackSpline encontrado nesta cena!"
		return
	match action:
		"straight":
			spline.extend_straight(24.0)
			track_status_lbl.text = "Reta adicionada! (%d pontos)" % spline.curve.point_count
		"left":
			spline.extend_turn(45.0, 30.0)
			track_status_lbl.text = "Curva à esquerda adicionada! (%d pontos)" % spline.curve.point_count
		"right":
			spline.extend_turn(-45.0, 30.0)
			track_status_lbl.text = "Curva à direita adicionada! (%d pontos)" % spline.curve.point_count
		"up":
			spline.extend_elevation(4.5, 28.0)
			track_status_lbl.text = "Subida adicionada! (%d pontos)" % spline.curve.point_count
		"down":
			spline.extend_elevation(-4.5, 28.0)
			track_status_lbl.text = "Descida adicionada! (%d pontos)" % spline.curve.point_count
		"smart_close":
			if not spline.closed_loop:
				spline.smart_close_loop()
				track_status_lbl.text = "Pista fechada suavemente com emenda perfeita! (%d pontos)" % spline.curve.point_count
			else:
				spline.closed_loop = false
				track_status_lbl.text = "Circuito aberto novamente para continuar editando."
		"undo":
			spline.remove_last_point()
			track_status_lbl.text = "Último ponto removido (%d pontos)." % spline.curve.point_count
	editor_interface.get_selection().clear()
	editor_interface.get_selection().add_node(spline)

func _add_component_to_current_scene(scene_path: String) -> void:
	if not editor_interface:
		return
	var root := editor_interface.get_edited_scene_root()
	if not root or not (root is Node3D):
		track_status_lbl.text = "Abra primeiro uma cena 3D de pista!"
		return
	var packed = load(scene_path)
	if packed is PackedScene:
		var inst: Node = (packed as PackedScene).instantiate()
		root.add_child(inst)
		inst.owner = root
		editor_interface.get_selection().clear()
		editor_interface.get_selection().add_node(inst)
		track_status_lbl.text = "Adicionado %s na cena!" % inst.name

func _add_spline_to_current_scene() -> void:
	if not editor_interface:
		return
	var root := editor_interface.get_edited_scene_root()
	if not root or not (root is Node3D):
		track_status_lbl.text = "Abra primeiro uma cena 3D de pista!"
		return
	var spline := TrackSpline.new()
	spline.name = "TrackSpline"
	root.add_child(spline)
	spline.owner = root
	editor_interface.get_selection().clear()
	editor_interface.get_selection().add_node(spline)
	track_status_lbl.text = "TrackSpline adicionado! Use os botões de Path3D no topo do viewport para editar os pontos."

# ==============================================================================
# ABA 3: MEU JOGO (CATÁLOGO RÁPIDO)
# ==============================================================================
func _build_catalog_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Meu Jogo"
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	scroll.add_child(vb)
	
	var btn_refresh := Button.new()
	btn_refresh.text = "Atualizar Lista"
	btn_refresh.pressed.connect(_refresh_catalog_lists)
	vb.add_child(btn_refresh)
	
	var lbl_c := Label.new()
	lbl_c.text = "Carros no Jogo (res://content/cars/):"
	lbl_c.add_theme_color_override("font_color", Color(0.83, 1.0, 0.0))
	vb.add_child(lbl_c)
	
	catalog_cars_box = VBoxContainer.new()
	vb.add_child(catalog_cars_box)
	
	vb.add_child(HSeparator.new())
	
	var lbl_t := Label.new()
	lbl_t.text = "Pistas no Jogo (res://content/tracks/):"
	lbl_t.add_theme_color_override("font_color", Color(0.0, 0.94, 1.0))
	vb.add_child(lbl_t)
	
	catalog_tracks_box = VBoxContainer.new()
	vb.add_child(catalog_tracks_box)
	
	return scroll

func _refresh_catalog_lists() -> void:
	if catalog_cars_box:
		for c in catalog_cars_box.get_children():
			c.queue_free()
		for path in _list_tres_files("res://content/cars"):
			var res = load(path)
			if res is CarData:
				var row := HBoxContainer.new()
				var lbl := Label.new()
				lbl.text = (res as CarData).display_name
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(lbl)
				var btn := Button.new()
				btn.text = "Editar"
				btn.pressed.connect(func():
					if editor_interface:
						editor_interface.inspect_object(res)
				)
				row.add_child(btn)
				catalog_cars_box.add_child(row)
				
	if catalog_tracks_box:
		for c in catalog_tracks_box.get_children():
			c.queue_free()
		for path in _list_tres_files("res://content/tracks"):
			var res = load(path)
			if res is TrackData:
				var td := res as TrackData
				var row := HBoxContainer.new()
				var lbl := Label.new()
				lbl.text = td.display_name
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(lbl)
				var btn_edit := Button.new()
				btn_edit.text = "Dados"
				btn_edit.pressed.connect(func():
					if editor_interface:
						editor_interface.inspect_object(td)
				)
				row.add_child(btn_edit)
				var btn_open := Button.new()
				btn_open.text = "Abrir"
				btn_open.pressed.connect(func():
					if editor_interface and not td.scene_path.is_empty():
						editor_interface.open_scene_from_path(td.scene_path)
				)
				row.add_child(btn_open)
				catalog_tracks_box.add_child(row)

func _list_tres_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir_path)
	if not d:
		return out
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not d.current_is_dir() and fn.ends_with(".tres"):
			out.append(dir_path + "/" + fn)
		fn = d.get_next()
	d.list_dir_end()
	out.sort()
	return out

func _slugify(text: String) -> String:
	var s := text.to_lower().strip_edges()
	var clean := ""
	for i in range(s.length()):
		var ch := s[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			clean += ch
		elif ch == " " or ch == "-" or ch == "_":
			if not clean.ends_with("_"):
				clean += "_"
	return clean.trim_prefix("_").trim_suffix("_") if not clean.is_empty() else "item"
