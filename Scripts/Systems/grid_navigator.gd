class_name GridNavigator
extends RefCounted

## GridMap sütunlarından üretilen hafif A* ızgarası.
## Takipçi birimlerin yükseltilmiş bloklara, ağaç/kaya gibi çarpışmalı landmark'lara ve sınır duvarlarına
## takılmadan hedeflerine (formasyon slotu, düşman, lider) ulaşmasını sağlar.
## SquadManager tarafından harita kaydedildiğinde oluşturulur; fizik sorguları gerektiği için ilk kullanımda (tembel) inşa edilir.

## İki komşu hücre arasında yürünebilecek en büyük yükseklik farkı.
const MAX_STEP_HEIGHT: float = 0.45
## Engel taramasında kullanılan küre yarıçapı (birim kapsül yarıçapı ~0.34).
const PROBE_RADIUS: float = 0.36
## Tarama küresinin yürünebilir noktaya göre yüksekliği (zemine değmeyecek, gövde hizasında).
const PROBE_LIFT: float = 0.15
## Engel komşusu olan hücrelerin yol maliyeti çarpanı (yollar köşelerden uzak dursun).
const NEAR_OBSTACLE_WEIGHT: float = 2.0
## Düz çizgi kontrolünde örnekleme adımı (hücre boyutuna oranla).
const LINE_SAMPLE_STEP: float = 0.25
## Düz çizgi kontrolünde ana çizginin iki yanındaki paralel çizgilerin uzaklığı (gövde genişliği).
const LINE_SIDE_OFFSET: float = 0.26

const INVALID_CELL: Vector2i = Vector2i(-2147483647, -2147483647)

const _NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)
]
const _FORWARD_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)
]

var _cell_size: float = 1.0
var _origin: Vector2 = Vector2.ZERO
var _heights: Dictionary = {}      # Vector2i -> float (yürünebilir nokta yüksekliği)
var _ids: Dictionary = {}          # Vector2i -> int (sadece geçilebilir hücreler)
var _cells_by_id: Array[Vector2i] = []
var _component_by_id: PackedInt32Array = PackedInt32Array()
var _astar: AStar2D = null
## Komşuluğunda prop (ağaç/kaya gibi serbest konumlu çarpışma) bulunan hücreler. Bu hücrelerde
## ızgara tabanlı hareket güvenilmez; birim gerçek fizik (move_and_slide) kullanır.
var _prop_adjacent_cells: Dictionary = {}
## Kendisi ve 8 komşusu aynı yükseklikte geçilebilir hücreler: merkezi burada olan birim hiçbir engele değemez.
var _open_cells: Dictionary = {}
const INVALID_MOVE: Vector3 = Vector3(INF, INF, INF)
var _is_built: bool = false


func _init(walkable_points: Array[Vector3], cell_size: float = 1.0) -> void:
	_cell_size = maxf(0.05, cell_size)
	if not walkable_points.is_empty():
		_origin = Vector2(walkable_points[0].x, walkable_points[0].z)
	for p: Vector3 in walkable_points:
		var key: Vector2i = world_to_cell(p)
		if not _heights.has(key) or p.y > float(_heights[key]):
			_heights[key] = p.y


func is_built() -> bool:
	return _is_built


func ensure_built(world: World3D) -> bool:
	if _is_built:
		return true
	if world == null or _heights.is_empty():
		return false
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return false

	var passable: Dictionary = _probe_passable_cells(space)
	_build_graph(passable)
	_is_built = true
	return true


func world_to_cell(pos: Vector3) -> Vector2i:
	return Vector2i(
		roundi((pos.x - _origin.x) / _cell_size),
		roundi((pos.z - _origin.y) / _cell_size)
	)


func cell_to_world(cell: Vector2i) -> Vector3:
	var h: float = float(_heights.get(cell, 0.0))
	return Vector3(_origin.x + float(cell.x) * _cell_size, h, _origin.y + float(cell.y) * _cell_size)


func is_cell_walkable(cell: Vector2i) -> bool:
	return _ids.has(cell)


## Fizik motoru kullanmadan çember (birim) hareketi: GridMap engelleri tam hücre kareleri olduğundan
## hareket sonrası çember komşu dolu karelerden dışarı itilir (duvar boyunca kayma kendiliğinden oluşur).
## Prop yakınında, basamakta veya geçersiz hücrede INVALID_MOVE döner -> çağıran move_and_slide kullanmalı.
func move_circle(pos: Vector3, motion: Vector3, radius: float) -> Vector3:
	if not _is_built:
		return INVALID_MOVE
	var px: float = pos.x + motion.x
	var pz: float = pos.z + motion.z
	var start_cell: Vector2i = world_to_cell(pos)
	# En sık durum: hedef nokta tamamen açık bir hücrede -> çarpışma imkansız, döngüsüz dön.
	if _open_cells.has(start_cell) and _open_cells.has(world_to_cell(Vector3(px, 0.0, pz))):
		return Vector3(px, pos.y, pz)
	if not _ids.has(start_cell) or _prop_adjacent_cells.has(start_cell):
		return INVALID_MOVE
	var h: float = float(_heights[start_cell])
	var half: float = _cell_size * 0.5

	for _pass: int in range(2):
		var center_cell: Vector2i = world_to_cell(Vector3(px, 0.0, pz))
		if center_cell != start_cell and (not _ids.has(center_cell) or _prop_adjacent_cells.has(center_cell)):
			# Birim merkezi dolu/prop yakını bir hücreye girmeye çalışıyor: fizik halletsin.
			if not _ids.has(center_cell) and _heights.has(center_cell) and absf(float(_heights[center_cell]) - h) <= MAX_STEP_HEIGHT:
				return INVALID_MOVE
			if _prop_adjacent_cells.has(center_cell):
				return INVALID_MOVE
		var pushed: bool = false
		for dx: int in range(-1, 2):
			for dz: int in range(-1, 2):
				var c: Vector2i = center_cell + Vector2i(dx, dz)
				if _is_cell_open_at_height(c, h):
					continue
				# Dolu kare: çemberin kareye en yakın noktası.
				var cx: float = _origin.x + float(c.x) * _cell_size
				var cz: float = _origin.y + float(c.y) * _cell_size
				var nx: float = clampf(px, cx - half, cx + half)
				var nz: float = clampf(pz, cz - half, cz + half)
				var ox: float = px - nx
				var oz: float = pz - nz
				var d_sq: float = ox * ox + oz * oz
				if d_sq >= radius * radius:
					continue
				if d_sq < 0.000001:
					# Merkez karenin içinde (olmamalı): güvenli tarafa fizik karar versin.
					return INVALID_MOVE
				var d: float = sqrt(d_sq)
				var push: float = radius - d
				px += ox / d * push
				pz += oz / d * push
				pushed = true
		if not pushed:
			break

	var end_cell: Vector2i = world_to_cell(Vector3(px, 0.0, pz))
	if not _ids.has(end_cell) or _prop_adjacent_cells.has(end_cell) or absf(float(_heights[end_cell]) - h) > 0.01:
		return INVALID_MOVE
	return Vector3(px, pos.y, pz)


func _is_cell_open_at_height(cell: Vector2i, h: float) -> bool:
	return _ids.has(cell) and absf(float(_heights[cell]) - h) <= 0.01


## from -> to arasında gövde genişliğinde engelsiz ve basamaksız düz bir yol olup olmadığını döndürür.
## Başlangıç ve hedef hücrelerinin kendisi atlanır (birim veya hedef bir engelin hemen dibinde durabilir).
func has_clear_line(from: Vector3, to: Vector3) -> bool:
	if not _is_built:
		return true
	var delta := Vector2(to.x - from.x, to.z - from.z)
	var length: float = delta.length()
	if length < 0.001:
		return true
	var dir: Vector2 = delta / length
	var side := Vector2(-dir.y, dir.x) * (LINE_SIDE_OFFSET * _cell_size)
	var start_cell: Vector2i = world_to_cell(from)
	var end_cell: Vector2i = world_to_cell(to)
	if not _sample_line(Vector2(from.x, from.z), dir, length, start_cell, end_cell):
		return false
	if not _sample_line(Vector2(from.x, from.z) + side, dir, length, start_cell, end_cell):
		return false
	return _sample_line(Vector2(from.x, from.z) - side, dir, length, start_cell, end_cell)


## from noktasından to yönünde engele çarpmadan gidilebilecek en uzak noktayı döndürür.
## Formasyon slotlarının ağaçların arkasına / blokların içine düşmesini engellemek için kullanılır.
func clip_line(from: Vector3, to: Vector3) -> Vector3:
	if not _is_built:
		return to
	var delta := Vector2(to.x - from.x, to.z - from.z)
	var length: float = delta.length()
	if length < 0.001:
		return to
	var dir: Vector2 = delta / length
	var step: float = LINE_SAMPLE_STEP * _cell_size
	var start_cell: Vector2i = world_to_cell(from)
	var last_h: float = float(_heights.get(start_cell, from.y))
	var last_good: float = 0.0
	var t: float = step
	while t <= length + 0.0001:
		var p: Vector2 = Vector2(from.x, from.z) + dir * minf(t, length)
		var cell: Vector2i = world_to_cell(Vector3(p.x, 0.0, p.y))
		if cell != start_cell:
			if not _ids.has(cell):
				break
			var h: float = float(_heights[cell])
			if absf(h - last_h) > MAX_STEP_HEIGHT:
				break
			last_h = h
		last_good = minf(t, length)
		t += step
	# Engelin hemen dibine değil, yarım hücre gerisine yerleş.
	var safe_dist: float = last_good if last_good >= length else maxf(0.0, last_good - 0.35 * _cell_size)
	var result_2d: Vector2 = Vector2(from.x, from.z) + dir * safe_dist
	return Vector3(result_2d.x, to.y, result_2d.y)


## from -> to arası A* yolu (dünya koordinatlarında ara noktalar). Ulaşılamıyorsa boş dizi döner.
## Hedef bir engelin içindeyse başlangıçla aynı bölgedeki en yakın geçilebilir hücreye yönlendirir.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var path := PackedVector3Array()
	if not _is_built or _astar == null:
		return path

	var raw_start: Vector2i = world_to_cell(from)
	var start_cell: Vector2i = raw_start if _ids.has(raw_start) else _find_nearest_walkable_cell(from, -1, 2)
	if start_cell == INVALID_CELL:
		return path
	var start_id: int = int(_ids[start_cell])
	var component: int = _component_by_id[start_id]

	var raw_goal: Vector2i = world_to_cell(to)
	var goal_cell: Vector2i = raw_goal
	if not _ids.has(raw_goal) or _component_by_id[int(_ids[raw_goal])] != component:
		goal_cell = _find_nearest_walkable_cell(to, component, 4)
	if goal_cell == INVALID_CELL:
		return path
	var goal_id: int = int(_ids[goal_cell])

	var id_path: PackedInt64Array = _astar.get_id_path(start_id, goal_id)
	if id_path.is_empty():
		return path

	for i: int in range(id_path.size()):
		# Birim zaten geçilebilir başlangıç hücresindeyse o hücrenin merkezine geri dönmesine gerek yok.
		if i == 0 and raw_start == start_cell and id_path.size() > 1:
			continue
		path.append(cell_to_world(_cells_by_id[int(id_path[i])]))

	# Hedef hücresi gerçekten geçilebilir ise son nokta tam hedef konumu olsun.
	if goal_cell == raw_goal:
		if path.is_empty():
			path.append(to)
		else:
			path[path.size() - 1] = Vector3(to.x, path[path.size() - 1].y, to.z)
	elif path.is_empty():
		path.append(cell_to_world(goal_cell))
	return path


func _probe_passable_cells(space: PhysicsDirectSpaceState3D) -> Dictionary:
	var passable: Dictionary = {}
	var sphere := SphereShape3D.new()
	sphere.radius = PROBE_RADIUS * _cell_size
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = sphere
	params.collision_mask = 1
	params.collide_with_areas = false
	params.collide_with_bodies = true

	for key: Variant in _heights.keys():
		var cell: Vector2i = key as Vector2i
		var center: Vector3 = cell_to_world(cell)
		center.y += PROBE_LIFT
		params.transform = Transform3D(Basis.IDENTITY, center)
		passable[cell] = space.intersect_shape(params, 1).is_empty()
	return passable


func _build_graph(passable: Dictionary) -> void:
	_astar = AStar2D.new()
	_ids.clear()
	_cells_by_id.clear()

	for key: Variant in passable.keys():
		if not bool(passable[key]):
			continue
		var cell: Vector2i = key as Vector2i
		var id: int = _cells_by_id.size()
		_ids[cell] = id
		_cells_by_id.append(cell)

	_astar.reserve_space(_cells_by_id.size())
	for id: int in range(_cells_by_id.size()):
		var cell: Vector2i = _cells_by_id[id]
		var weight: float = NEAR_OBSTACLE_WEIGHT if _is_near_obstacle(cell) else 1.0
		_astar.add_point(id, Vector2(cell), weight)

	for id: int in range(_cells_by_id.size()):
		var cell: Vector2i = _cells_by_id[id]
		for off: Vector2i in _FORWARD_OFFSETS:
			var nb: Vector2i = cell + off
			if not _can_step(cell, nb):
				continue
			if off.x != 0 and off.y != 0:
				# Çapraz geçişte köşe kesmeyi engelle: iki ortogonal komşu da geçilebilir olmalı.
				var a: Vector2i = cell + Vector2i(off.x, 0)
				var b: Vector2i = cell + Vector2i(0, off.y)
				if not (_can_step(cell, a) and _can_step(cell, b) and _can_step(a, nb) and _can_step(b, nb)):
					continue
			_astar.connect_points(id, int(_ids[nb]), true)

	_compute_components()

	# Prop engelli hücre: sütunu var, yüksekliği komşusuyla aynı ama fizik taramasında dolu çıktı.
	# (Boşluk duvarları ve yükseltilmiş bloklar tam hücre karesidir; ızgara hareketi onları kesin çözer.)
	_prop_adjacent_cells.clear()
	for key: Variant in passable.keys():
		if bool(passable[key]):
			continue
		var blocked: Vector2i = key as Vector2i
		var bh: float = float(_heights[blocked])
		# Prop silindiri (r<=0.45) kendi hücresinden en fazla 1 halka taşar; birim (r~0.34) 2. halkadan ona değemez.
		for dx: int in range(-1, 2):
			for dz: int in range(-1, 2):
				var nb: Vector2i = blocked + Vector2i(dx, dz)
				if _ids.has(nb) and absf(float(_heights[nb]) - bh) <= MAX_STEP_HEIGHT:
					_prop_adjacent_cells[nb] = true

	_open_cells.clear()
	for cell: Vector2i in _cells_by_id:
		if _prop_adjacent_cells.has(cell):
			continue
		var ch: float = float(_heights[cell])
		var open: bool = true
		for off: Vector2i in _NEIGHBOR_OFFSETS:
			if not _is_cell_open_at_height(cell + off, ch):
				open = false
				break
		if open:
			_open_cells[cell] = true


func _compute_components() -> void:
	var count: int = _cells_by_id.size()
	_component_by_id = PackedInt32Array()
	_component_by_id.resize(count)
	_component_by_id.fill(-1)
	var next_component: int = 0
	for seed_id: int in range(count):
		if _component_by_id[seed_id] != -1:
			continue
		var stack: Array[int] = [seed_id]
		_component_by_id[seed_id] = next_component
		while not stack.is_empty():
			var current: int = stack.pop_back()
			for nb_id: int in _astar.get_point_connections(current):
				if _component_by_id[nb_id] == -1:
					_component_by_id[nb_id] = next_component
					stack.append(nb_id)
		next_component += 1


func _can_step(a: Vector2i, b: Vector2i) -> bool:
	if not _ids.has(a) or not _ids.has(b):
		return false
	return absf(float(_heights[a]) - float(_heights[b])) <= MAX_STEP_HEIGHT


func _is_near_obstacle(cell: Vector2i) -> bool:
	for off: Vector2i in _NEIGHBOR_OFFSETS:
		if not _can_step(cell, cell + off):
			return true
	return false


func _sample_line(origin: Vector2, dir: Vector2, length: float, start_cell: Vector2i, end_cell: Vector2i) -> bool:
	var step: float = LINE_SAMPLE_STEP * _cell_size
	var last_h: float = float(_heights.get(start_cell, INF))
	var t: float = 0.0
	while t <= length + 0.0001:
		var p: Vector2 = origin + dir * minf(t, length)
		var cell: Vector2i = world_to_cell(Vector3(p.x, 0.0, p.y))
		if cell != start_cell and cell != end_cell:
			if not _ids.has(cell):
				return false
			var h: float = float(_heights[cell])
			if last_h != INF and absf(h - last_h) > MAX_STEP_HEIGHT:
				return false
			last_h = h
		t += step
	return true


func _find_nearest_walkable_cell(pos: Vector3, component: int, max_radius: int) -> Vector2i:
	var center: Vector2i = world_to_cell(pos)
	var pos_2d := Vector2(pos.x, pos.z)
	for r: int in range(0, max_radius + 1):
		var best: Vector2i = INVALID_CELL
		var best_dist_sq: float = INF
		for dx: int in range(-r, r + 1):
			for dz: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var cell: Vector2i = center + Vector2i(dx, dz)
				if not _ids.has(cell):
					continue
				if component >= 0 and _component_by_id[int(_ids[cell])] != component:
					continue
				var w: Vector3 = cell_to_world(cell)
				var d: float = Vector2(w.x, w.z).distance_squared_to(pos_2d)
				if d < best_dist_sq:
					best_dist_sq = d
					best = cell
		if best != INVALID_CELL:
			return best
	return INVALID_CELL
