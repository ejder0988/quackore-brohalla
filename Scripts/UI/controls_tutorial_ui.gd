extends CanvasLayer

## Oyunun ilk açılışında bir kez gösterilen basit kontrol öğreticisi (WASD animasyonu + Q tuşu).
## Oyuncu iki kontrolü de kullanınca (veya süre dolunca) kaybolur; bir daha hiç gösterilmez.

const SAVE_PATH: String = "user://tutorial.cfg"
const SAVE_SECTION: String = "tutorial"
const SAVE_KEY: String = "controls_shown"
const FONT: Font = preload("res://Fonts/ka1.ttf")
const WASD_SHEET: Texture2D = preload("res://Sprites/asd.png")
const Q_TEXTURE: Texture2D = preload("res://Sprites/Q_key.png")

@export_group("Animasyon")
## WASD sprite sheet'indeki kare sayısı (yatay şerit).
@export var wasd_frame_count: int = 12
@export_range(1.0, 30.0, 0.5, "suffix:fps") var wasd_fps: float = 8.0
@export_range(1.0, 10.0, 0.5) var wasd_scale: float = 4.0
@export_range(1.0, 12.0, 0.5) var q_scale: float = 7.0

@export_group("Süreler")
## Oyuncu iki kontrolü de kullansa bile en az bu kadar ekranda kalır.
@export_range(0.0, 10.0, 0.5, "suffix:sn") var min_visible_time: float = 3.0
## Kontroller kullanılmasa da bu süre sonunda kaybolur.
@export_range(2.0, 30.0, 0.5, "suffix:sn") var max_visible_time: float = 12.0
@export_range(0.1, 2.0, 0.05, "suffix:sn") var fade_duration: float = 0.5

@export_group("Yerleşim")
## Ekranın altından yukarı mesafe (piksel).
@export var bottom_margin: float = 150.0
@export var font_size: int = 20

var _root: Control = null
var _wasd_atlas: AtlasTexture = null
var _wasd_rect: TextureRect = null
var _q_rect: TextureRect = null
var _frame: int = 0
var _frame_timer: float = 0.0
var _visible_time: float = 0.0
var _q_anim_t: float = 0.0
var _used_move: bool = false
var _used_q: bool = false
var _is_showing: bool = false
var _is_closing: bool = false


## Öğretici daha önce gösterilmediyse oluşturup ekler.
static func show_if_needed(parent: Node) -> void:
	if parent == null or has_been_shown():
		return
	var ui: CanvasLayer = (load("res://Scripts/UI/controls_tutorial_ui.gd") as GDScript).new()
	ui.name = "ControlsTutorialUI"
	parent.add_child(ui)


static func has_been_shown() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	return bool(cfg.get_value(SAVE_SECTION, SAVE_KEY, false))


static func _mark_shown() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value(SAVE_SECTION, SAVE_KEY, true)
	cfg.save(SAVE_PATH)


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root.modulate.a = 0.0


func _process(delta: float) -> void:
	if _is_closing:
		return

	var gameplay_active: bool = is_instance_valid(SquadManager) and SquadManager.is_gameplay_active()
	if not _is_showing:
		if gameplay_active:
			_begin_show()
		return

	# Kart seçimi vb. sırasında gizlen, süre sayma.
	_root.visible = gameplay_active
	if not gameplay_active:
		return

	_animate(delta)
	_visible_time += delta

	if Input.get_vector("move_left", "move_right", "move_up", "move_down") != Vector2.ZERO:
		_used_move = true
	if InputMap.has_action("switch_control") and Input.is_action_pressed("switch_control"):
		_used_q = true

	var both_used: bool = _used_move and _used_q
	if (both_used and _visible_time >= min_visible_time) or _visible_time >= max_visible_time:
		_close()


func _begin_show() -> void:
	_is_showing = true
	_mark_shown()  # Bir kez görüldü; oyun kapansa bile tekrar çıkmaz.
	var tw: Tween = create_tween().set_ignore_time_scale(true)
	tw.tween_property(_root, "modulate:a", 1.0, fade_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _close() -> void:
	_is_closing = true
	var tw: Tween = create_tween().set_ignore_time_scale(true)
	tw.tween_property(_root, "modulate:a", 0.0, fade_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)


func _animate(delta: float) -> void:
	if wasd_frame_count > 1 and wasd_fps > 0.0:
		_frame_timer += delta
		var step: float = 1.0 / wasd_fps
		while _frame_timer >= step:
			_frame_timer -= step
			_frame = (_frame + 1) % wasd_frame_count
			_update_wasd_region()

	# Q tuşu basılıyormuş gibi hafifçe ezilip büyür.
	_q_anim_t += delta
	if is_instance_valid(_q_rect):
		var pulse: float = 1.0 + sin(_q_anim_t * 5.0) * 0.08
		_q_rect.scale = Vector2(pulse, pulse)


func _update_wasd_region() -> void:
	if _wasd_atlas == null:
		return
	var fw: float = float(WASD_SHEET.get_width()) / float(maxi(1, wasd_frame_count))
	_wasd_atlas.region = Rect2(fw * float(_frame), 0.0, fw, float(WASD_SHEET.get_height()))


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 72)
	row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_bottom = -bottom_margin
	_root.add_child(row)

	# WASD
	_wasd_atlas = AtlasTexture.new()
	_wasd_atlas.atlas = WASD_SHEET
	_update_wasd_region()
	var frame_w: float = float(WASD_SHEET.get_width()) / float(maxi(1, wasd_frame_count))
	_wasd_rect = _make_icon(_wasd_atlas, Vector2(frame_w, float(WASD_SHEET.get_height())) * wasd_scale)
	row.add_child(_make_column(_wasd_rect, "HAREKET"))

	# Q
	_q_rect = _make_icon(Q_TEXTURE, Vector2(Q_TEXTURE.get_size()) * q_scale)
	row.add_child(_make_column(_q_rect, "TIKLA: ASKER DEGISTIR\nBASILI TUT: MOD DEGISTIR"))


func _make_icon(tex: Texture2D, icon_size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = icon_size
	r.pivot_offset = icon_size * 0.5
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _make_column(icon: TextureRect, text: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 10)

	var icon_holder := CenterContainer.new()
	icon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_holder.add_child(icon)
	col.add_child(icon_holder)

	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.96))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	label.add_theme_constant_override("outline_size", 6)
	col.add_child(label)
	return col
