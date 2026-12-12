class_name BotBrainComponent
extends Node

enum BotState {
	FARM_NEUTRALS,
	HUNT_RIVAL,
	EVADE_AND_KITE,
	ROAM
}

@export var decision_interval: float = 0.14
@export var bot_awareness_range: float = 36.0
@export var neutral_search_range: float = 38.0
## Sadece açık ara ezici güç karşısında kaçışa geçer (daha agresif).
@export var evade_power_ratio: float = 2.65
## Eşit veya biraz güçlü rakiplere bile saldırmaya istekli olur.
@export var engage_power_ratio: float = 0.35
@export var early_farm_duration: float = 8.0
@export var wall_probe_distance: float = 2.4

@export_group("Rakip Lider Avantajları (Fallback)")
@export var rival_leader_hp_multiplier: float = 1.15
@export var rival_leader_damage_multiplier: float = 1.05
@export var rival_leader_speed_multiplier: float = 1.02
@export var rival_leader_block_bonus: float = 0.08

@export_group("Akıllı Karar ve Sürü Koordinasyonu")
@export var isolated_prey_check_radius: float = 4.2
@export var local_threat_radius: float = 6.2
@export var squad_rally_radius: float = 7.5
## Grup kurmadan önce hızlıca toplanacak hedef takipçi sayısı.
@export var initial_squad_target: int = 3
## Yakında kolay tarafsız varsa yürürken hemen safına katma mesafesi.
@export var opportunistic_neutral_range: float = 6.0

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
var _has_evade_centroid: bool = false
var _evade_centroid: Vector3 = Vector3.ZERO


func setup(owner_unit: Unit, health_component: HealthComponent) -> void:
	_owner_unit = owner_unit
	_health = health_component
	_decision_timer = randf_range(0.02, decision_interval)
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
	var follower_count: int = SquadManager.get_faction_follower_count(my_faction)
	var my_hp_ratio: float = _health.get_health_ratio()
	var is_early_match: bool = SquadManager.match_elapsed_time < early_farm_duration

	_has_evade_centroid = false

	# Yalnızca gerçekten ezici bir kalabalık içinde ve düşük candayken geri çekil.
	var local_threat: Dictionary = _evaluate_local_crowd_threat(my_faction, my_pos, my_size, my_power, my_hp_ratio)
	if bool(local_threat["should_evade"]):
		evade_threat = local_threat["nearest_threat"] as Node3D
		_evade_centroid = local_threat["centroid"] as Vector3
		_has_evade_centroid = true
		active_target = null
		current_bot_state = BotState.EVADE_AND_KITE
		SquadManager.release_attack_slot(_owner_unit)
		return

	var strongest_threat: Node3D = null
	var strongest_threat_dist_sq: float = bot_awareness_range * bot_awareness_range

	var best_rival: Node3D = null
	var best_rival_score: float = -INF
	var best_rival_dist: float = INF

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

		# Sadece bariz ezici güçte ve yakındayken kaç (böylece sürekli çatışma içinde kalır)
		var overpowered: bool = rival_power > my_power * evade_power_ratio and dist_sq < 81.0
		var critical_solo: bool = follower_count == 0 and my_hp_ratio <= 0.22 and rival_size >= 3 and dist_sq < 64.0
		if overpowered or critical_solo:
			if dist_sq < strongest_threat_dist_sq:
				strongest_threat_dist_sq = dist_sq
				strongest_threat = rival_leader
			continue

		var dist: float = sqrt(dist_sq)
		# Kendi grubunu kurmadan (initial_squad_target'a ulaşmadan) oyuncuya saldırma; önce tarafsız topla
		if rival_fid == SquadManager.PLAYER_FACTION_ID and follower_count < initial_squad_target and dist > 3.5:
			continue

		var can_engage: bool = (
			my_power >= rival_power * engage_power_ratio
			or rival_fid != SquadManager.PLAYER_FACTION_ID
			or follower_count >= 1
			or rival_hp_ratio <= 0.65
		)
		if not can_engage:
			continue

		var score: float = 42.0 - dist * 1.1
		if my_power >= rival_power * 0.9:
			score += 10.0
		if rival_hp_ratio <= 0.55:
			score += 11.0
		# Grup oluşturduysa tüm rakiplere (oyuncu dahil) çok agresif saldırır.
		if follower_count >= initial_squad_target:
			score += 12.0
		# Diğer rakip botlarla erken çatışıp ordularını yutsun.
		if rival_fid != SquadManager.PLAYER_FACTION_ID:
			score += 6.0
		if is_early_match and rival_fid == SquadManager.PLAYER_FACTION_ID:
			score -= 10.0

		if score > best_rival_score:
			best_rival_score = score
			best_rival_dist = dist
			best_rival = _pick_closest_member_or_leader(rival_fid, my_pos, rival_leader)

	# 1. Öncelik: Gerçekten ezici tehditten sıyrıl
	if strongest_threat != null:
		evade_threat = strongest_threat
		active_target = null
		current_bot_state = BotState.EVADE_AND_KITE
		SquadManager.release_attack_slot(_owner_unit)
		return

	evade_threat = null

	# 2. Öncelik: Tarafsızları toplayıp oyuncu gibi grup kur, ama yakında rakip varsa direkt dal!
	var best_neutral: Node3D = _find_best_neutral(my_pos, follower_count == 0)
	var neutral_dist: float = INF
	if best_neutral != null:
		neutral_dist = _horizontal_delta(my_pos, best_neutral.global_position).length()

	# Çok yakında (yol üstünde) tarafsız varsa hemen safına kat (kartopu etkisi)
	var grab_close_neutral: bool = best_neutral != null and neutral_dist <= opportunistic_neutral_range and (best_rival == null or neutral_dist < best_rival_dist * 0.75)
	# Henüz küçük bir grupsa hızlıca adam topla, ancak dibinde rakip varsa ona saldır
	var build_initial_squad: bool = best_neutral != null and follower_count < initial_squad_target and neutral_dist <= 28.0 and best_rival_dist > 5.0
	var no_rival_available: bool = best_neutral != null and best_rival == null

	if grab_close_neutral or build_initial_squad or no_rival_available:
		active_target = best_neutral
		current_bot_state = BotState.FARM_NEUTRALS
		SquadManager.release_attack_slot(_owner_unit)
		return

	# 3. Öncelik: Bulduğu her rakibe (diğer botlar ve oyuncu) agresifçe saldır!
	if best_rival != null:
		active_target = best_rival
		current_bot_state = BotState.HUNT_RIVAL
		return

	# 4. Öncelik: Haritada aktif devriye gezerek yeni kurban ara
	active_target = null
	current_bot_state = BotState.ROAM
	SquadManager.release_attack_slot(_owner_unit)


func _compute_evade_velocity(move_speed: float) -> Vector3:
	if not is_instance_valid(evade_threat):
		current_bot_state = BotState.ROAM
		return Vector3.ZERO

	var my_pos: Vector3 = _owner_unit.global_position
	var threat_pos: Vector3 = _evade_centroid if _has_evade_centroid else evade_threat.global_position

	var away: Vector3 = _horizontal_delta(threat_pos, my_pos)
	if away.length_squared() < 0.0001:
		away = Vector3.RIGHT
	else:
		away = away.normalized()

	var steer_dir: Vector3 = away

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
	elif _owner_unit.get_class_type() == UnitClassProfile.UnitClassType.SMALL:
		var kite_tan: Vector3 = away.cross(Vector3.UP).normalized() * _strafe_sign
		steer_dir = (away * 0.82 + kite_tan * 0.35).normalized()

	return steer_dir * move_speed


func _compute_engage_velocity(target: Node3D, move_speed: float, attack_range: float) -> Vector3:
	var my_pos: Vector3 = _owner_unit.global_position
	var to_target: Vector3 = _horizontal_delta(my_pos, target.global_position)
	var dist: float = to_target.length()
	if dist < 0.001:
		return Vector3.ZERO

	# Sadece hedef çok uzaktayken ve takipçilerin büyük kısmı geride kaldıysa kısa süre toparlan.
	if current_bot_state == BotState.HUNT_RIVAL and dist > 8.5:
		var regroup_vel: Vector3 = _compute_squad_regroup_velocity(my_pos, move_speed)
		if regroup_vel != Vector3.ZERO:
			SquadManager.release_attack_slot(_owner_unit)
			return regroup_vel

	if SquadManager.is_faction_leader_node(target):
		if not SquadManager.request_attack_slot(_owner_unit, target):
			var alt_target: Node3D = _find_free_alternative_target(target, my_pos)
			if alt_target != null:
				active_target = alt_target
				if not SquadManager.is_faction_leader_node(alt_target):
					SquadManager.release_attack_slot(_owner_unit)
				var to_alt: Vector3 = _horizontal_delta(my_pos, alt_target.global_position)
				var alt_dist: float = to_alt.length()
				if alt_dist <= attack_range * 0.85:
					return Vector3.ZERO
				return (to_alt / maxf(0.001, alt_dist)) * move_speed
			return _compute_standoff_orbit(to_target, dist, move_speed)
	else:
		SquadManager.release_attack_slot(_owner_unit)

	if dist <= attack_range * 0.85:
		return Vector3.ZERO

	return (to_target / dist) * move_speed


func _compute_standoff_orbit(to_target: Vector3, dist: float, move_speed: float) -> Vector3:
	var dir_to: Vector3 = to_target / maxf(0.001, dist)
	var desired_radius: float = 3.2
	var tangent: Vector3 = dir_to.cross(Vector3.UP).normalized() * _strafe_sign
	var radial: Vector3 = Vector3.ZERO

	if dist < desired_radius - 0.45:
		radial = -dir_to * 0.85
	elif dist > desired_radius + 0.55:
		radial = dir_to * 0.75

	var orbit_dir: Vector3 = radial + tangent * 0.65
	if orbit_dir.length_squared() < 0.001:
		return Vector3.ZERO
	return orbit_dir.normalized() * (move_speed * 0.82)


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

	return move_dir * (move_speed * 0.95)


func _pick_new_roam_point(my_pos: Vector3) -> void:
	_roam_point = SquadManager.get_random_walkable_point(my_pos, 6.5)
	_has_roam_point = true
	_roam_timeout = randf_range(3.0, 5.0)


func _find_best_neutral(origin: Vector3, prefer_isolated: bool) -> Node3D:
	var neutrals: Array[Node3D] = SquadManager.get_faction_members_raw(SquadManager.NEUTRAL_FACTION_ID)
	var max_dist_sq: float = neutral_search_range * neutral_search_range
	var crowd_sq: float = isolated_prey_check_radius * isolated_prey_check_radius
	var all_combatants: Array[Node3D] = []
	if prefer_isolated:
		all_combatants = SquadManager.get_all_combatants_cached()
	var my_faction: int = _owner_unit.get_faction_id()

	var best: Node3D = null
	var best_score: float = -INF

	for unit: Node3D in neutrals:
		if not _is_target_alive(unit):
			continue
		var dist_sq: float = _horizontal_delta(origin, unit.global_position).length_squared()
		if dist_sq > max_dist_sq:
			continue

		var dist: float = sqrt(dist_sq)
		var score: float = 36.0 - dist * 1.15

		if prefer_isolated:
			var nearby_hostiles: int = 0
			for other: Node3D in all_combatants:
				if other == unit or other == _owner_unit or not _is_target_alive(other):
					continue
				var other_health: HealthComponent = SquadManager.get_unit_health(other)
				if other_health != null and other_health.faction_id == my_faction:
					continue
				if _horizontal_delta(unit.global_position, other.global_position).length_squared() <= crowd_sq:
					nearby_hostiles += 1
			score -= float(nearby_hostiles) * 5.0

		if score > best_score:
			best_score = score
			best = unit

	return best


func _evaluate_local_crowd_threat(
	my_faction: int,
	my_pos: Vector3,
	my_size: int,
	my_power: float,
	my_hp_ratio: float
) -> Dictionary:
	var result: Dictionary = {
		"should_evade": false,
		"nearest_threat": null,
		"centroid": Vector3.ZERO
	}

	var radius_sq: float = local_threat_radius * local_threat_radius
	var candidates: Array[Node3D] = SquadManager.get_all_combatants_cached()
	var hostile_count: int = 0
	var hostile_power: float = 0.0
	var centroid_sum: Vector3 = Vector3.ZERO
	var nearest: Node3D = null
	var nearest_dist_sq: float = INF

	for cand: Node3D in candidates:
		if cand == _owner_unit or not _is_target_alive(cand):
			continue
		var h: HealthComponent = SquadManager.get_unit_health(cand)
		if h == null or not SquadManager.is_hostile(my_faction, h.faction_id):
			continue
		if h.faction_id == SquadManager.PLAYER_FACTION_ID and SquadManager.is_player_protected_by_grace():
			continue
		var dist_sq: float = _horizontal_delta(my_pos, cand.global_position).length_squared()
		if dist_sq > radius_sq:
			continue
		hostile_count += 1
		centroid_sum += cand.global_position
		var weight: float = 1.0
		if cand.has_method("get_power_weight"):
			weight = float(cand.call("get_power_weight"))
		hostile_power += (100.0 * weight) + h.current_hp
		if dist_sq < nearest_dist_sq:
			nearest_dist_sq = dist_sq
			nearest = cand

	if hostile_count == 0 or nearest == null:
		return result

	var outnumbered_solo: bool = my_size <= 1 and hostile_count >= 4 and my_hp_ratio < 0.55
	var overwhelmed: bool = hostile_power > my_power * evade_power_ratio and hostile_count >= my_size + 2
	if outnumbered_solo or overwhelmed:
		result["should_evade"] = true
		result["nearest_threat"] = nearest
		result["centroid"] = centroid_sum / float(hostile_count)

	return result


func _compute_squad_regroup_velocity(my_pos: Vector3, move_speed: float) -> Vector3:
	var my_faction: int = _owner_unit.get_faction_id()
	var members: Array[Node3D] = SquadManager.get_faction_members_raw(my_faction)
	var alive_count: int = 0
	var nearby_count: int = 0
	var rally_sq: float = squad_rally_radius * squad_rally_radius
	var lagging_centroid: Vector3 = Vector3.ZERO
	var lagging_count: int = 0

	for m: Node3D in members:
		if not _is_target_alive(m):
			continue
		alive_count += 1
		if _horizontal_delta(my_pos, m.global_position).length_squared() <= rally_sq:
			nearby_count += 1
		else:
			lagging_centroid += m.global_position
			lagging_count += 1

	if alive_count < 2 or lagging_count == 0:
		return Vector3.ZERO

	if float(nearby_count) / float(alive_count) >= 0.35:
		return Vector3.ZERO

	var center: Vector3 = lagging_centroid / float(lagging_count)
	var to_squad: Vector3 = _horizontal_delta(my_pos, center)
	if to_squad.length_squared() < 0.25:
		return Vector3.ZERO
	return to_squad.normalized() * (move_speed * 0.68)


func _find_free_alternative_target(blocked_leader: Node3D, origin: Vector3) -> Node3D:
	var max_dist_sq: float = 120.0
	var best: Node3D = null
	var best_dist_sq: float = max_dist_sq
	for cand: Node3D in SquadManager.get_all_combatants_cached():
		if cand == _owner_unit or cand == blocked_leader or not _is_target_valid_hostile(cand):
			continue
		if SquadManager.is_faction_leader_node(cand) and not SquadManager.has_free_attack_slot(cand, _owner_unit):
			continue
		var dist_sq: float = _horizontal_delta(origin, cand.global_position).length_squared()
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best = cand
	return best


func _pick_closest_member_or_leader(rival_fid: int, origin: Vector3, rival_leader: Node3D) -> Node3D:
	var best: Node3D = null
	var best_dist_sq: float = INF
	if is_instance_valid(rival_leader) and not SquadManager.is_non_combatant_pivot(rival_leader):
		best = rival_leader
		best_dist_sq = _horizontal_delta(origin, rival_leader.global_position).length_squared()

	for member: Node3D in SquadManager.get_faction_members_raw(rival_fid):
		if not _is_target_alive(member):
			continue
		var dist_sq: float = _horizontal_delta(origin, member.global_position).length_squared()
		if best == null or dist_sq + 2.0 < best_dist_sq:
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


func _is_target_valid_hostile(node: Variant) -> bool:
	if not _is_target_alive(node):
		return false
	var target_node: Node3D = node as Node3D
	var health_node: HealthComponent = SquadManager.get_unit_health(target_node)
	if health_node != null:
		var target_fid: int = health_node.faction_id
		if not SquadManager.is_hostile(_owner_unit.get_faction_id(), target_fid):
			return false
		if target_fid == SquadManager.PLAYER_FACTION_ID and SquadManager.is_player_protected_by_grace():
			return false
	return true


func _is_target_alive(node: Variant) -> bool:
	if not is_instance_valid(node) or not (node is Node3D):
		return false
	var target_node: Node3D = node as Node3D
	if target_node.is_queued_for_deletion():
		return false
	if SquadManager.is_non_combatant_pivot(target_node):
		return false
	var health_node: HealthComponent = SquadManager.get_unit_health(target_node)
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
