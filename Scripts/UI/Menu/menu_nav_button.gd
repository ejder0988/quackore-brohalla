class_name MenuNavButton
extends Button

## Ana menünün sol altındaki sprite butonu. Üzerine gelince soldaki el işareti (Marker)
## kayarak belirir. Klavye odağı da aynı efekti verir.

## Marker'ın tonu (el sprite'ı için beyaz = orijinal renk).
@export var marker_color: Color = Color(1.0, 1.0, 1.0, 1.0)
## Hover'da marker'ın kayacağı mesafe.
@export_range(0.0, 40.0, 1.0) var marker_slide: float = 14.0
@export_range(0.02, 0.5, 0.01, "suffix:sn") var anim_time: float = 0.12
@export var play_hover_sound: bool = true

@export_group("Hover Sprite Animasyonu")
## Yatay sprite sheet (kareler soldan sağa). Atanırsa butonun ikonu olur:
## normalde ilk kare görünür, üzerine gelince animasyon oynar.
@export var hover_sheet: Texture2D = null
## Sheet'teki kare sayısı.
@export_range(1, 64, 1) var hover_frames: int = 1
@export_range(1.0, 60.0, 1.0, "suffix:fps") var hover_fps: float = 16.0
## Mouse ayrılınca animasyon geriye doğru ilk kareye dönsün mü (yoksa anında döner).
@export var hover_reverse_on_exit: bool = true

@onready var _marker: Control = get_node_or_null("Marker") as Control

var _tween: Tween = null
var _highlighted: bool = false
var _sheet_atlas: AtlasTexture = null
var _sheet_frame: float = 0.0
var _sheet_tween: Tween = null


func _ready() -> void:
	mouse_entered.connect(_set_highlight.bind(true, true))
	mouse_exited.connect(func() -> void:
		if not has_focus():
			_set_highlight(false, false)
	)
	focus_entered.connect(_set_highlight.bind(true, false))
	focus_exited.connect(_set_highlight.bind(false, false))
	pressed.connect(func() -> void:
		if is_instance_valid(AudioManager):
			AudioManager.play_card_select()
	)
	if _marker != null:
		_marker.modulate = Color(marker_color, 0.0)
	_setup_hover_sheet()
	resized.connect(_place_marker)
	_place_marker()


func _place_marker() -> void:
	if _marker == null:
		return
	_marker.position.y = (size.y - _marker.size.y) * 0.5
	if not _highlighted:
		_marker.position.x = 0.0


func _set_highlight(on: bool, with_sound: bool) -> void:
	if _highlighted == on:
		return
	_highlighted = on
	if on and with_sound and play_hover_sound and is_instance_valid(AudioManager) and is_visible_in_tree():
		AudioManager.play_card_hover()
	_animate_hover_sheet(on)
	if _marker == null:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_tween.tween_property(_marker, "modulate:a", 1.0 if on else 0.0, anim_time)
	_tween.tween_property(_marker, "position:x", marker_slide if on else 0.0, anim_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# --- Sprite sheet ---------------------------------------------------------------

## Sprite sheet'i koddan atar (ör. ana menü çıkış butonu).
func setup_hover_sheet(sheet: Texture2D, frames: int, fps: float) -> void:
	hover_sheet = sheet
	hover_frames = frames
	hover_fps = fps
	_setup_hover_sheet()


func _setup_hover_sheet() -> void:
	if hover_sheet == null or hover_frames <= 1:
		return
	_sheet_atlas = AtlasTexture.new()
	_sheet_atlas.atlas = hover_sheet
	icon = _sheet_atlas
	_set_sheet_frame(0.0)


func _set_sheet_frame(f: float) -> void:
	_sheet_frame = f
	if _sheet_atlas == null:
		return
	var fw: float = float(hover_sheet.get_width()) / float(hover_frames)
	var idx: int = clampi(int(floor(f)), 0, hover_frames - 1)
	var r: Rect2 = Rect2(fw * float(idx), 0.0, fw, float(hover_sheet.get_height()))
	if _sheet_atlas.region != r:
		_sheet_atlas.region = r
		queue_redraw()


func _animate_hover_sheet(on: bool) -> void:
	if _sheet_atlas == null:
		return
	if _sheet_tween != null and _sheet_tween.is_valid():
		_sheet_tween.kill()
	if not on and not hover_reverse_on_exit:
		_set_sheet_frame(0.0)
		return
	# Son karede durması için hedef (frames - 0.001); geri dönüşte 0.
	var target: float = float(hover_frames) - 0.001 if on else 0.0
	var dur: float = absf(target - _sheet_frame) / hover_fps
	if dur <= 0.001:
		_set_sheet_frame(target)
		return
	_sheet_tween = create_tween().set_ignore_time_scale(true)
	_sheet_tween.tween_method(_set_sheet_frame, _sheet_frame, target, dur)
