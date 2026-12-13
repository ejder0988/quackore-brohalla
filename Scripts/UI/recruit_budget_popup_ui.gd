class_name RecruitBudgetPopupUI
extends CanvasLayer

## Oyuncu tarafına bir birim katıldığında (kim öldürmüş olursa olsun) sağ üstte BUDget.png
## animasyonunu oynatır: el belirir, büyür, parlar ve altına dönüşür; sonra kayarak kaybolur.
## Art arda katılımlarda kapanmadan combo sayacı artar ve animasyon yeniden vurgulanır.

const SHEET: Texture2D = preload("res://Sprites/BUDget.png")
const FONT: Font = preload("res://Fonts/ka1.ttf")
const FRAME_SIZE: int = 32
const FLASH_FRAME: int = 7
const GOLD_FRAME: int = 10

@export_range(1.0, 8.0, 0.25) var icon_scale: float = 3.5
@export_range(4.0, 40.0, 1.0) var frames_per_second: float = 17.0
@export_range(0.2, 6.0, 0.1, "suffix:sn") var hold_duration: float = 2.6
## Kart kenarı ile ikon arasındaki iç boşluk.
@export_range(0.0, 32.0, 1.0) var card_padding: float = 3.0
## Her 32px karenin kenarlarından kırpılan boş (şeffaf) piksel; kartı ikona sıkı oturtur.
@export_range(0, 12, 1) var frame_inset: int = 4
@export_range(0.0, 80.0, 1.0) var screen_margin: float = 22.0
@export var gold_color: Color = Color(1.0, 0.82, 0.24, 1.0)
@export var play_chime: bool = true
@export var spawn_world_feedback: bool = true

enum Phase { HIDDEN, ENTER, PLAY, HOLD, EXIT }

var _frames: Array[AtlasTexture] = []
var _panel: PanelContainer = null
var _panel_style: StyleBoxFlat = null
var _icon: TextureRect = null
var _combo: Label = null
var _fx_layer: Control = null

var _phase: Phase = Phase.HIDDEN
var _phase_t: float = 0.0
var _frame_f: float = 0.0
var _last_frame: int = -1
var _combo_count: int = 0
var _last_ticks: int = 0


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_frames()
	_build_ui()
	_panel.visible = false
	if is_instance_valid(SquadManager):
		if not SquadManager.unit_converted.is_connected(_on_unit_converted):
			SquadManager.unit_converted.connect(_on_unit_converted)
		if not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.connect(_on_match_state_changed)
	set_process(false)


func _exit_tree() -> void:
	if is_instance_valid(SquadManager):
		if SquadManager.unit_converted.is_connected(_on_unit_converted):
			SquadManager.unit_converted.disconnect(_on_unit_converted)
		if SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.disconnect(_on_match_state_changed)


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state == SquadManager.MatchState.GAME_OVER or new_state == SquadManager.MatchState.INTRO:
		_hide_now()


func _on_unit_converted(unit: Node3D, old_faction_id: int, new_faction_id: int) -> void:
	if new_faction_id != SquadManager.PLAYER_FACTION_ID or old_faction_id == new_faction_id:
		return
	if spawn_world_feedback and is_instance_valid(unit):
		_spawn_world_feedback(unit)
	play_popup()


## Popup'ı oynatır; zaten açıksa combo'yu artırıp vurgular.
func play_popup() -> void:
	_last_ticks = Time.get_ticks_msec()
	set_process(true)

	if _phase == Phase.HIDDEN or _phase == Phase.EXIT:
		_combo_count = 1
		_combo.visible = false
		_frame_f = 0.0
		_last_frame = -1
		_panel.visible = true
		_panel.modulate = Color.WHITE
		_panel.scale = Vector2.ONE
		_set_phase(Phase.ENTER)
	else:
		_combo_count += 1
		_combo.text = "x%d" % _combo_count
		_combo.visible = true
		_punch_control(_combo, 1.6)
		# Elin büyüme anından yeniden oynat
		_frame_f = 4.0
		_last_frame = 3
		_set_phase(Phase.PLAY)
	_apply_frame(int(_frame_f))


func _process(_delta: float) -> void:
	# Hitstop Engine.time_scale'i yavaşlattığı için gerçek zamanla ilerle.
	var now: int = Time.get_ticks_msec()
	var dt: float = clampf(float(now - _last_ticks) / 1000.0, 0.0, 0.1)
	_last_ticks = now
	_phase_t += dt

	var target_pos: Vector2 = _get_target_position()
	match _phase:
		Phase.ENTER:
			var k: float = clampf(_phase_t / 0.22, 0.0, 1.0)
			var e: float = _ease_out_back(k)
			_panel.position = target_pos + Vector2((1.0 - e) * (_panel.size.x + screen_margin + 40.0), 0.0)
			_advance_frames(dt)
			if k >= 1.0:
				_set_phase(Phase.PLAY)
		Phase.PLAY:
			_panel.position = target_pos
			_advance_frames(dt)
			if _frame_f >= float(_frames.size() - 1):
				_set_phase(Phase.HOLD)
		Phase.HOLD:
			_panel.position = target_pos + Vector2(0.0, sin(_phase_t * 5.0) * 1.5)
			# Altın el hafifçe nabız gibi parlar
			var pulse: float = 0.5 + 0.5 * sin(_phase_t * 9.0)
			_icon.modulate = Color(1.0 + pulse * 0.25, 1.0 + pulse * 0.2, 1.0, 1.0)
			if _phase_t >= hold_duration:
				_set_phase(Phase.EXIT)
		Phase.EXIT:
			var k2: float = clampf(_phase_t / 0.28, 0.0, 1.0)
			var e2: float = k2 * k2
			_panel.position = target_pos + Vector2(e2 * (_panel.size.x + screen_margin + 40.0), -e2 * 6.0)
			_panel.modulate.a = 1.0 - e2
			if k2 >= 1.0:
				_hide_now()
		Phase.HIDDEN:
			set_process(false)


func _advance_frames(dt: float) -> void:
	_frame_f = minf(float(_frames.size() - 1), _frame_f + dt * frames_per_second)
	var f: int = int(_frame_f)
	if f == _last_frame:
		return
	# Atlanan kareler arasındaki tetikleyicileri kaçırma
	for step: int in range(_last_frame + 1, f + 1):
		if step == FLASH_FRAME:
			_on_flash()
		elif step == GOLD_FRAME:
			_on_gold()
	_last_frame = f
	_apply_frame(f)


func _on_flash() -> void:
	_punch_control(_panel, 1.12)
	_panel_style.border_color = Color(1.0, 1.0, 1.0, 1.0)
	var tw: Tween = create_tween()
	tw.tween_property(_panel_style, "border_color", gold_color, 0.35)
	_burst_pixels(14, Color(1.0, 1.0, 1.0, 1.0))
	if play_chime:
		ProceduralSfx.play_ui(ProceduralSfx.get_recruit_chime(), -7.0, 0.04)


func _on_gold() -> void:
	_burst_pixels(10, gold_color)
	_punch_control(_icon, 1.15)


func _set_phase(p: Phase) -> void:
	_phase = p
	_phase_t = 0.0
	if p != Phase.HOLD and is_instance_valid(_icon):
		_icon.modulate = Color.WHITE


func _hide_now() -> void:
	_phase = Phase.HIDDEN
	_combo_count = 0
	if is_instance_valid(_panel):
		_panel.visible = false
	for c: Node in _fx_layer.get_children():
		c.queue_free()
	set_process(false)


func _apply_frame(f: int) -> void:
	if _frames.is_empty():
		return
	_icon.texture = _frames[clampi(f, 0, _frames.size() - 1)]


func _get_target_position() -> Vector2:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1920, 1080)
	var panel_size: Vector2 = _panel.get_combined_minimum_size()
	_panel.size = panel_size
	_panel.pivot_offset = panel_size * 0.5
	return Vector2(vp_size.x - panel_size.x - screen_margin, screen_margin)


func _punch_control(c: Control, amount: float) -> void:
	if not is_instance_valid(c):
		return
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2.ONE * amount
	var tw: Tween = c.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(c, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## İkonun merkezinden dışa saçılan kare piksel kıvılcımlar.
func _burst_pixels(count: int, color: Color) -> void:
	var origin: Vector2 = _icon.get_global_rect().get_center()
	for i: int in range(count):
		var px := ColorRect.new()
		var s: float = randf_range(4.0, 8.0)
		px.size = Vector2(s, s)
		px.color = color if randf() < 0.7 else Color.WHITE
		px.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_layer.add_child(px)
		px.position = origin - px.size * 0.5
		var ang: float = TAU * (float(i) + randf_range(-0.3, 0.3)) / float(count)
		var dist: float = randf_range(46.0, 92.0)
		var dest: Vector2 = px.position + Vector2(cos(ang), sin(ang)) * dist
		var tw: Tween = px.create_tween().set_parallel(true)
		tw.set_ignore_time_scale(true)
		tw.tween_property(px, "position", dest, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(px, "modulate:a", 0.0, 0.3).set_delay(0.14)
		tw.tween_property(px, "size", Vector2(2.0, 2.0), 0.42)
		tw.chain().tween_callback(px.queue_free)


func _spawn_world_feedback(unit: Node3D) -> void:
	var parent_node: Node = unit.get_parent()
	if not is_instance_valid(parent_node):
		return
	FloatingText3D.spawn(parent_node, unit.global_position + Vector3(0.0, 1.55, 0.0), "+1", gold_color, 52, 1.1, 0.95)
	CombatEffects.spawn_spawn_puff(parent_node, unit.global_position, gold_color)


func _build_frames() -> void:
	_frames.clear()
	if SHEET == null:
		return
	var count: int = SHEET.get_width() / FRAME_SIZE
	for i: int in range(count):
		var at := AtlasTexture.new()
		at.atlas = SHEET
		var inset: int = clampi(frame_inset, 0, FRAME_SIZE / 2 - 1)
		at.region = Rect2(i * FRAME_SIZE + inset, inset, FRAME_SIZE - inset * 2, FRAME_SIZE - inset * 2)
		_frames.append(at)


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "RecruitPopup"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.10, 0.09, 0.13, 0.78)
	_panel_style.border_color = gold_color
	_panel_style.set_border_width_all(2)
	_panel_style.set_corner_radius_all(6)
	_panel_style.content_margin_left = card_padding
	_panel_style.content_margin_right = card_padding
	_panel_style.content_margin_top = card_padding
	_panel_style.content_margin_bottom = card_padding
	_panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	_panel_style.shadow_size = 5
	_panel.add_theme_stylebox_override("panel", _panel_style)
	add_child(_panel)

	# Kart yalnızca ikonu taşır; yazı yok.
	_icon = TextureRect.new()
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2.ONE * float(FRAME_SIZE - frame_inset * 2) * icon_scale
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_icon)

	# Art arda katılımlarda ikonun sağ alt köşesinde küçük combo rozeti.
	_combo = Label.new()
	_combo.text = "x2"
	_combo.visible = false
	_combo.add_theme_font_override("font", FONT)
	_combo.add_theme_font_size_override("font_size", 18)
	_combo.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	_combo.add_theme_color_override("font_outline_color", Color(0.55, 0.30, 0.02, 1.0))
	_combo.add_theme_constant_override("outline_size", 6)
	_combo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_combo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_combo.offset_right = card_padding * 0.5
	_combo.offset_bottom = card_padding * 0.5
	_icon.add_child(_combo)

	_fx_layer = Control.new()
	_fx_layer.name = "FX"
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fx_layer)


static func _ease_out_back(t: float) -> float:
	var c1: float = 1.70158
	var c3: float = c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
