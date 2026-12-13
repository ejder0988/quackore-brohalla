class_name EnemySpawner
extends Node3D

signal spawning_finished()
signal dynamic_unit_spawned(unit: Unit, is_rival_leader: bool)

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
## ENVO.png kırılabilir objeleri (varil/çömlek/sandık) ve dekorları (ağaç/kaya/ot) haritaya dağıtır.
## Ayarları değiştirmek için sahneye bir EnvironmentObjectSpawner düğümü (bu düğümün çocuğu veya kardeşi) eklenebilir.
@export var spawn_environment_objects: bool = true

@export_group("Erken Oyun Dengesi")
@export var max_simultaneous_attackers_on_player: int = 2
@export var solo_rival_max_attackers: int = 1
@export var max_rival_attackers: int = 4

@export_group("Dinamik Yenileme (Respawn)")
@export var enable_dynamic_respawn: bool = true
@export var min_neutral_units: int = 12
@export var target_rival_factions: int = 4
@export var max_total_units: int = 45
@export_range(0.25, 15.0, 0.25, "suffix:sn") var respawn_check_interval: float = 2.0
@export_range(0.0, 15.0, 0.25, "suffix:sn") var respawn_delay: float = 2.5
@export_range(2.0, 30.0, 0.5, "suffix:m") var min_spawn_distance_from_player: float = 9.0
@export_range(0.0, 2.0, 0.05, "suffix:sn") var respawn_invulnerability_time: float = 0.4

@export_group("Rakip Bot Renkleri (Koyu/Doygun Benzersiz Palet)")
## Kırmızı düşmanlarla karışmayan, parlak zeminde kaybolmayan koyu/doygun renk havuzu.
## Her aktif rakip takıma bu havuzdan benzersiz bir renk atanır.
@export var rival_bot_colors: Array[Color] = [
	Color("#1565C0"), # Kobalt Mavi
	Color("#7B1FA2"), # Koyu Mor
	Color("#00894B"), # Zümrüt Yeşili
	Color("#00838F"), # Koyu Turkuaz
	Color("#AD1457"), # Koyu Macenta
	Color("#D84315"), # Yanık Turuncu
	Color("#26282E")  # Kömür Siyahı
]

const DEFAULT_RIVAL_COLOR_POOL: Array[Color] = [
	Color("#1565C0"),
	Color("#7B1FA2"),
	Color("#00894B"),
	Color("#00838F"),
	Color("#AD1457"),
	Color("#D84315"),
	Color("#26282E")
]

var has_spawned: bool = false

var _cached_walkable_positions: Array[Vector3] = []
var _cached_unit_scene: PackedScene = null
var _cached_registry: UnitClassRegistry = null

var _respawn_check_timer: float = 0.0
var _pending_neutral_timers: Array[float] = []
var _pending_rival_timers: Array[float] = []
var _next_rival_faction_id: int = SquadManager.PLAYER_FACTION_ID + 1
var _neutral_serial: int = 0
var _rival_serial: int = 0
var _active_room_modifier: int = 0
var _room_enemy_hp_mult: float = 1.0
var _room_enemy_damage_mult: float = 1.0
var _shuffled_rival_colors: Array[Color] = []


func _ready() -> void:
	_connect_squad_signals()
	if spawn_on_ready:
		call_deferred("spawn_match_actors")


func _exit_tree() -> void:
	if is_instance_valid(SquadManager):
		if SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.disconnect(_on_match_state_changed)
		if SquadManager.faction_eliminated.is_connected(_on_faction_eliminated):
			SquadManager.faction_eliminated.disconnect(_on_faction_eliminated)
		if SquadManager.unit_unregistered.is_connected(_on_unit_lost):
			SquadManager.unit_unregistered.disconnect(_on_unit_lost)
		if SquadManager.unit_converted.is_connected(_on_unit_converted):
			SquadManager.unit_converted.disconnect(_on_unit_converted)


func _process(delta: float) -> void:
	if not enable_dynamic_respawn or not has_spawned:
		return
	if not SquadManager.is_gameplay_active():
		return
	if _cached_walkable_positions.is_empty():
		return

	_tick_respawn_queues(delta)

	_respawn_check_timer += delta
	if _respawn_check_timer >= maxf(0.25, respawn_check_interval):
		_respawn_check_timer = 0.0
		_audit_and_queue_respawns()


func spawn_match_actors() -> Array[Unit]:
	var spawned: Array[Unit] = []
	_pending_neutral_timers.clear()
	_pending_rival_timers.clear()
	_respawn_check_timer = 0.0
	_neutral_serial = 0
	_rival_serial = 0
	_next_rival_faction_id = SquadManager.PLAYER_FACTION_ID + 1
	_rebuild_shuffled_rival_colors()
	_apply_active_room_modifier()
	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("reset_rival_kill_levels"):
		ProgressionManager.call("reset_rival_kill_levels")

	SquadManager.set_max_simultaneous_attackers_on_player(max_simultaneous_attackers_on_player)
	SquadManager.set_rival_attack_slot_limits(solo_rival_max_attackers, max_rival_attackers)

	var grid_map: GridMap = _resolve_grid_map()
	if grid_map == null:
		push_warning("EnemySpawner: Geçerli bir GridMap bulunamadı.")
		has_spawned = true
		spawning_finished.emit()
		return spawned

	_cached_unit_scene = _resolve_unit_scene()
	if _cached_unit_scene == null:
		push_warning("EnemySpawner: Unit sahnesi yüklenemedi.")
		has_spawned = true
		spawning_finished.emit()
		return spawned

	_cached_registry = _resolve_class_registry()

	var all_walkable: Array[Vector3] = _collect_all_walkable_positions_and_register_map(grid_map)
	_cached_walkable_positions = all_walkable
	if all_walkable.is_empty():
		push_warning("EnemySpawner: GridMap üzerinde geçerli spawn bloğu bulunamadı.")
		has_spawned = true
		spawning_finished.emit()
		return spawned

	if spawn_environment_objects:
		var env_spawner: EnvironmentObjectSpawner = _resolve_environment_spawner()
		env_spawner.walkable_height_offset = spawn_height_offset
		env_spawner.spawn_objects()

	if SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID) == null:
		if is_instance_valid(GameManager) and get_parent() != null:
			GameManager.ensure_player_spawned(get_parent())

	var safe_candidates: Array[Vector3] = _filter_outside_player_radius(all_walkable, player_safe_spawn_radius)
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
		UnitClassProfile.UnitClassType.MEDIUM,
		UnitClassProfile.UnitClassType.SMALL,
		UnitClassProfile.UnitClassType.LARGE
	]

	for i: int in range(bot_positions.size()):
		var bot_pos: Vector3 = bot_positions[i]
		occupied.append(bot_pos)

		var faction_id: int = SquadManager.PLAYER_FACTION_ID + 1 + i
		_next_rival_faction_id = maxi(_next_rival_faction_id, faction_id + 1)
		_rival_serial += 1
		var bot_color: Color = _resolve_bot_color(i, faction_id)
		var bot_profile: UnitClassProfile = _cached_registry.get_profile(bot_class_rotation[i % bot_class_rotation.size()])

		var bot_unit: Unit = _instantiate_unit(
			_cached_unit_scene,
			"RivalBotLeader_%d" % _rival_serial,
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

		_neutral_serial += 1
		var neutral_profile: UnitClassProfile = _pick_profile_for_room(_cached_registry)
		var neutral_unit: Unit = _instantiate_unit(
			_cached_unit_scene,
			"NeutralUnit_%d" % _neutral_serial,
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


func _connect_squad_signals() -> void:
	if not is_instance_valid(SquadManager):
		return
	if not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
		SquadManager.match_state_changed.connect(_on_match_state_changed)
	if not SquadManager.faction_eliminated.is_connected(_on_faction_eliminated):
		SquadManager.faction_eliminated.connect(_on_faction_eliminated)
	if not SquadManager.unit_unregistered.is_connected(_on_unit_lost):
		SquadManager.unit_unregistered.connect(_on_unit_lost)
	if not SquadManager.unit_converted.is_connected(_on_unit_converted):
		SquadManager.unit_converted.connect(_on_unit_converted)


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state != SquadManager.MatchState.PLAYING:
		_pending_neutral_timers.clear()
		_pending_rival_timers.clear()
		_respawn_check_timer = 0.0


func _on_faction_eliminated(_faction_id: int) -> void:
	if not enable_dynamic_respawn or not has_spawned or not SquadManager.is_gameplay_active():
		return
	_try_queue_rival_respawn()


func _on_unit_lost(faction_id: int, _unit: Node3D) -> void:
	if not enable_dynamic_respawn or not has_spawned or not SquadManager.is_gameplay_active():
		return
	if faction_id == SquadManager.NEUTRAL_FACTION_ID:
		_try_queue_neutral_respawn()


func _on_unit_converted(_unit: Node3D, old_faction_id: int, _new_faction_id: int) -> void:
	if not enable_dynamic_respawn or not has_spawned or not SquadManager.is_gameplay_active():
		return
	if old_faction_id == SquadManager.NEUTRAL_FACTION_ID:
		_try_queue_neutral_respawn()


func _audit_and_queue_respawns() -> void:
	var total_active: int = SquadManager.get_total_active_unit_count()
	var total_pending: int = _pending_neutral_timers.size() + _pending_rival_timers.size()
	var remaining_budget: int = maxi(0, max_total_units - (total_active + total_pending))
	if remaining_budget <= 0:
		return

	# 1. Önce elenmiş rakip bot ordularını hedef sayıya tamamla
	var active_rivals: int = SquadManager.get_active_rival_factions().size()
	var rival_deficit: int = maxi(0, target_rival_factions - (active_rivals + _pending_rival_timers.size()))
	var rivals_to_queue: int = mini(rival_deficit, remaining_budget)
	for _i: int in range(rivals_to_queue):
		_pending_rival_timers.append(maxf(0.0, respawn_delay))
		remaining_budget -= 1

	if remaining_budget <= 0:
		return

	# 2. Tarafsız birimler minimum eşiğin altındaysa kademeli yenileme kuyruğuna ekle
	var active_neutrals: int = SquadManager.get_neutral_unit_count()
	var neutral_deficit: int = maxi(0, min_neutral_units - (active_neutrals + _pending_neutral_timers.size()))
	var neutrals_to_queue: int = mini(neutral_deficit, remaining_budget)
	for i: int in range(neutrals_to_queue):
		# Aynı karede toplu patlama yerine küçük zaman yayılımıyla akıcı giriş
		_pending_neutral_timers.append(maxf(0.0, respawn_delay) + float(i) * 0.25)


func _try_queue_rival_respawn() -> void:
	var total_planned: int = SquadManager.get_total_active_unit_count() + _pending_neutral_timers.size() + _pending_rival_timers.size()
	if total_planned >= max_total_units:
		return
	var active_rivals: int = SquadManager.get_active_rival_factions().size()
	if active_rivals + _pending_rival_timers.size() < target_rival_factions:
		_pending_rival_timers.append(maxf(0.0, respawn_delay))


func _try_queue_neutral_respawn() -> void:
	var total_planned: int = SquadManager.get_total_active_unit_count() + _pending_neutral_timers.size() + _pending_rival_timers.size()
	if total_planned >= max_total_units:
		return
	var active_neutrals: int = SquadManager.get_neutral_unit_count()
	if active_neutrals + _pending_neutral_timers.size() < min_neutral_units:
		_pending_neutral_timers.append(maxf(0.0, respawn_delay))


func _tick_respawn_queues(delta: float) -> void:
	for i: int in range(_pending_rival_timers.size() - 1, -1, -1):
		_pending_rival_timers[i] -= delta
		if _pending_rival_timers[i] <= 0.0:
			_pending_rival_timers.remove_at(i)
			_spawn_dynamic_rival_leader()

	for i: int in range(_pending_neutral_timers.size() - 1, -1, -1):
		_pending_neutral_timers[i] -= delta
		if _pending_neutral_timers[i] <= 0.0:
			_pending_neutral_timers.remove_at(i)
			_spawn_dynamic_neutral_unit()


func _spawn_dynamic_rival_leader() -> Unit:
	if not SquadManager.is_gameplay_active():
		return null
	if SquadManager.get_total_active_unit_count() >= max_total_units:
		return null
	if SquadManager.get_active_rival_factions().size() >= target_rival_factions:
		return null

	var scene_to_spawn: PackedScene = _resolve_unit_scene()
	var registry: UnitClassRegistry = _resolve_class_registry()
	if scene_to_spawn == null:
		return null

	var spawn_pos: Vector3 = _pick_dynamic_safe_spawn_position(true)
	if not is_finite(spawn_pos.x):
		return null

	var faction_id: int = SquadManager.get_reusable_eliminated_rival_faction_id()
	if faction_id <= SquadManager.PLAYER_FACTION_ID:
		faction_id = _next_rival_faction_id
		_next_rival_faction_id += 1

	_rival_serial += 1
	var bot_color: Color = _pick_random_unused_rival_color()
	var bot_profile: UnitClassProfile = _pick_profile_for_room(registry)

	var bot_unit: Unit = _instantiate_unit(
		scene_to_spawn,
		"RivalBotLeader_%d" % _rival_serial,
		faction_id,
		true,
		bot_color,
		bot_profile,
		spawn_pos
	)
	if bot_unit != null:
		bot_unit.play_spawn_entrance(respawn_invulnerability_time)
		CombatEffects.spawn_spawn_puff(self, spawn_pos, bot_color)
		dynamic_unit_spawned.emit(bot_unit, true)
	return bot_unit


func _spawn_dynamic_neutral_unit() -> Unit:
	if not SquadManager.is_gameplay_active():
		return null
	if SquadManager.get_total_active_unit_count() >= max_total_units:
		return null
	if SquadManager.get_neutral_unit_count() >= min_neutral_units:
		return null

	var scene_to_spawn: PackedScene = _resolve_unit_scene()
	var registry: UnitClassRegistry = _resolve_class_registry()
	if scene_to_spawn == null:
		return null

	var spawn_pos: Vector3 = _pick_dynamic_safe_spawn_position(false)
	if not is_finite(spawn_pos.x):
		return null

	_neutral_serial += 1
	var neutral_profile: UnitClassProfile = _pick_profile_for_room(registry)
	var neutral_unit: Unit = _instantiate_unit(
		scene_to_spawn,
		"NeutralUnit_%d" % _neutral_serial,
		SquadManager.NEUTRAL_FACTION_ID,
		false,
		Color(0.0, 0.0, 0.0, 0.0),
		neutral_profile,
		spawn_pos
	)
	if neutral_unit != null:
		neutral_unit.play_spawn_entrance(respawn_invulnerability_time)
		CombatEffects.spawn_spawn_puff(self, spawn_pos, SquadManager.DEFAULT_NEUTRAL_COLOR)
		dynamic_unit_spawned.emit(neutral_unit, false)
	return neutral_unit


func _pick_dynamic_safe_spawn_position(is_rival_leader: bool) -> Vector3:
	if _cached_walkable_positions.is_empty():
		return Vector3(INF, INF, INF)

	var player_leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	var has_player: bool = is_instance_valid(player_leader)
	var player_pos: Vector3 = player_leader.global_position if has_player else SquadManager.map_center

	var active_combatants: Array[Node3D] = SquadManager.get_all_combatants_cached()
	var active_positions: Array[Vector3] = []
	var combat_centroid: Vector3 = Vector3.ZERO
	var combat_count: int = 0
	for c: Node3D in active_combatants:
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			active_positions.append(c.global_position)
			combat_centroid += c.global_position
			combat_count += 1
	if combat_count > 0:
		combat_centroid /= float(combat_count)

	# 1. Öncelik: Oyuncudan en az min_spawn_distance_from_player (9.0m) uzaktaki geçerli GridMap hücreleri
	var candidates: Array[Vector3] = _filter_outside_player_radius(
		_cached_walkable_positions,
		min_spawn_distance_from_player
	)
	if candidates.is_empty():
		# Harita küçükse veya oyuncu merkezdeyse yine de oyuncuya en uzak %25'lik hücrelerden seç
		candidates = _filter_outside_player_radius(_cached_walkable_positions, min_spawn_distance_from_player * 0.65)
	if candidates.is_empty():
		candidates = _cached_walkable_positions

	var desired_unit_clearance: float = min_distance_between_bots * 0.65 if is_rival_leader else min_distance_between_units
	var min_clearance_sq: float = desired_unit_clearance * desired_unit_clearance

	var sample_count: int = mini(candidates.size(), 42)
	var best_pos: Vector3 = candidates[randi() % candidates.size()]
	var best_score: float = -INF

	for _s: int in range(sample_count):
		var cand: Vector3 = candidates[randi() % candidates.size()]
		var nearest_other_sq: float = INF
		for other: Vector3 in active_positions:
			var dx: float = cand.x - other.x
			var dz: float = cand.z - other.z
			var d_sq: float = dx * dx + dz * dz
			if d_sq < nearest_other_sq:
				nearest_other_sq = d_sq

		var score: float = 0.0
		if nearest_other_sq < min_clearance_sq:
			score -= 60.0 - sqrt(nearest_other_sq) * 10.0
		else:
			score += minf(sqrt(nearest_other_sq), 14.0) * 2.2

		if has_player:
			var pdx: float = cand.x - player_pos.x
			var pdz: float = cand.z - player_pos.z
			score += minf(sqrt(pdx * pdx + pdz * pdz), 20.0) * 1.4

		if combat_count > 0:
			var cdx: float = cand.x - combat_centroid.x
			var cdz: float = cand.z - combat_centroid.z
			score += minf(sqrt(cdx * cdx + cdz * cdz), 16.0) * 0.85

		# Hafif rastgelelik ile hep aynı köşede yığılmayı önle
		score += randf_range(0.0, 4.5)

		if score > best_score:
			best_score = score
			best_pos = cand

	return best_pos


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
	# Düşmanlar el ilerledikçe daha yüksek sınıf seviyesiyle doğar (oyuncuyla birlikte güçlenir).
	if p_faction_id != SquadManager.PLAYER_FACTION_ID and is_instance_valid(ProgressionManager) and ProgressionManager.has_method("get_enemy_spawn_level"):
		unit.class_level = int(ProgressionManager.call("get_enemy_spawn_level", p_faction_id, p_is_leader))
	unit.body_index = -1
	unit.difficulty_hp_multiplier = _room_enemy_hp_mult
	unit.difficulty_damage_multiplier = _room_enemy_damage_mult
	unit.position = to_local(world_pos)
	add_child(unit)
	return unit


func _apply_active_room_modifier() -> void:
	_active_room_modifier = 0
	_room_enemy_hp_mult = 1.0
	_room_enemy_damage_mult = 1.0
	if not is_instance_valid(ProgressionManager):
		return
	_active_room_modifier = int(ProgressionManager.get_active_room_modifier())
	match _active_room_modifier:
		ProgressionManager.RoomModifier.SWARM:
			neutral_spawn_count = int(round(float(neutral_spawn_count) * 1.55))
			min_neutral_units = int(round(float(min_neutral_units) * 1.5))
			max_total_units = maxi(max_total_units, 56)
			_room_enemy_hp_mult = 0.72
			_room_enemy_damage_mult = 0.85
		ProgressionManager.RoomModifier.ELITE:
			rival_bot_count += 1
			target_rival_factions += 1
			_room_enemy_hp_mult = 1.35
			_room_enemy_damage_mult = 1.25
		ProgressionManager.RoomModifier.MUTATION:
			_room_enemy_hp_mult = 1.05
			_room_enemy_damage_mult = 1.05


func _pick_profile_for_room(registry: UnitClassRegistry) -> UnitClassProfile:
	if _active_room_modifier == ProgressionManager.RoomModifier.SWARM:
		if randf() < 0.65:
			return registry.get_profile(UnitClassProfile.UnitClassType.SMALL)
	elif _active_room_modifier == ProgressionManager.RoomModifier.ELITE:
		var r: float = randf()
		if r < 0.50:
			return registry.get_profile(UnitClassProfile.UnitClassType.MEDIUM)
		elif r < 0.88:
			return registry.get_profile(UnitClassProfile.UnitClassType.LARGE)
	return registry.pick_random_profile()


func _resolve_unit_scene() -> PackedScene:
	if _cached_unit_scene != null:
		return _cached_unit_scene
	if unit_scene != null:
		_cached_unit_scene = unit_scene
	else:
		_cached_unit_scene = load("res://Scenes/unit.tscn") as PackedScene
	return _cached_unit_scene


func _resolve_class_registry() -> UnitClassRegistry:
	if _cached_registry != null:
		return _cached_registry
	if class_registry != null:
		_cached_registry = class_registry
	else:
		_cached_registry = load("res://Resources/Classes/unit_class_registry.tres") as UnitClassRegistry
	if _cached_registry == null:
		_cached_registry = UnitClassRegistry.create_default()
	return _cached_registry


func _rebuild_shuffled_rival_colors() -> void:
	_shuffled_rival_colors.clear()
	# Havuz el ile seçilmiş koyu tonlardan oluşur; sadece tekrar eden girdileri ayıkla.
	for col: Color in rival_bot_colors:
		var is_duplicate: bool = false
		for existing: Color in _shuffled_rival_colors:
			if existing.is_equal_approx(col):
				is_duplicate = true
				break
		if not is_duplicate:
			_shuffled_rival_colors.append(col)
	if _shuffled_rival_colors.is_empty():
		_shuffled_rival_colors = DEFAULT_RIVAL_COLOR_POOL.duplicate()
	_shuffled_rival_colors.shuffle()


func _pick_random_unused_rival_color() -> Color:
	if _shuffled_rival_colors.is_empty():
		_rebuild_shuffled_rival_colors()
	var used: Array[Color] = []
	for active_fid: int in SquadManager.get_active_rival_factions():
		used.append(SquadManager.get_faction_color(active_fid))

	var available: Array[Color] = []
	for col: Color in _shuffled_rival_colors:
		var is_taken: bool = false
		for u: Color in used:
			if col.is_equal_approx(u):
				is_taken = true
				break
		if not is_taken:
			available.append(col)

	if not available.is_empty():
		return available[randi() % available.size()]
	return _shuffled_rival_colors[randi() % _shuffled_rival_colors.size()]


func _resolve_bot_color(index: int, faction_id: int) -> Color:
	if _shuffled_rival_colors.is_empty():
		_rebuild_shuffled_rival_colors()
	if not _shuffled_rival_colors.is_empty():
		return _shuffled_rival_colors[index % _shuffled_rival_colors.size()]
	return SquadManager.get_faction_color(faction_id)


func _resolve_environment_spawner() -> EnvironmentObjectSpawner:
	for child: Node in get_children():
		if child is EnvironmentObjectSpawner:
			return child as EnvironmentObjectSpawner
	var parent_node: Node = get_parent()
	if parent_node != null:
		for sibling: Node in parent_node.get_children():
			if sibling is EnvironmentObjectSpawner:
				return sibling as EnvironmentObjectSpawner
	var created := EnvironmentObjectSpawner.new()
	created.name = "EnvironmentObjectSpawner"
	add_child(created)
	created.top_level = true
	created.global_transform = Transform3D.IDENTITY
	return created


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
	SquadManager.register_map_layout(map_center, bounds_min, bounds_max, positions, grid_map.cell_size.x)

	return positions


func _filter_outside_player_radius(candidates: Array[Vector3], min_radius: float) -> Array[Vector3]:
	var player_leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if not is_instance_valid(player_leader):
		return candidates

	var safe_dist_sq: float = min_radius * min_radius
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


# --- Debug (F3 paneli) ----------------------------------------------------------

## world_pos çevresinde en yakın yürünebilir hücreye tarafsız bir birim doğurur (debug).
## Asker kartları için: oyuncunun yanında birim doğurur, oyuncu fraksiyonuna katar ve canını doldurur.
func spawn_player_ally_near(world_pos: Vector3, class_type: UnitClassProfile.UnitClassType) -> Unit:
	var unit: Unit = debug_spawn_unit_near(world_pos, class_type)
	if unit == null:
		return null
	SquadManager.convert_unit(unit, SquadManager.PLAYER_FACTION_ID)
	unit.health_component.reset_health()
	CombatEffects.spawn_spawn_puff(self, unit.global_position, SquadManager.get_faction_color(SquadManager.PLAYER_FACTION_ID))
	return unit


func debug_spawn_unit_near(world_pos: Vector3, class_type: UnitClassProfile.UnitClassType, min_offset: float = 1.6, max_offset: float = 3.2) -> Unit:
	var scene_to_spawn: PackedScene = _resolve_unit_scene()
	var registry: UnitClassRegistry = _resolve_class_registry()
	if scene_to_spawn == null:
		return null
	var profile: UnitClassProfile = registry.get_profile(class_type) if registry != null else null
	if profile == null:
		profile = UnitClassProfile.create_default(class_type)

	var ang: float = randf() * TAU
	var desired: Vector3 = world_pos + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(min_offset, max_offset)
	var spawn_pos: Vector3 = desired
	var best_d: float = INF
	for p: Vector3 in SquadManager.valid_walkable_points:
		var d: float = Vector2(p.x - desired.x, p.z - desired.z).length_squared()
		if d < best_d:
			best_d = d
			spawn_pos = p

	_neutral_serial += 1
	var unit: Unit = _instantiate_unit(
		scene_to_spawn,
		"DebugUnit_%d" % _neutral_serial,
		SquadManager.NEUTRAL_FACTION_ID,
		false,
		Color(0.0, 0.0, 0.0, 0.0),
		profile,
		spawn_pos
	)
	if unit != null:
		unit.play_spawn_entrance(0.3)
		CombatEffects.spawn_spawn_puff(self, spawn_pos, SquadManager.DEFAULT_NEUTRAL_COLOR)
	return unit
