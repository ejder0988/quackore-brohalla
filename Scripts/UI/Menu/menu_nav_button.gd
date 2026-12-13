class_name MenuNavButton
extends Button

## Ana menünün sol altındaki yazı butonu. Üzerine gelince soldaki piksel işaret (Marker)
## kayarak belirir ve buton hafifçe sağa itilir. Klavye odağı da aynı efekti verir.

@export var marker_color: Color = Color(1.0, 0.82, 0.29, 1.0)
## Hover'da marker'ın kayacağı mesafe.
@export_range(0.0, 40.0, 1.0) var marker_slide: float = 14.0
@export_range(0.02, 0.5, 0.01, "suffix:sn") var anim_time: float = 0.12
@export var play_hover_sound: bool = true

@onready var _marker: Control = get_node_or_null("Marker") as Control

var _tween: Tween = null
var _highlighted: bool = false


func _ready() -> void:
	mouse_entered.connect(_set_highlight.bind(true, true))
	mouse_exited.connect(func() -> void:
		if not has_focus():
			_set_highlight(false, false)
	)
	focus_entered.connect(_set_highlight.bind(true, false))
	focus_exited.connect(_set_highlight.bind(false, false))
	pressed.connect(func() -> void:
		if is_instance_valid(AudioManager):
			AudioManager.play_card_select()
	)
	if _marker != null:
		_marker.modulate = Color(marker_color, 0.0)
	resized.connect(_place_marker)
	_place_marker()


func _place_marker() -> void:
	if _marker == null:
		return
	_marker.position.y = (size.y - _marker.size.y) * 0.5
	if not _highlighted:
		_marker.position.x = 0.0


func _set_highlight(on: bool, with_sound: bool) -> void:
	if _highlighted == on:
		return
	_highlighted = on
	if on and with_sound and play_hover_sound and is_instance_valid(AudioManager) and is_visible_in_tree():
		AudioManager.play_card_hover()
	if _marker == null:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_tween.tween_property(_marker, "modulate:a", 1.0 if on else 0.0, anim_time)
	_tween.tween_property(_marker, "position:x", marker_slide if on else 0.0, anim_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
