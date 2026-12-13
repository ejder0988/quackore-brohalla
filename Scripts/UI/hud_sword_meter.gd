@tool
class_name HudSwordMeter
extends Control

## Hasar göstergesi: piksel kılıç, hasar arttıkça yukarı doğru uzar (uç alt kenarda sabit).
## Kontrolün alt kenarı taban çizgisidir; yatayda ortalanır. Editörde "damage" ile önizlenebilir.

@export var damage: float = 1.0:
	set(v):
		damage = v
		queue_redraw()
@export_range(1.0, 8.0, 0.25) var pixel_scale: float = 3.0:
	set(v):
		pixel_scale = v
		queue_redraw()
## 1 hasar puanı başına bıçak uzunluğu (sanat pikseli).
@export var px_per_damage: float = 22.0:
	set(v):
		px_per_damage = v
		queue_redraw()
@export var min_length: float = 12.0:
	set(v):
		min_length = v
		queue_redraw()
@export var max_length: float = 56.0:
	set(v):
		max_length = v
		queue_redraw()
@export_range(3.0, 12.0, 1.0) var blade_width: float = 5.0:
	set(v):
		blade_width = v
		queue_redraw()
@export var blade_color: Color = Color(0.80, 0.80, 0.82, 1.0)
@export var blade_highlight: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var blade_shade: Color = Color(0.58, 0.58, 0.62, 1.0)
@export var guard_color: Color = Color(0.42, 0.23, 0.07, 1.0)
@export var grip_color: Color = Color(0.29, 0.16, 0.04, 1.0)
@export var outline_color: Color = Color(0.0, 0.0, 0.0, 1.0)


func set_damage(v: float) -> void:
	if not is_equal_approx(v, damage):
		damage = v


func _px(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(Vector2(x, y) * pixel_scale, Vector2(w, h) * pixel_scale), c)


func _draw() -> void:
	var cx: float = size.x * 0.5 / pixel_scale
	var tip_y: float = size.y / pixel_scale
	var length: float = clampf(min_length + damage * px_per_damage, min_length, max_length)
	var top: float = tip_y - length
	var bw: float = blade_width
	var bx: float = cx - bw * 0.5
	# Bıçak
	_px(bx - 1.0, top, bw + 2.0, length - 2.0, outline_color)
	_px(bx, top, bw, length - 3.0, blade_color)
	_px(bx, top, 1.0, length - 3.0, blade_highlight)
	_px(bx + bw - 1.0, top, 1.0, length - 3.0, blade_shade)
	# Uç
	_px(bx, tip_y - 3.0, bw, 1.0, outline_color)
	_px(bx + 1.0, tip_y - 3.0, bw - 2.0, 1.0, blade_color)
	_px(bx + 1.0, tip_y - 2.0, bw - 2.0, 1.0, outline_color)
	_px(cx - 0.5, tip_y - 2.0, 1.0, 1.0, blade_highlight)
	_px(cx - 0.5, tip_y - 1.0, 1.0, 1.0, outline_color)
	# Balçak, kabza, topuz
	_px(cx - 6.0, top - 4.0, 12.0, 4.0, outline_color)
	_px(cx - 5.0, top - 3.0, 10.0, 2.0, guard_color)
	_px(cx - 2.0, top - 10.0, 4.0, 6.0, outline_color)
	_px(cx - 1.0, top - 9.0, 2.0, 5.0, grip_color)
	_px(cx - 3.0, top - 12.0, 6.0, 3.0, outline_color)
	_px(cx - 2.0, top - 11.0, 4.0, 1.0, guard_color)
