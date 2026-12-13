class_name GameOverUI
extends CanvasLayer

## Ölüm ekranı. Görünüm tamamen Scenes/UI/game_over_ui.tscn sahnesinden düzenlenir
## (yazılar, font, renkler, boyutlar). Bu script sadece açılış animasyonunu ve tıklamaları yönetir.
## Sahnedeki düğümler benzersiz isimle (%) bulunur; MainMenuButton / HintLabel silinebilir.

signal restart_requested()
signal main_menu_requested()

## Arka plan karartmasının açılış süresi.
@export_range(0.05, 3.0, 0.05, "suffix:sn") var backdrop_fade_time: float = 0.85
## İçeriğin (yazıların) belirme süresi.
@export_range(0.05, 3.0, 0.05, "suffix:sn") var content_fade_time: float = 0.7
## Başlık açılırken büyüyerek gelsin mi.
@export var title_pop: bool = true

@onready var _backdrop: ColorRect = get_node_or_null("%Backdrop") as ColorRect
@onready var _content: Control = get_node_or_null("%Content") as Control
@onready var _title_label: Control = get_node_or_null("%TitleLabel") as Control
@onready var _restart_btn: BaseButton = get_node_or_null("%RestartButton") as BaseButton
@onready var _menu_btn: BaseButton = get_node_or_null("%MainMenuButton") as BaseButton

var _backdrop_target_alpha: float = 0.42
var _open_tween: Tween = null
var _is_open: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if _backdrop != null:
		_backdrop_target_alpha = _backdrop.color.a
	if _restart_btn != null:
		_restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	if _menu_btn != null:
		_menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())


func show_game_over() -> void:
	if _is_open:
		return
	_is_open = true
	visible = true

	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()

	_open_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	if _backdrop != null:
		_backdrop.color.a = 0.0
		_open_tween.tween_property(_backdrop, "color:a", _backdrop_target_alpha, backdrop_fade_time) \
			.set_delay(0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _content != null:
		_content.modulate.a = 0.0
		_open_tween.tween_property(_content, "modulate:a", 1.0, content_fade_time) \
			.set_delay(0.55).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	if title_pop and _title_label != null:
		# Container içinde scale, pivot ortadaysa düzgün görünür.
		_title_label.pivot_offset = _title_label.size * 0.5
		_title_label.scale = Vector2(1.6, 1.6)
		_open_tween.tween_property(_title_label, "scale", Vector2.ONE, content_fade_time) \
			.set_delay(0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_game_over() -> void:
	_is_open = false
	visible = false
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
		_open_tween = null
