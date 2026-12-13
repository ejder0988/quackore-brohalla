class_name MutationSelectionUI
extends CanvasLayer

signal upgrade_card_chosen(card: UpgradeCardData)

const CARD_SIZE: Vector2 = Vector2(236.0, 316.0)
## Cards.png kartları (47x80 piksel) bu tam sayı katıyla, filtresiz (pixel-perfect) büyütülür.
const CARD_ART_SCALE: float = 4.0
const CARD_ART_HOVER_TINT: Color = Color(1.12, 1.12, 1.12, 1.0)
const BUFF_TEXT_COLOR: Color = Color(0.50, 0.96, 0.66, 1.0)
const NERF_TEXT_COLOR: Color = Color(1.0, 0.44, 0.48, 1.0)

const CARD_BG_NORMAL: Color = Color(0.20, 0.21, 0.24, 0.60)
const CARD_BG_HOVER: Color = Color(0.28, 0.30, 0.34, 0.76)
const CARD_BORDER_NORMAL: Color = Color(1.0, 1.0, 1.0, 0.20)
const CARD_BORDER_HOVER: Color = Color(1.0, 1.0, 1.0, 0.62)
const CARD_BORDER_SELECTED: Color = Color(1.0, 1.0, 1.0, 0.92)

var _root_control: Control = null
var _backdrop: ColorRect = null
var _header_slot: Control = null
var _title_label: Label = null
var _cards_container: HBoxContainer = null

var _card_panels: Array[PanelContainer] = []
var _card_styles: Array[StyleBoxFlat] = []
var _card_is_art: Array[bool] = []
var _card_hover_tweens: Dictionary = {}
var _open_tween: Tween = null
var _close_tween: Tween = null

var _is_open: bool = false
var _input_unlocked: bool = false
var _is_closing: bool = false


func _ready() -> void:
	layer = 105
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func show_upgrade_cards(
	title: String,
	_subtitle: String,
	cards: Array[UpgradeCardData]
) -> void:
	_kill_active_tweens()
	_is_open = true
	_is_closing = false
	_input_unlocked = false
	visible = true

	if _title_label != null:
		_title_label.text = title

	_rebuild_upgrade_cards(cards)
	_play_open_animation()


func hide_selection() -> void:
	_kill_active_tweens()
	_is_open = false
	_is_closing = false
	_input_unlocked = false
	visible = false


func is_open() -> bool:
	return _is_open


func _build_ui() -> void:
	_root_control = Control.new()
	_root_control.name = "ModernCardSelectionRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root_control)

	_backdrop = ColorRect.new()
	_backdrop.name = "FrostedBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.08, 0.09, 0.11, 0.0)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_control.add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(center)

	var main_vbox := VBoxContainer.new()
	main_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	main_vbox.add_theme_constant_override("separation", 30)
	main_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(main_vbox)

	_header_slot = Control.new()
	_header_slot.custom_minimum_size = Vector2(760.0, 44.0)
	_header_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(_header_slot)

	_title_label = Label.new()
	_title_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 26)
	_title_label.add_theme_color_override("font_color", Color(0.94, 0.95, 0.97, 0.92))
	_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.40))
	_title_label.add_theme_constant_override("shadow_offset_y", 2)
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_slot.add_child(_title_label)

	_cards_container = HBoxContainer.new()
	_cards_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_container.add_theme_constant_override("separation", 24)
	_cards_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(_cards_container)


func _rebuild_upgrade_cards(cards: Array[UpgradeCardData]) -> void:
	_card_panels.clear()
	_card_styles.clear()
	_card_is_art.clear()
	_card_hover_tweens.clear()

	if _cards_container == null:
		return
	for child: Node in _cards_container.get_children():
		child.queue_free()

	var idx: int = 0
	for card_data: UpgradeCardData in cards:
		if card_data == null:
			continue
		var slot: Control = _create_card_slot(card_data, idx)
		_cards_container.add_child(slot)
		idx += 1


## Cards.png kartı: kartın resmi olduğu gibi (düz) gösterilir; çerçeve/yazı eklenmez.
func _create_art_card_slot(data: UpgradeCardData, card_idx: int) -> Control:
	var art_size: Vector2 = data.card_art.get_size() * CARD_ART_SCALE

	var slot := Control.new()
	slot.custom_minimum_size = art_size
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var card := PanelContainer.new()
	card.position = Vector2.ZERO
	card.size = art_size
	card.custom_minimum_size = art_size
	card.pivot_offset = art_size * 0.5
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_text = data.title

	# Tween kodu stil bekliyor; görünmez bir stil verilir (resmin arkasına bir şey çizilmez).
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	card_style.border_color = Color(0.0, 0.0, 0.0, 0.0)
	card.add_theme_stylebox_override("panel", card_style)
	slot.add_child(card)

	var art := TextureRect.new()
	art.texture = data.card_art
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = art_size
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(art)

	card.mouse_entered.connect(_on_card_hover.bind(card_idx, true))
	card.mouse_exited.connect(_on_card_hover.bind(card_idx, false))
	card.gui_input.connect(_on_card_gui_input.bind(card_idx, data))

	_card_panels.append(card)
	_card_styles.append(card_style)
	_card_is_art.append(true)
	return slot


func _create_card_slot(data: UpgradeCardData, card_idx: int) -> Control:
	if data.card_art != null:
		return _create_art_card_slot(data, card_idx)

	# Dış sabit slot: HBoxContainer yerleşimini korurken iç paneli pürüzsüz animasyonla oynatır.
	var slot := Control.new()
	slot.custom_minimum_size = CARD_SIZE
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var card := PanelContainer.new()
	card.position = Vector2.ZERO
	card.size = CARD_SIZE
	card.custom_minimum_size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var card_style := _make_frosted_card_style()
	card.add_theme_stylebox_override("panel", card_style)
	slot.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vbox)

	# Üstte opsiyonel özel ikon varsa göster
	if data.icon != null:
		var top_icon := TextureRect.new()
		top_icon.texture = data.icon
		top_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		top_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		top_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top_icon.custom_minimum_size = Vector2(52.0, 52.0)
		top_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		top_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(top_icon)

	# Yalnızca ikon + değer satırları (açıklama metni yok!)
	var effects_box := VBoxContainer.new()
	effects_box.alignment = BoxContainer.ALIGNMENT_CENTER
	effects_box.add_theme_constant_override("separation", 14)
	effects_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	effects_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(effects_box)

	for entry: CardEffectEntry in data.effects:
		if entry == null:
			continue
		var row: PanelContainer = _create_effect_pill(entry)
		effects_box.add_child(row)

	# İnce alt etkileşim çizgisi (modern minimal dokunuş)
	var accent_bar := ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(46.0, 3.0)
	accent_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	accent_bar.color = Color(1.0, 1.0, 1.0, 0.24)
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(accent_bar)

	card.mouse_entered.connect(_on_card_hover.bind(card_idx, true))
	card.mouse_exited.connect(_on_card_hover.bind(card_idx, false))
	card.gui_input.connect(_on_card_gui_input.bind(card_idx, data))

	_card_panels.append(card)
	_card_styles.append(card_style)
	_card_is_art.append(false)
	return slot


func _create_effect_pill(entry: CardEffectEntry) -> PanelContainer:
	var is_neg: bool = entry.is_negative_effect()

	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = Color(0.14, 0.15, 0.18, 0.56)
	pill_style.border_color = Color(1.0, 0.44, 0.48, 0.34) if is_neg else Color(0.50, 0.96, 0.66, 0.30)
	pill_style.set_border_width_all(1)
	pill_style.set_corner_radius_all(12)
	pill_style.content_margin_left = 14.0
	pill_style.content_margin_right = 14.0
	pill_style.content_margin_top = 10.0
	pill_style.content_margin_bottom = 10.0
	pill.add_theme_stylebox_override("panel", pill_style)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 14)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(hbox)

	var icon_tex: Texture2D = entry.get_effective_icon()
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(40.0, 40.0)
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(icon_rect)

	var val_label := Label.new()
	val_label.text = entry.get_value_text()
	val_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_label.add_theme_font_size_override("font_size", 28)
	val_label.add_theme_color_override("font_color", NERF_TEXT_COLOR if is_neg else BUFF_TEXT_COLOR)
	val_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.38))
	val_label.add_theme_constant_override("shadow_offset_y", 2)
	val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(val_label)

	return pill


func _make_frosted_card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = CARD_BG_NORMAL
	style.border_color = CARD_BORDER_NORMAL
	style.set_border_width_all(1)
	style.set_corner_radius_all(18)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	style.shadow_size = 20
	style.shadow_offset = Vector2(0.0, 8.0)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 22.0
	style.content_margin_bottom = 20.0
	return style


func _play_open_animation() -> void:
	_backdrop.color = Color(0.08, 0.09, 0.11, 0.0)
	_title_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_title_label.position = Vector2(0.0, -18.0)

	for card: PanelContainer in _card_panels:
		card.modulate = Color(1.0, 1.0, 1.0, 0.0)
		card.position = Vector2(0.0, 56.0)
		card.scale = Vector2(0.88, 0.88)

	_open_tween = create_tween().set_parallel(true)
	_open_tween.tween_property(_backdrop, "color:a", 0.44, 0.52) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_title_label, "modulate:a", 1.0, 0.48) \
		.set_delay(0.08).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_title_label, "position:y", 0.0, 0.52) \
		.set_delay(0.08).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	for i: int in range(_card_panels.size()):
		var card: PanelContainer = _card_panels[i]
		var delay_s: float = 0.12 + float(i) * 0.095
		_open_tween.tween_property(card, "modulate:a", 1.0, 0.56) \
			.set_delay(delay_s).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_open_tween.tween_property(card, "position:y", 0.0, 0.64) \
			.set_delay(delay_s).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_open_tween.tween_property(card, "scale", Vector2.ONE, 0.62) \
			.set_delay(delay_s).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	# Savaş esnasındaki yanlış tıklamaları önlemek için kısa bekleme sonrası etkileşimi aç.
	_open_tween.tween_callback(func() -> void:
		if _is_open and not _is_closing:
			_input_unlocked = true
	).set_delay(0.42)


func _on_card_hover(card_idx: int, hovered: bool) -> void:
	if not _is_open or _is_closing or not _input_unlocked:
		return
	if card_idx < 0 or card_idx >= _card_panels.size():
		return

	var card: PanelContainer = _card_panels[card_idx]
	var style: StyleBoxFlat = _card_styles[card_idx]
	if _card_hover_tweens.has(card_idx):
		var old_tw: Tween = _card_hover_tweens[card_idx] as Tween
		if old_tw != null and old_tw.is_valid():
			old_tw.kill()

	var tw: Tween = create_tween().set_parallel(true)
	_card_hover_tweens[card_idx] = tw
	var target_scale: Vector2 = Vector2(1.055, 1.055) if hovered else Vector2.ONE
	var target_y: float = -10.0 if hovered else 0.0
	var target_bg: Color = CARD_BG_HOVER if hovered else CARD_BG_NORMAL
	var target_border: Color = CARD_BORDER_HOVER if hovered else CARD_BORDER_NORMAL

	tw.tween_property(card, "scale", target_scale, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "position:y", target_y, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _card_is_art[card_idx]:
		# Resimli kartta arka plan yok: hafif parlatma ile vurgulanır.
		tw.tween_property(card, "modulate", CARD_ART_HOVER_TINT if hovered else Color.WHITE, 0.18) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return
	tw.tween_property(style, "bg_color", target_bg, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(style, "border_color", target_border, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_card_gui_input(event: InputEvent, card_idx: int, data: UpgradeCardData) -> void:
	if not _is_open or _is_closing or not _input_unlocked:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_play_select_and_close(card_idx, data)


func _play_select_and_close(selected_idx: int, data: UpgradeCardData) -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_card_select()
	_is_closing = true
	_input_unlocked = false
	_kill_hover_tweens()

	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()

	_close_tween = create_tween().set_parallel(true)
	_close_tween.tween_property(_title_label, "modulate:a", 0.0, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	for i: int in range(_card_panels.size()):
		var card: PanelContainer = _card_panels[i]
		var style: StyleBoxFlat = _card_styles[i]
		if i == selected_idx:
			if not _card_is_art[i]:
				_close_tween.tween_property(style, "border_color", CARD_BORDER_SELECTED, 0.14)
			_close_tween.tween_property(card, "scale", Vector2(1.09, 1.09), 0.18) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_close_tween.tween_property(card, "modulate:a", 0.0, 0.24) \
				.set_delay(0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			_close_tween.tween_property(card, "position:y", -24.0, 0.24) \
				.set_delay(0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		else:
			_close_tween.tween_property(card, "modulate:a", 0.0, 0.22) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			_close_tween.tween_property(card, "position:y", 32.0, 0.24) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			_close_tween.tween_property(card, "scale", Vector2(0.92, 0.92), 0.24) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	_close_tween.tween_property(_backdrop, "color:a", 0.0, 0.28) \
		.set_delay(0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	_close_tween.chain().tween_callback(func() -> void:
		hide_selection()
		upgrade_card_chosen.emit(data)
	)


func _kill_hover_tweens() -> void:
	for k: Variant in _card_hover_tweens.keys():
		var tw: Tween = _card_hover_tweens[k] as Tween
		if tw != null and tw.is_valid():
			tw.kill()
	_card_hover_tweens.clear()


func _kill_active_tweens() -> void:
	_kill_hover_tweens()
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
		_open_tween = null
	if _close_tween != null and _close_tween.is_valid():
		_close_tween.kill()
		_close_tween = null
