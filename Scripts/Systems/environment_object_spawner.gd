class_name EnvironmentObjectSpawner
extends Node3D

## ENVO.png sprite sayfasındaki objeleri haritaya dağıtır:
## - Kırılabilir: 3 varil + 3 çömlek (elma düşürür) ve sandık (genişletilebilir ganimet tablosu).
## - Dekor (prop): 3 kuru ağaç, 8 kaya, 6 ot öbeği — yürünebilir hücrelere rastgele.
## EnemySpawner harita düzenini kaydettikten sonra spawn_objects() çağırır; sahneye elle de eklenebilir.

const DEFAULT_SHEET: Texture2D = preload("res://Sprites/ENVO.png")

const BARREL_REGIONS: Array[Rect2i] = [Rect2i(0, 0, 32, 32), Rect2i(32, 0, 32, 32), Rect2i(64, 0, 32, 32)]
const POT_REGIONS: Array[Rect2i] = [Rect2i(0, 32, 32, 32), Rect2i(32, 32, 32, 32), Rect2i(64, 32, 32, 32)]
const CHEST_REGION: Rect2i = Rect2i(0, 64, 32, 32)
const TREE_REGIONS: Array[Rect2i] = [Rect2i(96, 0, 32, 32), Rect2i(96, 32, 32, 32), Rect2i(96, 64, 32, 32)]
const ROCK_REGIONS: Array[Rect2i] = [
	Rect2i(32, 64, 16, 16), Rect2i(48, 64, 16, 16), Rect2i(64, 64, 16, 16), Rect2i(80, 64, 16, 16),
	Rect2i(32, 80, 16, 16), Rect2i(48, 80, 16, 16), Rect2i(64, 80, 16, 16), Rect2i(80, 80, 16, 16),
]
const GRASS_REGIONS: Array[Rect2i] = [
	Rect2i(0, 96, 16, 16), Rect2i(16, 96, 16, 16), Rect2i(32, 96, 16, 16),
	Rect2i(48, 96, 16, 16), Rect2i(64, 96, 16, 16), Rect2i(80, 96, 16, 16),
]

enum BreakableKind { BARREL, POT, CHEST }

@export var sheet_texture: Texture2D = DEFAULT_SHEET
@export var spawn_seed: int = 0  ## 0 = her maçta farklı

@export_group("Kırılabilir Objeler")
@export_range(0, 60) var barrel_count: int = 8
@export_range(0, 60) var pot_count: int = 7
@export_range(0, 20) var chest_count: int = 2
@export_range(0.01, 0.12, 0.001) var breakable_pixel_size: float = 0.05
@export_range(1, 10) var barrel_hits: int = 2
@export_range(1, 10) var pot_hits: int = 1
@export_range(1, 10) var chest_hits: int = 3
## Boşsa varsayılan: her zaman 1 elma.
@export var barrel_loot_table: Array[LootEntry] = []
## Boşsa varsayılan: her zaman 1 elma.
@export var pot_loot_table: Array[LootEntry] = []
## Boşsa varsayılan: 1-2 elma. Yeni ganimet türleri buraya eklenebilir.
@export var chest_loot_table: Array[LootEntry] = []
## Sandıktan çıkan altın kıvılcımı sayısı (min, max); her biri sağ üstteki sayaca uçar.
@export var chest_coin_count: Vector2i = Vector2i(3, 6)
## Her kıvılcımın değeri (altın).
@export_range(1, 50, 1) var chest_coin_value: int = 1
@export_range(0.0, 20.0, 0.5, "suffix:m") var player_safe_radius: float = 3.0
@export_range(0.5, 8.0, 0.1, "suffix:m") var breakable_min_spacing: float = 2.2

@export_group("Yeniden Doğma")
@export var respawn_breakables: bool = true
@export_range(2.0, 180.0, 1.0, "suffix:sn") var respawn_delay: float = 28.0
@export_range(0.0, 30.0, 0.5, "suffix:m") var respawn_min_distance_from_player: float = 9.0
## Yer bulunamazsa yeniden deneme aralığı.
@export_range(0.5, 20.0, 0.5, "suffix:sn") var respawn_retry_delay: float = 3.0
## Haritadaki kırılabilir sayısını periyodik kontrol eder; eksik varsa (bekleyenler hariç) yeniden doğma sırasına ekler.
@export_range(1.0, 30.0, 0.5, "suffix:sn") var population_check_interval: float = 5.0

@export_group("Dekor (Prop)")
@export_range(0, 200) var tree_count: int = 32
@export_range(0, 300) var rock_count: int = 70
@export_range(0, 600) var grass_clump_count: int = 80
@export_range(1, 8) var grass_per_clump: int = 5
@export_range(0.01, 0.2, 0.001) var tree_pixel_size: float = 0.105
@export_range(0.01, 0.12, 0.001) var rock_pixel_size: float = 0.045
@export_range(0.01, 0.12, 0.001) var grass_pixel_size: float = 0.05
@export var prop_shaded: bool = true
## Karakter içinden geçince ağaç/kaya/otların sallanma şiddeti (0 = kapalı).
@export_range(0.0, 3.0, 0.05) var prop_sway_strength: float = 1.0

var _container: Node3D = null
var _sway_field: PropSwayField = null
var _rng := RandomNumberGenerator.new()
var _occupied: PackedVector3Array = PackedVector3Array()
var _respawn_timers: Array[Dictionary] = []  # {t: float, kind: BreakableKind}
var _spawn_token: int = 0
var _population_check_t: float = 0.0
## EnemySpawner.spawn_height_offset ile aynı: yürünebilir noktalar zeminden bu kadar yukarıda kaydedilir.
var walkable_height_offset: float = 0.55


func _process(delta: float) -> void:
	if not SquadManager.is_gameplay_active():
		return
	if respawn_breakables and is_instance_valid(_container):
		_population_check_t -= delta
		if _population_check_t <= 0.0:
			_population_check_t = population_check_interval
			_ensure_breakable_population()
	if _respawn_timers.is_empty():
		return
	var i: int = _respawn_timers.size() - 1
	while i >= 0:
		var entry: Dictionary = _respawn_timers[i]
		entry["t"] = float(entry["t"]) - delta
		if float(entry["t"]) <= 0.0:
			_respawn_timers.remove_at(i)
			_respawn_breakable(int(entry["kind"]) as BreakableKind)
		i -= 1


## Mevcut objeleri temizleyip haritaya yeniden dağıtır.
func spawn_objects() -> void:
	clear_objects()
	_spawn_token += 1
	var my_token: int = _spawn_token
	# GridMap çarpışmaları fizik uzayına işlensin diye bir fizik karesi bekle (zemin ışınları için).
	if is_inside_tree():
		await get_tree().physics_frame
	if not is_inside_tree() or my_token != _spawn_token:
		return
	if SquadManager.valid_walkable_points.is_empty():
		push_warning("EnvironmentObjectSpawner: Yürünebilir nokta yok, objeler dağıtılamadı.")
		return
	if sheet_texture == null:
		sheet_texture = DEFAULT_SHEET

	if spawn_seed != 0:
		_rng.seed = spawn_seed
	else:
		_rng.randomize()

	_container = Node3D.new()
	_container.name = "EnvoObjects"
	add_child(_container)
	_sway_field = PropSwayField.new()
	_sway_field.name = "PropSwayField"
	_sway_field.sway_strength = prop_sway_strength
	_container.add_child(_sway_field)

	var points: Array[Vector3] = []
	points.assign(SquadManager.valid_walkable_points)
	var player_pos: Vector3 = _get_player_pos()

	# 1) Kırılabilirler (oyuncu doğuş noktasından biraz uzakta)
	for i: int in range(chest_count):
		_place_breakable(BreakableKind.CHEST, points, player_pos, player_safe_radius + 3.0)
	for i: int in range(barrel_count):
		_place_breakable(BreakableKind.BARREL, points, player_pos, player_safe_radius)
	for i: int in range(pot_count):
		_place_breakable(BreakableKind.POT, points, player_pos, player_safe_radius)

	# 2) Dekor
	for i: int in range(tree_count):
		var pos: Variant = _pick_free_point(points, 1.8, player_pos, 1.5)
		if pos != null:
			_spawn_static_prop(TREE_REGIONS[_rng.randi() % TREE_REGIONS.size()], tree_pixel_size, pos as Vector3, 0.55, PropSwayField.SwayKind.TREE)
	for i: int in range(rock_count):
		var pos: Variant = _pick_free_point(points, 0.7, player_pos, 0.0)
		if pos != null:
			_spawn_static_prop(ROCK_REGIONS[_rng.randi() % ROCK_REGIONS.size()], rock_pixel_size * _rng.randf_range(0.85, 1.25), pos as Vector3, 0.3, PropSwayField.SwayKind.ROCK)
	for i: int in range(grass_clump_count):
		var center: Variant = _pick_free_point(points, 0.5, player_pos, 0.0)
		if center == null:
			continue
		var clump_n: int = _rng.randi_range(maxi(1, grass_per_clump - 2), grass_per_clump)
		for g: int in range(clump_n):
			var off := Vector3(_rng.randf_range(-0.55, 0.55), 0.0, _rng.randf_range(-0.55, 0.55))
			var gpos: Vector3 = (center as Vector3) + off
			var ground: Variant = _ground_at(gpos)
			if ground == null:
				continue
			_spawn_static_prop(GRASS_REGIONS[_rng.randi() % GRASS_REGIONS.size()], grass_pixel_size * _rng.randf_range(0.85, 1.2), ground as Vector3, 0.0, PropSwayField.SwayKind.GRASS)


func clear_objects() -> void:
	_respawn_timers.clear()
	_occupied.resize(0)
	if is_instance_valid(_container):
		_container.queue_free()
	_container = null


# ---------------------------------------------------------------------------
# Kırılabilirler
# ---------------------------------------------------------------------------

func _place_breakable(kind: BreakableKind, points: Array[Vector3], avoid_pos: Vector3, avoid_radius: float) -> BreakableProp:
	var pos: Variant = _pick_free_point(points, breakable_min_spacing, avoid_pos, avoid_radius)
	if pos == null:
		return null
	return _create_breakable(kind, pos as Vector3)


func _create_breakable(kind: BreakableKind, ground_pos: Vector3) -> BreakableProp:
	var prop := BreakableProp.new()
	prop.sheet_texture = sheet_texture
	prop.pixel_size = breakable_pixel_size
	match kind:
		BreakableKind.BARREL:
			prop.name = "Barrel"
			prop.region = BARREL_REGIONS[_rng.randi() % BARREL_REGIONS.size()]
			prop.hits_to_break = barrel_hits
			prop.loot_table = barrel_loot_table if not barrel_loot_table.is_empty() else _default_apple_table(1, 1)
			prop.dust_color = Color(0.58, 0.46, 0.36, 1.0)
		BreakableKind.POT:
			prop.name = "Pot"
			prop.region = POT_REGIONS[_rng.randi() % POT_REGIONS.size()]
			prop.hits_to_break = pot_hits
			prop.hit_radius = 0.4
			prop.loot_table = pot_loot_table if not pot_loot_table.is_empty() else _default_apple_table(1, 1)
			prop.dust_color = Color(0.66, 0.44, 0.34, 1.0)
		BreakableKind.CHEST:
			prop.name = "Chest"
			prop.region = CHEST_REGION
			prop.hits_to_break = chest_hits
			prop.hit_radius = 0.55
			prop.loot_table = chest_loot_table if not chest_loot_table.is_empty() else _default_apple_table(1, 2)
			prop.sparkle_on_break = true
			prop.break_label = "SANDIK!"
			prop.coin_count = chest_coin_count
			prop.coin_value = chest_coin_value
			prop.debris_piece_count = Vector2i(9, 13)
			prop.dust_color = Color(0.62, 0.52, 0.40, 1.0)
	prop.set_meta(&"breakable_kind", kind)
	_container.add_child(prop)
	prop.global_position = ground_pos
	prop.broken.connect(_on_breakable_broken)
	_occupied.append(ground_pos)
	return prop


## Güvenlik ağı: haritadaki (kırılmamış) + sıradaki objeler hedef sayının altındaysa eksikleri sıraya ekler.
## Haritadan düşen / sinyalsiz silinen objeler de böylece geri gelir.
func _ensure_breakable_population() -> void:
	var targets: Dictionary = {
		BreakableKind.BARREL: barrel_count,
		BreakableKind.POT: pot_count,
		BreakableKind.CHEST: chest_count,
	}
	var counts: Dictionary = {BreakableKind.BARREL: 0, BreakableKind.POT: 0, BreakableKind.CHEST: 0}
	for child: Node in _container.get_children():
		var prop := child as BreakableProp
		if prop == null or prop.is_broken() or prop.is_queued_for_deletion():
			continue
		var k: int = int(prop.get_meta(&"breakable_kind", BreakableKind.BARREL))
		counts[k] = int(counts.get(k, 0)) + 1
	for entry: Dictionary in _respawn_timers:
		var k: int = int(entry["kind"])
		counts[k] = int(counts.get(k, 0)) + 1
	for k: int in targets.keys():
		var missing: int = int(targets[k]) - int(counts[k])
		for i: int in range(missing):
			_respawn_timers.append({"t": respawn_delay * _rng.randf_range(0.8, 1.3), "kind": k})


func _default_apple_table(min_count: int, max_count: int) -> Array[LootEntry]:
	var table: Array[LootEntry] = [LootEntry.make(PickupItem.PickupType.APPLE, 1.0, 1.0, min_count, max_count)]
	return table


func _on_breakable_broken(prop: BreakableProp) -> void:
	if is_instance_valid(prop):
		var idx: int = _occupied.find(prop.global_position)
		if idx >= 0:
			_occupied.remove_at(idx)
	if not respawn_breakables or not is_instance_valid(prop):
		return
	var kind: BreakableKind = int(prop.get_meta(&"breakable_kind", BreakableKind.BARREL)) as BreakableKind
	_respawn_timers.append({"t": respawn_delay * _rng.randf_range(0.8, 1.3), "kind": kind})


func _respawn_breakable(kind: BreakableKind) -> void:
	if not is_instance_valid(_container):
		return
	var points: Array[Vector3] = []
	points.assign(SquadManager.valid_walkable_points)
	var player_pos: Vector3 = _get_player_pos()
	# Kademeli gevşetme: önce tam kurallar, olmazsa mesafe/aralık azaltılır (obje asla kaybolmasın).
	var prop: BreakableProp = _place_breakable(kind, points, player_pos, respawn_min_distance_from_player)
	if prop == null:
		var pos: Variant = _pick_free_point(points, breakable_min_spacing * 0.5, player_pos, respawn_min_distance_from_player * 0.5)
		if pos != null:
			prop = _create_breakable(kind, pos as Vector3)
	if prop == null:
		# Yer bulunamadı: kısa süre sonra tekrar dene.
		_respawn_timers.append({"t": respawn_retry_delay, "kind": kind})
		return
	# Küçük "belirme" animasyonu
	prop.scale = Vector3(0.01, 0.01, 0.01)
	var tw: Tween = prop.create_tween()
	tw.tween_property(prop, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	CombatEffects.spawn_gib_thud_dust(_container, prop.global_position + Vector3(0.0, 0.05, 0.0))


# ---------------------------------------------------------------------------
# Dekor
# ---------------------------------------------------------------------------

func _spawn_static_prop(
	region: Rect2i,
	px_size: float,
	ground_pos: Vector3,
	occupy_radius: float,
	sway_kind: PropSwayField.SwayKind = PropSwayField.SwayKind.GRASS
) -> void:
	var img: Image = CombatEffects._get_decoded_texture_image(sheet_texture)
	var used_rect: Rect2i = region
	if img != null:
		var used: Rect2i = img.get_region(region).get_used_rect()
		if used.size.x > 0 and used.size.y > 0:
			used_rect = Rect2i(region.position + used.position, used.size)

	var spr := Sprite3D.new()
	spr.texture = sheet_texture
	spr.region_enabled = true
	spr.region_rect = Rect2(used_rect)
	spr.pixel_size = px_size
	spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	spr.shaded = prop_shaded
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spr.flip_h = _rng.randf() < 0.5
	spr.layers = 4
	# Sprite tabanı tam zemine otursun (alt kenarda 1 px gömülme ile havada durmasın)
	var half_h: float = float(used_rect.size.y) * px_size * 0.5
	if prop_sway_strength > 0.0 and is_instance_valid(_sway_field):
		# Değme yarıçapı: sprite genişliğinin yarısı (ağaçta gövdeye yakın kalsın diye tür çarpanı ayrıca uygulanır)
		var touch_r: float = maxf(0.12, float(used_rect.size.x) * px_size * 0.5)
		_sway_field.add_prop(spr, ground_pos, half_h - px_size, sway_kind, touch_r)
	else:
		_container.add_child(spr)
		spr.global_position = ground_pos + Vector3(0.0, half_h - px_size, 0.0)
	if occupy_radius > 0.0:
		_occupied.append(ground_pos)


# ---------------------------------------------------------------------------
# Yerleşim yardımcıları
# ---------------------------------------------------------------------------

## Yürünebilir hücreler arasından diğer objelere min_spacing'den uzak, zemine oturtulmuş bir nokta seçer.
func _pick_free_point(points: Array[Vector3], min_spacing: float, avoid_pos: Vector3, avoid_radius: float) -> Variant:
	if points.is_empty():
		return null
	var min_sq: float = min_spacing * min_spacing
	var avoid_sq: float = avoid_radius * avoid_radius
	for _attempt: int in range(24):
		var base: Vector3 = points[_rng.randi() % points.size()]
		var candidate := base + Vector3(_rng.randf_range(-0.32, 0.32), 0.0, _rng.randf_range(-0.32, 0.32))
		if avoid_radius > 0.0:
			var da := Vector2(candidate.x - avoid_pos.x, candidate.z - avoid_pos.z)
			if da.length_squared() < avoid_sq:
				continue
		var blocked: bool = false
		for other: Vector3 in _occupied:
			var d := Vector2(candidate.x - other.x, candidate.z - other.z)
			if d.length_squared() < min_sq:
				blocked = true
				break
		if blocked:
			continue
		var ground: Variant = _ground_at(candidate)
		if ground == null:
			# Işın tutmadıysa hücre merkezinden zemin yüksekliğini türet (aday zaten hücre içinde).
			return Vector3(candidate.x, base.y - walkable_height_offset, candidate.z)
		return ground
	return null


## Yukarıdan World (katman 1) çarpışmasına ışın atıp zemin noktasını bulur; boşluk/uçurumda null.
func _ground_at(pos: Vector3) -> Variant:
	var world: World3D = get_world_3d()
	if world == null:
		return null
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 1.6, 0.0), pos + Vector3(0.0, -3.0, 0.0), 1)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return null
	var n: Vector3 = hit.get("normal", Vector3.UP)
	if n.dot(Vector3.UP) < 0.8:
		return null
	return hit["position"] as Vector3


func _get_player_pos() -> Vector3:
	var leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if is_instance_valid(leader):
		return leader.global_position
	var scene: Node = get_tree().current_scene if get_tree() != null else null
	var marker: Node3D = scene.get_node_or_null("PlayerSpawn") as Node3D if scene != null else null
	if marker != null:
		return marker.global_position
	return SquadManager.map_center
