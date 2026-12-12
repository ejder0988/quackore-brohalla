extends GridMap

@export var wall_extra_height: float = 5.0   # En yüksek bloğun kaç birim üstüne kadar duvar çıksın
@export var fill_corners: bool = true        # Çapraz köşe boşluklarını da kapatır
@export var clear_ghost_cells: bool = true   # MeshLibrary'de olmayan hayalet blokları temizler
@export var optimize_box_colliders: bool = true # Düz küp ConcavePolygonShape3D şekillerini hızlı BoxShape3D'ye çevirir

@export_group("Zemin Anti-Tiling Materyali")
@export var apply_ground_detail_material: bool = true
@export var ground_detail_material: ShaderMaterial = preload("res://Resources/Materials/ground_detail_material.tres")


func _ready() -> void:
	if apply_ground_detail_material or optimize_box_colliders:
		_prepare_runtime_mesh_library()
	_generate_boundary_walls()


func _prepare_runtime_mesh_library() -> void:
	if mesh_library == null:
		return

	# Diskteki .meshlib dosyasını bozmadan çalışma zamanında materyal ve collider optimizasyonu uygula.
	var runtime_lib: MeshLibrary = mesh_library.duplicate() as MeshLibrary
	if runtime_lib == null:
		return

	var material_cache: Dictionary = {}
	var box_shape_cache: Dictionary = {}

	for id: int in runtime_lib.get_item_list():
		if apply_ground_detail_material and ground_detail_material != null:
			var item_mesh: Mesh = runtime_lib.get_item_mesh(id)
			if item_mesh != null:
				var mesh_copy: Mesh = item_mesh.duplicate() as Mesh
				if mesh_copy != null:
					for surf_idx: int in range(mesh_copy.get_surface_count()):
						var orig_mat: Material = mesh_copy.surface_get_material(surf_idx)
						var target_mat: ShaderMaterial = _resolve_cached_ground_material(orig_mat, material_cache)
						if target_mat != null:
							mesh_copy.surface_set_material(surf_idx, target_mat)
					runtime_lib.set_item_mesh(id, mesh_copy)

		if optimize_box_colliders:
			var raw_shapes: Array = runtime_lib.get_item_shapes(id)
			if raw_shapes.size() >= 2:
				var updated_shapes: Array = raw_shapes.duplicate()
				var replaced_any: bool = false
				for i: int in range(0, updated_shapes.size(), 2):
					var shape_res: Shape3D = updated_shapes[i] as Shape3D
					if shape_res is ConcavePolygonShape3D:
						var box_info: Dictionary = _detect_axis_aligned_box(shape_res as ConcavePolygonShape3D)
						if bool(box_info.get("is_box", false)):
							var box_size: Vector3 = box_info["size"] as Vector3
							var box_center: Vector3 = box_info["center"] as Vector3
							var size_key: String = "%.3f_%.3f_%.3f" % [box_size.x, box_size.y, box_size.z]
							var cached_box: BoxShape3D = box_shape_cache.get(size_key) as BoxShape3D
							if cached_box == null:
								cached_box = BoxShape3D.new()
								cached_box.size = box_size
								box_shape_cache[size_key] = cached_box
							updated_shapes[i] = cached_box
							var shape_xform: Transform3D = updated_shapes[i + 1] as Transform3D
							shape_xform.origin += shape_xform.basis * box_center
							updated_shapes[i + 1] = shape_xform
							replaced_any = true
				if replaced_any:
					runtime_lib.set_item_shapes(id, updated_shapes)

	mesh_library = runtime_lib


func _resolve_cached_ground_material(orig_mat: Material, cache: Dictionary) -> ShaderMaterial:
	if orig_mat is ShaderMaterial:
		var sm: ShaderMaterial = orig_mat as ShaderMaterial
		if sm.shader == ground_detail_material.shader:
			return sm

	if orig_mat is StandardMaterial3D:
		# Eğer ground_detail_material üzerinde özel çim/yüzey dokusu tanımlıysa onu koru;
		# yoksa eski StandardMaterial3D'nin dokusunu aktar.
		if ground_detail_material.get_shader_parameter(&"albedo_texture") != null:
			return ground_detail_material
		var std_mat: StandardMaterial3D = orig_mat as StandardMaterial3D
		var tex_id: int = std_mat.albedo_texture.get_instance_id() if std_mat.albedo_texture != null else 0
		var key: String = "%d_%s" % [tex_id, std_mat.albedo_color.to_html()]
		if cache.has(key):
			return cache[key] as ShaderMaterial
		var detail_mat: ShaderMaterial = ground_detail_material.duplicate() as ShaderMaterial
		if detail_mat == null:
			return null
		if std_mat.albedo_texture != null:
			detail_mat.set_shader_parameter(&"albedo_texture", std_mat.albedo_texture)
		detail_mat.set_shader_parameter(&"base_tint", std_mat.albedo_color)
		cache[key] = detail_mat
		return detail_mat

	return ground_detail_material


func _detect_axis_aligned_box(concave: ConcavePolygonShape3D) -> Dictionary:
	var faces: PackedVector3Array = concave.get_faces()
	# Tam kapalı bir küp 12 üçgen = 36 köşe içerir ve tüm köşeler AABB köşelerindedir.
	if faces.size() != 36:
		return {"is_box": false}

	var min_v: Vector3 = faces[0]
	var max_v: Vector3 = faces[0]
	for p: Vector3 in faces:
		min_v.x = minf(min_v.x, p.x)
		min_v.y = minf(min_v.y, p.y)
		min_v.z = minf(min_v.z, p.z)
		max_v.x = maxf(max_v.x, p.x)
		max_v.y = maxf(max_v.y, p.y)
		max_v.z = maxf(max_v.z, p.z)

	var size: Vector3 = max_v - min_v
	if size.x < 0.01 or size.y < 0.01 or size.z < 0.01:
		return {"is_box": false}

	const EPS: float = 0.002
	for p: Vector3 in faces:
		var on_x: bool = absf(p.x - min_v.x) <= EPS or absf(p.x - max_v.x) <= EPS
		var on_y: bool = absf(p.y - min_v.y) <= EPS or absf(p.y - max_v.y) <= EPS
		var on_z: bool = absf(p.z - min_v.z) <= EPS or absf(p.z - max_v.z) <= EPS
		if not (on_x and on_y and on_z):
			return {"is_box": false}

	return {
		"is_box": true,
		"size": size,
		"center": (min_v + max_v) * 0.5
	}


func _generate_boundary_walls() -> void:
	if not mesh_library:
		return

	# 1. MeshLibrary içinde gerçekten var olan ve mesh'i bulunan ID'leri topla
	var valid_item_ids: Dictionary = {}
	for id: int in mesh_library.get_item_list():
		if mesh_library.get_item_mesh(id) != null:
			valid_item_ids[id] = true

	# 2. Sadece geçerli blokları al, hayalet (ID 0 / ID 1 gibi) hücreleri ele
	var occupied_columns: Dictionary = {}
	var has_valid_cell: bool = false
	var min_y: int = 0
	var max_y: int = 0
	var ghost_count: int = 0

	for cell: Vector3i in get_used_cells():
		var item_id: int = get_cell_item(cell)
		if not valid_item_ids.has(item_id):
			ghost_count += 1
			if clear_ghost_cells:
				set_cell_item(cell, INVALID_CELL_ITEM)
			continue

		occupied_columns[Vector2i(cell.x, cell.z)] = true
		if not has_valid_cell:
			min_y = cell.y
			max_y = cell.y
			has_valid_cell = true
		else:
			min_y = mini(min_y, cell.y)
			max_y = maxi(max_y, cell.y)

	if not has_valid_cell:
		return

	if ghost_count > 0:
		print("GridMap: %d adet gorunmez hayalet blok yok sayildi." % ghost_count)

	# 3. Duvar yüksekliğini belirle ve statik gövdeyi oluştur
	var wall_body := StaticBody3D.new()
	wall_body.name = "AutoBoundaryWalls"
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	add_child(wall_body)

	var bottom_y: float = map_to_local(Vector3i(0, min_y, 0)).y - cell_size.y
	var top_y: float = map_to_local(Vector3i(0, max_y, 0)).y + cell_size.y + wall_extra_height
	var total_height: float = top_y - bottom_y
	var center_y: float = (bottom_y + top_y) * 0.5

	var directions: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0),
		Vector2i(0, 1), Vector2i(0, -1)
	]
	if fill_corners:
		directions.append_array([
			Vector2i(1, 1), Vector2i(1, -1),
			Vector2i(-1, 1), Vector2i(-1, -1)
		])

	# 4. Sınır hücrelerini Z satırlarına göre grupla ve ardışık X hücrelerini tek BoxShape3D olarak birleştir
	var rows_by_z: Dictionary = {}
	var added_walls: Dictionary = {}
	for col_xz: Vector2i in occupied_columns:
		for dir: Vector2i in directions:
			var neighbor_xz: Vector2i = col_xz + dir
			if occupied_columns.has(neighbor_xz) or added_walls.has(neighbor_xz):
				continue
			added_walls[neighbor_xz] = true
			if not rows_by_z.has(neighbor_xz.y):
				rows_by_z[neighbor_xz.y] = []
			(rows_by_z[neighbor_xz.y] as Array).append(neighbor_xz.x)

	var run_shape_cache: Dictionary = {}
	for z_coord: int in rows_by_z.keys():
		var x_list: Array = rows_by_z[z_coord] as Array
		x_list.sort()
		var idx: int = 0
		while idx < x_list.size():
			var run_start: int = int(x_list[idx])
			var run_end: int = run_start
			while idx + 1 < x_list.size() and int(x_list[idx + 1]) == run_end + 1:
				idx += 1
				run_end = int(x_list[idx])

			var run_len: int = run_end - run_start + 1
			var shape: BoxShape3D = run_shape_cache.get(run_len) as BoxShape3D
			if shape == null:
				shape = BoxShape3D.new()
				shape.size = Vector3(cell_size.x * float(run_len), total_height, cell_size.z)
				run_shape_cache[run_len] = shape

			var start_local: Vector3 = map_to_local(Vector3i(run_start, 0, z_coord))
			var end_local: Vector3 = map_to_local(Vector3i(run_end, 0, z_coord))
			var col := CollisionShape3D.new()
			col.shape = shape
			col.position = Vector3((start_local.x + end_local.x) * 0.5, center_y, start_local.z)
			wall_body.add_child(col)
			idx += 1
