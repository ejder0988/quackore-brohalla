class_name SettingsWindow
extends MenuWindow

## Ayarlar penceresi (Oynanış / Ses / Görüntü / Genel / Kontroller). Tüm kontroller sahnede durur;
## bu script yalnızca değerleri SettingsManager / AudioManager / SenseFocusComponent ile eşler.
## Ana menüde ve oyun içinde (ESC, PauseMenuUI) aynı sahne kullanılır. "OYNANIŞ" sekmesi
## `gameplay_guide` kaynağındaki bilgi satırlarını listeler. Duraklatma modunda alt kısımda
## Devam Et / Yeniden Başla / Ana Menü butonları görünür.
## Tuş atama butonları %Bindings içinde; her birinin "action" metadata'sı aksiyon adını taşır.

signal resume_requested()
signal restart_requested()
signal main_menu_requested()

## Oynanış bilgi sekmesinin düğüm adı (ESC ile doğrudan bu sekme açılır).
const GUIDE_TAB: String = "OYNANIŞ"

@export_group("Oynanış Rehberi")
## Sekmede gösterilen bilgiler. Düzenlemek için Resources/UI/gameplay_guide.tres dosyasını aç.
@export var gameplay_guide: GameplayGuide = preload("res://Resources/UI/gameplay_guide.tres")

@export_group("Görünüm")
## Koddan oluşturulan rehber satırlarının paneli (sahnedeki satırlarla aynı stil).
@export var row_style: StyleBox

@onready var _tabs: TabContainer = %Tabs
@onready var _title: Label = %Title
@onready var _guide_list: VBoxContainer = %GuideList
@onready var _footer_hint: Label = %Hint
@onready var _pause_actions: Control = %PauseActions
@onready var _resume_button: Button = %ResumeButton
@onready var _restart_button: Button = %RestartButton
@onready var _main_menu_button: Button = %MainMenuButton
# Ses
@onready var _master_slider: HSlider = %MasterSlider
@onready var _master_value: Label = %MasterValue
@onready var _sfx_slider: HSlider = %SfxSlider
@onready var _sfx_value: Label = %SfxValue
@onready var _music_slider: HSlider = %MusicSlider
@onready var _music_value: Label = %MusicValue
@onready var _mute_check: CheckButton = %MuteCheck
# Görüntü
@onready var _window_mode: OptionButton = %WindowModeOption
@onready var _resolution: OptionButton = %ResolutionOption
@onready var _vsync: CheckButton = %VsyncCheck
@onready var _fps_limit: OptionButton = %FpsLimitOption
@onready var _render_scale: HSlider = %RenderScaleSlider
@onready var _render_scale_value: Label = %RenderScaleValue
@onready var _aa: OptionButton = %AntiAliasOption
@onready var _shadows: OptionButton = %ShadowOption
@onready var _show_fps: CheckButton = %ShowFpsCheck
# Genel (oyun ayarları)
@onready var _shake_slider: HSlider = %ShakeSlider
@onready var _shake_value: Label = %ShakeValue
@onready var _sense_check: CheckButton = %SenseCheck
@onready var _blood_check: CheckButton = %BloodCheck
@onready var _focus_pause_check: CheckButton = %FocusPauseCheck
# Kontroller
@onready var _bindings: Container = %Bindings
@onready var _reset_bindings: Button = %ResetBindingsButton
@onready var _defaults_button: Button = %DefaultsButton

var _syncing: bool = false
var _waiting_button: Button = null


func _on_window_ready() -> void:
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_main_menu_button.pressed.connect(func() -> void: main_menu_requested.emit())
	set_pause_mode(false)
	_build_guide()

	_master_slider.value_changed.connect(func(v: float) -> void:
		if _syncing: return
		AudioManager.set_master_volume(v / 100.0)
		_sync_audio()
	)
	_sfx_slider.value_changed.connect(func(v: float) -> void:
		if _syncing: return
		AudioManager.set_sfx_volume(v / 100.0)
		_sync_audio()
	)
	_music_slider.value_changed.connect(func(v: float) -> void:
		if _syncing: return
		AudioManager.set_music_volume(v / 100.0)
		_sync_audio()
	)
	_mute_check.toggled.connect(func(on: bool) -> void:
		if _syncing: return
		AudioManager.set_muted(on)
	)

	_window_mode.item_selected.connect(func(i: int) -> void:
		SettingsManager.set_window_mode(i)
		_resolution.disabled = i != SettingsManager.WindowMode.WINDOWED
	)
	_resolution.item_selected.connect(func(i: int) -> void: SettingsManager.set_resolution_index(i))
	_vsync.toggled.connect(func(on: bool) -> void:
		if _syncing: return
		SettingsManager.set_vsync(on)
	)
	_fps_limit.item_selected.connect(func(i: int) -> void: SettingsManager.set_fps_limit_index(i))
	_render_scale.value_changed.connect(func(v: float) -> void:
		_render_scale_value.text = "%%%d" % int(round(v))
		if _syncing: return
		SettingsManager.set_render_scale(v / 100.0)
	)
	_aa.item_selected.connect(func(i: int) -> void: SettingsManager.set_anti_aliasing(i))
	_shadows.item_selected.connect(func(i: int) -> void: SettingsManager.set_shadow_quality(i))
	_show_fps.toggled.connect(func(on: bool) -> void:
		if _syncing: return
		SettingsManager.set_show_fps(on)
	)

	_shake_slider.value_changed.connect(func(v: float) -> void:
		_shake_value.text = "%%%d" % int(round(v))
		if _syncing: return
		SettingsManager.set_screen_shake(v / 100.0)
	)
	_sense_check.toggled.connect(func(on: bool) -> void:
		if _syncing: return
		SenseFocusComponent.set_global_sense_enabled(on, get_tree())
	)
	_blood_check.toggled.connect(func(on: bool) -> void:
		if _syncing: return
		SettingsManager.set_blood_decals(on)
	)
	_focus_pause_check.toggled.connect(func(on: bool) -> void:
		if _syncing: return
		SettingsManager.set_pause_on_focus_loss(on)
	)

	for b: Button in _get_binding_buttons():
		b.pressed.connect(_begin_rebind.bind(b))
	_reset_bindings.pressed.connect(func() -> void:
		_cancel_rebind()
		SettingsManager.reset_bindings()
		_sync_bindings()
	)
	_defaults_button.pressed.connect(func() -> void:
		_cancel_rebind()
		SettingsManager.reset_to_defaults()
		_sync_all()
	)


func _on_window_opening() -> void:
	_sync_all()


func _on_window_closing() -> void:
	_cancel_rebind()


## Tuş atama beklerken gelen ilk klavye tuşunu yakalar (ESC iptal eder).
func _input(event: InputEvent) -> void:
	if _waiting_button == null or not is_open:
		return
	var key_ev: InputEventKey = event as InputEventKey
	if key_ev == null or not key_ev.pressed or key_ev.echo:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			_cancel_rebind()
		return
	get_viewport().set_input_as_handled()
	if key_ev.keycode == KEY_ESCAPE:
		_cancel_rebind()
		return
	var code: Key = key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode
	var action: String = String(_waiting_button.get_meta("action", ""))
	_waiting_button = null
	SettingsManager.rebind_action(action, code)
	_sync_bindings()


func _unhandled_input(event: InputEvent) -> void:
	if _waiting_button != null:
		return
	super._unhandled_input(event)


# --- Senkronizasyon ------------------------------------------------------------

func _sync_all() -> void:
	_syncing = true
	_sync_audio()
	_window_mode.select(int(SettingsManager.window_mode))
	_resolution.select(SettingsManager.resolution_index)
	_resolution.disabled = SettingsManager.window_mode != SettingsManager.WindowMode.WINDOWED
	_vsync.button_pressed = SettingsManager.vsync
	_fps_limit.select(SettingsManager.fps_limit_index)
	_render_scale.value = SettingsManager.render_scale * 100.0
	_render_scale_value.text = "%%%d" % int(round(_render_scale.value))
	_aa.select(int(SettingsManager.anti_aliasing))
	_shadows.select(int(SettingsManager.shadow_quality))
	_show_fps.button_pressed = SettingsManager.show_fps
	_shake_slider.value = SettingsManager.screen_shake * 100.0
	_shake_value.text = "%%%d" % int(round(_shake_slider.value))
	_sense_check.button_pressed = _is_sense_enabled()
	_blood_check.button_pressed = SettingsManager.blood_decals
	_focus_pause_check.button_pressed = SettingsManager.pause_on_focus_loss
	_syncing = false
	_sync_bindings()


func _sync_audio() -> void:
	if not is_instance_valid(AudioManager):
		return
	var was_syncing: bool = _syncing
	_syncing = true
	_master_slider.value = round(AudioManager.get_master_volume() * 100.0)
	_sfx_slider.value = round(AudioManager.get_sfx_volume() * 100.0)
	_music_slider.value = round(AudioManager.get_music_volume() * 100.0)
	_master_value.text = "%%%d" % int(_master_slider.value)
	_sfx_value.text = "%%%d" % int(_sfx_slider.value)
	_music_value.text = "%%%d" % int(_music_slider.value)
	_mute_check.button_pressed = AudioManager.is_muted
	_syncing = was_syncing


func _sync_bindings() -> void:
	for b: Button in _get_binding_buttons():
		b.text = SettingsManager.get_action_key_text(String(b.get_meta("action", "")))
		b.remove_theme_color_override("font_color")


func _get_binding_buttons() -> Array[Button]:
	var out: Array[Button] = []
	_collect_binding_buttons(_bindings, out)
	return out


func _collect_binding_buttons(node: Node, out: Array[Button]) -> void:
	for c: Node in node.get_children():
		if c is Button and c.has_meta("action"):
			out.append(c as Button)
		else:
			_collect_binding_buttons(c, out)


func _begin_rebind(b: Button) -> void:
	_sync_bindings()
	_waiting_button = b
	b.text = "TUŞA BAS..."
	b.add_theme_color_override("font_color", Color.YELLOW)


func _cancel_rebind() -> void:
	_waiting_button = null
	if is_node_ready():
		_sync_bindings()


func _is_sense_enabled() -> bool:
	var comp: SenseFocusComponent = get_tree().get_first_node_in_group(SenseFocusComponent.GROUP_NAME) as SenseFocusComponent
	if comp != null:
		return comp.is_sense_enabled()
	return SenseFocusComponent.get_saved_or_default_sense_enabled(true)


# --- Duraklatma modu ---------------------------------------------------------------

## Oyun içinde ESC ile açıldığında true: başlık "DURAKLATILDI" olur ve
## Devam Et / Yeniden Başla / Ana Menü butonları görünür.
func set_pause_mode(on: bool) -> void:
	_pause_actions.visible = on
	_footer_hint.visible = not on
	_title.text = "DURAKLATILDI" if on else "AYARLAR"


## Sekmeyi düğüm adına göre seçer (örn. GUIDE_TAB).
func open_tab(tab_name: String) -> void:
	for i: int in _tabs.get_tab_count():
		if String(_tabs.get_tab_control(i).name) == tab_name:
			_tabs.current_tab = i
			return


# --- Oynanış rehberi ----------------------------------------------------------------

## Rehber içeriğini koddan değiştirmek için: yeni GameplayGuide ver, sekme hemen yenilenir.
func set_gameplay_guide(guide: GameplayGuide) -> void:
	gameplay_guide = guide
	if is_node_ready():
		_build_guide()


func _build_guide() -> void:
	for c: Node in _guide_list.get_children():
		_guide_list.remove_child(c)
		c.queue_free()
	if gameplay_guide == null or gameplay_guide.entries.is_empty():
		var empty := Label.new()
		empty.theme_type_variation = &"DescLabel"
		empty.text = "Henüz oynanış bilgisi eklenmedi."
		_guide_list.add_child(empty)
		return
	var last_section: String = ""
	for e: GameplayGuideEntry in gameplay_guide.entries:
		if e == null:
			continue
		if not e.section.is_empty() and e.section != last_section:
			var header := Label.new()
			header.theme_type_variation = &"HeaderLabel"
			header.add_theme_font_size_override("font_size", 18)
			header.text = e.section.to_upper()
			_guide_list.add_child(header)
		last_section = e.section
		_guide_list.add_child(_make_guide_row(e))


func _make_guide_row(e: GameplayGuideEntry) -> Control:
	var row := PanelContainer.new()
	if row_style != null:
		row.add_theme_stylebox_override("panel", row_style)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 18)
	row.add_child(hbox)

	if e.icon != null:
		var icon := TextureRect.new()
		icon.texture = e.icon
		icon.custom_minimum_size = Vector2(48.0, 48.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox.add_child(icon)

	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 4)
	hbox.add_child(texts)

	if not e.title.is_empty():
		var title := Label.new()
		title.theme_type_variation = &"KaLabel"
		title.add_theme_font_size_override("font_size", 19)
		if e.accent_color.a > 0.0:
			title.add_theme_color_override("font_color", e.accent_color)
		title.text = e.title
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(title)

	if not e.body.is_empty():
		var body := RichTextLabel.new()
		body.bbcode_enabled = true
		body.fit_content = true
		body.scroll_active = false
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.mouse_filter = Control.MOUSE_FILTER_PASS
		body.add_theme_color_override("default_color", Color(0.75, 0.75, 0.75))
		body.add_theme_font_size_override("normal_font_size", 14)
		body.text = e.body
		texts.add_child(body)
	return row
