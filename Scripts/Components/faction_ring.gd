class_name FactionRing
extends MeshInstance3D

## Birimin ayağının altındaki konum işaretçisi. pointers.png içinden sınıfa göre frame seçer
## (SMALL / MEDIUM / KING / LARGE) ve beyaz dokuyu takıma göre boyar (oyuncu mavi, düşman kırmızı).

const POINTER_TEXTURE: Texture2D = preload("res://Sprites/pointers.png")

static var _shared_quad_meshes: Dictionary = {}
static var _shared_materials: Dictionary = {}

@export_group("Doku")
## pointers.png içindeki SMALL frame bölgesi (piksel).
@export var small_region: Rect2 = Rect2(16, 16, 32, 32)
## pointers.png içindeki MEDIUM (kaslı) frame bölgesi (piksel).
@export var medium_region: Rect2 = Rect2(64, 16, 32, 32)
## pointers.png içindeki KING frame bölgesi (piksel).
@export var king_region: Rect2 = Rect2(112, 16, 32, 32)
## pointers.png içindeki LARGE frame bölgesi (piksel).
@export var large_region: Rect2 = Rect2(160, 16, 32, 32)

@export_group("Boyut")
## Normal birimde işaretçinin dünya genişliği.
@export var marker_size: float = 0.95
## Lider / kontrol edilen birimde işaretçinin dünya genişliği.
@export var leader_marker_size: float = 1.3

@export_group("Renk")
## Oyuncu fraksiyonu rengi (beyaz doku bu renkle boyanır).
@export var player_color: Color = Color(0.25, 0.55, 1.0, 1.0)
## Düşman (tarafsız + rakip) rengi.
@export var enemy_color: Color = Color(1.0, 0.2, 0.2, 1.0)
@export var ring_alpha: float = 0.85

var _pulse_tween: Tween = null
var _base_scale: Vector3 = Vector3.ONE
var _is_leader_style: bool = false
var _class_type: int = UnitClassProfile.UnitClassType.SMALL
var _glow_color: Color = Color.WHITE
var _glow_amount: float = 0.0
var _glow_material: StandardMaterial3D = null
var _initialized: bool = false


func _ready() -> void:
	_setup_ring()


func _setup_ring() -> void:
	var owner_node: Node = get_parent()
	if owner_node != null and owner_node.has_method("get_class_type"):
		_class_type = int(owner_node.call("get_class_type"))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_base_scale = Vector3.ONE
	scale = _base_scale
	_initialized = true
	_rebuild_mesh()
	_apply_material_color()


func set_leader_style(is_leader: bool) -> void:
	_is_leader_style = is_leader
	if not _initialized:
		_setup_ring()
	else:
		_rebuild_mesh()
		_apply_material_color()


## Sınıf tipine göre frame değiştirir (UnitClassProfile.UnitClassType).
func set_class_type(class_type: int) -> void:
	_class_type = class_type
	if not _initialized:
		_setup_ring()
	else:
		_rebuild_mesh()


## Renk takıma göre belirlenir (oyuncu mavi / düşman kırmızı); parametre geriye uyumluluk için tutulur.
func set_faction_color(_color: Color) -> void:
	_glow_amount = 0.0
	if not _initialized:
		_setup_ring()
	else:
		_apply_material_color()


## Evrim parıltısı gibi geçici renk karışımı. amount = 0 normale döner.
func set_glow(glow_color: Color, amount: float) -> void:
	_glow_color = glow_color
	_glow_amount = clampf(amount, 0.0, 1.0)
	_apply_material_color()


func play_pulse() -> void:
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()

	scale = Vector3(_base_scale.x * 1.45, _base_scale.y, _base_scale.z * 1.45)
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(self, "scale", _base_scale, 0.28) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _get_region() -> Rect2:
	match _class_type:
		UnitClassProfile.UnitClassType.MEDIUM:
			return medium_region
		UnitClassProfile.UnitClassType.KING:
			return king_region
		UnitClassProfile.UnitClassType.LARGE:
			return large_region
		_:
			return small_region


func _rebuild_mesh() -> void:
	var size: float = leader_marker_size if _is_leader_style else marker_size
	mesh = get_or_create_ground_quad(_get_region(), POINTER_TEXTURE.get_size(), size, false)


func _is_player_team() -> bool:
	var owner_node: Node = get_parent()
	if owner_node != null and owner_node.has_method("get_faction_id"):
		return int(owner_node.call("get_faction_id")) == SquadManager.PLAYER_FACTION_ID
	return false


func _apply_material_color() -> void:
	var team: Color = player_color if _is_player_team() else enemy_color
	var final_col: Color = team
	if _is_leader_style:
		final_col = team.lerp(Color.WHITE, 0.15)
		final_col.a = minf(1.0, ring_alpha + 0.1)
	else:
		final_col.a = ring_alpha
	if _glow_amount > 0.0:
		var glow: Color = final_col.lerp(_glow_color, _glow_amount)
		glow.a = final_col.a
		if _glow_material == null:
			_glow_material = create_marker_material(POINTER_TEXTURE, glow)
		_glow_material.albedo_color = glow
		material_override = _glow_material
		return
	material_override = get_shared_material(POINTER_TEXTURE, final_col)


## Yere yatık (XZ düzleminde) dokulu quad. forward_is_up: dokunun üstü +Z'ye bakar
## (yön oku için); aksi halde dokunun üstü -Z'ye bakar (kamera arkadan bakarken düz görünür).
static func get_or_create_ground_quad(region: Rect2, tex_size: Vector2, size: float, forward_is_up: bool, center_z: float = 0.0) -> ArrayMesh:
	var key: String = "%s_%.3f_%s_%.3f" % [str(region), size, str(forward_is_up), center_z]
	if _shared_quad_meshes.has(key):
		return _shared_quad_meshes[key] as ArrayMesh

	var h: float = size * 0.5
	var u0: float = region.position.x / tex_size.x
	var v0: float = region.position.y / tex_size.y
	var u1: float = region.end.x / tex_size.x
	var v1: float = region.end.y / tex_size.y

	# Dokunun üst kenarının (v0) dünya Z'si
	var top_z: float = center_z + h if forward_is_up else center_z - h
	var bot_z: float = center_z - h if forward_is_up else center_z + h
	var left_x: float = h if forward_is_up else -h
	var right_x: float = -h if forward_is_up else h

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var tl := Vector3(left_x, 0.0, top_z)
	var tr := Vector3(right_x, 0.0, top_z)
	var bl := Vector3(left_x, 0.0, bot_z)
	var br := Vector3(right_x, 0.0, bot_z)
	st.set_uv(Vector2(u0, v0)); st.add_vertex(tl)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(tr)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(br)
	st.set_uv(Vector2(u0, v0)); st.add_vertex(tl)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(br)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(bl)

	var quad: ArrayMesh = st.commit()
	_shared_quad_meshes[key] = quad
	return quad


static func create_marker_material(tex: Texture2D, col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture = tex
	mat.albedo_color = col
	return mat


static func get_shared_material(tex: Texture2D, col: Color) -> StandardMaterial3D:
	var key: String = "%d_%.3f_%.3f_%.3f_%.3f" % [tex.get_instance_id(), col.r, col.g, col.b, col.a]
	if _shared_materials.has(key):
		return _shared_materials[key] as StandardMaterial3D
	var mat: StandardMaterial3D = create_marker_material(tex, col)
	_shared_materials[key] = mat
	return mat
