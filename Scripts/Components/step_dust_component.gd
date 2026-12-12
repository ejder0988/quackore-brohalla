class_name StepDustComponent
extends Node3D

static var particles_globally_enabled: bool = true
static var _shared_particle_material: StandardMaterial3D = null
static var _shared_particle_meshes: Dictionary = {}
static var _shared_gradients: Dictionary = {}
static var _shared_scale_curve: Curve = null
static var _shared_heavy_ring_mesh: ArrayMesh = null

@export_group("Toz Görünümü")
@export var dust_color: Color = Color(0.86, 0.84, 0.76, 0.85):
	set(value):
		dust_color = value
		if is_node_ready():
			_sync_emitter_settings()

@export_range(0.04, 0.25, 0.005) var base_particle_size: float = 0.09:
	set(value):
		base_particle_size = maxf(0.02, value)
		if is_node_ready():
			_sync_emitter_settings()

@export_range(1, 32) var particle_amount: int = 6:
	set(value):
		particle_amount = maxi(1, value)
		if is_node_ready():
			_sync_emitter_settings()

@export_range(0.2, 3.0, 0.05) var scale_multiplier: float = 1.0:
	set(value):
		scale_multiplier = maxf(0.1, value)
		if is_node_ready():
			_sync_emitter_settings()

@export_group("Toz Fiziği")
@export_range(0.08, 1.5, 0.02) var particle_lifetime: float = 0.30:
	set(value):
		particle_lifetime = maxf(0.05, value)
		if is_node_ready():
			_sync_emitter_settings()

@export_range(0.2, 5.0, 0.05) var particle_velocity: float = 1.4:
	set(value):
		particle_velocity = maxf(0.1, value)
		if is_node_ready():
			_sync_emitter_settings()

@export_range(0.05, 1.2, 0.02) var emission_radius: float = 0.24:
	set(value):
		emission_radius = maxf(0.02, value)
		if is_node_ready():
			_sync_emitter_settings()

@export_range(10.0, 180.0, 1.0) var spread_degrees: float = 80.0:
	set(value):
		spread_degrees = clampf(value, 5.0, 180.0)
		if is_node_ready():
			_sync_emitter_settings()

@export_group("Ağır Basış Şok Halkası")
@export var enable_heavy_ring: bool = true
@export var heavy_ring_active: bool = false
@export_range(0.08, 0.50, 0.01) var heavy_ring_duration: float = 0.18
@export_range(0.1, 1.5, 0.05) var heavy_ring_start_scale: float = 0.38
@export_range(0.5, 3.0, 0.05) var heavy_ring_end_scale: float = 1.42
@export var heavy_ring_color: Color = Color(0.90, 0.87, 0.78, 0.65)

var _emitters: Array[CPUParticles3D] = []
var _next_emitter_index: int = 0

var _heavy_ring_mesh: MeshInstance3D = null
var _heavy_ring_material: StandardMaterial3D = null
var _heavy_ring_tween: Tween = null


func _ready() -> void:
	_build_ping_pong_emitters()
	if enable_heavy_ring and heavy_ring_active:
		_build_heavy_ring()
	_sync_emitter_settings()
	_stop_all_effects()
	if is_instance_valid(SquadManager):
		if not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.connect(_on_match_state_changed)


func _exit_tree() -> void:
	if is_instance_valid(SquadManager):
		if SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.disconnect(_on_match_state_changed)
	_stop_all_effects()


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state != SquadManager.MatchState.PLAYING:
		_stop_all_effects()


func _stop_all_effects() -> void:
	if _heavy_ring_tween != null and _heavy_ring_tween.is_valid():
		_heavy_ring_tween.kill()
		_heavy_ring_tween = null
	if is_instance_valid(_heavy_ring_mesh):
		_heavy_ring_mesh.visible = false
	for emitter: CPUParticles3D in _emitters:
		if is_instance_valid(emitter):
			emitter.emitting = false
			emitter.visible = false


func apply_class_profile(profile: UnitClassProfile) -> void:
	if profile == null:
		return
	particle_amount = maxi(1, profile.dust_amount)
	scale_multiplier = maxf(0.1, profile.dust_scale_multiplier)
	particle_lifetime = maxf(0.05, profile.dust_lifetime)
	particle_velocity = maxf(0.1, profile.dust_velocity)
	emission_radius = maxf(0.02, profile.dust_emission_radius)
	heavy_ring_active = profile.dust_heavy_ring
	if is_node_ready():
		if enable_heavy_ring and heavy_ring_active and _heavy_ring_mesh == null:
			_build_heavy_ring()
		_sync_emitter_settings()


func trigger_dust(strength: float = 1.0) -> void:
	if not particles_globally_enabled or not is_inside_tree() or not visible or _emitters.is_empty():
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	var clamped_strength: float = clampf(strength, 0.35, 2.0)
	var emitter: CPUParticles3D = _emitters[_next_emitter_index]
	_next_emitter_index = (_next_emitter_index + 1) % _emitters.size()

	if is_instance_valid(emitter):
		var vel_base: float = particle_velocity * clamped_strength
		emitter.initial_velocity_min = vel_base * 0.72
		emitter.initial_velocity_max = vel_base * 1.18
		var scale_base: float = scale_multiplier * lerpf(0.8, 1.0, minf(1.0, clamped_strength))
		emitter.scale_amount_min = scale_base * 0.72
		emitter.scale_amount_max = scale_base * 1.18
		emitter.visible = true
		emitter.restart()
		emitter.emitting = true

	if enable_heavy_ring and heavy_ring_active:
		if _heavy_ring_mesh == null:
			_build_heavy_ring()
		_trigger_heavy_ring(clamped_strength)


static func _get_shared_particle_mesh(size_val: float) -> BoxMesh:
	if _shared_particle_material == null:
		_shared_particle_material = StandardMaterial3D.new()
		_shared_particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_particle_material.vertex_color_use_as_albedo = true
		_shared_particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var key: String = "%.3f" % size_val
	if _shared_particle_meshes.has(key):
		return _shared_particle_meshes[key] as BoxMesh

	var box := BoxMesh.new()
	box.size = Vector3(size_val, size_val, size_val)
	box.material = _shared_particle_material
	_shared_particle_meshes[key] = box
	return box


static func _get_shared_gradient(color: Color) -> Gradient:
	var key: String = color.to_html()
	if _shared_gradients.has(key):
		return _shared_gradients[key] as Gradient

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([
		color,
		Color(color.r, color.g, color.b, color.a * 0.55),
		Color(color.r, color.g, color.b, 0.0)
	])
	_shared_gradients[key] = grad
	return grad


static func _get_shared_scale_curve() -> Curve:
	if _shared_scale_curve == null:
		_shared_scale_curve = Curve.new()
		_shared_scale_curve.add_point(Vector2(0.0, 0.85))
		_shared_scale_curve.add_point(Vector2(0.2, 1.0))
		_shared_scale_curve.add_point(Vector2(1.0, 0.0))
	return _shared_scale_curve


static func _get_shared_heavy_ring_mesh() -> ArrayMesh:
	if _shared_heavy_ring_mesh != null:
		return _shared_heavy_ring_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in: float = 0.30
	var r_out: float = 0.42
	var segs: int = 16
	for i: int in range(segs):
		var a0: float = (TAU * float(i)) / float(segs)
		var a1: float = (TAU * float(i + 1)) / float(segs)
		var in0 := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var out0 := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var in1 := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		var out1 := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		st.set_normal(Vector3.UP)
		st.add_vertex(in0); st.add_vertex(out0); st.add_vertex(out1)
		st.add_vertex(in0); st.add_vertex(out1); st.add_vertex(in1)
	_shared_heavy_ring_mesh = st.commit()
	return _shared_heavy_ring_mesh


func _build_ping_pong_emitters() -> void:
	_emitters.clear()
	var p_mesh: BoxMesh = _get_shared_particle_mesh(base_particle_size)
	var grad: Gradient = _get_shared_gradient(dust_color)
	var curve: Curve = _get_shared_scale_curve()

	for idx: int in range(2):
		var emitter := CPUParticles3D.new()
		emitter.name = "DustEmitter%d" % idx
		emitter.layers = 4
		emitter.local_coords = false
		emitter.one_shot = true
		emitter.explosiveness = 0.9
		emitter.emitting = false
		emitter.visible = false
		emitter.mesh = p_mesh
		emitter.color_ramp = grad
		emitter.scale_amount_curve = curve
		emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		emitter.emission_ring_axis = Vector3.UP
		emitter.emission_ring_height = 0.04
		emitter.direction = Vector3(0.0, 0.6, 0.0)
		emitter.gravity = Vector3(0.0, -3.2, 0.0)
		emitter.damping_min = 2.2
		emitter.damping_max = 3.6
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		emitter.finished.connect(_on_emitter_finished.bind(emitter))
		add_child(emitter)
		_emitters.append(emitter)


func _on_emitter_finished(emitter: CPUParticles3D) -> void:
	if is_instance_valid(emitter) and not emitter.emitting:
		emitter.visible = false


func _build_heavy_ring() -> void:
	if _heavy_ring_mesh != null:
		return
	_heavy_ring_mesh = MeshInstance3D.new()
	_heavy_ring_mesh.name = "HeavyLandingRing"
	_heavy_ring_mesh.layers = 4
	_heavy_ring_mesh.top_level = true
	_heavy_ring_mesh.visible = false
	_heavy_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heavy_ring_mesh.mesh = _get_shared_heavy_ring_mesh()

	_heavy_ring_material = StandardMaterial3D.new()
	_heavy_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_heavy_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_heavy_ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_heavy_ring_material.albedo_color = heavy_ring_color
	_heavy_ring_mesh.material_override = _heavy_ring_material

	add_child(_heavy_ring_mesh)


func _sync_emitter_settings() -> void:
	var p_mesh: BoxMesh = _get_shared_particle_mesh(base_particle_size)
	var grad: Gradient = _get_shared_gradient(dust_color)

	for emitter: CPUParticles3D in _emitters:
		if not is_instance_valid(emitter):
			continue
		emitter.mesh = p_mesh
		emitter.color_ramp = grad
		if emitter.amount != particle_amount:
			emitter.amount = particle_amount
		emitter.lifetime = particle_lifetime
		emitter.spread = spread_degrees
		emitter.emission_ring_radius = emission_radius
		emitter.emission_ring_inner_radius = emission_radius * 0.45
		emitter.initial_velocity_min = particle_velocity * 0.72
		emitter.initial_velocity_max = particle_velocity * 1.18
		emitter.scale_amount_min = scale_multiplier * 0.72
		emitter.scale_amount_max = scale_multiplier * 1.18


func _trigger_heavy_ring(strength: float) -> void:
	if not is_instance_valid(_heavy_ring_mesh) or _heavy_ring_material == null:
		return

	if _heavy_ring_tween != null and _heavy_ring_tween.is_valid():
		_heavy_ring_tween.kill()

	var start_s: float = heavy_ring_start_scale * lerpf(0.85, 1.05, minf(1.0, strength))
	var end_s: float = heavy_ring_end_scale * lerpf(0.85, 1.12, minf(1.0, strength))

	_heavy_ring_mesh.global_position = global_position + Vector3(0.0, 0.01, 0.0)
	_heavy_ring_mesh.scale = Vector3(start_s, 1.0, start_s)
	_heavy_ring_material.albedo_color = heavy_ring_color
	_heavy_ring_mesh.visible = true

	var dur: float = maxf(0.06, heavy_ring_duration)
	_heavy_ring_tween = create_tween().set_parallel(true)
	_heavy_ring_tween.tween_property(_heavy_ring_mesh, "scale", Vector3(end_s, 1.0, end_s), dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_heavy_ring_tween.tween_property(_heavy_ring_material, "albedo_color:a", 0.0, dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_heavy_ring_tween.chain().tween_callback(_hide_heavy_ring)


func _hide_heavy_ring() -> void:
	if is_instance_valid(_heavy_ring_mesh):
		_heavy_ring_mesh.visible = false
