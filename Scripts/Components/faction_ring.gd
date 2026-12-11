class_name FactionRing
extends MeshInstance3D

@export var inner_radius: float = 0.34
@export var outer_radius: float = 0.46
@export var leader_inner_radius: float = 0.46
@export var leader_outer_radius: float = 0.66
@export var ring_alpha: float = 0.85

var _material: StandardMaterial3D = null
var _pulse_tween: Tween = null
var _base_scale: Vector3 = Vector3(1.0, 0.06, 1.0)
var _base_color: Color = Color.WHITE
var _is_leader_style: bool = false


func _ready() -> void:
	_setup_ring()


func _setup_ring() -> void:
	_rebuild_mesh()

	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_base_scale = Vector3(1.0, 0.06, 1.0)
	scale = _base_scale

	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material_override = _material

	_apply_material_color()


func set_leader_style(is_leader: bool) -> void:
	_is_leader_style = is_leader
	_rebuild_mesh()
	if _material == null:
		_setup_ring()
	else:
		_apply_material_color()


func set_faction_color(color: Color) -> void:
	_base_color = color
	if _material == null:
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
	var torus := TorusMesh.new()
	torus.inner_radius = leader_inner_radius if _is_leader_style else inner_radius
	torus.outer_radius = leader_outer_radius if _is_leader_style else outer_radius
	torus.rings = 28 if _is_leader_style else 24
	torus.ring_segments = 8
	mesh = torus


func _apply_material_color() -> void:
	if _material == null:
		return
	if _is_leader_style:
		var bright: Color = _base_color.lerp(Color.WHITE, 0.22) * 1.35
		bright.a = minf(0.96, ring_alpha + 0.1)
		_material.albedo_color = bright
	else:
		_material.albedo_color = Color(_base_color.r, _base_color.g, _base_color.b, ring_alpha)
