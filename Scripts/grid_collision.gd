extends GridMap

@export var wall_extra_height: float = 5.0   # En yüksek bloğun kaç birim üstüne kadar duvar çıksın
@export var fill_corners: bool = true        # Çapraz köşe boşluklarını da kapatır
@export var clear_ghost_cells: bool = true   # MeshLibrary'de olmayan hayalet blokları temizler

func _ready() -> void:
	_generate_boundary_walls()

func _generate_boundary_walls() -> void:
	if not mesh_library:
		return

	# 1. MeshLibrary içinde gerçekten var olan ve mesh'i bulunan ID'leri topla
	var valid_item_ids: Dictionary = {}
	for id in mesh_library.get_item_list():
		if mesh_library.get_item_mesh(id) != null:
			valid_item_ids[id] = true

	# 2. Sadece geçerli blokları al, hayalet (ID 0 / ID 1 gibi) hücreleri ele
	var occupied_columns: Dictionary = {}
	var has_valid_cell: bool = false
	var min_y: int = 0
	var max_y: int = 0
	var ghost_count: int = 0

	for cell in get_used_cells():
		var item_id := get_cell_item(cell)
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

	# 3. Duvar yüksekliğini ve şeklini oluştur
	var wall_body := StaticBody3D.new()
	wall_body.name = "AutoBoundaryWalls"
	add_child(wall_body)

	var bottom_y: float = map_to_local(Vector3i(0, min_y, 0)).y - cell_size.y
	var top_y: float = map_to_local(Vector3i(0, max_y, 0)).y + cell_size.y + wall_extra_height
	var total_height: float = top_y - bottom_y
	var center_y: float = (bottom_y + top_y) * 0.5

	var wall_shape := BoxShape3D.new()
	wall_shape.size = Vector3(cell_size.x, total_height, cell_size.z)

	var directions: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0),
		Vector2i(0, 1), Vector2i(0, -1)
	]
	if fill_corners:
		directions.append_array([
			Vector2i(1, 1), Vector2i(1, -1),
			Vector2i(-1, 1), Vector2i(-1, -1)
		])

	var added_walls: Dictionary = {}

	# 4. Sadece gerçek blokların etrafındaki boş hücrelere duvar koy
	for col_xz in occupied_columns:
		for dir in directions:
			var neighbor_xz: Vector2i = col_xz + dir
			if occupied_columns.has(neighbor_xz) or added_walls.has(neighbor_xz):
				continue

			added_walls[neighbor_xz] = true

			var col := CollisionShape3D.new()
			col.shape = wall_shape
			var local_pos := map_to_local(Vector3i(neighbor_xz.x, 0, neighbor_xz.y))
			col.position = Vector3(local_pos.x, center_y, local_pos.z)
			wall_body.add_child(col)
