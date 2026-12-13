@tool
class_name HudRegenColumn
extends Control

## Regeneration göstergesi: seviye arttıkça yeşil sarmaşık alttan yukarı uzar, kalp en üstte kalır.
## Kontrolün alt kenarı taban çizgisidir; yatayda ortalanır. Editörde "level" ile önizlenebilir.

@export_range(0, 30) var level: int = 3:
	set(v):
		level = maxi(0, v)
		queue_redraw()
## Sanat pikselinin ekran pikseli karşılığı.
@export_range(1.0, 8.0, 0.25) var pixel_scale: float = 3.0:
	set(v):
		pixel_scale = v
		queue_redraw()
## Her seviyenin yüksekliği (sanat pikseli).
@export_range(1.0, 16.0, 0.5) var segment_height: float = 5.0:
	set(v):
		segment_height = v
		queue_redraw()
@export var heart_texture: Texture2D = preload("res://Resources/Icons/icon_heal.tres"):
	set(v):
		heart_texture = v
		queue_redraw()
@export var stem_color: Color = Color(0.11, 0.42, 0.06, 1.0)
@export var leaf_color: Color = Color(0.40, 1.0, 0.0, 1.0)
@export var leaf_outline_color: Color = Color(0.0, 0.0, 0.0, 1.0)
## Seviye 0 iken kalbin rengi (soluk).
@export var empty_heart_modulate: Color = Color(0.55, 0.55, 0.6, 0.85)


func _px(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(Vector2(x, y) * pixel_scale, Vector2(w, h) * pixel_scale), c)


func _draw() -> void:
	var cx: float = size.x * 0.5 / pixel_scale
	var base_y: float = size.y / pixel_scale
	for i: int in range(level):
		var sy: float = base_y - float(i + 1) * segment_height
		_px(cx - 1.0, sy, 2.0, segment_height, stem_color)
		var lx: float = cx - 4.0 if (i % 2) == 0 else cx + 1.0
		_px(lx - 0.5, sy + 0.5, 4.0, 3.0, leaf_outline_color)
		_px(lx, sy + 1.0, 3.0, 2.0, leaf_color)
	if heart_texture != null:
		var top: float = base_y - float(level) * segment_height
		var mod: Color = Color.WHITE if level > 0 else empty_heart_modulate
		draw_texture_rect(heart_texture, Rect2(Vector2(cx - 8.0, top - 12.0) * pixel_scale, Vector2(16.0, 16.0) * pixel_scale), false, mod)
