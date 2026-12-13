class_name PauseMenuUI
extends CanvasLayer

var _root: Control = null
var _backdrop: ColorRect = null
var _card: PanelContainer = null
var _master_slider: HSlider = null
var _master_value_label: Label = null
var _sfx_slider: HSlider = null
var _sfx_value_label: Label = null
var _music_slider: HSlider = null
var _music_value_label: Label = null
var _mute_btn: Button = null
var _sense_btn: Button = null
var _anim_tween: Tween = null
var _is_open: bool = false
## Ana menüde açıldığında gizlenen butonlar (Yeniden Başla, Ana Menüye Dön).
var _ingame_only_buttons: Array[Button] = []


func _ready() -> void:
	layer = 115
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func toggle_menu() -> void:
	if _is_open:
		close_menu()
	else:
		open_menu()


func open_menu() -> void:
	if _is_open:
		return
	_is_open = true
	visible = true
	_sync_from_audio_manager()
	var in_menu: bool = is_instance_valid(GameManager) and GameManager.is_in_main_menu()
	for btn: Button in _ingame_only_buttons:
		btn.visible = not in_menu

	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = true

	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()

	_backdrop.color = Color(0.06, 0.07, 0.09, 0.0)
	_card.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_card.scale = Vector2(0.92, 0.92)

	_anim_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_anim_tween.tween_property(_backdrop, "color:a", 0.48, 0.24) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_property(_card, "modulate:a", 1.0, 0.28) \
		.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_property(_card, "scale", Vector2.ONE, 0.30) \
		.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


func close_menu() -> void:
	if not _is_open:
		return
	_is_open = false

	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false

	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()

	_anim_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_anim_tween.tween_property(_backdrop, "color:a", 0.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_anim_tween.tween_property(_card, "modulate:a", 0.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_anim_tween.tween_property(_card, "scale", Vector2(0.94, 0.94), 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_anim_tween.chain().tween_callback(func() -> void:
		if not _is_open:
			visible = false
	)


func _sync_from_audio_manager() -> void:
	_update_sense_label()
	if not is_instance_valid(AudioManager):
		return
	var master_pct: float = round(AudioManager.get_master_volume() * 100.0)
	var sfx_pct: float = round(AudioManager.get_sfx_volume() * 100.0)
	var music_pct: float = round(AudioManager.get_music_volume() * 100.0)

	if is_instance_valid(_master_slider):
		_master_slider.set_value_no_signal(master_pct)
	if is_instance_valid(_sfx_slider):
		_sfx_slider.set_value_no_signal(sfx_pct)
	if is_instance_valid(_music_slider):
		_music_slider.set_value_no_signal(music_pct)

	_update_labels(master_pct, sfx_pct, music_pct, AudioManager.is_muted)


func _update_labels(master_pct: float, sfx_pct: float, music_pct: float, muted: bool) -> void:
	if is_instance_valid(_master_value_label):
		_master_value_label.text = "Sessiz" if (muted or master_pct <= 0.5) else "%%%d" % int(round(master_pct))
	if is_instance_valid(_sfx_value_label):
		_sfx_value_label.text = "Sessiz" if sfx_pct <= 0.5 else "%%%d" % int(round(sfx_pct))
	if is_instance_valid(_music_value_label):
		_music_value_label.text = "Sessiz" if music_pct <= 0.5 else "%%%d" % int(round(music_pct))
	if is_instance_valid(_mute_btn):
		_mute_btn.text = "Sesi Aç" if muted else "Sessize Al"


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "PauseMenuRoot"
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

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(410.0, 446.0)
	_card.pivot_offset = Vector2(205.0, 223.0)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.19, 0.20, 0.23, 0.78)
	card_style.border_color = Color(1.0, 1.0, 1.0, 0.24)
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(18)
	card_style.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
	card_style.shadow_size = 24
	card_style.shadow_offset = Vector2(0.0, 10.0)
	card_style.set_content_margin_all(28)
	_card.add_theme_stylebox_override("panel", card_style)
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_card.add_child(vbox)

	var title := Label.new()
	title.text = "AYARLAR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.96))
	vbox.add_child(title)

	var master_pair: Array = _add_slider_section(vbox, "Master Ses", _on_master_changed)
	_master_slider = master_pair[0] as HSlider
	_master_value_label = master_pair[1] as Label

	var sfx_pair: Array = _add_slider_section(vbox, "Efekt Sesi (SFX)", _on_sfx_changed)
	_sfx_slider = sfx_pair[0] as HSlider
	_sfx_value_label = sfx_pair[1] as Label

	var music_pair: Array = _add_slider_section(vbox, "Müzik Sesi", _on_music_changed)
	_music_slider = music_pair[0] as HSlider
	_music_value_label = music_pair[1] as Label

	_mute_btn = _make_button("Sessize Al")
	_mute_btn.pressed.connect(_on_mute_pressed)
	vbox.add_child(_mute_btn)

	_sense_btn = _make_button("Düşman Sezgisi: Açık")
	_sense_btn.tooltip_text = "Hareketsiz beklerken ekran dışındaki yakın düşmanları gösterir."
	_sense_btn.pressed.connect(_on_sense_pressed)
	vbox.add_child(_sense_btn)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	var resume_btn := _make_button("Devam Et")
	resume_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume_btn.pressed.connect(close_menu)
	btn_row.add_child(resume_btn)

	var restart_btn := _make_button("Yeniden Başla")
	restart_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_btn.pressed.connect(func() -> void:
		close_menu()
		if is_instance_valid(GameManager) and GameManager.has_method("restart_game"):
			GameManager.call("restart_game")
	)
	btn_row.add_child(restart_btn)
	_ingame_only_buttons.append(restart_btn)

	var menu_btn := _make_button("Ana Menüye Dön")
	menu_btn.pressed.connect(func() -> void:
		close_menu()
		if is_instance_valid(GameManager) and GameManager.has_method("go_to_main_menu"):
			GameManager.call("go_to_main_menu")
	)
	vbox.add_child(menu_btn)
	_ingame_only_buttons.append(menu_btn)


func _add_slider_section(parent: VBoxContainer, label_text: String, callback: Callable) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.88, 0.90, 0.94, 0.92))
	row.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.text = "%85"
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 15)
	val_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.98))
	row.add_child(val_lbl)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = 85.0
	slider.custom_minimum_size = Vector2(0.0, 24.0)
	slider.value_changed.connect(callback)
	parent.add_child(slider)

	return [slider, val_lbl]


func _make_button(label_text: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0.0, 42.0)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.95))

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.25, 0.27, 0.31, 0.72)
	style.border_color = Color(1.0, 1.0, 1.0, 0.22)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	btn.add_theme_stylebox_override("normal", style)

	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.33, 0.35, 0.40, 0.88)
	hover.border_color = Color(1.0, 1.0, 1.0, 0.55)
	btn.add_theme_stylebox_override("hover", hover)

	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.18, 0.19, 0.22, 0.90)
	btn.add_theme_stylebox_override("pressed", pressed)

	return btn


func _on_master_changed(new_val: float) -> void:
	if is_instance_valid(AudioManager):
		AudioManager.set_master_volume(new_val / 100.0)
		_sync_from_audio_manager()


func _on_sfx_changed(new_val: float) -> void:
	if is_instance_valid(AudioManager):
		AudioManager.set_sfx_volume(new_val / 100.0)
		_sync_from_audio_manager()


func _on_music_changed(new_val: float) -> void:
	if is_instance_valid(AudioManager):
		AudioManager.set_music_volume(new_val / 100.0)
		_sync_from_audio_manager()


## Sahnedeki hissetme bileşeninin güncel durumu; bileşen yoksa kayıtlı ayar.
func _is_sense_enabled() -> bool:
	var tree: SceneTree = get_tree()
	if tree != null:
		var comp: SenseFocusComponent = tree.get_first_node_in_group(SenseFocusComponent.GROUP_NAME) as SenseFocusComponent
		if comp != null:
			return comp.is_sense_enabled()
	return SenseFocusComponent.get_saved_or_default_sense_enabled(true)


func _update_sense_label() -> void:
	if is_instance_valid(_sense_btn):
		_sense_btn.text = "Düşman Sezgisi: Açık" if _is_sense_enabled() else "Düşman Sezgisi: Kapalı"


func _on_sense_pressed() -> void:
	SenseFocusComponent.set_global_sense_enabled(not _is_sense_enabled(), get_tree())
	_update_sense_label()


func _on_mute_pressed() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.set_muted(not AudioManager.is_muted)
		_sync_from_audio_manager()
