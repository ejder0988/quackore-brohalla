@tool
class_name PropScatterer
extends MultiMeshInstance3D

## Performanslı MultiMeshInstance3D tabanlı çimen, taş ve küçük çevre objesi dağıtım aracı.
## Editörde Inspector'daki "Dağıtımı Yenile (Scatter)" düğmesiyle tek tıkla çalışır.

enum BuiltinMeshType {
	GRASS_TUFT,
	SMALL_PEBBLE,
	WILDFLOWER,
	MUSHROOM,
	TROPICAL_FERN,
	CACTUS_MINI,
	DRY_SHRUB,
	SANDSTONE_ROCK,
	SNOW_CRYSTAL,
	FROST_SHRUB
}

const WIND_SHADER_ALPHA: Shader = preload("res://Shaders/wind_sway.gdshader")
const WIND_SHADER_OPAQUE: Shader = preload("res://Shaders/wind_sway_opaque.gdshader")

@export_tool_button("Dağıtımı Yenile (Scatter)") var btn_scatter: Callable = scatter
@export_tool_button("Temizle (Clear)") var btn_clear: Callable = clear_scatter

@export_group("Obje ve Görünüm")
@export var builtin_mesh_type: BuiltinMeshType = BuiltinMeshType.GRASS_TUFT
## Kendi 3D modelinizi (Mesh) buraya sürükleyerek prosedürel mesh'i değiştirebilirsiniz.
@export var custom_mesh: Mesh = null
## Kendi özel materyalinizi atamak için (boşsa otomatik wind_sway / standart materyal üretilir).
@export var custom_material_override: Material = null
## Kendi piksel-art bitki/çiçek PNG dokunuzu atayın (wind_sway shader'ına otomatik bağlanır).
@export var custom_albedo_texture: Texture2D = null
@export var apply_wind_shader: bool = true
@export_range(0.0, 2.5, 0.05) var wind_strength_multiplier: float = 1.0
@export var color_a: Color = Color(0.44, 0.70, 0.27, 1.0)
@export var color_b: Color = Color(0.68, 0.84, 0.34, 1.0)
@export var prop_cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

@export_group("Dağıtım Alanı ve Kümeleme")
@export var generate_on_ready: bool = true
@export var grid_map_path: NodePath
@export var use_grid_map_bounds: bool = true
@export var area_size: Vector2 = Vector2(26.0, 26.0)
@export_range(1, 1500, 1) var instance_count: int = 160
@export var scatter_seed: int = 1337
@export var use_clusters: bool = true
@export_range(1, 60, 1) var cluster_count: int = 18
@export_range(0.5, 10.0, 0.1) var cluster_radius: float = 2.4
@export_range(0.0, 2.0, 0.05) var min_spacing: float = 0.28
## Açıkken objeleri yükseklik farkı / kenar basamaklarının yanına yoğunlaştırır (verticality detayı).
@export var prefer_height_edges: bool = false

@export_group("Rastgelelik ve Zemin Algılama")
@export_range(0.2, 3.0, 0.02) var scale_min: float = 0.75
@export_range(0.2, 3.0, 0.02) var scale_max: float = 1.28
@export var random_y_rotation: bool = true
@export_range(0.0, 25.0, 0.5) var max_tilt_degrees: float = 7.0
@export_range(-0.2, 0.5, 0.01) var surface_y_offset: float = 0.0
@export_flags_3d_physics var ground_collision_mask: int = 1
@export_range(0.0, 60.0, 1.0) var max_slope_degrees: float = 30.0
@export var raycast_start_height: float = 20.0
@export var raycast_length: float = 50.0

@export_group("Dışlama (Yol / Engel Koruması)")
## Bu gruba eklenen tüm Node3D'lerin etrafına prop yerleştirilmez (meta "exclusion_radius" ile özelleştirilebilir).
@export var exclusion_group_name: StringName = &"scatter_exclusion"
@export var exclusion_nodes: Array[NodePath] = []
@export_range(0.2, 12.0, 0.1) var default_exclusion_radius: float = 1.9
@export_range(0.0, 0.45, 0.02) var block_edge_margin: float = 0.14

var _last_placed_positions: Array[Vector3] = []


func get_last_placed_positions() -> Array[Vector3]:
	return _last_placed_positions


func _ready() -> void:
	# Render Layer 3 (Foliage & Props) -> Decal'ler (Layer 1) bitkilerin üzerine yansımaz.
	layers = 4
	cast_shadow = prop_cast_shadow
	if not Engine.is_editor_hint() and generate_on_ready:
		if multimesh == null or multimesh.instance_count == 0:
			call_deferred("scatter")


func clear_scatter() -> void:
	if multimesh != null:
		multimesh.instance_count = 0


func scatter() -> void:
	if not is_inside_tree():
		return

	layers = 4
	cast_shadow = prop_cast_shadow

	var rng := RandomNumberGenerator.new()
	rng.seed = scatter_seed

	var grid_map: GridMap = _resolve_grid_map()
	var grid_surface_cache: Dictionary = _build_grid_surface_cache(grid_map)
	var exclusions: Array[Dictionary] = _collect_exclusions()

	var min_x: float = global_position.x - area_size.x * 0.5
	var max_x: float = global_position.x + area_size.x * 0.5
	var min_z: float = global_position.z - area_size.y * 0.5
	var max_z: float = global_position.z + area_size.y * 0.5

	var valid_cells_world: Array[Vector3] = []
	var edge_cells_world: Array[Vector3] = []

	if not grid_surface_cache.is_empty():
		var g_min_x: float = INF
		var g_max_x: float = -INF
		var g_min_z: float = INF
		var g_max_z: float = -INF

		for col_key: Vector2i in grid_surface_cache.keys():
			var cell_info: Dictionary = grid_surface_cache[col_key] as Dictionary
			var top_world: Vector3 = cell_info["top_world"] as Vector3
			valid_cells_world.append(top_world)
			if bool(cell_info["is_edge"]):
				edge_cells_world.append(top_world)
			g_min_x = minf(g_min_x, top_world.x)
			g_max_x = maxf(g_max_x, top_world.x)
			g_min_z = minf(g_min_z, top_world.z)
			g_max_z = maxf(g_max_z, top_world.z)

		if use_grid_map_bounds:
			min_x = g_min_x
			max_x = g_max_x
			min_z = g_min_z
			max_z = g_max_z

	# Doğal küme merkezlerini belirle
	var cluster_centers: Array[Vector3] = []
	var source_pool: Array[Vector3] = (
		edge_cells_world
		if (prefer_height_edges and not edge_cells_world.is_empty())
		else valid_cells_world
	)

	if use_clusters:
		for _c: int in range(maxi(1, cluster_count)):
			if not source_pool.is_empty():
				var pick: Vector3 = source_pool[rng.randi_range(0, source_pool.size() - 1)]
				cluster_centers.append(pick)
			else:
				cluster_centers.append(Vector3(
					rng.randf_range(min_x, max_x),
					global_position.y,
					rng.randf_range(min_z, max_z)
				))

	var space_state: PhysicsDirectSpaceState3D = null
	if grid_surface_cache.is_empty() and get_world_3d() != null:
		space_state = get_world_3d().direct_space_state
	var placed_transforms: Array[Transform3D] = []
	var placed_colors: Array[Color] = []
	var placed_positions: Array[Vector3] = []
	var spatial_grid: Dictionary = {}
	var spatial_cell_size: float = maxf(0.25, min_spacing)

	var max_attempts: int = maxi(instance_count * 7, 120)
	var min_spacing_sq: float = min_spacing * min_spacing
	var min_normal_y: float = cos(deg_to_rad(max_slope_degrees))

	for _attempt: int in range(max_attempts):
		if placed_transforms.size() >= instance_count:
			break

		var sample_xz: Vector2
		if prefer_height_edges and not edge_cells_world.is_empty() and rng.randf() < 0.82:
			var edge_cell: Vector3 = edge_cells_world[rng.randi_range(0, edge_cells_world.size() - 1)]
			var jitter: float = maxf(0.05, 0.45 - block_edge_margin)
			sample_xz = Vector2(
				edge_cell.x + rng.randf_range(-jitter, jitter),
				edge_cell.z + rng.randf_range(-jitter, jitter)
			)
		elif use_clusters and not cluster_centers.is_empty() and rng.randf() < 0.80:
			var center: Vector3 = cluster_centers[rng.randi_range(0, cluster_centers.size() - 1)]
			var angle: float = rng.randf_range(0.0, TAU)
			var radius: float = cluster_radius * sqrt(rng.randf())
			sample_xz = Vector2(center.x + cos(angle) * radius, center.z + sin(angle) * radius)
		else:
			sample_xz = Vector2(rng.randf_range(min_x, max_x), rng.randf_range(min_z, max_z))

		if _is_inside_exclusion(sample_xz, exclusions):
			continue

		var hit_result: Dictionary = _sample_ground_surface(sample_xz, space_state, grid_map, grid_surface_cache, min_normal_y)
		if not bool(hit_result.get("hit", false)):
			continue

		var hit_pos: Vector3 = hit_result["position"] as Vector3
		var hit_normal: Vector3 = hit_result["normal"] as Vector3

		if min_spacing > 0.001 and _is_too_close_hashed(hit_pos, spatial_grid, spatial_cell_size, min_spacing_sq):
			continue

		placed_positions.append(hit_pos)
		_insert_spatial_hash(hit_pos, spatial_grid, spatial_cell_size)

		var local_pos: Vector3 = to_local(hit_pos + Vector3(0.0, surface_y_offset, 0.0))
		var basis: Basis = _build_instance_basis(rng, hit_normal)
		placed_transforms.append(Transform3D(basis, local_pos))
		placed_colors.append(color_a.lerp(color_b, rng.randf()))

	var target_mesh: Mesh = _resolve_prop_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = target_mesh
	mm.instance_count = placed_transforms.size()

	for i: int in range(placed_transforms.size()):
		mm.set_instance_transform(i, placed_transforms[i])
		mm.set_instance_color(i, placed_colors[i])

	multimesh = mm
	material_override = _resolve_prop_material()
	_last_placed_positions = placed_positions


func _sample_ground_surface(
	sample_xz: Vector2,
	space_state: PhysicsDirectSpaceState3D,
	grid_map: GridMap,
	grid_cache: Dictionary,
	min_normal_y: float
) -> Dictionary:
	# 1. Hızlı O(1) GridMap üst yüzey önbelleği (açılışta binlerce fizik raycast'ini önler)
	if grid_map != null and not grid_cache.is_empty():
		var local_probe: Vector3 = grid_map.to_local(Vector3(sample_xz.x, 0.0, sample_xz.y))
		var col_x: int = int(floor(local_probe.x / maxf(0.01, grid_map.cell_size.x)))
		var col_z: int = int(floor(local_probe.z / maxf(0.01, grid_map.cell_size.z)))
		var col_key := Vector2i(col_x, col_z)
		if grid_cache.has(col_key):
			var info: Dictionary = grid_cache[col_key] as Dictionary
			var top_world: Vector3 = info["top_world"] as Vector3
			var half_x: float = grid_map.cell_size.x * 0.5 - block_edge_margin
			var half_z: float = grid_map.cell_size.z * 0.5 - block_edge_margin
			if absf(sample_xz.x - top_world.x) <= maxf(0.05, half_x) and absf(sample_xz.y - top_world.z) <= maxf(0.05, half_z):
				return {
					"hit": true,
					"position": Vector3(sample_xz.x, top_world.y, sample_xz.y),
					"normal": Vector3.UP
				}
		return {"hit": false}

	# 2. Yedek: GridMap olmayan özel terrain mesh'leri için fizik raycast
	if space_state != null:
		var from_pt := Vector3(sample_xz.x, global_position.y + raycast_start_height, sample_xz.y)
		var to_pt := Vector3(sample_xz.x, from_pt.y - raycast_length, sample_xz.y)
		var query := PhysicsRayQueryParameters3D.create(from_pt, to_pt, ground_collision_mask)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit: Dictionary = space_state.intersect_ray(query)
		if not hit.is_empty():
			var n: Vector3 = hit["normal"] as Vector3
			if n.y >= min_normal_y:
				var p: Vector3 = hit["position"] as Vector3
				if _passes_grid_margin(p, grid_map, grid_cache):
					return {"hit": true, "position": p, "normal": n}
			return {"hit": false}

	return {"hit": false}


func _passes_grid_margin(world_pos: Vector3, grid_map: GridMap, grid_cache: Dictionary) -> bool:
	if grid_map == null or grid_cache.is_empty() or block_edge_margin <= 0.001:
		return true
	var local_p: Vector3 = grid_map.to_local(world_pos)
	var col_x: int = int(floor(local_p.x / maxf(0.01, grid_map.cell_size.x)))
	var col_z: int = int(floor(local_p.z / maxf(0.01, grid_map.cell_size.z)))
	var col_key := Vector2i(col_x, col_z)
	if not grid_cache.has(col_key):
		return true
	var info: Dictionary = grid_cache[col_key] as Dictionary
	var top_world: Vector3 = info["top_world"] as Vector3
	var half_x: float = grid_map.cell_size.x * 0.5 - block_edge_margin
	var half_z: float = grid_map.cell_size.z * 0.5 - block_edge_margin
	return absf(world_pos.x - top_world.x) <= maxf(0.05, half_x) and absf(world_pos.z - top_world.z) <= maxf(0.05, half_z)


func _build_instance_basis(rng: RandomNumberGenerator, surface_normal: Vector3) -> Basis:
	var up_dir: Vector3 = surface_normal.normalized() if surface_normal.length_squared() > 0.001 else Vector3.UP
	var yaw: float = rng.randf_range(0.0, TAU) if random_y_rotation else 0.0
	var tilt_rad: float = deg_to_rad(max_tilt_degrees)
	var tilt_x: float = rng.randf_range(-tilt_rad, tilt_rad)
	var tilt_z: float = rng.randf_range(-tilt_rad, tilt_rad)

	var rot_basis: Basis = Basis.from_euler(Vector3(tilt_x, yaw, tilt_z))
	if up_dir.dot(Vector3.UP) < 0.999:
		var align_q := Quaternion(Vector3.UP, up_dir)
		rot_basis = Basis(align_q) * rot_basis

	var s: float = rng.randf_range(minf(scale_min, scale_max), maxf(scale_min, scale_max))
	var sy: float = s * rng.randf_range(0.88, 1.14)
	return rot_basis.scaled(Vector3(s, sy, s))


func _collect_exclusions() -> Array[Dictionary]:
	var list: Array[Dictionary] = []

	if not exclusion_group_name.is_empty() and get_tree() != null:
		for node: Node in get_tree().get_nodes_in_group(exclusion_group_name):
			if node is Node3D:
				_append_exclusion_node(list, node as Node3D)

	for path: NodePath in exclusion_nodes:
		if path.is_empty():
			continue
		var target: Node = get_node_or_null(path)
		if target is Node3D:
			_append_exclusion_node(list, target as Node3D)

	return list


func _append_exclusion_node(list: Array[Dictionary], node: Node3D) -> void:
	var radius: float = default_exclusion_radius
	if node.has_meta("exclusion_radius"):
		radius = maxf(0.1, float(node.get_meta("exclusion_radius")))
	list.append({
		"xz": Vector2(node.global_position.x, node.global_position.z),
		"radius_sq": radius * radius
	})


func _is_inside_exclusion(sample_xz: Vector2, exclusions: Array[Dictionary]) -> bool:
	for ex: Dictionary in exclusions:
		var center_xz: Vector2 = ex["xz"] as Vector2
		var r_sq: float = float(ex["radius_sq"])
		if sample_xz.distance_squared_to(center_xz) <= r_sq:
			return true
	return false


func _is_too_close_hashed(pos: Vector3, grid: Dictionary, cell_size: float, min_dist_sq: float) -> bool:
	var cx: int = int(floor(pos.x / cell_size))
	var cz: int = int(floor(pos.z / cell_size))
	for ox: int in range(-1, 2):
		for oz: int in range(-1, 2):
			var bucket: Variant = grid.get(Vector2i(cx + ox, cz + oz))
			if bucket == null:
				continue
			for other: Vector3 in (bucket as Array):
				var dx: float = pos.x - other.x
				var dz: float = pos.z - other.z
				if (dx * dx + dz * dz) < min_dist_sq and absf(pos.y - other.y) < 0.8:
					return true
	return false


func _insert_spatial_hash(pos: Vector3, grid: Dictionary, cell_size: float) -> void:
	var key := Vector2i(int(floor(pos.x / cell_size)), int(floor(pos.z / cell_size)))
	if not grid.has(key):
		grid[key] = [pos]
	else:
		(grid[key] as Array).append(pos)


func _resolve_grid_map() -> GridMap:
	if not grid_map_path.is_empty():
		var node: Node = get_node_or_null(grid_map_path)
		if node is GridMap:
			return node as GridMap

	var search_node: Node = get_parent()
	while search_node != null:
		for child: Node in search_node.get_children():
			if child is GridMap:
				return child as GridMap
		search_node = search_node.get_parent()
	return null


func _build_grid_surface_cache(grid_map: GridMap) -> Dictionary:
	var cache: Dictionary = {}
	if grid_map == null or grid_map.mesh_library == null:
		return cache

	var valid_ids: Dictionary = {}
	for id: int in grid_map.mesh_library.get_item_list():
		if grid_map.mesh_library.get_item_mesh(id) != null:
			valid_ids[id] = true

	var top_cells: Dictionary = {}
	for cell: Vector3i in grid_map.get_used_cells():
		if not valid_ids.has(grid_map.get_cell_item(cell)):
			continue
		var col_key := Vector2i(cell.x, cell.z)
		if not top_cells.has(col_key) or cell.y > (top_cells[col_key] as Vector3i).y:
			top_cells[col_key] = cell

	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for col_key: Vector2i in top_cells.keys():
		var cell: Vector3i = top_cells[col_key] as Vector3i
		var local_center: Vector3 = grid_map.map_to_local(cell)
		local_center.y += grid_map.cell_size.y * 0.5
		var top_world: Vector3 = grid_map.to_global(local_center)

		var is_edge: bool = false
		for d: Vector2i in dirs:
			var n_key: Vector2i = col_key + d
			if not top_cells.has(n_key):
				is_edge = true
				break
			var n_cell: Vector3i = top_cells[n_key] as Vector3i
			if n_cell.y != cell.y:
				is_edge = true
				break

		cache[col_key] = {
			"cell": cell,
			"top_world": top_world,
			"is_edge": is_edge
		}

	return cache


func _resolve_prop_mesh() -> Mesh:
	if custom_mesh != null:
		return custom_mesh

	match builtin_mesh_type:
		BuiltinMeshType.GRASS_TUFT:
			return _create_grass_tuft_mesh()
		BuiltinMeshType.SMALL_PEBBLE:
			return _create_pebble_mesh()
		BuiltinMeshType.WILDFLOWER:
			return _create_wildflower_mesh()
		BuiltinMeshType.MUSHROOM:
			return _create_mushroom_mesh()
		BuiltinMeshType.TROPICAL_FERN:
			return _create_tropical_fern_mesh()
		BuiltinMeshType.CACTUS_MINI:
			return _create_mini_cactus_mesh()
		BuiltinMeshType.DRY_SHRUB:
			return _create_dry_shrub_mesh()
		BuiltinMeshType.SANDSTONE_ROCK:
			return _create_sandstone_rock_mesh()
		BuiltinMeshType.SNOW_CRYSTAL:
			return _create_snow_crystal_mesh()
		BuiltinMeshType.FROST_SHRUB:
			return _create_frost_shrub_mesh()
	return _create_grass_tuft_mesh()


func _resolve_prop_material() -> Material:
	if custom_material_override != null:
		return custom_material_override

	var use_wind: bool = apply_wind_shader and (
		custom_mesh != null
		or builtin_mesh_type == BuiltinMeshType.GRASS_TUFT
		or builtin_mesh_type == BuiltinMeshType.WILDFLOWER
		or builtin_mesh_type == BuiltinMeshType.TROPICAL_FERN
		or builtin_mesh_type == BuiltinMeshType.DRY_SHRUB
		or builtin_mesh_type == BuiltinMeshType.FROST_SHRUB
	)

	if use_wind:
		var target_shader: Shader = WIND_SHADER_ALPHA if custom_albedo_texture != null else WIND_SHADER_OPAQUE
		if target_shader != null:
			var mat := ShaderMaterial.new()
			mat.shader = target_shader
			mat.set_shader_parameter(&"use_global_wind", true)
			mat.set_shader_parameter(&"wind_strength", wind_strength_multiplier)
			mat.set_shader_parameter(&"albedo_tint", Color.WHITE)
			mat.set_shader_parameter(&"use_uv_mask", true)
			mat.set_shader_parameter(&"invert_uv_y", false)
			mat.set_shader_parameter(&"sway_bend_power", 1.55)
			if custom_albedo_texture != null:
				mat.set_shader_parameter(&"albedo_texture", custom_albedo_texture)
			return mat

	var std := StandardMaterial3D.new()
	std.vertex_color_use_as_albedo = true
	std.roughness = 0.85
	std.cull_mode = BaseMaterial3D.CULL_DISABLED
	if custom_albedo_texture != null:
		std.albedo_texture = custom_albedo_texture
		std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	return std


func _create_grass_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 3 açılı ince piksel çimen yaprağı (kök UV.y = 1.0, uç UV.y = 0.0 -> wind_sway ile tam uyumlu)
	var blades: Array[Dictionary] = [
		{"angle": 0.0, "width": 0.14, "height": 0.34, "lean": 0.06, "offset": Vector3(0.0, 0.0, 0.0)},
		{"angle": 2.094, "width": 0.12, "height": 0.28, "lean": 0.05, "offset": Vector3(0.04, 0.0, 0.02)},
		{"angle": 4.188, "width": 0.13, "height": 0.31, "lean": 0.07, "offset": Vector3(-0.04, 0.0, -0.02)}
	]

	for b: Dictionary in blades:
		var ang: float = float(b["angle"])
		var half_w: float = float(b["width"]) * 0.5
		var h: float = float(b["height"])
		var lean: float = float(b["lean"])
		var off: Vector3 = b["offset"] as Vector3

		var right := Vector3(cos(ang), 0.0, sin(ang))
		var fwd := Vector3(-sin(ang), 0.0, cos(ang))
		var p_bl: Vector3 = off - right * half_w
		var p_br: Vector3 = off + right * half_w
		var p_tip: Vector3 = off + Vector3(0.0, h, 0.0) + fwd * lean

		st.set_normal(Vector3.UP)
		st.set_color(Color(0.68, 0.72, 0.62, 1.0))
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(p_bl)

		st.set_normal(Vector3.UP)
		st.set_color(Color(0.68, 0.72, 0.62, 1.0))
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(p_br)

		st.set_normal(Vector3.UP)
		st.set_color(Color(1.05, 1.08, 0.96, 1.0))
		st.set_uv(Vector2(0.5, 0.0))
		st.add_vertex(p_tip)

	return st.commit()


func _create_wildflower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# İki küçük yaprak + üstte renkli çiçek taç üçgeni
	for i: int in range(2):
		var ang: float = float(i) * (PI * 0.5)
		var right := Vector3(cos(ang), 0.0, sin(ang))
		var p0: Vector3 = -right * 0.045
		var p1: Vector3 = right * 0.045
		var p2: Vector3 = Vector3(0.0, 0.30, 0.0)
		st.set_normal(Vector3.UP)
		st.set_color(Color(0.32, 0.58, 0.24, 1.0))
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(p0)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(p1)
		st.set_uv(Vector2(0.5, 0.15))
		st.add_vertex(p2)

	# Üst çiçek başlığı (küçük yatay elmas)
	var cy: float = 0.29
	var r: float = 0.085
	var center := Vector3(0.0, cy + 0.025, 0.0)
	var pts: Array[Vector3] = [
		Vector3(r, cy, 0.0),
		Vector3(0.0, cy, r),
		Vector3(-r, cy, 0.0),
		Vector3(0.0, cy, -r)
	]
	for k: int in range(4):
		var a: Vector3 = pts[k]
		var b_pt: Vector3 = pts[(k + 1) % 4]
		st.set_normal(Vector3.UP)
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(0.5, 0.0))
		st.add_vertex(center)
		st.set_uv(Vector2(0.0, 0.08))
		st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.08))
		st.add_vertex(b_pt)

	return st.commit()


func _create_pebble_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Küçük 6 yüzlü stilize çakıl taşı
	var top := Vector3(0.0, 0.11, 0.0)
	var ring: Array[Vector3] = [
		Vector3(0.14, 0.02, 0.03),
		Vector3(0.05, 0.03, 0.13),
		Vector3(-0.11, 0.02, 0.09),
		Vector3(-0.13, 0.02, -0.06),
		Vector3(0.03, 0.03, -0.12)
	]
	for i: int in range(ring.size()):
		var p1: Vector3 = ring[i]
		var p2: Vector3 = ring[(i + 1) % ring.size()]
		var n: Vector3 = (p2 - top).cross(p1 - top).normalized()
		st.set_normal(n)
		st.set_color(Color(0.95, 0.95, 0.95, 1.0))
		st.add_vertex(top)
		st.set_color(Color(0.75, 0.76, 0.78, 1.0))
		st.add_vertex(p1)
		st.add_vertex(p2)

	return st.commit()


func _create_mushroom_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Gövde (4 kenarlı piramit/sütun) + şapka
	var stem_r: float = 0.045
	var cap_y: float = 0.14
	var cap_r: float = 0.12
	var cap_top := Vector3(0.0, 0.23, 0.0)
	var dirs: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]

	for i: int in range(4):
		var d0: Vector2 = dirs[i]
		var d1: Vector2 = dirs[(i + 1) % 4]
		var b0 := Vector3(d0.x * stem_r, 0.0, d0.y * stem_r)
		var b1 := Vector3(d1.x * stem_r, 0.0, d1.y * stem_r)
		var t0 := Vector3(d0.x * stem_r * 0.85, cap_y, d0.y * stem_r * 0.85)
		var t1 := Vector3(d1.x * stem_r * 0.85, cap_y, d1.y * stem_r * 0.85)
		var n_s: Vector3 = Vector3(d0.x + d1.x, 0.0, d0.y + d1.y).normalized()
		st.set_normal(n_s)
		st.set_color(Color(0.94, 0.90, 0.80, 1.0))
		st.add_vertex(b0)
		st.add_vertex(b1)
		st.add_vertex(t1)
		st.add_vertex(b0)
		st.add_vertex(t1)
		st.add_vertex(t0)

		var c0 := Vector3(d0.x * cap_r, cap_y, d0.y * cap_r)
		var c1 := Vector3(d1.x * cap_r, cap_y, d1.y * cap_r)
		var n_c: Vector3 = (c1 - cap_top).cross(c0 - cap_top).normalized()
		st.set_normal(n_c)
		st.set_color(Color.WHITE)
		st.add_vertex(cap_top)
		st.add_vertex(c0)
		st.add_vertex(c1)

	return st.commit()


func _create_tropical_fern_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 5 geniş yayılan tropikal eğreltiotu yaprağı (kök UV.y = 1.0, uç UV.y = 0.0 -> wind_sway uyumlu)
	var frond_count: int = 5
	for i: int in range(frond_count):
		var ang: float = (TAU / float(frond_count)) * float(i) + 0.25
		var fwd := Vector3(cos(ang), 0.0, sin(ang))
		var right := Vector3(-sin(ang), 0.0, cos(ang))
		var w_base: float = 0.06
		var w_mid: float = 0.14
		var h_mid: float = 0.24 if (i % 2 == 0) else 0.19
		var h_tip: float = 0.34 if (i % 2 == 0) else 0.28
		var reach_mid: float = 0.18
		var reach_tip: float = 0.38

		var p_bl: Vector3 = -right * w_base
		var p_br: Vector3 = right * w_base
		var p_ml: Vector3 = fwd * reach_mid - right * w_mid + Vector3(0.0, h_mid, 0.0)
		var p_mr: Vector3 = fwd * reach_mid + right * w_mid + Vector3(0.0, h_mid, 0.0)
		var p_tip: Vector3 = fwd * reach_tip + Vector3(0.0, h_tip * 0.78, 0.0)

		st.set_normal(Vector3.UP)
		st.set_color(Color(0.55, 0.62, 0.56, 1.0)); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(Color(0.55, 0.62, 0.56, 1.0)); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_br)
		st.set_color(Color(0.88, 0.94, 0.86, 1.0)); st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(p_mr)

		st.set_color(Color(0.55, 0.62, 0.56, 1.0)); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(Color(0.88, 0.94, 0.86, 1.0)); st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(p_mr)
		st.set_color(Color(0.88, 0.94, 0.86, 1.0)); st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(p_ml)

		st.set_color(Color(0.88, 0.94, 0.86, 1.0)); st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(p_ml)
		st.set_color(Color(0.88, 0.94, 0.86, 1.0)); st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(p_mr)
		st.set_color(Color(1.08, 1.12, 0.96, 1.0)); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(p_tip)

	return st.commit()


func _create_mini_cactus_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Stilize düşük poligonlu çöl kaktüsü (ana gövde + küçük yan kol)
	_append_prop_box(st, Vector3(0.0, 0.22, 0.0), Vector3(0.16, 0.44, 0.16), Color(1.04, 1.08, 0.96, 1.0), Color(0.86, 0.90, 0.82, 1.0))
	_append_prop_box(st, Vector3(0.14, 0.25, 0.0), Vector3(0.11, 0.10, 0.10), Color(0.95, 1.0, 0.90, 1.0), Color(0.80, 0.85, 0.78, 1.0))
	_append_prop_box(st, Vector3(0.16, 0.34, 0.0), Vector3(0.10, 0.18, 0.10), Color(1.04, 1.08, 0.96, 1.0), Color(0.84, 0.89, 0.81, 1.0))
	_append_prop_box(st, Vector3(-0.12, 0.19, 0.02), Vector3(0.09, 0.09, 0.09), Color(0.95, 1.0, 0.90, 1.0), Color(0.80, 0.85, 0.78, 1.0))
	_append_prop_box(st, Vector3(-0.14, 0.27, 0.02), Vector3(0.09, 0.14, 0.09), Color(1.04, 1.08, 0.96, 1.0), Color(0.84, 0.89, 0.81, 1.0))

	return st.commit()


func _create_dry_shrub_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 4 ince kurak çöl otu / çalı sapı (dışa eğimli, wind_sway uyumlu)
	var stalks: Array[Dictionary] = [
		{"angle": 0.2, "width": 0.09, "height": 0.28, "lean": 0.14},
		{"angle": 1.8, "width": 0.08, "height": 0.24, "lean": 0.12},
		{"angle": 3.4, "width": 0.09, "height": 0.26, "lean": 0.15},
		{"angle": 5.0, "width": 0.08, "height": 0.22, "lean": 0.11}
	]
	for b: Dictionary in stalks:
		var ang: float = float(b["angle"])
		var half_w: float = float(b["width"]) * 0.5
		var h: float = float(b["height"])
		var lean: float = float(b["lean"])
		var right := Vector3(cos(ang), 0.0, sin(ang))
		var fwd := Vector3(-sin(ang), 0.0, cos(ang))

		st.set_normal(Vector3.UP)
		st.set_color(Color(0.70, 0.64, 0.54, 1.0)); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(-right * half_w)
		st.set_color(Color(0.70, 0.64, 0.54, 1.0)); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(right * half_w)
		st.set_color(Color(1.05, 1.02, 0.92, 1.0)); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(Vector3(0.0, h, 0.0) + fwd * lean)

	return st.commit()


func _create_sandstone_rock_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 2 katmanlı köşeli çöl kumtaşı kaya öbeği
	_append_prop_box(st, Vector3(0.0, 0.09, 0.0), Vector3(0.30, 0.18, 0.26), Color(1.06, 1.00, 0.92, 1.0), Color(0.84, 0.78, 0.72, 1.0))
	_append_prop_box(st, Vector3(0.11, 0.06, 0.10), Vector3(0.16, 0.12, 0.15), Color(1.02, 0.96, 0.88, 1.0), Color(0.78, 0.72, 0.66, 1.0))
	_append_prop_box(st, Vector3(-0.04, 0.21, -0.02), Vector3(0.18, 0.08, 0.16), Color(1.10, 1.04, 0.96, 1.0), Color(0.88, 0.82, 0.76, 1.0))

	return st.commit()


func _create_snow_crystal_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 3 kristalli buzul prizma öbeği
	_append_prop_box(st, Vector3(0.0, 0.20, 0.0), Vector3(0.13, 0.40, 0.13), Color(1.18, 1.24, 1.28, 1.0), Color(0.88, 0.98, 1.06, 1.0))
	_append_prop_box(st, Vector3(0.11, 0.13, 0.06), Vector3(0.09, 0.26, 0.09), Color(1.14, 1.20, 1.26, 1.0), Color(0.82, 0.94, 1.04, 1.0))
	_append_prop_box(st, Vector3(-0.10, 0.10, -0.05), Vector3(0.08, 0.20, 0.08), Color(1.12, 1.18, 1.24, 1.0), Color(0.80, 0.92, 1.02, 1.0))
	return st.commit()


func _create_frost_shrub_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Kırağılı kış çamı / donmuş ot demeti (uçları kar beyazı)
	var stalks: Array[Dictionary] = [
		{"angle": 0.0, "width": 0.12, "height": 0.28, "lean": 0.08},
		{"angle": 1.57, "width": 0.11, "height": 0.24, "lean": 0.07},
		{"angle": 3.14, "width": 0.12, "height": 0.26, "lean": 0.09},
		{"angle": 4.71, "width": 0.10, "height": 0.22, "lean": 0.06}
	]
	for b: Dictionary in stalks:
		var ang: float = float(b["angle"])
		var half_w: float = float(b["width"]) * 0.5
		var h: float = float(b["height"])
		var lean: float = float(b["lean"])
		var right := Vector3(cos(ang), 0.0, sin(ang))
		var fwd := Vector3(-sin(ang), 0.0, cos(ang))

		st.set_normal(Vector3.UP)
		st.set_color(Color(0.54, 0.68, 0.72, 1.0)); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(-right * half_w)
		st.set_color(Color(0.54, 0.68, 0.72, 1.0)); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(right * half_w)
		st.set_color(Color(1.16, 1.20, 1.24, 1.0)); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(Vector3(0.0, h, 0.0) + fwd * lean)

	return st.commit()


func _append_prop_box(st: SurfaceTool, center: Vector3, size: Vector3, top_col: Color, side_col: Color) -> void:
	var h: Vector3 = size * 0.5
	var x0: float = center.x - h.x
	var x1: float = center.x + h.x
	var y0: float = center.y - h.y
	var y1: float = center.y + h.y
	var z0: float = center.z - h.z
	var z1: float = center.z + h.z

	# +Y
	st.set_normal(Vector3.UP); st.set_color(top_col)
	st.add_vertex(Vector3(x0, y1, z0)); st.add_vertex(Vector3(x1, y1, z0)); st.add_vertex(Vector3(x1, y1, z1))
	st.add_vertex(Vector3(x0, y1, z0)); st.add_vertex(Vector3(x1, y1, z1)); st.add_vertex(Vector3(x0, y1, z1))
	# +X
	st.set_normal(Vector3.RIGHT); st.set_color(side_col)
	st.add_vertex(Vector3(x1, y1, z1)); st.add_vertex(Vector3(x1, y1, z0)); st.add_vertex(Vector3(x1, y0, z0))
	st.add_vertex(Vector3(x1, y1, z1)); st.add_vertex(Vector3(x1, y0, z0)); st.add_vertex(Vector3(x1, y0, z1))
	# -X
	st.set_normal(Vector3.LEFT); st.set_color(side_col)
	st.add_vertex(Vector3(x0, y1, z0)); st.add_vertex(Vector3(x0, y1, z1)); st.add_vertex(Vector3(x0, y0, z1))
	st.add_vertex(Vector3(x0, y1, z0)); st.add_vertex(Vector3(x0, y0, z1)); st.add_vertex(Vector3(x0, y0, z0))
	# +Z
	st.set_normal(Vector3.BACK); st.set_color(side_col * Color(1.04, 1.04, 1.04, 1.0))
	st.add_vertex(Vector3(x0, y1, z1)); st.add_vertex(Vector3(x1, y1, z1)); st.add_vertex(Vector3(x1, y0, z1))
	st.add_vertex(Vector3(x0, y1, z1)); st.add_vertex(Vector3(x1, y0, z1)); st.add_vertex(Vector3(x0, y0, z1))
	# -Z
	st.set_normal(Vector3.FORWARD); st.set_color(side_col * Color(0.92, 0.92, 0.92, 1.0))
	st.add_vertex(Vector3(x1, y1, z0)); st.add_vertex(Vector3(x0, y1, z0)); st.add_vertex(Vector3(x0, y0, z0))
	st.add_vertex(Vector3(x1, y1, z0)); st.add_vertex(Vector3(x0, y0, z0)); st.add_vertex(Vector3(x1, y0, z0))
