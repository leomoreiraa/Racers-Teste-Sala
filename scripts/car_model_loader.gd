@tool
class_name CarModelLoader
extends RefCounted

## Utilitário central que carrega, escala, orienta, aplica Toon Shader e detecta
## rodas/pintura em QUALQUER modelo 3D (.glb, .gltf, .fbx, .tscn) importado pelos alunos!

const TOON_SHADER_PATH := "res://shaders/toon_car.gdshader"
const OUTLINE_SHADER_PATH := "res://shaders/toon_outline.gdshader"

static func instantiate_model(car_data: CarData) -> Node3D:
	if not car_data:
		return null
	var inst: Node3D = null
	
	if car_data.model_scene:
		var raw = car_data.model_scene.instantiate()
		if raw is Node3D:
			inst = raw as Node3D
	
	if not inst and not car_data.model_path.is_empty():
		if ResourceLoader.exists(car_data.model_path):
			var packed = load(car_data.model_path)
			if packed is PackedScene:
				var raw = packed.instantiate()
				if raw is Node3D:
					inst = raw as Node3D
		if not inst:
			var abs_path: String = ProjectSettings.globalize_path(car_data.model_path)
			if FileAccess.file_exists(abs_path) and (abs_path.ends_with(".gltf") or abs_path.ends_with(".glb")):
				var doc := GLTFDocument.new()
				var state := GLTFState.new()
				if doc.append_from_file(abs_path, state) == OK:
					var gen = doc.generate_scene(state)
					if gen is Node3D:
						inst = gen as Node3D
	
	if inst:
		inst.scale = Vector3.ONE * car_data.model_scale
		inst.rotation = Vector3(0.0, deg_to_rad(car_data.model_rotation_y_deg), 0.0)
		inst.position = car_data.model_offset
	return inst

static func apply_car_visuals(
	model_root: Node3D,
	car_data: CarData,
	base_toon_material: ShaderMaterial,
	paint_color: Color,
	hide_static_wheels: bool = true
) -> Dictionary:
	var result := {
		"paint_materials": [] as Array[ShaderMaterial],
		"accent_materials": [] as Array[ShaderMaterial],
		"std_paint_materials": [] as Array[StandardMaterial3D],
		"wheel_meshes": [] as Array[MeshInstance3D],
		"extracted_wheel_mesh": null,
		"wheel_material": null
	}
	if not model_root or not car_data:
		return result
		
	var all_meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(model_root, all_meshes)
	
	# Caso especial: Škoda Ferat original tem texturas soltas na pasta textures/
	var is_skoda_legacy: bool = car_data.car_id == "skoda_ferat" or car_data.model_path.contains("skoda_ferat")
	if is_skoda_legacy:
		return _apply_skoda_visuals(all_meshes, base_toon_material, paint_color, hide_static_wheels)
	
	var found_any_paint: bool = false
	var candidate_body_meshes: Array[MeshInstance3D] = []
	
	for mi in all_meshes:
		var node_name_low: String = String(mi.name).to_lower()
		var parent_name_low: String = String(mi.get_parent().name).to_lower() if mi.get_parent() else ""
		var orig_mat: Material = _get_active_material(mi)
		var mat_name_low: String = orig_mat.resource_name.to_lower() if orig_mat else ""
		
		# 1. Verifica se é roda
		var is_wheel: bool = _matches_explicit(mi.name, car_data.explicit_wheel_nodes)
		if not is_wheel and car_data.auto_detect_wheels:
			is_wheel = _matches_keywords(node_name_low, car_data.wheel_name_keywords) \
				or _matches_keywords(parent_name_low, car_data.wheel_name_keywords) \
				or _matches_keywords(mat_name_low, car_data.wheel_name_keywords)
				
		if is_wheel:
			result["wheel_meshes"].append(mi)
			if result["extracted_wheel_mesh"] == null and mi.mesh != null:
				result["extracted_wheel_mesh"] = mi.mesh
				if car_data.apply_toon_shader:
					result["wheel_material"] = _convert_material_to_toon(orig_mat, base_toon_material, Color.WHITE, car_data.toon_rim_color, 0.45)
				else:
					result["wheel_material"] = orig_mat
			if hide_static_wheels:
				mi.visible = false
			else:
				mi.visible = true
				if car_data.apply_toon_shader:
					mi.material_override = _convert_material_to_toon(orig_mat, base_toon_material, Color.WHITE, car_data.toon_rim_color, 0.45)
			continue
			
		# 2. Verifica se é vidro
		var is_glass: bool = _matches_explicit(mi.name, car_data.explicit_glass_nodes) \
			or node_name_low.contains("glass") or node_name_low.contains("window") or node_name_low.contains("vidro") \
			or mat_name_low.contains("glass") or mat_name_low.contains("window")
		if is_glass:
			var mat_glass := StandardMaterial3D.new()
			mat_glass.albedo_color = Color(0.06, 0.09, 0.14, 0.46)
			mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat_glass.roughness = 0.06
			mat_glass.metallic = 0.88
			mat_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = mat_glass
			continue
			
		# 3. Verifica se é pintura principal ou secundária
		var is_paint: bool = _matches_explicit(mi.name, car_data.explicit_paint_nodes) \
			or _matches_keywords(node_name_low, car_data.paint_node_keywords) \
			or _matches_keywords(mat_name_low, car_data.paint_node_keywords)
		var is_accent: bool = _matches_explicit(mi.name, car_data.explicit_accent_nodes)
		
		if is_paint:
			found_any_paint = true
			if car_data.apply_toon_shader:
				var pmat := _convert_material_to_toon(orig_mat, base_toon_material, paint_color, car_data.toon_rim_color, 0.85)
				mi.material_override = pmat
				result["paint_materials"].append(pmat)
			else:
				var smat := _duplicate_as_tinted_standard(orig_mat, paint_color)
				mi.material_override = smat
				result["std_paint_materials"].append(smat)
		elif is_accent:
			if car_data.apply_toon_shader:
				var amat := _convert_material_to_toon(orig_mat, base_toon_material, paint_color.darkened(0.28), car_data.toon_rim_color, 0.8)
				mi.material_override = amat
				result["accent_materials"].append(amat)
		else:
			candidate_body_meshes.append(mi)
			if car_data.apply_toon_shader:
				mi.material_override = _convert_material_to_toon(orig_mat, base_toon_material, Color.WHITE, car_data.toon_rim_color, 0.55)
				
	# Se nenhum nó tinha palavra-chave de pintura (muito comum em modelos do Kenney ou Sketchfab com nomes genéricos),
	# conectamos os meshes da carroceria ao sistema de pintura sutilmente (tint) para funcionar na Garagem!
	if not found_any_paint and not candidate_body_meshes.is_empty():
		for mi in candidate_body_meshes:
			if mi.material_override is ShaderMaterial:
				var sm := mi.material_override as ShaderMaterial
				# Só aplica tint se não tiver textura colormap ou se o usuário mudar de cor
				result["paint_materials"].append(sm)
			elif mi.material_override is StandardMaterial3D:
				result["std_paint_materials"].append(mi.material_override as StandardMaterial3D)
	
	return result

static func _apply_skoda_visuals(
	all_meshes: Array[MeshInstance3D],
	base_toon_material: ShaderMaterial,
	paint_color: Color,
	hide_static_wheels: bool
) -> Dictionary:
	var result := {
		"paint_materials": [] as Array[ShaderMaterial],
		"accent_materials": [] as Array[ShaderMaterial],
		"std_paint_materials": [] as Array[StandardMaterial3D],
		"wheel_meshes": [] as Array[MeshInstance3D],
		"extracted_wheel_mesh": null,
		"wheel_material": null
	}
	var quality := _get_runtime_quality()
	var tex_body_base := load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_Fer_Body_baseColor.png")
	var tex_body_norm := load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_Fer_Body_normal.png") if quality >= 2 else null
	var tex_int_base := load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_SS_Interior_baseColor.png")
	var tex_int_norm := load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_SS_Interior_normal.png") if quality >= 2 else null
	var tex_wheel_base := load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_SS_Wheel_baseColor.png")
	var tex_wheel_norm := load_texture_safe("res://assets/skoda_ferat/textures/Sk_110_SS_Wheel_normal.png") if quality >= 2 else null
	
	var mat_paint_1 := _make_toon_mat(base_toon_material, paint_color, null, null, 0.85, Color(0.0, 0.96, 1.0, 1.0))
	var mat_paint_2 := _make_toon_mat(base_toon_material, paint_color.darkened(0.28), null, null, 0.8, Color(0.0, 0.96, 1.0, 1.0))
	var mat_body := _make_toon_mat(base_toon_material, Color.WHITE, tex_body_base, tex_body_norm, 0.5, Color(0.0, 0.96, 1.0, 1.0))
	var mat_interior := _make_toon_mat(base_toon_material, Color.WHITE, tex_int_base, tex_int_norm, 0.3, Color(0.0, 0.96, 1.0, 1.0))
	var mat_wheel := _make_toon_mat(base_toon_material, Color.WHITE, tex_wheel_base, tex_wheel_norm, 0.45, Color(0.0, 0.96, 1.0, 1.0))
	
	var mat_glass := StandardMaterial3D.new()
	mat_glass.albedo_color = Color(0.06, 0.09, 0.14, 0.48)
	mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_glass.roughness = 0.08
	mat_glass.metallic = 0.85
	mat_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	result["paint_materials"].append(mat_paint_1)
	result["accent_materials"].append(mat_paint_2)
	result["wheel_material"] = mat_wheel
	
	for mi in all_meshes:
		var n_name: String = String(mi.name)
		if n_name in ["Object_9", "Object_13", "Object_38", "Object_43"]:
			result["wheel_meshes"].append(mi)
			if result["extracted_wheel_mesh"] == null and mi.mesh:
				result["extracted_wheel_mesh"] = mi.mesh
			mi.material_override = mat_wheel
			mi.visible = not hide_static_wheels
		elif n_name in ["Object_16", "Object_22", "Object_29", "Object_45"]:
			mi.material_override = mat_paint_1
		elif n_name in ["Object_17", "Object_30", "Object_46"]:
			mi.material_override = mat_paint_2
		elif n_name in ["Object_18", "Object_19", "Object_31", "Object_47", "Object_48"]:
			mi.material_override = mat_body
		elif n_name in ["Object_25", "Object_52"]:
			mi.material_override = mat_interior
		elif n_name in ["Object_33", "Object_50"]:
			mi.material_override = mat_glass
		else:
			mi.material_override = mat_body
			
	return result

static func create_procedural_wheel_mesh(radius: float = 0.30, width: float = 0.24) -> ArrayMesh:
	# Cria uma roda cilíndrica alinhada no eixo X (como as rodas do Godot/Skoda)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = width
	cyl.radial_segments = 18
	cyl.rings = 1
	
	var arrays := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	
	# Rotaciona 90° em Z para o eixo do cilindro ficar no eixo X
	var rot := Basis(Vector3.FORWARD, PI * 0.5)
	for idx in indices:
		var v: Vector3 = rot * verts[idx]
		var n: Vector3 = (rot * norms[idx]).normalized()
		st.set_normal(n)
		st.add_vertex(v)
	
	return st.commit()

static func create_default_wheel_material(base_toon_material: ShaderMaterial = null) -> Material:
	if base_toon_material:
		return _make_toon_mat(base_toon_material, Color(0.11, 0.11, 0.14, 1.0), null, null, 0.35, Color(0.0, 0.96, 1.0, 1.0))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.15, 1.0)
	mat.roughness = 0.65
	return mat

## Analisa um arquivo .glb/.gltf/.tscn para sugerir escala, posição das rodas e colisão automaticamente!
static func analyze_model_bounds(scene_path: String) -> Dictionary:
	var info := {
		"ok": false,
		"suggested_scale": 1.0,
		"suggested_rotation_y_deg": 180.0,
		"suggested_offset": Vector3.ZERO,
		"wheel_radius": 0.30,
		"wheel_front_z": -1.25,
		"wheel_rear_z": 1.25,
		"wheel_track_x": 0.68,
		"wheel_mount_y": 0.56,
		"collision_size": Vector3(1.65, 0.78, 4.0),
		"collision_offset_y": 0.62,
		"detected_wheels": 0
	}
	if scene_path.is_empty():
		return info
		
	var temp_data := CarData.new()
	temp_data.model_path = scene_path
	temp_data.model_scale = 1.0
	temp_data.model_rotation_y_deg = 0.0
	var root := instantiate_model(temp_data)
	if not root:
		return info
		
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(root, meshes)
	if meshes.is_empty():
		root.free()
		return info
		
	var combined_aabb := AABB()
	var first := true
	var wheel_count := 0
	for mi in meshes:
		if not mi.mesh:
			continue
		var local_aabb: AABB = mi.mesh.get_aabb()
		var xform: Transform3D = _get_relative_transform(mi, root)
		var transformed := _transform_aabb(local_aabb, xform)
		if first:
			combined_aabb = transformed
			first = false
		else:
			combined_aabb = combined_aabb.merge(transformed)
		var low_name := String(mi.name).to_lower()
		if _matches_keywords(low_name, temp_data.wheel_name_keywords):
			wheel_count += 1
			
	root.free()
	
	var size: Vector3 = combined_aabb.size
	var longest_horiz: float = maxf(size.x, size.z)
	if longest_horiz < 0.001:
		return info
		
	# Se o carro está deitado no eixo X (mais comprido em X do que em Z), sugerimos girar 90°!
	var rot_deg: float = 180.0
	var length_raw: float = size.z
	var width_raw: float = size.x
	if size.x > size.z * 1.15:
		rot_deg = 90.0
		length_raw = size.x
		width_raw = size.z
		
	# Normaliza o comprimento para ~4.1 metros (tamanho ideal para a física e câmera do jogo)
	var target_length: float = 4.1
	var suggested_scale: float = clampf(target_length / maxf(length_raw, 0.1), 0.05, 10.0)
	
	var scaled_length: float = length_raw * suggested_scale
	var scaled_width: float = clampf(width_raw * suggested_scale, 1.25, 2.4)
	var scaled_height: float = clampf(size.y * suggested_scale, 0.85, 2.2)
	var min_y_scaled: float = combined_aabb.position.y * suggested_scale
	
	var wheel_r: float = clampf(scaled_height * 0.24, 0.26, 0.42)
	var susp_rest: float = 0.35
	
	info["ok"] = true
	info["suggested_scale"] = snappedf(suggested_scale, 0.01)
	info["suggested_rotation_y_deg"] = rot_deg
	info["suggested_offset"] = Vector3(0.0, snappedf(-min_y_scaled, 0.01), 0.0)
	info["wheel_radius"] = snappedf(wheel_r, 0.005)
	info["wheel_front_z"] = snappedf(-scaled_length * 0.31, 0.01)
	info["wheel_rear_z"] = snappedf(scaled_length * 0.31, 0.01)
	info["wheel_track_x"] = snappedf(scaled_width * 0.42, 0.005)
	info["wheel_mount_y"] = snappedf(wheel_r + susp_rest * 0.78, 0.005)
	info["collision_size"] = Vector3(snappedf(scaled_width * 0.92, 0.02), snappedf(scaled_height * 0.58, 0.02), snappedf(scaled_length * 0.96, 0.02))
	info["collision_offset_y"] = snappedf(wheel_r + scaled_height * 0.32, 0.02)
	info["detected_wheels"] = wheel_count
	return info

static func _get_relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur and cur != root:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform

static func _transform_aabb(aabb: AABB, xform: Transform3D) -> AABB:
	var corners: Array[Vector3] = [
		aabb.position,
		aabb.position + Vector3(aabb.size.x, 0, 0),
		aabb.position + Vector3(0, aabb.size.y, 0),
		aabb.position + Vector3(0, 0, aabb.size.z),
		aabb.position + Vector3(aabb.size.x, aabb.size.y, 0),
		aabb.position + Vector3(aabb.size.x, 0, aabb.size.z),
		aabb.position + Vector3(0, aabb.size.y, aabb.size.z),
		aabb.position + aabb.size
	]
	var min_v: Vector3 = xform * corners[0]
	var max_v: Vector3 = min_v
	for i in range(1, corners.size()):
		var p: Vector3 = xform * corners[i]
		min_v = min_v.min(p)
		max_v = max_v.max(p)
	return AABB(min_v, max_v - min_v)

static func _get_active_material(mi: MeshInstance3D) -> Material:
	if mi.material_override:
		return mi.material_override
	if mi.mesh and mi.mesh.get_surface_count() > 0:
		var surf_ov := mi.get_surface_override_material(0)
		if surf_ov:
			return surf_ov
		return mi.mesh.surface_get_material(0)
	return null

static func _convert_material_to_toon(
	orig_mat: Material,
	base_toon_material: ShaderMaterial,
	tint_color: Color,
	rim_color: Color,
	specular: float
) -> ShaderMaterial:
	var albedo_tex: Texture2D = null
	var norm_tex: Texture2D = null
	var base_col: Color = tint_color
	
	if orig_mat is BaseMaterial3D:
		var bm := orig_mat as BaseMaterial3D
		albedo_tex = bm.albedo_texture
		norm_tex = bm.normal_texture
		if albedo_tex == null and tint_color == Color.WHITE:
			base_col = bm.albedo_color
		elif albedo_tex != null and tint_color != Color.WHITE:
			base_col = tint_color
		elif albedo_tex == null:
			base_col = tint_color
	return _make_toon_mat(base_toon_material, base_col, albedo_tex, norm_tex, specular, rim_color)

static func _duplicate_as_tinted_standard(orig_mat: Material, tint: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D
	if orig_mat is StandardMaterial3D:
		mat = orig_mat.duplicate() as StandardMaterial3D
	else:
		mat = StandardMaterial3D.new()
	mat.albedo_color = tint
	return mat

static func _get_runtime_quality() -> int:
	if Engine.is_editor_hint():
		return 2
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		var reg := tree.root.get_node_or_null("GameRegistry")
		if reg and "graphics_quality" in reg:
			return int(reg.graphics_quality)
	return 0

static func _make_toon_mat(
	base_toon_material: ShaderMaterial,
	col: Color,
	albedo_tex: Texture2D,
	norm_tex: Texture2D,
	spec: float,
	rim_color: Color
) -> ShaderMaterial:
	var quality := _get_runtime_quality()
	var mat: ShaderMaterial
	if base_toon_material:
		mat = base_toon_material.duplicate() as ShaderMaterial
	else:
		mat = ShaderMaterial.new()
		if ResourceLoader.exists(TOON_SHADER_PATH):
			mat.shader = load(TOON_SHADER_PATH)
		if quality >= 1 and ResourceLoader.exists(OUTLINE_SHADER_PATH):
			var out_mat := ShaderMaterial.new()
			out_mat.shader = load(OUTLINE_SHADER_PATH)
			out_mat.set_shader_parameter("outline_color", Color(0.01, 0.01, 0.02, 1.0))
			out_mat.set_shader_parameter("outline_width", 0.008)
			mat.next_pass = out_mat
		mat.set_shader_parameter("use_stepped", true)
		mat.set_shader_parameter("steps", 3.0)
		mat.set_shader_parameter("shadow_tint", Color(0.24, 0.05, 0.42, 1.0))
		mat.set_shader_parameter("shadow_tint_amount", 0.55)
		mat.set_shader_parameter("use_rim", quality >= 1)
		mat.set_shader_parameter("rim_amount", 2.0)

	# No modo ULTRA LEVE (CELERON), desliga next_pass outline e normal maps para cortar pela metade os vértices de todos os 12 carros!
	if quality == 0:
		mat.next_pass = null
		mat.set_shader_parameter("use_rim", false)
		mat.set_shader_parameter("specular", 0.0)
	else:
		mat.set_shader_parameter("specular", spec)
		mat.set_shader_parameter("rim_color", rim_color)

	mat.set_shader_parameter("albedo_color", col)
	if albedo_tex:
		mat.set_shader_parameter("albedo_texture", albedo_tex)
	if quality >= 2 and norm_tex:
		mat.set_shader_parameter("normal_texture", norm_tex)
		mat.set_shader_parameter("normal_strength", 0.55)
	else:
		mat.set_shader_parameter("normal_strength", 0.0)
	return mat

static func _matches_explicit(node_name: StringName, explicit_list: PackedStringArray) -> bool:
	var s := String(node_name)
	for item in explicit_list:
		if item == s:
			return true
	return false

static func _matches_keywords(text_lower: String, keywords: PackedStringArray) -> bool:
	if text_lower.is_empty():
		return false
	for kw in keywords:
		if not kw.is_empty() and text_lower.contains(kw.to_lower()):
			return true
	return false

static func _collect_mesh_instances(n: Node, out_list: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out_list.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_mesh_instances(c, out_list)

static func load_texture_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var tex = load(res_path)
		if tex is Texture2D:
			return tex
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null
