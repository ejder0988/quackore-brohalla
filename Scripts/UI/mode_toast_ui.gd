extends CanvasLayer

## Q basılı tutularak mod değiştirildiğinde ekranın orta üstünde kısa süre
## "MODE: BIREYSEL" / "MODE: PIVOT" yazısını gösterip kaybolur.

const FONT: Font = preload("res://Fonts/ka1.ttf")

@export_group("Yazı")
@export var individual_text: String = "MODE: BIREYSEL"
@export var pivot_text: String = "MODE: PIVOT"
@export var font_size: int = 36
@export var individual_color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var pivot_color: Color = Color(1.0, 0.25, 0.25, 1.0)

@export_group("Yerleşim ve Süre")
## Ekranın üstünden aşağı mesafe (round sayacının altında kalsın).
@export var top_margin: float = 190.0
@export_range(0.2, 5.0, 0.1, "suffix:sn") var hold_time: float = 1.1
@export_range(0.05, 1.0, 0.05, "suffix:sn") var fade_in_time: float = 0.15
@export_range(0.05, 2.0, 0.05, "suffix:sn") var fade_out_time: float = 0.45

var _label: Label = null
var _tween: Tween = null


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_label.offset_top = top_margin
	_label.offset_bottom = top_margin + float(font_size) * 1.8
	_label.add_theme_font_override("font", FONT)
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	_label.add_theme_constant_override("outline_size", 7)
	_label.add_theme_constant_override("shadow_offset_x", 0)
	_label.add_theme_constant_override("shadow_offset_y", 4)
	_label.modulate.a = 0.0
	root.add_child(_label)


func show_mode(is_pivot: bool) -> void:
	if not is_instance_valid(_label):
		return
	_label.text = pivot_text if is_pivot else individual_text
	_label.add_theme_color_override("font_color", pivot_color if is_pivot else individual_color)
	_label.pivot_offset = _label.size * 0.5

	if _tween != null and _tween.is_valid():
		_tween.kill()
	_label.modulate.a = 0.0
	_label.scale = Vector2(1.25, 1.25)
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.set_parallel(true)
	_tween.tween_property(_label, "modulate:a", 1.0, fade_in_time)
	_tween.tween_property(_label, "scale", Vector2.ONE, fade_in_time * 1.6) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.set_parallel(false)
	_tween.tween_interval(hold_time)
	_tween.tween_property(_label, "modulate:a", 0.0, fade_out_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
