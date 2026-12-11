class_name AmbientCritter
extends Node3D

## Karakter yaklaştığında ürküp havalanarak uçan hafif piksel-art çevre canlısı (kelebek veya küçük kuş).

enum CritterType {
	BUTTERFLY,
	BIRD
}

enum CritterState {
	PERCHED,
	FLYING_AWAY,
	GONE
}

static var _shared_meshes: Dictionary = {}
static var _shared_materials: Dictionary = {}

@export_group("Canlı Tipi ve Renk")
@export var critter_type: CritterType = CritterType.BUTTERFLY
@export var primary_color: Color = Color(1.0, 0.84, 0.28, 1.0)
@export var accent_color: Color = Color(0.95, 0.52, 0.20, 1.0)
@export_range(0.5, 2.0, 0.05) var visual_scale: float = 1.0

@export_group("Ürkme ve Uçuş Davranışı")
@export_range(1.0, 8.0, 0.2) var startle_radius: float = 3.2
@export_range(2.0, 10.0, 0.2) var flee_horizontal_speed: float = 4.6
@export_range(1.5, 8.0, 0.2) var flee_climb_speed: float = 3.2
@export_range(1.0, 5.0, 0.1) var flight_duration: float = 2.4
## 0 ise uçup kaybolur; > 0 ise belirtilen saniye sonra eski yerine geri döner.
@export_range(0.0, 60.0, 1.0) var respawn_delay: float = 0.0

var _state: CritterState = CritterState.PERCHED
var _home_position: Vector3 = Vector3.ZERO
var _body_root: Node3D = null
var _left_wing: Node3D = null
var _right_wing: Node3D = null
var _area: Area3D = null

var _anim_time: float = 0.0
var _flight_timer: float = 0.0
var _respawn_timer: float = 0.0
var _flee_dir_xz: Vector3 = Vector3.RIGHT
var _swerve_sign: float = 1.0


func _ready() -> void:
	_home_position = global_position
	_anim_time = randf_range(0.0, TAU)
	_swerve_sign = 1.0 if randf() < 0.5 else -1.0
	_build_critter_visual()
	_build_startle_area()


func _process(delta: float) -> void:
	_anim_time += delta

	match _state:
		CritterState.PERCHED:
			_update_perched_animation()
		CritterState.FLYING_AWAY:
			_update_flight(delta)
		CritterState.GONE:
			if respawn_delay > 0.0:
				_respawn_timer -= delta
				if _respawn_timer <= 0.0 and _is_home_clear():
					_reset_to_perched()


func _update_perched_animation() -> void:
	if not is_instance_valid(_body_root):
		return

	if critter_type == CritterType.BUTTERFLY:
		var hover_y: float = 0.28 + sin(_anim_time * 3.4) * 0.08
		var drift_x: float = cos(_anim_time * 1.6) * 0.14
		var drift_z: float = sin(_anim_time * 1.9) * 0.14
		_body_root.position = Vector3(drift_x, hover_y, drift_z)
		_body_root.rotation.y = atan2(-sin(_anim_time * 1.6), cos(_anim_time * 1.9))
		var flap: float = sin(_anim_time * 12.0) * 0.85
		if is_instance_valid(_left_wing):
			_left_wing.rotation.z = flap
		if is_instance_valid(_right_wing):
			_right_wing.rotation.z = -flap
	else:
		# Küçük kuş: yerde hafif sıçrama ve baş çevirme
		var hop_cycle: float = fposmod(_anim_time * 0.9, 1.0)
		var hop_y: float = sin(hop_cycle * PI) * 0.07 if hop_cycle < 0.3 else 0.0
		_body_root.position = Vector3(0.0, 0.09 + hop_y, 0.0)
		_body_root.rotation.y = sin(_anim_time * 1.1) * 0.75
		if is_instance_valid(_left_wing):
			_left_wing.rotation.z = -0.25
		if is_instance_valid(_right_wing):
			_right_wing.rotation.z = 0.25


func _update_flight(delta: float) -> void:
	_flight_timer += delta
	var progress: float = clampf(_flight_timer / maxf(0.2, flight_duration), 0.0, 1.0)

	# Uçuş yönünde yumuşak kavisli kaçış + hızlı kanat çırpma
	var tangent := Vector3(-_flee_dir_xz.z, 0.0, _flee_dir_xz.x) * _swerve_sign
	var swerve: float = sin(_flight_timer * 3.5) * 0.45
	var move_vec: Vector3 = (_flee_dir_xz + tangent * swerve).normalized() * flee_horizontal_speed
	move_vec.y = flee_climb_speed * (0.75 + progress * 0.65)

	global_position += move_vec * delta

	if is_instance_valid(_body_root):
		_body_root.rotation.y = atan2(move_vec.x, move_vec.z)
		_body_root.rotation.x = -0.28
		var flap_speed: float = 26.0 if critter_type == CritterType.BUTTERFLY else 22.0
		var flap: float = sin(_anim_time * flap_speed) * 1.05
		if is_instance_valid(_left_wing):
			_left_wing.rotation.z = flap
		if is_instance_valid(_right_wing):
			_right_wing.rotation.z = -flap

		# Uçuşun son %30'unda küçülerek gökyüzünde kaybol
		if progress > 0.70:
			var fade_t: float = (progress - 0.70) / 0.30
			var s: float = maxf(0.01, (1.0 - fade_t) * visual_scale)
			_body_root.scale = Vector3.ONE * s

	if progress >= 1.0:
		if respawn_delay > 0.0:
			_state = CritterState.GONE
			_respawn_timer = respawn_delay
			visible = false
		else:
			queue_free()


func _on_body_entered(body: Node3D) -> void:
	if _state != CritterState.PERCHED:
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return
	if not is_instance_valid(body):
		return

	var away: Vector3 = global_position - body.global_position
	away.y = 0.0
	if away.length_squared() > 0.001:
		_flee_dir_xz = away.normalized()
	else:
		var rand_ang: float = randf_range(0.0, TAU)
		_flee_dir_xz = Vector3(cos(rand_ang), 0.0, sin(rand_ang))

	_state = CritterState.FLYING_AWAY
	_flight_timer = 0.0
	if is_instance_valid(_area):
		_area.set_deferred("monitoring", false)


func _is_home_clear() -> bool:
	if not is_instance_valid(SquadManager):
		return true
	var leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if is_instance_valid(leader):
		var d: Vector3 = leader.global_position - _home_position
		d.y = 0.0
		var clear_r: float = startle_radius * 1.4
		if d.length_squared() < clear_r * clear_r:
			return false
	return true


func _reset_to_perched() -> void:
	global_position = _home_position
	_state = CritterState.PERCHED
	visible = true
	if is_instance_valid(_body_root):
		_body_root.scale = Vector3.ONE * visual_scale
		_body_root.rotation = Vector3.ZERO
	if is_instance_valid(_area):
		_area.set_deferred("monitoring", true)


func _get_cached_material(color: Color, roughness_val: float, double_sided: bool) -> StandardMaterial3D:
	var key: String = "%s_%.2f_%d" % [color.to_html(), roughness_val, int(double_sided)]
	if _shared_materials.has(key):
		return _shared_materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness_val
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shared_materials[key] = mat
	return mat


func _get_cached_box(size: Vector3) -> BoxMesh:
	var key: String = "%.3f_%.3f_%.3f" % [size.x, size.y, size.z]
	if _shared_meshes.has(key):
		return _shared_meshes[key] as BoxMesh
	var box := BoxMesh.new()
	box.size = size
	_shared_meshes[key] = box
	return box


func _build_critter_visual() -> void:
	_body_root = Node3D.new()
	_body_root.name = "CritterBody"
	_body_root.scale = Vector3.ONE * visual_scale
	add_child(_body_root)

	var body_mat: StandardMaterial3D = _get_cached_material(accent_color, 0.8, false)
	var wing_mat: StandardMaterial3D = _get_cached_material(primary_color, 0.65, true)

	var torso := MeshInstance3D.new()
	torso.layers = 4
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var torso_size: Vector3 = (
		Vector3(0.04, 0.04, 0.14)
		if critter_type == CritterType.BUTTERFLY
		else Vector3(0.11, 0.11, 0.18)
	)
	torso.mesh = _get_cached_box(torso_size)
	torso.material_override = body_mat
	_body_root.add_child(torso)

	var wing_w: float = 0.14 if critter_type == CritterType.BUTTERFLY else 0.16
	var wing_d: float = 0.16 if critter_type == CritterType.BUTTERFLY else 0.10
	var wing_mesh: BoxMesh = _get_cached_box(Vector3(wing_w, 0.018, wing_d))

	_left_wing = Node3D.new()
	_left_wing.position = Vector3(-0.02, 0.02, 0.0)
	var lw_mesh := MeshInstance3D.new()
	lw_mesh.layers = 4
	lw_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lw_mesh.mesh = wing_mesh
	lw_mesh.material_override = wing_mat
	lw_mesh.position = Vector3(-wing_w * 0.5, 0.0, 0.0)
	_left_wing.add_child(lw_mesh)
	_body_root.add_child(_left_wing)

	_right_wing = Node3D.new()
	_right_wing.position = Vector3(0.02, 0.02, 0.0)
	var rw_mesh := MeshInstance3D.new()
	rw_mesh.layers = 4
	rw_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rw_mesh.mesh = wing_mesh
	rw_mesh.material_override = wing_mat
	rw_mesh.position = Vector3(wing_w * 0.5, 0.0, 0.0)
	_right_wing.add_child(rw_mesh)
	_body_root.add_child(_right_wing)


func _build_startle_area() -> void:
	_area = Area3D.new()
	_area.name = "StartleArea"
	_area.collision_layer = 0
	_area.collision_mask = 2  # Units & Player
	_area.monitoring = true
	_area.monitorable = false

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = startle_radius
	col.shape = shape
	_area.add_child(col)
	add_child(_area)

	_area.body_entered.connect(_on_body_entered)
