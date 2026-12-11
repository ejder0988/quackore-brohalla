class_name FacingIndicator
extends MeshInstance3D

@export var show_indicator: bool = true:
	set(value):
		show_indicator = value
		visible = value

@export var radius_offset: float = 0.62
@export var arrow_length: float = 0.28
@export var arrow_width: float = 0.24
@export var indicator_alpha: float = 0.88

var _material: StandardMaterial3D = null


func _ready() -> void:
	_setup_arrow_mesh()
	visible = show_indicator


func _setup_arrow_mesh() -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)

	var half_w: float = arrow_width * 0.5
	var base_z: float = radius_offset
	var tip_z: float = radius_offset + arrow_length

	var verts: PackedVector3Array = PackedVector3Array([
		Vector3(0.0, 0.0, tip_z),
		Vector3(-half_w, 0.0, base_z),
		Vector3(half_w, 0.0, base_z)
	])
	var normals: PackedVector3Array = PackedVector3Array([
		Vector3.UP,
		Vector3.UP,
		Vector3.UP
	])
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals

	var arrow_mesh := ArrayMesh.new()
	arrow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = arrow_mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.albedo_color = Color(1.0, 1.0, 1.0, indicator_alpha)
		material_override = _material


func set_indicator_color(color: Color) -> void:
	if _material == null:
		_setup_arrow_mesh()
	var bright: Color = color.lerp(Color.WHITE, 0.3)
	_material.albedo_color = Color(bright.r, bright.g, bright.b, indicator_alpha)


func set_facing_direction(dir_xz: Vector3) -> void:
	var flat: Vector3 = Vector3(dir_xz.x, 0.0, dir_xz.z)
	if flat.length_squared() < 0.0001:
		return
	rotation.y = atan2(flat.x, flat.z)
