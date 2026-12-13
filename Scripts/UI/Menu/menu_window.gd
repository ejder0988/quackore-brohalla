class_name MenuWindow
extends Control

## Ana menüdeki açılır pencerelerin tabanı (Güçlendirmeler, İstatistikler, Ayarlar).
## Sahnede beklenen yapı: Backdrop (ColorRect) + Panel (Control) ve içinde %CloseButton.
## ESC veya arka plana tıklama pencereyi kapatır.

signal opened()
signal closed()

@export_group("Animasyon")
@export_range(0.05, 1.0, 0.01, "suffix:sn") var open_duration: float = 0.26
@export_range(0.05, 1.0, 0.01, "suffix:sn") var close_duration: float = 0.16
@export_range(0.0, 1.0, 0.01) var backdrop_alpha: float = 0.62
## Arka plana (pencere dışına) tıklayınca kapansın mı.
@export var close_on_backdrop_click: bool = true

@export_group("Görünüm")
## Açıkken pencere Godot'nun varsayılan temasını kullanır; ana menü teması buraya sızmaz.
## Panel renkleri sahnedeki "Theme Overrides > Styles" kısmından değiştirilir.
@export var use_default_godot_theme: bool = true

@onready var backdrop: ColorRect = $Backdrop
@onready var panel: Control = $Panel

var is_open: bool = false
var _tween: Tween = null


func _ready() -> void:
	if use_default_godot_theme and theme == null:
		theme = ThemeDB.get_default_theme()
	visible = false
	var close_btn: Button = get_node_or_null("%CloseButton") as Button
	if close_btn != null:
		close_btn.pressed.connect(close)
	backdrop.gui_input.connect(_on_backdrop_input)
	_on_window_ready()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		close()


func open() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	_on_window_opening()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	backdrop.color.a = 0.0
	panel.modulate.a = 0.0
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.94, 0.94)
	_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_tween.tween_property(backdrop, "color:a", backdrop_alpha, open_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(panel, "modulate:a", 1.0, open_duration).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_tween.tween_property(panel, "scale", Vector2.ONE, open_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if is_instance_valid(AudioManager):
		AudioManager.play_card_deal(0)
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_on_window_closing()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	panel.pivot_offset = panel.size * 0.5
	_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_tween.tween_property(backdrop, "color:a", 0.0, close_duration)
	_tween.tween_property(panel, "modulate:a", 0.0, close_duration)
	_tween.tween_property(panel, "scale", Vector2(0.96, 0.96), close_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(func() -> void:
		if not is_open:
			visible = false
	)
	closed.emit()


func _on_backdrop_input(event: InputEvent) -> void:
	if not close_on_backdrop_click:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		close()


# --- Alt sınıflar için kancalar ---------------------------------------------------

func _on_window_ready() -> void:
	pass


## Her açılışta içerik burada tazelenir.
func _on_window_opening() -> void:
	pass


func _on_window_closing() -> void:
	pass
