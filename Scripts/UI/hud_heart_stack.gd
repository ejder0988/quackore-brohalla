@tool
class_name HudHeartStack
extends Control

## Oyuncunun kafasındaki can (HealthBar3D) gibi kalp istifi: her kalp bir öncekinin üstüne biner,
## en üstteki şapkalı kalp, en alttaki en önde. Yarım kalan üst kalp soluk/pembe görünür.
## Kontrolün alt kenarı taban çizgisidir; yatayda ortalanır. Editörde current_hp / max_hp ile önizlenebilir.

@export var current_hp: float = 3.5:
	set(v):
		current_hp = v
		queue_redraw()
@export var max_hp: float = 4.0:
	set(v):
		max_hp = v
		queue_redraw()
@export_range(1.0, 8.0, 0.25) var pixel_scale: float = 3.0:
	set(v):
		pixel_scale = v
		queue_redraw()
## Kalpler arası dikey adım (sanat pikseli). Kafadaki can barıyla (HealthBar3D.heart_step_px) aynı olmalı.
@export_range(1.0, 16.0, 0.5) var heart_step: float = 3.0:
	set(v):
		heart_step = v
		queue_redraw()
## 0 = sınırsız: kalp sayısı ne olursa olsun adım sabit kalır, istif yukarı doğru uzar.
## 0'dan büyükse istif bu yüksekliği (sanat pikseli) geçmesin diye adım sıkıştırılır.
@export_range(0.0, 400.0, 1.0) var max_stack_height: float = 0.0:
	set(v):
		max_stack_height = v
		queue_redraw()
@export_range(1, 300) var max_hearts: int = 200
@export var heart_texture: Texture2D = preload("res://Resources/Icons/icon_heart.tres"):
	set(v):
		heart_texture = v
		queue_redraw()
@export var top_heart_texture: Texture2D = preload("res://Resources/Icons/icon_max_heart.tres"):
	set(v):
		top_heart_texture = v
		queue_redraw()


func set_health(p_current: float, p_max: float) -> void:
	if is_equal_approx(p_current, current_hp) and is_equal_approx(p_max, max_hp):
		return
	current_hp = p_current
	max_hp = p_max


func _draw() -> void:
	var safe_max: float = maxf(0.1, max_hp)
	var hp: float = clampf(current_hp, 0.0, safe_max)
	if hp <= 0.0001 or heart_texture == null:
		return
	var count: int = clampi(int(ceil(hp - 0.0001)), 1, max_hearts)
	var top_frac: float = clampf(hp - float(count - 1), 0.0, 1.0)
	var step: float = heart_step
	if count > 1 and max_stack_height > 0.0:
		step = minf(heart_step, max_stack_height / float(count - 1))
	var cx: float = size.x * 0.5 / pixel_scale
	var base_y: float = size.y / pixel_scale
	var top_tex: Texture2D = top_heart_texture if top_heart_texture != null else heart_texture
	# Yukarıdan aşağı çiz: en alttaki kalp en son çizilir -> en önde.
	for i: int in range(count - 1, -1, -1):
		var is_top: bool = i == count - 1
		var y: float = base_y - 12.0 - float(i) * step
		var mod: Color = Color.WHITE
		if is_top and top_frac < 0.99:
			var tint: float = 0.62 + 0.38 * top_frac
			mod = Color(1.0, tint, tint, 0.65 + 0.35 * top_frac)
		draw_texture_rect(top_tex if is_top else heart_texture, Rect2(Vector2(cx - 8.0, y) * pixel_scale, Vector2(16.0, 16.0) * pixel_scale), false, mod)
