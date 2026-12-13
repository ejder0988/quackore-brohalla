class_name MutationSelectionUI
extends CanvasLayer

## Kart seçim ekranı.
## - Kartlar ekranın altından dönerek/takla atarak gelir, havada bir an asılı kalır ve yerine sertçe çarpar
##   (ezilip zıplama, toz, şok dalgası, hafif sarsıntı, çarpma sesi).
## - Mouse üzerine gelince kart kalkar, büyür, mouse'a doğru eğilir, parlar ve etrafında kıvılcımlar çıkar;
##   diğer kartlar hafifçe kararır.
## - Üstte başlık yazısı yoktur; arka plan oyunu gösteren yarı şeffaf bir vinyettir.

signal upgrade_card_chosen(card: UpgradeCardData)

## Cards.png kartları (47x80 piksel) bu tam sayı katıyla, filtresiz (pixel-perfect) büyütülür.
const CARD_ART_SCALE: float = 5.0
const LEGACY_CARD_SIZE: Vector2 = Vector2(235.0, 400.0)
const CARD_GAP: int = 40
const BUFF_TEXT_COLOR: Color = Color(0.50, 0.96, 0.66, 1.0)
const NERF_TEXT_COLOR: Color = Color(1.0, 0.44, 0.48, 1.0)

const DEAL_START_DELAY: float = 0.22
const DEAL_DURATION: float = 0.66
const DEAL_STAGGER: float = 0.16
## Uçuşun bu oranından sonra kart havadan aşağı hızlanarak çakılır.
const SLAM_AT: float = 0.74
const HOVER_POINT: Vector2 = Vector2(0.0, -54.0)
const HOVER_LIFT_PX: float = 26.0

const VIGNETTE_SHADER_CODE: String = """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.02, 0.02, 0.05, 1.0);
void fragment() {
	vec2 c = (UV - vec2(0.5, 0.55)) * vec2(1.5, 1.0);
	float v = smoothstep(0.1, 0.85, length(c));
	COLOR = vec4(tint.rgb, mix(0.30, 0.82, v) * strength);
}
"""

const RAYS_SHADER_CODE: String = """
shader_type canvas_item;
render_mode blend_add;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ray_color : source_color = vec4(1.0, 0.86, 0.55, 1.0);
uniform vec2 center = vec2(0.5, 0.55);
uniform float aspect = 1.777;
void fragment() {
	vec2 p = (UV - center) * vec2(aspect, 1.0);
	float r = length(p);
	float ang = atan(p.y, p.x);
	float rays = pow(0.5 + 0.5 * sin(ang * 9.0 + TIME * 0.22), 6.0) * 0.6
		+ pow(0.5 + 0.5 * sin(ang * 5.0 - TIME * 0.15), 8.0) * 0.4;
	float fall = smoothstep(0.95, 0.05, r);
	float core = exp(-r * r * 7.0);
	COLOR = vec4(ray_color.rgb, (rays * fall * 0.05 + core * 0.09) * strength);
}
"""

const GLOW_SHADER_CODE: String = """
shader_type canvas_item;
render_mode blend_add;
uniform vec4 glow_color : source_color = vec4(1.0);
uniform float intensity = 0.0;
void fragment() {
	float a = texture(TEXTURE, UV).a;
	COLOR = vec4(glow_color.rgb, a * intensity);
}
"""

## Arka plandaki ışık huzmeleri ve süzülen toz parçacıkları (vinyet hariç). Beğenilmezse false yap.
@export var background_fx_enabled: bool = true

@export_group("Asker Önizlemesi (Şu an -> Bir Üst Seviye)")
## Kartların altındaki önizleme sahnesi. Boşsa Scenes/UI/card_unit_preview.tscn kullanılır (oradan düzenlenir).
@export var unit_preview_scene: PackedScene = null
## Asker kutusunun bölgesinin başladığı yükseklik oranı: kutu ekranın alt (1 - bu değer) kısmının ortasında durur.
## Kartlar her zaman ekranın tam ortasındadır. 0.75 = kutu alttaki %25'lik alanda.
@export_range(0.05, 0.95, 0.01) var cards_area_ratio: float = 0.75
## Sıradaki askere geçerken asker kartı kayıp yerleştikten sonra kartların dağıtılmaya başlama gecikmesi.
@export_range(0.0, 1.5, 0.05, "suffix:sn") var chain_deal_delay: float = 0.3

const DEFAULT_UNIT_PREVIEW_SCENE: String = "res://Scenes/UI/card_unit_preview.tscn"


class CardView extends RefCounted:
	enum Phase { DEALING, IDLE, LEAVING }
	var data: UpgradeCardData
	var slot: Control
	var holder: Control
	var art: Control
	var shadow: TextureRect
	var glow_inner: ShaderMaterial
	var glow_outer: ShaderMaterial
	var sparkles: CPUParticles2D
	var size: Vector2
	var rarity_color: Color = Color.WHITE
	var heavy: bool = false
	var phase: Phase = Phase.DEALING
	var start: Vector2
	var spin: float = 0.0
	var bob_phase: float = 0.0
	var hover: float = 0.0
	var tilt: float = 0.0
	var dim: float = 0.0
	var flash: float = 0.0
	var punch: Vector2 = Vector2.ONE
	var base_glow: float = 0.0


var _vignette_shader: Shader = null
var _rays_shader: Shader = null
var _glow_shader: Shader = null

var _root_control: Control = null
var _vignette_mat: ShaderMaterial = null
var _bg_fx: Control = null
var _rays_mat: ShaderMaterial = null
var _motes: CPUParticles2D = null
var _cards_row: HBoxContainer = null

var _preview_root: CardUnitPreview = null

var _views: Array[CardView] = []
var _tweens: Array[Tween] = []
var _hovered_idx: int = -1
var _landed_count: int = 0
var _shake: float = 0.0
var _time: float = 0.0
var _show_serial: int = 0

var _is_open: bool = false
var _input_unlocked: bool = false
var _is_closing: bool = false
## Bu ekrandan sonra sıradaki askerin kart ekranı gelecek mi (preview "has_next").
var _has_next: bool = false
## Önceki ekran sıradaki askere geçmek için kapandı; arka plan açık bekliyor.
var _chain_ready: bool = false


func _ready() -> void:
	layer = 105
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	visible = false
	_build_ui()


## Başlık/alt başlık parametreleri uyumluluk için duruyor; ekranda yazı gösterilmez.
## preview (opsiyonel): name, counter, before_tex, before_text, after_tex, after_text, level_up, accent.
func show_upgrade_cards(
	_title: String,
	_subtitle: String,
	cards: Array[UpgradeCardData],
	preview: Dictionary = {}
) -> void:
	var chained: bool = _chain_ready and visible
	_chain_ready = false
	_kill_tweens()
	_apply_preview(preview)
	_show_serial += 1
	var serial: int = _show_serial
	_is_open = true
	_is_closing = false
	_input_unlocked = false
	_hovered_idx = -1
	_landed_count = 0
	_shake = 0.0
	visible = true

	_rebuild_cards(cards)
	var deal_delay: float = 0.0
	if chained:
		# Sıradaki asker: arka plan açık kalır, asker kartı sağdan kayarak gelir, kartlar ardından dağıtılır.
		_vignette_mat.set_shader_parameter("strength", 1.0)
		_bg_fx.modulate.a = 1.0
		if _preview_root != null and _preview_root.visible:
			_preview_root.play_enter(1)
			deal_delay = chain_deal_delay
		if is_instance_valid(AudioManager):
			AudioManager.play_card_hover()
	else:
		_play_backdrop_in()
		if _preview_root != null and _preview_root.visible:
			_preview_root.play_enter(0, 0.12)

	# Kartların hedef konumları ancak yerleşim hesaplandıktan sonra bilinir.
	await get_tree().process_frame
	if serial != _show_serial or not _is_open:
		return
	_start_deal(deal_delay)


func hide_selection() -> void:
	_kill_tweens()
	_show_serial += 1
	_is_open = false
	_is_closing = false
	_chain_ready = false
	_input_unlocked = false
	_hovered_idx = -1
	if _motes != null:
		_motes.emitting = false
	visible = false


func is_open() -> bool:
	return _is_open


# --- Kurulum -------------------------------------------------------------------

func _build_ui() -> void:
	_ensure_shaders()

	_root_control = Control.new()
	_root_control.name = "CardSelectionRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root_control)

	var vignette := ColorRect.new()
	vignette.name = "Vignette"
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = _vignette_shader
	vignette.material = _vignette_mat
	_root_control.add_child(vignette)

	# Arka plan efektleri tek düğümde: silmek için background_fx_enabled = false yeterli.
	_bg_fx = Control.new()
	_bg_fx.name = "BackgroundFX"
	_bg_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_bg_fx)

	var rays := ColorRect.new()
	rays.set_anchors_preset(Control.PRESET_FULL_RECT)
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rays_mat = ShaderMaterial.new()
	_rays_mat.shader = _rays_shader
	rays.material = _rays_mat
	_bg_fx.add_child(rays)

	_motes = CPUParticles2D.new()
	_motes.emitting = false
	_motes.amount = 36
	_motes.lifetime = 7.0
	_motes.preprocess = 7.0
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_motes.direction = Vector2(0.0, -1.0)
	_motes.spread = 35.0
	_motes.gravity = Vector2(0.0, -4.0)
	_motes.initial_velocity_min = 6.0
	_motes.initial_velocity_max = 18.0
	_motes.scale_amount_min = 1.5
	_motes.scale_amount_max = 3.0
	_motes.color = Color(1.0, 0.90, 0.68, 0.38)
	_motes.color_ramp = _make_fade_gradient(true)
	_bg_fx.add_child(_motes)

	# Kartlar ekranın tam ortasında; asker kutusu ekranın alt bölgesinin (1 - cards_area_ratio) ortasında.
	var cards_area := CenterContainer.new()
	cards_area.name = "CardsArea"
	cards_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	cards_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(cards_area)

	_cards_row = HBoxContainer.new()
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", CARD_GAP)
	_cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards_area.add_child(_cards_row)

	var preview_area := CenterContainer.new()
	preview_area.name = "PreviewArea"
	preview_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_area.anchor_top = clampf(cards_area_ratio, 0.05, 0.95)
	preview_area.offset_top = 0.0
	preview_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(preview_area)

	# Asker kutusu: solda şu anki hali, sağda bir üst seviyesi.
	_build_preview(preview_area)


# --- Asker önizlemesi (sahne: Scenes/UI/card_unit_preview.tscn) ---------------------

func _build_preview(parent: Control) -> void:
	var scene: PackedScene = unit_preview_scene
	if scene == null:
		scene = load(DEFAULT_UNIT_PREVIEW_SCENE) as PackedScene
	if scene == null:
		push_warning("Kart önizleme sahnesi yüklenemedi: %s" % DEFAULT_UNIT_PREVIEW_SCENE)
		return
	_preview_root = scene.instantiate() as CardUnitPreview
	if _preview_root == null:
		return
	_preview_root.name = "UnitPreview"
	_preview_root.visible = false
	parent.add_child(_preview_root)


func _apply_preview(preview: Dictionary) -> void:
	_has_next = bool(preview.get("has_next", false))
	if _preview_root == null:
		return
	if preview.is_empty():
		_preview_root.visible = false
		return
	_preview_root.visible = true
	_has_next = bool(preview.get("has_next", false))
	_preview_root.apply(preview)


func _ensure_shaders() -> void:
	if _vignette_shader == null:
		_vignette_shader = Shader.new()
		_vignette_shader.code = VIGNETTE_SHADER_CODE
	if _rays_shader == null:
		_rays_shader = Shader.new()
		_rays_shader.code = RAYS_SHADER_CODE
	if _glow_shader == null:
		_glow_shader = Shader.new()
		_glow_shader.code = GLOW_SHADER_CODE


func _rebuild_cards(cards: Array[UpgradeCardData]) -> void:
	_views.clear()
	for child: Node in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()

	for card_data: UpgradeCardData in cards:
		if card_data == null:
			continue
		var v: CardView = _create_card_view(card_data, _views.size())
		_views.append(v)
		_cards_row.add_child(v.slot)


func _create_card_view(data: UpgradeCardData, idx: int) -> CardView:
	var v := CardView.new()
	v.data = data
	v.bob_phase = randf() * TAU
	v.size = data.card_art.get_size() * CARD_ART_SCALE if data.card_art != null else LEGACY_CARD_SIZE

	# Sabit slot: yerleşimi ve mouse algılamayı tutar (kart dönse/kalksa bile titremez).
	v.slot = Control.new()
	v.slot.custom_minimum_size = v.size
	v.slot.mouse_filter = Control.MOUSE_FILTER_STOP
	v.slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	v.slot.mouse_entered.connect(_on_card_hover.bind(idx, true))
	v.slot.mouse_exited.connect(_on_card_hover.bind(idx, false))
	v.slot.gui_input.connect(_on_card_gui_input.bind(idx))

	v.holder = Control.new()
	v.holder.size = v.size
	v.holder.pivot_offset = v.size * 0.5
	v.holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.holder.modulate.a = 0.0
	v.slot.add_child(v.holder)

	if data.card_art != null:
		v.rarity_color = _resolve_rarity_color(data)
		v.heavy = data.tier == 0 or data.tier >= 4
		v.base_glow = 0.32 if v.heavy else 0.0

		v.shadow = _make_art_rect(data.card_art, v.size)
		v.shadow.modulate = Color(0.0, 0.0, 0.0, 0.45)
		v.shadow.position = Vector2(8.0, 12.0)
		v.holder.add_child(v.shadow)

		v.glow_outer = _add_glow_layer(v, 1.16)
		v.glow_inner = _add_glow_layer(v, 1.07)
		v.sparkles = _make_sparkles(v)
		v.holder.add_child(v.sparkles)

		var art_rect: TextureRect = _make_art_rect(data.card_art, v.size)
		v.holder.add_child(art_rect)
		v.art = art_rect
	else:
		v.heavy = false
		v.art = _make_legacy_card(data, v.size)
		v.holder.add_child(v.art)
	return v


func _make_art_rect(tex: Texture2D, rect_size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size = rect_size
	r.pivot_offset = rect_size * 0.5
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _add_glow_layer(v: CardView, scale_mult: float) -> ShaderMaterial:
	var r: TextureRect = _make_art_rect(v.data.card_art, v.size)
	# Hale her kenarda aynı piksel kalınlığında olsun diye dikey ölçek en-boy oranına göre küçültülür.
	r.scale = Vector2(scale_mult, 1.0 + (scale_mult - 1.0) * v.size.x / v.size.y)
	var mat := ShaderMaterial.new()
	mat.shader = _glow_shader
	mat.set_shader_parameter("glow_color", v.rarity_color)
	mat.set_shader_parameter("intensity", 0.0)
	r.material = mat
	v.holder.add_child(r)
	return mat


func _make_sparkles(v: CardView) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.amount = 22
	p.lifetime = 0.9
	p.position = v.size * 0.5
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = v.size * 0.56
	p.direction = Vector2(0.0, -1.0)
	p.spread = 25.0
	p.gravity = Vector2(0.0, -40.0)
	p.initial_velocity_min = 20.0
	p.initial_velocity_max = 60.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color = v.rarity_color.lerp(Color.WHITE, 0.3)
	p.color_ramp = _make_fade_gradient(false)
	return p


## Kartın çerçeve rengini resimden okur (Sıra 3-5 mor, özel kartlar cyan/sarı/kırmızı).
## Gri (renksiz) çerçeveli kartlarda sıcak beyaz kullanılır.
func _resolve_rarity_color(data: UpgradeCardData) -> Color:
	var fallback: Color = Color(1.0, 0.94, 0.78, 1.0)
	var img: Image = data.card_art.get_image()
	if img == null or img.is_empty():
		return fallback
	if img.is_compressed():
		img.decompress()
	var c: Color = img.get_pixel(1, int(img.get_height() / 2.0))
	if c.a < 0.5 or c.s < 0.25:
		return fallback
	var out: Color = c.lerp(Color.WHITE, 0.2)
	out.a = 1.0
	return out


func _make_fade_gradient(fade_in: bool) -> Gradient:
	var g := Gradient.new()
	if fade_in:
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	else:
		g.offsets = PackedFloat32Array([0.0, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	return g


## Resmi olmayan (eski) kartlar: ikon + değer satırlarından oluşan sade panel.
func _make_legacy_card(data: UpgradeCardData, card_size: Vector2) -> Control:
	var card := PanelContainer.new()
	card.size = card_size
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.17, 0.20, 0.92)
	style.border_color = Color(1.0, 1.0, 1.0, 0.25)
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 20.0
	style.content_margin_bottom = 20.0
	card.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vbox)

	for entry: CardEffectEntry in data.effects:
		if entry == null:
			continue
		var is_neg: bool = entry.is_negative_effect()
		var hbox := HBoxContainer.new()
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.add_theme_constant_override("separation", 12)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(hbox)
		var icon_tex: Texture2D = entry.get_effective_icon()
		if icon_tex != null:
			var icon_rect := TextureRect.new()
			icon_rect.texture = icon_tex
			icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.custom_minimum_size = Vector2(36.0, 36.0)
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hbox.add_child(icon_rect)
		var val_label := Label.new()
		val_label.text = entry.get_value_text()
		val_label.add_theme_font_size_override("font_size", 26)
		val_label.add_theme_color_override("font_color", NERF_TEXT_COLOR if is_neg else BUFF_TEXT_COLOR)
		val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(val_label)
	return card


# --- Açılış / dağıtma -------------------------------------------------------------

func _play_backdrop_in() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_vignette_mat.set_shader_parameter("strength", 0.0)
	_bg_fx.visible = background_fx_enabled
	_bg_fx.modulate.a = 0.0
	_rays_mat.set_shader_parameter("strength", 1.0)
	_rays_mat.set_shader_parameter("aspect", vp.x / maxf(1.0, vp.y))
	_motes.position = vp * 0.5
	_motes.emission_rect_extents = vp * 0.5
	_motes.emitting = background_fx_enabled
	_motes.restart()

	var tw: Tween = _new_tween().set_parallel(true)
	tw.tween_method(func(s: float) -> void: _vignette_mat.set_shader_parameter("strength", s), 0.0, 1.0, 0.35) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bg_fx, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _start_deal(extra_delay: float = 0.0) -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var deck_point: Vector2 = Vector2(vp.x * 0.5, vp.y + 220.0)
	for i: int in range(_views.size()):
		var v: CardView = _views[i]
		var slot_center: Vector2 = v.slot.global_position + v.size * 0.5
		v.start = deck_point - slot_center
		v.spin = (PI * 0.9 + randf() * 0.4) * (-1.0 if i % 2 == 0 else 1.0)
		v.phase = CardView.Phase.DEALING
		_apply_deal(0.0, v)

		var delay: float = extra_delay + DEAL_START_DELAY + DEAL_STAGGER * float(i)
		var tw: Tween = _new_tween()
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			if is_instance_valid(AudioManager):
				AudioManager.play_card_deal(i)
		)
		tw.tween_method(_apply_deal.bind(v), 0.0, 1.0, DEAL_DURATION)
		tw.tween_callback(_on_card_landed.bind(v))


## Uçuş: alttan kavisli yay çizerek dönüp takla atar (yatay daralma = kart çevriliyor hissi),
## hedefin biraz üstünde asılı kalır; sonra hızlanarak aşağı çakılır.
func _apply_deal(t: float, v: CardView) -> void:
	if not is_instance_valid(v.holder):
		return
	if t < SLAM_AT:
		var u: float = t / SLAM_AT
		var e: float = 1.0 - pow(1.0 - u, 3.0)
		var ctrl: Vector2 = (v.start + HOVER_POINT) * 0.5 + Vector2(0.0, -170.0)
		var inv: float = 1.0 - e
		v.holder.position = v.start * inv * inv + ctrl * 2.0 * inv * e + HOVER_POINT * e * e
		v.holder.rotation = v.spin * inv
		var flip: float = absf(cos(inv * PI * 2.0))
		var s: float = lerpf(0.5, 1.16, e)
		v.holder.scale = Vector2(s * maxf(0.06, flip), s)
		v.holder.modulate.a = clampf(u * 5.0, 0.0, 1.0)
		if v.shadow != null:
			v.shadow.position = Vector2(8.0, 12.0) + Vector2(10.0, 46.0) * (1.0 - e * 0.4)
			v.shadow.modulate.a = 0.25
	else:
		var u2: float = (t - SLAM_AT) / (1.0 - SLAM_AT)
		var e2: float = u2 * u2 * u2
		v.holder.position = HOVER_POINT.lerp(Vector2.ZERO, e2)
		v.holder.rotation = 0.0
		var s2: float = lerpf(1.16, 1.0, e2)
		v.holder.scale = Vector2(s2, s2)
		v.holder.modulate.a = 1.0
		if v.shadow != null:
			v.shadow.position = (Vector2(8.0, 12.0) + Vector2(10.0, 46.0) * 0.6).lerp(Vector2(8.0, 12.0), e2)
			v.shadow.modulate.a = lerpf(0.25, 0.45, e2)


func _on_card_landed(v: CardView) -> void:
	if not _is_open or _is_closing:
		return
	v.phase = CardView.Phase.IDLE
	v.punch = Vector2(1.24, 0.78)
	v.flash = 1.0 if v.heavy else 0.6
	_shake = maxf(_shake, 13.0 if v.heavy else 7.0)

	var tw: Tween = _new_tween().set_parallel(true)
	tw.tween_property(v, "punch", Vector2.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(v, "flash", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	_spawn_land_dust(v)
	_spawn_shockwave(v, 1.45 if v.heavy else 1.25, 0.9 if v.heavy else 0.55)
	if is_instance_valid(AudioManager):
		AudioManager.play_card_land(v.heavy)

	_landed_count += 1
	if _landed_count >= _views.size():
		_input_unlocked = true
		# Mouse zaten bir kartın üzerindeyse hemen vurgula.
		var mouse: Vector2 = _root_control.get_global_mouse_position()
		for i: int in range(_views.size()):
			if _views[i].slot.get_global_rect().has_point(mouse):
				_on_card_hover(i, true)
				break


func _spawn_land_dust(v: CardView) -> void:
	var d := CPUParticles2D.new()
	d.one_shot = true
	d.explosiveness = 0.95
	d.amount = 26 if v.heavy else 16
	d.lifetime = 0.55
	d.position = Vector2(v.size.x * 0.5, v.size.y - 4.0)
	d.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	d.emission_rect_extents = Vector2(v.size.x * 0.48, 2.0)
	d.direction = Vector2(0.0, -1.0)
	d.spread = 80.0
	d.initial_velocity_min = 90.0
	d.initial_velocity_max = 240.0
	d.gravity = Vector2(0.0, 560.0)
	d.scale_amount_min = 3.0
	d.scale_amount_max = 6.0
	d.color = Color(0.92, 0.88, 0.80, 0.85)
	d.color_ramp = _make_fade_gradient(false)
	v.slot.add_child(d)
	d.emitting = true
	get_tree().create_timer(1.2, true, false, true).timeout.connect(d.queue_free)


func _spawn_shockwave(v: CardView, end_scale: float, start_intensity: float) -> void:
	if v.data.card_art == null:
		return
	var r: TextureRect = _make_art_rect(v.data.card_art, v.size)
	var mat := ShaderMaterial.new()
	mat.shader = _glow_shader
	mat.set_shader_parameter("glow_color", v.rarity_color)
	mat.set_shader_parameter("intensity", start_intensity)
	r.material = mat
	v.slot.add_child(r)
	v.slot.move_child(r, 0)
	var tw: Tween = _new_tween().set_parallel(true)
	tw.tween_property(r, "scale", Vector2(end_scale, end_scale), 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(x: float) -> void: mat.set_shader_parameter("intensity", x), start_intensity, 0.0, 0.42) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(r.queue_free)


# --- Sürekli animasyon (bekleme / hover) ---------------------------------------

func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_shake *= exp(-delta * 14.0)
	if _shake < 0.2:
		_shake = 0.0
	var shake_off: Vector2 = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake
	var any_hover: bool = _hovered_idx >= 0
	var k_fast: float = 1.0 - exp(-delta * 14.0)
	var k_mid: float = 1.0 - exp(-delta * 10.0)

	for i: int in range(_views.size()):
		var v: CardView = _views[i]
		if v.phase != CardView.Phase.IDLE or not is_instance_valid(v.holder):
			continue
		var is_hovered: bool = i == _hovered_idx
		v.hover = lerpf(v.hover, 1.0 if is_hovered else 0.0, k_fast)

		var tilt_target: float = 0.0
		if is_hovered:
			var lm: Vector2 = v.slot.get_local_mouse_position()
			tilt_target = clampf((lm.x / v.size.x - 0.5) * 2.0, -1.0, 1.0) * 0.07
		v.tilt = lerpf(v.tilt, tilt_target, k_mid)

		var idle: float = 1.0 - v.hover
		var bob: float = sin(_time * 1.7 + v.bob_phase) * 3.0 * idle
		v.holder.position = Vector2(0.0, bob - HOVER_LIFT_PX * v.hover) + shake_off
		v.holder.rotation = v.tilt + sin(_time * 1.1 + v.bob_phase) * 0.012 * idle
		v.holder.scale = v.punch * (1.0 + 0.1 * v.hover)

		v.dim = lerpf(v.dim, 0.3 if (any_hover and not is_hovered) else 0.0, k_mid)
		var b: float = 1.0 - v.dim + v.flash + 0.06 * v.hover
		v.art.self_modulate = Color(b, b, b, 1.0)

		if v.shadow != null:
			v.shadow.position = Vector2(8.0, 12.0) + Vector2(4.0, 18.0) * v.hover
			v.shadow.modulate.a = 0.45 - 0.15 * v.hover
		if v.glow_inner != null:
			var pulse: float = 0.75 + 0.25 * sin(_time * 3.0 + v.bob_phase)
			var g: float = v.base_glow * pulse * (1.0 - v.dim) + v.hover * (0.85 + 0.15 * sin(_time * 7.0)) + v.flash * 0.8
			v.glow_inner.set_shader_parameter("intensity", g)
			v.glow_outer.set_shader_parameter("intensity", g * 0.45)


func _on_card_hover(card_idx: int, hovered: bool) -> void:
	if not _is_open or _is_closing or not _input_unlocked:
		return
	if card_idx < 0 or card_idx >= _views.size():
		return
	var v: CardView = _views[card_idx]
	if hovered:
		if _hovered_idx == card_idx:
			return
		if _hovered_idx >= 0 and _hovered_idx < _views.size() and _views[_hovered_idx].sparkles != null:
			_views[_hovered_idx].sparkles.emitting = false
		_hovered_idx = card_idx
		if v.sparkles != null:
			v.sparkles.emitting = true
		# Küçük "pıt" zıplaması.
		v.punch = Vector2(0.95, 1.06)
		_new_tween().tween_property(v, "punch", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		if is_instance_valid(AudioManager):
			AudioManager.play_card_hover()
	elif _hovered_idx == card_idx:
		_hovered_idx = -1
		if v.sparkles != null:
			v.sparkles.emitting = false


func _on_card_gui_input(event: InputEvent, card_idx: int) -> void:
	if not _is_open or _is_closing or not _input_unlocked:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and card_idx < _views.size():
			_play_select_and_close(card_idx)


# --- Seçim / kapanış --------------------------------------------------------------

func _play_select_and_close(selected_idx: int) -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_card_select()
	_is_closing = true
	_input_unlocked = false
	_hovered_idx = -1
	var data: UpgradeCardData = _views[selected_idx].data

	var tw: Tween = _new_tween().set_parallel(true)
	for i: int in range(_views.size()):
		var v: CardView = _views[i]
		v.phase = CardView.Phase.LEAVING
		if v.sparkles != null:
			v.sparkles.emitting = i == selected_idx
		if i == selected_idx:
			# Seçilen kart: parlayıp şişer, şok dalgası atar, sonra yukarı süzülüp kaybolur.
			_spawn_shockwave(v, 1.6, 1.2)
			v.art.self_modulate = Color(2.2, 2.2, 2.2, 1.0)
			tw.tween_property(v.art, "self_modulate", Color.WHITE, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(v.holder, "scale", Vector2(1.28, 1.28), 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(v.holder, "rotation", 0.0, 0.2)
			tw.tween_property(v.holder, "position:y", -70.0, 0.26).set_delay(0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw.tween_property(v.holder, "modulate:a", 0.0, 0.26).set_delay(0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			if v.glow_inner != null:
				var gi: ShaderMaterial = v.glow_inner
				var go: ShaderMaterial = v.glow_outer
				tw.tween_method(func(x: float) -> void:
					gi.set_shader_parameter("intensity", x)
					go.set_shader_parameter("intensity", x * 0.5)
				, 1.4, 0.0, 0.55)
		else:
			# Seçilmeyenler dönerek aşağı düşer.
			var dir: float = -1.0 if i < selected_idx else 1.0
			tw.tween_property(v.holder, "position", v.holder.position + Vector2(dir * 60.0, 460.0), 0.42) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(v.holder, "rotation", dir * 0.7, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(v.holder, "modulate:a", 0.0, 0.36).set_delay(0.06)

	var has_preview: bool = _preview_root != null and _preview_root.visible
	if _has_next:
		# Sıradaki askere geçiliyor: arka plan açık kalır, bu askerin kartı sola kayıp çıkar.
		if has_preview:
			tw.tween_callback(func() -> void: _preview_root.play_exit(-1)).set_delay(0.28)
	else:
		tw.tween_method(func(s: float) -> void: _vignette_mat.set_shader_parameter("strength", s), 1.0, 0.0, 0.32).set_delay(0.3)
		tw.tween_property(_bg_fx, "modulate:a", 0.0, 0.32).set_delay(0.26)
		if has_preview:
			tw.tween_callback(func() -> void: _preview_root.play_exit(0)).set_delay(0.3)

	var chain_next: bool = _has_next
	tw.chain().tween_callback(func() -> void:
		if chain_next:
			_close_for_next_unit()
		else:
			hide_selection()
		upgrade_card_chosen.emit(data)
	)


## Ekranı kapatmadan bir sonraki askerin kartlarını bekler (vinyet / arka plan açık kalır).
## Sıradaki ekran hiç gelmezse ProgressionManager hide_selection() çağırır.
func _close_for_next_unit() -> void:
	_kill_tweens()
	_show_serial += 1
	_is_open = false
	_is_closing = false
	_input_unlocked = false
	_hovered_idx = -1
	_chain_ready = true
	for v: CardView in _views:
		if is_instance_valid(v.holder):
			v.holder.modulate.a = 0.0


func _new_tween() -> Tween:
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	_tweens.append(tw)
	return tw


func _kill_tweens() -> void:
	for tw: Tween in _tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_tweens.clear()
