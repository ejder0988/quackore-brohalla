class_name HealthBar3D
extends Node3D

const DEFAULT_HEART_TEXTURE: Texture2D = preload("res://Resources/Icons/icon_heart.tres")
const DEFAULT_MAX_HEART_TEXTURE: Texture2D = preload("res://Resources/Icons/icon_max_heart.tres")

@export var heart_texture: Texture2D = DEFAULT_HEART_TEXTURE
@export var max_heart_texture: Texture2D = DEFAULT_MAX_HEART_TEXTURE
@export_range(0.005, 0.1, 0.001) var heart_pixel_size: float = 0.024
## Kalpler arası dikey adım (kalp sanat pikseli cinsinden). heart_pixel_size değişse de istif aynı görünür.
## 3 = example.png'deki gibi sıkı istif; alttaki kalp en önde, üsttekiler arkada kalır.
@export_range(1.0, 16.0, 0.5) var heart_step_px: float = 3.0
## En üstteki max kalp (şapkalı) için ek Y offset'i (0 = diğer kalplerle aynı sıkılıkta).
@export_range(-0.2, 0.4, 0.01) var max_heart_extra_y: float = 0.0
## Kafaya en yakın kalbin (index 0) render önceliği; yukarı çıktıkça azalır (en üstteki en arkada kalır).
@export_range(1, 120) var base_render_priority: int = 40
## True ise üstündeki Sprite3D'nin (flip_h dahil) kafa yatay merkezini otomatik bulup kalpleri tam ortalar.
@export var auto_center_to_parent_sprite: bool = true
## Otomatik ortalamaya ek ince yatay kaydırma (karakter döndüğünde flip_h ile otomatik yön değiştirir).
@export_range(-0.5, 0.5, 0.005) var facing_x_offset_adjust: float = 0.0
@export_range(1, 300) var max_visible_hearts: int = 200
@export var hide_when_full: bool = false

@export_group("Gecikmeli Kalp İzi (Chip)")
## Kaybedilen kalpler anında silinmez: kısa parlayıp soluk iz olarak kalır, sonra küçülerek söner.
@export var chip_trail_enabled: bool = true
## İlk anlık parlama süresi (gerçek zaman).
@export_range(0.0, 0.2, 0.005, "suffix:sn") var chip_flash_duration: float = 0.05
## Parlama dahil izin bekleme süresi (gerçek zaman).
@export_range(0.05, 0.8, 0.01, "suffix:sn") var chip_hold_duration: float = 0.25
## Bekleme sonrası sönme/küçülme süresi.
@export_range(0.03, 0.5, 0.01, "suffix:sn") var chip_fade_duration: float = 0.14
@export var chip_flash_color: Color = Color(2.4, 2.2, 2.2, 1.0)
@export var chip_ghost_color: Color = Color(0.42, 0.36, 0.40, 0.9)
@export_group("")

static var _sprite_center_cache: Dictionary = {}

var _chip_from: int = -1
var _chip_to: int = -1
var _chip_start_usec: int = 0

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
		_clear_chip()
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
	var prev_count: int = _last_heart_count
	_last_heart_count = heart_count
	_last_top_frac = top_frac

	if chip_trail_enabled and prev_count > heart_count:
		# Yeni kayıp: izi mevcut aktif izle birleştir ve bekleme süresini yeniden başlat.
		_chip_to = maxi(prev_count, _chip_to) if _chip_from >= 0 else prev_count
		_chip_from = heart_count
		_chip_to = mini(_chip_to, _heart_sprites.size())
		_chip_start_usec = Time.get_ticks_usec()
		set_process(_chip_to > _chip_from)
	elif _chip_from >= 0 and heart_count > _chip_from:
		# Can geri geldiyse dolan kalpler izden çıkar.
		_chip_from = heart_count
		if _chip_from >= _chip_to:
			_clear_chip()

	_ensure_heart_pool(heart_count)

	var normal_tex: Texture2D = heart_texture if heart_texture != null else DEFAULT_HEART_TEXTURE
	var top_tex: Texture2D = max_heart_texture if max_heart_texture != null else normal_tex

	var step_y: float = maxf(0.001, heart_step_px * heart_pixel_size)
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
			spr.scale = Vector3.ONE
			if is_top and top_frac < 0.99:
				var tint: float = 0.62 + 0.38 * top_frac
				spr.modulate = Color(1.0, tint, tint, 0.65 + 0.35 * top_frac)
			else:
				spr.modulate = Color.WHITE
		elif _is_chip_index(i):
			spr.visible = true
		else:
			spr.visible = false
	if _chip_from >= 0:
		_update_chip_visuals()
	_sync_horizontal_alignment()


func _process(_delta: float) -> void:
	if _chip_from < 0:
		set_process(false)
		return
	_update_chip_visuals()


func _is_chip_index(i: int) -> bool:
	return _chip_from >= 0 and i >= _chip_from and i < _chip_to


## İz kalplerinin rengini/ölçeğini gerçek zamana göre günceller; süre bitince gizleyip temizler.
func _update_chip_visuals() -> void:
	var elapsed: float = float(Time.get_ticks_usec() - _chip_start_usec) / 1000000.0
	var hold: float = maxf(chip_flash_duration, chip_hold_duration)
	var fade: float = maxf(0.01, chip_fade_duration)
	if elapsed >= hold + fade:
		_clear_chip()
		return
	var col: Color = chip_flash_color if elapsed < chip_flash_duration else chip_ghost_color
	var s: float = 1.0
	if elapsed >= hold:
		var f: float = clampf((elapsed - hold) / fade, 0.0, 1.0)
		col.a *= 1.0 - f
		s = lerpf(1.0, 0.55, f)
	for i: int in range(maxi(0, _chip_from), mini(_chip_to, _heart_sprites.size())):
		var spr: Sprite3D = _heart_sprites[i]
		if is_instance_valid(spr):
			spr.modulate = col
			spr.scale = Vector3(s, s, s)


func _clear_chip() -> void:
	if _chip_from >= 0:
		for i: int in range(maxi(0, _chip_from), mini(_chip_to, _heart_sprites.size())):
			var spr: Sprite3D = _heart_sprites[i]
			if is_instance_valid(spr):
				spr.scale = Vector3.ONE
				if i >= _last_heart_count:
					spr.visible = false
	_chip_from = -1
	_chip_to = -1
	set_process(false)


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
