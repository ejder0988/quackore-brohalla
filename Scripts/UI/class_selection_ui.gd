class_name ClassSelectionUI
extends CanvasLayer

signal class_chosen(profile: UnitClassProfile)

const DEFAULT_CHARACTER_SHEET: Texture2D = preload("res://Sprites/Character/Sprite-0002.png")

var _root_control: Control = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _cards_container: HBoxContainer = null
var _is_open: bool = false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func show_selection(
	next_level: int,
	profiles: Array[UnitClassProfile],
	preview_sheet: Texture2D = null,
	body_count: int = 15
) -> void:
	_is_open = true
	visible = true

	if _title_label != null:
		_title_label.text = "SEVİYE %d AÇILDI — SINIFINI SEÇ" % next_level
	if _subtitle_label != null:
		_subtitle_label.text = "Yeni haritada kullanacağın karakter sınıfını seç"

	_rebuild_cards(profiles, preview_sheet if preview_sheet != null else DEFAULT_CHARACTER_SHEET, body_count)


func hide_selection() -> void:
	_is_open = false
	visible = false


func is_open() -> bool:
	return _is_open


func _build_ui() -> void:
	_root_control = Control.new()
	_root_control.name = "ClassSelectionRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root_control)

	var backdrop := ColorRect.new()
	backdrop.name = "DimBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.04, 0.06, 0.10, 0.74)
	_root_control.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(920.0, 480.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.10, 0.12, 0.17, 0.96)
	panel_style.border_color = Color(0.32, 0.74, 0.96, 0.75)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 18)
	panel.add_child(main_vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 30)
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	main_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.add_theme_font_size_override("font_size", 16)
	_subtitle_label.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88, 1.0))
	main_vbox.add_child(_subtitle_label)

	_cards_container = HBoxContainer.new()
	_cards_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_container.add_theme_constant_override("separation", 20)
	_cards_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(_cards_container)


func _rebuild_cards(profiles: Array[UnitClassProfile], sheet: Texture2D, body_count: int) -> void:
	if _cards_container == null:
		return
	for child: Node in _cards_container.get_children():
		child.queue_free()

	for profile: UnitClassProfile in profiles:
		if profile == null:
			continue
		var card: PanelContainer = _create_class_card(profile, sheet, body_count)
		_cards_container.add_child(card)


func _create_class_card(profile: UnitClassProfile, sheet: Texture2D, body_count: int) -> PanelContainer:
	var accent: Color = _get_class_accent_color(profile.class_type)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(265.0, 340.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.14, 0.17, 0.23, 0.96)
	card_style.border_color = accent
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(10)
	card_style.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", card_style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var name_label := Label.new()
	name_label.text = profile.display_name.to_upper()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", accent)
	vbox.add_child(name_label)

	var preview_frame := PanelContainer.new()
	preview_frame.custom_minimum_size = Vector2(104.0, 104.0)
	preview_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var preview_style := StyleBoxFlat.new()
	preview_style.bg_color = Color(0.08, 0.10, 0.14, 0.92)
	preview_style.border_color = Color(accent.r, accent.g, accent.b, 0.45)
	preview_style.set_border_width_all(1)
	preview_style.set_corner_radius_all(8)
	preview_style.set_content_margin_all(6)
	preview_frame.add_theme_stylebox_override("panel", preview_style)
	vbox.add_child(preview_frame)

	var tex_rect := TextureRect.new()
	tex_rect.texture = _build_preview_texture(profile, sheet, body_count)
	tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.custom_minimum_size = Vector2(88.0, 88.0)
	preview_frame.add_child(tex_rect)

	var desc_label := Label.new()
	desc_label.text = _get_class_description(profile.class_type)
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(0.0, 40.0)
	desc_label.add_theme_font_size_override("font_size", 13)
	desc_label.add_theme_color_override("font_color", Color(0.80, 0.85, 0.92, 1.0))
	vbox.add_child(desc_label)

	var lvl_stats: UnitStats = profile.create_unit_stats(1)
	var dodge_pct: int = int(round(profile.get_effective_dodge_chance(1) * 100.0))
	var block_text: String = (
		"%%%d" % int(round(profile.get_effective_auto_block_chance(1) * 100.0))
		if profile.can_block()
		else "Yok"
	)
	var def_text: String = "Kaçınma: %%%d" % dodge_pct if dodge_pct > 0 else "Blok: %s" % block_text
	var stats_label := Label.new()
	stats_label.text = (
		"Can: %.1f  |  Hız: %.1f\n"
		+ "Hasar: %.2f  |  Bekleme: %.2fs\n"
		+ "%s  |  Max Lv: %d"
	) % [
		lvl_stats.max_hp,
		lvl_stats.move_speed,
		lvl_stats.damage,
		lvl_stats.attack_cooldown,
		def_text,
		profile.get_max_level()
	]
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_label.add_theme_font_size_override("font_size", 14)
	stats_label.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0, 1.0))
	stats_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(stats_label)

	var select_btn := Button.new()
	select_btn.text = "%s Seç" % profile.display_name
	select_btn.custom_minimum_size = Vector2(0.0, 42.0)
	select_btn.add_theme_font_size_override("font_size", 16)
	var btn_style := StyleBoxFlat.new()
	btn_style.bg_color = accent.darkened(0.32)
	btn_style.border_color = accent
	btn_style.set_border_width_all(1)
	btn_style.set_corner_radius_all(6)
	select_btn.add_theme_stylebox_override("normal", btn_style)
	var btn_hover := btn_style.duplicate() as StyleBoxFlat
	btn_hover.bg_color = accent.darkened(0.12)
	select_btn.add_theme_stylebox_override("hover", btn_hover)
	select_btn.pressed.connect(_on_card_selected.bind(profile))
	vbox.add_child(select_btn)

	return card


func _on_card_selected(profile: UnitClassProfile) -> void:
	if not _is_open:
		return
	hide_selection()
	class_chosen.emit(profile)


func _build_preview_texture(profile: UnitClassProfile, sheet: Texture2D, body_count: int) -> Texture2D:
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


func _get_class_accent_color(class_type: UnitClassProfile.UnitClassType) -> Color:
	match class_type:
		UnitClassProfile.UnitClassType.SMALL:
			return Color(0.32, 0.88, 0.72, 1.0)
		UnitClassProfile.UnitClassType.MEDIUM:
			return Color(0.96, 0.56, 0.24, 1.0)
		UnitClassProfile.UnitClassType.LARGE:
			return Color(0.56, 0.68, 0.98, 1.0)
		_:
			return Color(0.75, 0.82, 0.92, 1.0)


func _get_class_description(class_type: UnitClassProfile.UnitClassType) -> String:
	match class_type:
		UnitClassProfile.UnitClassType.SMALL:
			return "Çok seri 2'li vuruş, seviye arttıkça canı azalır ama kaçınma (dodge) şansı artar."
		UnitClassProfile.UnitClassType.MEDIUM:
			return "Small'a göre daha yavaş ama çok daha yüksek hasarlı, dengeli ve güçlü savaşçı."
		UnitClassProfile.UnitClassType.LARGE:
			return "Yüksek can, blok yapabilen TEK sınıf, yüksek geri itme direnci ve ağır yapı."
		_:
			return "Dengeli başlangıç sınıfı."
