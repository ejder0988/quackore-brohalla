class_name GameOverUI
extends CanvasLayer

signal restart_requested()
signal main_menu_requested()

var _root: Control = null
var _backdrop: ColorRect = null
var _vbox: VBoxContainer = null
var _title_label: Label = null
var _restart_btn: Button = null
var _hint_label: Label = null
var _open_tween: Tween = null
var _is_open: bool = false


func _ready() -> void:
	layer = 108
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func show_game_over() -> void:
	if _is_open:
		return
	_is_open = true
	visible = true

	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()

	_backdrop.color = Color(0.06, 0.07, 0.09, 0.0)
	_vbox.modulate = Color(1.0, 1.0, 1.0, 0.0)

	_open_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_open_tween.tween_property(_backdrop, "color:a", 0.42, 0.85) \
		.set_delay(0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_vbox, "modulate:a", 1.0, 0.70) \
		.set_delay(0.55).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


func hide_game_over() -> void:
	_is_open = false
	visible = false
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
		_open_tween = null


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "GameOverRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.06, 0.07, 0.09, 0.0)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	_vbox = VBoxContainer.new()
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.add_theme_constant_override("separation", 18)
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_vbox)

	_title_label = Label.new()
	_title_label.text = "YENİDEN BAŞLA"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 42)
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.96))
	_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	_title_label.add_theme_constant_override("shadow_offset_y", 3)
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_title_label)

	_restart_btn = Button.new()
	_restart_btn.text = "Yeniden Başla"
	_restart_btn.custom_minimum_size = Vector2(230.0, 52.0)
	_restart_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_restart_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_restart_btn.add_theme_font_size_override("font_size", 20)
	_restart_btn.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.96))

	var btn_style := StyleBoxFlat.new()
	btn_style.bg_color = Color(0.22, 0.23, 0.26, 0.68)
	btn_style.border_color = Color(1.0, 1.0, 1.0, 0.28)
	btn_style.set_border_width_all(1)
	btn_style.set_corner_radius_all(14)
	btn_style.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	btn_style.shadow_size = 14
	btn_style.shadow_offset = Vector2(0.0, 6.0)
	_restart_btn.add_theme_stylebox_override("normal", btn_style)

	var btn_hover := btn_style.duplicate() as StyleBoxFlat
	btn_hover.bg_color = Color(0.30, 0.32, 0.36, 0.84)
	btn_hover.border_color = Color(1.0, 1.0, 1.0, 0.65)
	_restart_btn.add_theme_stylebox_override("hover", btn_hover)

	var btn_pressed := btn_style.duplicate() as StyleBoxFlat
	btn_pressed.bg_color = Color(0.16, 0.17, 0.20, 0.90)
	_restart_btn.add_theme_stylebox_override("pressed", btn_pressed)

	_restart_btn.pressed.connect(func() -> void:
		restart_requested.emit()
	)
	_vbox.add_child(_restart_btn)

	var menu_btn: Button = _restart_btn.duplicate(0) as Button  # 0: sinyal bağlantıları kopyalanmaz
	menu_btn.text = "Ana Menü"
	menu_btn.pressed.connect(func() -> void:
		main_menu_requested.emit()
	)
	_vbox.add_child(menu_btn)

	_hint_label = Label.new()
	_hint_label.text = "Ctrl + R"
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 14)
	_hint_label.add_theme_color_override("font_color", Color(0.78, 0.80, 0.85, 0.72))
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_hint_label)
