class_name MenuUnitSprite
extends Sprite2D

## Ana menü arka planındaki karakter. Sprite sheet'ten (TREECHaseprite V1.png) idle karesini
## gösterir; oyundaki BounceAnimator gibi esneyip zıplar ve arada bir saldırı karelerini oynatır.

@export_group("Kareler")
## Duruş karesi (sprite sheet bölgesi).
@export var idle_region: Rect2 = Rect2(336, 96, 48, 48)
## Saldırı kareleri sırayla oynatılır. Boşsa saldırmaz.
@export var attack_regions: Array[Rect2] = []
@export_range(2.0, 30.0, 0.5) var attack_fps: float = 12.0
## Saldırılar arası rastgele bekleme (min, max) saniye.
@export var attack_interval: Vector2 = Vector2(2.5, 6.0)

@export_group("Hareket")
@export_range(0.0, 0.3, 0.01) var squash_amount: float = 0.06
@export_range(0.1, 10.0, 0.1) var bob_speed: float = 2.2
## Ara sıra küçük zıplama yüksekliği (piksel).
@export_range(0.0, 80.0, 1.0) var hop_height: float = 10.0
@export var hop_chance_per_attack: float = 0.35
## Sola bakıyorsa true.
@export var face_left: bool = false

var _base_scale: Vector2 = Vector2.ONE
var _base_pos: Vector2 = Vector2.ZERO
var _t: float = 0.0
var _next_attack: float = 0.0
var _attack_frame: float = -1.0
var _hop_t: float = -1.0


func _ready() -> void:
	region_enabled = true
	region_rect = idle_region
	flip_h = face_left
	_base_scale = scale
	_base_pos = position
	_t = randf() * TAU
	_next_attack = randf_range(attack_interval.x * 0.3, attack_interval.y)


func _process(delta: float) -> void:
	_t += delta
	# Nefes alır gibi esneme (yerden ayaklar sabit kalsın diye offset değil scale).
	var s: float = sin(_t * bob_speed)
	scale = Vector2(_base_scale.x * (1.0 + s * squash_amount * 0.5), _base_scale.y * (1.0 - s * squash_amount))

	var y_off: float = 0.0
	if _hop_t >= 0.0:
		_hop_t += delta * 3.2
		y_off = -sin(clampf(_hop_t, 0.0, 1.0) * PI) * hop_height
		if _hop_t >= 1.0:
			_hop_t = -1.0
	position = _base_pos + Vector2(0.0, y_off)

	if attack_regions.is_empty():
		return
	if _attack_frame >= 0.0:
		_attack_frame += delta * attack_fps
		var f: int = int(_attack_frame)
		if f >= attack_regions.size():
			_attack_frame = -1.0
			region_rect = idle_region
		else:
			region_rect = attack_regions[f]
		return
	_next_attack -= delta
	if _next_attack <= 0.0:
		_next_attack = randf_range(attack_interval.x, attack_interval.y)
		_attack_frame = 0.0
		region_rect = attack_regions[0]
		if randf() < hop_chance_per_attack:
			_hop_t = 0.0
