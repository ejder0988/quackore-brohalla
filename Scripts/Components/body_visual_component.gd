class_name BodyVisualComponent
extends Node

enum Pose {
	IDLE,
	PUNCH,
	BLOCK,
	RECRUIT
}

@export var sprite_path: NodePath = NodePath("../Sprite3D")

@export_group("Vücut Tipi Ayarları")
@export var body_count: int = 15:
	set(value):
		body_count = maxi(1, value)
		body_index = clampi(body_index, 0, body_count - 1)
		if is_node_ready():
			_refresh_sprite_frame()

@export var body_index: int = 0:
	set(value):
		body_index = clampi(value, 0, maxi(0, body_count - 1))
		if is_node_ready():
			_refresh_sprite_frame()

@export_group("Sprite Sheet'ler (1 Satır x N Sütun)")
@export var idle_sheet: Texture2D = null:
	set(value):
		idle_sheet = value
		if is_node_ready():
			_refresh_sprite_frame()

@export var punch_sheet: Texture2D = null:
	set(value):
		punch_sheet = value
		if is_node_ready():
			_refresh_sprite_frame()

@export var block_sheet: Texture2D = null:
	set(value):
		block_sheet = value
		if is_node_ready():
			_refresh_sprite_frame()

@export var auto_detect_square_frames: bool = false

@export_group("Poz Animasyonları (Opsiyonel, Kare Kare)")
## Atanırsa ilgili poz tek kare yerine bu klipten kare kare oynatılır.
## Sınıf profili (UnitClassProfile) atandığında apply_class_animations() ile otomatik doldurulur.
@export var idle_animation: SpriteAnimationClip = null:
	set(value):
		idle_animation = value
		if is_node_ready():
			_restart_pose_animation_state()
			_refresh_sprite_frame()

@export var punch_animation: SpriteAnimationClip = null:
	set(value):
		punch_animation = value
		if is_node_ready():
			_restart_pose_animation_state()
			_refresh_sprite_frame()

@export var block_animation: SpriteAnimationClip = null:
	set(value):
		block_animation = value
		if is_node_ready():
			_restart_pose_animation_state()
			_refresh_sprite_frame()

@export var recruit_animation: SpriteAnimationClip = null:
	set(value):
		recruit_animation = value
		if is_node_ready():
			_restart_pose_animation_state()
			_refresh_sprite_frame()

@export var punch_animations: Array[SpriteAnimationClip] = []:
	set(value):
		punch_animations = value
		_active_punch_clip_index = 0
		if is_node_ready():
			_restart_pose_animation_state()
			_refresh_sprite_frame()

@export_group("2.5D Işıklandırma ve Gölge (HD-2D)")
@export var shaded: bool = true:
	set(value):
		shaded = value
		if is_node_ready():
			_enforce_pixel_billboard()

@export var alpha_cut_mode: SpriteBase3D.AlphaCutMode = SpriteBase3D.ALPHA_CUT_DISCARD:
	set(value):
		alpha_cut_mode = value
		if is_node_ready():
			_enforce_pixel_billboard()

@export_range(0.05, 0.95, 0.05) var alpha_scissor_threshold: float = 0.5:
	set(value):
		alpha_scissor_threshold = value
		if is_node_ready():
			_enforce_pixel_billboard()

@export var cast_shadow_mode: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
	set(value):
		cast_shadow_mode = value
		if is_node_ready():
			_enforce_pixel_billboard()

## İleride normal map eklendiğinde otomatik StandardMaterial3D override kurar.
@export var normal_map_texture: Texture2D = null:
	set(value):
		normal_map_texture = value
		if is_node_ready():
			_enforce_pixel_billboard()

@export_range(0.0, 2.0, 0.05) var normal_scale: float = 1.0:
	set(value):
		normal_scale = value
		if is_node_ready():
			_enforce_pixel_billboard()

@export_range(0.0, 1.0, 0.02) var sprite_roughness: float = 0.85:
	set(value):
		sprite_roughness = value
		if is_node_ready():
			_enforce_pixel_billboard()

@export_group("Katılım Geri Bildirimi")
## Takıma katılma anındaki parlama süresi (sn).
@export_range(0.05, 0.3, 0.01, "suffix:sn") var recruit_flash_duration: float = 0.13
## Parlama yoğunluğu (takım rengi beyaza karıştırılıp bu çarpanla parlatılır).
@export_range(1.0, 4.0, 0.05) var recruit_flash_strength: float = 2.4
## İlk ezilme (squash) miktarı: X genişler, Y kısalır.
@export_range(0.0, 0.6, 0.01) var recruit_squash_amount: float = 0.28
## Ardından gelen uzama (stretch) miktarı: Y uzar, X daralır.
@export_range(0.0, 0.6, 0.01) var recruit_stretch_amount: float = 0.22
## Squash & stretch zıplamasının toplam süresi (sn).
@export_range(0.1, 0.8, 0.01, "suffix:sn") var recruit_bounce_duration: float = 0.36

@export_group("Darbe Tepkisi (Game Feel)")
## Hit-stop donması boyunca kurbanın kamera ekseninde sağ-sol titreme genliği (metre).
@export_range(0.0, 0.15, 0.005) var victim_jitter_amplitude: float = 0.05
## Oyuncunun vurduğu / vurulduğu darbelerde titreme genlik çarpanı.
@export_range(0.5, 2.0, 0.05) var player_jitter_multiplier: float = 1.2
## Titreme süresi (gerçek zaman). Hit-stop süresini biraz aşmalı ki donma boyunca hep titresin.
@export_range(0.02, 0.3, 0.005, "suffix:sn") var victim_jitter_duration: float = 0.09
## Darbe anında ezilme miktarı (X daralır, Y uzar). Ayaklar yerde sabit kalır.
@export_range(0.0, 0.4, 0.01) var impact_squash_amount: float = 0.14
## Darbe yönünde geriye yatma (outline shader skew; yükseklik başına yatay kayma oranı).
@export_range(0.0, 0.6, 0.01) var impact_tilt_skew: float = 0.22
## Yaylanarak toparlanma süresi (oyun zamanı: hit-stop sırasında ezik pozda donar, sonra yaylanır).
@export_range(0.04, 0.4, 0.01, "suffix:sn") var impact_recover_duration: float = 0.12
## Toparlanmadaki yay salınım sayısı (yüksek = daha jöle).
@export_range(0.5, 3.0, 0.1) var impact_spring_cycles: float = 1.4
@export_subgroup("Saldırı Öncesi Gerilme (Anticipation)")
@export var enable_attack_anticipation: bool = true
## Windup sırasında çömelme (X genişler, Y kısalır).
@export_range(0.0, 0.25, 0.01) var anticipation_squash: float = 0.08
## Yumruk çıktığı an dikey esneme (Y uzar, X daralır).
@export_range(0.0, 0.25, 0.01) var release_stretch: float = 0.10
@export_range(0.04, 0.3, 0.01, "suffix:sn") var release_recover_duration: float = 0.10
@export_group("")

var current_pose: Pose = Pose.IDLE
var facing_dir: Vector3 = Vector3.RIGHT
var instant_death_animation: SpriteAnimationClip = null
var _use_instant_death_punch: bool = false

static var _cached_cam_frame: int = -1
static var _cached_cam_right: Vector3 = Vector3.RIGHT
static var _cached_cam_valid: bool = false

var _sprite: Sprite3D = null
var _health_bar: HealthBar3D = null
var _fallback_texture: Texture2D = null
var _normal_override_material: StandardMaterial3D = null
var _base_sprite_position: Vector3 = Vector3.ZERO
var _base_tint: Color = Color.WHITE

var _lunge_offset: Vector3 = Vector3.ZERO
var _shake_offset: Vector3 = Vector3.ZERO
var _bounce_offset: Vector3 = Vector3.ZERO
var _squash_offset: Vector3 = Vector3.ZERO
var _base_sprite_scale: Vector3 = Vector3.ONE
var _sprite_bottom_local_y: float = 0.0
var _shake_timer: float = 0.0
var _shake_intensity: float = 0.0

# Darbe titreşimi (gerçek zamanlı, kare başına işaret değiştirir -> yüksek frekans)
var _jitter_offset: Vector3 = Vector3.ZERO
var _jitter_axis_local: Vector3 = Vector3.RIGHT
var _jitter_amp: float = 0.0
var _jitter_sign: float = 1.0
var _jitter_start_usec: int = 0
var _jitter_end_usec: int = 0

# Ölçek / eğim darbesi (impact squash, anticipation, release). Oyun zamanıyla ilerler.
var _pulse_active: bool = false
var _pulse_t: float = 0.0
var _pulse_duration: float = 0.12
var _pulse_scale_peak: Vector2 = Vector2.ZERO
var _pulse_skew_peak: float = 0.0
var _pulse_cycles: float = 1.4
var _pulse_ramp_in: bool = false
var _skew_applied: bool = false
var _skew_pivot_y: float = 0.0

var _anim_clip: SpriteAnimationClip = null
var _anim_time: float = 0.0
var _anim_frame: int = 0
var _anim_frame_count: int = 1
var _active_punch_clip_index: int = 0
var _next_punch_clip_index: int = 0

var _lunge_tween: Tween = null
var _flash_tween: Tween = null
var _resume_tween: Tween = null
var _squash_tween: Tween = null


func _ready() -> void:
	_resolve_sprite()
	if _sprite != null:
		_health_bar = _sprite.get_node_or_null("HealthBar3D") as HealthBar3D
		_fallback_texture = _sprite.texture
		_base_sprite_position = _sprite.position
		_base_sprite_scale = _sprite.scale
		_base_tint = _sprite.modulate
		_enforce_pixel_billboard()
		_refresh_sprite_frame()


## Kare başına bir kez çözülen aktif kamera (her birim ayrı ayrı aramasın).
var _offscreen_anim_delta: float = 0.0
static var _screen_cam: Camera3D = null
static var _screen_cam_frame: int = -1
## Ekran kenarındaki birimler donmasın diye görüş alanı testinde kullanılan ek pay (metre).
const SCREEN_CULL_MARGIN: float = 1.5


## point kameranın görüş alanında (kenar payıyla) mı? Kamera yoksa her zaman true.
static func is_point_on_screen(any_node: Node, point: Vector3) -> bool:
	var frame: int = Engine.get_process_frames()
	if _screen_cam_frame != frame:
		_screen_cam_frame = frame
		var vp: Viewport = any_node.get_viewport() if any_node != null else null
		_screen_cam = vp.get_camera_3d() if vp != null else null
	if not is_instance_valid(_screen_cam):
		return true
	if _screen_cam.is_position_in_frustum(point):
		return true
	# Kenar payı: noktayı kameraya doğru biraz yaklaştırıp tekrar dene (yarım görünen sprite'lar için).
	var to_cam: Vector3 = _screen_cam.global_position - point
	var dist: float = to_cam.length()
	if dist < 0.001:
		return true
	var lateral: Vector3 = _screen_cam.global_transform.basis.x * SCREEN_CULL_MARGIN
	return _screen_cam.is_position_in_frustum(point + lateral) or _screen_cam.is_position_in_frustum(point - lateral) 		or _screen_cam.is_position_in_frustum(point + Vector3.UP * SCREEN_CULL_MARGIN) 		or _screen_cam.is_position_in_frustum(point - Vector3.UP * SCREEN_CULL_MARGIN)


func _process(delta: float) -> void:
	if not is_instance_valid(_sprite):
		return

	# Ekran dışındaki birimin sprite animasyonu / sarsıntısı görünmez: sadece zamanlayıcıları ilerlet.
	if not is_point_on_screen(self, _sprite.global_position):
		if _shake_timer > 0.0:
			_shake_timer = maxf(0.0, _shake_timer - delta)
		_offscreen_anim_delta += delta
		# Görünmeyen birimde darbe efektleri anında baz değere döner (takılı ölçek/eğim kalmaz).
		if _pulse_active:
			_end_pulse()
		if _jitter_end_usec != 0:
			_jitter_end_usec = 0
			_jitter_offset = Vector3.ZERO
		return
	if _offscreen_anim_delta > 0.0:
		delta += _offscreen_anim_delta
		_offscreen_anim_delta = 0.0

	_update_camera_relative_flip()
	_advance_pose_animation(delta)

	if _pulse_active:
		_tick_pulse(delta)
	if _jitter_end_usec != 0:
		_tick_jitter()

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _shake_timer > 0.0:
			_shake_offset = Vector3(
				randf_range(-_shake_intensity, _shake_intensity),
				randf_range(-_shake_intensity * 0.5, _shake_intensity * 0.5),
				randf_range(-_shake_intensity, _shake_intensity)
			)
		else:
			_shake_offset = Vector3.ZERO

	var target_pos: Vector3 = _base_sprite_position + _lunge_offset + _shake_offset + _bounce_offset + _squash_offset + _jitter_offset
	if not _sprite.position.is_equal_approx(target_pos):
		_sprite.position = target_pos


func get_sprite() -> Sprite3D:
	if _sprite == null:
		_resolve_sprite()
	return _sprite


func get_max_body_index() -> int:
	return maxi(0, body_count - 1)


func set_body_index(index: int) -> void:
	body_index = clampi(index, 0, get_max_body_index())
	if _sprite != null:
		_refresh_sprite_frame()


func get_body_index() -> int:
	return body_index


func set_base_tint(color: Color) -> void:
	_base_tint = color
	if is_instance_valid(_sprite):
		if _flash_tween == null or not _flash_tween.is_valid():
			_sprite.modulate = _base_tint


func get_base_tint() -> Color:
	return _base_tint


func set_pose(pose: Pose) -> void:
	if current_pose == pose and is_instance_valid(_sprite):
		if _anim_clip == null:
			_refresh_sprite_frame()
		return
	current_pose = pose
	_restart_pose_animation_state()
	_refresh_sprite_frame()


## Aynı poz tekrar tetiklendiğinde (örn. art arda yumruk) animasyonu baştan oynatır.
func restart_pose_animation() -> void:
	_restart_pose_animation_state()
	_refresh_sprite_frame()


## Sınıf profilindeki poz animasyonlarını (ve seviye kliplerini) uygular; klip yoksa statik kareye döner.
func apply_class_animations(profile: UnitClassProfile, class_level: int = 1) -> void:
	if profile == null:
		return
	idle_animation = profile.get_idle_clip_for_level(class_level)
	var atk_clips: Array[SpriteAnimationClip] = profile.get_attack_clips_for_level(class_level)
	punch_animations = atk_clips
	punch_animation = atk_clips[0] if not atk_clips.is_empty() else profile.punch_animation
	block_animation = profile.get_block_clip_for_level(class_level)
	recruit_animation = profile.get_recruit_clip_for_level(class_level)
	instant_death_animation = profile.get_instant_death_clip_for_level(class_level)
	_use_instant_death_punch = false
	_active_punch_clip_index = 0
	_next_punch_clip_index = 0
	_restart_pose_animation_state()
	_refresh_sprite_frame()


## Birden fazla vuruş animasyonu varsa (örn. Small'ın 2 ayrı saldırısı) sıradaki klibi seçer.
func set_instant_death_punch(active: bool) -> void:
	_use_instant_death_punch = active


func advance_punch_animation() -> void:
	if punch_animations.is_empty():
		return
	_active_punch_clip_index = _next_punch_clip_index % punch_animations.size()
	_next_punch_clip_index = (_active_punch_clip_index + 1) % punch_animations.size()
	if current_pose == Pose.PUNCH:
		_restart_pose_animation_state()
		_refresh_sprite_frame()


## Pozu animasyon oynatmadan belirli bir karede sabitler (frame_index < 0 ise klibin son karesi = vuruş anı).
## Medium Lv5 Boğa Hücumu'nda idle <-> vuruş karesi arasında hızlı geçiş için kullanılır.
func force_pose_frame(pose: Pose, frame_index: int = -1) -> void:
	current_pose = pose
	var clip: SpriteAnimationClip = _resolve_clip_for_pose(pose)
	if clip != null:
		var count: int = maxi(1, clip.get_frame_count())
		_anim_frame = count - 1 if frame_index < 0 else clampi(frame_index, 0, count - 1)
		_anim_time = float(_anim_frame) / maxf(1.0, clip.fps)
	else:
		_anim_frame = 0
		_anim_time = 0.0
	_refresh_sprite_frame()


func has_pose_animation(pose: Pose) -> bool:
	return _resolve_clip_for_pose(pose) != null


## Poz için atanmış klibin toplam süresi (yoksa 0).
func get_pose_animation_length(pose: Pose) -> float:
	var clip: SpriteAnimationClip = _resolve_clip_for_pose(pose)
	if clip == null:
		return 0.0
	return clip.get_duration()


func set_facing_dir(dir_xz: Vector3) -> void:
	var flat: Vector3 = Vector3(dir_xz.x, 0.0, dir_xz.z)
	if flat.length_squared() < 0.0001:
		return
	facing_dir = flat.normalized()
	_update_camera_relative_flip()


func play_punch_lunge(local_dir: Vector3, distance: float = 0.38, out_time: float = 0.06, return_time: float = 0.12) -> void:
	if not is_instance_valid(_sprite):
		return

	var flat_local: Vector3 = Vector3(local_dir.x, 0.0, local_dir.z)
	if flat_local.length_squared() < 0.0001:
		flat_local = Vector3.RIGHT
	else:
		flat_local = flat_local.normalized()

	var target_offset: Vector3 = flat_local * distance
	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.kill()

	_lunge_tween = create_tween()
	_lunge_tween.tween_property(self, "_lunge_offset", target_offset, out_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_lunge_tween.tween_property(self, "_lunge_offset", Vector3.ZERO, return_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func play_hit_flash(duration: float = 0.15) -> void:
	if not is_instance_valid(_sprite):
		return

	if _sprite is SpriteOutlineSync:
		(_sprite as SpriteOutlineSync).trigger_hit_flash(duration, Color.WHITE)
	else:
		if _flash_tween != null and _flash_tween.is_valid():
			_flash_tween.kill()
		_sprite.modulate = Color(2.6, 2.6, 2.6, 1.0)
		_flash_tween = create_tween()
		_flash_tween.tween_property(_sprite, "modulate", _base_tint, duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	_shake_timer = 0.12
	_shake_intensity = 0.08


func play_guard_flash() -> void:
	if not is_instance_valid(_sprite):
		return

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_sprite.modulate = Color(1.35, 2.35, 3.0, 1.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_sprite, "modulate", Color(2.5, 2.1, 1.0, 1.0), 0.07) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_property(_sprite, "modulate", _base_tint, 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	_shake_timer = 0.08
	_shake_intensity = 0.05


func play_dodge_feedback(_away_dir_local: Vector3 = Vector3.ZERO) -> void:
	if not is_instance_valid(_sprite):
		return

	# Dodge animasyonu olmadan net hissedilen parıltı + hayalet fazı + mikro sıçrama
	if _sprite is SpriteOutlineSync:
		(_sprite as SpriteOutlineSync).trigger_hit_flash(0.22, Color(0.62, 0.96, 1.0, 1.0))

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_sprite.modulate = Color(1.45, 2.05, 2.55, 0.52)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_sprite, "modulate", Color(1.15, 1.48, 1.80, 0.82), 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_property(_sprite, "modulate", _base_tint, 0.16) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.kill()
	_lunge_tween = create_tween()
	_lunge_tween.tween_property(self, "_lunge_offset", Vector3(0.0, 0.14, 0.0), 0.06) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_lunge_tween.tween_property(self, "_lunge_offset", Vector3.ZERO, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func play_recoil_hitstop(duration: float) -> void:
	if not is_instance_valid(_sprite):
		return

	_shake_timer = maxf(_shake_timer, duration + 0.04)
	_shake_intensity = maxf(_shake_intensity, 0.06)

	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.pause()
		if _resume_tween != null and _resume_tween.is_valid():
			_resume_tween.kill()
		_resume_tween = create_tween()
		_resume_tween.tween_interval(duration)
		_resume_tween.tween_callback(_resume_after_hitstop)


func play_conversion_pop(faction_color: Color) -> void:
	if not is_instance_valid(_sprite):
		return

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	var flash_color: Color = faction_color.lerp(Color.WHITE, 0.65) * 1.8
	flash_color.a = 1.0
	_sprite.modulate = flash_color
	_flash_tween = create_tween()
	_flash_tween.tween_property(_sprite, "modulate", _base_tint, 0.25) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Takıma katılma anı: kısa takım renginde parlama + ayaklar yerde kalacak şekilde squash & stretch.
func play_recruit_feedback(faction_color: Color) -> void:
	if not is_instance_valid(_sprite):
		return

	# 1. Kısa parlama (0.1–0.15 sn)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	var flash_color: Color = faction_color.lerp(Color.WHITE, 0.6) * recruit_flash_strength
	flash_color.a = 1.0
	_sprite.modulate = flash_color
	_flash_tween = create_tween()
	_flash_tween.tween_property(_sprite, "modulate", _base_tint, recruit_flash_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# 2. Squash & stretch (sprite ölçeği; billboard shader ölçeği korur)
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_sprite_bottom_local_y = _sprite.get_aabb().position.y
	var squash: float = recruit_squash_amount
	var stretch: float = recruit_stretch_amount
	var d: float = recruit_bounce_duration
	_set_squash_scale(Vector2(1.0 + squash, 1.0 - squash))
	_squash_tween = create_tween()
	_squash_tween.tween_method(_set_squash_scale, Vector2(1.0 + squash, 1.0 - squash),
		Vector2(1.0 - stretch * 0.6, 1.0 + stretch), d * 0.35) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_squash_tween.tween_method(_set_squash_scale, Vector2(1.0 - stretch * 0.6, 1.0 + stretch),
		Vector2.ONE, d * 0.65) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _set_squash_scale(mult: Vector2) -> void:
	if not is_instance_valid(_sprite):
		return
	_sprite.scale = Vector3(_base_sprite_scale.x * mult.x, _base_sprite_scale.y * mult.y, _base_sprite_scale.z)
	# Ölçek sprite merkezinden uygulanır; alt kenarı (ayakları) sabit tutmak için Y'yi telafi et.
	_squash_offset = Vector3(0.0, _sprite_bottom_local_y * _base_sprite_scale.y * (1.0 - mult.y), 0.0)
	_sprite.position = _base_sprite_position + _lunge_offset + _shake_offset + _bounce_offset + _squash_offset + _jitter_offset


## Bloklanmamış darbe tepkisi: hit-stop boyunca kamera ekseninde yüksek frekanslı titreme +
## yumruk yönünde ezilip geriye yatma, ardından yaylanarak toparlanma.
## world_dir: saldırgandan kurbana XZ yönü, strength: ~1 normal, >1 ağır (kritik/öldürücü), <1 ağır gövde.
func play_impact_reaction(world_dir: Vector3, strength: float = 1.0, player_involved: bool = false) -> void:
	if not is_instance_valid(_sprite):
		return
	var k: float = clampf(strength, 0.0, 2.0)
	if k <= 0.001 or not is_point_on_screen(self, _sprite.global_position):
		return

	var cam_right: Vector3 = _cached_cam_right if _cached_cam_valid else Vector3.RIGHT
	var side: float = signf(Vector3(world_dir.x, 0.0, world_dir.z).dot(cam_right))
	if side == 0.0:
		side = 1.0 if randf() < 0.5 else -1.0

	# Rastgele hit-flash sarsıntısı yerine yönlü, ritmik titreme kullanılır.
	_shake_timer = 0.0
	_shake_offset = Vector3.ZERO
	if victim_jitter_amplitude > 0.0 and victim_jitter_duration > 0.0:
		var axis: Vector3 = cam_right
		var parent_3d: Node3D = _sprite.get_parent() as Node3D
		if parent_3d != null:
			axis = parent_3d.global_transform.basis.inverse() * cam_right
			axis.y = 0.0
		_jitter_axis_local = axis.normalized() if axis.length_squared() > 0.0001 else Vector3.RIGHT
		_jitter_amp = victim_jitter_amplitude * k * (player_jitter_multiplier if player_involved else 1.0)
		_jitter_sign = side
		_jitter_start_usec = Time.get_ticks_usec()
		_jitter_end_usec = _jitter_start_usec + maxi(1, int(victim_jitter_duration * 1000000.0))

	var sq: float = impact_squash_amount * k
	_start_pulse(Vector2(-sq, sq * 0.6), impact_tilt_skew * k * side, impact_recover_duration, impact_spring_cycles, false)


## Windup boyunca hafif çömelme (anticipation). Saldırı gelmezse kendiliğinden yaylanarak çözülür.
func play_attack_anticipation(windup_duration: float) -> void:
	if not enable_attack_anticipation or anticipation_squash <= 0.0 or not is_instance_valid(_sprite):
		return
	if not is_point_on_screen(self, _sprite.global_position):
		return
	_start_pulse(Vector2(anticipation_squash, -anticipation_squash), 0.0, maxf(0.04, windup_duration), 1.0, true)


## Yumruk çıktığı an kısa dikey esneme (release); windup çömelmesini keskin şekilde kırar.
func play_attack_release() -> void:
	if not enable_attack_anticipation or release_stretch <= 0.0 or not is_instance_valid(_sprite):
		return
	if not is_point_on_screen(self, _sprite.global_position):
		return
	_start_pulse(Vector2(-release_stretch * 0.6, release_stretch), 0.0, release_recover_duration, 1.2, false)


func _start_pulse(scale_peak: Vector2, skew_peak: float, duration: float, cycles: float, ramp_in: bool) -> void:
	if not is_instance_valid(_sprite):
		return
	if _skew_applied and absf(skew_peak) < 0.0001:
		_apply_skew(0.0)
	_sprite_bottom_local_y = _sprite.get_aabb().position.y
	_skew_pivot_y = _sprite_bottom_local_y
	_pulse_scale_peak = scale_peak
	_pulse_skew_peak = skew_peak
	_pulse_duration = maxf(0.01, duration)
	_pulse_cycles = cycles
	_pulse_ramp_in = ramp_in
	_pulse_t = 0.0
	_pulse_active = true
	_apply_pulse(_pulse_envelope(0.0))


func _tick_pulse(delta: float) -> void:
	_pulse_t += delta / _pulse_duration
	if _pulse_t >= 1.0:
		if _pulse_ramp_in:
			# Gerilme tamamlandı ama yumruk çıkmadı: tepe pozdan yaylanarak bırak (takılı kalmaz).
			_pulse_ramp_in = false
			_pulse_t = 0.0
		else:
			_end_pulse()
			return
	_apply_pulse(_pulse_envelope(_pulse_t))


func _pulse_envelope(t: float) -> float:
	var u: float = clampf(t, 0.0, 1.0)
	if _pulse_ramp_in:
		return sin(u * PI * 0.5)
	var decay: float = 1.0 - u
	return decay * decay * cos(u * PI * _pulse_cycles)


func _apply_pulse(env: float) -> void:
	if not _is_recruit_squash_running():
		_set_squash_scale(Vector2(1.0 + _pulse_scale_peak.x * env, 1.0 + _pulse_scale_peak.y * env))
	if absf(_pulse_skew_peak) > 0.0001:
		_apply_skew(_pulse_skew_peak * env)


func _apply_skew(value: float) -> void:
	if _sprite is SpriteOutlineSync:
		(_sprite as SpriteOutlineSync).set_impact_skew(value, _skew_pivot_y)
		_skew_applied = absf(value) > 0.00001


func _end_pulse() -> void:
	_pulse_active = false
	_pulse_t = 0.0
	if not _is_recruit_squash_running() and is_instance_valid(_sprite):
		_set_squash_scale(Vector2.ONE)
		_squash_offset = Vector3.ZERO
	if _skew_applied:
		_apply_skew(0.0)
		_skew_applied = false


func _is_recruit_squash_running() -> bool:
	return _squash_tween != null and _squash_tween.is_valid() and _squash_tween.is_running()


func _tick_jitter() -> void:
	var now: int = Time.get_ticks_usec()
	if now >= _jitter_end_usec:
		_jitter_end_usec = 0
		_jitter_offset = Vector3.ZERO
		return
	var span: float = float(maxi(1, _jitter_end_usec - _jitter_start_usec))
	var p: float = float(now - _jitter_start_usec) / span
	_jitter_sign = -_jitter_sign
	_jitter_offset = _jitter_axis_local * (_jitter_amp * _jitter_sign * (1.0 - p))


func _reset_impact_feel() -> void:
	if _pulse_active or _skew_applied:
		_end_pulse()
	_jitter_end_usec = 0
	_jitter_offset = Vector3.ZERO


func _reset_squash() -> void:
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_offset = Vector3.ZERO
	if is_instance_valid(_sprite):
		_sprite.scale = _base_sprite_scale


func play_spawn_pop(accent_color: Color, duration: float = 0.28) -> void:
	if not is_instance_valid(_sprite):
		return

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	var flash_color: Color = accent_color.lerp(Color.WHITE, 0.72) * 1.65
	flash_color.a = 1.0
	_sprite.modulate = flash_color
	_flash_tween = create_tween()
	_flash_tween.tween_property(_sprite, "modulate", _base_tint, maxf(0.10, duration)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func play_transfer_pop(faction_color: Color) -> void:
	if not is_instance_valid(_sprite):
		return

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	var flash_color: Color = faction_color.lerp(Color.WHITE, 0.65) * 2.0
	flash_color.a = 1.0
	_sprite.modulate = flash_color
	_flash_tween = create_tween()
	_flash_tween.tween_property(_sprite, "modulate", _base_tint, 0.30) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func set_bounce_transform(offset: Vector3, _scale_mult: Vector3) -> void:
	_bounce_offset = offset


func reset_bounce_transform() -> void:
	_bounce_offset = Vector3.ZERO


func is_action_override_active() -> bool:
	if current_pose != Pose.IDLE:
		return true
	if _lunge_tween != null and _lunge_tween.is_valid():
		return true
	return false


func set_game_over_visual() -> void:
	_kill_visual_tweens()
	reset_bounce_transform()
	set_pose(Pose.IDLE)
	if is_instance_valid(_sprite):
		_sprite.modulate = Color(0.45, 0.45, 0.5, 0.75)


func play_death_fade(on_finished: Callable) -> void:
	_kill_visual_tweens()
	reset_bounce_transform()
	set_pose(Pose.IDLE)
	if not is_instance_valid(_sprite):
		if on_finished.is_valid():
			on_finished.call()
		return

	if _sprite.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD:
		_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var death_tween: Tween = create_tween()
	death_tween.tween_property(_sprite, "modulate:a", 0.0, 0.16)
	if on_finished.is_valid():
		death_tween.chain().tween_callback(on_finished)


func _resume_after_hitstop() -> void:
	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.play()


func _kill_visual_tweens() -> void:
	if _resume_tween != null and _resume_tween.is_valid():
		_resume_tween.kill()
	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.kill()
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_reset_impact_feel()
	_reset_squash()
	_lunge_offset = Vector3.ZERO
	_shake_offset = Vector3.ZERO
	_shake_timer = 0.0


func _resolve_sprite() -> void:
	if not sprite_path.is_empty():
		_sprite = get_node_or_null(sprite_path) as Sprite3D
	if _sprite == null and get_parent() != null:
		_sprite = get_parent().get_node_or_null("Sprite3D") as Sprite3D


func _enforce_pixel_billboard() -> void:
	if not is_instance_valid(_sprite):
		return
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.shaded = shaded
	_sprite.alpha_cut = alpha_cut_mode
	_sprite.alpha_scissor_threshold = alpha_scissor_threshold
	_sprite.cast_shadow = cast_shadow_mode
	_sync_normal_map_material()
	_sync_sprite_outline()


func _sync_normal_map_material() -> void:
	if not is_instance_valid(_sprite):
		return
	if normal_map_texture == null:
		if _normal_override_material != null and _sprite.material_override == _normal_override_material:
			_sprite.material_override = null
		return

	if _normal_override_material == null:
		_normal_override_material = StandardMaterial3D.new()

	_normal_override_material.shading_mode = (
		BaseMaterial3D.SHADING_MODE_PER_PIXEL
		if shaded
		else BaseMaterial3D.SHADING_MODE_UNSHADED
	)
	_normal_override_material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_normal_override_material.billboard_keep_scale = true
	_normal_override_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_normal_override_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_normal_override_material.vertex_color_use_as_albedo = true
	_normal_override_material.albedo_texture = _sprite.texture
	_normal_override_material.normal_enabled = true
	_normal_override_material.normal_texture = normal_map_texture
	_normal_override_material.normal_scale = normal_scale
	_normal_override_material.roughness = sprite_roughness
	_normal_override_material.alpha_scissor_threshold = alpha_scissor_threshold

	match alpha_cut_mode:
		SpriteBase3D.ALPHA_CUT_DISCARD:
			_normal_override_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS:
			_normal_override_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		_:
			_normal_override_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_sprite.material_override = _normal_override_material


func _resolve_clip_for_pose(pose: Pose) -> SpriteAnimationClip:
	var clip: SpriteAnimationClip = null
	match pose:
		Pose.IDLE:
			clip = idle_animation
		Pose.PUNCH:
			if _use_instant_death_punch and instant_death_animation != null and instant_death_animation.is_valid_clip():
				clip = instant_death_animation
			else:
				if not punch_animations.is_empty():
					var idx: int = clampi(_active_punch_clip_index, 0, punch_animations.size() - 1)
					clip = punch_animations[idx]
				if clip == null or not clip.is_valid_clip():
					clip = punch_animation
		Pose.BLOCK:
			clip = block_animation
		Pose.RECRUIT:
			clip = recruit_animation
	if clip != null and clip.is_valid_clip():
		return clip
	return null


func _restart_pose_animation_state() -> void:
	_anim_time = 0.0
	_anim_frame = 0


func _advance_pose_animation(delta: float) -> void:
	if _anim_clip == null or _anim_frame_count <= 1:
		return
	_anim_time += delta
	var raw_frame: int = int(floor(_anim_time * maxf(1.0, _anim_clip.fps)))
	var new_frame: int
	if _anim_clip.loop:
		new_frame = raw_frame % _anim_frame_count
	elif raw_frame >= _anim_frame_count:
		new_frame = _anim_frame_count - 1 if _anim_clip.hold_last_frame else 0
	else:
		new_frame = raw_frame
	if new_frame != _anim_frame:
		_anim_frame = new_frame
		if _anim_clip.use_region:
			_sprite.region_rect = _anim_clip.get_frame_region(_anim_frame)
			_sync_sprite_outline()
		elif _sprite.hframes == _anim_frame_count:
			_sprite.frame = clampi(_anim_frame, 0, _anim_frame_count - 1)
			_sync_sprite_outline()


func _refresh_sprite_frame() -> void:
	if not is_instance_valid(_sprite):
		return

	var clip: SpriteAnimationClip = _resolve_clip_for_pose(current_pose)
	_anim_clip = clip
	if clip != null:
		_anim_frame_count = maxi(1, clip.get_frame_count())
		if _sprite.texture != clip.sheet:
			_sprite.texture = clip.sheet
			_enforce_pixel_billboard()
		if clip.use_region:
			_sprite.frame = 0
			_sprite.vframes = 1
			_sprite.hframes = 1
			_sprite.region_enabled = true
			_sprite.region_rect = clip.get_frame_region(_anim_frame)
		else:
			_sprite.region_enabled = false
			_sprite.frame = 0
			_sprite.vframes = 1
			_sprite.hframes = _anim_frame_count
			_sprite.frame = clampi(_anim_frame, 0, _anim_frame_count - 1)
		_sync_sprite_outline()
		return
	_anim_frame_count = 1
	_sprite.region_enabled = false

	var sheet: Texture2D = _resolve_sheet_for_pose(current_pose)
	if sheet == null:
		return

	_sprite.texture = sheet
	_enforce_pixel_billboard()

	var tex_w: int = sheet.get_width()
	var tex_h: int = sheet.get_height()

	# Tek karelik fallback görseli (örn. 48x48) dilimlememek için güvenli kontrol.
	var frames_x: int = 1
	if tex_h > 0 and tex_w >= tex_h * 2:
		if auto_detect_square_frames and tex_w % tex_h == 0:
			frames_x = maxi(1, tex_w / tex_h)
		else:
			frames_x = maxi(1, body_count)

	_sprite.frame = 0
	_sprite.vframes = 1
	_sprite.hframes = frames_x
	_sprite.frame = clampi(body_index, 0, frames_x - 1)
	_sync_sprite_outline()


func _sync_sprite_outline() -> void:
	if _sprite is SpriteOutlineSync:
		(_sprite as SpriteOutlineSync).sync_outline()


func _resolve_sheet_for_pose(pose: Pose) -> Texture2D:
	match pose:
		Pose.PUNCH:
			if punch_sheet != null:
				return punch_sheet
		Pose.BLOCK:
			if block_sheet != null:
				return block_sheet
		Pose.IDLE:
			if idle_sheet != null:
				return idle_sheet

	if idle_sheet != null:
		return idle_sheet
	return _fallback_texture


func _update_camera_relative_flip() -> void:
	if not is_instance_valid(_sprite):
		return

	var frame_id: int = Engine.get_process_frames()
	if _cached_cam_frame != frame_id:
		_cached_cam_frame = frame_id
		_cached_cam_valid = false
		var viewport: Viewport = get_viewport()
		var cam: Camera3D = viewport.get_camera_3d() if viewport != null else null
		if cam != null:
			var cam_right: Vector3 = cam.global_transform.basis.x
			cam_right.y = 0.0
			var len_sq: float = cam_right.length_squared()
			if len_sq > 0.0001:
				_cached_cam_right = cam_right / sqrt(len_sq)
				_cached_cam_valid = true

	if _cached_cam_valid:
		var dot_right: float = facing_dir.dot(_cached_cam_right)
		if absf(dot_right) > 0.08:
			var should_flip: bool = dot_right < 0.0
			if _sprite.flip_h != should_flip:
				_sprite.flip_h = should_flip
				if is_instance_valid(_health_bar):
					_health_bar.notify_flip_changed()
		return

	if absf(facing_dir.x) > 0.08:
		var should_flip_x: bool = facing_dir.x < 0.0
		if _sprite.flip_h != should_flip_x:
			_sprite.flip_h = should_flip_x
			if is_instance_valid(_health_bar):
				_health_bar.notify_flip_changed()
