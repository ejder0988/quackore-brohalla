class_name MainMenu
extends Control

## Ana Menü. Tüm arayüz Scenes/main_menu.tscn içinde durur; bu script butonları
## pencerelere bağlar, altın sayacını günceller ve OYNA sonrası "yumruk" geçişini oynatır:
## menü kapanır → SPACE istemi → kamera yaklaşır → mans.png'ye geçiş + sarsıntı → oyun.

enum MenuState { MENU, LEAVING_MENU, AWAIT_SPACE, PUNCH, TRANSITION }

@export_group("Altın Sayacı")
## Sayı değişince ulaşma süresi (sayarak artar/azalır).
@export_range(0.05, 2.0, 0.05, "suffix:sn") var currency_count_time: float = 0.5
## Altın ikonunun nabız hızı.
@export_range(0.0, 10.0, 0.1) var gold_pulse_speed: float = 2.4

@export_group("Giriş Animasyonu")
@export var play_intro: bool = true
@export_range(0.0, 1.0, 0.01, "suffix:sn") var intro_stagger: float = 0.07

@export_group("Çıkış Butonu")
## Çıkış butonunun sprite sheet'i: ilk kare görünür, üzerine gelince oynar.
@export var quit_sheet: Texture2D = preload("res://Sprites/exit.png")
@export_range(1, 64, 1) var quit_sheet_frames: int = 8
@export_range(1.0, 60.0, 1.0, "suffix:fps") var quit_sheet_fps: float = 18.0
## Butonu sağ alt köşeye yerleştir (kapalıysa sahnedeki konum kullanılır).
@export var quit_anchor_bottom_right: bool = true
@export var quit_button_size: Vector2 = Vector2(112.0, 112.0)
@export var quit_button_margin: Vector2 = Vector2(48.0, 48.0)

@export_group("Yumruk Geçişi")
## Menüde ManSprite'ın başlangıç dokusu (tek adam).
@export var idle_texture: Texture2D = preload("res://Sprites/man.png")
## Vuruş anında ManSprite'ın alacağı doku (vuran adam).
@export var punch_texture: Texture2D = preload("res://Sprites/mainmenu/mans.png")
## SPACE istemi yazısı.
@export var space_prompt_text: String = "SPACE"
@export var space_prompt_font: Font = preload("res://Fonts/ka1.ttf")
@export var space_prompt_color: Color = Color(0.92, 0.12, 0.1, 1.0)
@export var space_prompt_outline_color: Color = Color(0.08, 0.0, 0.0, 1.0)
@export_range(8, 200, 1) var space_prompt_font_size: int = 60
## SPACE yazısının ekranın altından uzaklığı (adamın üstüne binip renkleri karışmasın diye en altta durur).
@export_range(0.0, 400.0, 1.0, "suffix:px") var space_prompt_bottom_margin: float = 10.0
## SPACE yazı kutusunun yüksekliği.
@export_range(20.0, 300.0, 1.0, "suffix:px") var space_prompt_height: float = 80.0
## Yumruğun değdiği nokta, ManSprite içinde 0-1 (zoom ve patlama buraya odaklanır).
@export var impact_point_uv: Vector2 = Vector2(0.66, 0.36)
## SPACE istemi görünmeden önce menünün kapanma süresi.
@export_range(0.1, 2.0, 0.05, "suffix:sn") var menu_hide_time: float = 0.35
## Vuruş öncesi yavaşça yaklaşma (gerilim).
@export_range(1.0, 2.0, 0.01) var windup_zoom: float = 1.12
@export_range(0.05, 1.5, 0.01, "suffix:sn") var windup_time: float = 0.3
## Vuruş karesinde ani zoom, ardından oturduğu zoom.
@export_range(1.0, 2.5, 0.01) var impact_zoom: float = 1.4
@export_range(1.0, 2.5, 0.01) var settle_zoom: float = 1.28
## Vuruş karesinde her şeyin donduğu süre (hitstop).
@export_range(0.0, 0.3, 0.01, "suffix:sn") var hitstop_time: float = 0.08
## Vuruşta kameranın yatma açısı.
@export_range(0.0, 10.0, 0.1, "suffix:°") var impact_tilt_deg: float = 2.5
@export_range(0.0, 120.0, 1.0, "suffix:px") var shake_strength: float = 42.0
## Sarsıntının sönme hızı (büyük = daha kısa).
@export_range(0.5, 30.0, 0.1) var shake_decay: float = 6.5
@export_range(0.0, 1.0, 0.01) var flash_alpha: float = 0.85
@export_range(0.02, 1.0, 0.01, "suffix:sn") var flash_time: float = 0.2
## Vuruş çizgileri (patlama) sayısı ve süresi.
@export_range(0, 48, 1) var burst_rays: int = 16
@export_range(0.05, 1.5, 0.01, "suffix:sn") var burst_time: float = 0.4
## Vuruş sesleri (rastgele biri). Boşsa kart çarpma sesi kullanılır.
@export var punch_sounds: Array[AudioStream] = []
@export_range(-30.0, 12.0, 0.5, "suffix:dB") var punch_volume_db: float = 2.0
## Vuruştan sonra oyuna geçmeden önce bekleme.
@export_range(0.0, 3.0, 0.05, "suffix:sn") var post_punch_hold: float = 0.9
## Oyuna geçerken kararma süresi.
@export_range(0.1, 2.0, 0.05, "suffix:sn") var exit_fade_time: float = 0.5
## Kararma rengi (GameManager'ın geçiş rengiyle aynı → kesintisiz).
@export var exit_fade_color: Color = Color(0.03, 0.04, 0.06, 1.0)

@onready var _nav: HBoxContainer = %NavMenu
@onready var _play_button: Button = %PlayButton
@onready var _shop_button: Button = %ShopButton
@onready var _stats_button: Button = %StatsButton
@onready var _settings_button: Button = %SettingsButton
@onready var _quit_button: Button = %QuitButton
@onready var _stats_window: MenuWindow = %StatsWindow
@onready var _shop_window: MenuWindow = %ShopWindow
@onready var _settings_window: MenuWindow = %SettingsWindow
@onready var _currency_label: Label = %CurrencyLabel
@onready var _gold_icon: TextureRect = get_node_or_null("%GoldIcon") as TextureRect
## Altın ikonu + sayıyı tutan kutu (zıplama/giriş animasyonu için).
## Etiket doğrudan kökteyse etiketin kendisi kullanılır (kökü saklamamak için).
@onready var _currency_bar: Control = _currency_label if _currency_label.get_parent() == self else _currency_label.get_parent() as Control
## Arka plan + adamlar: "kamera" bu düğümü ölçekleyip sarsar.
## Sahnede yoksa _ensure_scene_nodes() hepsini koddan kurar.
var _stage: Control = null
var _man: TextureRect = null
var _game_name: Control = null
var _space_prompt: Control = null

var _shown_currency: float = 0.0
var _currency_tween: Tween = null
var _t: float = 0.0

var _state: MenuState = MenuState.MENU
var _intro_tweens: Array[Tween] = []
var _shake: float = 0.0
var _game_name_base: Vector2 = Vector2.ZERO
var _flash: ColorRect = null
var _fade: ColorRect = null
var _burst: Control = null
var _burst_t: float = 1.0
var _burst_angles: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	var tree: SceneTree = get_tree()
	tree.paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(SquadManager):
		SquadManager.set_match_state(SquadManager.MatchState.INTRO)
	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("set_gameplay_ui_visible"):
		ProgressionManager.set_gameplay_ui_visible(false)

	_play_button.pressed.connect(_on_play_pressed)
	_shop_button.pressed.connect(_shop_window.open)
	_stats_button.pressed.connect(_stats_window.open)
	_settings_button.pressed.connect(_settings_window.open)
	_quit_button.pressed.connect(_on_quit_pressed)
	for w: MenuWindow in _windows():
		w.closed.connect(_on_window_closed)

	if is_instance_valid(StatsManager):
		_shown_currency = float(StatsManager.get_currency())
		StatsManager.currency_changed.connect(_on_currency_changed)
	_currency_label.text = str(int(_shown_currency))
	_ensure_scene_nodes()
	_setup_quit_button()
	_space_prompt.visible = false
	_build_fx_layers()
	_play_button.grab_focus.call_deferred()
	if play_intro:
		_play_intro()


func _process(delta: float) -> void:
	_t += delta
	if gold_pulse_speed > 0.0 and _gold_icon != null:
		var p: float = 0.5 + 0.5 * sin(_t * gold_pulse_speed)
		_gold_icon.pivot_offset = _gold_icon.size * 0.5
		_gold_icon.scale = Vector2.ONE * (1.0 + p * 0.06)
		_gold_icon.modulate = Color(1.0 + p * 0.18, 1.0 + p * 0.14, 1.0, 1.0)

	if _state == MenuState.AWAIT_SPACE:
		var s: float = 0.5 + 0.5 * sin(_t * 4.0)
		_space_prompt.pivot_offset = _space_prompt.size * 0.5
		_space_prompt.scale = Vector2.ONE * (1.0 + s * 0.07)
		_space_prompt.modulate.a = 0.6 + s * 0.4

	_update_shake(delta)
	if _burst_t < 1.0:
		_burst_t = minf(1.0, _burst_t + delta / burst_time)
		_burst.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var key_ev: InputEventKey = event as InputEventKey
	if _state == MenuState.AWAIT_SPACE:
		var joy_ev: InputEventJoypadButton = event as InputEventJoypadButton
		var is_space: bool = key_ev != null and key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_SPACE
		var is_joy: bool = joy_ev != null and joy_ev.pressed and joy_ev.button_index == JOY_BUTTON_A
		if is_space or is_joy:
			get_viewport().set_input_as_handled()
			_do_punch()
		return
	if _state != MenuState.MENU:
		return
	# Açık pencere yoksa ESC ayarları açar (pencereler kendi ESC'lerini önce yakalar).
	if key_ev != null and key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
		if not _any_window_open():
			get_viewport().set_input_as_handled()
			_settings_window.open()


func _windows() -> Array[MenuWindow]:
	return [_stats_window, _shop_window, _settings_window]


func _any_window_open() -> bool:
	for w: MenuWindow in _windows():
		if w.is_open:
			return true
	return false


func _on_window_closed() -> void:
	# Pencere kapanınca klavye ile gezinme için odağı geri ver.
	if _state == MenuState.MENU:
		_play_button.grab_focus.call_deferred()


# --- Butonlar -------------------------------------------------------------------

func _on_play_pressed() -> void:
	if _state != MenuState.MENU:
		return
	_state = MenuState.LEAVING_MENU
	# Oyun müziği menüde başlamaz; oyun sahnesi açıldığı an çalar (AudioManager sahne geçişinde).
	# Burada yalnızca önceden yüklenir ki sahne açılınca gecikmesiz başlasın.
	if is_instance_valid(AudioManager) and AudioManager.has_method("warm_gameplay_music"):
		AudioManager.warm_gameplay_music()
	_hide_menu_ui()


func _on_quit_pressed() -> void:
	if _state != MenuState.MENU:
		return
	if is_instance_valid(StatsManager):
		StatsManager.save_profile()
	get_tree().quit()


# --- Yumruk geçişi ---------------------------------------------------------------

## Nav menü, çıkış ve altın kapanır; yalnızca oyun adı (ve sahne) kalır.
func _hide_menu_ui() -> void:
	for tw: Tween in _intro_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_intro_tweens.clear()
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()

	var to_hide: Array[Control] = []
	for b: Node in _nav.get_children():
		if b is Control:
			to_hide.append(b as Control)
	to_hide.append(_quit_button)
	to_hide.append(_currency_bar)

	var tw_hide: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	var i: int = 0
	for c: Control in to_hide:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.focus_mode = Control.FOCUS_NONE
		var d: float = float(i) * 0.04
		tw_hide.tween_property(c, "modulate:a", 0.0, menu_hide_time).set_delay(d)
		tw_hide.tween_property(c, "position:y", c.position.y + 40.0, menu_hide_time).set_delay(d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		i += 1
	await tw_hide.finished
	for c: Control in to_hide:
		c.visible = false
	_nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_show_space_prompt()


func _show_space_prompt() -> void:
	_space_prompt.visible = true
	_space_prompt.modulate.a = 0.0
	_space_prompt.pivot_offset = _space_prompt.size * 0.5
	_space_prompt.scale = Vector2.ONE * 0.6
	var tw: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(_space_prompt, "modulate:a", 1.0, 0.25)
	tw.tween_property(_space_prompt, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	if _state == MenuState.LEAVING_MENU:
		_state = MenuState.AWAIT_SPACE


func _do_punch() -> void:
	_state = MenuState.PUNCH
	_game_name_base = _game_name.position

	# İstem "basıldı" hissiyle kaybolur.
	var tw_prompt: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw_prompt.tween_property(_space_prompt, "scale", Vector2.ONE * 1.3, 0.15)
	tw_prompt.tween_property(_space_prompt, "modulate:a", 0.0, 0.15)

	# Kamera vuruş noktasına odaklanır.
	var impact_local: Vector2 = _man.position + _man.size * impact_point_uv
	_stage.pivot_offset = impact_local
	_man.pivot_offset = Vector2(_man.size.x * 0.5, _man.size.y)

	# 1) Gerilim: yavaşça yaklaş, adam hafifçe çömelir.
	var tw_wind: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw_wind.tween_property(_stage, "scale", Vector2.ONE * windup_zoom, windup_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw_wind.tween_property(_man, "scale", Vector2(1.04, 0.95), windup_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw_wind.tween_property(_game_name, "modulate:a", 0.75, windup_time)
	await tw_wind.finished

	# 2) VURUŞ: tek karede doku değişir, ani zoom, flaş, çizgiler, sarsıntı.
	if punch_texture != null:
		_man.texture = punch_texture
	_stage.scale = Vector2.ONE * impact_zoom
	_stage.rotation = deg_to_rad(-impact_tilt_deg)
	_man.scale = Vector2(1.14, 0.9)
	_man.modulate = Color(2.6, 2.6, 2.6, 1.0)
	_game_name.modulate.a = 1.0
	_flash.color.a = flash_alpha
	_shake = shake_strength
	_start_burst()
	_play_punch_sound()

	# Hitstop: her şey bir an donar, sonra oturur.
	var tw_hit: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw_hit.tween_property(_flash, "color:a", 0.0, flash_time).set_delay(hitstop_time * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_hit.tween_property(_man, "modulate", Color.WHITE, 0.14).set_delay(hitstop_time)
	tw_hit.tween_property(_man, "scale", Vector2.ONE, 0.45).set_delay(hitstop_time).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw_hit.tween_property(_stage, "scale", Vector2.ONE * settle_zoom, 0.5).set_delay(hitstop_time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw_hit.tween_property(_stage, "rotation", 0.0, 0.6).set_delay(hitstop_time).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await tw_hit.finished
	if post_punch_hold > 0.0:
		await get_tree().create_timer(post_punch_hold, true, false, true).timeout
	_go_to_game()


## Kamera içeri dalarken ekran kararır, sonra GameManager oyunu yükler.
func _go_to_game() -> void:
	_state = MenuState.TRANSITION
	_fade.visible = true
	var tw: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(_stage, "scale", Vector2.ONE * settle_zoom * 1.25, exit_fade_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_game_name, "modulate:a", 0.0, exit_fade_time * 0.8)
	tw.tween_property(_fade, "color:a", 1.0, exit_fade_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if is_instance_valid(GameManager):
		GameManager.restart_game()


func _play_punch_sound() -> void:
	if not is_instance_valid(AudioManager):
		return
	if punch_sounds.is_empty():
		AudioManager.play_card_land(true)
		return
	var stream: AudioStream = punch_sounds[randi() % punch_sounds.size()]
	AudioManager.play_ui_stream(stream, punch_volume_db, randf_range(0.95, 1.05))


func _update_shake(delta: float) -> void:
	if _shake <= 0.0:
		return
	_shake *= exp(-shake_decay * delta)
	if _shake < 0.4:
		_shake = 0.0
		_stage.position = Vector2.ZERO
		_game_name.position = _game_name_base
		return
	var off: Vector2 = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake
	_stage.position = off
	_game_name.position = _game_name_base + off * 0.45


# --- Sahne kurulumu ---------------------------------------------------------------

func _find_control(node_name: String) -> Control:
	var n: Node = get_node_or_null("%" + node_name)
	if n == null:
		n = get_node_or_null(node_name)
	if n == null:
		n = get_node_or_null("Stage/" + node_name)
	return n as Control


## Stage (arka plan + adam), SpacePrompt vb. sahnede yoksa koddan oluşturur.
func _ensure_scene_nodes() -> void:
	_man = _find_control("ManSprite") as TextureRect
	_game_name = _find_control("GameName")
	if _game_name == null:
		_game_name = Control.new()
		add_child(_game_name)
	var background: Control = _find_control("Background")

	_stage = _find_control("Stage")
	if _stage == null:
		_stage = Control.new()
		_stage.name = "Stage"
		_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
		_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_stage)
		move_child(_stage, 0)
		if background != null:
			background.reparent(_stage, false)
		if _man != null:
			_man.reparent(_stage, false)

	if _man == null:
		_man = TextureRect.new()
		_man.name = "ManSprite"
		_man.set_anchors_preset(Control.PRESET_CENTER)
		_man.offset_left = -368.0
		_man.offset_top = -53.0
		_man.offset_right = 356.0
		_man.offset_bottom = 454.0
		_stage.add_child(_man)
	_man.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if idle_texture != null:
		_man.texture = idle_texture

	_space_prompt = _find_control("SpacePrompt")
	if _space_prompt == null:
		var lbl: Label = Label.new()
		lbl.name = "SpacePrompt"
		lbl.text = space_prompt_text
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lbl)
		lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		lbl.offset_left = -200.0
		lbl.offset_right = 200.0
		lbl.offset_bottom = -space_prompt_bottom_margin
		lbl.offset_top = -space_prompt_bottom_margin - space_prompt_height
		lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
		lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_space_prompt = lbl
		var windows: Node = get_node_or_null("Windows")
		if windows != null:
			move_child(lbl, windows.get_index())
	# Yazı stili her durumda (sahnede olsa da) uygulanır.
	if space_prompt_font != null:
		_space_prompt.add_theme_font_override("font", space_prompt_font)
	_space_prompt.add_theme_color_override("font_color", space_prompt_color)
	_space_prompt.add_theme_color_override("font_outline_color", space_prompt_outline_color)
	_space_prompt.add_theme_constant_override("outline_size", 14)
	_space_prompt.add_theme_font_size_override("font_size", space_prompt_font_size)


func _setup_quit_button() -> void:
	_quit_button.text = ""
	_quit_button.tooltip_text = "ÇIKIŞ"
	_quit_button.expand_icon = true
	_quit_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if quit_anchor_bottom_right:
		_quit_button.custom_minimum_size = quit_button_size
		_quit_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_quit_button.offset_left = -quit_button_margin.x - quit_button_size.x
		_quit_button.offset_top = -quit_button_margin.y - quit_button_size.y
		_quit_button.offset_right = -quit_button_margin.x
		_quit_button.offset_bottom = -quit_button_margin.y
		_quit_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_quit_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var nav_btn: MenuNavButton = _quit_button as MenuNavButton
	if nav_btn != null and quit_sheet != null:
		nav_btn.setup_hover_sheet(quit_sheet, quit_sheet_frames, quit_sheet_fps)


# --- Efekt katmanları ---------------------------------------------------------------

func _build_fx_layers() -> void:
	_burst = Control.new()
	_burst.name = "ImpactBurst"
	_burst.set_anchors_preset(Control.PRESET_FULL_RECT)
	_burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_burst.draw.connect(_draw_burst)
	add_child(_burst)
	move_child(_burst, _stage.get_index() + 1)

	_flash = ColorRect.new()
	_flash.name = "ImpactFlash"
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_flash)

	_fade = ColorRect.new()
	_fade.name = "ExitFade"
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(exit_fade_color, 0.0)
	_fade.visible = false
	add_child(_fade)


func _start_burst() -> void:
	_burst_angles.clear()
	for i: int in range(burst_rays):
		var base: float = TAU * float(i) / float(maxi(1, burst_rays))
		_burst_angles.append(base + randf_range(-0.18, 0.18))
	_burst_t = 0.0
	_burst.queue_redraw()


func _draw_burst() -> void:
	if _burst_t >= 1.0:
		return
	var center: Vector2 = _man.get_global_transform() * (_man.size * impact_point_uv) - _burst.global_position
	var e: float = 1.0 - pow(1.0 - _burst_t, 3.0)  # ease-out
	var fade: float = 1.0 - _burst_t
	# Genişleyen halka.
	_burst.draw_arc(center, lerpf(40.0, 360.0, e), 0.0, TAU, 48, Color(1.0, 1.0, 1.0, fade * 0.9), lerpf(18.0, 2.0, e))
	# Dışa fırlayan hız çizgileri.
	for i: int in range(_burst_angles.size()):
		var dir: Vector2 = Vector2.from_angle(_burst_angles[i])
		var len_mul: float = 1.0 if i % 2 == 0 else 0.65
		var r0: float = lerpf(70.0, 420.0, e)
		var r1: float = r0 + lerpf(260.0, 40.0, e) * len_mul
		var col: Color = Color(1.0, 0.95, 0.85, fade) if i % 3 != 0 else Color(1.0, 0.35, 0.3, fade)
		_burst.draw_line(center + dir * r0, center + dir * r1, col, lerpf(12.0, 2.0, e) * len_mul)


# --- Altın -----------------------------------------------------------------------

func _on_currency_changed(new_amount: int, delta: int) -> void:
	if _currency_tween != null and _currency_tween.is_valid():
		_currency_tween.kill()
	_currency_tween = create_tween().set_ignore_time_scale(true)
	_currency_tween.tween_method(_set_shown_currency, _shown_currency, float(new_amount), currency_count_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Harcamada kırmızı, kazançta beyaz parlama + küçük zıplama.
	_currency_bar.pivot_offset = _currency_bar.size * 0.5
	_currency_bar.scale = Vector2.ONE * (0.95 if delta < 0 else 1.08)
	_currency_label.modulate = Color(1.0, 0.55, 0.5, 1.0) if delta < 0 else Color(1.6, 1.6, 1.6, 1.0)
	var tw: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(_currency_bar, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_currency_label, "modulate", Color.WHITE, 0.4)


func _set_shown_currency(v: float) -> void:
	_shown_currency = v
	_currency_label.text = str(int(round(v)))


# --- Giriş -----------------------------------------------------------------------

func _play_intro() -> void:
	# Konteynerlar yerleşimi bitirsin, sonra animasyonu başlat.
	await get_tree().process_frame
	_fade_slide(_currency_bar, Vector2(40.0, 0.0), 0.15)
	var i: int = 0
	for b: Node in _nav.get_children():
		if b is Control:
			_fade_slide(b as Control, Vector2(-50.0, 0.0), 0.2 + float(i) * intro_stagger)
			i += 1
	_fade_slide(_quit_button, Vector2(40.0, 0.0), 0.2 + float(i) * intro_stagger)


func _fade_slide(c: Control, from_offset: Vector2, delay: float) -> void:
	var target: Vector2 = c.position
	c.position = target + from_offset
	c.modulate.a = 0.0
	var tw: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.35).set_delay(delay)
	tw.tween_property(c, "position", target, 0.45).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_intro_tweens.append(tw)
