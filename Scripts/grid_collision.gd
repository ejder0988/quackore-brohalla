extends GridMap

@export var wall_extra_height: float = 5.0   # En yüksek bloğun kaç birim üstüne kadar duvar çıksın
@export var fill_corners: bool = true        # Çapraz köşe boşluklarını da kapatır
@export var clear_ghost_cells: bool = true   # MeshLibrary'de olmayan hayalet blokları temizler
@export var optimize_box_colliders: bool = true # Düz küp ConcavePolygonShape3D şekillerini hızlı BoxShape3D'ye çevirir

@export_group("Zemin Anti-Tiling Materyali")
@export var apply_ground_detail_material: bool = true
@export var ground_detail_material: ShaderMaterial = preload("res://Resources/Materials/ground_detail_material.tres")


func _ready() -> void:
	if apply_ground_detail_material and ground_detail_material != null:
		_apply_ground_materials_in_place()
	if optimize_box_colliders:
		_optimize_library_colliders()
	_generate_boundary_walls()


## Zemin materyalini kütüphanedeki mesh'lerin üzerine doğrudan uygular.
## mesh_library'yi yeniden atamak GridMap'in zaten kurulmuş octant'larını yıkıp yeniden kurar;
## sahne change_scene ile yüklendiğinde bu Godot 4.8'de "Parameter mesh is null" hatası üretiyor.
## Mesh materyalini yerinde değiştirmek GridMap'i yeniden kurdurmaz. Değişiklik sadece bellekte
## olur, diskteki .meshlib/.tres dosyası değişmez.
func _apply_ground_materials_in_place() -> void:
	if mesh_library == null:
		return
	var material_cache: Dictionary = {}
	for id: int in mesh_library.get_item_list():
		var item_mesh: Mesh = mesh_library.get_item_mesh(id)
		if item_mesh == null:
			continue
		if item_mesh is PrimitiveMesh:
			var prim: PrimitiveMesh = item_mesh as PrimitiveMesh
			var prim_target: ShaderMaterial = _resolve_cached_ground_material(prim.material, material_cache)
			if prim_target != null and prim.material != prim_target:
				prim.material = prim_target
			continue
		for surf_idx: int in range(item_mesh.get_surface_count()):
			var orig_mat: Material = item_mesh.surface_get_material(surf_idx)
			var target_mat: ShaderMaterial = _resolve_cached_ground_material(orig_mat, material_cache)
			if target_mat != null and orig_mat != target_mat:
				item_mesh.surface_set_material(surf_idx, target_mat)


## Düz küp ConcavePolygonShape3D şekillerini BoxShape3D'ye çevirir. Kütüphane yalnızca
## gerçekten değiştirilecek bir şekil varsa kopyalanıp yeniden atanır (GridMap yeniden kurulur).
func _optimize_library_colliders() -> void:
	if mesh_library == null:
		return
	var box_shape_cache: Dictionary = {}
	var pending_shapes: Dictionary = {} # item id -> güncellenmiş şekil dizisi

	for id: int in mesh_library.get_item_list():
		var raw_shapes: Array = mesh_library.get_item_shapes(id)
		if raw_shapes.size() < 2:
			continue
		var updated_shapes: Array = raw_shapes.duplicate()
		var replaced_any: bool = false
		for i: int in range(0, updated_shapes.size(), 2):
			var shape_res: Shape3D = updated_shapes[i] as Shape3D
			if not (shape_res is ConcavePolygonShape3D):
				continue
			var box_info: Dictionary = _detect_axis_aligned_box(shape_res as ConcavePolygonShape3D)
			if not bool(box_info.get("is_box", false)):
				continue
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
			pending_shapes[id] = updated_shapes

	if pending_shapes.is_empty():
		return

	var runtime_lib: MeshLibrary = mesh_library.duplicate() as MeshLibrary
	if runtime_lib == null:
		return
	for id: int in pending_shapes:
		runtime_lib.set_item_shapes(id, pending_shapes[id] as Array)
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

	# 4. Sınır hücrelerini 2B açgözlü dikdörtgen birleştirme (X + Z) ile minimum BoxShape3D sayısına indir
	var wall_cells: Dictionary = {}
	var z_coords: Array[int] = []
	var z_seen: Dictionary = {}
	for col_xz: Vector2i in occupied_columns:
		for dir: Vector2i in directions:
			var neighbor_xz: Vector2i = col_xz + dir
			if occupied_columns.has(neighbor_xz) or wall_cells.has(neighbor_xz):
				continue
			wall_cells[neighbor_xz] = true
			if not z_seen.has(neighbor_xz.y):
				z_seen[neighbor_xz.y] = true
				z_coords.append(neighbor_xz.y)

	z_coords.sort()
	var rows_by_z: Dictionary = {}
	for cell_xz: Vector2i in wall_cells.keys():
		if not rows_by_z.has(cell_xz.y):
			rows_by_z[cell_xz.y] = []
		(rows_by_z[cell_xz.y] as Array).append(cell_xz.x)

	# Önce her Z satırındaki ardışık X şeritlerini çıkar, ardından ardışık Z'lerdeki aynı [x0, x1] şeritleri dikeyde birleştir
	var active_rects: Dictionary = {} # String "x0_x1" -> {x0, x1, z0, z1}
	var finished_rects: Array[Dictionary] = []

	for z_coord: int in z_coords:
		var x_list: Array = rows_by_z[z_coord] as Array
		x_list.sort()
		var row_keys: Dictionary = {}
		var idx: int = 0
		while idx < x_list.size():
			var run_start: int = int(x_list[idx])
			var run_end: int = run_start
			while idx + 1 < x_list.size() and int(x_list[idx + 1]) == run_end + 1:
				idx += 1
				run_end = int(x_list[idx])

			var rkey: String = "%d_%d" % [run_start, run_end]
			row_keys[rkey] = true
			if active_rects.has(rkey) and int((active_rects[rkey] as Dictionary)["z1"]) == z_coord - 1:
				(active_rects[rkey] as Dictionary)["z1"] = z_coord
			else:
				if active_rects.has(rkey):
					finished_rects.append(active_rects[rkey] as Dictionary)
				active_rects[rkey] = {"x0": run_start, "x1": run_end, "z0": z_coord, "z1": z_coord}
			idx += 1

		var to_close: Array[String] = []
		for k: Variant in active_rects.keys():
			var ks: String = String(k)
			if not row_keys.has(ks):
				finished_rects.append(active_rects[ks] as Dictionary)
				to_close.append(ks)
		for ks: String in to_close:
			active_rects.erase(ks)

	for k: Variant in active_rects.keys():
		finished_rects.append(active_rects[k] as Dictionary)

	var rect_shape_cache: Dictionary = {}
	for rect: Dictionary in finished_rects:
		var x0: int = int(rect["x0"])
		var x1: int = int(rect["x1"])
		var z0: int = int(rect["z0"])
		var z1: int = int(rect["z1"])
		var len_x: int = x1 - x0 + 1
		var len_z: int = z1 - z0 + 1
		var skey: String = "%d_%d" % [len_x, len_z]
		var shape: BoxShape3D = rect_shape_cache.get(skey) as BoxShape3D
		if shape == null:
			shape = BoxShape3D.new()
			shape.size = Vector3(cell_size.x * float(len_x), total_height, cell_size.z * float(len_z))
			rect_shape_cache[skey] = shape

		var start_local: Vector3 = map_to_local(Vector3i(x0, 0, z0))
		var end_local: Vector3 = map_to_local(Vector3i(x1, 0, z1))
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3((start_local.x + end_local.x) * 0.5, center_y, (start_local.z + end_local.z) * 0.5)
		wall_body.add_child(col)
