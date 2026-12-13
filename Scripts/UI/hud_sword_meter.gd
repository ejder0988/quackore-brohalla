@tool
class_name HudSwordMeter
extends Control

## Hasar göstergesi: Sprites/sword.png sap / orta / uç olarak kesilmiştir (Resources/Icons/sword_*.tres).
## Hasar her "damage_per_segment" kadar arttığında araya bir orta parça eklenir ve sap yukarı doğru çıkar.
## Uç kontrolün alt kenarında sabittir; yatayda ortalanır. Editörde "damage" ile önizlenebilir.

@export var damage: float = 1.0:
	set(v):
		damage = v
		queue_redraw()
## Sanat pikselinin ekran pikseli karşılığı.
@export_range(1.0, 8.0, 0.25) var pixel_scale: float = 3.0:
	set(v):
		pixel_scale = v
		queue_redraw()

@export_group("Parçalar")
@export var hilt_texture: Texture2D = preload("res://Resources/Icons/sword_hilt.tres"):
	set(v):
		hilt_texture = v
		queue_redraw()
@export var middle_texture: Texture2D = preload("res://Resources/Icons/sword_middle.tres"):
	set(v):
		middle_texture = v
		queue_redraw()
@export var tip_texture: Texture2D = preload("res://Resources/Icons/sword_tip.tres"):
	set(v):
		tip_texture = v
		queue_redraw()

@export_group("Uzama")
## Her orta parça için gereken hasar miktarı.
@export_range(0.01, 5.0, 0.01) var damage_per_segment: float = 0.1:
	set(v):
		damage_per_segment = v
		queue_redraw()
## Bir orta parçanın yüksekliği (sanat pikseli).
@export_range(1.0, 16.0, 1.0) var segment_height: float = 3.0:
	set(v):
		segment_height = v
		queue_redraw()
## Hasar ne olursa olsun her zaman çizilen orta parça sayısı.
@export_range(0, 50) var min_segments: int = 2:
	set(v):
		min_segments = v
		queue_redraw()
## 0 = sınırsız.
@export_range(0, 400) var max_segments: int = 0:
	set(v):
		max_segments = v
		queue_redraw()


func set_damage(v: float) -> void:
	if not is_equal_approx(v, damage):
		damage = v


func get_segment_count() -> int:
	var n: int = min_segments + int(floor(maxf(0.0, damage) / maxf(0.001, damage_per_segment) + 0.001))
	if max_segments > 0:
		n = mini(n, max_segments)
	return maxi(0, n)


func _draw_part(tex: Texture2D, cx: float, top: float, h: float) -> void:
	var w: float = float(tex.get_width())
	draw_texture_rect(tex, Rect2(Vector2(cx - w * 0.5, top) * pixel_scale, Vector2(w, h) * pixel_scale), false)


func _draw() -> void:
	var cx: float = size.x * 0.5 / pixel_scale
	var y: float = size.y / pixel_scale
	if tip_texture != null:
		y -= float(tip_texture.get_height())
		_draw_part(tip_texture, cx, y, float(tip_texture.get_height()))
	if middle_texture != null:
		var blade_h: float = float(get_segment_count()) * segment_height
		y -= blade_h
		if blade_h > 0.0:
			_draw_part(middle_texture, cx, y, blade_h)
	if hilt_texture != null:
		y -= float(hilt_texture.get_height())
		_draw_part(hilt_texture, cx, y, float(hilt_texture.get_height()))
