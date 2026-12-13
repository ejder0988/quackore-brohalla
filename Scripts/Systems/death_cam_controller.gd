class_name DeathCamController
extends CanvasLayer

## Oyuncu öldüğü anda devreye giren sinematik "Deathcam".
## Akış (gerçek zamanlı, Engine.time_scale'den bağımsız):
##   1) DARBE: Kısa freeze-frame + beyaz/kırmızı flaş + kromatik kayma + kamera punch-in.
##   2) AĞIR ÇEKİM: Dünya yavaşça akar, kamera katil ile kurbanı aynı kadraja alır,
##      ekran desatüre olur, sinematik siyah bantlar girer, "seni kim / nasıl öldürdü" yazısı çıkar.
##   3) ÇIKIŞ: Zaman normale döner, overlay söner ve `finished(true)` yayınlanır (Game Over UI açılır).
## Tek atma (burst / one-shot) ölümlerinde freeze ve ağır çekim daha uzun ve daha serttir.
## Herhangi bir tuş / tık ile `skip_unlock_delay` sonrasında atlanabilir.

signal finished(completed: bool)

static var _active: DeathCamController = null

@export_group("Zamanlama (Gerçek Saniye)")
@export_range(0.0, 0.6, 0.01, "suffix:sn") var freeze_duration: float = 0.14
@export_range(0.0, 0.8, 0.01, "suffix:sn") var burst_freeze_duration: float = 0.30
@export_range(0.3, 5.0, 0.05, "suffix:sn") var hold_duration: float = 1.55
@export_range(0.3, 5.0, 0.05, "suffix:sn") var burst_hold_duration: float = 2.15
@export_range(0.1, 1.5, 0.05, "suffix:sn") var outro_duration: float = 0.45
@export_range(0.0, 2.0, 0.05, "suffix:sn") var skip_unlock_delay: float = 0.45

@export_group("Zaman Ölçeği")
@export_range(0.0, 0.2, 0.005) var freeze_time_scale: float = 0.015
@export_range(0.05, 1.0, 0.01) var slowmo_time_scale: float = 0.24
@export_range(0.05, 1.0, 0.01) var burst_slowmo_time_scale: float = 0.15
@export_range(0.05, 1.5, 0.05, "suffix:sn") var slowmo_ramp_duration: float = 0.40

@export_group("Görsel")
@export_range(0.0, 1.0, 0.05) var desaturation: float = 0.72
@export_range(0.0, 1.0, 0.05) var vignette_amount: float = 0.80
@export var tint_color: Color = Color(0.62, 0.07, 0.08, 1.0)
@export_range(0.0, 1.0, 0.02) var impact_flash_alpha: float = 0.55
@export_range(0.0, 0.03, 0.001) var impact_aberration: float = 0.012
@export_range(0.0, 0.25, 0.01) var letterbox_height_ratio: float = 0.11

@export_group("Yazı")
## Ölünce altta "kim öldürdü / kaç hasar" yazısını göster.
@export var show_death_text: bool = false

@export_group("Kamera")
@export_range(0.0, 1.0, 0.02) var camera_shake_intensity: float = 0.22
@export_range(0.0, 1.0, 0.02) var burst_camera_shake_intensity: float = 0.36

const _SHADER_CODE: String = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float desaturation : hint_range(0.0, 1.0) = 0.7;
uniform float vignette_amount : hint_range(0.0, 1.0) = 0.8;
uniform vec4 tint_color : source_color = vec4(0.62, 0.07, 0.08, 1.0);
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.93, 0.90, 1.0);
uniform float aberration = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 from_center = uv - vec2(0.5);
	vec2 ab = from_center * aberration;
	vec3 c;
	c.r = texture(screen_tex, uv + ab).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - ab).b;

	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 graded = mix(c, vec3(luma), desaturation * strength);
	// Hafif kontrast + kırmızımsı ton (kan / tehlike hissi)
	graded = mix(graded, (graded - 0.5) * 1.12 + 0.5, strength);
	graded = mix(graded, graded * (vec3(0.55) + tint_color.rgb * 0.9), 0.35 * strength);

	float vig = smoothstep(0.28, 0.86, length(from_center * vec2(1.3, 1.0)));
	graded = mix(graded, tint_color.rgb * 0.18, vig * vignette_amount * strength);

	graded = mix(graded, flash_color.rgb, flash);
	COLOR = vec4(graded, 1.0);
}
"""

var _grade_rect: ColorRect = null
var _grade_mat: ShaderMaterial = null
var _bar_top: ColorRect = null
var _bar_bottom: ColorRect = null
var _text_box: VBoxContainer = null
var _title_label: Label = null
var _killer_label: Label = null
var _detail_label: Label = null
var _skip_label: Label = null

var _tween: Tween = null
var _time_tween: Tween = null
var _is_playing: bool = false
var _skip_allowed: bool = false
var _is_burst: bool = false
var _rig: CameraRig = null


static func get_active() -> DeathCamController:
	if is_instance_valid(_active):
		return _active
	return null


static func is_playing_now() -> bool:
	var dc: DeathCamController = get_active()
	return dc != null and dc._is_playing


## Restart / sahne geçişi gibi durumlarda deathcam'i anında keser.
static func abort_active() -> void:
	var dc: DeathCamController = get_active()
	if dc != null:
		dc._abort()


## Ölen birimi öldüren düğümden okunabilir isim + renk üretir.
static func describe_killer(killer: Node3D) -> Dictionary:
	var result: Dictionary = {"name": "", "color": Color(1.0, 0.86, 0.80, 1.0)}
	if not is_instance_valid(killer):
		return result
	var killer_faction: int = -1
	if killer.has_method("get_faction_id"):
		killer_faction = int(killer.call("get_faction_id"))
	if killer_faction >= 0 and is_instance_valid(SquadManager):
		result["color"] = SquadManager.get_faction_color(killer_faction)
	if killer is Unit:
		var unit: Unit = killer as Unit
		var profile: UnitClassProfile = unit.get_class_profile()
		var class_text: String = profile.display_name if profile != null else "Savaşçı"
		var text: String = "%s Lv.%d" % [class_text, unit.get_class_level()]
		if unit.is_faction_leader:
			text = "Lider " + text
		elif killer_faction == SquadManager.NEUTRAL_FACTION_ID:
			text = "Vahşi " + text
		result["name"] = text
	return result


func _enter_tree() -> void:
	_active = self


func _ready() -> void:
	layer = 104
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	_build_ui()


func _exit_tree() -> void:
	if _is_playing:
		_is_playing = false
		Engine.time_scale = 1.0
		finished.emit(false)
	if _active == self:
		_active = null


## Deathcam'i başlatır.
## report: {is_burst: bool, attacker_count: int, burst_damage: float, window: float, army_wiped: bool}
func play(victim_pos: Vector3, killer: Node3D, rig: CameraRig, report: Dictionary) -> void:
	_is_playing = true
	_skip_allowed = false
	_rig = rig
	_is_burst = bool(report.get("is_burst", false))
	var attacker_count: int = int(report.get("attacker_count", 1))
	var army_wiped: bool = bool(report.get("army_wiped", false))

	var freeze_t: float = burst_freeze_duration if _is_burst else freeze_duration
	var hold_t: float = burst_hold_duration if _is_burst else hold_duration
	var slow_ts: float = burst_slowmo_time_scale if _is_burst else slowmo_time_scale

	_fill_texts(killer, report, attacker_count, army_wiped)
	_text_box.visible = show_death_text

	# 1) DARBE: anında dondur
	Engine.time_scale = clampf(freeze_time_scale, 0.0, 1.0) if freeze_t > 0.001 else slow_ts

	if is_instance_valid(_rig):
		var has_killer: bool = is_instance_valid(killer)
		var killer_pos: Vector3 = killer.global_position if has_killer else victim_pos
		_rig.play_death_cam(victim_pos, killer_pos, has_killer, freeze_t + hold_t, _is_burst)
		var punch_dir: Vector3 = (victim_pos - killer_pos) if has_killer else Vector3.ZERO
		punch_dir.y = 0.0
		_rig.add_screen_shake(burst_camera_shake_intensity if _is_burst else camera_shake_intensity, 0.32 + freeze_t, punch_dir)

	if is_instance_valid(killer):
		var ring: Node = killer.get_node_or_null("FactionRing")
		if ring != null and ring.has_method("play_pulse"):
			ring.call("play_pulse")

	var vp_h: float = get_viewport().get_visible_rect().size.y if get_viewport() != null else 720.0
	var bar_h: float = vp_h * letterbox_height_ratio

	_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	# Flaş + kromatik kayma: anında vurup hızla sönümlenir
	var flash_start: float = impact_flash_alpha * (1.0 if _is_burst else 0.75)
	var aberration_start: float = impact_aberration * (1.4 if _is_burst else 1.0)
	_set_flash(flash_start)
	_set_aberration(aberration_start)
	_tween.tween_method(_set_flash, flash_start, 0.0, 0.10 + freeze_t) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_aberration, aberration_start, aberration_start * 0.15, 0.35 + freeze_t) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_strength, 0.0, 1.0, 0.30 + freeze_t) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Sinematik bantlar
	_tween.tween_property(_bar_top, "size:y", bar_h, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_bar_bottom, "size:y", bar_h, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_bar_bottom, "position:y", vp_h - bar_h, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Yazı: freeze bitince "pop" ile gelir
	_tween.tween_property(_text_box, "modulate:a", 1.0, 0.22).set_delay(freeze_t * 0.6)
	_tween.tween_property(_title_label, "scale", Vector2.ONE, 0.32).from(Vector2.ONE * 1.45) \
		.set_delay(freeze_t * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_skip_label, "modulate:a", 0.7, 0.3).set_delay(skip_unlock_delay)
	_tween.tween_callback(func() -> void: _skip_allowed = true).set_delay(skip_unlock_delay)
	_tween.tween_callback(_begin_outro).set_delay(freeze_t + hold_t)

	# 2) AĞIR ÇEKİM: freeze bitince dünyanın yavaşça akmaya başlaması
	_time_tween = create_tween().set_ignore_time_scale(true)
	_time_tween.tween_interval(freeze_t)
	_time_tween.tween_method(_set_time_scale, Engine.time_scale, slow_ts, slowmo_ramp_duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _input(event: InputEvent) -> void:
	if not _is_playing or not _skip_allowed:
		return
	var is_skip: bool = false
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		# Ctrl+R (yeniden başla) GameManager'a kalsın
		is_skip = key_ev.pressed and not key_ev.echo and not key_ev.ctrl_pressed
	elif event is InputEventMouseButton:
		is_skip = (event as InputEventMouseButton).pressed
	elif event is InputEventJoypadButton:
		is_skip = (event as InputEventJoypadButton).pressed
	if is_skip:
		get_viewport().set_input_as_handled()
		_begin_outro()


func _begin_outro() -> void:
	if not _is_playing:
		return
	_is_playing = false
	_skip_allowed = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _time_tween != null and _time_tween.is_valid():
		_time_tween.kill()

	# 3) ÇIKIŞ: zaman normale döner, Game Over UI devralır
	_time_tween = create_tween().set_ignore_time_scale(true)
	_time_tween.tween_method(_set_time_scale, Engine.time_scale, 1.0, outro_duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_tween.tween_property(_text_box, "modulate:a", 0.0, outro_duration * 0.8)
	_tween.tween_property(_skip_label, "modulate:a", 0.0, outro_duration * 0.5)
	_tween.tween_property(_bar_top, "size:y", 0.0, outro_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(_bar_bottom, "size:y", 0.0, outro_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	var vp_h: float = get_viewport().get_visible_rect().size.y if get_viewport() != null else 720.0
	_tween.tween_property(_bar_bottom, "position:y", vp_h, outro_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_method(_set_strength, 1.0, 0.45, outro_duration)
	_tween.chain().tween_callback(queue_free)

	finished.emit(true)


func _abort() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _time_tween != null and _time_tween.is_valid():
		_time_tween.kill()
	var was_playing: bool = _is_playing
	_is_playing = false
	Engine.time_scale = 1.0
	if was_playing:
		finished.emit(false)
	queue_free()


func _set_time_scale(value: float) -> void:
	Engine.time_scale = value


func _set_strength(value: float) -> void:
	_grade_mat.set_shader_parameter("strength", value)


func _set_flash(value: float) -> void:
	_grade_mat.set_shader_parameter("flash", value)


func _set_aberration(value: float) -> void:
	_grade_mat.set_shader_parameter("aberration", value)


func _fill_texts(killer: Node3D, report: Dictionary, attacker_count: int, army_wiped: bool) -> void:
	var info: Dictionary = describe_killer(killer)
	var killer_name: String = String(info["name"])
	var killer_color: Color = info["color"]

	if army_wiped:
		_title_label.text = "ORDUN DÜŞTÜ"
	elif _is_burst and attacker_count >= 2:
		_title_label.text = "KUŞATILDIN!"
	elif _is_burst:
		_title_label.text = "TEK VURUŞTA!"
	else:
		_title_label.text = "DÜŞTÜN"
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.30, 1.0) if _is_burst else Color(0.96, 0.94, 0.92, 1.0))

	if killer_name.is_empty():
		_killer_label.visible = false
	else:
		_killer_label.visible = true
		_killer_label.text = "Son darbe: %s" % killer_name
		_killer_label.add_theme_color_override("font_color", killer_color.lightened(0.25))

	var burst_damage: float = float(report.get("burst_damage", 0.0))
	var window: float = float(report.get("window", 0.0))
	if _is_burst and burst_damage > 0.0:
		var detail: String = "%.1f sn içinde %d hasar" % [window, int(round(burst_damage))]
		if attacker_count >= 2:
			detail = "%d saldırgan · " % attacker_count + detail
		_detail_label.text = detail
		_detail_label.visible = true
	else:
		_detail_label.visible = false


func _build_ui() -> void:
	_grade_rect = ColorRect.new()
	_grade_rect.name = "DeathGrade"
	_grade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = _SHADER_CODE
	_grade_mat = ShaderMaterial.new()
	_grade_mat.shader = shader
	_grade_mat.set_shader_parameter("strength", 0.0)
	_grade_mat.set_shader_parameter("desaturation", desaturation)
	_grade_mat.set_shader_parameter("vignette_amount", vignette_amount)
	_grade_mat.set_shader_parameter("tint_color", tint_color)
	_grade_mat.set_shader_parameter("flash", 0.0)
	_grade_mat.set_shader_parameter("aberration", 0.0)
	_grade_rect.material = _grade_mat
	add_child(_grade_rect)

	var vp_size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)

	_bar_top = ColorRect.new()
	_bar_top.color = Color.BLACK
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_top.position = Vector2.ZERO
	_bar_top.size = Vector2(vp_size.x, 0.0)
	add_child(_bar_top)

	_bar_bottom = ColorRect.new()
	_bar_bottom.color = Color.BLACK
	_bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_bottom.position = Vector2(0.0, vp_size.y)
	_bar_bottom.size = Vector2(vp_size.x, 0.0)
	add_child(_bar_bottom)

	_text_box = VBoxContainer.new()
	_text_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_text_box.anchor_left = 0.0
	_text_box.anchor_right = 1.0
	_text_box.offset_left = 0.0
	_text_box.offset_right = 0.0
	_text_box.offset_top = -vp_size.y * 0.30
	_text_box.offset_bottom = -vp_size.y * 0.13
	_text_box.alignment = BoxContainer.ALIGNMENT_END
	_text_box.add_theme_constant_override("separation", 4)
	_text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_box.modulate.a = 0.0
	add_child(_text_box)

	_title_label = _make_label(54, Color(0.96, 0.94, 0.92, 1.0))
	_text_box.add_child(_title_label)
	_title_label.resized.connect(func() -> void:
		_title_label.pivot_offset = _title_label.size * 0.5
	)
	_killer_label = _make_label(22, Color(1.0, 0.9, 0.85, 1.0))
	_text_box.add_child(_killer_label)
	_detail_label = _make_label(16, Color(0.88, 0.84, 0.82, 0.85))
	_text_box.add_child(_detail_label)

	_skip_label = _make_label(13, Color(0.85, 0.85, 0.88, 1.0))
	_skip_label.text = "Geçmek için bir tuşa bas"
	_skip_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_label.offset_left = -320.0
	_skip_label.offset_right = -24.0
	_skip_label.offset_top = -40.0
	_skip_label.offset_bottom = -14.0
	_skip_label.modulate.a = 0.0
	add_child(_skip_label)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	return label
