extends Control
class_name IntroLogo

## Oyun açılışında gösterilen logo girişi.
## Entrance/AnimationPlayer içindeki "start" animasyonunu oynatır, bitince ana menüye geçer.

@export_group("Sahne Geçişi")
## Giriş bittikten sonra açılacak sahne
@export_file("*.tscn") var next_scene_path: String = "res://Scenes/main_menu.tscn"
## Animasyon bittikten sonra sahne değişmeden önce beklenecek süre (sn)
@export var post_delay: float = 0.15

@export_group("Atlama")
## Herhangi bir tuş / tıklama ile girişi atlamaya izin ver (kapalıyken logo sonuna kadar oynar)
@export var allow_skip: bool = false

@onready var _entrance: ColorRect = $Entrance
@onready var _icon: Sprite2D = $Entrance/Icon
@onready var _anim: AnimationPlayer = $Entrance/AnimationPlayer

var _finished: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Autoload'ların oyun içi HUD'unu (süre, istatistik vb.) girişte gizle.
	if is_instance_valid(SquadManager):
		SquadManager.set_match_state(SquadManager.MatchState.INTRO)
	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("set_gameplay_ui_visible"):
		ProgressionManager.set_gameplay_ui_visible(false)
	_entrance.visible = true
	_center_icon()
	get_viewport().size_changed.connect(_center_icon)
	_anim.animation_finished.connect(_on_animation_finished)
	_anim.play(&"start")


func _center_icon() -> void:
	_icon.position = get_viewport_rect().size * 0.5


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"start":
		_go_next()


func _go_next() -> void:
	if _finished:
		return
	_finished = true
	if post_delay > 0.0:
		await get_tree().create_timer(post_delay).timeout
	var err: Error = get_tree().change_scene_to_file(next_scene_path)
	if err != OK:
		push_error("[IntroLogo] Sahne yüklenemedi: %s (%d)" % [next_scene_path, err])


func _unhandled_input(event: InputEvent) -> void:
	if not allow_skip or _finished:
		return
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed)
	if pressed:
		get_viewport().set_input_as_handled()
		_anim.stop()
		_go_next()
