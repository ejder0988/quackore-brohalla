class_name HealthBar3D
extends Node3D

@export var bar_width_px: int = 24
@export var bar_height_px: int = 4
@export var pixel_size: float = 0.038
@export var hide_when_full: bool = true

var _sprite: Sprite3D = null
var _image: Image = null
var _texture: ImageTexture = null
var _accent_color: Color = Color(0.28, 0.9, 0.35, 1.0)
var _use_custom_color: bool = false
var _last_filled_px: int = -1
var _last_fill_color: Color = Color(0.0, 0.0, 0.0, 0.0)


func _ready() -> void:
	if hide_when_full:
		visible = false
	else:
		_setup_bar()


func _setup_bar() -> void:
	if _sprite != null:
		return

	_image = Image.create_empty(bar_width_px, bar_height_px, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_image)

	_sprite = Sprite3D.new()
	_sprite.name = "BarSprite"
	_sprite.layers = 2
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.texture = _texture
	_sprite.pixel_size = pixel_size
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.shaded = false
	_sprite.no_depth_test = true
	_sprite.render_priority = 12
	add_child(_sprite)

	_redraw(1.0)


func set_bar_color(color: Color) -> void:
	_accent_color = color
	_use_custom_color = true


func update_health(current_hp: float, max_hp: float) -> void:
	var ratio: float = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
	if ratio <= 0.0 or (hide_when_full and ratio >= 0.999):
		visible = false
		return

	if _sprite == null:
		_setup_bar()

	visible = true
	_redraw(ratio)


func _redraw(ratio: float) -> void:
	var fill_color: Color = _resolve_fill_color(ratio)
	var inner_width: int = maxi(1, bar_width_px - 2)
	var filled_px: int = clampi(int(ceil(float(inner_width) * ratio)), 0, inner_width)

	if filled_px == _last_filled_px and fill_color == _last_fill_color:
		return
	_last_filled_px = filled_px
	_last_fill_color = fill_color

	var border_color := Color(0.06, 0.06, 0.08, 0.92)
	var bg_color := Color(0.18, 0.16, 0.2, 0.85)

	for y: int in range(bar_height_px):
		for x: int in range(bar_width_px):
			var is_border: bool = x == 0 or y == 0 or x == bar_width_px - 1 or y == bar_height_px - 1
			if is_border:
				_image.set_pixel(x, y, border_color)
			elif (x - 1) < filled_px:
				_image.set_pixel(x, y, fill_color)
			else:
				_image.set_pixel(x, y, bg_color)

	_texture.update(_image)


func _resolve_fill_color(ratio: float) -> Color:
	if _use_custom_color:
		return _accent_color if ratio > 0.3 else Color(0.95, 0.26, 0.22, 1.0)
	if ratio > 0.55:
		return Color(0.28, 0.9, 0.36, 1.0)
	if ratio > 0.28:
		return Color(0.96, 0.78, 0.2, 1.0)
	return Color(0.95, 0.25, 0.22, 1.0)
