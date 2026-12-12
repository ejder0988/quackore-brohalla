class_name SpriteAnimationClip
extends Resource

## Tek satırlık (1 x N) sprite sheet'ten veya büyük bir sheet içindeki alt bölgeden
## (use_region = true) kare kare oynatılan animasyon klibi.
## Tüm sprite'lar tek kare olmak zorunda değil: bir poz için klip atanmışsa
## BodyVisualComponent o pozu animasyon olarak oynatır, atanmamışsa eski tek
## kare (statik) davranış korunur.

@export var sheet: Texture2D = null
## 0 = kareleri otomatik algıla (kare çerçeveler varsayılır: genişlik / yükseklik).
@export_range(0, 64) var frame_count: int = 0
@export_range(1.0, 60.0, 0.5) var fps: float = 18.0
@export var loop: bool = false
## Döngüsüz kliplerde animasyon bitince son karede kal (false ise ilk kareye döner).
@export var hold_last_frame: bool = true

@export_group("Alt Bölge (Atlas / Çok Satırlı Sheet)")
## True ise sheet içinden region_origin noktasından başlayarak yatayda frame_size adımlarıyla kare okur.
@export var use_region: bool = false
@export var region_origin: Vector2i = Vector2i.ZERO
@export var frame_size: Vector2i = Vector2i(48, 48)


func get_frame_count() -> int:
	if frame_count > 0:
		return frame_count
	if sheet == null:
		return 1
	if use_region:
		return 1
	var w: int = sheet.get_width()
	var h: int = sheet.get_height()
	if h <= 0 or w < h:
		return 1
	return maxi(1, w / h)


func get_frame_region(frame_index: int) -> Rect2:
	var fw: int = maxi(1, frame_size.x)
	var fh: int = maxi(1, frame_size.y)
	var idx: int = clampi(frame_index, 0, maxi(0, get_frame_count() - 1))
	return Rect2(float(region_origin.x + idx * fw), float(region_origin.y), float(fw), float(fh))


func get_duration() -> float:
	return float(get_frame_count()) / maxf(1.0, fps)


func is_valid_clip() -> bool:
	return sheet != null


static func create_region_clip(
	p_sheet: Texture2D,
	p_origin: Vector2i,
	p_frame_size: Vector2i,
	p_frame_count: int,
	p_fps: float = 14.0,
	p_loop: bool = false,
	p_hold_last_frame: bool = true
) -> SpriteAnimationClip:
	var clip := SpriteAnimationClip.new()
	clip.sheet = p_sheet
	clip.use_region = true
	clip.region_origin = p_origin
	clip.frame_size = p_frame_size
	clip.frame_count = maxi(1, p_frame_count)
	clip.fps = p_fps
	clip.loop = p_loop
	clip.hold_last_frame = p_hold_last_frame
	return clip
