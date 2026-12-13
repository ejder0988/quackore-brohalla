class_name CardUnitPreview
extends Control

## Kart ekranlarının altındaki asker kutusu (sahne: Scenes/UI/card_unit_preview.tscn).
## Solda askerin şu anki hali, ortada sabit ok, sağda bir üst seviyesi.
## Yerleşim, stiller, yazı tipleri, portre boyutları ve okun şekli sahneden düzenlenir.
## Kök Control boyutunu %Card içeriğinden alır; animasyonlar içteki %Card üzerinde oynar (container yerleşimini bozmaz).

@export_group("Renkler")
## Bu kart seçimiyle gerçekten seviye atlanıyorsa ok bu renkte olur ve "+1 LV" görünür.
@export var level_up_color: Color = Color(1.0, 0.86, 0.30, 1.0)
## Seviye atlanmıyorsa (sadece bir üst seviye bilgisi) ok bu renkte olur.
@export var same_color: Color = Color(0.62, 0.65, 0.72, 1.0)

@export_group("Geçiş Animasyonu")
## Sıradaki askere geçerken kutunun yana kayma mesafesi.
@export_range(0.0, 1200.0, 10.0, "suffix:px") var slide_distance: float = 240.0
@export_range(0.05, 1.5, 0.01, "suffix:sn") var enter_duration: float = 0.42
@export_range(0.05, 1.5, 0.01, "suffix:sn") var exit_duration: float = 0.26

@onready var _card: PanelContainer = %Card
@onready var _name_label: Label = %NameLabel
@onready var _counter_label: Label = %CounterLabel
@onready var _before_portrait: TextureRect = %BeforePortrait
@onready var _before_label: Label = %BeforeLabel
@onready var _after_portrait: TextureRect = %AfterPortrait
@onready var _after_label: Label = %AfterLabel
@onready var _arrow: Polygon2D = %Arrow
@onready var _level_up_tag: Label = %LevelUpTag

var _level_up: bool = false
var _tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	_card.resized.connect(_sync_pivots)
	_after_portrait.resized.connect(_sync_pivots)
	# Kök boyutu içeriğe göre ayarlanır.
	_card.minimum_size_changed.connect(_fit_to_card)
	_fit_to_card()
	_sync_pivots()


## preview: name, counter, accent, before_tex, before_text, after_tex, after_text, level_up.
func apply(preview: Dictionary) -> void:
	if not is_node_ready():
		await ready
	_level_up = bool(preview.get("level_up", false))

	_name_label.text = String(preview.get("name", ""))
	if preview.has("accent"):
		var accent: Color = preview["accent"]
		_name_label.add_theme_color_override("font_color", HudIcons.readable_color(accent))
	_counter_label.text = String(preview.get("counter", ""))
	_counter_label.get_parent().visible = not _counter_label.text.is_empty()

	_before_portrait.texture = preview.get("before_tex", null) as Texture2D
	_before_label.text = String(preview.get("before_text", ""))
	_after_portrait.texture = preview.get("after_tex", null) as Texture2D
	_after_label.text = String(preview.get("after_text", ""))

	_arrow.color = level_up_color if _level_up else same_color
	_level_up_tag.visible = _level_up


## Kutuyu içeri getirir. direction: +1 sağdan kayarak (sıradaki asker), 0 yerinde büyüyerek (ilk açılış).
func play_enter(direction: int = 0, delay: float = 0.0) -> void:
	if not is_node_ready():
		await ready
	_kill_tween()
	_sync_pivots()
	_card.position = Vector2(slide_distance * float(direction), 0.0)
	_card.scale = Vector2(0.9, 0.9)
	_card.modulate.a = 0.0
	_tween = create_tween().set_parallel(true)
	_tween.set_ignore_time_scale(true)
	_tween.tween_property(_card, "position", Vector2.ZERO, enter_duration).set_delay(delay) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_card, "scale", Vector2.ONE, enter_duration).set_delay(delay) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_card, "modulate:a", 1.0, enter_duration * 0.6).set_delay(delay)
	if _level_up:
		# Sağdaki üst seviye portresi kutu yerleşince bir kez "pıt" diye büyür.
		_after_portrait.scale = Vector2.ONE
		_tween.tween_property(_after_portrait, "scale", Vector2(1.18, 1.18), 0.14).set_delay(delay + enter_duration * 0.8) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.chain().tween_property(_after_portrait, "scale", Vector2.ONE, 0.32) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Kutuyu dışarı çıkarır. direction: -1 sola kayarak (kartını seçti, sıradakine geçiliyor), 0 yerinde sönerek.
func play_exit(direction: int = 0) -> void:
	if not is_node_ready():
		return
	_kill_tween()
	_sync_pivots()
	_tween = create_tween().set_parallel(true)
	_tween.set_ignore_time_scale(true)
	_tween.tween_property(_card, "position", Vector2(slide_distance * float(direction), 0.0), exit_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(_card, "scale", Vector2(0.92, 0.92), exit_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(_card, "modulate:a", 0.0, exit_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _fit_to_card() -> void:
	if is_instance_valid(_card):
		custom_minimum_size = _card.get_combined_minimum_size()


func _sync_pivots() -> void:
	if is_instance_valid(_card):
		_card.pivot_offset = _card.size * 0.5
	if is_instance_valid(_after_portrait):
		_after_portrait.pivot_offset = _after_portrait.size * 0.5


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
