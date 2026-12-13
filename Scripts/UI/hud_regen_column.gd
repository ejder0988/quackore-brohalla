@tool
class_name HudRegenColumn
extends Control

## Regeneration göstergesi: her seviye için alta bir yeşil nokta (regenration-heart-point) eklenir,
## noktalar zincir gibi yukarı doğru uzar ve regen kalbi zincirin en üstünde durur.
## Kontrolün alt kenarı taban çizgisidir; zincir yatayda ortalanır. Editörde "level" ile önizlenebilir.

@export_range(0, 60) var level: int = 3:
	set(v):
		level = maxi(0, v)
		queue_redraw()
## Sanat pikselinin ekran pikseli karşılığı.
@export_range(1.0, 8.0, 0.25) var pixel_scale: float = 3.0:
	set(v):
		pixel_scale = v
		queue_redraw()
@export var heart_texture: Texture2D = preload("res://Sprites/regenration-heart.png"):
	set(v):
		heart_texture = v
		queue_redraw()
@export var point_texture: Texture2D = preload("res://Sprites/regenration-heart-point.png"):
	set(v):
		point_texture = v
		queue_redraw()
## Noktalar arası dikey adım (sanat pikseli). 4 = uçlar üst üste biner (example.png'deki gibi).
@export_range(1.0, 16.0, 0.5) var point_step: float = 4.0:
	set(v):
		point_step = v
		queue_redraw()
## Nokta dokusunda zincirin geçtiği piksel (üst uç). Zincir bu sütundan ortalanır.
@export var point_anchor: Vector2 = Vector2(2.0, 0.0):
	set(v):
		point_anchor = v
		queue_redraw()
## Kalp dokusunda zincire bağlanan sap pikseli (en üstteki noktanın üst ucuna oturur).
@export var heart_anchor: Vector2 = Vector2(7.0, 8.0):
	set(v):
		heart_anchor = v
		queue_redraw()
## Seviye 0 iken kalbin rengi (soluk).
@export var empty_heart_modulate: Color = Color(0.55, 0.55, 0.6, 0.85):
	set(v):
		empty_heart_modulate = v
		queue_redraw()


func _draw_tex(tex: Texture2D, pos: Vector2, mod: Color = Color.WHITE) -> void:
	draw_texture_rect(tex, Rect2(pos * pixel_scale, tex.get_size() * pixel_scale), false, mod)


func _draw() -> void:
	var cx: float = floorf(size.x * 0.5 / pixel_scale)
	var base_y: float = size.y / pixel_scale
	# Zincirin şu anki üst ucu (kalbin sapı buraya oturur).
	var chain_top: float = base_y
	if point_texture != null and level > 0:
		var ph: float = float(point_texture.get_height())
		# Alttan yukarı çiz: üstteki nokta alttakinin üstüne biner.
		for i: int in range(level):
			var y: float = base_y - ph - float(i) * point_step
			_draw_tex(point_texture, Vector2(cx - point_anchor.x, y - point_anchor.y))
			chain_top = y
	if heart_texture != null:
		var mod: Color = Color.WHITE if level > 0 else empty_heart_modulate
		var hy: float = chain_top - heart_anchor.y if level > 0 else base_y - float(heart_texture.get_height())
		_draw_tex(heart_texture, Vector2(cx - heart_anchor.x, hy), mod)
