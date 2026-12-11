class_name BotBrainComponent
extends Node

enum BotState {
	FARM_NEUTRALS,
	HUNT_RIVAL,
	EVADE_AND_KITE,
	ROAM
}

@export var decision_interval: float = 0.35
@export var bot_awareness_range: float = 16.0
@export var neutral_search_range: float = 18.0
@export var evade_power_ratio: float = 1.35
@export var engage_power_ratio: float = 0.85
@export var early_farm_duration: float = 7.0
@export var wall_probe_distance: float = 2.4

var current_bot_state: BotState = BotState.ROAM
var active_target: Node3D = null
var evade_threat: Node3D = null

var _owner_unit: Unit = null
var _health: HealthComponent = null
var _decision_timer: float = 0.0
var _roam_point: Vector3 = Vector3.ZERO
var _has_roam_point: bool = false
var _roam_timeout: float = 0.0
var _strafe_sign: float = 1.0
var _wall_probe_timer: float = 0.0
var _cached_wall_ahead: bool = false


func setup(owner_unit: Unit, health_component: HealthComponent) -> void:
	_owner_unit = owner_unit
	_health = health_component
	_decision_timer = randf_range(0.05, decision_interval)
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	_has_roam_point = false


func get_combat_target() -> Node3D:
	if is_instance_valid(active_target) and not active_target.is_queued_for_deletion():
		return active_target
	return null


func get_rally_target() -> Node3D:
	if current_bot_state == BotState.HUNT_RIVAL or current_bot_state == BotState.FARM_NEUTRALS:
		return get_combat_target()
	return null


func compute_leader_velocity(delta: float) -> Vector3:
	if not is_instance_valid(_owner_unit) or not is_instance_valid(_health) or _health.is_dead:
		return Vector3.ZERO

	_decision_timer -= delta
	if _wall_probe_timer > 0.0:
		_wall_probe_timer = maxf(0.0, _wall_probe_timer - delta)
	if _decision_timer <= 0.0:
		_decision_timer = decision_interval
		_evaluate_tactics()

	var move_speed: float = _owner_unit.stats.get_effective_move_speed()
	var attack_range: float = _owner_unit.stats.get_effective_attack_range()

	match current_bot_state:
		BotState.EVADE_AND_KITE:
			if not _is_target_valid_hostile(evade_threat):
				evade_threat = null
				_decision_timer = decision_interval
				_evaluate_tactics()
				return _dispatch_state_velocity(delta, move_speed, attack_range)
			return _compute_evade_velocity(move_speed)
		BotState.FARM_NEUTRALS, BotState.HUNT_RIVAL:
			if not _is_target_valid_hostile(active_target):
				active_target = null
				SquadManager.release_attack_slot(_owner_unit)
				# Hedef öldüğü veya saf değiştirdiği an beklemeden en yakın yeni hedefe geç.
				_decision_timer = decision_interval
				_evaluate_tactics()
				return _dispatch_state_velocity(delta, move_speed, attack_range)
			return _compute_engage_velocity(active_target, move_speed, attack_range)
		BotState.ROAM:
			return _compute_roam_velocity(delta, move_speed)

	return Vector3.ZERO


func _dispatch_state_velocity(delta: float, move_speed: float, attack_range: float) -> Vector3:
	match current_bot_state:
		BotState.EVADE_AND_KITE:
			if _is_target_valid_hostile(evade_threat):
				return _compute_evade_velocity(move_speed)
		BotState.FARM_NEUTRALS, BotState.HUNT_RIVAL:
			if _is_target_valid_hostile(active_target):
				return _compute_engage_velocity(active_target, move_speed, attack_range)
	return _compute_roam_velocity(delta, move_speed)


func _evaluate_tactics() -> void:
	var my_faction: int = _owner_unit.get_faction_id()
	var my_pos: Vector3 = _owner_unit.global_position
	var my_power: float = SquadManager.get_faction_power(my_faction)
	var my_size: int = SquadManager.get_faction_size(my_faction)
	var my_hp_ratio: float = _health.get_health_ratio()
	var is_skinny: bool = _owner_unit.get_class_type() == UnitClassProfile.UnitClassType.SKINNY
	var flee_threshold: float = _owner_unit.get_flee_hp_ratio()
	var is_early_match: bool = SquadManager.match_elapsed_time < early_farm_duration

	var strongest_threat: Node3D = null
	var strongest_threat_dist_sq: float = bot_awareness_range * bot_awareness_range

	var best_rival: Node3D = null
	var best_rival_score: float = -INF

	var rival_factions: Array[int] = SquadManager.get_active_leader_factions(my_faction)
	for rival_fid: int in rival_factions:
		if rival_fid == SquadManager.PLAYER_FACTION_ID and SquadManager.is_player_protected_by_grace():
			continue

		var rival_leader: Node3D = SquadManager.get_faction_leader(rival_fid)
		if not is_instance_valid(rival_leader):
			continue

		var diff: Vector3 = _horizontal_delta(my_pos, rival_leader.global_position)
		var dist_sq: float = diff.length_squared()
		if dist_sq > bot_awareness_range * bot_awareness_range:
			continue

		var rival_power: float = SquadManager.get_faction_power(rival_fid)
		var rival_size: int = SquadManager.get_faction_size(rival_fid)
		var rival_hp_ratio: float = _get_target_hp_ratio(rival_leader)

		# Kaçış tehdidi değerlendirmesi
		var overpowered: bool = rival_power > my_power * evade_power_ratio
		var skinny_low_hp: bool = is_skinny and my_hp_ratio <= flee_threshold and dist_sq < 100.0
		if overpowered or skinny_low_hp:
			if dist_sq < strongest_threat_dist_sq:
				strongest_threat_dist_sq = dist_sq
				strongest_threat = rival_leader
			continue

		# Avlanılabilir rakip değerlendirmesi
		var can_engage: bool = (
			my_power >= rival_power * engage_power_ratio
			or rival_size <= 1
			or rival_hp_ratio <= 0.42
		)
		if not can_engage:
			continue

		var dist: float = sqrt(dist_sq)
		var score: float = 25.0 - dist
		if my_power > rival_power:
			score += 6.0
		if rival_hp_ratio <= 0.45:
			score += 7.0
		# İlk birkaç saniyede botlar oyuncuya yüklenmek yerine kendi aralarında kapışsın.
		if is_early_match and rival_fid == SquadManager.PLAYER_FACTION_ID:
			score -= 14.0

		if score > best_rival_score:
			best_rival_score = score
			best_rival = _pick_closest_member_or_leader(rival_fid, my_pos, rival_leader)

	# 1. Öncelik: Güçlü tehditten kaç / kite yap
	if strongest_threat != null:
		evade_threat = strongest_threat
		active_target = null
		current_bot_state = BotState.EVADE_AND_KITE
		SquadManager.release_attack_slot(_owner_unit)
		return

	evade_threat = null

	# 2. Öncelik: Yakındaki tarafsızları toplayıp orduyu büyüt
	var nearest_neutral: Node3D = _find_nearest_neutral(my_pos)
	var neutral_dist: float = INF
	if nearest_neutral != null:
		neutral_dist = _horizontal_delta(my_pos, nearest_neutral.global_position).length()

	var prefer_farming: bool = (
		nearest_neutral != null
		and (
			(my_size < 4 and neutral_dist <= 11.0)
			or (is_early_match and neutral_dist <= 13.0)
			or best_rival == null
		)
	)
	if prefer_farming:
		active_target = nearest_neutral
		current_bot_state = BotState.FARM_NEUTRALS
		SquadManager.release_attack_slot(_owner_unit)
		return

	# 3. Öncelik: Uygun rakip lidere/orduya saldır
	if best_rival != null:
		active_target = best_rival
		current_bot_state = BotState.HUNT_RIVAL
		return

	# 4. Öncelik: Haritada geçerli bloklarda devriye gez
	active_target = null
	current_bot_state = BotState.ROAM
	SquadManager.release_attack_slot(_owner_unit)


func _compute_evade_velocity(move_speed: float) -> Vector3:
	if not is_instance_valid(evade_threat):
		current_bot_state = BotState.ROAM
		return Vector3.ZERO

	var my_pos: Vector3 = _owner_unit.global_position
	var away: Vector3 = _horizontal_delta(evade_threat.global_position, my_pos)
	if away.length_squared() < 0.0001:
		away = Vector3.RIGHT
	else:
		away = away.normalized()

	var steer_dir: Vector3 = away

	# Duvar / harita sınırı engelleme + harita merkezine kavisli yönelim (raycast seyreltildi)
	var near_edge: bool = SquadManager.is_near_map_edge(my_pos, 2.8)
	if _wall_probe_timer <= 0.0:
		_wall_probe_timer = 0.14
		_cached_wall_ahead = _is_wall_in_direction(my_pos, steer_dir, wall_probe_distance)
	var wall_ahead: bool = _cached_wall_ahead
	if near_edge or wall_ahead:
		var to_center: Vector3 = _horizontal_delta(my_pos, SquadManager.map_center)
		if to_center.length_squared() > 0.001:
			to_center = to_center.normalized()

		var left_tan: Vector3 = away.cross(Vector3.UP).normalized()
		var right_tan: Vector3 = -left_tan
		var chosen_tan: Vector3 = left_tan if _strafe_sign > 0.0 else right_tan
		if _is_wall_in_direction(my_pos, chosen_tan, wall_probe_distance):
			_strafe_sign = -_strafe_sign
			chosen_tan = -chosen_tan

		steer_dir = (away * 0.35 + to_center * 0.95 + chosen_tan * 0.75).normalized()
	elif _owner_unit.get_class_type() == UnitClassProfile.UnitClassType.SKINNY:
		var kite_tan: Vector3 = away.cross(Vector3.UP).normalized() * _strafe_sign
		steer_dir = (away * 0.82 + kite_tan * 0.35).normalized()

	return steer_dir * move_speed


func _compute_engage_velocity(target: Node3D, move_speed: float, attack_range: float) -> Vector3:
	var my_pos: Vector3 = _owner_unit.global_position
	var to_target: Vector3 = _horizontal_delta(my_pos, target.global_position)
	var dist: float = to_target.length()
	if dist < 0.001:
		return Vector3.ZERO

	# Oyuncuya saldırırken anti-dogpile slot kuralına uy; başka hedefe geçildiyse slotu serbest bırak.
	var player_leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if target == player_leader:
		if not SquadManager.request_attack_slot(_owner_unit, player_leader):
			return _compute_standoff_orbit(to_target, dist, move_speed)
	else:
		SquadManager.release_attack_slot(_owner_unit)

	if dist <= attack_range * 0.85:
		return Vector3.ZERO

	return (to_target / dist) * move_speed


func _compute_standoff_orbit(to_target: Vector3, dist: float, move_speed: float) -> Vector3:
	var dir_to: Vector3 = to_target / maxf(0.001, dist)
	var desired_radius: float = 3.4
	var tangent: Vector3 = dir_to.cross(Vector3.UP).normalized() * _strafe_sign
	var radial: Vector3 = Vector3.ZERO

	if dist < desired_radius - 0.45:
		radial = -dir_to * 0.85
	elif dist > desired_radius + 0.55:
		radial = dir_to * 0.75

	var orbit_dir: Vector3 = radial + tangent * 0.65
	if orbit_dir.length_squared() < 0.001:
		return Vector3.ZERO
	return orbit_dir.normalized() * (move_speed * 0.72)


func _compute_roam_velocity(delta: float, move_speed: float) -> Vector3:
	_roam_timeout -= delta
	var my_pos: Vector3 = _owner_unit.global_position

	if not _has_roam_point or _roam_timeout <= 0.0:
		_pick_new_roam_point(my_pos)

	var to_point: Vector3 = _horizontal_delta(my_pos, _roam_point)
	if to_point.length() <= 1.2:
		_pick_new_roam_point(my_pos)
		return Vector3.ZERO

	var move_dir: Vector3 = to_point.normalized()
	if _wall_probe_timer <= 0.0:
		_wall_probe_timer = 0.16
		if _is_wall_in_direction(my_pos, move_dir, 1.5):
			_pick_new_roam_point(my_pos)
			return Vector3.ZERO

	return move_dir * (move_speed * 0.78)


func _pick_new_roam_point(my_pos: Vector3) -> void:
	_roam_point = SquadManager.get_random_walkable_point(my_pos, 5.5)
	_has_roam_point = true
	_roam_timeout = randf_range(3.5, 6.0)


func _find_nearest_neutral(origin: Vector3) -> Node3D:
	var neutrals: Array[Node3D] = SquadManager.get_faction_members_raw(SquadManager.NEUTRAL_FACTION_ID)
	var nearest: Node3D = null
	var nearest_dist_sq: float = neutral_search_range * neutral_search_range

	for unit: Node3D in neutrals:
		if not _is_target_alive(unit):
			continue
		var dist_sq: float = _horizontal_delta(origin, unit.global_position).length_squared()
		if dist_sq < nearest_dist_sq:
			nearest_dist_sq = dist_sq
			nearest = unit

	return nearest


func _pick_closest_member_or_leader(rival_fid: int, origin: Vector3, rival_leader: Node3D) -> Node3D:
	var best: Node3D = rival_leader
	var best_dist_sq: float = _horizontal_delta(origin, rival_leader.global_position).length_squared()

	for member: Node3D in SquadManager.get_faction_members_raw(rival_fid):
		if not _is_target_alive(member):
			continue
		var dist_sq: float = _horizontal_delta(origin, member.global_position).length_squared()
		if dist_sq + 2.0 < best_dist_sq:
			best_dist_sq = dist_sq
			best = member

	return best


func _is_wall_in_direction(origin: Vector3, dir_xz: Vector3, distance: float) -> bool:
	var world: World3D = _owner_unit.get_world_3d()
	if world == null:
		return false
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	if space_state == null:
		return false

	var start: Vector3 = origin + Vector3(0.0, 0.35, 0.0)
	var end: Vector3 = start + dir_xz.normalized() * distance
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, end, 1)
	var result: Dictionary = space_state.intersect_ray(query)
	return not result.is_empty()


func _is_target_valid_hostile(node: Node3D) -> bool:
	if not _is_target_alive(node):
		return false
	var health_node: HealthComponent = SquadManager.get_unit_health(node)
	if health_node != null:
		var target_fid: int = health_node.faction_id
		if not SquadManager.is_hostile(_owner_unit.get_faction_id(), target_fid):
			return false
		if target_fid == SquadManager.PLAYER_FACTION_ID and SquadManager.is_player_protected_by_grace():
			return false
	return true


func _is_target_alive(node: Node3D) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return false
	var health_node: HealthComponent = SquadManager.get_unit_health(node)
	if health_node != null:
		return not health_node.is_dead
	return true


func _get_target_hp_ratio(node: Node3D) -> float:
	var health_node: HealthComponent = SquadManager.get_unit_health(node)
	if health_node != null:
		return health_node.get_health_ratio()
	return 1.0


func _horizontal_delta(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	var diff: Vector3 = to_pos - from_pos
	diff.y = 0.0
	return diff
