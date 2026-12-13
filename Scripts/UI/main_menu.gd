class_name MainMenu
extends Control

## Ana Menü. Tüm arayüz Scenes/main_menu.tscn içinde durur; bu script yalnızca
## butonları pencerelere bağlar ve altın sayacını günceller.

@export_group("Altın Sayacı")
## Sayı değişince ulaşma süresi (sayarak artar/azalır).
@export_range(0.05, 2.0, 0.05, "suffix:sn") var currency_count_time: float = 0.5
## Altın ikonunun nabız hızı.
@export_range(0.0, 10.0, 0.1) var gold_pulse_speed: float = 2.4

@export_group("Giriş Animasyonu")
@export var play_intro: bool = true
@export_range(0.0, 1.0, 0.01, "suffix:sn") var intro_stagger: float = 0.07

@onready var _nav: VBoxContainer = %NavMenu
@onready var _play_button: Button = %PlayButton
@onready var _shop_button: Button = %ShopButton
@onready var _stats_button: Button = %StatsButton
@onready var _settings_button: Button = %SettingsButton
@onready var _quit_button: Button = %QuitButton
@onready var _stats_window: MenuWindow = %StatsWindow
@onready var _shop_window: MenuWindow = %ShopWindow
@onready var _settings_window: MenuWindow = %SettingsWindow
@onready var _currency_label: Label = %CurrencyLabel
@onready var _gold_icon: TextureRect = %GoldIcon
## Altın ikonu + sayıyı tutan kutu (zıplama/giriş animasyonu için).
@onready var _currency_bar: Control = _currency_label.get_parent() as Control

var _shown_currency: float = 0.0
var _currency_tween: Tween = null
var _t: float = 0.0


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
	_play_button.grab_focus.call_deferred()
	if play_intro:
		_play_intro()


func _process(delta: float) -> void:
	_t += delta
	if gold_pulse_speed > 0.0:
		var p: float = 0.5 + 0.5 * sin(_t * gold_pulse_speed)
		_gold_icon.pivot_offset = _gold_icon.size * 0.5
		_gold_icon.scale = Vector2.ONE * (1.0 + p * 0.06)
		_gold_icon.modulate = Color(1.0 + p * 0.18, 1.0 + p * 0.14, 1.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	# Açık pencere yoksa ESC ayarları açar (pencereler kendi ESC'lerini önce yakalar).
	var key_ev: InputEventKey = event as InputEventKey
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
	_play_button.grab_focus.call_deferred()


# --- Butonlar -------------------------------------------------------------------

func _on_play_pressed() -> void:
	if is_instance_valid(GameManager):
		GameManager.restart_game()


func _on_quit_pressed() -> void:
	if is_instance_valid(StatsManager):
		StatsManager.save_profile()
	get_tree().quit()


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


func _fade_slide(c: Control, from_offset: Vector2, delay: float) -> void:
	var target: Vector2 = c.position
	c.position = target + from_offset
	c.modulate.a = 0.0
	var tw: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.35).set_delay(delay)
	tw.tween_property(c, "position", target, 0.45).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
