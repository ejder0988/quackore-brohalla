class_name PickupItem
extends Node3D

## Kırılabilir objelerden saçılan toplanabilir ganimet (şimdilik elma).
## Sahipsizse oyuncu, takım arkadaşları, tarafsızlar ve rakipler — canı eksik olan herkes alabilir.
## `reserved_for` atanmışsa (oyuncu grubundan biri kırdıysa) yalnızca o birim alır ve ganimet ona doğru kayar.
## Yeni tür eklemek: PickupType'a değer ekle, _apply_effect ve _build_default_texture'a dal ekle.

enum PickupType { APPLE }

const APPLE_COLOR: Color = Color(1.0, 0.36, 0.34, 1.0)

static var _texture_cache: Dictionary = {}

@export var pickup_type: PickupType = PickupType.APPLE
## Etki miktarı (elma: iyileştirilen can / kalp sayısı).
@export var amount: float = 1.0
## Boş bırakılırsa tür için prosedürel piksel sprite üretilir.
@export var texture_override: Texture2D = null
@export_range(0.01, 0.12, 0.001) var pixel_size: float = 0.045

@export_group("Toplama")
@export_range(0.2, 2.0, 0.05) var pickup_radius: float = 0.6
## Bu yarıçap içindeki canı eksik birime doğru elma kayar (mıknatıs).
@export_range(0.0, 4.0, 0.05) var magnet_radius: float = 1.5
@export_range(0.0, 2.0, 0.05, "suffix:sn") var pickup_delay: float = 0.4
## True ise canı tam olan birimler elmayı almaz (boşa gitmez, yerde kalır).
@export var only_when_needed: bool = true
## Sahipli ganimet, sahibine uzaktan doğru kayar (mıknatıs yarıçapı yerine bu menzil).
@export_range(1.0, 40.0, 0.5) var reserved_homing_range: float = 18.0
@export_range(1.0, 20.0, 0.5) var reserved_homing_speed: float = 7.5

## Ganimeti kıran oyuncu grubu birimi. Atanmışsa yalnızca o alabilir; ölür/yok olursa herkese açılır.
var reserved_for: Node3D = null

@export_group("Ömür")
@export_range(3.0, 120.0, 0.5, "suffix:sn") var lifetime: float = 30.0
@export_range(0.5, 10.0, 0.5, "suffix:sn") var blink_duration: float = 5.0

var velocity: Vector3 = Vector3.ZERO

var _visual: Node3D = null
var _sprite: Sprite3D = null
var _shadow: MeshInstance3D = null
var _airborne: bool = false
var _ground_y: float = 0.0
var _has_ground: bool = false
var _bounces: int = 0
var _age: float = 0.0
var _scan_timer: float = 0.0
var _bob_time: float = 0.0
var _collected: bool = false
var _half_height: float = 0.25
var _magnet_target: Node3D = null


func _ready() -> void:
	_build_visual()
	_bob_time = randf_range(0.0, TAU)


## Kırılma anında ganimeti havaya fırlatır; yere düşüp seker, sonra toplanabilir olur.
func launch(initial_velocity: Vector3) -> void:
	velocity = initial_velocity
	_airborne = true
	_bounces = 0
	_probe_ground(global_position)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var tex: Texture2D = texture_override if texture_override != null else _get_default_texture(pickup_type)
	_sprite = Sprite3D.new()
	_sprite.texture = tex
	_sprite.pixel_size = pixel_size
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.shaded = false
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.layers = 2
	_visual.add_child(_sprite)
	var tex_h: float = float(tex.get_height()) if tex != null else 12.0
	_half_height = tex_h * pixel_size * 0.5
	_sprite.position.y = _half_height

	_shadow = MeshInstance3D.new()
	_shadow.layers = 4
	_shadow.mesh = SpriteGibPiece._get_shared_shadow_mesh()
	_shadow.material_override = SpriteGibPiece._get_shared_shadow_mat()
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.scale = Vector3(0.2, 1.0, 0.2)
	add_child(_shadow)


func _physics_process(delta: float) -> void:
	if _collected:
		return

	if _airborne:
		_tick_airborne(delta)
		return

	_age += delta
	_bob_time += delta * 3.2
	if is_instance_valid(_visual):
		_visual.position.y = 0.05 + sin(_bob_time) * 0.05
	if is_instance_valid(_sprite):
		# Kısa periyodik parlama (göz alıcı olsun)
		var glint: float = pow(maxf(0.0, sin(_bob_time * 0.55)), 24.0)
		_sprite.modulate = Color(1.0 + glint * 0.9, 1.0 + glint * 0.9, 1.0 + glint * 0.9, _sprite.modulate.a)

	var remaining: float = lifetime - _age
	if remaining <= 0.0:
		_despawn()
		return
	if remaining < blink_duration and is_instance_valid(_visual):
		var blink_rate: float = lerpf(14.0, 5.0, remaining / maxf(0.01, blink_duration))
		_visual.visible = fmod(_age * blink_rate, 1.0) < 0.6
	elif is_instance_valid(_visual):
		_visual.visible = true

	if not SquadManager.is_gameplay_active() or _age < pickup_delay:
		return

	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = 0.07
		if _has_live_owner():
			_scan_reserved_owner()
		else:
			reserved_for = null
			_scan_for_collector()

	if is_instance_valid(_magnet_target):
		var to_target: Vector3 = _magnet_target.global_position - global_position
		var vertical: float = absf(to_target.y)
		to_target.y = 0.0
		var dist: float = to_target.length()
		if dist <= pickup_radius and vertical <= 1.6:
			var hc: HealthComponent = SquadManager.get_unit_health(_magnet_target)
			if _is_valid_collector(_magnet_target, hc):
				_collect(_magnet_target, hc)
			return
		if dist <= 0.0001:
			return
		var pull_speed: float
		if _magnet_target == reserved_for:
			pull_speed = reserved_homing_speed * lerpf(0.7, 1.6, clampf(dist / maxf(0.01, reserved_homing_range), 0.0, 1.0))
		else:
			pull_speed = lerpf(5.5, 1.6, clampf(dist / maxf(0.01, magnet_radius), 0.0, 1.0))
		global_position += to_target / dist * minf(dist, pull_speed * delta)
		if _magnet_target == reserved_for:
			# Sahibine kayarken zemini takip et (basamak/yokuşta havada kalmasın).
			_probe_ground(global_position)
			if _has_ground:
				global_position.y = _ground_y
		_update_shadow()


func _has_live_owner() -> bool:
	if reserved_for == null:
		return false
	if not is_instance_valid(reserved_for) or reserved_for.is_queued_for_deletion():
		return false
	var hc: HealthComponent = SquadManager.get_unit_health(reserved_for)
	if not is_instance_valid(hc) or hc.is_dead:
		return false
	# Sahip oyuncu grubundan ayrıldıysa (ör. dönüştürüldüyse) ganimet serbest kalır.
	if reserved_for.has_method("get_faction_id") and int(reserved_for.call("get_faction_id")) != SquadManager.PLAYER_FACTION_ID:
		return false
	return true


## Sahipli ganimet: yalnızca sahibine yönelir; sahibin canı tamsa (elma) yerde bekler.
func _scan_reserved_owner() -> void:
	var hc: HealthComponent = SquadManager.get_unit_health(reserved_for)
	var d: Vector3 = reserved_for.global_position - global_position
	d.y = 0.0
	if d.length() <= reserved_homing_range and _is_valid_collector(reserved_for, hc):
		_magnet_target = reserved_for
	else:
		_magnet_target = null


func _scan_for_collector() -> void:
	var origin: Vector3 = global_position
	var search: float = maxf(pickup_radius, magnet_radius)
	var best: Node3D = null
	var best_dist_sq: float = search * search
	for idx: int in SquadManager.query_spatial(origin, search):
		var node: Node3D = SquadManager.spatial_nodes[idx]
		var hc: HealthComponent = SquadManager.spatial_healths[idx]
		var d: Vector3 = SquadManager.spatial_positions[idx] - origin
		if absf(d.y) > 1.6:
			continue
		d.y = 0.0
		var dsq: float = d.length_squared()
		if dsq > best_dist_sq:
			continue
		if not _is_valid_collector(node, hc):
			continue
		best_dist_sq = dsq
		best = node
	_magnet_target = best


func _is_valid_collector(node: Node3D, hc: HealthComponent) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return false
	if not is_instance_valid(hc) or hc.is_dead:
		return false
	if SquadManager.is_non_combatant_pivot(node):
		return false
	if only_when_needed and pickup_type == PickupType.APPLE and hc.current_hp >= hc.max_hp - 0.001:
		return false
	return true


func _collect(collector: Node3D, hc: HealthComponent) -> void:
	_collected = true
	set_physics_process(false)
	var head_offset := Vector3(0.0, 1.0, 0.0)
	var fly_tw: Tween = create_tween().set_parallel(true)
	fly_tw.tween_method(
		func(t: float) -> void:
			if is_instance_valid(collector):
				global_position = global_position.lerp(collector.global_position + head_offset * t, clampf(t * 1.4, 0.0, 1.0)),
		0.0, 1.0, 0.14
	)
	if is_instance_valid(_visual):
		fly_tw.tween_property(_visual, "scale", Vector3.ONE * 0.2, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	if is_instance_valid(_shadow):
		_shadow.visible = false
	fly_tw.chain().tween_callback(func() -> void:
		if is_instance_valid(collector) and is_instance_valid(hc) and not hc.is_dead:
			_apply_effect(collector, hc)
		queue_free()
	)


func _apply_effect(collector: Node3D, hc: HealthComponent) -> void:
	var parent_node: Node = get_parent()
	var fx_pos: Vector3 = collector.global_position + Vector3(0.0, 1.35, 0.0)
	match pickup_type:
		PickupType.APPLE:
			var healed: float = hc.heal(amount)
			if healed <= 0.0:
				return
			if collector is Player:
				StatsManager.add_stat("apples_collected")
			FloatingText3D.spawn(parent_node, fx_pos, "+%s CAN" % _format_amount(healed), APPLE_COLOR.lerp(Color.WHITE, 0.15))
			CombatEffects.spawn_spawn_puff(parent_node, collector.global_position, Color(0.45, 1.0, 0.45, 1.0))
			_flash_collector(collector, Color(0.55, 1.0, 0.55, 1.0))

	ProceduralSfx.play_at(ProceduralSfx.get_pickup_pop(), collector.global_position, -3.0 if collector is Player else -9.0, 0.06)


func _flash_collector(collector: Node3D, tint: Color) -> void:
	var spr: Sprite3D = collector.get_node_or_null("Sprite3D") as Sprite3D
	if spr == null:
		return
	var tw: Tween = spr.create_tween()
	tw.tween_property(spr, "modulate", tint * 1.35, 0.06)
	tw.tween_property(spr, "modulate", Color.WHITE, 0.22)


func _tick_airborne(delta: float) -> void:
	velocity.y -= 24.0 * delta
	var next_pos: Vector3 = global_position + velocity * delta
	if velocity.y <= 0.0:
		_probe_ground(next_pos)
	if _has_ground and velocity.y <= 0.0 and next_pos.y <= _ground_y:
		next_pos.y = _ground_y
		global_position = next_pos
		var impact: float = absf(velocity.y)
		if impact > 2.0 and _bounces < 2:
			velocity = Vector3(velocity.x * 0.5, impact * 0.32, velocity.z * 0.5)
			_bounces += 1
			_squash(0.6)
		else:
			velocity = Vector3.ZERO
			_airborne = false
			_squash(0.4)
		_update_shadow()
		return
	global_position = next_pos
	_update_shadow()
	if is_instance_valid(_sprite):
		_sprite.rotation.z += delta * 9.0 * signf(velocity.x + 0.001)
	if global_position.y < -60.0:
		queue_free()


func _squash(k: float) -> void:
	if not is_instance_valid(_sprite):
		return
	_sprite.rotation.z = 0.0
	_sprite.scale = Vector3(1.0 + 0.35 * k, 1.0 - 0.3 * k, 1.0)
	var tw: Tween = _sprite.create_tween()
	tw.tween_property(_sprite, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _probe_ground(at: Vector3) -> void:
	var world: World3D = get_world_3d()
	if world == null:
		return
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0.0, 0.6, 0.0), at + Vector3(0.0, -4.0, 0.0), 1)
	var hit: Dictionary = world.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		_has_ground = false
		return
	_has_ground = true
	_ground_y = (hit["position"] as Vector3).y


func _update_shadow() -> void:
	if not is_instance_valid(_shadow):
		return
	if not _has_ground:
		_shadow.visible = false
		return
	_shadow.visible = true
	var h: float = maxf(0.0, global_position.y - _ground_y)
	_shadow.global_position = Vector3(global_position.x, _ground_y + 0.02, global_position.z)
	var r: float = 0.2 * clampf(1.0 - h * 0.35, 0.4, 1.0)
	_shadow.scale = Vector3(r, 1.0, r)


func _despawn() -> void:
	_collected = true
	set_physics_process(false)
	var tw: Tween = create_tween()
	if is_instance_valid(_visual):
		_visual.visible = true
		tw.tween_property(_visual, "scale", Vector3.ZERO, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)


static func _format_amount(v: float) -> String:
	if absf(v - roundf(v)) < 0.01:
		return str(int(roundf(v)))
	return "%.1f" % v


static func _get_default_texture(p_type: PickupType) -> Texture2D:
	if _texture_cache.has(p_type):
		return _texture_cache[p_type] as Texture2D
	var tex: Texture2D = null
	match p_type:
		PickupType.APPLE:
			tex = _build_apple_texture()
	_texture_cache[p_type] = tex
	return tex


## 14x15 piksel elma: iki loblu gövde, parlama, sap, yaprak ve koyu dış çizgi.
static func _build_apple_texture() -> ImageTexture:
	var w: int = 14
	var h: int = 15
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var red := Color(0.86, 0.15, 0.17)
	var red_dark := Color(0.58, 0.07, 0.13)
	var red_light := Color(0.98, 0.36, 0.30)
	var shine := Color(1.0, 0.86, 0.80)
	for y: int in range(h):
		for x: int in range(w):
			var fx: float = float(x) + 0.5
			var fy: float = float(y) + 0.5
			var in_l: bool = Vector2(fx - 5.0, fy - 9.0).length() <= 4.6
			var in_r: bool = Vector2(fx - 9.0, fy - 9.0).length() <= 4.6
			var in_mid: bool = fx >= 4.5 and fx <= 9.5 and fy >= 5.5 and fy <= 13.6
			if not (in_l or in_r or in_mid):
				continue
			if fy < 5.6 and absf(fx - 7.0) < 1.2:
				continue  # üstteki çukur
			var col: Color = red
			if fx > 9.6 or fy > 12.0:
				col = red_dark
			elif fx < 5.5 and fy < 9.5:
				col = red_light
			img.set_pixel(x, y, col)
	img.set_pixel(4, 7, shine)
	img.set_pixel(4, 8, shine)
	img.set_pixel(5, 6, shine)
	# Sap
	var stem := Color(0.38, 0.22, 0.10)
	img.set_pixel(7, 3, stem)
	img.set_pixel(7, 4, stem)
	img.set_pixel(6, 2, stem)
	# Yaprak
	var leaf := Color(0.40, 0.76, 0.26)
	var leaf_dark := Color(0.22, 0.50, 0.16)
	img.set_pixel(8, 2, leaf)
	img.set_pixel(9, 2, leaf)
	img.set_pixel(9, 1, leaf)
	img.set_pixel(10, 1, leaf_dark)
	img.set_pixel(8, 3, leaf_dark)
	# Dış çizgi kenara taşabilsin diye 1 px boşluk ekle
	var padded := Image.create(w + 2, h + 2, false, Image.FORMAT_RGBA8)
	padded.fill(Color(0, 0, 0, 0))
	padded.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(1, 1))
	_apply_outline(padded, Color(0.13, 0.04, 0.06, 1.0))
	return ImageTexture.create_from_image(padded)


static func _apply_outline(img: Image, outline: Color) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var src: Image = img.duplicate() as Image
	for y: int in range(h):
		for x: int in range(w):
			if src.get_pixel(x, y).a > 0.1:
				continue
			var near: bool = false
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and src.get_pixel(nx, ny).a > 0.1:
					near = true
					break
			if near:
				img.set_pixel(x, y, outline)
