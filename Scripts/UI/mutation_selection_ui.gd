class_name MutationSelectionUI
extends CanvasLayer

signal mutation_chosen(mutation: Dictionary)

var _root_control: Control = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _cards_container: HBoxContainer = null
var _is_open: bool = false


func _ready() -> void:
	layer = 105
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func show_mutations(
	title: String,
	subtitle: String,
	cards: Array[Dictionary]
) -> void:
	_is_open = true
	visible = true

	if _title_label != null:
		_title_label.text = title
	if _subtitle_label != null:
		_subtitle_label.text = subtitle

	_rebuild_cards(cards)


func hide_selection() -> void:
	_is_open = false
	visible = false


func is_open() -> bool:
	return _is_open


func _build_ui() -> void:
	_root_control = Control.new()
	_root_control.name = "MutationSelectionRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root_control)

	var backdrop := ColorRect.new()
	backdrop.name = "DimBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.05, 0.04, 0.10, 0.78)
	_root_control.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(920.0, 440.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.11, 0.10, 0.18, 0.96)
	panel_style.border_color = Color(0.96, 0.80, 0.22, 0.82)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 16)
	panel.add_child(main_vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 30)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.65, 1.0))
	main_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.add_theme_font_size_override("font_size", 16)
	_subtitle_label.add_theme_color_override("font_color", Color(0.80, 0.82, 0.92, 1.0))
	main_vbox.add_child(_subtitle_label)

	_cards_container = HBoxContainer.new()
	_cards_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_container.add_theme_constant_override("separation", 20)
	_cards_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(_cards_container)


func _rebuild_cards(cards: Array[Dictionary]) -> void:
	if _cards_container == null:
		return
	for child: Node in _cards_container.get_children():
		child.queue_free()

	for card_data: Dictionary in cards:
		var card: PanelContainer = _create_mutation_card(card_data)
		_cards_container.add_child(card)


func _create_mutation_card(data: Dictionary) -> PanelContainer:
	var accent: Color = data.get("accent", Color(0.96, 0.80, 0.24, 1.0)) as Color
	var title: String = String(data.get("title", "Mutasyon"))
	var tag: String = String(data.get("tag", "GÜÇLENDİRME"))
	var desc: String = String(data.get("description", ""))
	var stat_text: String = String(data.get("stat_text", ""))

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(265.0, 290.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.15, 0.14, 0.23, 0.96)
	card_style.border_color = accent
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(10)
	card_style.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", card_style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var tag_label := Label.new()
	tag_label.text = tag.to_upper()
	tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_label.add_theme_font_size_override("font_size", 12)
	tag_label.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.35))
	vbox.add_child(tag_label)

	var title_label := Label.new()
	title_label.text = title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_size_override("font_size", 22)
	title_label.add_theme_color_override("font_color", accent)
	vbox.add_child(title_label)

	var stat_label := Label.new()
	stat_label.text = stat_text
	stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stat_label.add_theme_font_size_override("font_size", 18)
	stat_label.add_theme_color_override("font_color", Color(0.98, 0.98, 1.0, 1.0))
	vbox.add_child(stat_label)

	var desc_label := Label.new()
	desc_label.text = desc
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_label.add_theme_font_size_override("font_size", 14)
	desc_label.add_theme_color_override("font_color", Color(0.80, 0.84, 0.92, 1.0))
	vbox.add_child(desc_label)

	var select_btn := Button.new()
	select_btn.text = "Mutasyonu Al"
	select_btn.custom_minimum_size = Vector2(0.0, 42.0)
	select_btn.add_theme_font_size_override("font_size", 16)
	var btn_style := StyleBoxFlat.new()
	btn_style.bg_color = accent.darkened(0.32)
	btn_style.border_color = accent
	btn_style.set_border_width_all(1)
	btn_style.set_corner_radius_all(6)
	select_btn.add_theme_stylebox_override("normal", btn_style)
	var btn_hover := btn_style.duplicate() as StyleBoxFlat
	btn_hover.bg_color = accent.darkened(0.10)
	select_btn.add_theme_stylebox_override("hover", btn_hover)
	select_btn.pressed.connect(_on_card_selected.bind(data))
	vbox.add_child(select_btn)

	return card


func _on_card_selected(data: Dictionary) -> void:
	if not _is_open:
		return
	hide_selection()
	mutation_chosen.emit(data)
