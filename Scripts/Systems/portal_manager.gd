class_name PortalManager
extends Node3D

## Harita içi çift yönlü taktik portalları ve seviye sonu rota seçimli çıkış
## portallarını (Sürü / Elit / Mutasyon) yönetir.

signal exit_portals_spawned(portals: Array[Portal3D])
signal exit_portal_chosen(room_modifier: int)
signal actor_teleported(actor: Node3D, from_portal: Portal3D, to_portal: Portal3D)

const COLOR_TACTICAL: Color = Color(0.14, 0.92, 0.88, 1.0)
const COLOR_SWARM: Color = Color(0.22, 0.62, 1.0, 1.0)
const COLOR_ELITE: Color = Color(1.0, 0.24, 0.22, 1.0)
const COLOR_MUTATION: Color = Color(1.0, 0.84, 0.18, 1.0)

@export var spawner_path: NodePath = NodePath("../EnemySpawner")
@export var portal_scene: PackedScene = preload("res://Scenes/Props/portal_3d.tscn")

@export_group("Taktik Portallar (Harita İçi Çift Yönlü)")
@export var enable_tactical_portals: bool = false
@export var teleport_cooldown: float = 2.5
@export var follower_pull_interval: float = 0.15
@export var follower_pull_radius: float = 8.5
@export var min_tactical_pair_distance: float = 10.0

@export_group("Çıkış Portalları (Rota Seçimi)")
@export_range(2, 3) var exit_portal_count: int = 3
@export var exit_charge_duration: float = 0.4
@export var exit_portal_min_spacing: float = 4.5
@export var exit_portal_min_player_dist: float = 4.0

var tactical_portals: Array[Portal3D] = []
var exit_portals: Array[Portal3D] = []

var _cooldowns: Dictionary = {}
var _pending_follower_pulls: Array[Dictionary] = []
var _tactical_spawned: bool = false
var _exit_spawned: bool = false


func _ready() -> void:
	add_to_group("portal_manager")
	call_deferred("_bind_spawner_and_init")


func _process(delta: float) -> void:
	# Işınlanma bekleme sürelerini azalt
	if not _cooldowns.is_empty():
		var expired: Array[int] = []
		for uid: Variant in _cooldowns.keys():
			var remaining: float = float(_cooldowns[uid]) - delta
			if remaining <= 0.0:
				expired.append(int(uid))
			else:
				_cooldowns[uid] = remaining
		for uid_del: int in expired:
			_cooldowns.erase(uid_del)

	# Lider portaldan geçince yakındaki takipçileri 0.15 sn aralıkla çek
	if not _pending_follower_pulls.is_empty():
		if not SquadManager.is_gameplay_active():
			_pending_follower_pulls.clear()
			return
		for i: int in range(_pending_follower_pulls.size() - 1, -1, -1):
			var entry: Dictionary = _pending_follower_pulls[i]
			var timer: float = float(entry["timer"]) - delta
			if timer <= 0.0:
				_pending_follower_pulls.remove_at(i)
				var follower: Node3D = entry["actor"] as Node3D
				var from_p: Portal3D = entry["from_portal"] as Portal3D
				var to_p: Portal3D = entry["to_portal"] as Portal3D
				if is_instance_valid(follower) and not follower.is_queued_for_deletion():
					if is_instance_valid(from_p) and is_instance_valid(to_p):
						var h: HealthComponent = SquadManager.get_unit_health(follower)
						if h == null or not h.is_dead:
							_execute_teleport(follower, from_p, to_p, false)
			else:
				entry["timer"] = timer


func get_tactical_portals() -> Array[Portal3D]:
	var valid: Array[Portal3D] = []
	for p: Portal3D in tactical_portals:
		if is_instance_valid(p):
			valid.append(p)
	return valid


func is_actor_on_cooldown(actor: Node3D) -> bool:
	if not is_instance_valid(actor):
		return true
	return _cooldowns.has(actor.get_instance_id())


func has_exit_portals() -> bool:
	return _exit_spawned and not exit_portals.is_empty()


func spawn_exit_portals() -> Array[Portal3D]:
	if _exit_spawned:
		return exit_portals

	var walkable: Array[Vector3] = SquadManager.valid_walkable_points
	if walkable.is_empty():
		return []

	var occupied: Array[Vector3] = []
	for tp: Portal3D in tactical_portals:
		if is_instance_valid(tp):
			occupied.append(tp.global_position)

	var player: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	var player_pos: Vector3 = player.global_position if is_instance_valid(player) else SquadManager.map_center

	var count: int = clampi(exit_portal_count, 2, 3)
	var positions: Array[Vector3] = _pick_exit_portal_positions(walkable, occupied, player_pos, count)
	if positions.is_empty():
		return []

	var defs: Array[Dictionary] = [
		{
			"kind": Portal3D.PortalKind.EXIT_SWARM,
			"color": COLOR_SWARM,
			"title": "SÜRÜ ODASI",
			"subtitle": "Çok Sayıda Zayıf Düşman"
		},
		{
			"kind": Portal3D.PortalKind.EXIT_ELITE,
			"color": COLOR_ELITE,
			"title": "ELİT ARENA",
			"subtitle": "Güçlü Düşman • Ekstra Ödül"
		},
		{
			"kind": Portal3D.PortalKind.EXIT_MUTATION,
			"color": COLOR_MUTATION,
			"title": "MUTASYON ODASI",
			"subtitle": "Ekstra Mutasyon Seçimi"
		}
	]
	if count < defs.size():
		defs.shuffle()
		defs.resize(count)

	exit_portals.clear()
	for i: int in range(mini(positions.size(), defs.size())):
		var d: Dictionary = defs[i]
		var portal: Portal3D = _instantiate_portal(
			"ExitPortal_%d" % (i + 1),
			positions[i],
			d["kind"] as Portal3D.PortalKind,
			d["color"] as Color,
			String(d["title"]),
			String(d["subtitle"]),
			exit_charge_duration
		)
		if portal != null:
			portal.exit_portal_activated.connect(_on_exit_portal_activated)
			portal.play_spawn_pop()
			exit_portals.append(portal)

	_exit_spawned = not exit_portals.is_empty()
	if _exit_spawned:
		exit_portals_spawned.emit(exit_portals)
	return exit_portals


func _bind_spawner_and_init() -> void:
	if not enable_tactical_portals:
		return

	if not SquadManager.valid_walkable_points.is_empty():
		_spawn_tactical_portal_pair()
		return

	var spawner: EnemySpawner = get_node_or_null(spawner_path) as EnemySpawner
	if spawner != null:
		if spawner.has_spawned:
			_spawn_tactical_portal_pair()
		elif not spawner.spawning_finished.is_connected(_on_spawning_finished):
			spawner.spawning_finished.connect(_on_spawning_finished, CONNECT_ONE_SHOT)


func _on_spawning_finished() -> void:
	if enable_tactical_portals and not _tactical_spawned:
		_spawn_tactical_portal_pair()


func _spawn_tactical_portal_pair() -> void:
	if _tactical_spawned or not enable_tactical_portals:
		return

	var walkable: Array[Vector3] = SquadManager.valid_walkable_points
	if walkable.size() < 2:
		return

	var pair: Array[Vector3] = _pick_far_apart_pair(walkable)
	if pair.size() < 2:
		return

	var portal_a: Portal3D = _instantiate_portal(
		"TacticalPortal_A",
		pair[0],
		Portal3D.PortalKind.TACTICAL,
		COLOR_TACTICAL,
		"TAKTİK PORTAL",
		"Çift Yönlü Işınlanma",
		0.0
	)
	var portal_b: Portal3D = _instantiate_portal(
		"TacticalPortal_B",
		pair[1],
		Portal3D.PortalKind.TACTICAL,
		COLOR_TACTICAL,
		"TAKTİK PORTAL",
		"Çift Yönlü Işınlanma",
		0.0
	)
	if portal_a == null or portal_b == null:
		return

	portal_a.linked_portal = portal_b
	portal_b.linked_portal = portal_a
	portal_a.actor_entered_tactical.connect(_on_tactical_portal_entered)
	portal_b.actor_entered_tactical.connect(_on_tactical_portal_entered)

	# İki portal birbirine doğru baksın
	_face_portal_towards(portal_a, portal_b.global_position)
	_face_portal_towards(portal_b, portal_a.global_position)

	tactical_portals = [portal_a, portal_b]
	_tactical_spawned = true


func _on_tactical_portal_entered(portal: Portal3D, actor: Node3D) -> void:
	if not is_instance_valid(portal) or not is_instance_valid(portal.linked_portal):
		return
	if not is_instance_valid(actor) or actor.is_queued_for_deletion():
		return
	if is_actor_on_cooldown(actor):
		return

	var health: HealthComponent = SquadManager.get_unit_health(actor)
	if health != null and health.is_dead:
		return

	_execute_teleport(actor, portal, portal.linked_portal, true)


func _execute_teleport(actor: Node3D, from_portal: Portal3D, to_portal: Portal3D, pull_followers: bool) -> void:
	var uid: int = actor.get_instance_id()
	_cooldowns[uid] = teleport_cooldown

	# Çıkış portalının hemen yanına hafif yayılımlı yerleştir (iç içe binmeyi azalt)
	var angle: float = randf_range(0.0, TAU)
	var jitter: Vector3 = Vector3(cos(angle) * 0.55, 0.55, sin(angle) * 0.55)
	actor.global_position = to_portal.global_position + jitter
	if actor.has_method("on_portal_teleported"):
		actor.call("on_portal_teleported")

	from_portal.play_teleport_burst()
	to_portal.play_teleport_burst()
	actor_teleported.emit(actor, from_portal, to_portal)

	if pull_followers and SquadManager.is_faction_leader_node(actor):
		_queue_follower_pulls(actor, from_portal, to_portal)


func _queue_follower_pulls(leader: Node3D, from_portal: Portal3D, to_portal: Portal3D) -> void:
	var fid: int = -1
	if leader.has_method("get_faction_id"):
		fid = int(leader.call("get_faction_id"))
	if fid <= SquadManager.NEUTRAL_FACTION_ID:
		return

	var members: Array[Node3D] = SquadManager.get_faction_members(fid)
	var radius_sq: float = follower_pull_radius * follower_pull_radius
	var stagger_idx: int = 0
	for member: Node3D in members:
		if not is_instance_valid(member) or member == leader:
			continue
		if is_actor_on_cooldown(member):
			continue
		var diff: Vector3 = member.global_position - from_portal.global_position
		diff.y = 0.0
		if diff.length_squared() > radius_sq:
			continue
		stagger_idx += 1
		_cooldowns[member.get_instance_id()] = teleport_cooldown
		_pending_follower_pulls.append({
			"actor": member,
			"from_portal": from_portal,
			"to_portal": to_portal,
			"timer": float(stagger_idx) * maxf(0.05, follower_pull_interval)
		})


func _on_exit_portal_activated(_portal: Portal3D, kind: Portal3D.PortalKind) -> void:
	var room_mod: int = 0
	match kind:
		Portal3D.PortalKind.EXIT_SWARM:
			room_mod = 1 # ProgressionManager.RoomModifier.SWARM
		Portal3D.PortalKind.EXIT_ELITE:
			room_mod = 2 # ProgressionManager.RoomModifier.ELITE
		Portal3D.PortalKind.EXIT_MUTATION:
			room_mod = 3 # ProgressionManager.RoomModifier.MUTATION

	exit_portal_chosen.emit(room_mod)
	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("on_exit_portal_entered"):
		ProgressionManager.call("on_exit_portal_entered", room_mod)


func _instantiate_portal(
	p_name: String,
	walkable_pos: Vector3,
	kind: Portal3D.PortalKind,
	color: Color,
	title: String,
	subtitle: String,
	charge_sec: float
) -> Portal3D:
	var inst: Node = portal_scene.instantiate() if portal_scene != null else Portal3D.new()
	var portal: Portal3D = inst as Portal3D
	if portal == null:
		inst.queue_free()
		return null
	portal.name = p_name
	# walkable_pos blok üstünden spawn_height_offset (0.55) yukarda; portalı blok yüzeyine oturt
	var ground_pos := Vector3(walkable_pos.x, walkable_pos.y - 0.52, walkable_pos.z)
	add_child(portal)
	portal.global_position = ground_pos
	portal.configure(kind, color, title, subtitle, charge_sec)
	return portal


func _pick_far_apart_pair(walkable: Array[Vector3]) -> Array[Vector3]:
	var player: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	var player_pos: Vector3 = player.global_position if is_instance_valid(player) else SquadManager.map_center

	# Örnekleme ile birbirine en uzak iki geçerli blok noktasını bul
	var sample_pool: Array[Vector3] = []
	sample_pool.assign(walkable)
	sample_pool.shuffle()
	var cap: int = mini(sample_pool.size(), 64)

	var best_a: Vector3 = sample_pool[0]
	var best_b: Vector3 = sample_pool[mini(1, sample_pool.size() - 1)]
	var best_score: float = -INF

	for i: int in range(cap):
		var a: Vector3 = sample_pool[i]
		# Oyuncunun tam üstüne koyma
		var pa_sq: float = _horiz_dist_sq(a, player_pos)
		if pa_sq < 9.0:
			continue
		for j: int in range(i + 1, cap):
			var b: Vector3 = sample_pool[j]
			var pb_sq: float = _horiz_dist_sq(b, player_pos)
			if pb_sq < 9.0:
				continue
			var ab_dist: float = sqrt(_horiz_dist_sq(a, b))
			var score: float = ab_dist
			if ab_dist >= min_tactical_pair_distance:
				score += 10.0
			if score > best_score:
				best_score = score
				best_a = a
				best_b = b

	return [best_a, best_b]


func _pick_exit_portal_positions(
	walkable: Array[Vector3],
	occupied: Array[Vector3],
	player_pos: Vector3,
	count: int
) -> Array[Vector3]:
	var chosen: Array[Vector3] = []
	var pool: Array[Vector3] = []
	pool.assign(walkable)
	pool.shuffle()

	var spacing_passes: Array[float] = [exit_portal_min_spacing, exit_portal_min_spacing * 0.65, 2.2]
	var player_min_sq: float = exit_portal_min_player_dist * exit_portal_min_player_dist

	for spacing: float in spacing_passes:
		var spacing_sq: float = spacing * spacing
		for pos: Vector3 in pool:
			if chosen.size() >= count:
				return chosen
			if _horiz_dist_sq(pos, player_pos) < player_min_sq and spacing > 2.5:
				continue
			if not _is_clear(pos, occupied, spacing_sq):
				continue
			if not _is_clear(pos, chosen, spacing_sq):
				continue
			chosen.append(pos)

	return chosen


func _is_clear(pos: Vector3, others: Array[Vector3], min_dist_sq: float) -> bool:
	for o: Vector3 in others:
		if _horiz_dist_sq(pos, o) < min_dist_sq:
			return false
	return true


func _horiz_dist_sq(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return dx * dx + dz * dz


func _face_portal_towards(portal: Portal3D, target_pos: Vector3) -> void:
	var diff: Vector3 = target_pos - portal.global_position
	diff.y = 0.0
	if diff.length_squared() > 0.01:
		portal.look_at(portal.global_position + diff.normalized(), Vector3.UP)
