extends Node

## Oyun Ayarları (Autoload: SettingsManager).
## Görüntü, oynanış ve tuş atamalarını user://settings.cfg dosyasına kaydeder ve açılışta uygular.
## Ses ayarları AudioManager'da, Düşman Sezgisi SenseFocusComponent'te kalır; ayarlar paneli
## bunlara da buradan yönlendirir.

signal settings_changed()

const SETTINGS_PATH: String = "user://settings.cfg"

enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN }
enum AntiAliasing { OFF, FXAA, MSAA_2X, MSAA_4X }
enum ShadowQuality { LOW, MEDIUM, HIGH }

## Pencere modunda seçilebilen çözünürlükler.
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]
## 0 = sınırsız.
const FPS_LIMITS: Array[int] = [0, 30, 60, 120, 144, 165, 240]
## Gölge kalitesi -> [atlas boyutu, yumuşatma kalitesi]
const SHADOW_PRESETS: Array[Vector2i] = [
	Vector2i(512, 0),
	Vector2i(1024, 1),
	Vector2i(2048, 2),
]
## Ayarlar panelinde yeniden atanabilen aksiyonlar (sırasıyla) ve görünen adları.
const REBINDABLE_ACTIONS: Array[String] = ["move_up", "move_down", "move_left", "move_right", "switch_control"]
const ACTION_NAMES: Dictionary = {
	"move_up": "İleri",
	"move_down": "Geri",
	"move_left": "Sol",
	"move_right": "Sağ",
	"switch_control": "Kontrol Değiştir",
}

@export_group("Görüntü")
@export var window_mode: WindowMode = WindowMode.FULLSCREEN
@export_range(0, 3, 1) var resolution_index: int = 2
@export var vsync: bool = true
@export_range(0, 6, 1) var fps_limit_index: int = 0
## 3D sahnenin çizim çözünürlüğü (UI etkilenmez). Düşük değer performans kazandırır.
@export_range(0.5, 1.0, 0.05) var render_scale: float = 1.0
@export var anti_aliasing: AntiAliasing = AntiAliasing.OFF
@export var shadow_quality: ShadowQuality = ShadowQuality.MEDIUM
@export var show_fps: bool = false

@export_group("Oynanış")
## Kamera sarsıntısı çarpanı (0 = kapalı).
@export_range(0.0, 1.0, 0.05) var screen_shake: float = 1.0
@export var blood_decals: bool = true
## Pencere odağı kaybolunca oyunu duraklat.
@export var pause_on_focus_loss: bool = true

## Proje ayarlarındaki varsayılan tuşlar: aksiyon -> Array[InputEvent]
var _default_events: Dictionary = {}
var _fps_layer: CanvasLayer = null
var _fps_label: Label = null
var _fps_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_capture_default_bindings()
	_build_fps_label()
	if load_settings():
		apply_all()
	else:
		# İlk açılış: proje ayarlarındaki pencere modunu koru, sadece grafikleri uygula.
		window_mode = _detect_window_mode()
		apply_graphics()
		apply_gameplay()


func _process(delta: float) -> void:
	if not show_fps:
		return
	_fps_timer -= delta
	if _fps_timer <= 0.0:
		_fps_timer = 0.25
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and pause_on_focus_loss:
		var tree: SceneTree = get_tree()
		if tree == null or tree.paused:
			return
		if is_instance_valid(SquadManager) and SquadManager.is_gameplay_active() and is_instance_valid(AudioManager):
			AudioManager.open_settings_menu()


# --- Uygulama -------------------------------------------------------------------

func apply_all() -> void:
	apply_display()
	apply_graphics()
	apply_gameplay()


func apply_display() -> void:
	match window_mode:
		WindowMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		WindowMode.BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var res: Vector2i = RESOLUTIONS[clampi(resolution_index, 0, RESOLUTIONS.size() - 1)]
			var screen: int = DisplayServer.window_get_current_screen()
			var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
			res = Vector2i(mini(res.x, usable.size.x), mini(res.y, usable.size.y))
			DisplayServer.window_set_size(res)
			DisplayServer.window_set_position(usable.position + (usable.size - res) / 2)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_LIMITS[clampi(fps_limit_index, 0, FPS_LIMITS.size() - 1)]


func apply_graphics() -> void:
	var vp: Viewport = get_tree().root
	vp.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if anti_aliasing == AntiAliasing.FXAA else Viewport.SCREEN_SPACE_AA_DISABLED
	match anti_aliasing:
		AntiAliasing.MSAA_2X: vp.msaa_3d = Viewport.MSAA_2X
		AntiAliasing.MSAA_4X: vp.msaa_3d = Viewport.MSAA_4X
		_: vp.msaa_3d = Viewport.MSAA_DISABLED
	var preset: Vector2i = SHADOW_PRESETS[clampi(int(shadow_quality), 0, SHADOW_PRESETS.size() - 1)]
	RenderingServer.directional_shadow_atlas_set_size(preset.x, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(preset.y as RenderingServer.ShadowQuality)
	RenderingServer.positional_soft_shadow_filter_set_quality(preset.y as RenderingServer.ShadowQuality)
	_fps_layer.visible = show_fps


func apply_gameplay() -> void:
	CombatEffects.set_blood_decals_visible(blood_decals)


# --- Ayar Değiştiriciler (panel çağırır, otomatik kaydeder) ----------------------

func set_window_mode(mode: int) -> void:
	window_mode = clampi(mode, 0, 2) as WindowMode
	_commit_display()


func set_resolution_index(idx: int) -> void:
	resolution_index = clampi(idx, 0, RESOLUTIONS.size() - 1)
	_commit_display()


func set_vsync(enabled: bool) -> void:
	vsync = enabled
	_commit_display()


func set_fps_limit_index(idx: int) -> void:
	fps_limit_index = clampi(idx, 0, FPS_LIMITS.size() - 1)
	_commit_display()


func set_render_scale(value: float) -> void:
	render_scale = clampf(value, 0.5, 1.0)
	_commit_graphics()


func set_anti_aliasing(mode: int) -> void:
	anti_aliasing = clampi(mode, 0, 3) as AntiAliasing
	_commit_graphics()


func set_shadow_quality(q: int) -> void:
	shadow_quality = clampi(q, 0, 2) as ShadowQuality
	_commit_graphics()


func set_show_fps(enabled: bool) -> void:
	show_fps = enabled
	_commit_graphics()


func set_screen_shake(value: float) -> void:
	screen_shake = clampf(value, 0.0, 1.0)
	_commit()


func set_blood_decals(enabled: bool) -> void:
	blood_decals = enabled
	apply_gameplay()
	_commit()


func set_pause_on_focus_loss(enabled: bool) -> void:
	pause_on_focus_loss = enabled
	_commit()


## Kamera sarsıntısına uygulanacak çarpan (camera.gd okur).
func get_screen_shake_scale() -> float:
	return screen_shake


## Görüntü + oynanış ayarlarını varsayılana döndürür (ses ve tuşlar hariç).
func reset_to_defaults() -> void:
	window_mode = WindowMode.FULLSCREEN
	resolution_index = 2
	vsync = true
	fps_limit_index = 0
	render_scale = 1.0
	anti_aliasing = AntiAliasing.OFF
	shadow_quality = ShadowQuality.MEDIUM
	show_fps = false
	screen_shake = 1.0
	blood_decals = true
	pause_on_focus_loss = true
	apply_all()
	_commit()


# --- Tuş Atamaları -------------------------------------------------------------

## Aksiyona atanmış ilk klavye tuşunun görünen adı.
func get_action_key_text(action: String) -> String:
	if not InputMap.has_action(action):
		return "-"
	for ev: InputEvent in InputMap.action_get_events(action):
		var key_ev: InputEventKey = ev as InputEventKey
		if key_ev != null:
			var code: Key = key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode
			var shown: Key = DisplayServer.keyboard_get_keycode_from_physical(code) if key_ev.physical_keycode != KEY_NONE else code
			return OS.get_keycode_string(shown).to_upper()
	return "-"


func get_action_display_name(action: String) -> String:
	return String(ACTION_NAMES.get(action, action))


## Aksiyonun klavye tuşunu değiştirir (fiziksel tuş; klavye düzeninden bağımsız).
func rebind_action(action: String, physical_keycode: Key) -> void:
	if not InputMap.has_action(action) or physical_keycode == KEY_NONE:
		return
	_set_action_key(action, physical_keycode)
	_commit()


func reset_bindings() -> void:
	for action: String in REBINDABLE_ACTIONS:
		if not InputMap.has_action(action) or not _default_events.has(action):
			continue
		InputMap.action_erase_events(action)
		for ev: InputEvent in (_default_events[action] as Array):
			InputMap.action_add_event(action, ev.duplicate() as InputEvent)
	_commit()


func _set_action_key(action: String, physical_keycode: Key) -> void:
	# Sadece klavye olaylarını değiştir; varsa fare/gamepad atamaları korunur.
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			InputMap.action_erase_event(action, ev)
	var new_ev := InputEventKey.new()
	new_ev.physical_keycode = physical_keycode
	InputMap.action_add_event(action, new_ev)


func _capture_default_bindings() -> void:
	_default_events.clear()
	for action: String in REBINDABLE_ACTIONS:
		if not InputMap.has_action(action):
			continue
		var list: Array = []
		for ev: InputEvent in InputMap.action_get_events(action):
			list.append(ev.duplicate())
		_default_events[action] = list


func _get_action_physical_key(action: String) -> int:
	for ev: InputEvent in InputMap.action_get_events(action):
		var key_ev: InputEventKey = ev as InputEventKey
		if key_ev != null:
			return int(key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode)
	return 0


# --- Kayıt ---------------------------------------------------------------------

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "window_mode", int(window_mode))
	cfg.set_value("display", "fullscreen_default_applied", true)
	cfg.set_value("display", "resolution_index", resolution_index)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("display", "fps_limit_index", fps_limit_index)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "anti_aliasing", int(anti_aliasing))
	cfg.set_value("graphics", "shadow_quality", int(shadow_quality))
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("gameplay", "screen_shake", screen_shake)
	cfg.set_value("gameplay", "blood_decals", blood_decals)
	cfg.set_value("gameplay", "pause_on_focus_loss", pause_on_focus_loss)
	for action: String in REBINDABLE_ACTIONS:
		if InputMap.has_action(action):
			cfg.set_value("controls", action, _get_action_physical_key(action))
	var err: Error = cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("SettingsManager: Ayarlar kaydedilemedi (%s)." % SETTINGS_PATH)


## Kayıtlı ayar dosyası yoksa false döner.
func load_settings() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return false
	window_mode = clampi(int(cfg.get_value("display", "window_mode", int(window_mode))), 0, 2) as WindowMode
	# Eski kayıtlar pencereli varsayılanla kaydedildi; tam ekran varsayılanına bir kez geçir.
	if not bool(cfg.get_value("display", "fullscreen_default_applied", false)):
		window_mode = WindowMode.FULLSCREEN
	resolution_index = clampi(int(cfg.get_value("display", "resolution_index", resolution_index)), 0, RESOLUTIONS.size() - 1)
	vsync = bool(cfg.get_value("display", "vsync", vsync))
	fps_limit_index = clampi(int(cfg.get_value("display", "fps_limit_index", fps_limit_index)), 0, FPS_LIMITS.size() - 1)
	render_scale = clampf(float(cfg.get_value("graphics", "render_scale", render_scale)), 0.5, 1.0)
	anti_aliasing = clampi(int(cfg.get_value("graphics", "anti_aliasing", int(anti_aliasing))), 0, 3) as AntiAliasing
	shadow_quality = clampi(int(cfg.get_value("graphics", "shadow_quality", int(shadow_quality))), 0, 2) as ShadowQuality
	show_fps = bool(cfg.get_value("graphics", "show_fps", show_fps))
	screen_shake = clampf(float(cfg.get_value("gameplay", "screen_shake", screen_shake)), 0.0, 1.0)
	blood_decals = bool(cfg.get_value("gameplay", "blood_decals", blood_decals))
	pause_on_focus_loss = bool(cfg.get_value("gameplay", "pause_on_focus_loss", pause_on_focus_loss))
	for action: String in REBINDABLE_ACTIONS:
		var code: int = int(cfg.get_value("controls", action, 0))
		if code > 0 and InputMap.has_action(action):
			_set_action_key(action, code as Key)
	return true


func _detect_window_mode() -> WindowMode:
	match DisplayServer.window_get_mode():
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			return WindowMode.FULLSCREEN
		DisplayServer.WINDOW_MODE_FULLSCREEN:
			return WindowMode.BORDERLESS
	return WindowMode.WINDOWED


func _commit_display() -> void:
	apply_display()
	_commit()


func _commit_graphics() -> void:
	apply_graphics()
	_commit()


func _commit() -> void:
	save_settings()
	settings_changed.emit()


func _build_fps_label() -> void:
	_fps_layer = CanvasLayer.new()
	_fps_layer.name = "FpsLayer"
	_fps_layer.layer = 125
	_fps_layer.visible = false
	add_child(_fps_layer)
	_fps_label = Label.new()
	_fps_label.position = Vector2(10.0, 6.0)
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.add_theme_font_size_override("font_size", 16)
	_fps_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.6, 0.9))
	_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_fps_label.add_theme_constant_override("outline_size", 4)
	_fps_layer.add_child(_fps_label)
