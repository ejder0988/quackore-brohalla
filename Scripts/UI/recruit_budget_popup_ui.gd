class_name RecruitBudgetPopupUI
extends CanvasLayer

## Oyuncu tarafına bir birim katıldığında (kim öldürmüş olursa olsun) sağ üstte BUDget.png
## animasyonunu oynatır: el belirir, büyür, parlar ve altına dönüşür; sonra kayarak kaybolur.
## Art arda katılımlarda kapanmadan combo sayacı artar ve animasyon yeniden vurgulanır.
## İkonun yanında toplam altın sayısı yazar; altın arttıkça sayarak yükselir.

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
## İkonun yanında toplam altın miktarını göster.
@export var show_total: bool = true
@export_range(12, 72, 1) var total_font_size: int = 34
@export var spawn_world_feedback: bool = true

@export_group("Sandık Altını (Uçan Kıvılcım)")
## Kıvılcımın ekrandan sağ üstteki altın ikonuna uçuş süresi (min, max).
@export var coin_flight_time: Vector2 = Vector2(0.55, 0.8)
## Ekrandaki parlak kıvılcımın çapı (px).
@export_range(4.0, 48.0, 1.0) var coin_glow_size: float = 18.0
@export_range(1.0, 10.0, 0.5) var coin_core_size: float = 4.0
## Uçuş eğrisinin yana sapma miktarı (px).
@export_range(0.0, 300.0, 5.0) var coin_curve_bend: float = 110.0
@export var coin_spark_color: Color = Color(1.0, 0.9, 0.45, 1.0)

enum Phase { HIDDEN, ENTER, PLAY, HOLD, EXIT }

static var _instance: RecruitBudgetPopupUI = null
static var _world_coin_tex: ImageTexture = null
static var _ui_glow_tex: GradientTexture2D = null

var _coins_in_flight: int = 0
var _coin_streak: int = 0

var _frames: Array[AtlasTexture] = []
var _panel: PanelContainer = null
var _panel_style: StyleBoxFlat = null
var _icon: TextureRect = null
var _combo: Label = null
var _total: Label = null
var _shown_total: float = 0.0
var _total_tween: Tween = null
var _fx_layer: Control = null

var _phase: Phase = Phase.HIDDEN
var _phase_t: float = 0.0
var _frame_f: float = 0.0
var _last_frame: int = -1
var _combo_count: int = 0
var _last_ticks: int = 0


func _ready() -> void:
	_instance = self
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	_build_frames()
	_build_ui()
	_panel.visible = false
	if is_instance_valid(SquadManager):
		if not SquadManager.unit_converted.is_connected(_on_unit_converted):
			SquadManager.unit_converted.connect(_on_unit_converted)
		if not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.connect(_on_match_state_changed)
	# StatsManager autoload'u ProgressionManager'dan sonra yüklenir; bağlantıyı bir kare ertele.
	call_deferred("_connect_stats")
	set_process(false)


func _connect_stats() -> void:
	if is_instance_valid(StatsManager) and not StatsManager.currency_changed.is_connected(_on_currency_changed):
		StatsManager.currency_changed.connect(_on_currency_changed)
	_set_total_now(_get_currency())


func _exit_tree() -> void:
	if _instance == self:
		_instance = null
	if is_instance_valid(SquadManager):
		if SquadManager.unit_converted.is_connected(_on_unit_converted):
			SquadManager.unit_converted.disconnect(_on_unit_converted)
		if SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.disconnect(_on_match_state_changed)
	if is_instance_valid(StatsManager) and StatsManager.currency_changed.is_connected(_on_currency_changed):
		StatsManager.currency_changed.disconnect(_on_currency_changed)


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
		_set_total_now(_get_currency())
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
			if _phase_t >= hold_duration and _coins_in_flight <= 0:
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
		# Ses Kütüphanesi > "Altın / Coin" grubu; boşsa eski prosedürel çan.
		var played: bool = is_instance_valid(AudioManager) and AudioManager.play_coin_gain(_combo_count)
		if not played:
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
	_coins_in_flight = 0
	_coin_streak = 0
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
	_panel_style.content_margin_right = card_padding + (10.0 if show_total else 0.0)
	_panel_style.content_margin_top = card_padding
	_panel_style.content_margin_bottom = card_padding
	_panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	_panel_style.shadow_size = 5
	_panel.add_theme_stylebox_override("panel", _panel_style)
	add_child(_panel)

	# Kart: solda altın el ikonu, sağında toplam altın sayısı.
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_panel.add_child(row)

	_icon = TextureRect.new()
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2.ONE * float(FRAME_SIZE - frame_inset * 2) * icon_scale
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_icon)

	_total = Label.new()
	_total.text = "0"
	_total.visible = show_total
	_total.add_theme_font_override("font", FONT)
	_total.add_theme_font_size_override("font_size", total_font_size)
	_total.add_theme_color_override("font_color", gold_color)
	_total.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.02, 1.0))
	_total.add_theme_constant_override("outline_size", 8)
	_total.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_total.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_total.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_total)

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


# --- Toplam altın ---------------------------------------------------------------

func _get_currency() -> int:
	return StatsManager.get_currency() if is_instance_valid(StatsManager) else 0


func _set_total_now(amount: int) -> void:
	if _total_tween != null and _total_tween.is_valid():
		_total_tween.kill()
	_shown_total = float(amount)
	if is_instance_valid(_total):
		_total.text = str(amount)


## Altın değişince: popup açıksa sayarak yükselir ve zıplar, kapalıysa sessizce güncellenir.
func _on_currency_changed(new_amount: int, delta: int) -> void:
	if not is_instance_valid(_total):
		return
	if _phase == Phase.HIDDEN or delta <= 0:
		_set_total_now(new_amount)
		return
	if _total_tween != null and _total_tween.is_valid():
		_total_tween.kill()
	_total_tween = _total.create_tween().set_ignore_time_scale(true)
	_total_tween.tween_method(_set_shown_total, _shown_total, float(new_amount), 0.35) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_punch_control(_total, 1.3)


func _set_shown_total(v: float) -> void:
	_shown_total = v
	_total.text = str(int(round(v)))


# --- Sandık altını: dünyadan sağ üste uçan kıvılcım ---------------------------------

## Sandıktan minik parlak bir altın kıvılcımı fırlatır. Kısa bir sıçrayıştan sonra kıvılcım
## ekran koordinatına geçip sağ üstteki altın ikonuna uçar; ulaşınca altın eklenir ve ikon parlar.
static func spawn_world_coin(parent_node: Node, origin: Vector3, value: int, delay: float = 0.0) -> void:
	if not is_instance_valid(parent_node):
		return
	var spark := Sprite3D.new()
	spark.texture = _get_world_coin_texture()
	spark.pixel_size = 0.03
	spark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spark.shaded = false
	spark.no_depth_test = true
	spark.render_priority = 10
	spark.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	spark.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spark.layers = 2
	# HDR parlaklık: bloom/glow açıksa hafifçe ışık saçar.
	spark.modulate = Color(2.6, 2.25, 1.35, 1.0)
	spark.scale = Vector3.ONE * 0.2
	parent_node.add_child(spark)
	spark.global_position = origin

	var ang: float = randf_range(0.0, TAU)
	var horiz := Vector3(cos(ang), 0.0, sin(ang)) * randf_range(0.5, 1.3)
	var rise: float = randf_range(1.1, 1.9)
	var pop_time: float = randf_range(0.32, 0.42)
	var tw: Tween = spark.create_tween()
	if delay > 0.0:
		spark.visible = false
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			if is_instance_valid(spark):
				spark.visible = true
		)
	# Yükselerek yavaşlayan sıçrayış (tepe noktasında asılı kalır).
	tw.tween_method(
		func(t: float) -> void:
			if is_instance_valid(spark):
				spark.global_position = origin + horiz * t + Vector3(0.0, rise * (2.0 * t - t * t), 0.0),
		0.0, 1.0, pop_time
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(spark, "scale", Vector3.ONE * 1.25, pop_time * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(spark, "scale", Vector3.ONE, 0.08)
	# Kısa bir pırıltı, sonra ekrana geç
	tw.chain().tween_property(spark, "modulate", Color(3.4, 3.1, 2.2, 1.0), 0.06)
	tw.chain().tween_property(spark, "modulate", Color(2.6, 2.25, 1.35, 1.0), 0.08)
	tw.chain().tween_callback(func() -> void:
		if not is_instance_valid(spark):
			return
		var from_pos: Vector3 = spark.global_position
		spark.queue_free()
		if is_instance_valid(_instance):
			_instance._launch_ui_coin(from_pos, value)
		elif is_instance_valid(StatsManager):
			StatsManager.award_run_gold(value)
	)


func _launch_ui_coin(world_pos: Vector3, value: int) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	# Altın ikonunun ekranda olması için popup'ı aç (kapalıysa giriş animasyonunu oynatır).
	if _phase == Phase.HIDDEN or _phase == Phase.EXIT:
		play_popup()
	elif _phase == Phase.HOLD:
		_phase_t = 0.0
	if cam == null or cam.is_position_behind(world_pos):
		_award_coin(value)
		return

	var start: Vector2 = cam.unproject_position(world_pos)
	var dot := TextureRect.new()
	dot.texture = _get_ui_glow_texture()
	dot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dot.stretch_mode = TextureRect.STRETCH_SCALE
	dot.size = Vector2.ONE * coin_glow_size
	dot.pivot_offset = dot.size * 0.5
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.modulate = coin_spark_color
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	dot.material = add_mat
	var core := ColorRect.new()
	core.color = Color(1.0, 1.0, 0.94, 1.0)
	core.size = Vector2.ONE * coin_core_size
	core.position = (dot.size - core.size) * 0.5
	core.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_child(core)
	_fx_layer.add_child(dot)
	dot.position = start - dot.size * 0.5

	_coins_in_flight += 1
	var to_target: Vector2 = _get_coin_target() - start
	var side := Vector2(-to_target.y, to_target.x).normalized() if to_target.length_squared() > 1.0 else Vector2.UP
	var bend: Vector2 = side * randf_range(-coin_curve_bend, coin_curve_bend) + Vector2(0.0, randf_range(20.0, 70.0))
	var state: Dictionary = {"last_trail": 0.0}
	var flight: float = randf_range(coin_flight_time.x, maxf(coin_flight_time.x, coin_flight_time.y))

	var tw: Tween = dot.create_tween().set_ignore_time_scale(true)
	tw.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(dot):
				return
			# İkon giriş animasyonunda kayarken hedef canlı takip edilir.
			var target: Vector2 = _get_coin_target()
			var ctrl: Vector2 = start.lerp(target, 0.35) + bend
			var p: Vector2 = start.lerp(ctrl, t).lerp(ctrl.lerp(target, t), t)
			dot.position = p - dot.size * 0.5
			dot.scale = Vector2.ONE * lerpf(1.0, 0.75, t) * (1.0 + 0.25 * sin(t * 40.0))
			if t - float(state["last_trail"]) >= 0.06:
				state["last_trail"] = t
				_spawn_coin_trail(p),
		0.0, 1.0, flight
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(dot):
			dot.queue_free()
		_coins_in_flight = maxi(0, _coins_in_flight - 1)
		_award_coin(value)
	)


func _award_coin(value: int) -> void:
	if is_instance_valid(StatsManager):
		StatsManager.award_run_gold(value)
	_on_coin_arrived()


## Kıvılcım ikona ulaştı: ikon zıplar, altın kıvılcımlar saçılır, artan perdeli coin sesi.
func _on_coin_arrived() -> void:
	if _phase == Phase.HIDDEN or not is_instance_valid(_icon):
		return
	if _phase == Phase.HOLD:
		_phase_t = 0.0
	_coin_streak += 1
	_burst_pixels(6, gold_color)
	_punch_control(_icon, 1.18)
	_panel_style.border_color = Color(1.0, 1.0, 0.9, 1.0)
	var tw: Tween = create_tween().set_ignore_time_scale(true)
	tw.tween_property(_panel_style, "border_color", gold_color, 0.25)
	var played: bool = is_instance_valid(AudioManager) and AudioManager.play_coin_gain(_coin_streak)
	if not played:
		ProceduralSfx.play_ui(ProceduralSfx.get_pickup_pop(), -8.0, 0.05)


func _get_coin_target() -> Vector2:
	if is_instance_valid(_icon) and _panel.visible:
		return _icon.get_global_rect().get_center()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1920, 1080)
	return Vector2(vp_size.x - screen_margin - 40.0, screen_margin + 40.0)


func _spawn_coin_trail(p: Vector2) -> void:
	var px := ColorRect.new()
	var s: float = randf_range(2.0, 4.0)
	px.size = Vector2(s, s)
	px.color = gold_color.lerp(Color.WHITE, randf_range(0.2, 0.6))
	px.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.add_child(px)
	px.position = p - px.size * 0.5
	var tw: Tween = px.create_tween().set_parallel(true).set_ignore_time_scale(true)
	tw.tween_property(px, "modulate:a", 0.0, 0.22)
	tw.tween_property(px, "position", px.position + Vector2(randf_range(-4.0, 4.0), randf_range(2.0, 8.0)), 0.22)
	tw.chain().tween_callback(px.queue_free)


## 5x5 piksel artı biçimli kıvılcım: beyaz çekirdek, altın uçlar.
static func _get_world_coin_texture() -> ImageTexture:
	if _world_coin_tex != null:
		return _world_coin_tex
	var img := Image.create(5, 5, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var core := Color(1.0, 1.0, 0.95, 1.0)
	var mid := Color(1.0, 0.9, 0.5, 1.0)
	var tip := Color(1.0, 0.72, 0.2, 0.85)
	img.set_pixel(2, 2, core)
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		img.set_pixel(2 + d.x, 2 + d.y, mid)
		img.set_pixel(2 + d.x * 2, 2 + d.y * 2, tip)
	_world_coin_tex = ImageTexture.create_from_image(img)
	return _world_coin_tex


## Ekrandaki kıvılcımın yumuşak radyal halesi (additive).
static func _get_ui_glow_texture() -> GradientTexture2D:
	if _ui_glow_tex != null:
		return _ui_glow_tex
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 32
	tex.height = 32
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_ui_glow_tex = tex
	return _ui_glow_tex
