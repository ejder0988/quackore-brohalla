class_name PropSwayField
extends Node3D

## Dekor sprite'larının (ağaç, kaya, ot) içinden geçen birimlere tepki vermesi:
## Karakter değince prop tabanından eğilir, karakter çıkınca yaylanarak sallanıp durulur.
## Tüm proplar tek düğümden yönetilir: sabit uzamsal ızgara + sadece hareketli olanları güncelleyen aktif liste.
## Sprite'lar billboard yerine kameraya bakan bir pivot üzerinde durur (billboard modunda eğilme görünmez).

enum SwayKind { GRASS, TREE, ROCK }

const CELL: float = 2.0

## Tür başına: [max eğim (rad), yay sertliği, sönüm, değme yarıçapı çarpanı, giriş darbesi, ezilme]
const KIND_PARAMS: Dictionary = {
	SwayKind.GRASS: [0.62, 150.0, 7.5, 1.0, 7.0, 0.22],
	SwayKind.TREE: [0.16, 70.0, 4.2, 0.55, 1.6, 0.05],
	SwayKind.ROCK: [0.09, 260.0, 9.0, 0.9, 2.4, 0.12],
}

@export_range(0.0, 3.0, 0.05) var sway_strength: float = 1.0
## Birimin gövde yarıçapı (prop yarıçapına eklenir).
@export_range(0.0, 1.0, 0.02) var unit_radius: float = 0.3
## Oyuncu bir propa girince küçük toz/yaprak tozu (sadece oyuncu, spam olmasın diye).
@export var player_touch_dust: bool = true

var _pivots: Array[Node3D] = []
var _kinds: PackedInt32Array = PackedInt32Array()
var _radii: PackedFloat32Array = PackedFloat32Array()
var _positions: PackedVector3Array = PackedVector3Array()
var _angle: PackedFloat32Array = PackedFloat32Array()
var _ang_vel: PackedFloat32Array = PackedFloat32Array()
var _target: PackedFloat32Array = PackedFloat32Array()
var _squash: PackedFloat32Array = PackedFloat32Array()
var _touched_prev: PackedByteArray = PackedByteArray()
var _touched_now: PackedByteArray = PackedByteArray()
var _active: Dictionary = {}  # idx -> true
var _grid: Dictionary = {}  # Vector2i -> PackedInt32Array

var _cam_yaw: float = INF
var _cam_right: Vector3 = Vector3.RIGHT
var _dust_cooldown: float = 0.0


## Hazır bir Sprite3D'yi (zemine oturtulmuş, sprite_y = pivot üstündeki yüksekliği) sallanan prop olarak kaydeder.
func add_prop(sprite: Sprite3D, ground_pos: Vector3, sprite_y: float, kind: SwayKind, touch_radius: float) -> void:
	var pivot := Node3D.new()
	pivot.name = "SwayProp"
	add_child(pivot)
	pivot.global_position = ground_pos
	sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	if sprite.get_parent() != null:
		sprite.get_parent().remove_child(sprite)
	pivot.add_child(sprite)
	sprite.position = Vector3(0.0, sprite_y, 0.0)
	sprite.rotation = Vector3.ZERO
	if _cam_yaw != INF:
		pivot.rotation.y = _cam_yaw

	var idx: int = _pivots.size()
	_pivots.append(pivot)
	_kinds.append(kind)
	_radii.append(touch_radius)
	_positions.append(ground_pos)
	_angle.append(0.0)
	_ang_vel.append(0.0)
	_target.append(0.0)
	_squash.append(0.0)
	_touched_prev.append(0)
	_touched_now.append(0)
	var key := Vector2i(floori(ground_pos.x / CELL), floori(ground_pos.z / CELL))
	var bucket: PackedInt32Array = _grid.get(key, PackedInt32Array())
	bucket.append(idx)
	_grid[key] = bucket


func _physics_process(delta: float) -> void:
	if _pivots.is_empty():
		return
	_sync_camera_yaw()
	if _dust_cooldown > 0.0:
		_dust_cooldown -= delta

	# 1) Birimlerden etkilenen propları bul (birim sayısı << prop sayısı olduğu için birimden propa tarama)
	var touched_list: PackedInt32Array = PackedInt32Array()
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	SquadManager._ensure_spatial_index()
	for u: int in range(SquadManager.spatial_nodes.size()):
		var unit: Node3D = SquadManager.spatial_nodes[u]
		if not is_instance_valid(unit):
			continue
		var upos: Vector3 = SquadManager.spatial_positions[u]
		var uvel: Vector3 = (unit as CharacterBody3D).velocity if unit is CharacterBody3D else Vector3.ZERO
		uvel.y = 0.0
		var cx: int = floori(upos.x / CELL)
		var cz: int = floori(upos.z / CELL)
		for gx: int in range(cx - 1, cx + 2):
			for gz: int in range(cz - 1, cz + 2):
				var bucket: Variant = _grid.get(Vector2i(gx, gz))
				if bucket == null:
					continue
				for idx: int in (bucket as PackedInt32Array):
					_touch_prop(idx, unit, upos, uvel, unit == player_node, touched_list)

	# 2) Değmeyenlerin hedefi sıfır; girişleri ve aktif listeyi güncelle
	for idx: int in touched_list:
		_touched_now[idx] = 1
	for idx: Variant in _active.keys():
		var i: int = int(idx)
		if _touched_now[i] == 0:
			_target[i] = 0.0

	# 3) Yay-sönüm integrasyonu (sadece aktif proplar)
	var finished: PackedInt32Array = PackedInt32Array()
	var step: float = minf(delta, 1.0 / 30.0)
	for idx: Variant in _active.keys():
		var i: int = int(idx)
		var params: Array = KIND_PARAMS[_kinds[i]]
		var stiffness: float = float(params[1])
		var damping: float = float(params[2])
		var acc: float = (_target[i] - _angle[i]) * stiffness - _ang_vel[i] * damping
		_ang_vel[i] += acc * step
		_angle[i] += _ang_vel[i] * step
		# Darbe taşması propu yere yatırmasın
		var limit: float = float(params[0]) * sway_strength * 1.25
		if absf(_angle[i]) > limit:
			_angle[i] = signf(_angle[i]) * limit
			_ang_vel[i] *= -0.35
		_squash[i] = move_toward(_squash[i], 0.0, step * 2.2)
		var pivot: Node3D = _pivots[i]
		if is_instance_valid(pivot):
			pivot.rotation.z = _angle[i]
			var sq: float = _squash[i]
			pivot.scale = Vector3(1.0 + sq * 0.6, 1.0 - sq, 1.0)
		if _touched_now[i] == 0 and absf(_angle[i]) < 0.002 and absf(_ang_vel[i]) < 0.02 and _squash[i] <= 0.0:
			finished.append(i)

	for i: int in finished:
		_active.erase(i)
		_angle[i] = 0.0
		_ang_vel[i] = 0.0
		if is_instance_valid(_pivots[i]):
			_pivots[i].rotation.z = 0.0
			_pivots[i].scale = Vector3.ONE

	# 4) Bu karenin değme durumunu bir sonrakine aktar
	for idx: Variant in _active.keys():
		var i: int = int(idx)
		_touched_prev[i] = _touched_now[i]
		_touched_now[i] = 0
	for i: int in finished:
		_touched_prev[i] = 0
		_touched_now[i] = 0


func _touch_prop(idx: int, unit: Node3D, upos: Vector3, uvel: Vector3, is_player: bool, touched_list: PackedInt32Array) -> void:
	var ppos: Vector3 = _positions[idx]
	if absf(upos.y - ppos.y) > 2.2:
		return
	var params: Array = KIND_PARAMS[_kinds[idx]]
	var reach: float = _radii[idx] * float(params[3]) + unit_radius
	var dx: float = ppos.x - upos.x
	var dz: float = ppos.z - upos.z
	var dist_sq: float = dx * dx + dz * dz
	if dist_sq > reach * reach:
		return
	var dist: float = sqrt(dist_sq)
	var proximity: float = 1.0 - clampf(dist / reach, 0.0, 1.0)
	var max_angle: float = float(params[0]) * sway_strength
	# Prop birimin sağındaysa sağa, solundaysa sola eğilir; hareket yönü de tepeyi sürükler.
	var side_offset: float = (dx * _cam_right.x + dz * _cam_right.z) / maxf(0.05, reach)
	var vel_side: float = uvel.x * _cam_right.x + uvel.z * _cam_right.z
	var lean: float = clampf(side_offset * 1.4 + vel_side * 0.22, -1.0, 1.0)
	var t: float = -lean * max_angle * clampf(0.35 + proximity * 0.9, 0.0, 1.0)
	var first_this_frame: bool = _touched_now[idx] == 0
	if first_this_frame or absf(t) > absf(_target[idx]):
		_target[idx] = t
	_touched_now[idx] = 1
	touched_list.append(idx)
	_active[idx] = true

	# Giriş anı: hızlıca "çarpma" darbesi + ezilme (değdiği net hissedilsin)
	if _touched_prev[idx] == 0 and first_this_frame:
		var speed: float = uvel.length()
		var impulse: float = float(params[4]) * clampf(0.4 + speed * 0.18, 0.4, 1.4) * sway_strength
		var dir_sign: float = -signf(lean) if absf(lean) > 0.05 else (-1.0 if randf() < 0.5 else 1.0)
		_ang_vel[idx] += dir_sign * impulse
		_squash[idx] = maxf(_squash[idx], float(params[5]))
		if is_player and player_touch_dust and _dust_cooldown <= 0.0 and speed > 1.0:
			_dust_cooldown = 0.12
			CombatEffects.spawn_gib_thud_dust(self, ppos + Vector3(0.0, 0.05, 0.0))


func _sync_camera_yaw() -> void:
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if not is_instance_valid(cam):
		return
	var cf: Vector3 = cam.global_transform.basis.z
	cf.y = 0.0
	if cf.length_squared() < 0.0001:
		return
	var yaw: float = atan2(cf.x, cf.z)
	if absf(yaw - _cam_yaw) < 0.0005:
		return
	_cam_yaw = yaw
	var right: Vector3 = cam.global_transform.basis.x
	right.y = 0.0
	_cam_right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT
	for p: Node3D in _pivots:
		if is_instance_valid(p):
			p.rotation.y = yaw
