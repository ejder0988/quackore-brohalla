class_name AchievementToastUI
extends CanvasLayer

## Başarım açıldığında sağ üstte kayarak çıkan bildirim. Aynı anda gelenler sıraya alınır.

@export_range(0.5, 8.0, 0.1, "suffix:sn") var display_duration: float = 3.2
@export var top_margin: float = 96.0
@export var right_margin: float = 24.0

var _queue: Array[Dictionary] = []
var _showing: bool = false
var _panel: PanelContainer = null
var _style: StyleBoxFlat = null
var _cat_label: Label = null
var _title_label: Label = null
var _reward_label: Label = null


func _ready() -> void:
	layer = 112
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func push(ach: Dictionary) -> void:
	_queue.append(ach)
	if not _showing:
		_show_next()


func _show_next() -> void:
	if _queue.is_empty():
		_showing = false
		_panel.visible = false
		return
	_showing = true
	var ach: Dictionary = _queue.pop_front()
	var accent: Color = AchievementCatalog.get_category_color(String(ach["cat"]))
	_style.border_color = accent
	_cat_label.text = "BAŞARIM AÇILDI  •  %s" % String(ach["cat"]).to_upper()
	_cat_label.add_theme_color_override("font_color", accent)
	_title_label.text = String(ach["title"])
	_reward_label.text = "Kalıcı Ödül: %s" % AchievementCatalog.format_reward(int(ach["reward"]), float(ach["value"]))

	_panel.visible = true
	_panel.reset_size()
	var vp_w: float = get_viewport().get_visible_rect().size.x
	var shown_x: float = vp_w - _panel.size.x - right_margin
	var hidden_x: float = vp_w + 12.0
	_panel.position = Vector2(hidden_x, top_margin)
	_panel.modulate.a = 1.0

	if is_instance_valid(AudioManager) and AudioManager.has_method("play_round_end"):
		AudioManager.play_round_end()

	var tw: Tween = create_tween().set_ignore_time_scale(true)
	tw.tween_property(_panel, "position:x", shown_x, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(display_duration)
	tw.tween_property(_panel, "position:x", hidden_x, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(_show_next)


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(340.0, 0.0)
	_panel.visible = false
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.10, 0.11, 0.13, 0.90)
	_style.border_color = Color(1.0, 0.84, 0.30, 1.0)
	_style.border_width_left = 4
	_style.set_corner_radius_all(12)
	_style.shadow_color = Color(0.0, 0.0, 0.0, 0.4)
	_style.shadow_size = 16
	_style.set_content_margin_all(14)
	_style.content_margin_left = 18
	_panel.add_theme_stylebox_override("panel", _style)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(vbox)

	_cat_label = Label.new()
	_cat_label.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_cat_label)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", Color(0.97, 0.97, 0.99, 1.0))
	vbox.add_child(_title_label)

	_reward_label = Label.new()
	_reward_label.add_theme_font_size_override("font_size", 14)
	_reward_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6, 0.95))
	vbox.add_child(_reward_label)
