class_name ProgressionHUD
extends CanvasLayer

var _label: Label = null
var _panel: PanelContainer = null


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func update_display(level: int, recruits: int, required: int, class_name_text: String) -> void:
	if _label == null:
		return
	_label.text = "Seviye: %d  |  Asker Hedefi: %d / %d  |  Sınıf: %s" % [
		level,
		recruits,
		required,
		class_name_text
	]


func set_hud_visible(should_show: bool) -> void:
	visible = should_show


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "HUDMargin"
	margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 16)
	add_child(margin)

	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.13, 0.78)
	style.border_color = Color(0.28, 0.74, 0.96, 0.70)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", style)
	margin.add_child(_panel)

	_label = Label.new()
	_label.text = "Seviye: 1  |  Asker Hedefi: 0 / 1  |  Sınıf: Normal"
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0, 1.0))
	_panel.add_child(_label)
