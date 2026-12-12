@tool
class_name IslandUndersideController
extends Node3D

## Modüler Ana Ada Alt Hacmi (IslandUnderside) Kontrolcüsü.
## Bir GridMap'i otomatik takip eder; hücre eklendiğinde, silindiğinde, taşındığında,
## ölçeklendiğinde veya çok katmanlı/girintili şekillere girdiğinde alt blokları,
## sarkan sarmaşıkları/buz sarkıtlarını ve kopan kaya parçacıklarını tam oturtarak yeniler.
## Hem SkyBackdrop alt düğümü olarak hem de tek başına herhangi bir sahnede kullanılabilir.

signal grid_footprint_changed(center: Vector3, radius: float)

enum BiomePreset {
	GRASSLAND = 0,
	RAINFOREST = 1,
	DESERT = 2,
	SNOW = 3,
}

const BACKDROP_FLOAT_SHADER: Shader = preload("res://Shaders/backdrop_float.gdshader")
const WIND_SWAY_OPAQUE_SHADER: Shader = preload("res://Shaders/wind_sway_opaque.gdshader")

const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

@export_tool_button("Ada Altını Yenile (Rebuild)") var btn_rebuild: Callable = rebuild

@export_group("GridMap Bağlantısı ve Otomatik Takip")
@export var grid_map_path: NodePath:
	set(value):
		grid_map_path = value
		if is_node_ready():
			_rebind_grid_map()
			rebuild()

## Editörde GridMap düzenlenirken (hücre boyama/silme, taşıma, ölçekleme) otomatik güncelle.
@export var auto_sync_in_editor: bool = true:
	set(value):
		auto_sync_in_editor = value
		if is_node_ready():
			_update_sync_process()

## Oyun çalışırken GridMap değişirse otomatik güncelle (varsayılan kapalı: çalışma zamanında sıfır tarama maliyeti).
@export var auto_sync_at_runtime: bool = false:
	set(value):
		auto_sync_at_runtime = value
		if is_node_ready():
			_rebind_grid_map()
			_update_sync_process()

@export_range(0.05, 1.0, 0.05, "suffix:s") var sync_check_interval: float = 0.25

@export_group("Görünüm ve Biyom")
@export var underside_enabled: bool = true:
	set(value):
		underside_enabled = value
		visible = value
		if is_node_ready():
			_update_sync_process()

@export var biome_preset: BiomePreset = BiomePreset.GRASSLAND:
	set(value):
		biome_preset = value
		if is_node_ready():
			rebuild()

## İsteğe bağlı özel tema kaynağı. Boş bırakılırsa biome_preset renkleri kullanılır.
@export var custom_theme: IslandUndersideTheme:
	set(value):
		if custom_theme != null and custom_theme.changed.is_connected(_on_theme_changed):
			custom_theme.changed.disconnect(_on_theme_changed)
		custom_theme = value
		if custom_theme != null and not custom_theme.changed.is_connected(_on_theme_changed):
			custom_theme.changed.connect(_on_theme_changed)
		if is_node_ready():
			rebuild()

@export_group("Geometri ve Detaylar")
@export_range(3, 14, 1) var underside_max_depth: int = 8:
	set(value):
		underside_max_depth = value
		if is_node_ready():
			rebuild()

@export var underside_hanging_vines: bool = true:
	set(value):
		underside_hanging_vines = value
		if is_node_ready():
			rebuild()

@export var underside_seed: int = 1337:
	set(value):
		underside_seed = value
		if is_node_ready():
			rebuild()

## Çok katmanlı (yüksekliği değişen) kenarlarda alt blokların komşu tabanına kadar
## uzanmasını sağlayarak havada kalan boşlukları önler.
@export var bridge_height_steps: bool = true:
	set(value):
		bridge_height_steps = value
		if is_node_ready():
			rebuild()

## Çok ince köprülerde veya küçük adacıklarda derinliği genişliğe göre orantılı kısar.
## Normal büyük haritalarda mevcut görünümü değiştirmez.
@export var proportional_small_islands: bool = true:
	set(value):
		proportional_small_islands = value
		if is_node_ready():
			rebuild()

var _underside_blocks: MultiMeshInstance3D = null
var _hanging_vines: MultiMeshInstance3D = null
var _edge_crumbs: MultiMeshInstance3D = null

var _underside_material: StandardMaterial3D = null
var _vine_material: ShaderMaterial = null
var _crumb_float_material: ShaderMaterial = null
var _unit_cube_mesh: ArrayMesh = null
var _vine_mesh: ArrayMesh = null

var _bound_grid_map: GridMap = null
var _external_grid_map: GridMap = null
var _bound_mesh_lib: MeshLibrary = null
var _last_grid_signature: String = ""
var _sync_timer: float = 0.0
var _rebuild_queued: bool = false

var _island_center: Vector3 = Vector3.ZERO
var _island_radius: float = 16.0


func _ready() -> void:
	visible = underside_enabled
	_ensure_child_nodes()
	_ensure_shared_materials()
	_rebind_grid_map()
	rebuild()
	_update_sync_process()


func _exit_tree() -> void:
	_unbind_grid_map()


func _process(delta: float) -> void:
	if not underside_enabled:
		return
	var is_editor: bool = Engine.is_editor_hint()
	if is_editor and not auto_sync_in_editor:
		return
	if not is_editor and not auto_sync_at_runtime:
		return

	_sync_timer += delta
	if _sync_timer < sync_check_interval:
		return
	_sync_timer = 0.0
	sync_if_grid_changed()


func _update_sync_process() -> void:
	var is_editor: bool = Engine.is_editor_hint()
	var should_poll: bool = underside_enabled and (
		(is_editor and auto_sync_in_editor)
		or (not is_editor and auto_sync_at_runtime)
	)
	set_process(should_poll)


## Dışarıdan (ör. SkyBackdropController) toplu ayar aktarımı için; tek seferde rebuild yapar.
func apply_config(
	p_grid_map: GridMap,
	p_biome_preset: int,
	p_enabled: bool,
	p_max_depth: int,
	p_hanging_vines: bool,
	p_seed: int,
	p_force_rebuild: bool = true
) -> void:
	_external_grid_map = p_grid_map
	biome_preset = p_biome_preset as BiomePreset
	underside_enabled = p_enabled
	visible = p_enabled
	underside_max_depth = p_max_depth
	underside_hanging_vines = p_hanging_vines
	underside_seed = p_seed
	if is_node_ready():
		_rebind_grid_map()
		if p_force_rebuild:
			rebuild()
		_update_sync_process()


func set_target_grid_map(gm: GridMap) -> void:
	if _external_grid_map == gm:
		return
	_external_grid_map = gm
	if is_node_ready():
		_rebind_grid_map()
		rebuild()


func get_island_center() -> Vector3:
	return _island_center


func get_island_radius() -> float:
	return _island_radius


func resolve_grid_map() -> GridMap:
	if is_instance_valid(_external_grid_map):
		return _external_grid_map
	if not grid_map_path.is_empty():
		var target: Node = get_node_or_null(grid_map_path)
		if target is GridMap:
			return target as GridMap
	# Kendi ebeveyninde veya bir üst ebeveyninde (SkyBackdrop -> LevelRoot) GridMap ara
	var ancestor: Node = get_parent()
	for _depth: int in range(3):
		if ancestor == null:
			break
		if ancestor is GridMap:
			return ancestor as GridMap
		for child: Node in ancestor.get_children():
			if child is GridMap:
				return child as GridMap
		ancestor = ancestor.get_parent()
	return null


func sync_if_grid_changed() -> bool:
	var grid_map: GridMap = resolve_grid_map()
	if grid_map != _bound_grid_map:
		_rebind_grid_map()
	var sig: String = _compute_grid_signature(grid_map)
	if sig != _last_grid_signature:
		rebuild()
		return true
	return false


func request_deferred_rebuild() -> void:
	if _rebuild_queued or not is_inside_tree():
		return
	_rebuild_queued = true
	call_deferred(&"_flush_deferred_rebuild")


func _flush_deferred_rebuild() -> void:
	_rebuild_queued = false
	if is_inside_tree():
		rebuild()


func _rebind_grid_map() -> void:
	var gm: GridMap = resolve_grid_map()
	if gm == _bound_grid_map and (gm == null or gm.mesh_library == _bound_mesh_lib):
		return
	_unbind_grid_map()
	_bound_grid_map = gm
	if _bound_grid_map != null:
		if _bound_grid_map.has_signal(&"changed") and not _bound_grid_map.is_connected(&"changed", _on_grid_map_changed):
			_bound_grid_map.connect(&"changed", _on_grid_map_changed)
		_bound_mesh_lib = _bound_grid_map.mesh_library
		if _bound_mesh_lib != null and not _bound_mesh_lib.changed.is_connected(_on_grid_map_changed):
			_bound_mesh_lib.changed.connect(_on_grid_map_changed)


func _unbind_grid_map() -> void:
	if is_instance_valid(_bound_grid_map):
		if _bound_grid_map.has_signal(&"changed") and _bound_grid_map.is_connected(&"changed", _on_grid_map_changed):
			_bound_grid_map.disconnect(&"changed", _on_grid_map_changed)
	if is_instance_valid(_bound_mesh_lib):
		if _bound_mesh_lib.changed.is_connected(_on_grid_map_changed):
			_bound_mesh_lib.changed.disconnect(_on_grid_map_changed)
	_bound_grid_map = null
	_bound_mesh_lib = null


func _on_grid_map_changed() -> void:
	if Engine.is_editor_hint() and not auto_sync_in_editor:
		return
	if not Engine.is_editor_hint() and not auto_sync_at_runtime:
		return
	request_deferred_rebuild()


func _on_theme_changed() -> void:
	request_deferred_rebuild()


func _ensure_child_nodes() -> void:
	_underside_blocks = get_node_or_null("UndersideBlocks") as MultiMeshInstance3D
	if _underside_blocks == null:
		_underside_blocks = MultiMeshInstance3D.new()
		_underside_blocks.name = "UndersideBlocks"
		add_child(_underside_blocks)

	_hanging_vines = get_node_or_null("HangingVines") as MultiMeshInstance3D
	if _hanging_vines == null:
		_hanging_vines = MultiMeshInstance3D.new()
		_hanging_vines.name = "HangingVines"
		add_child(_hanging_vines)

	_edge_crumbs = get_node_or_null("EdgeCrumbs") as MultiMeshInstance3D
	if _edge_crumbs == null:
		_edge_crumbs = MultiMeshInstance3D.new()
		_edge_crumbs.name = "EdgeCrumbs"
		add_child(_edge_crumbs)


func _ensure_shared_materials() -> void:
	if _underside_material == null:
		_underside_material = StandardMaterial3D.new()
		_underside_material.vertex_color_use_as_albedo = true
		_underside_material.roughness = 0.92
		_underside_material.metallic = 0.0
		_underside_material.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX

	if _vine_material == null:
		_vine_material = ShaderMaterial.new()
		_vine_material.shader = WIND_SWAY_OPAQUE_SHADER
		_vine_material.set_shader_parameter(&"use_global_wind", true)
		_vine_material.set_shader_parameter(&"wind_strength", 0.65)
		_vine_material.set_shader_parameter(&"use_uv_mask", true)
		_vine_material.set_shader_parameter(&"invert_uv_y", true)
		_vine_material.set_shader_parameter(&"sway_bend_power", 1.5)
		_vine_material.set_shader_parameter(&"roughness", 0.88)
		_vine_material.set_shader_parameter(&"specular", 0.10)

	if _crumb_float_material == null:
		_crumb_float_material = ShaderMaterial.new()
		_crumb_float_material.shader = BACKDROP_FLOAT_SHADER
		_crumb_float_material.set_shader_parameter(&"bob_speed", 0.85)
		_crumb_float_material.set_shader_parameter(&"bob_amplitude", 0.14)
		_crumb_float_material.set_shader_parameter(&"sway_tilt", 0.02)
		_crumb_float_material.set_shader_parameter(&"roughness", 0.92)
		_crumb_float_material.set_shader_parameter(&"specular", 0.10)
		_crumb_float_material.set_shader_parameter(&"atmospheric_tint_strength", 0.03)

	if _unit_cube_mesh == null:
		_unit_cube_mesh = _build_shaded_unit_cube_mesh()

	if _vine_mesh == null:
		_vine_mesh = _build_hanging_vine_mesh()


func _get_active_theme() -> IslandUndersideTheme:
	if custom_theme != null:
		return custom_theme
	return IslandUndersideTheme.create_preset(int(biome_preset))


func _get_valid_meshlib_ids(mesh_lib: MeshLibrary) -> Dictionary:
	var valid: Dictionary = {}
	for id: int in mesh_lib.get_item_list():
		if mesh_lib.get_item_mesh(id) != null:
			valid[id] = true
	return valid


func _compute_grid_signature(grid_map: GridMap) -> String:
	if grid_map == null or grid_map.mesh_library == null:
		return "none"
	var valid_ids: Dictionary = _get_valid_meshlib_ids(grid_map.mesh_library)
	var cells: Array[Vector3i] = grid_map.get_used_cells()
	var count: int = 0
	var xor_hash: int = 0
	var sum_hash: int = 0
	for cell: Vector3i in cells:
		var item_id: int = grid_map.get_cell_item(cell)
		if not valid_ids.has(item_id):
			continue
		count += 1
		var h: int = (cell.x * 73856093) ^ (cell.y * 19349663) ^ (cell.z * 83492791) ^ (item_id * 2654435761)
		xor_hash ^= h
		sum_hash = (sum_hash + h) & 0x7FFFFFFF

	var gm_t: Transform3D = grid_map.global_transform
	var self_t: Transform3D = global_transform
	var cs: Vector3 = grid_map.cell_size
	return "%d|%d|%d|%d|%d|%.3f,%.3f,%.3f|%.3f|%d%d%d|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f" % [
		grid_map.get_instance_id(),
		grid_map.mesh_library.get_instance_id(),
		count,
		xor_hash,
		sum_hash,
		cs.x, cs.y, cs.z,
		grid_map.cell_scale,
		int(grid_map.cell_center_x), int(grid_map.cell_center_y), int(grid_map.cell_center_z),
		gm_t.origin.x, gm_t.origin.y, gm_t.origin.z,
		gm_t.basis.x.length(), gm_t.basis.y.length(), gm_t.basis.z.length(),
		gm_t.basis.get_euler().x, gm_t.basis.get_euler().y, gm_t.basis.get_euler().z,
		self_t.origin.x, self_t.origin.y, self_t.origin.z,
		self_t.basis.get_euler().x, self_t.basis.get_euler().y, self_t.basis.get_euler().z,
	]


# ==============================================================================
# ANA OLUŞTURMA (REBUILD)
# ==============================================================================
func rebuild() -> void:
	if not is_inside_tree():
		return
	_ensure_child_nodes()
	_ensure_shared_materials()
	_rebind_grid_map()

	_underside_blocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_underside_blocks.layers = 1
	_underside_blocks.material_override = _underside_material

	_hanging_vines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hanging_vines.layers = 4
	_hanging_vines.material_override = _vine_material

	_edge_crumbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_edge_crumbs.layers = 1
	_edge_crumbs.extra_cull_margin = 4.0
	_edge_crumbs.material_override = _crumb_float_material

	var grid_map: GridMap = _bound_grid_map
	_last_grid_signature = _compute_grid_signature(grid_map)

	var col_min_y: Dictionary = {}       # Vector2i -> int
	var solid_grid_cells: Dictionary = {} # Vector3i -> true
	var cell_size := Vector3.ONE
	var grid_to_local := Transform3D.IDENTITY

	if grid_map != null and grid_map.mesh_library != null:
		cell_size = grid_map.cell_size
		grid_to_local = global_transform.affine_inverse() * grid_map.global_transform
		var valid_ids: Dictionary = _get_valid_meshlib_ids(grid_map.mesh_library)

		var min_x: float = INF
		var max_x: float = -INF
		var min_z: float = INF
		var max_z: float = -INF

		for cell: Vector3i in grid_map.get_used_cells():
			if not valid_ids.has(grid_map.get_cell_item(cell)):
				continue
			solid_grid_cells[cell] = true
			var key := Vector2i(cell.x, cell.z)
			if not col_min_y.has(key) or cell.y < int(col_min_y[key]):
				col_min_y[key] = cell.y
			var wp: Vector3 = grid_map.to_global(grid_map.map_to_local(cell))
			min_x = minf(min_x, wp.x)
			max_x = maxf(max_x, wp.x)
			min_z = minf(min_z, wp.z)
			max_z = maxf(max_z, wp.z)

		if not col_min_y.is_empty():
			var prev_center := _island_center
			var prev_radius := _island_radius
			_island_center = Vector3((min_x + max_x) * 0.5, 0.0, (min_z + max_z) * 0.5)
			var world_scale_x: float = grid_map.global_transform.basis.x.length()
			var world_scale_z: float = grid_map.global_transform.basis.z.length()
			var half_x: float = (max_x - min_x) * 0.5 + cell_size.x * world_scale_x * 0.5
			var half_z: float = (max_z - min_z) * 0.5 + cell_size.z * world_scale_z * 0.5
			_island_radius = maxf(8.0, sqrt(half_x * half_x + half_z * half_z) * 0.88)
			if not prev_center.is_equal_approx(_island_center) or absf(prev_radius - _island_radius) > 0.01:
				grid_footprint_changed.emit(_island_center, _island_radius)
	else:
		# Alt sahne tek başına açıldığında önizleme için küçük dairesel taban
		for gx: int in range(-4, 5):
			for gz: int in range(-4, 5):
				if gx * gx + gz * gz <= 18:
					col_min_y[Vector2i(gx, gz)] = -1
					solid_grid_cells[Vector3i(gx, -1, gz)] = true
		_island_center = global_position
		_island_radius = 6.0

	if col_min_y.is_empty():
		_underside_blocks.multimesh = null
		_hanging_vines.multimesh = null
		_edge_crumbs.multimesh = null
		return

	# 1. Bağlı ada bileşenlerini (connected components) ve kenar uzaklık haritasını (BFS) hesapla
	var edge_dist: Dictionary = {}        # Vector2i -> int
	var col_comp_max_dist: Dictionary = {} # Vector2i -> int
	var edge_columns: Array[Vector2i] = []
	var visited_comp: Dictionary = {}     # Vector2i -> true

	for start_col: Vector2i in col_min_y.keys():
		if visited_comp.has(start_col):
			continue
		var comp_cols: Array[Vector2i] = []
		var comp_queue: Array[Vector2i] = [start_col]
		visited_comp[start_col] = true
		var c_head: int = 0
		while c_head < comp_queue.size():
			var cur: Vector2i = comp_queue[c_head]
			c_head += 1
			comp_cols.append(cur)
			for d: Vector2i in CARDINAL_DIRS:
				var nxt: Vector2i = cur + d
				if col_min_y.has(nxt) and not visited_comp.has(nxt):
					visited_comp[nxt] = true
					comp_queue.append(nxt)

		# Bu bileşen için kenar BFS'i
		var bfs_queue: Array[Vector2i] = []
		for col: Vector2i in comp_cols:
			var is_edge: bool = false
			for d: Vector2i in CARDINAL_DIRS:
				if not col_min_y.has(col + d):
					is_edge = true
					break
			if is_edge:
				edge_dist[col] = 0
				bfs_queue.append(col)
				edge_columns.append(col)

		var head: int = 0
		var comp_max_dist: int = 1
		while head < bfs_queue.size():
			var cur: Vector2i = bfs_queue[head]
			head += 1
			var cur_d: int = int(edge_dist[cur])
			for d: Vector2i in CARDINAL_DIRS:
				var nxt: Vector2i = cur + d
				if col_min_y.has(nxt) and not edge_dist.has(nxt):
					var nd: int = cur_d + 1
					edge_dist[nxt] = nd
					if nd > comp_max_dist:
						comp_max_dist = nd
					bfs_queue.append(nxt)

		for col: Vector2i in comp_cols:
			col_comp_max_dist[col] = comp_max_dist

	# 2. Her sütun için organik sarkıt derinliği belirle (deterministic noise)
	var col_depth: Dictionary = {}
	var occupied_voxels: Dictionary = {} # Vector3i -> true
	var max_depth_f: float = float(maxi(2, underside_max_depth))

	for col: Vector2i in col_min_y.keys():
		var dist_i: int = int(edge_dist.get(col, 0))
		var comp_max: int = maxi(1, int(col_comp_max_dist.get(col, 1)))
		var dist_t: float = clampf(float(dist_i) / float(comp_max), 0.0, 1.0)
		var eff_max_depth: float = max_depth_f
		if proportional_small_islands:
			eff_max_depth = minf(max_depth_f, maxf(2.0, float(comp_max) * 1.45 + 1.0))

		var n_macro: float = _hash_wave_2d(float(col.x), float(col.y), underside_seed)
		var n_spire: float = _hash_wave_2d(float(col.x) * 1.9 + 13.7, float(col.y) * 1.9 - 7.3, underside_seed + 91)

		var depth_layers: int = 1
		if dist_i == 0:
			# Ada kenarı: 1-2 blokluk pürüzlü taş/toprak kabuğu
			depth_layers = 2 if n_macro > 0.56 else 1
		else:
			var taper: float = pow(dist_t, 0.82)
			var spire_boost: float = pow(maxf(0.0, n_spire - 0.35) / 0.65, 1.6) * 2.6 * dist_t
			var raw_depth: float = 1.0 + taper * (eff_max_depth - 1.0) * lerpf(0.62, 1.18, n_macro) + spire_boost
			depth_layers = clampi(int(round(raw_depth)), 1, int(ceil(eff_max_depth)) + 2)

		var base_y: int = int(col_min_y[col])
		# Çok katmanlı arazide yüksek basamakların altında kopukluk olmasını engelle
		if bridge_height_steps:
			var lowest_neighbor_y: int = base_y
			for d: Vector2i in CARDINAL_DIRS:
				var nb: Vector2i = col + d
				if col_min_y.has(nb):
					lowest_neighbor_y = mini(lowest_neighbor_y, int(col_min_y[nb]))
			var step_drop: int = base_y - lowest_neighbor_y
			if step_drop > 0:
				var min_bridge: int = mini(step_drop + 1, underside_max_depth + 4)
				depth_layers = maxi(depth_layers, min_bridge)

		col_depth[col] = depth_layers
		for step_y: int in range(1, depth_layers + 1):
			var v_pos := Vector3i(col.x, base_y - step_y, col.y)
			if not solid_grid_cells.has(v_pos):
				occupied_voxels[v_pos] = true

	# 3. Yüzey Kırpmalı Tek Birleşik ArrayMesh (Face-Culled Voxel Mesh):
	# Yalnızca dışa açık tek tek yüzleri üretir; gömülü üst ve iç yüzleri çizmez (~%70 daha az üçgen).
	var theme: IslandUndersideTheme = _get_active_theme()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var emitted_faces: int = 0
	var half_cell: Vector3 = cell_size * 0.5
	var grid_rot_normal: Basis = grid_to_local.basis.orthonormalized()

	var tint_top := Color(1.06, 1.05, 1.04, 1.0)
	var tint_side_x := Color(0.92 * 0.94, 0.91 * 0.94, 0.94 * 0.94, 1.0)
	var tint_side_z := Color(0.92 * 1.02, 0.91 * 1.02, 0.94 * 1.02, 1.0)
	var tint_bottom := Color(0.72, 0.70, 0.78, 1.0)

	var n_up: Vector3 = (grid_rot_normal * Vector3.UP).normalized()
	var n_down: Vector3 = (grid_rot_normal * Vector3.DOWN).normalized()
	var n_right: Vector3 = (grid_rot_normal * Vector3.RIGHT).normalized()
	var n_left: Vector3 = (grid_rot_normal * Vector3.LEFT).normalized()
	var n_back: Vector3 = (grid_rot_normal * Vector3.BACK).normalized()
	var n_forward: Vector3 = (grid_rot_normal * Vector3.FORWARD).normalized()

	for v_key: Vector3i in occupied_voxels.keys():
		var open_px: bool = not _is_voxel_filled(occupied_voxels, solid_grid_cells, Vector3i(v_key.x + 1, v_key.y, v_key.z))
		var open_nx: bool = not _is_voxel_filled(occupied_voxels, solid_grid_cells, Vector3i(v_key.x - 1, v_key.y, v_key.z))
		var open_pz: bool = not _is_voxel_filled(occupied_voxels, solid_grid_cells, Vector3i(v_key.x, v_key.y, v_key.z + 1))
		var open_nz: bool = not _is_voxel_filled(occupied_voxels, solid_grid_cells, Vector3i(v_key.x, v_key.y, v_key.z - 1))
		var open_ny: bool = not _is_voxel_filled(occupied_voxels, solid_grid_cells, Vector3i(v_key.x, v_key.y - 1, v_key.z))
		var open_py: bool = not _is_voxel_filled(occupied_voxels, solid_grid_cells, Vector3i(v_key.x, v_key.y + 1, v_key.z))
		if not (open_px or open_nx or open_pz or open_nz or open_ny or open_py):
			continue

		var col_key := Vector2i(v_key.x, v_key.z)
		var base_y: int = int(col_min_y[col_key])
		var below_idx: int = base_y - v_key.y
		var depth_t: float = clampf(float(below_idx - 1) / maxf(1.0, max_depth_f - 1.0), 0.0, 1.0)
		var jitter: float = _hash_2d_scalar(v_key.x * 31 + v_key.y * 17, v_key.z * 23, underside_seed)

		var c: Color
		if below_idx == 1:
			c = theme.color_soil_top.lerp(theme.color_soil_mid, jitter * 0.85)
		elif below_idx == 2:
			c = theme.color_soil_mid.lerp(theme.color_stone_deep, 0.45 + jitter * 0.45)
		else:
			c = theme.color_stone_deep.lerp(theme.color_stone_tip, depth_t * 0.75 + jitter * 0.25)
			if jitter > 0.80:
				c = c.lerp(theme.color_stone_accent, 0.45)

		var center: Vector3 = _cell_to_grid_local(grid_map, v_key)
		var x0: float = center.x - half_cell.x
		var x1: float = center.x + half_cell.x
		var y0: float = center.y - half_cell.y
		var y1: float = center.y + half_cell.y
		var z0: float = center.z - half_cell.z
		var z1: float = center.z + half_cell.z

		if open_py:
			var col_t := Color(c.r * tint_top.r, c.g * tint_top.g, c.b * tint_top.b, 1.0)
			_add_oriented_quad(st, grid_to_local * Vector3(x0, y1, z0), grid_to_local * Vector3(x1, y1, z0), grid_to_local * Vector3(x1, y1, z1), grid_to_local * Vector3(x0, y1, z1), n_up, col_t, 0.0, 0.0)
			emitted_faces += 1
		if open_ny:
			var col_b := Color(c.r * tint_bottom.r, c.g * tint_bottom.g, c.b * tint_bottom.b, 1.0)
			_add_oriented_quad(st, grid_to_local * Vector3(x0, y0, z1), grid_to_local * Vector3(x1, y0, z1), grid_to_local * Vector3(x1, y0, z0), grid_to_local * Vector3(x0, y0, z0), n_down, col_b, 1.0, 1.0)
			emitted_faces += 1
		if open_px:
			var col_sx := Color(c.r * tint_side_x.r, c.g * tint_side_x.g, c.b * tint_side_x.b, 1.0)
			_add_oriented_quad(st, grid_to_local * Vector3(x1, y1, z1), grid_to_local * Vector3(x1, y1, z0), grid_to_local * Vector3(x1, y0, z0), grid_to_local * Vector3(x1, y0, z1), n_right, col_sx, 0.0, 1.0)
			emitted_faces += 1
		if open_nx:
			var col_sx2 := Color(c.r * tint_side_x.r, c.g * tint_side_x.g, c.b * tint_side_x.b, 1.0)
			_add_oriented_quad(st, grid_to_local * Vector3(x0, y1, z0), grid_to_local * Vector3(x0, y1, z1), grid_to_local * Vector3(x0, y0, z1), grid_to_local * Vector3(x0, y0, z0), n_left, col_sx2, 0.0, 1.0)
			emitted_faces += 1
		if open_pz:
			var col_sz := Color(c.r * tint_side_z.r, c.g * tint_side_z.g, c.b * tint_side_z.b, 1.0)
			_add_oriented_quad(st, grid_to_local * Vector3(x0, y1, z1), grid_to_local * Vector3(x1, y1, z1), grid_to_local * Vector3(x1, y0, z1), grid_to_local * Vector3(x0, y0, z1), n_back, col_sz, 0.0, 1.0)
			emitted_faces += 1
		if open_nz:
			var col_sz2 := Color(c.r * tint_side_z.r, c.g * tint_side_z.g, c.b * tint_side_z.b, 1.0)
			_add_oriented_quad(st, grid_to_local * Vector3(x1, y1, z0), grid_to_local * Vector3(x0, y1, z0), grid_to_local * Vector3(x0, y0, z0), grid_to_local * Vector3(x1, y0, z0), n_forward, col_sz2, 0.0, 1.0)
			emitted_faces += 1

	if emitted_faces == 0:
		_underside_blocks.multimesh = null
	else:
		var merged_mesh: ArrayMesh = st.commit()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = false
		mm.mesh = merged_mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		_underside_blocks.multimesh = mm

	# 4. Ada kenarlarından sarkan stilize sarmaşıklar ve kopan küçük kaya parçacıkları
	var rng := RandomNumberGenerator.new()
	rng.seed = underside_seed + 404
	_rebuild_edge_details(grid_map, grid_to_local, cell_size, col_min_y, col_depth, edge_columns, theme, rng)


func _is_voxel_filled(occupied: Dictionary, grid_cells: Dictionary, pos: Vector3i) -> bool:
	return occupied.has(pos) or grid_cells.has(pos)


func _cell_to_grid_local(grid_map: GridMap, cell: Vector3i) -> Vector3:
	if grid_map != null:
		return grid_map.map_to_local(cell)
	return Vector3(float(cell.x) + 0.5, float(cell.y) + 0.5, float(cell.z) + 0.5)


func _rebuild_edge_details(
	grid_map: GridMap,
	grid_to_local: Transform3D,
	cell_size: Vector3,
	col_min_y: Dictionary,
	col_depth: Dictionary,
	edge_columns: Array[Vector2i],
	theme: IslandUndersideTheme,
	rng: RandomNumberGenerator
) -> void:
	if edge_columns.is_empty():
		_hanging_vines.multimesh = null
		_edge_crumbs.multimesh = null
		return

	# Her kenar sütunu için gerçek açık komşu yüzlerini (true outward face normals) hesapla.
	# Böylece girintili çıkıntılı, L-şekilli, köprülü veya çok adalı haritalarda sarmaşık ve
	# kaya parçacıkları asla toprağın içine gömülmez, her zaman açık kenardan dışarı bakar.
	var edge_entries: Array[Dictionary] = []
	for col: Vector2i in edge_columns:
		var base_y: int = int(col_min_y[col])
		var cell_local: Vector3 = _cell_to_grid_local(grid_map, Vector3i(col.x, base_y, col.y))
		var world_pos: Vector3 = grid_map.to_global(cell_local) if grid_map != null else to_global(cell_local)

		var open_dirs: Array[Vector2i] = []
		var outward_sum := Vector2.ZERO
		for d: Vector2i in CARDINAL_DIRS:
			if not col_min_y.has(col + d):
				open_dirs.append(d)
				outward_sum += Vector2(float(d.x), float(d.y))

		var outward_grid: Vector2
		if outward_sum.length_squared() > 0.001:
			outward_grid = outward_sum.normalized()
		elif not open_dirs.is_empty():
			var d0: Vector2i = open_dirs[0]
			outward_grid = Vector2(float(d0.x), float(d0.y))
		else:
			var rel_fallback := Vector2(world_pos.x - _island_center.x, world_pos.z - _island_center.z)
			outward_grid = rel_fallback.normalized() if rel_fallback.length_squared() > 0.001 else Vector2(1.0, 0.0)

		var rel := Vector2(world_pos.x - _island_center.x, world_pos.z - _island_center.z)
		edge_entries.append({
			"col": col,
			"cell_local": cell_local,
			"angle": atan2(rel.y, rel.x),
			"open_dirs": open_dirs,
			"outward_grid": outward_grid,
		})

	edge_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ang_a: float = float(a["angle"])
		var ang_b: float = float(b["angle"])
		if not is_equal_approx(ang_a, ang_b):
			return ang_a < ang_b
		var ca: Vector2i = a["col"] as Vector2i
		var cb: Vector2i = b["col"] as Vector2i
		return ca.x < cb.x if ca.x != cb.x else ca.y < cb.y
	)

	var grid_rot_scale: Basis = grid_to_local.basis
	var avg_cell_xz: float = (cell_size.x + cell_size.z) * 0.5
	var cell_scale_y: float = cell_size.y

	# A) Sarkan Sarmaşıklar / Kar biyomunda buz sarkıtları
	if not underside_hanging_vines or not theme.allow_hanging_vines or theme.vine_cluster_count <= 0:
		_hanging_vines.multimesh = null
	else:
		var vine_xforms: Array[Transform3D] = []
		var vine_colors: Array[Color] = []
		var total_edges: int = edge_entries.size()
		var cluster_count: int = mini(theme.vine_cluster_count, total_edges)
		var start_idx: int = rng.randi_range(0, maxi(0, total_edges - 1))

		for c_idx: int in range(cluster_count):
			var anchor_idx: int = (start_idx + int(round(float(c_idx) * float(total_edges) / float(cluster_count)))) % total_edges
			var vines_in_cluster: int = rng.randi_range(
				mini(theme.vines_per_cluster_min, theme.vines_per_cluster_max),
				maxi(theme.vines_per_cluster_min, theme.vines_per_cluster_max)
			)
			for v_i: int in range(vines_in_cluster):
				var pick_idx: int = posmod(anchor_idx + (v_i - 1) * 2, total_edges)
				var entry: Dictionary = edge_entries[pick_idx]
				var cell_local: Vector3 = entry["cell_local"] as Vector3
				var open_dirs: Array[Vector2i] = entry["open_dirs"] as Array[Vector2i]

				# Açık bir dış yüz seçip sarmaşığı tam o yüzün alt kenarına oturt
				var face_dir: Vector2i = open_dirs[rng.randi_range(0, open_dirs.size() - 1)] if not open_dirs.is_empty() else Vector2i(1, 0)
				var attach_grid := Vector3(
					cell_local.x + float(face_dir.x) * (cell_size.x * 0.50),
					cell_local.y - cell_size.y * 0.32,
					cell_local.z + float(face_dir.y) * (cell_size.z * 0.50)
				)
				var local_p: Vector3 = grid_to_local * attach_grid
				var len_scale: float = rng.randf_range(theme.vine_length_min, theme.vine_length_max) * cell_scale_y
				var thick_scale: float = rng.randf_range(theme.vine_thickness_min, theme.vine_thickness_max) * avg_cell_xz
				var basis: Basis = grid_rot_scale * Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(thick_scale, len_scale, thick_scale))
				vine_xforms.append(Transform3D(basis, local_p))
				vine_colors.append(theme.vine_color_a.lerp(theme.vine_color_b, rng.randf()))

		var v_mm := MultiMesh.new()
		v_mm.transform_format = MultiMesh.TRANSFORM_3D
		v_mm.use_colors = true
		v_mm.mesh = _vine_mesh
		v_mm.instance_count = vine_xforms.size()
		for i: int in range(vine_xforms.size()):
			v_mm.set_instance_transform(i, vine_xforms[i])
			v_mm.set_instance_color(i, vine_colors[i])
		_hanging_vines.multimesh = v_mm

	# B) Ada kenarı ve altından kopup havada süzülen minik kaya parçacıkları
	var crumb_count: int = mini(theme.max_edge_crumbs, edge_entries.size())
	if crumb_count <= 0:
		_edge_crumbs.multimesh = null
	else:
		var crumb_xforms: Array[Transform3D] = []
		var crumb_custom: Array[Color] = []
		var step: int = maxi(1, edge_entries.size() / maxi(1, crumb_count))

		for i: int in range(crumb_count):
			var idx: int = (i * step + rng.randi_range(0, step - 1)) % edge_entries.size()
			var entry: Dictionary = edge_entries[idx]
			var col: Vector2i = entry["col"] as Vector2i
			var cell_local: Vector3 = entry["cell_local"] as Vector3
			var out_dir: Vector2 = entry["outward_grid"] as Vector2
			var col_d: int = int(col_depth.get(col, 1))

			var crumb_grid := Vector3(
				cell_local.x + out_dir.x * rng.randf_range(0.65, 2.2) * cell_size.x,
				cell_local.y - float(col_d) * cell_size.y - rng.randf_range(0.7, 2.8) * cell_size.y,
				cell_local.z + out_dir.y * rng.randf_range(0.65, 2.2) * cell_size.z
			)
			var local_p: Vector3 = grid_to_local * crumb_grid
			var sc: float = rng.randf_range(0.28, 0.62) * avg_cell_xz
			var basis: Basis = grid_rot_scale * Basis.from_euler(Vector3(
				rng.randf_range(-0.35, 0.35),
				rng.randf_range(0.0, TAU),
				rng.randf_range(-0.35, 0.35)
			)).scaled(Vector3(sc, sc * rng.randf_range(0.8, 1.35), sc))
			crumb_xforms.append(Transform3D(basis, local_p))
			crumb_custom.append(Color(rng.randf(), rng.randf_range(0.65, 1.35), rng.randf_range(0.75, 1.25), 0.0))

		var c_mm := MultiMesh.new()
		c_mm.transform_format = MultiMesh.TRANSFORM_3D
		c_mm.use_custom_data = true
		c_mm.mesh = _build_shard_mesh(theme)
		c_mm.instance_count = crumb_xforms.size()
		for i: int in range(crumb_xforms.size()):
			c_mm.set_instance_transform(i, crumb_xforms[i])
			c_mm.set_instance_custom_data(i, crumb_custom[i])
		_edge_crumbs.multimesh = c_mm


# ==============================================================================
# PROSEDÜREL MESH ÜRETİCİLERİ (MEVCUT VOXEL GÖRÜNÜMÜ KORUNUR)
# ==============================================================================
func _build_shaded_unit_cube_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_voxel_box(
		st,
		Vector3.ZERO,
		Vector3.ONE,
		Color(1.06, 1.05, 1.04, 1.0),
		Color(0.92, 0.91, 0.94, 1.0),
		Color(0.72, 0.70, 0.78, 1.0)
	)
	return st.commit()


func _build_shard_mesh(theme: IslandUndersideTheme) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_voxel_box(st, Vector3.ZERO, Vector3(0.72, 0.68, 0.66), theme.crumb_top, theme.crumb_side, theme.crumb_bottom)
	_add_voxel_box(st, Vector3(0.14, -0.46, -0.06), Vector3(0.42, 0.44, 0.40), theme.crumb_top, theme.crumb_side, theme.crumb_bottom)
	return st.commit()


func _build_hanging_vine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Üst kök UV.y = 0.0 (sabit), alt uç UV.y = 1.0 (wind_sway_opaque invert_uv_y = true ile sallanır)
	var segments: Array[Dictionary] = [
		{"pos": Vector3(0.00, -0.25, 0.00), "size": Vector3(0.16, 0.50, 0.16), "uv0": 0.00, "uv1": 0.22, "c": Color(0.74, 0.84, 0.72, 1.0)},
		{"pos": Vector3(0.04, -0.76, 0.02), "size": Vector3(0.14, 0.54, 0.14), "uv0": 0.22, "uv1": 0.46, "c": Color(0.84, 0.92, 0.80, 1.0)},
		{"pos": Vector3(-0.02, -1.28, -0.02), "size": Vector3(0.13, 0.54, 0.13), "uv0": 0.46, "uv1": 0.72, "c": Color(0.92, 0.98, 0.86, 1.0)},
		{"pos": Vector3(0.03, -1.78, 0.02), "size": Vector3(0.10, 0.48, 0.10), "uv0": 0.72, "uv1": 1.00, "c": Color(1.02, 1.05, 0.94, 1.0)},
		{"pos": Vector3(0.14, -0.68, 0.02), "size": Vector3(0.14, 0.14, 0.10), "uv0": 0.35, "uv1": 0.45, "c": Color(0.96, 1.02, 0.88, 1.0)},
		{"pos": Vector3(-0.13, -1.22, -0.02), "size": Vector3(0.14, 0.14, 0.10), "uv0": 0.60, "uv1": 0.72, "c": Color(1.00, 1.04, 0.90, 1.0)}
	]

	for seg: Dictionary in segments:
		var c: Color = seg["c"] as Color
		_add_voxel_box(
			st,
			seg["pos"] as Vector3,
			seg["size"] as Vector3,
			c,
			_scale_rgb(c, 0.92),
			_scale_rgb(c, 0.78),
			float(seg["uv0"]),
			float(seg["uv1"])
		)

	return st.commit()


func _add_voxel_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	col_top: Color,
	col_side: Color,
	col_bottom: Color,
	uv_y_top: float = 0.0,
	uv_y_bottom: float = 1.0
) -> void:
	var h: Vector3 = size * 0.5
	var x0: float = center.x - h.x
	var x1: float = center.x + h.x
	var y0: float = center.y - h.y
	var y1: float = center.y + h.y
	var z0: float = center.z - h.z
	var z1: float = center.z + h.z

	var side_x: Color = _scale_rgb(col_side, 0.94)
	var side_z: Color = _scale_rgb(col_side, 1.02)

	_add_oriented_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col_top, uv_y_top, uv_y_top)
	_add_oriented_quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, col_bottom, uv_y_bottom, uv_y_bottom)
	_add_oriented_quad(st, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.RIGHT, side_x, uv_y_top, uv_y_bottom)
	_add_oriented_quad(st, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3.LEFT, side_x, uv_y_top, uv_y_bottom)
	_add_oriented_quad(st, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.BACK, side_z, uv_y_top, uv_y_bottom)
	_add_oriented_quad(st, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3.FORWARD, side_z, uv_y_top, uv_y_bottom)


func _add_oriented_quad(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	normal: Vector3,
	color: Color,
	uv_top: float,
	uv_bot: float
) -> void:
	var u0 := Vector2(0.0, uv_top)
	var u1 := Vector2(1.0, uv_top)
	var u2 := Vector2(1.0, uv_bot)
	var u3 := Vector2(0.0, uv_bot)

	if (p2 - p0).cross(p1 - p0).dot(normal) >= 0.0:
		st.set_normal(normal); st.set_color(color)
		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u1); st.add_vertex(p1)
		st.set_uv(u2); st.add_vertex(p2)

		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u2); st.add_vertex(p2)
		st.set_uv(u3); st.add_vertex(p3)
	else:
		st.set_normal(normal); st.set_color(color)
		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u2); st.add_vertex(p2)
		st.set_uv(u1); st.add_vertex(p1)

		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u3); st.add_vertex(p3)
		st.set_uv(u2); st.add_vertex(p2)


func _hash_wave_2d(x: float, z: float, seed_val: int) -> float:
	var s: float = float(seed_val % 997) * 0.173
	var v1: float = sin(x * 0.34 + s) * cos(z * 0.31 - s * 0.7)
	var v2: float = sin((x * 0.67 - z * 0.59) + s * 1.3) * 0.55
	var v3: float = cos((x * 0.21 + z * 0.73) - s * 0.4) * 0.35
	return clampf((v1 + v2 + v3) * 0.32 + 0.5, 0.0, 1.0)


func _scale_rgb(c: Color, factor: float) -> Color:
	return Color(c.r * factor, c.g * factor, c.b * factor, 1.0)


func _hash_2d_scalar(ix: int, iz: int, seed_val: int) -> float:
	var h: int = (ix * 374761393 + iz * 668265263 + seed_val * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 127412617) & 0x7FFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0
