class_name HealthBar3D
extends Node3D

const DEFAULT_HEART_TEXTURE: Texture2D = preload("res://Resources/Icons/icon_heart.tres")
const DEFAULT_MAX_HEART_TEXTURE: Texture2D = preload("res://Resources/Icons/icon_max_heart.tres")

@export var heart_texture: Texture2D = DEFAULT_HEART_TEXTURE
@export var max_heart_texture: Texture2D = DEFAULT_MAX_HEART_TEXTURE
@export_range(0.005, 0.1, 0.001) var heart_pixel_size: float = 0.024
## Kalpler arası Y offset'i: 0 = uç uca, negatif (-) değerler kalpleri iç içe geçirir.
@export_range(-0.35, 0.5, 0.01) var heart_y_offset: float = -0.24
## En üstteki max kalp (şapkalı) için ek Y offset'i (0 = diğer kalplerle aynı sıkılıkta).
@export_range(-0.2, 0.4, 0.01) var max_heart_extra_y: float = 0.0
## Kafaya en yakın kalbin (index 0) render önceliği; yukarı çıktıkça azalır (en üstteki en arkada kalır).
@export_range(1, 120) var base_render_priority: int = 40
## True ise üstündeki Sprite3D'nin (flip_h dahil) kafa yatay merkezini otomatik bulup kalpleri tam ortalar.
@export var auto_center_to_parent_sprite: bool = true
## Otomatik ortalamaya ek ince yatay kaydırma (karakter döndüğünde flip_h ile otomatik yön değiştirir).
@export_range(-0.5, 0.5, 0.005) var facing_x_offset_adjust: float = 0.0
@export_range(1, 50) var max_visible_hearts: int = 24
@export var hide_when_full: bool = false

static var _sprite_center_cache: Dictionary = {}

var _heart_sprites: Array[Sprite3D] = []
var _parent_sprite: Sprite3D = null
var _last_heart_count: int = -1
var _last_top_frac: float = -1.0
var _last_applied_offset_x_px: float = INF


func _ready() -> void:
	if heart_texture == null:
		heart_texture = DEFAULT_HEART_TEXTURE
	if max_heart_texture == null:
		max_heart_texture = DEFAULT_MAX_HEART_TEXTURE
	_parent_sprite = get_parent() as Sprite3D
	if _parent_sprite != null:
		if not _parent_sprite.frame_changed.is_connected(_on_parent_sprite_changed):
			_parent_sprite.frame_changed.connect(_on_parent_sprite_changed)
		if not _parent_sprite.texture_changed.is_connected(_on_parent_sprite_changed):
			_parent_sprite.texture_changed.connect(_on_parent_sprite_changed)
	set_process(false)


func notify_flip_changed() -> void:
	if not visible or _heart_sprites.is_empty():
		return
	_sync_horizontal_alignment()


func _on_parent_sprite_changed() -> void:
	if not visible or _heart_sprites.is_empty():
		return
	_sync_horizontal_alignment()


## Eski HealthBar3D API'siyle uyumluluk için bırakıldı; kalpler kendi orijinal sprite renklerini korur.
func set_bar_color(_color: Color) -> void:
	pass


func update_health(current_hp: float, max_hp: float) -> void:
	var safe_max: float = maxf(0.1, max_hp)
	var clamped_hp: float = clampf(current_hp, 0.0, safe_max)

	if clamped_hp <= 0.0001 or (hide_when_full and clamped_hp >= safe_max - 0.001):
		visible = false
		_hide_all_hearts()
		_last_heart_count = 0
		_last_top_frac = 0.0
		return

	visible = true
	var heart_count: int = clampi(int(ceil(clamped_hp - 0.0001)), 1, max_visible_hearts)
	var top_frac: float = clampf(clamped_hp - float(heart_count - 1), 0.0, 1.0)
	if heart_count >= max_visible_hearts and clamped_hp > float(max_visible_hearts):
		top_frac = 1.0

	if heart_count == _last_heart_count and absf(top_frac - _last_top_frac) < 0.02:
		return
	_last_heart_count = heart_count
	_last_top_frac = top_frac

	_ensure_heart_pool(heart_count)

	var normal_tex: Texture2D = heart_texture if heart_texture != null else DEFAULT_HEART_TEXTURE
	var top_tex: Texture2D = max_heart_texture if max_heart_texture != null else normal_tex

	var heart_height: float = 16.0 * heart_pixel_size
	var step_y: float = maxf(0.02, heart_height + heart_y_offset)
	_last_applied_offset_x_px = INF
	for i: int in range(_heart_sprites.size()):
		var spr: Sprite3D = _heart_sprites[i]
		if not is_instance_valid(spr):
			continue
		if i < heart_count:
			var is_top: bool = (i == heart_count - 1)
			var y_pos: float = float(i) * step_y + (max_heart_extra_y if is_top and heart_count > 1 else 0.0)
			spr.visible = true
			spr.position = Vector3(0.0, y_pos, 0.0)
			spr.pixel_size = heart_pixel_size
			# En alttaki kalp (i = 0) z-index / render önceliğinde kesinlikle en üstte (önde), yukarı çıktıkça arkada.
			spr.render_priority = clampi(base_render_priority - i, -128, 127)
			spr.sorting_offset = float(max_visible_hearts - i) * 0.5
			spr.texture = top_tex if is_top else normal_tex
			if is_top and top_frac < 0.99:
				var tint: float = 0.62 + 0.38 * top_frac
				spr.modulate = Color(1.0, tint, tint, 0.65 + 0.35 * top_frac)
			else:
				spr.modulate = Color.WHITE
		else:
			spr.visible = false
	_sync_horizontal_alignment()


func _sync_horizontal_alignment() -> void:
	var offset_x_px: float = 0.0
	var parent_sprite: Sprite3D = _parent_sprite if is_instance_valid(_parent_sprite) else (get_parent() as Sprite3D)
	if parent_sprite != null:
		_parent_sprite = parent_sprite
		var flip_sign: float = -1.0 if parent_sprite.flip_h else 1.0
		var world_x: float = facing_x_offset_adjust * flip_sign
		if auto_center_to_parent_sprite:
			var head_offset_src_px: float = _get_parent_sprite_head_offset_px(parent_sprite)
			world_x += (head_offset_src_px * parent_sprite.pixel_size) * flip_sign
		offset_x_px = world_x / maxf(0.001, heart_pixel_size)

	if absf(offset_x_px - _last_applied_offset_x_px) < 0.05:
		return
	_last_applied_offset_x_px = offset_x_px
	for spr: Sprite3D in _heart_sprites:
		if is_instance_valid(spr):
			spr.offset = Vector2(offset_x_px, 0.0)


func _get_parent_sprite_head_offset_px(parent_sprite: Sprite3D) -> float:
	var tex: Texture2D = parent_sprite.texture
	if tex == null:
		return 0.0

	var rect: Rect2i
	if parent_sprite.region_enabled and parent_sprite.region_rect.size.x > 0.0 and parent_sprite.region_rect.size.y > 0.0:
		rect = Rect2i(
			int(round(parent_sprite.region_rect.position.x)),
			int(round(parent_sprite.region_rect.position.y)),
			int(round(parent_sprite.region_rect.size.x)),
			int(round(parent_sprite.region_rect.size.y))
		)
	else:
		var tw: int = tex.get_width()
		var th: int = tex.get_height()
		var hf: int = maxi(1, parent_sprite.hframes)
		var vf: int = maxi(1, parent_sprite.vframes)
		var fw: int = maxi(1, tw / hf)
		var fh: int = maxi(1, th / vf)
		var fx: int = parent_sprite.frame % hf
		var fy: int = parent_sprite.frame / hf
		rect = Rect2i(fx * fw, fy * fh, fw, fh)

	var cache_key: String = "%d_%d_%d_%d_%d" % [tex.get_instance_id(), rect.position.x, rect.position.y, rect.size.x, rect.size.y]
	if _sprite_center_cache.has(cache_key):
		return float(_sprite_center_cache[cache_key])

	var img: Image = tex.get_image()
	if img == null:
		_sprite_center_cache[cache_key] = 0.0
		return 0.0
	if img.is_compressed():
		if img.decompress() != OK:
			_sprite_center_cache[cache_key] = 0.0
			return 0.0

	var x0: int = clampi(rect.position.x, 0, img.get_width())
	var y0: int = clampi(rect.position.y, 0, img.get_height())
	var x1: int = clampi(rect.position.x + rect.size.x, x0, img.get_width())
	var y1: int = clampi(rect.position.y + rect.size.y, y0, img.get_height())

	# Önce karakterin en üst (kafa) piksellerinin yatay merkezini bul.
	var top_y: int = -1
	for y: int in range(y0, y1):
		for x: int in range(x0, x1):
			if img.get_pixel(x, y).a > 0.1:
				top_y = y
				break
		if top_y != -1:
			break

	if top_y == -1:
		_sprite_center_cache[cache_key] = 0.0
		return 0.0

	var head_y_end: int = mini(y1, top_y + maxi(4, int(round(float(y1 - top_y) * 0.28))))
	var min_x: int = x1
	var max_x: int = x0
	for y: int in range(top_y, head_y_end):
		for x: int in range(x0, x1):
			if img.get_pixel(x, y).a > 0.1:
				if x < min_x:
					min_x = x
				if x > max_x:
					max_x = x

	if min_x > max_x:
		_sprite_center_cache[cache_key] = 0.0
		return 0.0

	var head_center_x: float = (float(min_x) + float(max_x) + 1.0) * 0.5
	var frame_center_x: float = float(x0) + float(rect.size.x) * 0.5
	var offset_px: float = head_center_x - frame_center_x
	_sprite_center_cache[cache_key] = offset_px
	return offset_px


func _ensure_heart_pool(required_count: int) -> void:
	while _heart_sprites.size() < required_count:
		var idx: int = _heart_sprites.size()
		var spr := Sprite3D.new()
		spr.name = "Heart_%d" % idx
		spr.layers = 2
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spr.pixel_size = heart_pixel_size
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		spr.shaded = false
		spr.no_depth_test = true
		spr.render_priority = clampi(base_render_priority - idx, -128, 127)
		spr.visible = false
		add_child(spr)
		_heart_sprites.append(spr)


func _hide_all_hearts() -> void:
	for spr: Sprite3D in _heart_sprites:
		if is_instance_valid(spr):
			spr.visible = false
