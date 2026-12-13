class_name MainMenuBackground
extends Control

## Ana menü arka planının hafif animasyonları (shader / 3D yok):
## - Bulut katmanlarını yatayda kaydırır ve ekran dışına çıkınca diğer taraftan getirir.
## - Adaları yukarı aşağı süzdürür.
## - Fare konumuna göre katmanlara hafif paralaks verir.

@export_group("Bulutlar")
## Her eleman bir bulut katmanı (Control); çocukları tek tek kayar.
@export var cloud_layers: Array[NodePath] = []
## Katman başına hız (px/sn). Negatif = sola.
@export var cloud_speeds: PackedFloat32Array = PackedFloat32Array()
## Bulutun ekran dışına taşma payı.
@export_range(0.0, 800.0, 10.0) var cloud_wrap_margin: float = 320.0

@export_group("Süzülme")
@export var floating_nodes: Array[NodePath] = []
@export_range(0.0, 40.0, 0.5) var float_amplitude: float = 10.0
@export_range(0.05, 3.0, 0.05) var float_speed: float = 0.55

@export_group("Paralaks")
@export var parallax_nodes: Array[NodePath] = []
## Düğüm başına paralaks gücü (px). Uzak katmanlar küçük, yakınlar büyük değer almalı.
@export var parallax_strengths: PackedFloat32Array = PackedFloat32Array()
@export_range(0.5, 20.0, 0.5) var parallax_smoothing: float = 4.0

var _clouds: Array[Control] = []
var _floaters: Array[CanvasItem] = []
var _parallax: Array[CanvasItem] = []
var _base_pos: Dictionary = {}
var _t: float = 0.0
var _mouse_n: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p: NodePath in cloud_layers:
		var n: Control = get_node_or_null(p) as Control
		if n != null:
			_clouds.append(n)
	for p: NodePath in floating_nodes:
		var n2: CanvasItem = get_node_or_null(p) as CanvasItem
		if n2 != null:
			_floaters.append(n2)
			_remember(n2)
	for p: NodePath in parallax_nodes:
		var n3: CanvasItem = get_node_or_null(p) as CanvasItem
		_parallax.append(n3)
		if n3 != null:
			_remember(n3)


func _process(delta: float) -> void:
	_t += delta
	var vp_size: Vector2 = get_viewport_rect().size

	# Bulutlar
	for i: int in _clouds.size():
		var speed: float = cloud_speeds[i] if i < cloud_speeds.size() else -12.0
		for c: Node in _clouds[i].get_children():
			var cc: Control = c as Control
			if cc == null:
				continue
			cc.position.x += speed * delta
			var w: float = cc.size.x * cc.scale.x
			if speed < 0.0 and cc.position.x < -w - cloud_wrap_margin:
				cc.position.x = vp_size.x + cloud_wrap_margin * 0.5
			elif speed > 0.0 and cc.position.x > vp_size.x + cloud_wrap_margin:
				cc.position.x = -w - cloud_wrap_margin * 0.5

	# Fare paralaksı (ekran merkezine göre -1..1)
	var m: Vector2 = get_viewport().get_mouse_position()
	var target: Vector2 = Vector2.ZERO
	if vp_size.x > 0.0 and vp_size.y > 0.0:
		target = ((m / vp_size) - Vector2(0.5, 0.5)) * 2.0
		target = target.clamp(Vector2(-1, -1), Vector2(1, 1))
	_mouse_n = _mouse_n.lerp(target, clampf(delta * parallax_smoothing, 0.0, 1.0))

	var offsets: Dictionary = {}
	for i: int in _floaters.size():
		var f: CanvasItem = _floaters[i]
		offsets[f] = Vector2(0.0, sin(_t * float_speed * TAU * 0.25 + float(i) * 1.7) * float_amplitude)
	for i: int in _parallax.size():
		var p: CanvasItem = _parallax[i]
		if p == null:
			continue
		var strength: float = parallax_strengths[i] if i < parallax_strengths.size() else 8.0
		offsets[p] = (offsets.get(p, Vector2.ZERO) as Vector2) - _mouse_n * strength
	for node: Variant in offsets.keys():
		_apply_offset(node as CanvasItem, offsets[node] as Vector2)


func _remember(n: CanvasItem) -> void:
	if _base_pos.has(n):
		return
	if n is Node2D:
		_base_pos[n] = (n as Node2D).position
	elif n is Control:
		_base_pos[n] = (n as Control).position


func _apply_offset(n: CanvasItem, off: Vector2) -> void:
	if not is_instance_valid(n) or not _base_pos.has(n):
		return
	var base: Vector2 = _base_pos[n] as Vector2
	if n is Node2D:
		(n as Node2D).position = base + off
	elif n is Control:
		(n as Control).position = base + off
