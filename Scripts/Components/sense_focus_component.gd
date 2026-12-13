class_name SenseFocusComponent
extends Node3D

## Oyuncu belirli bir süre hareketsiz kaldığında devreye giren "Hissetme / Odak" modu.
## Akış:
##  1) "Ne oluyor?" — kamera nefes alıp yaklaşır ve alçalır, dünya soğuk/soluk tona çekilir, sesler boğuklaşır.
##  2) Sonar — oyuncudan ekranı hafifçe büken bir dalga yayılır (zeminde de camgöbeği nabız halkası).
##  3) Keşif — dalga ekran kenarına vardığında ekran dışındaki tehdidin yönünde kenar parlar + "ting";
##     pusula halkasında ok ucu belirir, kamera en güçlü tehdide doğru hafifçe kayar.
##  4) Sürerken — kalp atışı kenarları nabızla attırır, dalga periyodik tekrarlar.
## Inspector'dan (sense_enabled) veya çalışma zamanında set_sense_enabled() / set_global_sense_enabled() ile açılıp kapatılır.

signal sense_activated()
signal sense_deactivated()
signal sense_enabled_changed(enabled: bool)
## Bir tehdit sonar dalgasıyla ilk kez bulunduğunda.
signal threat_discovered(world_dir: Vector3, closeness: float)

const GROUP_NAME: StringName = &"sense_focus"
const SETTINGS_PATH: String = "user://gameplay_settings.cfg"
const SETTINGS_SECTION: String = "gameplay"
const SETTINGS_KEY: String = "sense_enabled"
const MAX_SCREEN_THREATS: int = 8
const MUFFLE_EFFECT_NAME: String = "SenseMuffle"
const MUFFLE_OPEN_HZ: float = 20500.0

const SCREEN_SHADER_PATH: String = "res://Shaders/sense_focus_screen.gdshader"
const RING_SHADER_PATH: String = "res://Shaders/sense_ring.gdshader"

static var _arrow_mesh: ArrayMesh = null


class SenseIndicator:
	var mesh: MeshInstance3D = null
	var material: StandardMaterial3D = null
	var key: int = 0
	var in_use: bool = false
	var discovered: bool = false
	var pinged_ripple: int = -1
	var world_angle: float = 0.0
	var target_world_angle: float = 0.0
	var screen_dir: Vector2 = Vector2.UP
	var target_screen_dir: Vector2 = Vector2.UP
	var edge_dist: float = 1.0
	var alpha: float = 0.0
	var target_alpha: float = 0.0
	var flare: float = 0.0
	var closeness: float = 0.0
	var scale_mul: float = 1.0
	var target_scale_mul: float = 1.0
	var color: Color = Color.RED


@export_group("Genel")
## Hissetme modunu tamamen açar/kapatır (çalışma zamanında set_sense_enabled ile de değiştirilebilir).
@export var sense_enabled: bool = true:
	set(value):
		if sense_enabled == value:
			return
		sense_enabled = value
		if is_node_ready():
			_on_sense_enabled_changed()
## Açıksa kayıtlı oyun ayarı (user://gameplay_settings.cfg) Inspector değerini geçersiz kılar.
@export var use_saved_setting: bool = true
## Hareketsiz kaldıktan kaç saniye sonra mod aktifleşir.
@export_range(0.5, 10.0, 0.1, "suffix:sn") var sense_delay: float = 3.0
## Bu yarıçap (yatay) içindeki ekran dışı düşmanlar gösterilir.
@export_range(4.0, 60.0, 0.5, "suffix:m") var sense_radius: float = 22.0
## Normal düşmanlardan gösterilecek en fazla hedef (rival takımlar ayrıca takım başına 1; toplam en fazla 8).
@export_range(1, 8, 1) var max_indicators: int = 5
## Hız bu değerin altındaysa oyuncu sabit kabul edilir.
@export_range(0.01, 1.0, 0.01) var idle_velocity_threshold: float = 0.1

@export_group("Kamera")
## Mevcut kadrajdan ne kadar yaklaşılacağı (0.15 = %15 yakınlaşma).
@export_range(0.0, 0.4, 0.01) var zoom_factor: float = 0.15
@export_range(0.1, 2.0, 0.05, "suffix:sn") var zoom_in_duration: float = 0.7
@export_range(0.05, 1.0, 0.05, "suffix:sn") var zoom_out_duration: float = 0.3
## Yaklaşmadan önceki kısa "nefes alma" uzaklaşması (0.02 = %2).
@export_range(0.0, 0.08, 0.005) var inhale_amount: float = 0.022
@export_range(0.05, 0.6, 0.01, "suffix:sn") var inhale_duration: float = 0.22
## Kameranın alçalma miktarı (derece).
@export_range(0.0, 10.0, 0.5, "suffix:°") var pitch_dip_degrees: float = 2.5
## Kameranın bulunan tehditlere doğru kayma miktarı (dünya birimi).
@export_range(0.0, 2.0, 0.05) var lean_amount: float = 0.55
## Mod açıkken çok hafif nefes alma salınımı.
@export_range(0.0, 0.02, 0.001) var breathing_amount: float = 0.006

@export_group("Ekran Efekti (Shader)")
@export_range(0.0, 1.0, 0.01) var screen_desaturation: float = 0.5
@export var screen_cool_tint: Color = Color(0.66, 0.80, 0.94, 1.0)
## Kenar kararması (0.15–0.3 arası önerilir).
@export_range(0.0, 0.6, 0.01) var screen_vignette: float = 0.24
@export var screen_vignette_color: Color = Color(0.01, 0.02, 0.05, 1.0)
@export_range(0.0, 0.01, 0.0005) var screen_chroma: float = 0.0035
@export_range(0.1, 2.0, 0.05, "suffix:sn") var screen_fade_in: float = 0.9
@export_range(0.05, 1.0, 0.05, "suffix:sn") var screen_fade_out: float = 0.35
## Kenar tehdit parlamasının genişliği (ekran yüksekliği oranı).
@export_range(0.04, 0.4, 0.01) var threat_edge_width: float = 0.16
## Kenar parlamasının açısal yayılımı (büyük = daha geniş yay).
@export_range(0.01, 0.15, 0.005) var threat_spread: float = 0.035

@export_group("Sonar Dalgası")
## Aktifleşmeden ilk dalgaya kadar bekleme (nefes alma anı).
@export_range(0.0, 1.0, 0.05, "suffix:sn") var ripple_delay: float = 0.25
@export_range(0.5, 3.0, 0.05, "suffix:sn") var ripple_duration: float = 1.5
## Mod açık kaldıkça dalganın tekrar aralığı.
@export_range(1.5, 8.0, 0.1, "suffix:sn") var ripple_interval: float = 3.2
@export_range(0.0, 0.04, 0.001) var ripple_distortion: float = 0.012
@export_range(0.0, 1.0, 0.01) var ripple_glow: float = 0.22
@export var pulse_color: Color = Color(0.0, 0.898, 1.0, 1.0)  # #00E5FF

@export_group("Zemin Nabız Halkası")
@export_range(0.4, 3.0, 0.05, "suffix:sn") var pulse_duration: float = 1.6
@export_range(0.1, 2.0, 0.05, "suffix:m") var pulse_start_radius: float = 0.45
@export_range(1.0, 10.0, 0.1, "suffix:m") var pulse_end_radius: float = 5.0
@export_range(0.0, 1.0, 0.01) var pulse_alpha: float = 0.4
@export_range(0.01, 0.3, 0.005, "suffix:m") var pulse_width: float = 0.05

@export_group("Pusula Halkası")
@export_range(0.6, 4.0, 0.05, "suffix:m") var compass_radius: float = 1.45
@export_range(0.0, 1.0, 0.01) var compass_alpha: float = 0.13
@export_range(0.01, 0.2, 0.005, "suffix:m") var compass_width: float = 0.03
@export var compass_color: Color = Color(0.0, 0.898, 1.0, 1.0)
## Normal (nötr) düşman rengi; rival botlar kendi takım rengini kullanır.
@export var enemy_indicator_color: Color = Color(1.0, 0.24, 0.22, 1.0)
@export_range(0.05, 0.6, 0.01, "suffix:m") var indicator_size: float = 0.2
@export_range(0.0, 1.0, 0.01) var indicator_near_alpha: float = 0.9
@export_range(0.0, 1.0, 0.01) var indicator_far_alpha: float = 0.3
## Oyuncu hareket ettiğinde işaretlerin sönerek kaybolma süresi.
@export_range(0.1, 2.0, 0.05, "suffix:sn") var indicator_fade_out: float = 0.9
@export_range(0.05, 1.0, 0.05, "suffix:sn") var indicator_fade_in: float = 0.35
## Düşman taraması aralığı (her kare yerine).
@export_range(0.05, 0.5, 0.01, "suffix:sn") var scan_interval: float = 0.18
## Halkaların oyuncu orijinine göre yerden yüksekliği.
@export var ground_offset: float = -0.44

@export_group("Ses")
@export var sound_enabled: bool = true
## Müzik/efektleri "su altı" gibi boğuklaştırır.
@export var muffle_enabled: bool = true
@export_range(200.0, 8000.0, 50.0, "suffix:Hz") var muffle_music_cutoff_hz: float = 900.0
@export_range(200.0, 12000.0, 50.0, "suffix:Hz") var muffle_sfx_cutoff_hz: float = 2400.0
@export_range(0.1, 2.0, 0.05, "suffix:sn") var muffle_fade_in: float = 0.6
@export_range(0.05, 1.0, 0.05, "suffix:sn") var muffle_fade_out: float = 0.35
@export_range(0.5, 2.0, 0.05, "suffix:sn") var heartbeat_interval: float = 1.05
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var heartbeat_volume_db: float = -13.0
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var sonar_volume_db: float = -9.0
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var ping_volume_db: float = -13.0

var _player: Player = null
var _idle_timer: float = 0.0
var _is_active: bool = false
var _active_time: float = 0.0

var _zoom_blend: float = 0.0
var _applied_zoom_mult: float = 1.0
var _zoom_tween: Tween = null
var _pitch_offset: float = 0.0
var _pitch_tween: Tween = null
var _lean: Vector2 = Vector2.ZERO

var _screen_intensity: float = 0.0
var _screen_tween: Tween = null
var _screen_layer: CanvasLayer = null
var _screen_material: ShaderMaterial = null
var _threat_dirs := PackedVector2Array()
var _threat_cols := PackedColorArray()

var _muffle: float = 0.0
var _muffle_tween: Tween = null
var _applied_muffle: float = -1.0

var _heart_timer: float = 0.0
var _heartbeat: float = 0.0

var _ripple_id: int = 0
var _ripple_elapsed: float = -1.0
var _ripple_cooldown: float = 0.0
var _ripple_max: float = 1.5
var _player_screen: Vector2 = Vector2(0.5, 0.5)  # Ekran yüksekliği birimiyle (x en-boy oranına göre)
var _screen_aspect: float = 1.7778

var _visual_root: Node3D = null
var _pulse_mesh: MeshInstance3D = null
var _pulse_material: ShaderMaterial = null
var _pulse_elapsed: float = -1.0

var _compass_mesh: MeshInstance3D = null
var _compass_material: ShaderMaterial = null
var _indicator_master: float = 0.0
var _indicators: Array[SenseIndicator] = []
var _scan_timer: float = 0.0

var _audio_players: Array[AudioStreamPlayer] = []
var _audio_cursor: int = 0


func _ready() -> void:
	add_to_group(GROUP_NAME)
	_player = get_parent() as Player
	if use_saved_setting:
		var saved: Variant = load_saved_sense_enabled()
		if saved != null:
			sense_enabled = bool(saved)
	_threat_dirs.resize(MAX_SCREEN_THREATS)
	_threat_cols.resize(MAX_SCREEN_THREATS)
	_build_visuals()
	_build_audio()
	if is_instance_valid(SquadManager) and not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
		SquadManager.match_state_changed.connect(_on_match_state_changed)


func _exit_tree() -> void:
	if is_instance_valid(SquadManager) and SquadManager.match_state_changed.is_connected(_on_match_state_changed):
		SquadManager.match_state_changed.disconnect(_on_match_state_changed)
	for tw: Tween in [_zoom_tween, _pitch_tween, _screen_tween, _muffle_tween]:
		_kill_tween(tw)
	_restore_camera_immediately()
	_muffle = 0.0
	_apply_muffle()


# --- Açma / Kapama -------------------------------------------------------------

func set_sense_enabled(enabled: bool) -> void:
	sense_enabled = enabled


func is_sense_enabled() -> bool:
	return sense_enabled


func is_sense_active() -> bool:
	return _is_active


## Tüm sahnedeki hissetme bileşenlerine uygular ve ayarı kaydeder (ayarlar menüsü bunu çağırır).
static func set_global_sense_enabled(enabled: bool, tree: SceneTree = null) -> void:
	save_sense_enabled(enabled)
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for node: Node in tree.get_nodes_in_group(GROUP_NAME):
		var comp: SenseFocusComponent = node as SenseFocusComponent
		if comp != null:
			comp.set_sense_enabled(enabled)


## Kayıtlı ayar yoksa null döner.
static func load_saved_sense_enabled() -> Variant:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return null
	if not cfg.has_section_key(SETTINGS_SECTION, SETTINGS_KEY):
		return null
	return bool(cfg.get_value(SETTINGS_SECTION, SETTINGS_KEY, true))


static func get_saved_or_default_sense_enabled(default_value: bool = true) -> bool:
	var saved: Variant = load_saved_sense_enabled()
	return default_value if saved == null else bool(saved)


static func save_sense_enabled(enabled: bool) -> void:
	var cfg := ConfigFile.new()
	var _load_err: Error = cfg.load(SETTINGS_PATH)  # Yoksa boş başlar; diğer anahtarlar korunur.
	cfg.set_value(SETTINGS_SECTION, SETTINGS_KEY, enabled)
	var _save_err: Error = cfg.save(SETTINGS_PATH)


func _on_sense_enabled_changed() -> void:
	if not sense_enabled:
		_idle_timer = 0.0
		_deactivate(false)
	sense_enabled_changed.emit(sense_enabled)


## Ölüm / sahne geçişi gibi anlarda her şeyi anında sıfırlar (oyuncu _on_died başında çağırır;
## deathcam yakınlaşmayı mevcut kamera size'ı üzerinden hesapladığı için önce çarpan geri alınmalı).
func cancel_sense_immediately() -> void:
	_deactivate(true)


# --- Ana Döngü -----------------------------------------------------------------

func _process(delta: float) -> void:
	var context_ok: bool = _is_context_ready()
	if not sense_enabled or not context_ok:
		_idle_timer = 0.0
		if _is_active:
			_deactivate(false)
	elif _is_owner_idle():
		if not _is_active:
			_idle_timer += delta
			if _idle_timer >= sense_delay:
				_activate()
	else:
		_idle_timer = 0.0
		if _is_active:
			_deactivate(false)

	_update_screen_space()

	if _is_active:
		_active_time += delta
		_scan_timer -= delta
		if _scan_timer <= 0.0:
			_scan_timer = scan_interval
			_scan_targets()
		_ripple_cooldown -= delta
		if _ripple_cooldown <= 0.0:
			_ripple_cooldown = ripple_interval
			_start_ripple()
		_tick_heartbeat(delta)
	else:
		_heartbeat = move_toward(_heartbeat, 0.0, delta * 4.0)

	_tick_ripple(delta)
	_tick_pulse(delta)
	_tick_indicators(delta)
	_tick_camera(delta)
	_apply_screen_shader()
	_apply_muffle()
	_follow_owner()


func _is_context_ready() -> bool:
	if not is_instance_valid(_player) or _player.is_game_over:
		return false
	if not is_instance_valid(SquadManager) or not SquadManager.is_gameplay_active():
		return false
	if _player.has_method("is_sense_context_ready") and not bool(_player.call("is_sense_context_ready")):
		return false
	var cam: Camera3D = _player.camera_3d
	if not is_instance_valid(cam):
		return false
	var vp: Viewport = get_viewport()
	if vp == null or vp.get_camera_3d() != cam:
		return false  # Maç introsu / başka kamera aktif
	var rig: CameraRig = _player.camera_pivot_y as CameraRig
	if rig != null and not rig.input_enabled:
		return false  # Deathcam veya kamera geçişi sürüyor
	return true


func _is_owner_idle() -> bool:
	var flat_vel := Vector2(_player.velocity.x, _player.velocity.z)
	if flat_vel.length() >= idle_velocity_threshold:
		return false
	if Input.get_vector("move_left", "move_right", "move_up", "move_down") != Vector2.ZERO:
		return false
	if InputMap.has_action("jump") and Input.is_action_pressed("jump"):
		return false
	if _player.has_method("is_sense_idle") and not bool(_player.call("is_sense_idle")):
		return false
	return true


func _activate() -> void:
	if _is_active:
		return
	_is_active = true
	_active_time = 0.0
	_scan_timer = 0.0
	_ripple_cooldown = ripple_delay
	_heart_timer = ripple_delay + 0.65  # İlk atış dalga yola çıktıktan biraz sonra
	_scan_targets()

	# Kamera: kısa nefes alma (uzaklaşma) -> yumuşak yaklaşma
	_kill_tween(_zoom_tween)
	_zoom_tween = create_tween()
	var inhale_blend: float = -inhale_amount / maxf(0.001, zoom_factor) if zoom_factor > 0.001 else 0.0
	if inhale_amount > 0.0 and _zoom_blend < 0.05:
		_zoom_tween.tween_property(self, "_zoom_blend", inhale_blend, inhale_duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_zoom_tween.tween_property(self, "_zoom_blend", 1.0, zoom_in_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_kill_tween(_pitch_tween)
	_pitch_tween = create_tween()
	_pitch_tween.tween_interval(inhale_duration * 0.5)
	_pitch_tween.tween_property(self, "_pitch_offset", pitch_dip_degrees, zoom_in_duration + 0.3) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_kill_tween(_screen_tween)
	_screen_tween = create_tween()
	_screen_tween.tween_property(self, "_screen_intensity", 1.0, screen_fade_in) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	_kill_tween(_muffle_tween)
	_muffle_tween = create_tween()
	_muffle_tween.tween_property(self, "_muffle", 1.0, muffle_fade_in) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	_play_sfx(ProceduralSfx.get_sense_sonar(), sonar_volume_db, 1.0)
	sense_activated.emit()


## immediate = true: kamera, ekran efekti, ses ve işaretler anında sıfırlanır (ölüm / sahne değişimi).
func _deactivate(immediate: bool) -> void:
	var was_active: bool = _is_active
	_is_active = false
	_idle_timer = 0.0

	for tw: Tween in [_zoom_tween, _pitch_tween, _screen_tween, _muffle_tween]:
		_kill_tween(tw)
	if immediate:
		_restore_camera_immediately()
		_pitch_offset = 0.0
		_lean = Vector2.ZERO
		_push_rig_offsets()
		_screen_intensity = 0.0
		_muffle = 0.0
		_heartbeat = 0.0
		_ripple_elapsed = -1.0
		_pulse_elapsed = -1.0
		_indicator_master = 0.0
		_hide_all_indicators()
		_apply_screen_shader()
		_apply_muffle()
	else:
		if absf(_zoom_blend) > 0.0001:
			_zoom_tween = create_tween()
			_zoom_tween.tween_property(self, "_zoom_blend", 0.0, zoom_out_duration) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if absf(_pitch_offset) > 0.0001:
			_pitch_tween = create_tween()
			_pitch_tween.tween_property(self, "_pitch_offset", 0.0, zoom_out_duration) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if _screen_intensity > 0.0:
			_screen_tween = create_tween()
			_screen_tween.tween_property(self, "_screen_intensity", 0.0, screen_fade_out) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if _muffle > 0.0:
			_muffle_tween = create_tween()
			_muffle_tween.tween_property(self, "_muffle", 0.0, muffle_fade_out) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		# Dalga yumuşakça söner; işaretler _tick_indicators içinde indicator_fade_out süresinde kaybolur.
		for ind: SenseIndicator in _indicators:
			if ind.in_use:
				ind.target_alpha = 0.0

	if was_active:
		sense_deactivated.emit()


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state != SquadManager.MatchState.PLAYING:
		_deactivate(new_state == SquadManager.MatchState.GAME_OVER)


# --- Kamera ----------------------------------------------------------------------

func _tick_camera(delta: float) -> void:
	# Bulunan tehditlerin ağırlıklı yönüne doğru hafif kadraj kayması ("göz oraya çekilir").
	var target := Vector2.ZERO
	if _is_active and lean_amount > 0.0:
		var sum := Vector2.ZERO
		for ind: SenseIndicator in _indicators:
			if ind.in_use and ind.discovered:
				sum += ind.screen_dir * (0.25 + ind.closeness * ind.closeness) * ind.alpha
		if sum.length() > 0.05:
			target = sum.normalized() * lean_amount * clampf(sum.length(), 0.0, 1.0)
	# Aktifken yavaş süzülür, çıkışta ~0.3 sn içinde döner.
	var rate: float = 1.8 if _is_active else 12.0
	_lean = _lean.lerp(target, 1.0 - exp(-delta * rate))
	_push_rig_offsets()
	_apply_camera_zoom()


func _push_rig_offsets() -> void:
	if not is_instance_valid(_player):
		return
	var rig: CameraRig = _player.camera_pivot_y as CameraRig
	if rig == null:
		return
	# Ekran Y aşağı doğru; kamera v_offset yukarı doğru.
	rig.sense_offset = Vector2(_lean.x, -_lean.y)
	rig.sense_pitch_offset = _pitch_offset


## Yakınlaşmayı mevcut kamera değerinin üzerine oransal (çarpan) olarak uygular;
## başka sistemler size / mesafe değerini değiştirse bile yalnızca bizim payımız eklenip çıkarılır.
func _apply_camera_zoom() -> void:
	if not is_instance_valid(_player):
		return
	var cam: Camera3D = _player.camera_3d
	if not is_instance_valid(cam):
		return
	var blend: float = clampf(_zoom_blend, -1.0, 1.0)
	var breath: float = 0.0
	if _is_active and blend > 0.0:
		breath = sin(_active_time * 1.25) * breathing_amount * blend
	var desired: float = 1.0 - clampf(zoom_factor, 0.0, 0.9) * blend + breath
	if is_equal_approx(desired, _applied_zoom_mult):
		return
	var ratio: float = desired / maxf(0.001, _applied_zoom_mult)
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		cam.size = maxf(0.01, cam.size * ratio)
	elif cam.projection == Camera3D.PROJECTION_PERSPECTIVE:
		cam.position.z *= ratio
	_applied_zoom_mult = desired


func _restore_camera_immediately() -> void:
	_zoom_blend = 0.0  # blend 0 iken nefes salınımı da sıfırdır -> çarpan tam 1'e döner
	_apply_camera_zoom()
	_applied_zoom_mult = 1.0


# --- Ekran Efekti / Ses ----------------------------------------------------------

func _update_screen_space() -> void:
	if not is_instance_valid(_player):
		return
	var cam: Camera3D = _player.camera_3d
	var vp: Viewport = get_viewport()
	if not is_instance_valid(cam) or vp == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	if vp_size.y < 1.0:
		return
	_screen_aspect = vp_size.x / vp_size.y
	var p: Vector2 = cam.unproject_position(_player.global_position)
	_player_screen = Vector2(p.x / vp_size.y, p.y / vp_size.y)


func _tick_heartbeat(delta: float) -> void:
	_heart_timer -= delta
	if _heart_timer <= 0.0:
		_heart_timer += heartbeat_interval
		_play_sfx(ProceduralSfx.get_sense_heartbeat(), heartbeat_volume_db, 1.0)
	# "lub" + "dub" zarfı (ses örneğiyle aynı zamanlama)
	var phase: float = heartbeat_interval - _heart_timer
	var lub: float = exp(-pow(phase / 0.07, 2.0))
	var dub: float = exp(-pow((phase - 0.19) / 0.08, 2.0)) * 0.65
	var fade_in: float = clampf(_active_time / 1.2, 0.0, 1.0)
	_heartbeat = (lub + dub) * fade_in


func _apply_screen_shader() -> void:
	if not is_instance_valid(_screen_material):
		return
	var any_threat: bool = false
	var n: int = 0
	for ind: SenseIndicator in _indicators:
		if not ind.in_use or n >= MAX_SCREEN_THREATS:
			continue
		var strength: float = _get_indicator_visibility(ind)
		strength *= 0.85 + _heartbeat * 0.3
		if strength <= 0.002:
			continue
		var c: Color = ind.color
		_threat_dirs[n] = ind.screen_dir
		_threat_cols[n] = Color(c.r, c.g, c.b, clampf(strength, 0.0, 1.6))
		n += 1
		any_threat = true
	var ripple_on: bool = _ripple_elapsed >= 0.0
	var visible_now: bool = _screen_intensity > 0.002 or any_threat or ripple_on
	_screen_layer.visible = visible_now
	if not visible_now:
		return

	var m: ShaderMaterial = _screen_material
	m.set_shader_parameter("intensity", _screen_intensity)
	m.set_shader_parameter("player_uv", Vector2(_player_screen.x / maxf(0.01, _screen_aspect), _player_screen.y))
	m.set_shader_parameter("desaturation", screen_desaturation)
	m.set_shader_parameter("cool_tint", screen_cool_tint)
	m.set_shader_parameter("vignette_strength", screen_vignette)
	m.set_shader_parameter("vignette_color", screen_vignette_color)
	m.set_shader_parameter("chroma_amount", screen_chroma)
	m.set_shader_parameter("heartbeat", _heartbeat)
	m.set_shader_parameter("threat_count", n)
	m.set_shader_parameter("threat_dirs", _threat_dirs)
	m.set_shader_parameter("threat_cols", _threat_cols)
	m.set_shader_parameter("threat_edge_width", threat_edge_width)
	m.set_shader_parameter("threat_spread", threat_spread)
	m.set_shader_parameter("ripple_color", pulse_color)
	m.set_shader_parameter("ripple_glow", ripple_glow)
	m.set_shader_parameter("ripple_distort", ripple_distortion)
	if ripple_on:
		var t: float = clampf(_ripple_elapsed / maxf(0.05, ripple_duration), 0.0, 1.0)
		var fade: float = (1.0 - t) * clampf(t / 0.06, 0.0, 1.0)
		if not _is_active:
			fade *= _screen_intensity
		m.set_shader_parameter("ripple_front", _get_ripple_front())
		m.set_shader_parameter("ripple_fade", fade)
	else:
		m.set_shader_parameter("ripple_fade", 0.0)


func _apply_muffle() -> void:
	var m: float = _muffle if muffle_enabled else 0.0
	if is_equal_approx(m, _applied_muffle):
		return
	_applied_muffle = m
	_set_bus_lowpass(&"Music", muffle_music_cutoff_hz, m)
	_set_bus_lowpass(&"SFX", muffle_sfx_cutoff_hz, m)


static func _set_bus_lowpass(bus_name: StringName, target_hz: float, amount: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	var fx_idx: int = -1
	for i: int in range(AudioServer.get_bus_effect_count(bus_idx)):
		var fx: AudioEffect = AudioServer.get_bus_effect(bus_idx, i)
		if fx is AudioEffectLowPassFilter and fx.resource_name == MUFFLE_EFFECT_NAME:
			fx_idx = i
			break
	if fx_idx < 0:
		if amount <= 0.001:
			return
		var lp := AudioEffectLowPassFilter.new()
		lp.resource_name = MUFFLE_EFFECT_NAME
		lp.cutoff_hz = MUFFLE_OPEN_HZ
		AudioServer.add_bus_effect(bus_idx, lp)
		fx_idx = AudioServer.get_bus_effect_count(bus_idx) - 1
	var filter: AudioEffectLowPassFilter = AudioServer.get_bus_effect(bus_idx, fx_idx) as AudioEffectLowPassFilter
	# Logaritmik geçiş: kulağa doğal gelen kesim kayması
	filter.cutoff_hz = MUFFLE_OPEN_HZ * pow(target_hz / MUFFLE_OPEN_HZ, clampf(amount, 0.0, 1.0))
	AudioServer.set_bus_effect_enabled(bus_idx, fx_idx, amount > 0.001)


func _build_audio() -> void:
	for i: int in range(3):
		var p := AudioStreamPlayer.new()
		p.name = "SenseAudio%d" % i
		# Master'a çalar: hissetme sesleri boğuklaştırma filtresinden etkilenmez, net duyulur.
		p.bus = &"Master"
		add_child(p)
		_audio_players.append(p)


func _play_sfx(stream: AudioStream, vol_db: float, pitch: float) -> void:
	if not sound_enabled or stream == null or _audio_players.is_empty():
		return
	var sfx_lin: float = 1.0
	if is_instance_valid(AudioManager) and AudioManager.has_method("get_sfx_volume"):
		sfx_lin = float(AudioManager.call("get_sfx_volume"))
	if sfx_lin <= 0.001:
		return
	var p: AudioStreamPlayer = _audio_players[_audio_cursor]
	_audio_cursor = (_audio_cursor + 1) % _audio_players.size()
	p.stream = stream
	p.volume_db = vol_db + linear_to_db(sfx_lin)
	p.pitch_scale = pitch
	p.play()


# --- Sonar Dalgası ----------------------------------------------------------------

func _start_ripple() -> void:
	_ripple_id += 1
	_ripple_elapsed = 0.0
	_pulse_elapsed = 0.0
	# Dalga ekranın en uzak köşesini de geçsin.
	var corners: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(_screen_aspect, 0.0), Vector2(0.0, 1.0), Vector2(_screen_aspect, 1.0)
	]
	var far: float = 0.0
	for c: Vector2 in corners:
		far = maxf(far, c.distance_to(_player_screen))
	_ripple_max = far + 0.08
	if _ripple_id > 1:
		_play_sfx(ProceduralSfx.get_sense_sonar(), sonar_volume_db - 9.0, 1.06)


func _get_ripple_front() -> float:
	var t: float = clampf(_ripple_elapsed / maxf(0.05, ripple_duration), 0.0, 1.0)
	return _ripple_max * (1.0 - pow(1.0 - t, 1.8))


func _tick_ripple(delta: float) -> void:
	if _ripple_elapsed < 0.0:
		return
	_ripple_elapsed += delta
	if _ripple_elapsed >= ripple_duration:
		_ripple_elapsed = -1.0
		return
	if not _is_active:
		return
	var front: float = _get_ripple_front()
	for ind: SenseIndicator in _indicators:
		if not ind.in_use or ind.pinged_ripple == _ripple_id or ind.target_alpha <= 0.0:
			continue
		if front >= ind.edge_dist:
			ind.pinged_ripple = _ripple_id
			if not ind.discovered:
				ind.discovered = true
				ind.flare = 1.0
				ind.scale_mul = 1.8
				_play_sfx(ProceduralSfx.get_sense_ping(), ping_volume_db + ind.closeness * 3.0, lerpf(0.9, 1.22, ind.closeness))
				threat_discovered.emit(Vector3(sin(ind.target_world_angle), 0.0, cos(ind.target_world_angle)), ind.closeness)
			else:
				ind.flare = maxf(ind.flare, 0.5)
				ind.scale_mul = maxf(ind.scale_mul, 1.35)


## Oyuncudan ekran yönünde kenara olan mesafe (ekran yüksekliği birimi).
func _edge_distance(dir: Vector2) -> float:
	var best: float = 10.0
	if dir.x > 0.0001:
		best = minf(best, (_screen_aspect - _player_screen.x) / dir.x)
	elif dir.x < -0.0001:
		best = minf(best, -_player_screen.x / dir.x)
	if dir.y > 0.0001:
		best = minf(best, (1.0 - _player_screen.y) / dir.y)
	elif dir.y < -0.0001:
		best = minf(best, -_player_screen.y / dir.y)
	return maxf(0.0, best)


# --- Görseller -------------------------------------------------------------------

func _build_visuals() -> void:
	var ring_shader: Shader = load(RING_SHADER_PATH) as Shader
	var screen_shader: Shader = load(SCREEN_SHADER_PATH) as Shader

	_visual_root = Node3D.new()
	_visual_root.name = "SenseVisualRoot"
	_visual_root.top_level = true
	add_child(_visual_root)

	var pulse_extent: float = pulse_end_radius + pulse_width * 2.0
	_pulse_material = _make_ring_material(ring_shader, pulse_color, pulse_extent, pulse_width)
	_pulse_mesh = _make_ring_mesh_instance("SensePulseRing", pulse_extent, _pulse_material)
	_pulse_mesh.visible = false
	_visual_root.add_child(_pulse_mesh)

	var compass_extent: float = compass_radius + compass_width * 2.0 + 0.1
	_compass_material = _make_ring_material(ring_shader, compass_color, compass_extent, compass_width)
	_compass_material.set_shader_parameter("radius", compass_radius)
	_compass_mesh = _make_ring_mesh_instance("SenseCompassRing", compass_extent, _compass_material)
	_compass_mesh.visible = false
	_visual_root.add_child(_compass_mesh)

	# HUD (50+) altında, 3D dünyanın üstünde tam ekran efekt katmanı
	_screen_layer = CanvasLayer.new()
	_screen_layer.name = "SenseScreenFx"
	_screen_layer.layer = 3
	_screen_layer.visible = false
	add_child(_screen_layer)

	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_material = ShaderMaterial.new()
	_screen_material.shader = screen_shader
	rect.material = _screen_material
	_screen_layer.add_child(rect)


func _make_ring_material(shader: Shader, color: Color, extent: float, width: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = 1
	mat.set_shader_parameter("ring_color", color)
	mat.set_shader_parameter("extent", extent)
	mat.set_shader_parameter("width", width)
	mat.set_shader_parameter("alpha", 0.0)
	return mat


func _make_ring_mesh_instance(node_name: String, extent: float, mat: ShaderMaterial) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(extent * 2.0, extent * 2.0)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 2
	return mi


func _follow_owner() -> void:
	if not is_instance_valid(_visual_root) or not is_instance_valid(_player):
		return
	var p: Vector3 = _player.global_position
	_visual_root.global_transform = Transform3D(Basis.IDENTITY, Vector3(p.x, p.y + ground_offset, p.z))


func _tick_pulse(delta: float) -> void:
	if not is_instance_valid(_pulse_mesh):
		return
	if _pulse_elapsed < 0.0:
		_pulse_mesh.visible = false
		return
	_pulse_elapsed += delta
	var t: float = _pulse_elapsed / maxf(0.05, pulse_duration)
	if t >= 1.0:
		_pulse_elapsed = -1.0
		_pulse_mesh.visible = false
		return
	var eased: float = 1.0 - pow(1.0 - t, 3.0)
	var r: float = lerpf(pulse_start_radius, pulse_end_radius, eased)
	var fade_in: float = clampf(t / 0.1, 0.0, 1.0)
	var fade_out: float = pow(1.0 - t, 1.4)
	var global_fade: float = 1.0 if _is_active else _screen_intensity
	_pulse_material.set_shader_parameter("radius", r)
	_pulse_material.set_shader_parameter("alpha", pulse_alpha * fade_in * fade_out * global_fade)
	_pulse_material.set_shader_parameter("inner_fill", 0.12 * (1.0 - t))
	_pulse_mesh.visible = true


# --- Düşman Taraması / Pusula ------------------------------------------------------

func _scan_targets() -> void:
	if not is_instance_valid(_player) or not is_instance_valid(SquadManager):
		return
	var cam: Camera3D = _player.camera_3d
	if not is_instance_valid(cam):
		return

	var origin: Vector3 = _player.global_position
	var own_faction: int = _player.get_faction_id()
	var indices: PackedInt32Array = SquadManager.query_spatial(origin, sense_radius)

	var neutral_candidates: Array[Dictionary] = []
	var rival_best: Dictionary = {}  # faction_id -> {node, pos, dist, is_leader}

	for idx: int in indices:
		var node: Node3D = SquadManager.spatial_nodes[idx]
		if not is_instance_valid(node) or node == _player:
			continue
		var fid: int = _get_node_faction(node)
		if fid < 0 or fid == own_faction or not SquadManager.is_hostile(own_faction, fid):
			continue
		var pos: Vector3 = SquadManager.spatial_positions[idx]
		if cam.is_position_in_frustum(pos):
			continue
		var dist: float = Vector2(pos.x - origin.x, pos.z - origin.z).length()
		if dist < 0.05:
			continue

		if fid == SquadManager.NEUTRAL_FACTION_ID:
			neutral_candidates.append({"node": node, "pos": pos, "dist": dist})
		else:
			var is_leader: bool = SquadManager.get_faction_leader(fid) == node
			var current: Variant = rival_best.get(fid)
			# Takım başına tek işaret: lider ekran dışındaysa lider, değilse en yakın üye.
			if current == null:
				rival_best[fid] = {"node": node, "pos": pos, "dist": dist, "is_leader": is_leader}
			else:
				var cur: Dictionary = current as Dictionary
				if is_leader and not bool(cur["is_leader"]):
					rival_best[fid] = {"node": node, "pos": pos, "dist": dist, "is_leader": true}
				elif not bool(cur["is_leader"]) and dist < float(cur["dist"]):
					rival_best[fid] = {"node": node, "pos": pos, "dist": dist, "is_leader": false}

	neutral_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"])
	)

	# Önce rival takımlar (daha önemli), sonra en yakın nötrler; toplam ekran limiti 8.
	var targets: Array[Dictionary] = []
	for key: Variant in rival_best.keys():
		if targets.size() >= MAX_SCREEN_THREATS:
			break
		var fid: int = int(key)
		var rb: Dictionary = rival_best[fid] as Dictionary
		# Rival anahtarı negatif faction id: lider değişse de işaret zıplamaz.
		targets.append({"key": -fid, "pos": rb["pos"], "dist": rb["dist"], "color": SquadManager.get_faction_color(fid)})
	var neutral_room: int = mini(max_indicators, MAX_SCREEN_THREATS - targets.size())
	for i: int in range(mini(neutral_room, neutral_candidates.size())):
		var c: Dictionary = neutral_candidates[i]
		var n: Node3D = c["node"] as Node3D
		targets.append({"key": n.get_instance_id(), "pos": c["pos"], "dist": c["dist"], "color": enemy_indicator_color})

	_assign_indicators(cam, origin, targets)


func _get_node_faction(node: Node3D) -> int:
	if node is Unit:
		return (node as Unit).get_faction_id()
	if node is Player:
		return (node as Player).get_faction_id()
	if node.has_method("get_faction_id"):
		return int(node.call("get_faction_id"))
	return -1


func _assign_indicators(cam: Camera3D, origin: Vector3, targets: Array[Dictionary]) -> void:
	var player_px: Vector2 = cam.unproject_position(origin)
	var used_keys: Dictionary = {}
	for tgt: Dictionary in targets:
		var key: int = int(tgt["key"])
		used_keys[key] = true
		var pos: Vector3 = tgt["pos"] as Vector3
		var dist: float = float(tgt["dist"])
		var ang: float = atan2(pos.x - origin.x, pos.z - origin.z)
		var closeness: float = 1.0 - clampf(dist / maxf(0.01, sense_radius), 0.0, 1.0)
		var sdir: Vector2 = cam.unproject_position(pos) - player_px
		if sdir.length_squared() < 0.0001:
			continue
		sdir = sdir.normalized()

		var ind: SenseIndicator = _find_indicator(key)
		if ind == null:
			ind = _acquire_indicator()
			ind.key = key
			ind.in_use = true
			ind.discovered = false
			ind.pinged_ripple = -1
			ind.world_angle = ang
			ind.screen_dir = sdir
			ind.alpha = 0.0
			ind.flare = 0.0
			ind.scale_mul = 0.6
		ind.target_world_angle = ang
		ind.target_screen_dir = sdir
		ind.edge_dist = _edge_distance(sdir)
		ind.closeness = closeness
		ind.target_alpha = lerpf(indicator_far_alpha, indicator_near_alpha, closeness * closeness)
		ind.target_scale_mul = lerpf(0.8, 1.15, closeness)
		ind.color = tgt["color"] as Color

	for ind: SenseIndicator in _indicators:
		if ind.in_use and not used_keys.has(ind.key):
			ind.target_alpha = 0.0


func _find_indicator(key: int) -> SenseIndicator:
	for ind: SenseIndicator in _indicators:
		if ind.in_use and ind.key == key:
			return ind
	return null


func _acquire_indicator() -> SenseIndicator:
	for ind: SenseIndicator in _indicators:
		if not ind.in_use:
			return ind
	var ind := SenseIndicator.new()
	ind.material = StandardMaterial3D.new()
	ind.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ind.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ind.material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ind.material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ind.material.render_priority = 2
	ind.mesh = MeshInstance3D.new()
	ind.mesh.name = "SenseIndicator%d" % _indicators.size()
	ind.mesh.mesh = _get_arrow_mesh()
	ind.mesh.material_override = ind.material
	ind.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ind.mesh.layers = 2
	ind.mesh.visible = false
	_visual_root.add_child(ind.mesh)
	_indicators.append(ind)
	return ind


## Ekran parlaması ve pusula oku için ortak görünürlük (keşfedilmemiş tehdit görünmez).
func _get_indicator_visibility(ind: SenseIndicator) -> float:
	if not ind.discovered:
		return 0.0
	return (ind.alpha + ind.flare * 0.7) * _indicator_master


func _tick_indicators(delta: float) -> void:
	# Ana görünürlük: aktifken belirir, hareket edilince indicator_fade_out süresinde söner.
	if _is_active:
		_indicator_master = move_toward(_indicator_master, 1.0, delta / maxf(0.01, indicator_fade_in))
	else:
		_indicator_master = move_toward(_indicator_master, 0.0, delta / maxf(0.01, indicator_fade_out))

	var any_discovered: bool = false
	var blend: float = 1.0 - exp(-delta * 10.0)
	var alpha_step: float = delta / maxf(0.01, indicator_fade_in)
	for ind: SenseIndicator in _indicators:
		if not ind.in_use:
			continue
		if _is_active and ind.discovered:
			ind.alpha = move_toward(ind.alpha, ind.target_alpha, alpha_step)
		elif _is_active and ind.target_alpha <= 0.0:
			ind.alpha = move_toward(ind.alpha, 0.0, alpha_step)
		ind.flare = move_toward(ind.flare, 0.0, delta / 0.75)
		ind.world_angle = lerp_angle(ind.world_angle, ind.target_world_angle, blend)
		ind.screen_dir = ind.screen_dir.slerp(ind.target_screen_dir, blend)
		ind.scale_mul = lerpf(ind.scale_mul, ind.target_scale_mul, 1.0 - exp(-delta * 7.0))

		var released: bool = (ind.target_alpha <= 0.0 and ind.alpha <= 0.005 and ind.flare <= 0.005) \
			or (not _is_active and _indicator_master <= 0.0)
		if released:
			ind.in_use = false
			ind.discovered = false
			ind.mesh.visible = false
			continue
		if ind.discovered:
			any_discovered = true

		var shown_alpha: float = minf(1.0, _get_indicator_visibility(ind))
		var dir := Vector3(sin(ind.world_angle), 0.0, cos(ind.world_angle))
		var s: float = indicator_size * ind.scale_mul
		var b := Basis(Vector3.UP, ind.world_angle).scaled(Vector3(s, 1.0, s))
		ind.mesh.transform = Transform3D(b, dir * compass_radius + Vector3(0.0, 0.01, 0.0))
		var c: Color = ind.color.lerp(Color.WHITE, ind.flare * 0.45)
		c.a = shown_alpha
		ind.material.albedo_color = c
		ind.mesh.visible = shown_alpha > 0.003

	if is_instance_valid(_compass_mesh):
		var compass_a: float = compass_alpha * _indicator_master * (1.0 if any_discovered else 0.5)
		compass_a *= 0.9 + _heartbeat * 0.25
		_compass_material.set_shader_parameter("alpha", compass_a)
		_compass_mesh.visible = compass_a > 0.002


func _hide_all_indicators() -> void:
	for ind: SenseIndicator in _indicators:
		ind.in_use = false
		ind.discovered = false
		ind.alpha = 0.0
		ind.target_alpha = 0.0
		ind.flare = 0.0
		if is_instance_valid(ind.mesh):
			ind.mesh.visible = false
	if is_instance_valid(_compass_mesh):
		_compass_mesh.visible = false
	if is_instance_valid(_pulse_mesh):
		_pulse_mesh.visible = false


## +Z yönünü gösteren düz ok ucu (chevron), birim boyutta; XZ düzleminde.
static func _get_arrow_mesh() -> ArrayMesh:
	if _arrow_mesh != null:
		return _arrow_mesh
	var tip := Vector3(0.0, 0.0, 0.75)
	var left := Vector3(-0.6, 0.0, -0.35)
	var right := Vector3(0.6, 0.0, -0.35)
	var notch := Vector3(0.0, 0.0, -0.02)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.add_vertex(tip)
	st.add_vertex(notch)
	st.add_vertex(left)
	st.add_vertex(tip)
	st.add_vertex(right)
	st.add_vertex(notch)
	_arrow_mesh = st.commit()
	return _arrow_mesh


func _kill_tween(tw: Tween) -> void:
	if tw != null and tw.is_valid():
		tw.kill()
