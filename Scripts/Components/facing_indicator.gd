class_name FacingIndicator
extends MeshInstance3D

## Birimin baktığı yönü gösteren yerdeki ok. pointers.png içindeki 16x16 ok frame'ini kullanır,
## beyaz doku takıma göre boyanır (oyuncu mavi, düşman kırmızı).

const POINTER_TEXTURE: Texture2D = preload("res://Sprites/pointers.png")

@export var show_indicator: bool = true:
	set(value):
		show_indicator = value
		visible = value

@export_group("Doku")
## pointers.png içindeki 16x16 ok bölgesi (piksel). Okun ucu dokunun üstüne bakmalı.
@export var arrow_region: Rect2 = Rect2(208, 32, 16, 16)

@export_group("Yerleşim")
## Okun merkezinin birim merkezinden uzaklığı.
@export var radius_offset: float = 0.62
## 16x16 ok bölgesinin dünya genişliği.
@export var arrow_size: float = 0.5

@export_group("Renk")
@export var player_color: Color = Color(0.25, 0.55, 1.0, 1.0)
@export var enemy_color: Color = Color(1.0, 0.2, 0.2, 1.0)
@export var indicator_alpha: float = 0.9


func _ready() -> void:
	_setup_arrow_mesh()
	visible = show_indicator


func _setup_arrow_mesh() -> void:
	mesh = FactionRing.get_or_create_ground_quad(
		arrow_region, POINTER_TEXTURE.get_size(), arrow_size, true, radius_offset + arrow_size * 0.25)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if material_override == null:
		_apply_team_color()


## Renk takıma göre belirlenir (oyuncu mavi / düşman kırmızı); parametre geriye uyumluluk için tutulur.
func set_indicator_color(_color: Color) -> void:
	if mesh == null:
		_setup_arrow_mesh()
	_apply_team_color()


func _apply_team_color() -> void:
	var is_player: bool = false
	var owner_node: Node = get_parent()
	if owner_node != null and owner_node.has_method("get_faction_id"):
		is_player = int(owner_node.call("get_faction_id")) == SquadManager.PLAYER_FACTION_ID
	var col: Color = player_color if is_player else enemy_color
	col.a = indicator_alpha
	material_override = FactionRing.get_shared_material(POINTER_TEXTURE, col)


func set_facing_direction(dir_xz: Vector3) -> void:
	var flat: Vector3 = Vector3(dir_xz.x, 0.0, dir_xz.z)
	if flat.length_squared() < 0.0001:
		return
	rotation.y = atan2(flat.x, flat.z)
