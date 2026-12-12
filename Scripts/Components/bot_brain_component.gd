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

@export_group("Rakip Lider Avantajları")
@export var rival_leader_hp_multiplier: float = 1.25
@export var rival_leader_damage_multiplier: float = 1.10
@export var rival_leader_block_bonus: float = 0.12

@export_group("Akıllı Karar ve Sürü Koordinasyonu")
@export var isolated_prey_check_radius: float = 4.8
@export var local_threat_radius: float = 6.5
@export var squad_rally_radius: float = 5.5

@export_group("Taktik Portal Kullanımı")
@export var use_tactical_portals: bool = true
@export var portal_evade_seek_radius: float = 9.0
@export var portal_ambush_shortcut_min_gain: float = 4.5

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
var _portal_manager: PortalManager = null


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
	var follower_count: int = SquadManager.get_faction_follower_count(my_faction)
	var my_hp_ratio: float = _health.get_health_ratio()
	var is_skinny: bool = _owner_unit.get_class_type() == UnitClassProfile.UnitClassType.SKINNY
	var flee_threshold: float = _owner_unit.get_flee_hp_ratio()
	var is_early_match: bool = SquadManager.match_elapsed_time < early_farm_duration

	_has_evade_centroid = false

	# Yerel sayısal üstünlük / kalabalık tehdit hesabı (tek başınayken 2-3 düşmanın içine dalmayı engeller)
	var local_threat: Dictionary = _evaluate_local_crowd_threat(my_faction, my_pos, my_size, my_power)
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
		var solo_outnumbered: bool = follower_count == 0 and rival_size >= 2 and dist_sq < 110.0
		if overpowered or skinny_low_hp or solo_outnumbered:
			if dist_sq < strongest_threat_dist_sq:
				strongest_threat_dist_sq = dist_sq
				strongest_threat = rival_leader
			continue

		# Avlanılabilir rakip değerlendirmesi
		var can_engage: bool = (
			my_power >= rival_power * engage_power_ratio
			or (rival_size <= 1 and follower_count >= 1)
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

	# 2. Öncelik: Yakındaki izole tarafsızları toplayıp orduyu büyüt (tek başınayken izole 1v1 öncelikli)
	var best_neutral: Node3D = _find_best_neutral(my_pos, follower_count == 0)
	var neutral_dist: float = INF
	if best_neutral != null:
		neutral_dist = _horizontal_delta(my_pos, best_neutral.global_position).length()

	var prefer_farming: bool = (
		best_neutral != null
		and (
			(follower_count == 0 and neutral_dist <= 14.0)
			or (my_size < 4 and neutral_dist <= 11.0)
			or (is_early_match and neutral_dist <= 13.0)
			or best_rival == null
		)
	)
	if prefer_farming:
		active_target = best_neutral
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
	var threat_pos: Vector3 = _evade_centroid if _has_evade_centroid else evade_threat.global_position

	# Kaçış sırasında yakında güvenli çıkışlı taktik portal varsa ona yönel
	if use_tactical_portals:
		var escape_portal: Portal3D = _find_escape_portal(my_pos, threat_pos)
		if escape_portal != null:
			var to_portal: Vector3 = _horizontal_delta(my_pos, escape_portal.global_position)
			if to_portal.length_squared() > 0.04:
				return to_portal.normalized() * move_speed

	var away: Vector3 = _horizontal_delta(threat_pos, my_pos)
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

	# Sürü koordinasyonu: En az 1 takipçi varsa ve rakip gruba giriliyorsa,
	# geride kalmış takipçileri bekle/topla ki orduyla birlikte saldırılsın.
	if current_bot_state == BotState.HUNT_RIVAL and dist > 3.8:
		var regroup_vel: Vector3 = _compute_squad_regroup_velocity(my_pos, move_speed)
		if regroup_vel != Vector3.ZERO:
			SquadManager.release_attack_slot(_owner_unit)
			return regroup_vel

	# Pusu / hızlı kuşatma: Hedef uzaktaysa ve taktik portal yolu belirgin şekilde kısaltıyorsa portaldan geç
	if current_bot_state == BotState.HUNT_RIVAL and use_tactical_portals and dist > 9.0:
		var ambush_portal: Portal3D = _find_ambush_portal(my_pos, target.global_position, dist)
		if ambush_portal != null:
			var to_portal: Vector3 = _horizontal_delta(my_pos, ambush_portal.global_position)
			if to_portal.length_squared() > 0.04:
				return to_portal.normalized() * move_speed

	# Tüm liderler (Oyuncu + Rakip Bot liderleri) için evrensel anti-dogpile slot kuralı.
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
		var score: float = 30.0 - dist * 1.15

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
			score -= float(nearby_hostiles) * 8.5

		if score > best_score:
			best_score = score
			best = unit

	return best


func _evaluate_local_crowd_threat(
	my_faction: int,
	my_pos: Vector3,
	my_size: int,
	my_power: float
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

	var outnumbered_solo: bool = my_size <= 1 and hostile_count >= 2
	var overwhelmed: bool = hostile_power > my_power * evade_power_ratio and hostile_count > my_size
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

	if alive_count < 1 or lagging_count == 0:
		return Vector3.ZERO

	# En az yarıdan fazlası menzilde değilse lider kısa süreli yavaşlayıp ekibini toplar.
	if float(nearby_count) / float(alive_count) >= 0.55:
		return Vector3.ZERO

	var center: Vector3 = lagging_centroid / float(lagging_count)
	var to_squad: Vector3 = _horizontal_delta(my_pos, center)
	if to_squad.length_squared() < 0.25:
		return Vector3.ZERO
	return to_squad.normalized() * (move_speed * 0.55)


func _find_free_alternative_target(blocked_leader: Node3D, origin: Vector3) -> Node3D:
	var max_dist_sq: float = 100.0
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


func _resolve_portal_manager() -> PortalManager:
	if is_instance_valid(_portal_manager):
		return _portal_manager
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var node: Node = tree.get_first_node_in_group("portal_manager")
	if node is PortalManager:
		_portal_manager = node as PortalManager
	return _portal_manager


func _find_escape_portal(my_pos: Vector3, threat_pos: Vector3) -> Portal3D:
	var pm: PortalManager = _resolve_portal_manager()
	if pm == null or pm.is_actor_on_cooldown(_owner_unit):
		return null
	var current_threat_dist: float = _horizontal_delta(my_pos, threat_pos).length()
	var best: Portal3D = null
	var best_score: float = -INF

	for portal: Portal3D in pm.get_tactical_portals():
		if not is_instance_valid(portal.linked_portal):
			continue
		var dist_to_portal: float = _horizontal_delta(my_pos, portal.global_position).length()
		if dist_to_portal > portal_evade_seek_radius:
			continue
		var exit_threat_dist: float = _horizontal_delta(portal.linked_portal.global_position, threat_pos).length()
		if exit_threat_dist < current_threat_dist + 3.5:
			continue
		# Portal tehdidin tam üstünde olmasın
		var portal_threat_dist: float = _horizontal_delta(portal.global_position, threat_pos).length()
		if portal_threat_dist < dist_to_portal * 0.75:
			continue
		var score: float = (exit_threat_dist - current_threat_dist) - dist_to_portal * 1.15
		if score > best_score:
			best_score = score
			best = portal

	return best


func _find_ambush_portal(my_pos: Vector3, target_pos: Vector3, direct_dist: float) -> Portal3D:
	var pm: PortalManager = _resolve_portal_manager()
	if pm == null or pm.is_actor_on_cooldown(_owner_unit):
		return null
	var best: Portal3D = null
	var best_total_dist: float = direct_dist - portal_ambush_shortcut_min_gain

	for portal: Portal3D in pm.get_tactical_portals():
		if not is_instance_valid(portal.linked_portal):
			continue
		var dist_to_portal: float = _horizontal_delta(my_pos, portal.global_position).length()
		if dist_to_portal > 9.5:
			continue
		var exit_to_target: float = _horizontal_delta(portal.linked_portal.global_position, target_pos).length()
		var via_portal_dist: float = dist_to_portal + exit_to_target
		if via_portal_dist < best_total_dist:
			best_total_dist = via_portal_dist
			best = portal

	return best
