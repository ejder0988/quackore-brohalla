class_name InteractiveFoliage
extends Node3D

## Oyuncu veya birimler içinden geçerken eğilip yaylanarak geri dönen etkileşimli çalı / uzun çimen.
## Boşta iken _process uyku modundadır (0 CPU); global wind_sway shader'ı ile rüzgar sallanmasını sürdürür.

const WIND_SHADER_ALPHA: Shader = preload("res://Shaders/wind_sway.gdshader")
const WIND_SHADER_OPAQUE: Shader = preload("res://Shaders/wind_sway_opaque.gdshader")

static var _shared_bush_meshes: Dictionary = {}
static var _shared_opaque_wind_mat: ShaderMaterial = null
static var _shared_leaf_mesh: BoxMesh = null

@export_group("Görünüm")
@export var custom_mesh: Mesh = null
@export var custom_albedo_texture: Texture2D = null
@export var foliage_color: Color = Color(0.34, 0.62, 0.24, 1.0)
@export var tip_color: Color = Color(0.56, 0.80, 0.32, 1.0)
@export_range(0.5, 2.5, 0.05) var visual_scale: float = 1.0

@export_group("Etkileşim Fiziği")
@export_range(0.3, 2.5, 0.05) var trigger_radius: float = 0.72
@export_range(8.0, 55.0, 1.0) var max_bend_degrees: float = 34.0
@export_range(15.0, 160.0, 2.0) var spring_stiffness: float = 72.0
@export_range(2.0, 20.0, 0.5) var spring_damping: float = 7.5
@export var emit_rustle_particles: bool = true

var _pivot: Node3D = null
var _mesh_instance: MeshInstance3D = null
var _area: Area3D = null
var _rustle_particles: CPUParticles3D = null
var _overlapping_bodies: Array[Node3D] = []

var _bend_vec: Vector2 = Vector2.ZERO      # (pitch_x_rad, roll_z_rad)
var _bend_vel: Vector2 = Vector2.ZERO
var _rustle_cooldown: float = 0.0
## Hışırtı sesi için (çalı başına) bekleme; aynı çalıda üst üste ses çalmasın.
var _rustle_sfx_cooldown_until_msec: int = 0


func _ready() -> void:
	_build_visual()
	_build_trigger_area()
	if emit_rustle_particles:
		_build_rustle_particles()
	# Başlangıçta dinlenme halindedir; yalnızca temas olduğunda uyanır.
	set_process(false)


func _process(delta: float) -> void:
	if _rustle_cooldown > 0.0:
		_rustle_cooldown = maxf(0.0, _rustle_cooldown - delta)

	var target_bend: Vector2 = _compute_target_bend()

	# Sönümlü yay (damped spring) ile doğal eğilme ve geri salınım
	var accel: Vector2 = (target_bend - _bend_vec) * spring_stiffness - _bend_vel * spring_damping
	_bend_vel += accel * delta
	_bend_vec += _bend_vel * delta

	if _pivot != null:
		_pivot.rotation = Vector3(_bend_vec.x, 0.0, _bend_vec.y)

	if _overlapping_bodies.is_empty() and _rustle_cooldown <= 0.0:
		if _bend_vec.length_squared() < 0.00001 and _bend_vel.length_squared() < 0.00001:
			_bend_vec = Vector2.ZERO
			_bend_vel = Vector2.ZERO
			if _pivot != null:
				_pivot.rotation = Vector3.ZERO
			set_process(false)


func _compute_target_bend() -> Vector2:
	if _overlapping_bodies.is_empty():
		return Vector2.ZERO

	var push_xz := Vector3.ZERO
	var valid_count: int = 0
	for i: int in range(_overlapping_bodies.size() - 1, -1, -1):
		var body: Node3D = _overlapping_bodies[i]
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			_overlapping_bodies.remove_at(i)
			continue
		var delta_vec: Vector3 = global_position - body.global_position
		delta_vec.y = 0.0
		var dist: float = delta_vec.length()
		var dir: Vector3 = delta_vec / dist if dist > 0.001 else Vector3.RIGHT
		var weight: float = clampf(1.0 - (dist / maxf(0.1, trigger_radius * 1.25)), 0.25, 1.0)
		push_xz += dir * weight
		valid_count += 1

	if valid_count == 0 or push_xz.length_squared() < 0.0001:
		return Vector2.ZERO

	var local_push: Vector3 = global_transform.basis.inverse() * push_xz.normalized()
	var max_rad: float = deg_to_rad(max_bend_degrees) * clampf(push_xz.length(), 0.35, 1.0)
	return Vector2(local_push.z * max_rad, -local_push.x * max_rad)


func _on_body_entered(body: Node3D) -> void:
	if not is_instance_valid(body):
		return
	if not _overlapping_bodies.has(body):
		_overlapping_bodies.append(body)

	var away: Vector3 = global_position - body.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		var local_away: Vector3 = global_transform.basis.inverse() * away.normalized()
		_bend_vel += Vector2(local_away.z, -local_away.x) * 3.8

	set_process(true)

	if _rustle_sfx_cooldown_until_msec <= Time.get_ticks_msec() and body is CharacterBody3D and is_instance_valid(AudioManager):
		_rustle_sfx_cooldown_until_msec = Time.get_ticks_msec() + 350
		AudioManager.play_bush_rustle(global_position, body is Player)

	if emit_rustle_particles and _rustle_cooldown <= 0.0 and _rustle_particles != null:
		if not is_instance_valid(SquadManager) or SquadManager.is_gameplay_active():
			_rustle_cooldown = 0.45
			_rustle_particles.visible = true
			_rustle_particles.restart()
			_rustle_particles.emitting = true


func _on_body_exited(body: Node3D) -> void:
	_overlapping_bodies.erase(body)


func _build_visual() -> void:
	_pivot = Node3D.new()
	_pivot.name = "VisualPivot"
	_pivot.scale = Vector3.ONE * visual_scale
	add_child(_pivot)

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "FoliageMesh"
	# Render Layer 3 (Foliage & Props) -> Decal'ler üzerine yansımaz; küçük çalılar gölge atmaz.
	_mesh_instance.layers = 4
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_instance.mesh = custom_mesh if custom_mesh != null else _get_or_create_bush_mesh()

	if custom_albedo_texture != null:
		var mat := ShaderMaterial.new()
		mat.shader = WIND_SHADER_ALPHA
		mat.set_shader_parameter(&"use_global_wind", true)
		mat.set_shader_parameter(&"wind_strength", 0.85)
		mat.set_shader_parameter(&"albedo_tint", Color.WHITE)
		mat.set_shader_parameter(&"use_uv_mask", true)
		mat.set_shader_parameter(&"invert_uv_y", false)
		mat.set_shader_parameter(&"sway_bend_power", 1.45)
		mat.set_shader_parameter(&"albedo_texture", custom_albedo_texture)
		_mesh_instance.material_override = mat
	else:
		if _shared_opaque_wind_mat == null:
			_shared_opaque_wind_mat = ShaderMaterial.new()
			_shared_opaque_wind_mat.shader = WIND_SHADER_OPAQUE
			_shared_opaque_wind_mat.set_shader_parameter(&"use_global_wind", true)
			_shared_opaque_wind_mat.set_shader_parameter(&"wind_strength", 0.85)
			_shared_opaque_wind_mat.set_shader_parameter(&"albedo_tint", Color.WHITE)
			_shared_opaque_wind_mat.set_shader_parameter(&"use_uv_mask", true)
			_shared_opaque_wind_mat.set_shader_parameter(&"invert_uv_y", false)
			_shared_opaque_wind_mat.set_shader_parameter(&"sway_bend_power", 1.45)
		_mesh_instance.material_override = _shared_opaque_wind_mat

	_pivot.add_child(_mesh_instance)


func _build_trigger_area() -> void:
	_area = Area3D.new()
	_area.name = "RustleArea"
	_area.collision_layer = 0
	_area.collision_mask = 2  # Units & Player
	_area.monitoring = true
	_area.monitorable = false

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = trigger_radius
	col.shape = shape
	col.position = Vector3(0.0, 0.35, 0.0)
	_area.add_child(col)
	add_child(_area)

	_area.body_entered.connect(_on_body_entered)
	_area.body_exited.connect(_on_body_exited)


func _build_rustle_particles() -> void:
	if _shared_leaf_mesh == null:
		_shared_leaf_mesh = BoxMesh.new()
		_shared_leaf_mesh.size = Vector3(0.08, 0.03, 0.06)
		var leaf_mat := StandardMaterial3D.new()
		leaf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		leaf_mat.vertex_color_use_as_albedo = true
		leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_leaf_mesh.material = leaf_mat

	_rustle_particles = CPUParticles3D.new()
	_rustle_particles.name = "RustleParticles"
	_rustle_particles.position = Vector3(0.0, 0.32, 0.0)
	_rustle_particles.layers = 4
	_rustle_particles.local_coords = false
	_rustle_particles.one_shot = true
	_rustle_particles.explosiveness = 0.88
	_rustle_particles.emitting = false
	_rustle_particles.visible = false
	_rustle_particles.amount = 5
	_rustle_particles.lifetime = 0.55
	_rustle_particles.direction = Vector3(0.0, 1.0, 0.0)
	_rustle_particles.spread = 65.0
	_rustle_particles.initial_velocity_min = 0.9
	_rustle_particles.initial_velocity_max = 1.8
	_rustle_particles.gravity = Vector3(0.0, -3.5, 0.0)
	_rustle_particles.damping_min = 1.5
	_rustle_particles.damping_max = 2.5
	_rustle_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rustle_particles.mesh = _shared_leaf_mesh

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
	grad.colors = PackedColorArray([
		tip_color,
		Color(foliage_color.r, foliage_color.g, foliage_color.b, 0.85),
		Color(foliage_color.r, foliage_color.g, foliage_color.b, 0.0)
	])
	_rustle_particles.color_ramp = grad
	_rustle_particles.finished.connect(_on_rustle_particles_finished)

	add_child(_rustle_particles)


func _on_rustle_particles_finished() -> void:
	if is_instance_valid(_rustle_particles) and not _rustle_particles.emitting:
		_rustle_particles.visible = false


func _get_or_create_bush_mesh() -> ArrayMesh:
	var cache_key: String = "%s_%s" % [foliage_color.to_html(), tip_color.to_html()]
	if _shared_bush_meshes.has(cache_key):
		return _shared_bush_meshes[cache_key] as ArrayMesh
	var created: ArrayMesh = _create_bush_mesh()
	_shared_bush_meshes[cache_key] = created
	return created


func _create_bush_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var frond_count: int = 7
	for i: int in range(frond_count):
		var ang: float = (TAU / float(frond_count)) * float(i) + 0.17
		var ring_r: float = 0.09 if i > 0 else 0.0
		var height: float = 0.56 if (i % 2 == 0) else 0.44
		var width: float = 0.26 if (i % 2 == 0) else 0.22
		var outward_lean: float = 0.22 if i > 0 else 0.04

		var fwd := Vector3(cos(ang), 0.0, sin(ang))
		var right := Vector3(-sin(ang), 0.0, cos(ang))
		var base_c: Vector3 = fwd * ring_r

		var p_bl: Vector3 = base_c - right * (width * 0.5)
		var p_br: Vector3 = base_c + right * (width * 0.5)
		var p_ml: Vector3 = base_c - right * (width * 0.38) + Vector3(0.0, height * 0.55, 0.0) + fwd * (outward_lean * 0.45)
		var p_mr: Vector3 = base_c + right * (width * 0.38) + Vector3(0.0, height * 0.55, 0.0) + fwd * (outward_lean * 0.45)
		var p_tip: Vector3 = base_c + Vector3(0.0, height, 0.0) + fwd * outward_lean

		var mid_col: Color = foliage_color.lerp(tip_color, 0.5)
		var base_col: Color = foliage_color.darkened(0.22)

		st.set_normal(Vector3.UP)
		st.set_color(base_col); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(base_col); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_br)
		st.set_color(mid_col);  st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(p_mr)

		st.set_color(base_col); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(mid_col);  st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(p_mr)
		st.set_color(mid_col);  st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(p_ml)

		st.set_color(mid_col);  st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(p_ml)
		st.set_color(mid_col);  st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(p_mr)
		st.set_color(tip_color); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(p_tip)

	return st.commit()
