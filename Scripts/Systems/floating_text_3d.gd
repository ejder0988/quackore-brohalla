class_name FloatingText3D
extends RefCounted

## Dünyada yükselip sönen kısa geri bildirim yazısı ("+1 ♥", "+1 ASKER" ...).

const FONT: Font = preload("res://Fonts/ka1.ttf")
const MAX_ACTIVE: int = 24

static var _active: Array[Label3D] = []


static func spawn(
	parent: Node,
	world_pos: Vector3,
	text: String,
	color: Color,
	font_size: int = 42,
	rise: float = 0.9,
	duration: float = 0.85
) -> Label3D:
	if not is_instance_valid(parent):
		return null

	var i: int = _active.size() - 1
	while i >= 0:
		if not is_instance_valid(_active[i]):
			_active.remove_at(i)
		i -= 1
	while _active.size() >= MAX_ACTIVE:
		var oldest: Label3D = _active.pop_front() as Label3D
		if is_instance_valid(oldest):
			oldest.queue_free()

	var label := Label3D.new()
	label.text = text
	label.font = FONT
	label.font_size = font_size
	label.outline_size = 12
	label.modulate = color
	label.outline_modulate = Color(0.05, 0.03, 0.06, 1.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.pixel_size = 0.0065
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.render_priority = 20
	label.outline_render_priority = 19
	label.layers = 2
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)
	label.global_position = world_pos
	label.scale = Vector3.ONE * 0.35
	_active.append(label)

	var drift := Vector3(randf_range(-0.18, 0.18), rise, 0.0)
	var tw: Tween = label.create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "scale", Vector3.ONE * 1.18, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "global_position", world_pos + drift, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "scale", Vector3.ONE, 0.10).set_delay(0.12)
	tw.tween_property(label, "modulate:a", 0.0, duration * 0.5).set_delay(duration * 0.5)
	tw.tween_property(label, "outline_modulate:a", 0.0, duration * 0.5).set_delay(duration * 0.5)
	tw.chain().tween_callback(label.queue_free)
	return label
