class_name ClassSelectionUI
extends CanvasLayer

signal class_chosen(profile: UnitClassProfile)

const DEFAULT_CHARACTER_SHEET: Texture2D = preload("res://Sprites/Character/Sprite-0002.png")
const ICON_HP: Texture2D = preload("res://Resources/Icons/icon_hp.tres")
const ICON_DAMAGE: Texture2D = preload("res://Resources/Icons/icon_damage.tres")
const ICON_SPEED: Texture2D = preload("res://Resources/Icons/icon_speed.tres")
const ICON_DODGE: Texture2D = preload("res://Resources/Icons/icon_dodge.tres")
const ICON_SHIELD: Texture2D = preload("res://Resources/Icons/icon_shield.tres")
const ICON_INSTANT_DEATH: Texture2D = preload("res://Resources/Icons/icon_instant_death.tres")
const ICON_KING_RECRUIT: Texture2D = preload("res://Resources/Icons/icon_king_recruit.tres")
const ICON_COOLDOWN: Texture2D = preload("res://Resources/Icons/icon_cooldown.tres")

const CARD_SIZE: Vector2 = Vector2(236.0, 336.0)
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
var _unit_preview: CardUnitPreview = null

## Kartların altındaki asker önizlemesi. Boşsa Scenes/UI/card_unit_preview.tscn kullanılır.
@export var unit_preview_scene: PackedScene = null

var _card_panels: Array[PanelContainer] = []
var _card_styles: Array[StyleBoxFlat] = []
var _card_hover_tweens: Dictionary = {}
var _open_tween: Tween = null
var _close_tween: Tween = null

var _is_open: bool = false
var _input_unlocked: bool = false
var _is_closing: bool = false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	visible = false
	_build_ui()


func show_selection(
	next_level: int,
	profiles: Array[UnitClassProfile],
	preview_sheet: Texture2D = null,
	body_count: int = 15,
	unit_preview: Dictionary = {}
) -> void:
	_kill_active_tweens()
	if _unit_preview != null:
		_unit_preview.visible = not unit_preview.is_empty()
		if not unit_preview.is_empty():
			_unit_preview.apply(unit_preview)
			_unit_preview.play_enter(0, 0.2)
	_is_open = true
	_is_closing = false
	_input_unlocked = false
	visible = true

	if _title_label != null:
		_title_label.text = "EL %d  •  SINIF SEÇ" % next_level

	_rebuild_cards(profiles, preview_sheet if preview_sheet != null else DEFAULT_CHARACTER_SHEET, body_count)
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
	_root_control.name = "ModernClassSelectionRoot"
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
	_cards_container.add_theme_constant_override("separation", 22)
	_cards_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(_cards_container)

	# Kartların altında: evrimleşen askerin şu anki hali -> seçilecek sınıf (sahne: card_unit_preview.tscn).
	var preview_scene: PackedScene = unit_preview_scene
	if preview_scene == null:
		preview_scene = load("res://Scenes/UI/card_unit_preview.tscn") as PackedScene
	if preview_scene != null:
		_unit_preview = preview_scene.instantiate() as CardUnitPreview
		if _unit_preview != null:
			var spacer := Control.new()
			spacer.custom_minimum_size = Vector2(0.0, 40.0)
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			main_vbox.add_child(spacer)
			_unit_preview.name = "UnitPreview"
			_unit_preview.visible = false
			main_vbox.add_child(_unit_preview)


func _rebuild_cards(profiles: Array[UnitClassProfile], sheet: Texture2D, body_count: int) -> void:
	_card_panels.clear()
	_card_styles.clear()
	_card_hover_tweens.clear()

	if _cards_container == null:
		return
	for child: Node in _cards_container.get_children():
		child.queue_free()

	var idx: int = 0
	for profile: UnitClassProfile in profiles:
		if profile == null:
			continue
		var slot: Control = _create_class_card_slot(profile, sheet, body_count, idx)
		_cards_container.add_child(slot)
		idx += 1


func _create_class_card_slot(
	profile: UnitClassProfile,
	sheet: Texture2D,
	body_count: int,
	card_idx: int
) -> Control:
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
	vbox.add_theme_constant_override("separation", 16)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vbox)

	var name_label := Label.new()
	name_label.text = profile.display_name.to_upper()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 20)
	name_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.96))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(name_label)

	# Yarı şeffaf gri karakter önizleme çerçevesi
	var preview_frame := PanelContainer.new()
	preview_frame.custom_minimum_size = Vector2(108.0, 108.0)
	preview_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	preview_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var preview_style := StyleBoxFlat.new()
	preview_style.bg_color = Color(0.14, 0.15, 0.18, 0.52)
	preview_style.border_color = Color(1.0, 1.0, 1.0, 0.16)
	preview_style.set_border_width_all(1)
	preview_style.set_corner_radius_all(14)
	preview_style.set_content_margin_all(8)
	preview_frame.add_theme_stylebox_override("panel", preview_style)
	vbox.add_child(preview_frame)

	var tex_rect := TextureRect.new()
	tex_rect.texture = _build_preview_texture(profile, sheet, body_count)
	tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.custom_minimum_size = Vector2(88.0, 88.0)
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_frame.add_child(tex_rect)

	# Açıklama yok — sadece ikonlar + sayısal değerler (2x2 modern grid)
	var lvl_stats: UnitStats = profile.create_unit_stats(1)
	var dodge_pct: int = int(round(profile.get_effective_dodge_chance(1) * 100.0))
	var block_pct: int = int(round(profile.get_effective_auto_block_chance(1) * 100.0))
	var instadeath_pct: int = int(round(profile.get_effective_instant_death_chance(1) * 100.0))
	var king_recruit_pct: int = int(round(profile.get_effective_recruit_chance_bonus(1) * 100.0))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(grid)

	grid.add_child(_create_stat_chip(ICON_HP, _fmt_num(lvl_stats.max_hp)))
	grid.add_child(_create_stat_chip(ICON_DAMAGE, _fmt_num(lvl_stats.damage)))
	grid.add_child(_create_stat_chip(ICON_SPEED, _fmt_num(lvl_stats.move_speed)))
	if profile.can_block() and block_pct > 0:
		grid.add_child(_create_stat_chip(ICON_SHIELD, "%%%d" % block_pct))
	elif instadeath_pct > 0:
		grid.add_child(_create_stat_chip(ICON_INSTANT_DEATH, "%%%d" % instadeath_pct))
	elif king_recruit_pct > 0:
		var total_rec: int = mini(100, 25 + king_recruit_pct)
		grid.add_child(_create_stat_chip(ICON_KING_RECRUIT, "%%%d" % total_rec))
	elif dodge_pct > 0:
		grid.add_child(_create_stat_chip(ICON_DODGE, "%%%d" % dodge_pct))
	else:
		grid.add_child(_create_stat_chip(ICON_COOLDOWN, "%.2fs" % lvl_stats.attack_cooldown))

	var accent_bar := ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(46.0, 3.0)
	accent_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	accent_bar.color = Color(1.0, 1.0, 1.0, 0.24)
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(accent_bar)

	card.mouse_entered.connect(_on_card_hover.bind(card_idx, true))
	card.mouse_exited.connect(_on_card_hover.bind(card_idx, false))
	card.gui_input.connect(_on_card_gui_input.bind(card_idx, profile))

	_card_panels.append(card)
	_card_styles.append(card_style)
	return slot


func _create_stat_chip(icon_tex: Texture2D, val_text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var chip_style := StyleBoxFlat.new()
	chip_style.bg_color = Color(0.14, 0.15, 0.18, 0.54)
	chip_style.border_color = Color(1.0, 1.0, 1.0, 0.12)
	chip_style.set_border_width_all(1)
	chip_style.set_corner_radius_all(10)
	chip_style.content_margin_left = 8.0
	chip_style.content_margin_right = 8.0
	chip_style.content_margin_top = 6.0
	chip_style.content_margin_bottom = 6.0
	chip.add_theme_stylebox_override("panel", chip_style)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 6)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(hbox)

	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(22.0, 22.0)
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(icon_rect)

	var lbl := Label.new()
	lbl.text = val_text
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", Color(0.94, 0.95, 0.98, 0.95))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(lbl)

	return chip


func _fmt_num(v: float) -> String:
	if is_equal_approx(v, round(v)):
		return "%d" % int(round(v))
	return String.num(v, 2)


func _make_frosted_card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = CARD_BG_NORMAL
	style.border_color = CARD_BORDER_NORMAL
	style.set_border_width_all(1)
	style.set_corner_radius_all(18)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	style.shadow_size = 20
	style.shadow_offset = Vector2(0.0, 8.0)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 20.0
	style.content_margin_bottom = 18.0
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
	tw.tween_property(style, "bg_color", target_bg, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(style, "border_color", target_border, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_card_gui_input(event: InputEvent, card_idx: int, profile: UnitClassProfile) -> void:
	if not _is_open or _is_closing or not _input_unlocked:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_play_select_and_close(card_idx, profile)


func _play_select_and_close(selected_idx: int, profile: UnitClassProfile) -> void:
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
		class_chosen.emit(profile)
	)


func _build_preview_texture(profile: UnitClassProfile, sheet: Texture2D, body_count: int) -> Texture2D:
	if profile.preview_icon != null:
		return profile.preview_icon
	var idle_clip: SpriteAnimationClip = profile.get_idle_clip_for_level(1)
	if idle_clip != null and idle_clip.sheet != null and idle_clip.use_region:
		var clip_atlas := AtlasTexture.new()
		clip_atlas.atlas = idle_clip.sheet
		clip_atlas.region = idle_clip.get_frame_region(0)
		return clip_atlas
	if sheet == null:
		return null
	var tex_w: int = sheet.get_width()
	var tex_h: int = sheet.get_height()
	if tex_h <= 0 or tex_w < tex_h * 2:
		return sheet

	var frames_x: int = maxi(1, body_count)
	var frame_w: float = float(tex_w) / float(frames_x)
	var frame_idx: int = 0
	if not profile.frame_indices.is_empty():
		frame_idx = clampi(profile.frame_indices[0], 0, frames_x - 1)
	else:
		frame_idx = clampi(int(profile.class_type), 0, frames_x - 1)

	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(float(frame_idx) * frame_w, 0.0, frame_w, float(tex_h))
	return atlas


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
