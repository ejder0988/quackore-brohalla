extends Node

enum MatchState {
	INTRO,
	PLAYING,
	GAME_OVER
}

const NEUTRAL_FACTION_ID: int = 0
const PLAYER_FACTION_ID: int = 1

const DEFAULT_NEUTRAL_COLOR: Color = Color(0.82, 0.82, 0.86, 1.0)
const DEFAULT_PLAYER_COLOR: Color = Color(0.2, 0.78, 1.0, 1.0)

signal match_state_changed(new_state: MatchState)
signal leader_registered(faction_id: int, leader: Node3D)
signal leader_promoted(faction_id: int, new_leader: Node3D)
signal faction_eliminated(faction_id: int)
signal unit_registered(faction_id: int, unit: Node3D)
signal unit_unregistered(faction_id: int, unit: Node3D)
signal unit_converted(unit: Node3D, old_faction_id: int, new_faction_id: int)


class FactionData:
	var faction_id: int = 0
	var leader: Node3D = null
	var color: Color = Color.WHITE
	var members: Array[Node3D] = []

	func _init(p_faction_id: int, p_color: Color) -> void:
		faction_id = p_faction_id
		color = p_color


var match_state: MatchState = MatchState.PLAYING
var match_elapsed_time: float = 0.0
var max_simultaneous_attackers_on_player: int = 2

var map_center: Vector3 = Vector3.ZERO
var map_bounds_min: Vector3 = Vector3(-12.0, 0.0, -12.0)
var map_bounds_max: Vector3 = Vector3(12.0, 0.0, 12.0)
var valid_walkable_points: Array[Vector3] = []

var _factions: Dictionary = {}
var _opening_grace_timer: float = 0.0
var _player_attack_slots: Array[Node3D] = []


func _ready() -> void:
	_get_or_create_faction(NEUTRAL_FACTION_ID)
	_get_or_create_faction(PLAYER_FACTION_ID)


func _physics_process(delta: float) -> void:
	if match_state != MatchState.PLAYING:
		return

	match_elapsed_time += delta
	if _opening_grace_timer > 0.0:
		_opening_grace_timer = maxf(0.0, _opening_grace_timer - delta)


func reset_match_runtime() -> void:
	match_elapsed_time = 0.0
	_opening_grace_timer = 0.0
	_player_attack_slots.clear()


func set_match_state(new_state: MatchState) -> void:
	if match_state == new_state:
		return
	match_state = new_state
	if new_state == MatchState.INTRO:
		match_elapsed_time = 0.0
		_player_attack_slots.clear()
	match_state_changed.emit(new_state)


func is_gameplay_active() -> bool:
	return match_state == MatchState.PLAYING


func start_opening_grace(duration: float) -> void:
	_opening_grace_timer = maxf(0.0, duration)


func is_player_protected_by_grace() -> bool:
	return _opening_grace_timer > 0.0


func set_max_simultaneous_attackers_on_player(count: int) -> void:
	max_simultaneous_attackers_on_player = maxi(1, count)


func register_map_layout(
	center: Vector3,
	bounds_min: Vector3,
	bounds_max: Vector3,
	walkable_points: Array[Vector3]
) -> void:
	map_center = center
	map_bounds_min = bounds_min
	map_bounds_max = bounds_max
	valid_walkable_points = []
	valid_walkable_points.assign(walkable_points)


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
	leader_registered.emit(faction_id, leader_node)


func unregister_leader(faction_id: int, leader_node: Node3D) -> void:
	if not _factions.has(faction_id):
		return
	var data: FactionData = _factions[faction_id] as FactionData
	if data.leader == leader_node:
		data.leader = null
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


func get_faction_size(faction_id: int) -> int:
	if not _factions.has(faction_id):
		return 0
	var data: FactionData = _factions[faction_id] as FactionData
	_prune_invalid_members(data)
	var count: int = 0
	if is_instance_valid(data.leader) and not data.leader.is_queued_for_deletion() and _is_unit_alive(data.leader):
		count += 1
	for member: Node3D in data.members:
		if _is_unit_alive(member):
			count += 1
	return count


func get_faction_power(faction_id: int) -> float:
	if not _factions.has(faction_id):
		return 0.0
	var data: FactionData = _factions[faction_id] as FactionData
	_prune_invalid_members(data)

	var total_power: float = 0.0
	if is_instance_valid(data.leader) and not data.leader.is_queued_for_deletion() and _is_unit_alive(data.leader):
		total_power += _compute_unit_power(data.leader)
	for member: Node3D in data.members:
		if _is_unit_alive(member):
			total_power += _compute_unit_power(member)
	return total_power


func get_active_leader_factions(exclude_faction_id: int = -1) -> Array[int]:
	var active: Array[int] = []
	for key: Variant in _factions.keys():
		var fid: int = int(key)
		if fid <= NEUTRAL_FACTION_ID or fid == exclude_faction_id:
			continue
		var leader: Node3D = get_faction_leader(fid)
		if leader != null and _is_unit_alive(leader):
			active.append(fid)
	return active


func is_hostile(attacker_faction_id: int, target_faction_id: int) -> bool:
	if attacker_faction_id == target_faction_id:
		return false
	if attacker_faction_id == NEUTRAL_FACTION_ID and target_faction_id == NEUTRAL_FACTION_ID:
		return false
	return true


func get_all_combatants() -> Array[Node3D]:
	var combatants: Array[Node3D] = []
	for key: Variant in _factions.keys():
		var data: FactionData = _factions[key] as FactionData
		if is_instance_valid(data.leader) and not data.leader.is_queued_for_deletion():
			if not combatants.has(data.leader):
				combatants.append(data.leader)
		_prune_invalid_members(data)
		for member: Node3D in data.members:
			if not combatants.has(member):
				combatants.append(member)
	return combatants


func get_faction_allies(faction_id: int, exclude: Node3D = null) -> Array[Node3D]:
	var allies: Array[Node3D] = []
	if not _factions.has(faction_id):
		return allies
	var data: FactionData = _factions[faction_id] as FactionData
	if is_instance_valid(data.leader) and not data.leader.is_queued_for_deletion() and data.leader != exclude:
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


func request_attack_slot(attacker: Node3D, target: Node3D) -> bool:
	if not is_instance_valid(attacker) or not is_instance_valid(target):
		return false

	var player_leader: Node3D = get_faction_leader(PLAYER_FACTION_ID)
	if target != player_leader:
		release_attack_slot(attacker)
		return true

	_prune_player_attack_slots(player_leader)

	if _player_attack_slots.has(attacker):
		return true

	var max_slots: int = get_effective_player_attack_slots()
	if _player_attack_slots.size() < max_slots:
		_player_attack_slots.append(attacker)
		return true

	# Eğer saldıran kişi oyuncuya mevcut slottaki birinden belirgin şekilde yakınsa yer değiştir.
	var attacker_dist_sq: float = _horizontal_dist_sq(attacker.global_position, player_leader.global_position)
	var farthest_idx: int = -1
	var farthest_dist_sq: float = attacker_dist_sq + 2.25

	for i: int in range(_player_attack_slots.size()):
		var holder: Node3D = _player_attack_slots[i]
		var holder_dist_sq: float = _horizontal_dist_sq(holder.global_position, player_leader.global_position)
		if holder_dist_sq > farthest_dist_sq:
			farthest_dist_sq = holder_dist_sq
			farthest_idx = i

	if farthest_idx != -1:
		_player_attack_slots[farthest_idx] = attacker
		return true

	return false


func release_attack_slot(attacker: Node3D) -> void:
	var idx: int = _player_attack_slots.find(attacker)
	if idx != -1:
		_player_attack_slots.remove_at(idx)


func get_effective_player_attack_slots() -> int:
	return maxi(1, max_simultaneous_attackers_on_player)


func _prune_player_attack_slots(player_leader: Node3D) -> void:
	for i: int in range(_player_attack_slots.size() - 1, -1, -1):
		var holder: Node3D = _player_attack_slots[i]
		if not is_instance_valid(holder) or holder.is_queued_for_deletion() or not _is_unit_alive(holder):
			_player_attack_slots.remove_at(i)
			continue
		if _resolve_unit_faction(holder) == PLAYER_FACTION_ID:
			_player_attack_slots.remove_at(i)
			continue
		if is_instance_valid(player_leader):
			if _horizontal_dist_sq(holder.global_position, player_leader.global_position) > 36.0:
				_player_attack_slots.remove_at(i)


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
		Color(0.95, 0.28, 0.24, 1.0),
		Color(0.98, 0.78, 0.16, 1.0),
		Color(0.72, 0.34, 0.96, 1.0),
		Color(0.98, 0.50, 0.14, 1.0),
		Color(0.28, 0.90, 0.42, 1.0),
		Color(0.96, 0.32, 0.68, 1.0)
	]
	var palette_idx: int = faction_id - 2
	if palette_idx >= 0 and palette_idx < palette.size():
		return palette[palette_idx]
	var hue: float = fposmod(float(faction_id) * 0.27, 1.0)
	return Color.from_hsv(hue, 0.80, 0.96, 1.0)


func _prune_invalid_members(data: FactionData) -> void:
	for i: int in range(data.members.size() - 1, -1, -1):
		var member: Node3D = data.members[i]
		if not is_instance_valid(member) or member.is_queued_for_deletion():
			data.members.remove_at(i)


func _resolve_unit_faction(unit: Node3D) -> int:
	if unit.has_method("get_faction_id"):
		return int(unit.call("get_faction_id"))
	var health_node: Node = unit.get_node_or_null("HealthComponent")
	if health_node is HealthComponent:
		return (health_node as HealthComponent).faction_id
	for key: Variant in _factions.keys():
		var data: FactionData = _factions[key] as FactionData
		if data.leader == unit or data.members.has(unit):
			return data.faction_id
	return NEUTRAL_FACTION_ID


func _is_unit_alive(unit: Node3D) -> bool:
	var health_node: Node = unit.get_node_or_null("HealthComponent")
	if health_node is HealthComponent:
		return not (health_node as HealthComponent).is_dead
	return true


func _get_unit_hp(unit: Node3D) -> float:
	var health_node: Node = unit.get_node_or_null("HealthComponent")
	if health_node is HealthComponent:
		return (health_node as HealthComponent).current_hp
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
