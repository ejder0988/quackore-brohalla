class_name SpriteAnimationClip
extends Resource

## Tek satırlık (1 x N) sprite sheet'ten kare kare oynatılan animasyon klibi.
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


func get_frame_count() -> int:
	if frame_count > 0:
		return frame_count
	if sheet == null:
		return 1
	var w: int = sheet.get_width()
	var h: int = sheet.get_height()
	if h <= 0 or w < h:
		return 1
	return maxi(1, w / h)


func get_duration() -> float:
	return float(get_frame_count()) / maxf(1.0, fps)


func is_valid_clip() -> bool:
	return sheet != null
