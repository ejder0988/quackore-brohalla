class_name FactionRing
extends MeshInstance3D

static var _shared_ring_meshes: Dictionary = {}
static var _shared_ring_materials: Dictionary = {}

@export var inner_radius: float = 0.34
@export var outer_radius: float = 0.46
@export var leader_inner_radius: float = 0.46
@export var leader_outer_radius: float = 0.66
@export var ring_alpha: float = 0.85

var _pulse_tween: Tween = null
var _base_scale: Vector3 = Vector3.ONE
var _base_color: Color = Color.WHITE
var _is_leader_style: bool = false
var _initialized: bool = false


func _ready() -> void:
	_setup_ring()


func _setup_ring() -> void:
	_rebuild_mesh()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_base_scale = Vector3.ONE
	scale = _base_scale
	_initialized = true
	_apply_material_color()


func set_leader_style(is_leader: bool) -> void:
	_is_leader_style = is_leader
	_rebuild_mesh()
	if not _initialized:
		_setup_ring()
	else:
		_apply_material_color()


func set_faction_color(color: Color) -> void:
	_base_color = color
	if not _initialized:
		_setup_ring()
	else:
		_apply_material_color()


func play_pulse() -> void:
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()

	scale = Vector3(_base_scale.x * 1.45, _base_scale.y, _base_scale.z * 1.45)
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(self, "scale", _base_scale, 0.28) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _rebuild_mesh() -> void:
	var r_in: float = leader_inner_radius if _is_leader_style else inner_radius
	var r_out: float = leader_outer_radius if _is_leader_style else outer_radius
	var segs: int = 24 if _is_leader_style else 20
	mesh = _get_or_create_flat_ring(r_in, r_out, segs)


static func _get_or_create_flat_ring(r_in: float, r_out: float, segments: int) -> ArrayMesh:
	var key: String = "%.3f_%.3f_%d" % [r_in, r_out, segments]
	if _shared_ring_meshes.has(key):
		return _shared_ring_meshes[key] as ArrayMesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(segments):
		var a0: float = (TAU * float(i)) / float(segments)
		var a1: float = (TAU * float(i + 1)) / float(segments)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)

		var in0 := Vector3(c0 * r_in, 0.0, s0 * r_in)
		var out0 := Vector3(c0 * r_out, 0.0, s0 * r_out)
		var in1 := Vector3(c1 * r_in, 0.0, s1 * r_in)
		var out1 := Vector3(c1 * r_out, 0.0, s1 * r_out)

		st.set_normal(Vector3.UP)
		st.add_vertex(in0)
		st.add_vertex(out0)
		st.add_vertex(out1)

		st.set_normal(Vector3.UP)
		st.add_vertex(in0)
		st.add_vertex(out1)
		st.add_vertex(in1)

	var ring_mesh: ArrayMesh = st.commit()
	_shared_ring_meshes[key] = ring_mesh
	return ring_mesh


func _apply_material_color() -> void:
	var final_col: Color
	if _is_leader_style:
		var bright: Color = _base_color.lerp(Color.WHITE, 0.22) * 1.35
		bright.a = minf(0.96, ring_alpha + 0.1)
		final_col = bright
	else:
		final_col = Color(_base_color.r, _base_color.g, _base_color.b, ring_alpha)
	material_override = _get_shared_material(final_col)


static func _get_shared_material(col: Color) -> StandardMaterial3D:
	var key: String = "%.3f_%.3f_%.3f_%.3f" % [col.r, col.g, col.b, col.a]
	if _shared_ring_materials.has(key):
		return _shared_ring_materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = col
	_shared_ring_materials[key] = mat
	return mat
