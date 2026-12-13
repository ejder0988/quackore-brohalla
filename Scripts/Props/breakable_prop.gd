class_name BreakableProp
extends Node3D

## Oyuncunun grubu yanına gelince otomatik vurup kırdığı obje (varil, çömlek, sandık).
## Oyuncu grubundaki her birim (düşman yoksa) vurarak kırar; ayrıca hücum yetenekleri ve fırlatılan bedenler de kırar.
## Kırılınca kendi sprite'ından kesilen parçalar gore gibi etrafa saçılır ve loot_table'dan ganimet düşer.
## Oyuncu grubundan biri kırdıysa düşen ganimet yalnızca o birime gider; sandıktan ayrıca altın kıvılcımları çıkar.

signal broken(prop: BreakableProp)

static var active_props: Array[BreakableProp] = []
static var _debris_cache: Dictionary = {}

@export var sheet_texture: Texture2D = null
## Sprite sayfasındaki hücre; boş pikseller otomatik kırpılır.
@export var region: Rect2i = Rect2i(0, 0, 32, 32)
@export_range(0.01, 0.15, 0.001) var pixel_size: float = 0.05
@export var shaded: bool = true

@export_group("Dayanıklılık")
@export_range(1, 12) var hits_to_break: int = 2
## Vuruş menziline eklenen obje yarıçapı (büyük objeler biraz uzaktan da vurulur).
@export_range(0.1, 1.5, 0.05) var hit_radius: float = 0.45

@export_group("Ganimet")
@export var loot_table: Array[LootEntry] = []
@export_range(0, 6) var loot_rolls: int = 1
## Sandık gibi özel objelerde kırılınca altın parıltı + yazı.
@export var sparkle_on_break: bool = false
@export var break_label: String = ""
## Kırılınca çıkan altın kıvılcımı sayısı (min, max). Yalnızca oyuncu grubu kırınca çıkar; 0 = yok.
@export var coin_count: Vector2i = Vector2i(0, 0)
## Her kıvılcımın sağ üstteki altın sayacına eklediği miktar.
@export_range(1, 50, 1) var coin_value: int = 1

@export_group("Parçalanma")
@export var debris_piece_count: Vector2i = Vector2i(7, 11)
@export_range(1.0, 20.0, 0.5, "suffix:sn") var debris_stay_duration: float = 6.0
@export var dust_color: Color = Color(0.62, 0.50, 0.38, 1.0)

var _visual: Node3D = null
var _sprite: Sprite3D = null
var _shadow: MeshInstance3D = null
var _used_rect: Rect2i = Rect2i()
var _hits_left: int = 2
var _is_broken: bool = false
var _hit_tween: Tween = null
var _sprite_height: float = 1.0


func _enter_tree() -> void:
	if not active_props.has(self):
		active_props.append(self)


func _exit_tree() -> void:
	active_props.erase(self)


func _ready() -> void:
	_hits_left = maxi(1, hits_to_break)
	_build_visual()


func is_broken() -> bool:
	return _is_broken


## Oyuncunun vuruş menzilindeki en yakın sağlam objeyi döndürür (yoksa null).
static func find_target(
	origin: Vector3,
	facing_dir: Vector3,
	max_range: float,
	require_arc: bool,
	min_dot: float,
	max_vertical: float = 1.6
) -> BreakableProp:
	var best: BreakableProp = null
	var best_dist: float = INF
	for prop: BreakableProp in active_props:
		if not is_instance_valid(prop) or prop._is_broken or not prop.is_inside_tree():
			continue
		var d: Vector3 = prop.global_position - origin
		if absf(d.y) > max_vertical + 0.6:
			continue
		d.y = 0.0
		var dist: float = d.length()
		if dist - prop.hit_radius > max_range:
			continue
		if require_arc and dist > 0.05:
			if facing_dir.dot(d / dist) < min_dot and dist > prop.hit_radius:
				continue
		if dist < best_dist:
			best_dist = dist
			best = prop
	return best


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	_used_rect = region
	var img: Image = _get_sheet_image()
	if img != null:
		var safe_region: Rect2i = region.intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
		var used: Rect2i = img.get_region(safe_region).get_used_rect()
		if used.size.x > 0 and used.size.y > 0:
			_used_rect = Rect2i(safe_region.position + used.position, used.size)

	_sprite = Sprite3D.new()
	_sprite.name = "Sprite3D"
	_sprite.texture = sheet_texture
	_sprite.region_enabled = true
	_sprite.region_rect = Rect2(_used_rect)
	_sprite.pixel_size = pixel_size
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.shaded = shaded
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.layers = 4
	_sprite_height = float(_used_rect.size.y) * pixel_size
	_sprite.position.y = _sprite_height * 0.5
	_visual.add_child(_sprite)

	_shadow = MeshInstance3D.new()
	_shadow.layers = 4
	_shadow.mesh = SpriteGibPiece._get_shared_shadow_mesh()
	_shadow.material_override = SpriteGibPiece._get_shared_shadow_mat()
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var r: float = clampf(float(_used_rect.size.x) * pixel_size * 0.48, 0.2, 0.8)
	_shadow.scale = Vector3(r, 1.0, r)
	_shadow.position.y = 0.02
	add_child(_shadow)


## Oyuncunun yumruğu isabet etti.
func receive_player_hit(attacker: Node3D, hit_dir: Vector3, is_heavy: bool = false) -> void:
	if _is_broken:
		return
	var flat_dir := Vector3(hit_dir.x, 0.0, hit_dir.z)
	flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.FORWARD

	_hits_left -= 2 if is_heavy else 1
	var contact: Vector3 = global_position + Vector3(0.0, _sprite_height * 0.5, 0.0) - flat_dir * 0.18

	var pool: CombatVFXPool = CombatVFXPool.get_pool(self)
	if pool != null and CombatEffects.particles_globally_enabled:
		pool.spawn_hit_impact(contact, flat_dir, 1.2 if _hits_left <= 0 else 0.95)

	if _hits_left <= 0:
		_break(flat_dir, attacker)
		return

	if not (is_instance_valid(AudioManager) and AudioManager.play_prop_hit(global_position)):
		ProceduralSfx.play_at(ProceduralSfx.get_wood_crack(false), global_position, -5.0, 0.12)
	# Ekran hitstop/sarsıntısı yalnızca kontrol edilen karakter vurunca (takım arkadaşları oyunu durdurmasın).
	if attacker is Player:
		HitFeedbackController.trigger_player_hit(false, flat_dir)
	_spawn_debris(flat_dir, randi_range(2, 3), true)
	_play_hit_reaction(flat_dir)


## Hücum / fırlatılan beden çarpması: kalan dayanıklılığa bakmadan anında kırılır.
func force_break(attacker: Node3D, hit_dir: Vector3) -> void:
	if _is_broken:
		return
	var flat_dir := Vector3(hit_dir.x, 0.0, hit_dir.z)
	flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.FORWARD
	_hits_left = 0
	var pool: CombatVFXPool = CombatVFXPool.get_pool(self)
	if pool != null and CombatEffects.particles_globally_enabled:
		pool.spawn_hit_impact(global_position + Vector3(0.0, _sprite_height * 0.5, 0.0), flat_dir, 1.2)
	_break(flat_dir, attacker)


func _play_hit_reaction(flat_dir: Vector3) -> void:
	if not is_instance_valid(_visual) or not is_instance_valid(_sprite):
		return
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	# Hasar arttıkça obje biraz daha "yorgun" görünür
	var damage_ratio: float = 1.0 - float(maxi(0, _hits_left)) / float(maxi(1, hits_to_break))
	_visual.position = flat_dir * 0.12
	_sprite.scale = Vector3(1.22, 0.80, 1.0)
	_sprite.modulate = Color(2.4, 2.2, 1.9, 1.0)
	var rest_tint: Color = Color.WHITE.lerp(Color(0.82, 0.74, 0.68, 1.0), damage_ratio)
	_hit_tween = create_tween().set_parallel(true)
	_hit_tween.tween_property(_visual, "position", Vector3.ZERO, 0.28).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_hit_tween.tween_property(_sprite, "scale", Vector3.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hit_tween.tween_property(_sprite, "modulate", rest_tint, 0.14)


func _break(flat_dir: Vector3, attacker: Node3D) -> void:
	_is_broken = true
	active_props.erase(self)
	var parent_node: Node = get_parent()
	var center: Vector3 = global_position + Vector3(0.0, _sprite_height * 0.45, 0.0)

	if not (is_instance_valid(AudioManager) and AudioManager.play_prop_break(global_position)):
		ProceduralSfx.play_at(ProceduralSfx.get_wood_crack(true), global_position, -1.0, 0.1)
	if attacker is Player:
		HitFeedbackController.trigger_player_hit(true, flat_dir)
		(attacker as Player).trigger_camera_shake(0.16, 0.12, flat_dir)
		StatsManager.add_stat("props_broken")

	_spawn_debris(flat_dir, randi_range(debris_piece_count.x, maxi(debris_piece_count.x, debris_piece_count.y)), false)
	CombatEffects.spawn_spawn_puff(parent_node, global_position, dust_color)
	CombatEffects.spawn_gib_thud_dust(parent_node, global_position + Vector3(0.0, 0.05, 0.0))

	if sparkle_on_break:
		CombatEffects.spawn_spawn_puff(parent_node, center, Color(1.0, 0.84, 0.28, 1.0))
		if not break_label.is_empty():
			FloatingText3D.spawn(parent_node, center + Vector3(0.0, 0.7, 0.0), break_label, Color(1.0, 0.86, 0.32, 1.0), 46, 1.0, 1.0)

	var loot_owner: Node3D = _resolve_loot_owner(attacker)
	_drop_loot(parent_node, center, loot_owner)
	if loot_owner != null:
		_spawn_coins(parent_node, center)
	broken.emit(self)

	if is_instance_valid(_visual):
		_visual.visible = false
	if is_instance_valid(_shadow):
		_shadow.visible = false
	queue_free()


## Kıran birim oyuncu grubundaysa ganimet ona ayrılır; değilse (rakip/tarafsız fırlatma vb.) null.
static func _resolve_loot_owner(attacker: Node3D) -> Node3D:
	if not is_instance_valid(attacker) or not attacker.has_method("get_faction_id"):
		return null
	if int(attacker.call("get_faction_id")) != SquadManager.PLAYER_FACTION_ID:
		return null
	return attacker


## Sandıktan fışkıran minik parlak altın kıvılcımları; kısa bir sıçrayıştan sonra
## sağ üstteki altın sayacına uçup kaybolurlar (bkz. RecruitBudgetPopupUI.spawn_world_coin).
func _spawn_coins(parent_node: Node, center: Vector3) -> void:
	if coin_count.y <= 0 or not is_instance_valid(parent_node):
		return
	var n: int = randi_range(maxi(0, coin_count.x), maxi(coin_count.x, coin_count.y))
	for i: int in range(n):
		RecruitBudgetPopupUI.spawn_world_coin(parent_node, center, coin_value, float(i) * 0.06)


func _drop_loot(parent_node: Node, center: Vector3, loot_owner: Node3D = null) -> void:
	if not is_instance_valid(parent_node) or loot_table.is_empty():
		return
	var total_weight: float = 0.0
	for entry: LootEntry in loot_table:
		if entry != null:
			total_weight += maxf(0.0, entry.weight)
	if total_weight <= 0.0:
		return

	for _roll: int in range(loot_rolls):
		var pick: float = randf() * total_weight
		var chosen: LootEntry = null
		for entry: LootEntry in loot_table:
			if entry == null:
				continue
			pick -= maxf(0.0, entry.weight)
			if pick <= 0.0:
				chosen = entry
				break
		if chosen == null or randf() > chosen.drop_chance:
			continue
		var count: int = randi_range(chosen.min_count, maxi(chosen.min_count, chosen.max_count))
		for _i: int in range(count):
			var item := PickupItem.new()
			item.pickup_type = chosen.pickup_type
			item.reserved_for = loot_owner
			if chosen.amount_override > 0.0:
				item.amount = chosen.amount_override
			parent_node.add_child(item)
			item.global_position = center
			var ang: float = randf_range(0.0, TAU)
			var horiz := Vector3(cos(ang), 0.0, sin(ang)) * randf_range(0.9, 2.1)
			item.launch(Vector3(horiz.x, randf_range(5.0, 6.8), horiz.z))


## Sprite'ı parçalara bölüp SpriteGibPiece ile fırlatır (kan bırakmayan "gore").
func _spawn_debris(flat_dir: Vector3, count: int, small_chips: bool) -> void:
	var parent_node: Node = get_parent()
	if not is_instance_valid(parent_node) or count <= 0:
		return
	var pieces: Array[ImageTexture] = _get_debris_textures()
	if pieces.is_empty():
		return

	var gibs: Array[SpriteGibPiece] = CombatEffects._active_gibs
	var i_clean: int = gibs.size() - 1
	while i_clean >= 0:
		if not is_instance_valid(gibs[i_clean]):
			gibs.remove_at(i_clean)
		i_clean -= 1
	while gibs.size() + count > CombatEffects.MAX_ACTIVE_GIBS and not gibs.is_empty():
		var oldest: SpriteGibPiece = gibs.pop_front() as SpriteGibPiece
		if is_instance_valid(oldest):
			oldest.force_fade_out(0.25)

	var order: Array[int] = []
	for idx: int in range(pieces.size()):
		order.append(idx)
	order.shuffle()

	for i: int in range(count):
		var tex: ImageTexture = pieces[order[i % order.size()]]
		var piece := SpriteGibPiece.new()
		piece.emit_blood = false
		parent_node.add_child(piece)
		var scale_mult: float = randf_range(0.55, 0.8) if small_chips else randf_range(0.95, 1.15)
		piece.setup_piece(tex, pixel_size, Vector3.ONE * scale_mult, randf() < 0.5, Color.WHITE, (not small_chips) and i < 2)
		piece.global_position = global_position + Vector3(
			randf_range(-0.2, 0.2),
			randf_range(0.15, maxf(0.2, _sprite_height * 0.8)),
			randf_range(-0.2, 0.2)
		)
		var ang: float = randf_range(0.0, TAU)
		var radial := Vector3(cos(ang), 0.0, sin(ang))
		var horiz: Vector3
		var up_speed: float
		if small_chips:
			horiz = radial * randf_range(0.6, 1.6) + flat_dir * randf_range(0.8, 1.8)
			up_speed = randf_range(2.2, 3.8)
		else:
			horiz = radial * randf_range(1.6, 3.8) + flat_dir * randf_range(1.0, 2.6)
			up_speed = randf_range(3.2, 6.2)
		var spin: float = (-1.0 if randf() < 0.5 else 1.0) * randf_range(6.0, 14.0)
		var stay: float = (debris_stay_duration * 0.3) if small_chips else debris_stay_duration + randf_range(-0.8, 1.5)
		piece.launch(Vector3(horiz.x, up_speed, horiz.z), spin, randf_range(-PI, PI), stay, 0.9)
		gibs.append(piece)


func _get_sheet_image() -> Image:
	if sheet_texture == null:
		return null
	return CombatEffects._get_decoded_texture_image(sheet_texture)


## Sprite'ı düzensiz bloklara ayırır (+1 px koyu dış çizgi); sonuç bölge başına önbelleğe alınır.
func _get_debris_textures() -> Array[ImageTexture]:
	var key: String = "%d:%d,%d,%d,%d" % [
		sheet_texture.get_rid().get_id() if sheet_texture != null else 0,
		_used_rect.position.x, _used_rect.position.y, _used_rect.size.x, _used_rect.size.y
	]
	if _debris_cache.has(key):
		var cached: Array[ImageTexture] = _debris_cache[key]
		return cached

	var result: Array[ImageTexture] = []
	var img: Image = _get_sheet_image()
	if img == null or _used_rect.size.x <= 0 or _used_rect.size.y <= 0:
		_debris_cache[key] = result
		return result

	var src: Image = img.get_region(_used_rect)
	var w: int = src.get_width()
	var h: int = src.get_height()
	var cols: int = clampi(int(round(float(w) / 7.0)), 2, 4)
	var rows: int = clampi(int(round(float(h) / 7.0)), 2, 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)

	# Düzensiz kesim çizgileri (dümdüz ızgara yerine kırık tahta hissi)
	var x_cuts: Array[int] = [0]
	for c: int in range(1, cols):
		x_cuts.append(clampi(int(float(w) * float(c) / float(cols)) + rng.randi_range(-1, 1), 1, w - 1))
	x_cuts.append(w)
	var y_cuts: Array[int] = [0]
	for r: int in range(1, rows):
		y_cuts.append(clampi(int(float(h) * float(r) / float(rows)) + rng.randi_range(-1, 1), 1, h - 1))
	y_cuts.append(h)

	for ry: int in range(rows):
		for cx: int in range(cols):
			var cell := Rect2i(x_cuts[cx], y_cuts[ry], x_cuts[cx + 1] - x_cuts[cx], y_cuts[ry + 1] - y_cuts[ry])
			if cell.size.x <= 0 or cell.size.y <= 0:
				continue
			# Komşu hücreye 1 px taşan dişli kenar
			var grown: Rect2i = cell.grow_individual(
				1 if cx > 0 and rng.randf() < 0.5 else 0,
				1 if ry > 0 and rng.randf() < 0.5 else 0,
				1 if cx < cols - 1 and rng.randf() < 0.5 else 0,
				1 if ry < rows - 1 and rng.randf() < 0.5 else 0
			).intersection(Rect2i(0, 0, w, h))
			var part: Image = src.get_region(grown)
			var used: Rect2i = part.get_used_rect()
			if used.size.x * used.size.y < 6:
				continue
			var opaque: int = 0
			for py: int in range(used.position.y, used.end.y):
				for px: int in range(used.position.x, used.end.x):
					if part.get_pixel(px, py).a > 0.1:
						opaque += 1
			if opaque < 5:
				continue
			var padded := Image.create(used.size.x + 2, used.size.y + 2, false, Image.FORMAT_RGBA8)
			padded.fill(Color(0, 0, 0, 0))
			padded.blit_rect(part, used, Vector2i(1, 1))
			PickupItem._apply_outline(padded, Color(0.08, 0.06, 0.06, 1.0))
			result.append(ImageTexture.create_from_image(padded))

	_debris_cache[key] = result
	return result
