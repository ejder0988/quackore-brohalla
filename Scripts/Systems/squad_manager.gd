extends Node

enum MatchState {
	INTRO,
	PLAYING,
	LEVEL_UP,
	GAME_OVER
}

const NEUTRAL_FACTION_ID: int = 0
const PLAYER_FACTION_ID: int = 1

const DEFAULT_NEUTRAL_COLOR: Color = Color(0.45, 0.80, 1.0, 1.0)
const DEFAULT_PLAYER_COLOR: Color = Color(0.2, 0.78, 1.0, 1.0)

signal match_state_changed(new_state: MatchState)
signal leader_registered(faction_id: int, leader: Node3D)
signal leader_promoted(faction_id: int, new_leader: Node3D)
signal faction_eliminated(faction_id: int)
signal unit_registered(faction_id: int, unit: Node3D)
signal unit_unregistered(faction_id: int, unit: Node3D)
signal unit_converted(unit: Node3D, old_faction_id: int, new_faction_id: int)
signal enemy_killed(victim: Node3D, old_faction_id: int, killer_faction_id: int, was_recruited: bool)
signal attack_slot_released(attacker: Node3D)
signal attack_slot_assigned(attacker: Node3D)
signal focused_target_changed(faction_id: int, target: Node3D)


class FactionData:
	var faction_id: int = 0
	var leader: Node3D = null
	var color: Color = Color.WHITE
	var members: Array[Node3D] = []

	func _init(p_faction_id: int, p_color: Color) -> void:
		faction_id = p_faction_id
		color = p_color


@export_group("Evrensel Saldırı Slotu (Anti-Dogpile)")
@export var max_simultaneous_attackers_on_player: int = 3
@export var early_level_max_attackers_on_player: int = 1
@export var multi_attacker_unlock_level: int = 3
@export var solo_rival_max_attackers: int = 1
@export var max_rival_attackers: int = 4

@export_group("Odak Emri (Mouse Focus)")
## Odaklanılan düşman lider ise oyuncu ordusu için açılan ek saldırı slotu.
@export var focus_extra_attack_slots: int = 2

var match_state: MatchState = MatchState.PLAYING
var match_elapsed_time: float = 0.0

## Oyuncu takımının (faction_id == 1) mouse ile seçilen öncelikli saldırı hedefi.
var focused_target: Node3D:
	get:
		return get_focused_target(PLAYER_FACTION_ID)
	set(value):
		set_focused_target(PLAYER_FACTION_ID, value)

var map_center: Vector3 = Vector3.ZERO
var map_bounds_min: Vector3 = Vector3(-12.0, 0.0, -12.0)
var map_bounds_max: Vector3 = Vector3(12.0, 0.0, 12.0)
var valid_walkable_points: Array[Vector3] = []

## Takipçilerin engellerden kaçınması için ızgara tabanlı yol bulucu (harita kaydedilince oluşturulur).
var _navigator: GridNavigator = null
var _navigator_register_frame: int = 0
## Fizik gövdelerinin (landmark çarpışmaları vb.) uzaya kaydolması için inşadan önce beklenen fizik karesi.
const NAVIGATOR_BUILD_DELAY_FRAMES: int = 3

var _factions: Dictionary = {}
var _opening_grace_timer: float = 0.0
var _leader_attack_slots: Dictionary = {}
var _leader_attack_waiters: Dictionary = {}
var _attacker_slot_target: Dictionary = {}
var _combatants_cache: Array[Node3D] = []
var _combatants_cache_frame: int = -1
var _combatants_dirty: bool = true
var _combatants_version: int = 0

## Uzamsal ızgara (spatial hash): her fizik karesinde en fazla bir kez kurulur.
## Hedef arama / ayrışma gibi sıcak döngüler tüm birimleri taramak yerine sadece yakın hücrelere bakar
## (birim sayısı arttıkça O(N²) yerine ~O(N) maliyet).
const SPATIAL_CELL_SIZE: float = 4.0
## Sorgu sonuçlarında indeks -> düğüm / konum / can bileşeni (aynı kare içinde geçerli).
var spatial_nodes: Array[Node3D] = []
var spatial_positions: PackedVector3Array = PackedVector3Array()
var spatial_healths: Array[HealthComponent] = []
var _spatial_buckets: Dictionary = {}
var _spatial_frame: int = -1
var _spatial_version: int = -1
var _faction_stats_cache: Dictionary = {}
var _faction_stats_frame: int = -1
var _faction_stats_version: int = -1
var _health_cache: Dictionary = {}
var _combat_cache: Dictionary = {}
var _focused_targets: Dictionary = {}
var _focus_leash_bonus: Dictionary = {}


func _ready() -> void:
	_get_or_create_faction(NEUTRAL_FACTION_ID)
	_get_or_create_faction(PLAYER_FACTION_ID)


func _physics_process(delta: float) -> void:
	# Yol bulucuyu (ve açık alan hızlı hareket verisini) takipçi beklemeden hazır et.
	if _navigator != null and not _navigator.is_built():
		get_navigator(get_viewport().find_world_3d())

	if match_state != MatchState.PLAYING:
		return

	match_elapsed_time += delta
	if _opening_grace_timer > 0.0:
		_opening_grace_timer = maxf(0.0, _opening_grace_timer - delta)


func reset_match_runtime() -> void:
	match_elapsed_time = 0.0
	_opening_grace_timer = 0.0
	_leader_attack_slots.clear()
	_leader_attack_waiters.clear()
	_attacker_slot_target.clear()
	_combatants_cache.clear()
	_combatants_cache_frame = -1
	_combatants_dirty = true
	_health_cache.clear()
	_combat_cache.clear()


func reset_for_scene_change() -> void:
	reset_match_runtime()
	_focused_targets.clear()
	_factions.clear()
	_get_or_create_faction(NEUTRAL_FACTION_ID)
	_get_or_create_faction(PLAYER_FACTION_ID)
	valid_walkable_points.clear()
	_navigator = null


func set_match_state(new_state: MatchState) -> void:
	if match_state == new_state:
		return
	match_state = new_state
	if new_state == MatchState.INTRO or new_state == MatchState.LEVEL_UP:
		if new_state == MatchState.INTRO:
			match_elapsed_time = 0.0
		_leader_attack_slots.clear()
		_leader_attack_waiters.clear()
		_attacker_slot_target.clear()
	match_state_changed.emit(new_state)


func is_gameplay_active() -> bool:
	return match_state == MatchState.PLAYING


# --- Odak Hedefi (Focus Command) ---------------------------------------------

func set_focused_target(faction_id: int, target: Node3D) -> void:
	var new_target: Node3D = target
	if new_target != null and not _is_valid_focus_candidate(faction_id, new_target):
		new_target = null
	var old_raw: Variant = _focused_targets.get(faction_id, null)
	var old_target: Node3D = old_raw as Node3D if is_instance_valid(old_raw) else null
	if old_target == new_target:
		return
	if new_target == null:
		_focused_targets.erase(faction_id)
	else:
		_focused_targets[faction_id] = new_target
	focused_target_changed.emit(faction_id, new_target)


func clear_focused_target(faction_id: int) -> void:
	set_focused_target(faction_id, null)


## Geçerli (canlı + hala düşman) odak hedefini döndürür; geçersizse otomatik temizler.
func get_focused_target(faction_id: int) -> Node3D:
	if not _focused_targets.has(faction_id):
		return null
	var raw_target: Variant = _focused_targets[faction_id]
	if is_instance_valid(raw_target):
		var target: Node3D = raw_target as Node3D
		if _is_valid_focus_candidate(faction_id, target):
			return target
	_focused_targets.erase(faction_id)
	focused_target_changed.emit(faction_id, null)
	return null


func set_focus_leash_bonus(faction_id: int, bonus: float) -> void:
	_focus_leash_bonus[faction_id] = maxf(0.0, bonus)


func get_focus_leash_bonus(faction_id: int) -> float:
	return float(_focus_leash_bonus.get(faction_id, 0.0))


func _is_valid_focus_candidate(faction_id: int, target: Node3D) -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	var h: HealthComponent = get_unit_health(target)
	if h == null or h.is_dead:
		return false
	return h.faction_id != faction_id


func start_opening_grace(duration: float) -> void:
	_opening_grace_timer = maxf(0.0, duration)


func is_player_protected_by_grace() -> bool:
	return _opening_grace_timer > 0.0


func set_max_simultaneous_attackers_on_player(count: int) -> void:
	max_simultaneous_attackers_on_player = maxi(1, count)


func set_rival_attack_slot_limits(solo_max: int, max_total: int) -> void:
	solo_rival_max_attackers = maxi(1, solo_max)
	max_rival_attackers = maxi(solo_rival_max_attackers, max_total)


func register_map_layout(
	center: Vector3,
	bounds_min: Vector3,
	bounds_max: Vector3,
	walkable_points: Array[Vector3],
	cell_size: float = 1.0
) -> void:
	map_center = center
	map_bounds_min = bounds_min
	map_bounds_max = bounds_max
	valid_walkable_points = []
	valid_walkable_points.assign(walkable_points)
	_navigator = GridNavigator.new(valid_walkable_points, cell_size) if not walkable_points.is_empty() else null
	_navigator_register_frame = Engine.get_physics_frames()


## Sadece zaten inşa edilmiş yol bulucuyu döndürür (dünya erişimi gerektirmez; sıcak döngüler için).
func get_built_navigator() -> GridNavigator:
	if _navigator != null and _navigator.is_built():
		return _navigator
	return null


## Hazırsa yol bulucuyu döndürür; harita kaydedilmediyse veya henüz inşa edilemiyorsa null.
func get_navigator(world: World3D) -> GridNavigator:
	if _navigator == null:
		return null
	if not _navigator.is_built():
		if Engine.get_physics_frames() - _navigator_register_frame < NAVIGATOR_BUILD_DELAY_FRAMES:
			return null
		if not _navigator.ensure_built(world):
			return null
	return _navigator


func get_random_walkable_point(avoid_pos: Vector3 = Vector3.ZERO, min_dist: float = 0.0) -> Vector3:
	if valid_walkable_points.is_empty():
		return map_center

	var min_dist_sq: float = min_dist * min_dist
	var best_fallback: Vector3 = valid_walkable_points[randi() % valid_walkable_points.size()]
	var best_dist_sq: float = -1.0

	for _attempt: int in range(12):
		var candidate: Vector3 = valid_walkable_points[randi() % valid_walkable_points.size()]
		var diff: Vector3 = candidate - avoid_pos
		diff.y = 0.0
		var dist_sq: float = diff.length_squared()
		if dist_sq >= min_dist_sq:
			return candidate
		if dist_sq > best_dist_sq:
			best_dist_sq = dist_sq
			best_fallback = candidate

	return best_fallback


func is_near_map_edge(world_pos: Vector3, margin: float = 2.5) -> bool:
	return (
		world_pos.x <= map_bounds_min.x + margin
		or world_pos.x >= map_bounds_max.x - margin
		or world_pos.z <= map_bounds_min.z + margin
		or world_pos.z >= map_bounds_max.z - margin
	)


func register_leader(faction_id: int, leader_node: Node3D, color: Color) -> void:
	if not is_instance_valid(leader_node):
		return
	var data: FactionData = _get_or_create_faction(faction_id)
	# Lider aynı zamanda members listesinde tutulmuyor; varsa temizle.
	var member_idx: int = data.members.find(leader_node)
	if member_idx != -1:
		data.members.remove_at(member_idx)
	data.leader = leader_node
	data.color = color
	_combatants_dirty = true
	leader_registered.emit(faction_id, leader_node)


func unregister_leader(faction_id: int, leader_node: Node3D) -> void:
	if not _factions.has(faction_id):
		return
	var data: FactionData = _factions[faction_id] as FactionData
	if data.leader == leader_node:
		data.leader = null
	if leader_node != null:
		var uid: int = leader_node.get_instance_id()
		_health_cache.erase(uid)
		_combat_cache.erase(uid)
		_clear_slots_for_target(uid)
	_combatants_dirty = true
	release_attack_slot(leader_node)


func register_unit(faction_id: int, unit: Node3D) -> void:
	if not is_instance_valid(unit):
		return
	var data: FactionData = _get_or_create_faction(faction_id)
	_prune_invalid_members(data)
	if data.leader == unit:
		return
	if not data.members.has(unit):
		data.members.append(unit)
		_combatants_dirty = true
		unit_registered.emit(faction_id, unit)


func unregister_unit(faction_id: int, unit: Node3D) -> void:
	if not _factions.has(faction_id):
		return
	var data: FactionData = _factions[faction_id] as FactionData
	var idx: int = data.members.find(unit)
	if idx != -1:
		data.members.remove_at(idx)
		unit_unregistered.emit(faction_id, unit)
	if data.leader == unit:
		data.leader = null
	if unit != null:
		var uid: int = unit.get_instance_id()
		_health_cache.erase(uid)
		_combat_cache.erase(uid)
	_combatants_dirty = true
	release_attack_slot(unit)
	_prune_invalid_members(data)


func convert_unit(unit: Node3D, new_faction_id: int) -> void:
	if not is_instance_valid(unit) or unit.is_queued_for_deletion():
		return

	var old_faction_id: int = _resolve_unit_faction(unit)
	if old_faction_id == new_faction_id:
		return

	unregister_unit(old_faction_id, unit)
	register_unit(new_faction_id, unit)

	var new_color: Color = get_faction_color(new_faction_id)
	if unit.has_method("apply_faction_conversion"):
		unit.call("apply_faction_conversion", new_faction_id, new_color)

	unit_converted.emit(unit, old_faction_id, new_faction_id)


func notify_enemy_killed(victim: Node3D, old_faction_id: int, killer_faction_id: int, was_recruited: bool) -> void:
	enemy_killed.emit(victim, old_faction_id, killer_faction_id, was_recruited)


func promote_new_leader(faction_id: int, former_leader_pos: Vector3 = Vector3.ZERO) -> Node3D:
	if faction_id <= PLAYER_FACTION_ID:
		return null
	if not _factions.has(faction_id):
		return null

	var data: FactionData = _factions[faction_id] as FactionData
	_prune_invalid_members(data)

	var best_candidate: Node3D = null
	var best_score: float = -INF

	for member: Node3D in data.members:
		if not _is_unit_alive(member):
			continue
		var hp_score: float = _get_unit_hp(member)
		var dist_penalty: float = 0.0
		if former_leader_pos != Vector3.ZERO:
			var diff: Vector3 = member.global_position - former_leader_pos
			diff.y = 0.0
			dist_penalty = diff.length() * 3.0
		var score: float = hp_score - dist_penalty
		if score > best_score:
			best_score = score
			best_candidate = member

	if best_candidate == null:
		data.leader = null
		faction_eliminated.emit(faction_id)
		return null

	var idx: int = data.members.find(best_candidate)
	if idx != -1:
		data.members.remove_at(idx)

	data.leader = best_candidate
	_combatants_dirty = true
	if best_candidate.has_method("promote_to_faction_leader"):
		best_candidate.call("promote_to_faction_leader", faction_id, data.color)

	leader_registered.emit(faction_id, best_candidate)
	leader_promoted.emit(faction_id, best_candidate)
	return best_candidate


func get_faction_members(faction_id: int) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if not _factions.has(faction_id):
		return result
	var data: FactionData = _factions[faction_id] as FactionData
	_prune_invalid_members(data)
	for member: Node3D in data.members:
		result.append(member)
	return result


## Tahsissiz salt-okunur üye erişimi (AI/fizik sıcak döngüleri için).
func get_faction_members_raw(faction_id: int) -> Array[Node3D]:
	if not _factions.has(faction_id):
		return []
	var data: FactionData = _factions[faction_id] as FactionData
	return data.members


func get_faction_leader(faction_id: int) -> Node3D:
	if not _factions.has(faction_id):
		return null
	var data: FactionData = _factions[faction_id] as FactionData
	if not is_instance_valid(data.leader) or data.leader.is_queued_for_deletion():
		data.leader = null
		return null
	return data.leader


func get_faction_color(faction_id: int) -> Color:
	var data: FactionData = _get_or_create_faction(faction_id)
	return data.color


func is_non_combatant_pivot(node: Node3D) -> bool:
	# Pivot modu sadece oyuncuda var; has_method/call yerine tip kontrolü (sıcak döngülerde çok daha ucuz).
	if not (node is Player) or not is_instance_valid(node):
		return false
	return (node as Player).is_pivot_mode()


func mark_combatants_dirty() -> void:
	_combatants_dirty = true


func clear_attack_slots_targeting(target: Node3D) -> void:
	if target == null:
		return
	_clear_slots_for_target(target.get_instance_id())


func get_faction_size(faction_id: int) -> int:
	var stats: PackedFloat32Array = _get_faction_stats(faction_id)
	return int(stats[0]) if not stats.is_empty() else 0


func get_faction_follower_count(faction_id: int) -> int:
	var stats: PackedFloat32Array = _get_faction_stats(faction_id)
	return int(stats[1]) if not stats.is_empty() else 0


func is_faction_leader_node(node: Node3D) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return false
	var fid: int = _resolve_unit_faction(node)
	if fid <= NEUTRAL_FACTION_ID:
		return false
	return get_faction_leader(fid) == node


func get_allowed_attackers_for_leader(leader: Node3D) -> int:
	if not is_instance_valid(leader):
		return 1
	var fid: int = _resolve_unit_faction(leader)
	if fid == PLAYER_FACTION_ID:
		var player_level: int = 1
		if leader.has_method("get_class_level"):
			player_level = int(leader.call("get_class_level"))
		elif is_instance_valid(ProgressionManager):
			player_level = ProgressionManager.get_active_player_class_level()
		if player_level < multi_attacker_unlock_level:
			return maxi(1, early_level_max_attackers_on_player)
		var scaled: int = early_level_max_attackers_on_player + (player_level - multi_attacker_unlock_level + 1)
		return clampi(scaled, 1, maxi(1, max_simultaneous_attackers_on_player))
	if fid > PLAYER_FACTION_ID:
		var follower_count: int = get_faction_follower_count(fid)
		var allowed: int = clampi(
			solo_rival_max_attackers + follower_count,
			1,
			maxi(solo_rival_max_attackers, max_rival_attackers)
		)
		# Oyuncu bu lideri odak hedefi yaptıysa ordusunun daha fazlası aynı anda vurabilsin.
		if _focused_targets.has(PLAYER_FACTION_ID) and _focused_targets[PLAYER_FACTION_ID] == leader:
			allowed += maxi(0, focus_extra_attack_slots)
		return allowed
	return 99


func get_faction_power(faction_id: int) -> float:
	var stats: PackedFloat32Array = _get_faction_stats(faction_id)
	return stats[2] if not stats.is_empty() else 0.0


## Fraksiyon boyutu / takipçi sayısı / güç: botlar bunları her karar turunda her rakip için sorar.
## Üyeleri her çağrıda gezmek yerine fizik karesi başına (veya kadro değişince) bir kez hesaplanır.
## Dönüş: [boyut, takipçi_sayısı, güç] veya fraksiyon yoksa boş dizi.
func _get_faction_stats(faction_id: int) -> PackedFloat32Array:
	if not _factions.has(faction_id):
		return PackedFloat32Array()
	var cur_frame: int = Engine.get_physics_frames()
	if _faction_stats_frame != cur_frame or _faction_stats_version != _combatants_version or _combatants_dirty:
		get_all_combatants_cached()
		_faction_stats_frame = cur_frame
		_faction_stats_version = _combatants_version
		_faction_stats_cache.clear()
	var cached: Variant = _faction_stats_cache.get(faction_id)
	if cached != null:
		return cached as PackedFloat32Array

	var data: FactionData = _factions[faction_id] as FactionData
	_prune_invalid_members(data)
	var size: int = 0
	var followers: int = 0
	var total_power: float = 0.0
	if is_instance_valid(data.leader) and not data.leader.is_queued_for_deletion() and not is_non_combatant_pivot(data.leader) and _is_unit_alive(data.leader):
		size += 1
		total_power += _compute_unit_power(data.leader)
	for member: Node3D in data.members:
		if _is_unit_alive(member):
			size += 1
			followers += 1
			total_power += _compute_unit_power(member)
	var result := PackedFloat32Array([float(size), float(followers), total_power])
	_faction_stats_cache[faction_id] = result
	return result


func get_active_leader_factions(exclude_faction_id: int = -1) -> Array[int]:
	var active: Array[int] = []
	for key: Variant in _factions.keys():
		var fid: int = int(key)
		if fid <= NEUTRAL_FACTION_ID or fid == exclude_faction_id:
			continue
		var leader: Node3D = get_faction_leader(fid)
		if leader != null:
			if is_non_combatant_pivot(leader):
				if get_faction_follower_count(fid) > 0:
					active.append(fid)
			elif _is_unit_alive(leader):
				active.append(fid)
	return active


func get_active_rival_factions() -> Array[int]:
	return get_active_leader_factions(PLAYER_FACTION_ID)


func get_neutral_unit_count() -> int:
	return get_faction_size(NEUTRAL_FACTION_ID)


func get_total_active_unit_count() -> int:
	var total: int = 0
	for key: Variant in _factions.keys():
		total += get_faction_size(int(key))
	return total


func get_reusable_eliminated_rival_faction_id() -> int:
	var existing_ids: Array[int] = []
	for key: Variant in _factions.keys():
		var fid: int = int(key)
		if fid > PLAYER_FACTION_ID:
			existing_ids.append(fid)
	existing_ids.sort()
	for fid: int in existing_ids:
		if get_faction_size(fid) == 0:
			return fid
	return -1


func is_hostile(attacker_faction_id: int, target_faction_id: int) -> bool:
	if attacker_faction_id == target_faction_id:
		return false
	if attacker_faction_id == NEUTRAL_FACTION_ID and target_faction_id == NEUTRAL_FACTION_ID:
		return false
	return true


func get_all_combatants() -> Array[Node3D]:
	return get_all_combatants_cached().duplicate()


## Her fizik karesinde en fazla bir kez yenilenen, tahsissiz savaşçı listesi.
func get_all_combatants_cached() -> Array[Node3D]:
	var cur_frame: int = Engine.get_physics_frames()
	if not _combatants_dirty and _combatants_cache_frame == cur_frame:
		return _combatants_cache

	_combatants_cache.clear()
	for key: Variant in _factions.keys():
		var data: FactionData = _factions[key] as FactionData
		if is_instance_valid(data.leader) and not data.leader.is_queued_for_deletion():
			if not is_non_combatant_pivot(data.leader):
				_combatants_cache.append(data.leader)
		else:
			data.leader = null
		_prune_invalid_members(data)
		for member: Node3D in data.members:
			_combatants_cache.append(member)

	_combatants_dirty = false
	_combatants_cache_frame = cur_frame
	_combatants_version += 1
	return _combatants_cache


func _ensure_spatial_index() -> void:
	get_all_combatants_cached()
	var cur_frame: int = Engine.get_physics_frames()
	if _spatial_frame == cur_frame and _spatial_version == _combatants_version:
		return
	_spatial_frame = cur_frame
	_spatial_version = _combatants_version

	spatial_nodes.clear()
	spatial_healths.clear()
	spatial_positions.resize(0)
	_spatial_buckets.clear()
	var inv_cell: float = 1.0 / SPATIAL_CELL_SIZE
	for node: Node3D in _combatants_cache:
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var health: HealthComponent = get_unit_health(node)
		if health == null or health.is_dead:
			continue
		var pos: Vector3 = node.global_position
		var idx: int = spatial_nodes.size()
		spatial_nodes.append(node)
		spatial_healths.append(health)
		spatial_positions.append(pos)
		var key := Vector2i(floori(pos.x * inv_cell), floori(pos.z * inv_cell))
		var bucket: Variant = _spatial_buckets.get(key)
		if bucket == null:
			_spatial_buckets[key] = PackedInt32Array([idx])
		else:
			var arr: PackedInt32Array = bucket
			arr.append(idx)
			_spatial_buckets[key] = arr


## origin çevresinde radius (yatay) içindeki savaşçıların uzamsal indekslerini döndürür.
## Sonuçlar spatial_nodes / spatial_positions / spatial_healths ile okunur ve sadece bu fizik karesinde geçerlidir.
func query_spatial(origin: Vector3, radius: float) -> PackedInt32Array:
	_ensure_spatial_index()
	var result := PackedInt32Array()
	if spatial_nodes.is_empty():
		return result
	var inv_cell: float = 1.0 / SPATIAL_CELL_SIZE
	var r_sq: float = radius * radius
	var min_x: int = floori((origin.x - radius) * inv_cell)
	var max_x: int = floori((origin.x + radius) * inv_cell)
	var min_z: int = floori((origin.z - radius) * inv_cell)
	var max_z: int = floori((origin.z + radius) * inv_cell)
	for cx: int in range(min_x, max_x + 1):
		for cz: int in range(min_z, max_z + 1):
			var bucket: Variant = _spatial_buckets.get(Vector2i(cx, cz))
			if bucket == null:
				continue
			for idx: int in (bucket as PackedInt32Array):
				var p: Vector3 = spatial_positions[idx]
				var dx: float = p.x - origin.x
				var dz: float = p.z - origin.z
				if dx * dx + dz * dz <= r_sq:
					result.append(idx)
	return result


func get_unit_health(unit: Node3D) -> HealthComponent:
	if not is_instance_valid(unit):
		return null
	var uid: int = unit.get_instance_id()
	if _health_cache.has(uid):
		var cached: HealthComponent = _health_cache[uid] as HealthComponent
		if is_instance_valid(cached):
			return cached
	var health_node: HealthComponent = unit.get_node_or_null("HealthComponent") as HealthComponent
	if health_node != null:
		_health_cache[uid] = health_node
	return health_node


func get_unit_combat(unit: Node3D) -> MeleeCombatComponent:
	if not is_instance_valid(unit):
		return null
	var uid: int = unit.get_instance_id()
	if _combat_cache.has(uid):
		var cached: MeleeCombatComponent = _combat_cache[uid] as MeleeCombatComponent
		if is_instance_valid(cached):
			return cached
	var combat_node: MeleeCombatComponent = unit.get_node_or_null("MeleeCombatComponent") as MeleeCombatComponent
	if combat_node != null:
		_combat_cache[uid] = combat_node
	return combat_node


func get_faction_allies(faction_id: int, exclude: Node3D = null) -> Array[Node3D]:
	var allies: Array[Node3D] = []
	if not _factions.has(faction_id):
		return allies
	var data: FactionData = _factions[faction_id] as FactionData
	if is_instance_valid(data.leader) and not data.leader.is_queued_for_deletion() and not is_non_combatant_pivot(data.leader) and data.leader != exclude:
		allies.append(data.leader)
	_prune_invalid_members(data)
	for member: Node3D in data.members:
		if member != exclude and not allies.has(member):
			allies.append(member)
	return allies


func get_nearest_squad_member(faction_id: int, origin: Vector3, exclude: Node3D = null) -> Node3D:
	var members: Array[Node3D] = get_faction_members(faction_id)
	var nearest: Node3D = null
	var nearest_dist_sq: float = INF

	for member: Node3D in members:
		if member == exclude:
			continue
		if not _is_unit_alive(member):
			continue
		var delta: Vector3 = member.global_position - origin
		delta.y = 0.0
		var dist_sq: float = delta.length_squared()
		if dist_sq < nearest_dist_sq:
			nearest_dist_sq = dist_sq
			nearest = member

	return nearest


func has_free_attack_slot(target: Node3D, attacker: Node3D = null) -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	if not is_faction_leader_node(target):
		return true

	var target_id: int = target.get_instance_id()
	_prune_leader_attack_slots(target_id, target)
	var slots: Array[Node3D] = _get_slots_for_target(target_id)
	if attacker != null and slots.has(attacker):
		return true
	return slots.size() < get_allowed_attackers_for_leader(target)


func request_attack_slot(attacker: Node3D, target: Node3D) -> bool:
	if not is_instance_valid(attacker) or attacker.is_queued_for_deletion() or not is_instance_valid(target):
		return false

	if not is_faction_leader_node(target):
		release_attack_slot(attacker)
		return true

	var attacker_id: int = attacker.get_instance_id()
	var target_id: int = target.get_instance_id()

	# Başka bir liderde tuttuğu eski slot varsa önce onu bırak.
	if _attacker_slot_target.has(attacker_id):
		var prev_target_id: int = int(_attacker_slot_target[attacker_id])
		if prev_target_id != target_id:
			release_attack_slot(attacker)

	_prune_leader_attack_slots(target_id, target)

	var slots: Array[Node3D] = _get_slots_for_target(target_id)
	var waiters: Array[Node3D] = _get_waiters_for_target(target_id)

	if slots.has(attacker):
		_attacker_slot_target[attacker_id] = target_id
		return true

	var max_slots: int = get_allowed_attackers_for_leader(target)
	if slots.size() < max_slots:
		_assign_leader_attack_slot(target_id, attacker)
		return true

	# Saldıran kişi hedef lidere mevcut slottaki birinden belirgin şekilde yakınsa yer değiştir.
	var attacker_dist_sq: float = _horizontal_dist_sq(attacker.global_position, target.global_position)
	var farthest_idx: int = -1
	var farthest_dist_sq: float = attacker_dist_sq + 2.25

	for i: int in range(slots.size()):
		var holder: Node3D = slots[i]
		var holder_dist_sq: float = _horizontal_dist_sq(holder.global_position, target.global_position)
		if holder_dist_sq > farthest_dist_sq:
			farthest_dist_sq = holder_dist_sq
			farthest_idx = i

	if farthest_idx != -1:
		var displaced: Node3D = slots[farthest_idx]
		slots[farthest_idx] = attacker
		waiters.erase(attacker)
		_attacker_slot_target[attacker_id] = target_id
		_connect_slot_lifecycle_signals(attacker)
		if is_instance_valid(displaced) and not displaced.is_queued_for_deletion():
			if not waiters.has(displaced):
				waiters.append(displaced)
			_attacker_slot_target[displaced.get_instance_id()] = target_id
		attack_slot_assigned.emit(attacker)
		return true

	if not waiters.has(attacker):
		waiters.append(attacker)
		_attacker_slot_target[attacker_id] = target_id
		_connect_slot_lifecycle_signals(attacker)

	return false


func release_slot(attacker: Node3D) -> void:
	release_attack_slot(attacker)


func release_attack_slot(attacker: Node3D) -> void:
	if attacker == null:
		return

	var attacker_id: int = attacker.get_instance_id()
	if _attacker_slot_target.has(attacker_id):
		var target_id: int = int(_attacker_slot_target[attacker_id])
		_attacker_slot_target.erase(attacker_id)
		_remove_attacker_from_target(target_id, attacker)
		return

	# Güvenli fallback: haritada kayıtlı herhangi bir lider listesindeyse temizle.
	for tid_key: Variant in _leader_attack_slots.keys():
		var tid: int = int(tid_key)
		var slots: Array[Node3D] = _leader_attack_slots[tid] as Array[Node3D]
		var waiters: Array[Node3D] = _get_waiters_for_target(tid)
		if slots.has(attacker) or waiters.has(attacker):
			_remove_attacker_from_target(tid, attacker)
			return


func get_effective_player_attack_slots() -> int:
	return maxi(1, max_simultaneous_attackers_on_player)


func _get_slots_for_target(target_id: int) -> Array[Node3D]:
	if not _leader_attack_slots.has(target_id):
		var arr: Array[Node3D] = []
		_leader_attack_slots[target_id] = arr
	return _leader_attack_slots[target_id] as Array[Node3D]


func _get_waiters_for_target(target_id: int) -> Array[Node3D]:
	if not _leader_attack_waiters.has(target_id):
		var arr: Array[Node3D] = []
		_leader_attack_waiters[target_id] = arr
	return _leader_attack_waiters[target_id] as Array[Node3D]


func _clear_slots_for_target(target_id: int) -> void:
	if _leader_attack_slots.has(target_id):
		var slots: Array[Node3D] = _leader_attack_slots[target_id] as Array[Node3D]
		for u: Node3D in slots:
			if u != null:
				_attacker_slot_target.erase(u.get_instance_id())
		_leader_attack_slots.erase(target_id)
	if _leader_attack_waiters.has(target_id):
		var waiters: Array[Node3D] = _leader_attack_waiters[target_id] as Array[Node3D]
		for u: Node3D in waiters:
			if u != null:
				_attacker_slot_target.erase(u.get_instance_id())
		_leader_attack_waiters.erase(target_id)


func _remove_attacker_from_target(target_id: int, attacker: Node3D) -> void:
	var waiters: Array[Node3D] = _get_waiters_for_target(target_id)
	waiters.erase(attacker)

	var slots: Array[Node3D] = _get_slots_for_target(target_id)
	var idx: int = slots.find(attacker)
	if idx == -1:
		return

	slots.remove_at(idx)
	attack_slot_released.emit(attacker)
	_promote_nearest_waiting_attacker_for_target(target_id)


func _assign_leader_attack_slot(target_id: int, attacker: Node3D) -> void:
	var waiters: Array[Node3D] = _get_waiters_for_target(target_id)
	var slots: Array[Node3D] = _get_slots_for_target(target_id)
	waiters.erase(attacker)
	if not slots.has(attacker):
		slots.append(attacker)
		_attacker_slot_target[attacker.get_instance_id()] = target_id
		_connect_slot_lifecycle_signals(attacker)
		attack_slot_assigned.emit(attacker)


func _connect_slot_lifecycle_signals(unit: Node3D) -> void:
	if not is_instance_valid(unit):
		return
	var exit_cb: Callable = _on_slot_unit_exiting.bind(unit)
	if not unit.tree_exiting.is_connected(exit_cb):
		unit.tree_exiting.connect(exit_cb, CONNECT_ONE_SHOT)

	var health: HealthComponent = get_unit_health(unit)
	if health != null:
		if not health.died.is_connected(_on_slot_unit_died):
			health.died.connect(_on_slot_unit_died)


func _on_slot_unit_exiting(unit: Node3D) -> void:
	release_attack_slot(unit)


func _on_slot_unit_died(victim: Node3D, _killer: Node3D, _killer_faction_id: int) -> void:
	release_attack_slot(victim)


func _resolve_leader_by_instance_id(target_id: int) -> Node3D:
	for key: Variant in _factions.keys():
		var data: FactionData = _factions[key] as FactionData
		if is_instance_valid(data.leader) and not data.leader.is_queued_for_deletion():
			if data.leader.get_instance_id() == target_id:
				return data.leader
	return null


func _promote_nearest_waiting_attacker_for_target(target_id: int) -> void:
	var target_leader: Node3D = _resolve_leader_by_instance_id(target_id)
	if not is_instance_valid(target_leader) or not _is_unit_alive(target_leader):
		_clear_slots_for_target(target_id)
		return

	_prune_leader_attack_slots(target_id, target_leader)
	var slots: Array[Node3D] = _get_slots_for_target(target_id)
	var waiters: Array[Node3D] = _get_waiters_for_target(target_id)
	var max_slots: int = get_allowed_attackers_for_leader(target_leader)
	if slots.size() >= max_slots:
		return

	var target_fid: int = _resolve_unit_faction(target_leader)
	while slots.size() < max_slots and not waiters.is_empty():
		var best_waiter: Node3D = null
		var best_dist_sq: float = 100.0
		for i: int in range(waiters.size() - 1, -1, -1):
			var waiter: Node3D = waiters[i]
			if not _is_valid_leader_attacker(waiter, target_leader, target_fid, slots):
				waiters.remove_at(i)
				if waiter != null:
					_attacker_slot_target.erase(waiter.get_instance_id())
				continue
			var dist_sq: float = _horizontal_dist_sq(waiter.global_position, target_leader.global_position)
			if dist_sq < best_dist_sq:
				best_dist_sq = dist_sq
				best_waiter = waiter

		if best_waiter == null:
			break
		_assign_leader_attack_slot(target_id, best_waiter)


func _is_valid_leader_attacker(
	unit: Node3D,
	target_leader: Node3D,
	target_fid: int,
	slots: Array[Node3D]
) -> bool:
	if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not _is_unit_alive(unit):
		return false
	if unit == target_leader:
		return false
	var attacker_fid: int = _resolve_unit_faction(unit)
	if not is_hostile(attacker_fid, target_fid):
		return false
	if slots.has(unit):
		return false
	if _horizontal_dist_sq(unit.global_position, target_leader.global_position) > 100.0:
		return false
	return true


func _prune_leader_attack_slots(target_id: int, target_leader: Node3D) -> void:
	var slots: Array[Node3D] = _get_slots_for_target(target_id)
	var waiters: Array[Node3D] = _get_waiters_for_target(target_id)
	var target_fid: int = _resolve_unit_faction(target_leader)
	var removed_any: bool = false

	for i: int in range(slots.size() - 1, -1, -1):
		var holder: Node3D = slots[i]
		if not is_instance_valid(holder) or holder.is_queued_for_deletion() or not _is_unit_alive(holder):
			slots.remove_at(i)
			if holder != null:
				_attacker_slot_target.erase(holder.get_instance_id())
			removed_any = true
			continue
		if not is_hostile(_resolve_unit_faction(holder), target_fid):
			slots.remove_at(i)
			_attacker_slot_target.erase(holder.get_instance_id())
			removed_any = true
			continue
		if _horizontal_dist_sq(holder.global_position, target_leader.global_position) > 36.0:
			slots.remove_at(i)
			_attacker_slot_target.erase(holder.get_instance_id())
			removed_any = true

	if removed_any and slots.size() < get_allowed_attackers_for_leader(target_leader):
		if is_instance_valid(target_leader) and _is_unit_alive(target_leader):
			var best_waiter: Node3D = null
			var best_dist_sq: float = 100.0
			for i: int in range(waiters.size() - 1, -1, -1):
				var waiter: Node3D = waiters[i]
				if not _is_valid_leader_attacker(waiter, target_leader, target_fid, slots):
					waiters.remove_at(i)
					if waiter != null:
						_attacker_slot_target.erase(waiter.get_instance_id())
					continue
				var dist_sq: float = _horizontal_dist_sq(waiter.global_position, target_leader.global_position)
				if dist_sq < best_dist_sq:
					best_dist_sq = dist_sq
					best_waiter = waiter
			if best_waiter != null:
				_assign_leader_attack_slot(target_id, best_waiter)


func _get_or_create_faction(faction_id: int) -> FactionData:
	if _factions.has(faction_id):
		return _factions[faction_id] as FactionData
	var default_color: Color = _get_default_color(faction_id)
	var data: FactionData = FactionData.new(faction_id, default_color)
	_factions[faction_id] = data
	return data


func _get_default_color(faction_id: int) -> Color:
	if faction_id == NEUTRAL_FACTION_ID:
		return DEFAULT_NEUTRAL_COLOR
	if faction_id == PLAYER_FACTION_ID:
		return DEFAULT_PLAYER_COLOR
	var palette: Array[Color] = [
		Color(1.00, 0.80, 0.16, 1.0),
		Color(0.68, 0.36, 1.00, 1.0),
		Color(0.28, 0.92, 0.42, 1.0),
		Color(1.00, 0.58, 0.14, 1.0),
		Color(0.18, 0.90, 0.72, 1.0),
		Color(0.46, 0.54, 1.00, 1.0),
		Color(0.76, 0.96, 0.22, 1.0),
		Color(0.86, 0.54, 1.00, 1.0)
	]
	var palette_idx: int = faction_id - 2
	if palette_idx >= 0 and palette_idx < palette.size():
		return palette[palette_idx]
	# Kırmızı (0.0..0.08 ve 0.86..1.0) ve oyuncu mavisi (0.50..0.58) dışında rastgele güvenli ton
	var safe_hues: Array[float] = [0.12, 0.17, 0.28, 0.38, 0.45, 0.65, 0.74, 0.81]
	var hue: float = safe_hues[absi(faction_id) % safe_hues.size()]
	return Color.from_hsv(hue, 0.78, 0.96, 1.0)


func _prune_invalid_members(data: FactionData) -> void:
	for i: int in range(data.members.size() - 1, -1, -1):
		var member: Node3D = data.members[i]
		if not is_instance_valid(member) or member.is_queued_for_deletion():
			data.members.remove_at(i)


func _resolve_unit_faction(unit: Node3D) -> int:
	var health_node: HealthComponent = get_unit_health(unit)
	if health_node != null:
		return health_node.faction_id
	if unit.has_method("get_faction_id"):
		return int(unit.call("get_faction_id"))
	for key: Variant in _factions.keys():
		var data: FactionData = _factions[key] as FactionData
		if data.leader == unit or data.members.has(unit):
			return data.faction_id
	return NEUTRAL_FACTION_ID


func _is_unit_alive(unit: Node3D) -> bool:
	var health_node: HealthComponent = get_unit_health(unit)
	if health_node != null:
		return not health_node.is_dead
	return true


func _get_unit_hp(unit: Node3D) -> float:
	var health_node: HealthComponent = get_unit_health(unit)
	if health_node != null:
		return health_node.current_hp
	return 100.0


func _compute_unit_power(unit: Node3D) -> float:
	var weight: float = 1.0
	if unit.has_method("get_power_weight"):
		weight = float(unit.call("get_power_weight"))
	return (100.0 * weight) + _get_unit_hp(unit)


func _horizontal_dist_sq(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return dx * dx + dz * dz
