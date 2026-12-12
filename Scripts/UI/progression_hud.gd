class_name ProgressionHUD
extends CanvasLayer

var _label: Label = null
var _panel: PanelContainer = null
var _banner_panel: PanelContainer = null
var _banner_label: Label = null
var _banner_tween: Tween = null


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func update_display(
	level: int,
	recruits: int,
	required: int,
	class_name_text: String,
	room_name: String = "",
	mutation_count: int = 0,
	portals_open: bool = false,
	biome_name: String = ""
) -> void:
	if _label == null:
		return
	var goal_text: String = (
		"Çıkış Portalları Açık!"
		if portals_open
		else "Asker Hedefi: %d / %d" % [recruits, required]
	)
	var parts: Array[String] = []
	if not biome_name.is_empty():
		parts.append("Biyom: %s" % biome_name)
	parts.append_array([
		"Seviye: %d" % level,
		goal_text,
		"Sınıf: %s" % class_name_text
	])
	if not room_name.is_empty():
		parts.append("Oda: %s" % room_name)
	if mutation_count > 0:
		parts.append("Mutasyon: %d" % mutation_count)
	_label.text = "  |  ".join(parts)


func show_banner(text: String, accent: Color = Color(0.32, 0.88, 1.0, 1.0), duration: float = 3.2) -> void:
	if not is_instance_valid(_banner_panel) or not is_instance_valid(_banner_label):
		return
	_banner_label.text = text
	var style: StyleBoxFlat = _banner_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		style.border_color = accent

	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()

	_banner_panel.visible = true
	_banner_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_panel, "modulate:a", 1.0, 0.22) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(maxf(0.8, duration))
	_banner_tween.tween_property(_banner_panel, "modulate:a", 0.0, 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_banner_tween.tween_callback(func() -> void:
		if is_instance_valid(_banner_panel):
			_banner_panel.visible = false
	)


func set_hud_visible(should_show: bool) -> void:
	visible = should_show


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "HUDMargin"
	margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0, 1.0))
	_panel.add_child(_label)

	# Üst-orta bildirim şeridi ("Çıkış Portalları Açıldı!")
	var banner_holder := MarginContainer.new()
	banner_holder.name = "BannerHolder"
	banner_holder.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_holder.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner_holder.add_theme_constant_override("margin_top", 78)
	banner_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner_holder)

	_banner_panel = PanelContainer.new()
	_banner_panel.visible = false
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var banner_style := StyleBoxFlat.new()
	banner_style.bg_color = Color(0.06, 0.08, 0.14, 0.90)
	banner_style.border_color = Color(0.32, 0.88, 1.0, 0.92)
	banner_style.set_border_width_all(2)
	banner_style.set_corner_radius_all(10)
	banner_style.content_margin_left = 26.0
	banner_style.content_margin_right = 26.0
	banner_style.content_margin_top = 12.0
	banner_style.content_margin_bottom = 12.0
	_banner_panel.add_theme_stylebox_override("panel", banner_style)
	banner_holder.add_child(_banner_panel)

	_banner_label = Label.new()
	_banner_label.text = "Çıkış Portalları Açıldı!"
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_label.add_theme_font_size_override("font_size", 24)
	_banner_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84, 1.0))
	_banner_panel.add_child(_banner_label)
