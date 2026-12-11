class_name EnemySpawner
extends Node3D

signal spawning_finished()

@export var grid_map_path: NodePath
@export var unit_scene: PackedScene
@export var class_registry: UnitClassRegistry = null

@export_group("Spawn Sayıları ve Mesafeler")
@export var neutral_spawn_count: int = 16
@export var rival_bot_count: int = 4
@export var player_safe_spawn_radius: float = 7.5
@export var min_distance_between_bots: float = 7.5
@export var min_distance_between_units: float = 2.0
@export var spawn_height_offset: float = 0.55
@export var spawn_on_ready: bool = true

@export_group("Erken Oyun Dengesi")
@export var max_simultaneous_attackers_on_player: int = 2

@export_group("Rakip Bot Renkleri")
@export var rival_bot_colors: Array[Color] = [
	Color(0.95, 0.28, 0.24, 1.0),
	Color(0.98, 0.78, 0.16, 1.0),
	Color(0.72, 0.34, 0.96, 1.0),
	Color(0.98, 0.50, 0.14, 1.0),
	Color(0.28, 0.90, 0.42, 1.0),
	Color(0.96, 0.32, 0.68, 1.0)
]

var has_spawned: bool = false


func _ready() -> void:
	if spawn_on_ready:
		call_deferred("spawn_match_actors")


func spawn_match_actors() -> Array[Unit]:
	var spawned: Array[Unit] = []
	SquadManager.set_max_simultaneous_attackers_on_player(max_simultaneous_attackers_on_player)

	var grid_map: GridMap = _resolve_grid_map()
	if grid_map == null:
		push_warning("EnemySpawner: Geçerli bir GridMap bulunamadı.")
		has_spawned = true
		spawning_finished.emit()
		return spawned

	var scene_to_spawn: PackedScene = unit_scene
	if scene_to_spawn == null:
		scene_to_spawn = load("res://Scenes/unit.tscn") as PackedScene
	if scene_to_spawn == null:
		push_warning("EnemySpawner: Unit sahnesi yüklenemedi.")
		has_spawned = true
		spawning_finished.emit()
		return spawned

	var registry: UnitClassRegistry = class_registry
	if registry == null:
		registry = load("res://Resources/Classes/unit_class_registry.tres") as UnitClassRegistry
	if registry == null:
		registry = UnitClassRegistry.create_default()

	var all_walkable: Array[Vector3] = _collect_all_walkable_positions_and_register_map(grid_map)
	if all_walkable.is_empty():
		push_warning("EnemySpawner: GridMap üzerinde geçerli spawn bloğu bulunamadı.")
		has_spawned = true
		spawning_finished.emit()
		return spawned

	var safe_candidates: Array[Vector3] = _filter_outside_player_safe_radius(all_walkable)
	if safe_candidates.is_empty():
		safe_candidates = all_walkable

	var occupied: Array[Vector3] = []

	# 1. Rakip Bot Liderlerini haritanın farklı bölgelerine yerleştir (faction_id >= 2)
	var bot_positions: Array[Vector3] = _select_positions(
		safe_candidates,
		occupied,
		rival_bot_count,
		min_distance_between_bots
	)

	var bot_class_rotation: Array[UnitClassProfile.UnitClassType] = [
		UnitClassProfile.UnitClassType.MUSCULAR,
		UnitClassProfile.UnitClassType.SKINNY,
		UnitClassProfile.UnitClassType.FAT
	]

	for i: int in range(bot_positions.size()):
		var bot_pos: Vector3 = bot_positions[i]
		occupied.append(bot_pos)

		var faction_id: int = SquadManager.PLAYER_FACTION_ID + 1 + i
		var bot_color: Color = _resolve_bot_color(i, faction_id)
		var bot_profile: UnitClassProfile = registry.get_profile(bot_class_rotation[i % bot_class_rotation.size()])

		var bot_unit: Unit = _instantiate_unit(
			scene_to_spawn,
			"RivalBotLeader_%d" % (i + 1),
			faction_id,
			true,
			bot_color,
			bot_profile,
			bot_pos
		)
		if bot_unit != null:
			spawned.append(bot_unit)

	# 2. Tarafsız birimleri (faction_id = 0) 3 sınıf dağılımıyla haritaya yerleştir
	var neutral_positions: Array[Vector3] = _select_positions(
		safe_candidates,
		occupied,
		neutral_spawn_count,
		min_distance_between_units
	)

	for i: int in range(neutral_positions.size()):
		var neutral_pos: Vector3 = neutral_positions[i]
		occupied.append(neutral_pos)

		var neutral_profile: UnitClassProfile = registry.pick_random_profile()
		var neutral_unit: Unit = _instantiate_unit(
			scene_to_spawn,
			"NeutralUnit_%d" % (i + 1),
			SquadManager.NEUTRAL_FACTION_ID,
			false,
			Color(0.0, 0.0, 0.0, 0.0),
			neutral_profile,
			neutral_pos
		)
		if neutral_unit != null:
			spawned.append(neutral_unit)

	has_spawned = true
	spawning_finished.emit()
	return spawned


func _instantiate_unit(
	scene: PackedScene,
	unit_name: String,
	p_faction_id: int,
	p_is_leader: bool,
	p_leader_color: Color,
	p_profile: UnitClassProfile,
	world_pos: Vector3
) -> Unit:
	var instance: Node = scene.instantiate()
	var unit: Unit = instance as Unit
	if unit == null:
		instance.queue_free()
		return null

	unit.name = unit_name
	unit.faction_id = p_faction_id
	unit.is_faction_leader = p_is_leader
	unit.leader_color_override = p_leader_color
	unit.class_profile = p_profile
	unit.body_index = -1
	unit.position = to_local(world_pos)
	add_child(unit)
	return unit


func _resolve_bot_color(index: int, faction_id: int) -> Color:
	if index >= 0 and index < rival_bot_colors.size():
		return rival_bot_colors[index]
	return SquadManager.get_faction_color(faction_id)


func _resolve_grid_map() -> GridMap:
	if not grid_map_path.is_empty():
		var target: Node = get_node_or_null(grid_map_path)
		if target is GridMap:
			return target as GridMap

	var parent_node: Node = get_parent()
	if parent_node != null:
		for child: Node in parent_node.get_children():
			if child is GridMap:
				return child as GridMap

	return null


func _collect_all_walkable_positions_and_register_map(grid_map: GridMap) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	var mesh_lib: MeshLibrary = grid_map.mesh_library
	if mesh_lib == null:
		return positions

	var valid_item_ids: Dictionary = {}
	for id: int in mesh_lib.get_item_list():
		if mesh_lib.get_item_mesh(id) != null:
			valid_item_ids[id] = true

	var top_cells: Dictionary = {}
	for cell: Vector3i in grid_map.get_used_cells():
		var item_id: int = grid_map.get_cell_item(cell)
		if not valid_item_ids.has(item_id):
			continue
		var col_key: Vector2i = Vector2i(cell.x, cell.z)
		if not top_cells.has(col_key):
			top_cells[col_key] = cell
		else:
			var prev_cell: Vector3i = top_cells[col_key] as Vector3i
			if cell.y > prev_cell.y:
				top_cells[col_key] = cell

	if top_cells.is_empty():
		return positions

	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	var max_y: float = -INF

	for col_key: Variant in top_cells.keys():
		var cell: Vector3i = top_cells[col_key] as Vector3i
		var local_pos: Vector3 = grid_map.map_to_local(cell)
		local_pos.y += (grid_map.cell_size.y * 0.5) + spawn_height_offset
		var world_pos: Vector3 = grid_map.to_global(local_pos)
		positions.append(world_pos)

		min_x = minf(min_x, world_pos.x)
		max_x = maxf(max_x, world_pos.x)
		min_z = minf(min_z, world_pos.z)
		max_z = maxf(max_z, world_pos.z)
		max_y = maxf(max_y, world_pos.y)

	var map_center := Vector3((min_x + max_x) * 0.5, max_y, (min_z + max_z) * 0.5)
	var bounds_min := Vector3(min_x, max_y, min_z)
	var bounds_max := Vector3(max_x, max_y, max_z)
	SquadManager.register_map_layout(map_center, bounds_min, bounds_max, positions)

	return positions


func _filter_outside_player_safe_radius(candidates: Array[Vector3]) -> Array[Vector3]:
	var player_leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if not is_instance_valid(player_leader):
		return candidates

	var safe_dist_sq: float = player_safe_spawn_radius * player_safe_spawn_radius
	var filtered: Array[Vector3] = []

	for pos: Vector3 in candidates:
		var diff: Vector3 = pos - player_leader.global_position
		diff.y = 0.0
		if diff.length_squared() >= safe_dist_sq:
			filtered.append(pos)

	return filtered


func _select_positions(
	candidates: Array[Vector3],
	already_occupied: Array[Vector3],
	target_count: int,
	desired_spacing: float
) -> Array[Vector3]:
	var chosen: Array[Vector3] = []
	if target_count <= 0 or candidates.is_empty():
		return chosen

	var pool: Array[Vector3] = []
	pool.assign(candidates)
	pool.shuffle()

	var spacing_passes: Array[float] = [desired_spacing, desired_spacing * 0.6, desired_spacing * 0.3, 0.9]

	for spacing: float in spacing_passes:
		var spacing_sq: float = spacing * spacing
		for pos: Vector3 in pool:
			if chosen.size() >= target_count:
				return chosen
			if _is_far_enough(pos, already_occupied, spacing_sq) and _is_far_enough(pos, chosen, spacing_sq):
				chosen.append(pos)

	return chosen


func _is_far_enough(pos: Vector3, existing: Array[Vector3], min_dist_sq: float) -> bool:
	for other: Vector3 in existing:
		var diff: Vector3 = pos - other
		diff.y = 0.0
		if diff.length_squared() < min_dist_sq:
			return false
	return true
