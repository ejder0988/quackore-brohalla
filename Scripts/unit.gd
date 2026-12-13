class_name Unit
extends CharacterBody3D

enum AIState {
	IDLE,
	WANDER,
	FOLLOW,
	CHASE,
	ATTACK,
	ORBIT_WAIT,
	KITE_RETREAT,
	FORCE_RETURN,
	BOT_LEADER
}

@export var faction_id: int = 0
@export var is_faction_leader: bool = false
@export var leader_color_override: Color = Color(0.0, 0.0, 0.0, 0.0)
@export var class_profile: UnitClassProfile = null
@export_range(1, 5) var class_level: int = 1
@export var body_index: int = -1
@export var stats: UnitStats = null

@export_group("AI Ayarları")
@export var follow_stop_distance: float = 2.1
@export var hard_leash_distance: float = 6.0
@export var reengage_distance: float = 3.5
@export var max_target_distance_from_leader: float = 5.5
@export var catchup_speed_multiplier: float = 1.30
@export var separation_radius: float = 1.2
@export var separation_weight: float = 2.2
@export var wander_radius: float = 3.2
@export var wander_pause_min: float = 1.2
@export var wander_pause_max: float = 2.8
@export var move_acceleration: float = 18.0
@export var orbit_standoff_min: float = 2.9
@export var orbit_standoff_max: float = 3.9
## Liderine geri koşan (FORCE_RETURN) takipçi, saldırı menzilinin bu katı içindeki düşmana dönüp vurur.
## 0 = koşarken hiç vurmaz (eski davranış).
@export_range(0.0, 2.5, 0.05) var return_strike_range_multiplier: float = 1.35
## Koşarken vuruş hedefi varken lidere dönüş hızı bu oranla çarpılır (1 = yavaşlamaz).
@export_range(0.1, 1.0, 0.05) var return_strike_move_multiplier: float = 0.6

@export_group("Performans (Yapay Zeka LOD)")
## Oyuncuya yakın birimlerin karar aralığı (saniye). Hareket her kare uygulanır, sadece karar seyrekleşir.
@export_range(0.0, 0.5, 0.01) var ai_tick_interval_near: float = 0.05
## Orta mesafedeki birimlerin karar aralığı.
@export_range(0.0, 0.5, 0.01) var ai_tick_interval_mid: float = 0.1
## Uzaktaki birimlerin karar aralığı.
@export_range(0.0, 1.0, 0.01) var ai_tick_interval_far: float = 0.18
@export var ai_lod_mid_distance: float = 16.0
@export var ai_lod_far_distance: float = 28.0

@export_group("Yol Bulma (Engelden Kaçınma)")
## Takipçiler hedefe düz çizgi kapalıysa ızgara A* yoluyla engellerin etrafından dolaşır.
@export var use_grid_navigation: bool = true
## Bu mesafeden yakın hedeflere yol bulma yapılmadan doğrudan gidilir.
@export var nav_direct_distance: float = 1.1
## Yol yeniden hesaplama aralığı (saniye).
@export var nav_repath_interval: float = 0.45
## Ara noktaya bu kadar yaklaşınca sonrakine geçilir.
@export var nav_waypoint_reach_distance: float = 0.45
## İstenen hızın bu oranından az ilerleyen birim 'takıldı' sayılır.
@export_range(0.05, 0.9, 0.05) var stuck_progress_ratio: float = 0.3
## Takılma algılandıktan sonra düz çizgi kontrolü yok sayılıp yol izlenen süre.
@export var stuck_force_path_duration: float = 1.6

@export_group("Rakip Lider ve Ordu Avantajları (Fallback)")
@export var rival_leader_hp_multiplier: float = 1.35
@export var rival_leader_damage_multiplier: float = 1.28
@export var rival_leader_speed_multiplier: float = 1.05
@export var rival_leader_block_bonus: float = 0.10
@export var rival_follower_hp_multiplier: float = 1.08
@export var rival_follower_damage_multiplier: float = 1.08
@export var rival_follower_speed_multiplier: float = 1.02

@export_group("Görsel Geri Bildirim")
@export var show_facing_indicator: bool = true
@export var knockback_decay: float = 15.0
## Oyuncuya katılımda ayak altı halkasının rengi (rakiplerde takım rengi kullanılır).
@export var recruit_player_ring_color: Color = Color("#00E5FF")
## Katılım halkasının süresi (sn) ve ulaştığı son ölçek.
@export_range(0.15, 1.2, 0.01, "suffix:sn") var recruit_ring_duration: float = 0.45
@export_range(1.0, 5.0, 0.05) var recruit_ring_end_scale: float = 2.6

@export_group("Duvar Çarpması (Wall Slam)")
## Sert knockback ile savrulan birim duvara / ada kenarına çarparsa tok ses + toz + ezilme + geri sekme.
@export var wall_slam_enabled: bool = true
## Açıkken yalnızca oyuncunun savurduğu birimlerde tetiklenir (uzak bot savaşları sessiz kalır).
@export var wall_slam_player_only: bool = true
## Bu şiddetin altındaki itmeler slam'e hazırlanmaz.
@export_range(1.0, 12.0, 0.1) var wall_slam_min_impulse: float = 3.0
## Beklenen yer değiştirmenin bu oranından azı gerçekleşirse "duvara çarptı" sayılır.
@export_range(0.05, 0.9, 0.05) var wall_slam_block_ratio: float = 0.35
## Çarpma sonrası geri sekme (kalan knockback hızının oranı).
@export_range(0.0, 1.0, 0.05) var wall_slam_rebound: float = 0.35
## Ek sekme hasarı (0 = kapalı; denge bozulmasın diye varsayılan kapalı).
@export_range(0.0, 3.0, 0.05) var wall_slam_damage: float = 0.0
## Çarpma sesinin pitch'i (kurbanın isabet sesi pes çalınarak tok "güm" elde edilir).
@export_range(0.4, 1.0, 0.01) var wall_slam_pitch: float = 0.6
@export_range(-12.0, 12.0, 0.5) var wall_slam_volume_db: float = 1.0

@export_group("Outline")
@export var uniform_outline_color: Color = Color(0.0, 0.0, 0.0, 1.0):
	set(value):
		uniform_outline_color = value
		if is_node_ready():
			_apply_unit_outline(SquadManager.get_faction_color(faction_id))
@export_range(0.0, 10.0, 0.1) var outline_width: float = 1.0:
	set(value):
		outline_width = value
		if is_node_ready():
			_apply_unit_outline(SquadManager.get_faction_color(faction_id))

## Oda modifikatörü (Sürü / Elit) tarafından spawn anında atanır; oyuncu safına geçince sıfırlanır.
var difficulty_hp_multiplier: float = 1.0
var difficulty_damage_multiplier: float = 1.0
## Kill feed / ordu listesinde görünen isim (boşsa _ready'de rastgele atanır).
var unit_display_name: String = ""
## Son ölümde birim bir fraksiyon lideri miydi (kill feed kuru kafa ikonu için).
var died_as_leader: bool = false
## Oyuncu safındaki askerin kendi seçtiği kartlar (Q ile kontrol edilince Player'a geçer).
var build: UnitBuild = null

@onready var sprite: Sprite3D = $Sprite3D
@onready var body_visual: BodyVisualComponent = $BodyVisualComponent
@onready var bounce_animator: BounceAnimatorComponent = $BounceAnimatorComponent
@onready var step_dust: StepDustComponent = $StepDustComponent
@onready var health_component: HealthComponent = $HealthComponent
@onready var melee_combat_component: MeleeCombatComponent = $MeleeCombatComponent
@onready var faction_ring: FactionRing = $FactionRing
@onready var facing_indicator: FacingIndicator = $FacingIndicator
@onready var health_bar_3d: HealthBar3D = $Sprite3D/HealthBar3D

var current_state: AIState = AIState.IDLE
var facing_dir: Vector3 = Vector3.RIGHT

var _gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
var _home_position: Vector3 = Vector3.ZERO
var _wander_target: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0
var _current_target: Node3D = null
var _provoked_target: Node3D = null
## FORCE_RETURN sırasında koşarken vurulacak yakın düşman.
var _return_strike_target: Node3D = null
var _provoked_timer: float = 0.0
var _knockback_velocity: Vector3 = Vector3.ZERO
var _slam_armed: bool = false
var _dodge_phase: int = 0
var _dodge_phase_timer: float = 0.0
var _dodge_start_pos: Vector3 = Vector3.ZERO
var _dodge_back_pos: Vector3 = Vector3.ZERO
var _dodge_out_duration: float = 0.08
var _dodge_hold_duration: float = 0.14
var _dodge_return_duration: float = 0.08
var _dodge_post_invuln: float = 0.42
var _is_dying: bool = false
var _orbit_sign: float = 1.0
var _orbit_radius: float = 3.3
var _bot_brain: BotBrainComponent = null
var _target_scan_timer: float = 0.0
var _cached_scan_enemy: Node3D = null
const TARGET_SCAN_INTERVAL_SEC: float = 0.10
const TARGET_RESCAN_WITH_TARGET_SEC: float = 0.3

const NAV_LOS_INTERVAL_SEC: float = 0.2
const NAV_SMOOTH_INTERVAL_SEC: float = 0.1
const STUCK_SAMPLE_INTERVAL_SEC: float = 0.35
const ORBIT_FLIP_COOLDOWN_SEC: float = 0.6

var _nav_path: PackedVector3Array = PackedVector3Array()
var _nav_path_index: int = 0
var _nav_path_goal: Vector3 = Vector3.ZERO
var _nav_repath_timer: float = 0.0
var _nav_los_goal: Vector3 = Vector3.ZERO
var _nav_los_timer: float = 0.0
var _nav_direct_clear: bool = true
var _nav_smooth_timer: float = 0.0
var _nav_force_path_timer: float = 0.0
var _stuck_sample_pos: Vector3 = Vector3.ZERO
var _stuck_sample_timer: float = 0.0
var _stuck_expected_dist: float = 0.0
var _orbit_flip_cooldown: float = 0.0

const SLOT_INDEX_REFRESH_SEC: float = 0.5
const SLOT_CLIP_REFRESH_SEC: float = 0.15
var _slot_refresh_timer: float = 0.0
var _slot_cached_index: int = -1
var _slot_cached_count: int = -1
var _slot_clip_timer: float = 0.0
var _slot_clip_ratio: float = 1.0
var _facing_applied: bool = false
var _body_radius: float = 0.34
var _ai_tick_timer: float = 0.0
var _ai_accum_delta: float = 0.0
var _cached_desired_xz: Vector3 = Vector3.ZERO
var _cached_separation_xz: Vector3 = Vector3.ZERO

# Large "Buldozer" fırlatma durumu: havada uçar, çarptığı düşmanları devirir / patlatır.
const LAUNCH_MAX_TIME_SEC: float = 2.5
const LAUNCH_COLLIDE_RADIUS: float = 0.8
const LAUNCH_AIR_DRAG: float = 3.0
const LAUNCH_FALL_KILL_DEPTH: float = 10.0
var _launch_active: bool = false
var _launch_velocity: Vector3 = Vector3.ZERO
var _launch_time: float = 0.0
var _launch_attacker: Node3D = null
var _launch_faction_id: int = 0
var _launch_cfg: Dictionary = {}
var _launch_depth: int = 0
var _launch_hit_ids: Dictionary = {}
var _launch_start_y: float = 0.0
var _launch_prev_combat_enabled: bool = true
var _force_explode_death: bool = false
var _explode_dir: Vector3 = Vector3.ZERO


func get_display_name() -> String:
	if unit_display_name.is_empty():
		unit_display_name = UnitNameGenerator.random_name()
	return unit_display_name


func _ready() -> void:
	# Birimler sadece düz zemin + duvar/prop ile çarpışır; 6 yerine 3 kayma iterasyonu yeterli ve ucuz.
	max_slides = 3
	if unit_display_name.is_empty():
		unit_display_name = UnitNameGenerator.random_name()
	var body_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if body_shape != null and body_shape.shape is CapsuleShape3D:
		_body_radius = (body_shape.shape as CapsuleShape3D).radius
	if class_profile == null:
		class_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.MEDIUM)

	class_level = clampi(class_level, 1, class_profile.get_max_level())
	if stats == null:
		stats = class_profile.create_unit_stats(class_level)
	else:
		stats = stats.duplicate_for_runtime()

	if body_index < 0:
		body_index = class_profile.pick_random_body_index(body_visual.body_count)

	_home_position = global_position
	_state_timer = randf_range(0.4, wander_pause_max)
	_target_scan_timer = randf_range(0.0, TARGET_SCAN_INTERVAL_SEC)
	_ai_tick_timer = randf_range(0.0, ai_tick_interval_near)
	_orbit_sign = 1.0 if randf() < 0.5 else -1.0
	_orbit_radius = randf_range(orbit_standoff_min, orbit_standoff_max)

	var random_angle: float = randf_range(0.0, TAU)
	facing_dir = Vector3(cos(random_angle), 0.0, sin(random_angle)).normalized()

	body_visual.set_body_index(body_index)
	body_visual.apply_class_animations(class_profile, class_level)
	facing_indicator.show_indicator = show_facing_indicator

	health_component.initialize(stats.get_effective_max_hp(), faction_id)
	health_component.damaged.connect(_on_damaged)
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	melee_combat_component.setup(self, health_component, stats, body_visual, faction_id)
	melee_combat_component.apply_class_profile(class_profile, class_level)
	if is_instance_valid(bounce_animator):
		bounce_animator.apply_class_profile(class_profile)
	if is_instance_valid(step_dust):
		step_dust.apply_class_profile(class_profile)
	if is_instance_valid(bounce_animator) and is_instance_valid(step_dust):
		if not bounce_animator.step_landed.is_connected(step_dust.trigger_dust):
			bounce_animator.step_landed.connect(step_dust.trigger_dust)
	if is_instance_valid(bounce_animator) and not bounce_animator.step_landed.is_connected(_on_step_landed_sfx):
		bounce_animator.step_landed.connect(_on_step_landed_sfx)
	set_facing_dir(facing_dir)

	if is_faction_leader and faction_id > SquadManager.PLAYER_FACTION_ID:
		var chosen_color: Color = (
			leader_color_override
			if leader_color_override.a > 0.01
			else SquadManager.get_faction_color(faction_id)
		)
		SquadManager.register_leader(faction_id, self, chosen_color)
		_ensure_bot_brain()
		_apply_rival_leader_bonuses(true, true)
		faction_ring.set_leader_style(true)
		current_state = AIState.BOT_LEADER
	else:
		is_faction_leader = false
		_apply_rival_leader_bonuses(false, false)
		SquadManager.register_unit(faction_id, self)
		faction_ring.set_leader_style(false)
		current_state = AIState.IDLE if faction_id == SquadManager.NEUTRAL_FACTION_ID else AIState.FOLLOW

	_apply_faction_visuals(SquadManager.get_faction_color(faction_id))
	health_bar_3d.update_health(health_component.current_hp, health_component.max_hp)


func _exit_tree() -> void:
	if is_instance_valid(SquadManager):
		if is_faction_leader:
			SquadManager.unregister_leader(faction_id, self)
		else:
			SquadManager.unregister_unit(faction_id, self)


func get_faction_id() -> int:
	return faction_id


func get_class_type() -> UnitClassProfile.UnitClassType:
	if class_profile != null:
		return class_profile.class_type
	return UnitClassProfile.UnitClassType.MEDIUM


func get_class_profile() -> UnitClassProfile:
	return class_profile


func get_class_level() -> int:
	return class_level


func get_build() -> UnitBuild:
	if build == null:
		build = UnitBuild.new()
	return build


func get_flee_hp_ratio() -> float:
	if class_profile != null:
		return class_profile.flee_hp_ratio
	return 0.15


func get_power_weight() -> float:
	if class_profile != null:
		return class_profile.power_weight * (1.0 + 0.12 * float(class_level - 1))
	return 1.0


func get_body_index() -> int:
	if is_instance_valid(body_visual):
		return body_visual.get_body_index()
	return body_index


func set_body_index(index: int) -> void:
	body_index = index
	if is_instance_valid(body_visual):
		body_visual.set_body_index(index)
		body_index = body_visual.get_body_index()


func get_max_body_index() -> int:
	var visual: BodyVisualComponent = body_visual if is_instance_valid(body_visual) else (get_node_or_null("BodyVisualComponent") as BodyVisualComponent)
	if visual != null:
		return visual.get_max_body_index()
	return 14


func get_bot_rally_target() -> Node3D:
	if is_faction_leader and is_instance_valid(_bot_brain):
		return _bot_brain.get_rally_target()
	return null


func set_facing_dir(dir_xz: Vector3) -> void:
	var flat: Vector3 = Vector3(dir_xz.x, 0.0, dir_xz.z)
	if flat.length_squared() < 0.0001:
		return
	var new_dir: Vector3 = flat.normalized()
	# Yön pratikte değişmediyse görsel bileşenleri her kare güncelleme.
	if _facing_applied and new_dir.dot(facing_dir) > 0.9995:
		return
	_facing_applied = true
	facing_dir = new_dir
	if is_instance_valid(body_visual):
		body_visual.set_facing_dir(facing_dir)
	if is_instance_valid(melee_combat_component):
		melee_combat_component.set_facing_dir(facing_dir)
	if is_instance_valid(facing_indicator):
		facing_indicator.set_facing_direction(facing_dir)


func apply_knockback_impulse(impulse: Vector3) -> void:
	_knockback_velocity = Vector3(impulse.x, 0.0, impulse.z)
	_slam_armed = wall_slam_enabled and _knockback_velocity.length() >= wall_slam_min_impulse


## Ultra Instinct bumerang sıyrılma: 3 birim geriye fırla -> kısa bekle -> eski konuma dön (dönüşte hasar almaz).
func perform_dodge_boomerang(
	back_world_pos: Vector3,
	out_duration: float = 0.08,
	hold_duration: float = 0.14,
	return_duration: float = 0.08,
	post_return_invuln: float = 0.42
) -> void:
	_dodge_start_pos = global_position
	_dodge_back_pos = Vector3(back_world_pos.x, global_position.y, back_world_pos.z)
	_dodge_out_duration = maxf(0.03, out_duration)
	_dodge_hold_duration = maxf(0.02, hold_duration)
	_dodge_return_duration = maxf(0.03, return_duration)
	_dodge_post_invuln = maxf(0.15, post_return_invuln)
	_dodge_phase = 1
	_dodge_phase_timer = _dodge_out_duration
	_knockback_velocity = Vector3.ZERO
	if is_instance_valid(health_component):
		health_component.set_invulnerable(_dodge_out_duration + _dodge_hold_duration + _dodge_return_duration + _dodge_post_invuln)


func _tick_dodge_boomerang(delta: float) -> bool:
	if _dodge_phase == 0:
		return false
	_dodge_phase_timer -= delta
	const MAX_DODGE_SPEED: float = 22.0
	match _dodge_phase:
		1:
			var to_back: Vector3 = _dodge_back_pos - global_position
			to_back.y = 0.0
			var rem: float = maxf(delta, _dodge_phase_timer + delta)
			var dash_vel: Vector3 = (to_back / rem).limit_length(MAX_DODGE_SPEED)
			velocity.x = dash_vel.x
			velocity.z = dash_vel.z
			if _dodge_phase_timer <= 0.0 or to_back.length_squared() <= 0.04:
				velocity.x = 0.0
				velocity.z = 0.0
				_dodge_phase = 2
				_dodge_phase_timer = _dodge_hold_duration
		2:
			velocity.x = 0.0
			velocity.z = 0.0
			if _dodge_phase_timer <= 0.0:
				_dodge_phase = 3
				_dodge_phase_timer = _dodge_return_duration
				var scene_root: Node = get_tree().current_scene if get_tree() != null else null
				if scene_root != null and is_instance_valid(body_visual):
					CombatEffects.spawn_ultra_instinct_dodge(scene_root, global_position, _dodge_start_pos, body_visual.get_sprite())
					body_visual.play_dodge_feedback()
		3:
			var to_origin: Vector3 = _dodge_start_pos - global_position
			to_origin.y = 0.0
			var rem_ret: float = maxf(delta, _dodge_phase_timer + delta)
			var ret_vel: Vector3 = (to_origin / rem_ret).limit_length(MAX_DODGE_SPEED)
			velocity.x = ret_vel.x
			velocity.z = ret_vel.z
			if _dodge_phase_timer <= 0.0 or to_origin.length_squared() <= 0.04:
				velocity.x = 0.0
				velocity.z = 0.0
				_dodge_phase = 0
				if is_instance_valid(health_component):
					health_component.set_invulnerable(_dodge_post_invuln)
	return true


## Oyuncu ordusu mutasyonları (can/hasar) değiştiğinde mevcut askerlere yeniden uygular.
## Düşmanlar (tarafsız + rakip) için el ilerledikçe hedef seviyeye yükselme de burada yapılır.
func refresh_army_mutation_bonuses() -> void:
	if _is_dying:
		return
	if _try_enemy_level_up():
		return
	_apply_rival_leader_bonuses(is_faction_leader, false)


## Askerin kendi kartı seçildiğinde statlarını yeniler; max can arttıysa artan kısım doldurulur.
func refresh_build_stats(fill_gained_max_hp: bool = false) -> void:
	if _is_dying or not is_instance_valid(health_component):
		return
	var prev_max: float = health_component.max_hp
	_apply_rival_leader_bonuses(is_faction_leader, false)
	var gained: float = health_component.max_hp - prev_max
	if fill_gained_max_hp and gained > 0.0 and not health_component.is_dead:
		health_component.current_hp = minf(health_component.max_hp, health_component.current_hp + gained)
		health_component.health_changed.emit(health_component.current_hp, health_component.max_hp)
	if is_instance_valid(melee_combat_component) and melee_combat_component.has_method("sync_detection_radius"):
		melee_combat_component.sync_detection_radius()


## Sınıf değiştirir (Small Lv.5 -> Medium / Large / King). Can oranı korunur.
func apply_class_change(profile: UnitClassProfile, new_level: int = 1) -> void:
	if _is_dying or profile == null or stats == null:
		return
	var prev_ratio: float = health_component.get_health_ratio() if is_instance_valid(health_component) else 1.0
	class_profile = profile
	class_level = clampi(new_level, 1, profile.get_max_level())
	var fresh: UnitStats = profile.create_unit_stats(class_level)
	stats.max_hp = fresh.max_hp
	stats.damage = fresh.damage
	stats.attack_cooldown = fresh.attack_cooldown
	stats.attack_range = fresh.attack_range
	stats.detection_range = fresh.detection_range
	stats.move_speed = fresh.move_speed
	if is_instance_valid(body_visual):
		if not profile.frame_indices.is_empty():
			body_visual.set_body_index(profile.pick_random_body_index(body_visual.body_count))
		body_visual.apply_class_animations(profile, class_level)
	if is_instance_valid(melee_combat_component):
		melee_combat_component.apply_class_profile(profile, class_level)
	if is_instance_valid(bounce_animator):
		bounce_animator.apply_class_profile(profile)
	if is_instance_valid(step_dust):
		step_dust.apply_class_profile(profile)
	if is_instance_valid(faction_ring):
		faction_ring.set_class_type(profile.class_type)
	_apply_rival_leader_bonuses(is_faction_leader, false)
	if is_instance_valid(melee_combat_component) and melee_combat_component.has_method("sync_detection_radius"):
		melee_combat_component.sync_detection_radius()
	if is_instance_valid(health_component) and not health_component.is_dead:
		health_component.current_hp = clampf(prev_ratio * health_component.max_hp, 0.1, health_component.max_hp)
		health_component.health_changed.emit(health_component.current_hp, health_component.max_hp)
	if is_instance_valid(body_visual):
		body_visual.play_transfer_pop(Color(1.0, 0.86, 0.3, 1.0))
	if is_instance_valid(faction_ring):
		faction_ring.play_pulse()
	if is_instance_valid(step_dust):
		step_dust.trigger_dust(1.3)


func _try_enemy_level_up() -> bool:
	if faction_id == SquadManager.PLAYER_FACTION_ID or class_profile == null:
		return false
	if not is_instance_valid(ProgressionManager) or not ProgressionManager.has_method("get_enemy_target_level"):
		return false
	var target: int = int(ProgressionManager.call("get_enemy_target_level", faction_id, is_faction_leader))
	if target <= class_level:
		return false
	apply_level_up(target, true)
	return true


## Sınıf seviyesini yükseltir: istatistikler, animasyonlar ve can yeni seviyeye göre yenilenir.
## Seviye atlayan birim en az %50 cana kadar iyileşir.
func apply_level_up(new_level: int, play_fx: bool = true) -> void:
	if _is_dying or class_profile == null or stats == null:
		return
	var target: int = clampi(new_level, 1, class_profile.get_max_level())
	if target <= class_level:
		return
	class_level = target
	var fresh: UnitStats = class_profile.create_unit_stats(class_level)
	stats.max_hp = fresh.max_hp
	stats.damage = fresh.damage
	stats.attack_cooldown = fresh.attack_cooldown
	stats.move_speed = fresh.move_speed
	if is_instance_valid(body_visual):
		body_visual.apply_class_animations(class_profile, class_level)
	if is_instance_valid(melee_combat_component):
		melee_combat_component.apply_class_profile(class_profile, class_level)
	var prev_ratio: float = health_component.get_health_ratio() if is_instance_valid(health_component) else 1.0
	_apply_rival_leader_bonuses(is_faction_leader, false)
	if is_instance_valid(health_component) and not health_component.is_dead:
		health_component.current_hp = clampf(maxf(prev_ratio, 0.5) * health_component.max_hp, 0.1, health_component.max_hp)
		health_component.health_changed.emit(health_component.current_hp, health_component.max_hp)
	if play_fx:
		if is_instance_valid(body_visual):
			body_visual.play_transfer_pop(Color(1.0, 0.86, 0.3, 1.0))
		if is_instance_valid(faction_ring):
			faction_ring.play_pulse()
		if is_instance_valid(step_dust):
			step_dust.trigger_dust(1.2)


# --- Fırlatma (Large Buldozer) ----------------------------------------------

func is_launched() -> bool:
	return _launch_active


## Birimi havaya savurur. cfg: explode_speed, wall_splat_speed, chain_falloff, collision_damage, max_depth, up_speed.
func launch_from_impact(
	launch_velocity: Vector3,
	attacker: Node3D,
	attacker_faction_id: int,
	cfg: Dictionary = {},
	chain_depth: int = 0,
	source_body: Node3D = null
) -> void:
	if _is_dying or not is_instance_valid(health_component) or health_component.is_dead:
		return
	if not _launch_active:
		_launch_prev_combat_enabled = melee_combat_component.enabled
	_launch_active = true
	_launch_velocity = launch_velocity
	_launch_time = 0.0
	_launch_attacker = attacker
	_launch_faction_id = attacker_faction_id
	_launch_cfg = cfg
	_launch_depth = chain_depth
	_launch_start_y = global_position.y
	_launch_hit_ids.clear()
	if is_instance_valid(attacker):
		_launch_hit_ids[attacker.get_instance_id()] = true
	if is_instance_valid(source_body):
		_launch_hit_ids[source_body.get_instance_id()] = true
	_knockback_velocity = Vector3.ZERO
	_dodge_phase = 0
	_cached_desired_xz = Vector3.ZERO
	_cached_separation_xz = Vector3.ZERO
	melee_combat_component.enabled = false
	SquadManager.release_attack_slot(self)
	velocity = launch_velocity
	global_position.y += 0.05
	if is_instance_valid(body_visual):
		body_visual.play_hit_flash(0.22)


## Hızlı çarpışma / duvara yapışma: birimi kana bularak parçalar (safına katma şansı yoktur).
func explode_from_impact(attacker: Node3D, attacker_faction_id: int, dir: Vector3) -> void:
	if _is_dying or not is_instance_valid(health_component) or health_component.is_dead:
		return
	if not SquadManager.is_hostile(attacker_faction_id, faction_id):
		return
	_force_explode_death = true
	_explode_dir = dir
	var killer: Node3D = attacker if is_instance_valid(attacker) else null
	health_component.take_damage(health_component.current_hp + 9999.0, killer, attacker_faction_id)
	if not health_component.is_dead:
		_force_explode_death = false


func _tick_launch(delta: float) -> void:
	_launch_time += delta
	var horiz: Vector3 = Vector3(_launch_velocity.x, 0.0, _launch_velocity.z)
	horiz = horiz.move_toward(Vector3.ZERO, LAUNCH_AIR_DRAG * delta)
	_launch_velocity.y -= _gravity * delta
	velocity = Vector3(horiz.x, _launch_velocity.y, horiz.z)
	move_and_slide()
	if velocity.y < _launch_velocity.y and _launch_velocity.y > 0.0:
		_launch_velocity.y = velocity.y  # tavana çarptıysa yükselmeyi kes

	var speed: float = horiz.length()
	var wall_speed: float = float(_launch_cfg.get("wall_splat_speed", 9.0))
	for i: int in range(get_slide_collision_count()):
		var col: KinematicCollision3D = get_slide_collision(i)
		var n: Vector3 = col.get_normal()
		if absf(n.y) >= 0.55:
			continue
		var flat_n: Vector3 = Vector3(n.x, 0.0, n.z)
		if flat_n.length_squared() < 0.0001:
			continue
		flat_n = flat_n.normalized()
		if speed >= wall_speed:
			_launch_active = false
			explode_from_impact(_launch_attacker, _launch_faction_id, horiz.normalized() if speed > 0.01 else -flat_n)
			if _is_dying or health_component.is_dead:
				return
			_end_launch(false)
			return
		horiz = horiz.bounce(flat_n) * 0.45
		speed = horiz.length()
		break

	horiz = _launch_check_body_hits(horiz, speed)
	if _is_dying or health_component.is_dead:
		return
	horiz = _launch_check_prop_hits(horiz, horiz.length())
	_launch_velocity.x = horiz.x
	_launch_velocity.z = horiz.z

	if global_position.y < _launch_start_y - LAUNCH_FALL_KILL_DEPTH:
		_launch_active = false
		var killer: Node3D = _launch_attacker if is_instance_valid(_launch_attacker) else null
		health_component.take_damage(health_component.current_hp + 9999.0, killer, _launch_faction_id)
		return

	if _launch_time > 0.12 and is_on_floor() and _launch_velocity.y <= 0.0:
		_end_launch(true)
	elif _launch_time > LAUNCH_MAX_TIME_SEC:
		_end_launch(false)


func _launch_check_body_hits(horiz: Vector3, speed: float) -> Vector3:
	var explode_speed: float = float(_launch_cfg.get("explode_speed", 8.0))
	var falloff: float = float(_launch_cfg.get("chain_falloff", 0.7))
	var collision_damage: float = float(_launch_cfg.get("collision_damage", 1.0))
	var max_depth: int = int(_launch_cfg.get("max_depth", 3))
	var up_speed: float = float(_launch_cfg.get("up_speed", 5.5))
	var my_pos: Vector3 = global_position
	var radius_sq: float = LAUNCH_COLLIDE_RADIUS * LAUNCH_COLLIDE_RADIUS
	var attacker: Node3D = _launch_attacker if is_instance_valid(_launch_attacker) else null
	var result: Vector3 = horiz

	var hits: Array[Node3D] = []
	for idx: int in SquadManager.query_spatial(my_pos, LAUNCH_COLLIDE_RADIUS + 0.5):
		var cand: Node3D = SquadManager.spatial_nodes[idx]
		if cand == self or not is_instance_valid(cand) or cand.is_queued_for_deletion():
			continue
		var cid: int = cand.get_instance_id()
		if _launch_hit_ids.has(cid):
			continue
		var h: HealthComponent = SquadManager.spatial_healths[idx]
		if not is_instance_valid(h) or h.is_dead or not SquadManager.is_hostile(_launch_faction_id, h.faction_id):
			continue
		if SquadManager.is_non_combatant_pivot(cand):
			continue
		if cand.has_method("is_launched") and bool(cand.call("is_launched")):
			continue
		var offset: Vector3 = cand.global_position - my_pos
		if absf(offset.y) > 1.4:
			continue
		offset.y = 0.0
		if offset.length_squared() > radius_sq:
			continue
		_launch_hit_ids[cid] = true
		hits.append(cand)

	var scene_root: Node = get_tree().current_scene if get_tree() != null else null
	for cand: Node3D in hits:
		if not is_instance_valid(cand):
			continue
		var h: HealthComponent = SquadManager.get_unit_health(cand)
		if h == null or h.is_dead:
			continue
		var offset: Vector3 = cand.global_position - my_pos
		offset.y = 0.0
		var push_dir: Vector3 = result.normalized() if result.length_squared() > 0.0001 else Vector3.RIGHT
		if offset.length_squared() > 0.0001:
			push_dir = (push_dir * 0.7 + offset.normalized() * 0.3).normalized()
		var exploded: bool = false
		if speed >= explode_speed:
			if cand.has_method("explode_from_impact"):
				cand.call("explode_from_impact", attacker, _launch_faction_id, push_dir)
				exploded = true
			else:
				h.take_damage(collision_damage * 2.0, attacker, _launch_faction_id)
			result *= 0.82
		else:
			if scene_root != null:
				CombatEffects.spawn_hit_sparks(scene_root, cand.global_position, push_dir, SquadManager.get_faction_color(_launch_faction_id))
			h.take_damage(collision_damage, attacker, _launch_faction_id)
			if not h.is_dead and _launch_depth < max_depth and cand.has_method("launch_from_impact"):
				cand.call(
					"launch_from_impact",
					push_dir * speed * falloff + Vector3.UP * up_speed * 0.75,
					attacker,
					_launch_faction_id,
					_launch_cfg,
					_launch_depth + 1,
					self
				)
			result *= 0.55
		if attacker is Player:
			HitFeedbackController.trigger_player_hit(exploded, push_dir)
	return result


## Fırlatılan beden varil/çömlek/sandığa çarparsa: hızlıysa objeyi tek seferde kırar, yavaşsa bir darbe vurur.
func _launch_check_prop_hits(horiz: Vector3, speed: float) -> Vector3:
	if BreakableProp.active_props.is_empty() or speed < 0.5:
		return horiz
	var explode_speed: float = float(_launch_cfg.get("explode_speed", 8.0))
	var attacker: Node3D = _launch_attacker if is_instance_valid(_launch_attacker) else null
	var dir: Vector3 = horiz / speed
	var prop: BreakableProp = BreakableProp.find_target(global_position, dir, LAUNCH_COLLIDE_RADIUS * 0.6, false, -1.0, 1.4)
	if prop == null:
		return horiz
	var pid: int = prop.get_instance_id()
	if _launch_hit_ids.has(pid):
		return horiz
	_launch_hit_ids[pid] = true
	if speed >= explode_speed:
		prop.force_break(attacker, dir)
		return horiz * 0.85
	prop.receive_player_hit(attacker, dir, true)
	return horiz * 0.5


func _end_launch(landed: bool) -> void:
	var horiz: Vector3 = Vector3(_launch_velocity.x, 0.0, _launch_velocity.z)
	_launch_active = false
	_launch_velocity = Vector3.ZERO
	velocity.x = 0.0
	velocity.z = 0.0
	_knockback_velocity = horiz * 0.25
	if is_instance_valid(melee_combat_component) and not _is_dying:
		melee_combat_component.enabled = _launch_prev_combat_enabled
	if landed:
		if is_instance_valid(step_dust):
			step_dust.trigger_dust(1.6)
		var scene_root: Node = get_tree().current_scene if get_tree() != null else null
		if scene_root != null:
			CombatEffects.spawn_gib_thud_dust(scene_root, global_position)


func promote_to_faction_leader(p_faction_id: int, faction_color: Color) -> void:
	if _is_dying:
		return

	faction_id = p_faction_id
	is_faction_leader = true
	_ensure_bot_brain()
	_apply_rival_leader_bonuses(true, true)
	if is_instance_valid(health_component):
		health_component.set_invulnerable(0.35)
	faction_ring.set_leader_style(true)
	_apply_faction_visuals(faction_color)
	current_state = AIState.BOT_LEADER
	body_visual.play_transfer_pop(faction_color)
	faction_ring.play_pulse()
	# Lider olan asker, liderlerin hedef seviyesine (el + öldürme bonusu) yükselir.
	_try_enemy_level_up()


func apply_faction_conversion(new_faction_id: int, faction_color: Color) -> void:
	if _is_dying:
		return

	is_faction_leader = false
	_remove_bot_brain()
	faction_ring.set_leader_style(false)

	# Yeni safa geçen asker kart geçmişi olmadan başlar.
	build = null
	faction_id = new_faction_id
	if new_faction_id == SquadManager.PLAYER_FACTION_ID:
		# Oyuncuya katılan asker oda zorluğu çarpanlarını bırakır, ordu mutasyonlarını alır.
		difficulty_hp_multiplier = 1.0
		difficulty_damage_multiplier = 1.0
	_apply_rival_leader_bonuses(false, false)
	health_component.set_faction_id(new_faction_id)
	health_component.max_hp = stats.get_effective_max_hp()
	var revived_hp: float = maxf(1.0, ceilf(health_component.max_hp * 0.5))
	health_component.reset_health(revived_hp)
	health_component.set_invulnerable(0.30)
	melee_combat_component.set_faction_id(new_faction_id)
	melee_combat_component.enabled = true
	body_visual.set_pose(BodyVisualComponent.Pose.IDLE)

	_current_target = null
	_provoked_target = null
	_provoked_timer = 0.0
	_return_strike_target = null
	_knockback_velocity = Vector3.ZERO
	SquadManager.release_attack_slot(self)
	current_state = AIState.FOLLOW if faction_id > SquadManager.NEUTRAL_FACTION_ID else AIState.IDLE

	_apply_faction_visuals(faction_color)
	health_bar_3d.update_health(health_component.current_hp, health_component.max_hp)
	if new_faction_id > SquadManager.NEUTRAL_FACTION_ID:
		_play_recruit_vfx(faction_color)
	else:
		body_visual.play_conversion_pop(faction_color)
	faction_ring.play_pulse()


## Katılım anı geri bildirimi: parlama + squash & stretch + takım renginde ayak altı halkası.
func _play_recruit_vfx(faction_color: Color) -> void:
	body_visual.play_recruit_feedback(faction_color)
	var ring_color: Color = recruit_player_ring_color \
		if faction_id == SquadManager.PLAYER_FACTION_ID else faction_color
	var scene_root: Node = get_tree().current_scene if get_tree() != null else null
	if scene_root != null:
		CombatEffects.spawn_recruit_ripple(
			scene_root,
			faction_ring.global_position,
			ring_color,
			recruit_ring_duration,
			recruit_ring_end_scale
		)


func play_spawn_entrance(invuln_duration: float = 0.4) -> void:
	if is_instance_valid(health_component) and invuln_duration > 0.0:
		health_component.set_invulnerable(invuln_duration)
	var accent: Color = SquadManager.get_faction_color(faction_id)
	if is_instance_valid(body_visual):
		body_visual.play_spawn_pop(accent)
	if is_instance_valid(faction_ring):
		faction_ring.play_pulse()
	if is_instance_valid(step_dust):
		step_dust.trigger_dust(1.1)


func deactivate_for_transfer() -> void:
	_is_dying = true
	is_faction_leader = false
	_remove_bot_brain()
	melee_combat_component.enabled = false
	if is_instance_valid(bounce_animator):
		bounce_animator.set_enabled(false)
	health_component.is_dead = true
	set_physics_process(false)
	if is_instance_valid(SquadManager):
		SquadManager.unregister_unit(faction_id, self)
	queue_free()


func _physics_process(delta: float) -> void:
	if _is_dying:
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta

	# Maç başlangıcı kamera turunda (INTRO) veya GAME_OVER durumunda yapay zeka donar.
	if not SquadManager.is_gameplay_active():
		velocity.x = move_toward(velocity.x, 0.0, move_acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, move_acceleration * delta)
		move_and_slide()
		return

	if _launch_active:
		_tick_launch(delta)
		return

	if _provoked_timer > 0.0:
		_provoked_timer = maxf(0.0, _provoked_timer - delta)
		if _provoked_timer <= 0.0:
			_provoked_target = null

	_knockback_velocity = _knockback_velocity.move_toward(Vector3.ZERO, knockback_decay * delta)

	if _tick_dodge_boomerang(delta):
		move_and_slide()
		return

	# Zaman dilimli yapay zeka: karar (hedef seçimi, yol, ayrışma) her kare değil, birime özgü
	# kaydırılmış aralıklarla hesaplanır; hareket ise önbellekteki hızla her kare yumuşakça uygulanır.
	_ai_accum_delta += delta
	_ai_tick_timer -= delta
	if melee_combat_component.is_in_hitstop():
		_cached_desired_xz = Vector3.ZERO
		_cached_separation_xz = Vector3.ZERO
		_ai_tick_timer = 0.0
		_ai_accum_delta = 0.0
	elif _ai_tick_timer <= 0.0:
		var ai_delta: float = _ai_accum_delta
		_ai_accum_delta = 0.0
		_ai_tick_timer = _compute_ai_tick_interval()
		_target_scan_timer = maxf(0.0, _target_scan_timer - ai_delta)
		_tick_nav_timers(ai_delta)
		_cached_desired_xz = _compute_ai_velocity(ai_delta)
		_cached_separation_xz = _compute_separation_force()
		_update_ai_facing(_cached_desired_xz)

	var desired_move_xz: Vector3 = _cached_desired_xz
	var target_xz: Vector3 = desired_move_xz + _cached_separation_xz + _knockback_velocity
	var step: float = move_acceleration * delta
	velocity.x = move_toward(velocity.x, target_xz.x, step)
	velocity.z = move_toward(velocity.z, target_xz.z, step)

	var pre_move_pos: Vector3 = global_position
	var expected_step: float = Vector2(velocity.x, velocity.z).length() * delta

	# Yerde hareketsiz duran birim (ör. saldırı pozunda) için pahalı move_and_slide çağrısını atla.
	if is_on_floor() and absf(velocity.x) < 0.001 and absf(velocity.z) < 0.001 and absf(velocity.y) < 0.001:
		velocity = Vector3.ZERO
	elif not _try_open_area_move(delta):
		move_and_slide()
	if _slam_armed:
		_check_wall_slam(pre_move_pos, expected_step)
	_update_stuck_detection(delta, desired_move_xz)


## Savrulan birim beklenenden çok daha az yol aldıysa (duvar / ada kenarı engeli) tek seferlik slam tetikler.
func _check_wall_slam(pre_move_pos: Vector3, expected_step: float) -> void:
	if _knockback_velocity.length() < wall_slam_min_impulse * 0.5:
		_slam_armed = false
		return
	if expected_step < 0.004:
		return
	var moved: float = Vector2(global_position.x - pre_move_pos.x, global_position.z - pre_move_pos.z).length()
	if moved >= expected_step * wall_slam_block_ratio:
		return
	_slam_armed = false

	var last_attacker: Node3D = health_component.last_attacker if is_instance_valid(health_component) else null
	if wall_slam_player_only and not (is_instance_valid(last_attacker) and last_attacker is Player):
		return

	var slam_dir: Vector3 = _knockback_velocity.normalized()
	_knockback_velocity = -_knockback_velocity * wall_slam_rebound
	velocity.x = _knockback_velocity.x
	velocity.z = _knockback_velocity.z

	if BodyVisualComponent.is_point_on_screen(self, global_position):
		if is_instance_valid(step_dust):
			step_dust.trigger_dust(1.6)
		if is_instance_valid(body_visual):
			# Duvara yapışıp geri yaylanma: darbe yönünün tersine ezilme.
			body_visual.play_impact_reaction(-slam_dir, 0.85, true)
		_play_wall_slam_sfx()

	if wall_slam_damage > 0.0 and is_instance_valid(health_component) and is_instance_valid(last_attacker):
		var atk_faction: int = int(last_attacker.call("get_faction_id")) if last_attacker.has_method("get_faction_id") else 0
		health_component.take_damage(wall_slam_damage, last_attacker, atk_faction)


func _play_wall_slam_sfx() -> void:
	if not is_instance_valid(AudioManager) or not is_instance_valid(melee_combat_component):
		return
	var pool: Array[AudioStream] = melee_combat_component.get_impact_sound_pool()
	if pool.is_empty():
		return
	var stream: AudioStream = pool[randi() % pool.size()]
	if stream == null:
		return
	AudioManager.play_3d_stream(
		stream,
		global_position,
		wall_slam_volume_db,
		wall_slam_pitch * randf_range(0.95, 1.05),
		24.0,
		6.0,
		maxf(3.0, wall_slam_volume_db + 3.0)
	)


## Izgara tabanlı hareket: birimler birbirleriyle çarpışmaz; tek engel GridMap kareleri (boşluk duvarı,
## yükseltilmiş blok) ve prop'lar. Kareler ızgarada matematikle çözülür, sadece prop yakınında fizik kullanılır.
func _try_open_area_move(delta: float) -> bool:
	if absf(velocity.y) > 0.001 or not is_on_floor():
		return false
	var nav: GridNavigator = SquadManager.get_built_navigator()
	if nav == null:
		return false
	var result: Vector3 = nav.move_circle(global_position, Vector3(velocity.x * delta, 0.0, velocity.z * delta), _body_radius)
	if not is_finite(result.x):
		return false
	global_position = result
	return true


## Oyuncuya yakın birimler sık, uzaktakiler seyrek karar verir (harita büyüdükçe maliyet sabit kalsın).
func _compute_ai_tick_interval() -> float:
	var interval: float = ai_tick_interval_near
	var player_leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if is_instance_valid(player_leader):
		var dist_sq: float = _horizontal_delta(global_position, player_leader.global_position).length_squared()
		if dist_sq > ai_lod_far_distance * ai_lod_far_distance:
			interval = ai_tick_interval_far
		elif dist_sq > ai_lod_mid_distance * ai_lod_mid_distance:
			interval = ai_tick_interval_mid
	# Aynı karede toplanmasınlar diye küçük rastgele kaydırma.
	return interval * randf_range(0.85, 1.15)


func _compute_ai_velocity(delta: float) -> Vector3:
	if is_faction_leader and is_instance_valid(_bot_brain):
		current_state = AIState.BOT_LEADER
		melee_combat_component.enabled = true
		var leader_vel: Vector3 = _bot_brain.compute_leader_velocity(delta)
		_current_target = _bot_brain.get_combat_target()
		return leader_vel

	if faction_id == SquadManager.NEUTRAL_FACTION_ID:
		return _compute_neutral_ai(delta)

	return _compute_follower_ai()


func _compute_neutral_ai(delta: float) -> Vector3:
	var move_speed: float = stats.get_effective_move_speed()
	var attack_range: float = stats.get_effective_attack_range()

	var enemy: Node3D = null
	if _provoked_target != null:
		if is_instance_valid(_provoked_target) and _is_valid_hostile_target(_provoked_target):
			enemy = _provoked_target
		else:
			_provoked_target = null
			_provoked_timer = 0.0

	if enemy == null:
		# Tarafsız birimler sadece yakın çevrelerindeki hedeflere bulaşır (karelere bölünmüş tarama).
		if _target_scan_timer <= 0.0 or (_cached_scan_enemy != null and not _is_valid_hostile_target(_cached_scan_enemy)):
			_cached_scan_enemy = melee_combat_component.find_nearest_enemy(stats.get_effective_detection_range() * 0.62)
			_target_scan_timer = TARGET_RESCAN_WITH_TARGET_SEC if _cached_scan_enemy != null else TARGET_SCAN_INTERVAL_SEC
		enemy = _cached_scan_enemy

	if enemy != null:
		_current_target = enemy
		var engage_vel: Vector3 = _compute_target_engagement(enemy, move_speed, attack_range, null)
		return engage_vel

	SquadManager.release_attack_slot(self)
	_current_target = null
	_state_timer -= delta

	if current_state == AIState.WANDER:
		var to_wander: Vector3 = _horizontal_delta(global_position, _wander_target)
		if to_wander.length() <= 0.45 or _state_timer <= 0.0:
			current_state = AIState.IDLE
			_state_timer = randf_range(wander_pause_min, wander_pause_max)
			return Vector3.ZERO
		return to_wander.normalized() * (move_speed * 0.42)

	current_state = AIState.IDLE
	if _state_timer <= 0.0:
		var angle: float = randf_range(0.0, TAU)
		var dist_offset: float = randf_range(0.8, wander_radius)
		_wander_target = _home_position + Vector3(cos(angle) * dist_offset, 0.0, sin(angle) * dist_offset)
		current_state = AIState.WANDER
		_state_timer = randf_range(1.6, 3.0)

	return Vector3.ZERO


func _compute_follower_ai() -> Vector3:
	var move_speed: float = stats.get_effective_move_speed()
	var attack_range: float = stats.get_effective_attack_range()
	var leader: Node3D = SquadManager.get_faction_leader(faction_id)

	var to_leader: Vector3 = Vector3.ZERO
	var dist_to_leader: float = 0.0
	var has_leader: bool = is_instance_valid(leader)

	# Oyuncunun mouse ile verdiği odak hedefi (focused_target) varsa öncelikli saldırı hedefidir.
	var focus: Node3D = SquadManager.get_focused_target(faction_id)
	if focus != null and not _is_valid_hostile_target(focus):
		focus = null
	var leash_bonus: float = SquadManager.get_focus_leash_bonus(faction_id) if focus != null else 0.0
	var effective_hard_leash: float = hard_leash_distance + leash_bonus

	if has_leader:
		to_leader = _horizontal_delta(global_position, leader.global_position)
		dist_to_leader = to_leader.length()

		# İki eşikli (histerezisli) zorunlu dönüş (FORCE_RETURN):
		# Liderden hard_leash_distance (+ odak esnekliği) aşıldığı AN dövüşü derhal kes ve formasyona dön.
		if dist_to_leader > effective_hard_leash:
			current_state = AIState.FORCE_RETURN
			_current_target = null
			melee_combat_component.current_target = null
			melee_combat_component.enabled = false
			SquadManager.release_attack_slot(self)

		if current_state == AIState.FORCE_RETURN:
			if dist_to_leader <= reengage_distance:
				current_state = AIState.FOLLOW
				melee_combat_component.enabled = true
			else:
				_current_target = null
				melee_combat_component.current_target = null
				SquadManager.release_attack_slot(self)
				var return_slot: Vector3 = _compute_formation_slot_position(leader)
				var to_return: Vector3 = _horizontal_delta(global_position, return_slot)
				if to_return.length_squared() < 0.04:
					return_slot = leader.global_position
				var return_speed: float = move_speed * catchup_speed_multiplier
				# Lidere koşarken bile peşindeki / yanındaki düşmana dönüp vurur (kolay hedef olmasın).
				_return_strike_target = _find_return_strike_target(attack_range)
				melee_combat_component.enabled = _return_strike_target != null
				if _return_strike_target != null:
					melee_combat_component.current_target = _return_strike_target
					return_speed *= return_strike_move_multiplier
				return _navigate_velocity(return_slot, return_speed)

	_return_strike_target = null

	if not melee_combat_component.enabled:
		melee_combat_component.enabled = true

	var enemy: Node3D = null
	if focus != null:
		if not has_leader or _is_target_within_leader_range(focus, leader, leash_bonus):
			enemy = focus
	if enemy == null:
		# Yapışkan hedef: geçerli hedefi olan birim seyrek, hedefsiz birim sık tarar.
		# Hedef geçersizleşir / liderin menzilinden çıkarsa anında yeniden taranır.
		if (
			_target_scan_timer <= 0.0
			or (_cached_scan_enemy != null and not _is_valid_hostile_target(_cached_scan_enemy))
			or (_cached_scan_enemy != null and has_leader and not _is_target_within_leader_range(_cached_scan_enemy, leader))
		):
			_cached_scan_enemy = _find_nearest_enemy_for_follower(leader if has_leader else null)
			_target_scan_timer = TARGET_RESCAN_WITH_TARGET_SEC if _cached_scan_enemy != null else TARGET_SCAN_INTERVAL_SEC
		enemy = _cached_scan_enemy
	if enemy == null and has_leader and leader.has_method("get_bot_rally_target"):
		var rally: Node3D = leader.call("get_bot_rally_target") as Node3D
		if is_instance_valid(rally) and _is_valid_hostile_target(rally):
			if _is_target_within_leader_range(rally, leader):
				enemy = rally

	if enemy != null:
		_current_target = enemy

		# SMALL sınıfı düşük candayken kısa süreli geri çekilip mesafe açar.
		if get_class_type() == UnitClassProfile.UnitClassType.SMALL and health_component.get_health_ratio() <= get_flee_hp_ratio():
			current_state = AIState.KITE_RETREAT
			SquadManager.release_attack_slot(self)
			var away: Vector3 = _horizontal_delta(enemy.global_position, global_position)
			var retreat_dir: Vector3 = away.normalized() if away.length_squared() > 0.001 else Vector3.RIGHT
			if has_leader and dist_to_leader > 2.5:
				retreat_dir = (retreat_dir * 0.65 + to_leader.normalized() * 0.55).normalized()
			# Geri çekilme yönü bir engele dayanıyorsa duvara sürtünmek yerine lidere doğru yol bularak kaç.
			var nav: GridNavigator = _get_navigator()
			if nav != null and has_leader:
				var retreat_goal: Vector3 = global_position + retreat_dir * 2.5
				var reachable: Vector3 = nav.clip_line(global_position, retreat_goal)
				if _horizontal_delta(global_position, reachable).length() < 0.8:
					return _navigate_velocity(leader.global_position, move_speed)
			return retreat_dir * move_speed

		return _compute_target_engagement(enemy, move_speed, attack_range, leader if has_leader else null)

	SquadManager.release_attack_slot(self)
	_current_target = null
	current_state = AIState.FOLLOW

	if has_leader:
		var slot_pos: Vector3 = _compute_formation_slot_position(leader)
		var to_slot: Vector3 = _horizontal_delta(global_position, slot_pos)
		var slot_dist: float = to_slot.length()
		if slot_dist > 0.65:
			var speed_factor: float = catchup_speed_multiplier if dist_to_leader > follow_stop_distance * 2.0 else 1.0
			return _navigate_velocity(slot_pos, move_speed * speed_factor)

	_clear_nav_path()
	return Vector3.ZERO


func _compute_target_engagement(
	enemy: Node3D,
	move_speed: float,
	attack_range: float,
	leader_for_leash: Node3D
) -> Vector3:
	var active_enemy: Node3D = enemy

	# Evrensel lider saldırı slotu kontrolü (Oyuncu + tüm Rival Bot liderleri)
	if SquadManager.is_faction_leader_node(active_enemy):
		if not SquadManager.request_attack_slot(self, active_enemy):
			# Slot doluysa yakındaki serbest başka bir hedefe (takipçi veya tarafsız) geçmeyi dene.
			var alt_enemy: Node3D = _find_alternative_free_target(active_enemy, leader_for_leash)
			if alt_enemy != null:
				active_enemy = alt_enemy
				_current_target = alt_enemy
				if not SquadManager.is_faction_leader_node(active_enemy):
					SquadManager.release_attack_slot(self)
			else:
				var to_blocked: Vector3 = _horizontal_delta(global_position, active_enemy.global_position)
				current_state = AIState.ORBIT_WAIT
				return _compute_orbit_wait_velocity(to_blocked, to_blocked.length(), move_speed)
	else:
		SquadManager.release_attack_slot(self)

	var to_enemy: Vector3 = _horizontal_delta(global_position, active_enemy.global_position)
	var dist: float = to_enemy.length()
	if dist < 0.001:
		current_state = AIState.ATTACK
		return Vector3.ZERO

	if dist <= attack_range * 0.85:
		current_state = AIState.ATTACK
		return Vector3.ZERO

	current_state = AIState.CHASE
	# Tarafsızlarda yol bulucu kapalıdır; _navigate_velocity onlar için doğrudan yön döndürür.
	return _navigate_velocity(active_enemy.global_position, move_speed)


## Lidere dönerken vurulabilecek en yakın düşman (önce son vuran, sonra menzildeki en yakın).
func _find_return_strike_target(attack_range: float) -> Node3D:
	if return_strike_range_multiplier <= 0.0:
		return null
	var strike_range: float = attack_range * return_strike_range_multiplier
	if health_component != null and is_instance_valid(health_component.last_attacker):
		var attacker: Node3D = health_component.last_attacker
		if _is_valid_hostile_target(attacker):
			if _horizontal_delta(global_position, attacker.global_position).length_squared() <= strike_range * strike_range:
				return attacker
	return melee_combat_component.find_nearest_enemy(strike_range, false)


func _is_target_within_leader_range(target: Node3D, leader: Node3D, extra_range: float = 0.0) -> bool:
	if not is_instance_valid(leader) or not is_instance_valid(target):
		return true
	var max_dist: float = max_target_distance_from_leader + maxf(0.0, extra_range)
	var max_sq: float = max_dist * max_dist
	return _horizontal_delta(leader.global_position, target.global_position).length_squared() <= max_sq


func _find_nearest_enemy_for_follower(leader: Node3D) -> Node3D:
	var search_range: float = stats.get_effective_detection_range()
	var search_range_sq: float = search_range * search_range
	var max_leader_sq: float = max_target_distance_from_leader * max_target_distance_from_leader
	var has_leader: bool = is_instance_valid(leader)
	var leader_pos: Vector3 = leader.global_position if has_leader else global_position
	var my_pos: Vector3 = global_position
	var max_dy: float = melee_combat_component.max_vertical_attack_delta

	var best: Node3D = null
	var best_dist_sq: float = search_range_sq

	# Uzamsal ızgara sorgusu: liderli takipçiler zaten liderin max_target_distance_from_leader
	# yarıçapı dışındaki hedefleri alamaz; bu yüzden (daha küçük olan) lider çevresi sorgulanır.
	var query_origin: Vector3 = my_pos
	var query_radius: float = search_range
	if has_leader and max_target_distance_from_leader < search_range:
		query_origin = leader_pos
		query_radius = max_target_distance_from_leader
	for idx: int in SquadManager.query_spatial(query_origin, query_radius):
		var cand_pos: Vector3 = SquadManager.spatial_positions[idx]
		if absf(cand_pos.y - my_pos.y) > max_dy:
			continue
		if has_leader and _horizontal_delta(leader_pos, cand_pos).length_squared() > max_leader_sq:
			continue
		var dist_sq: float = _horizontal_delta(my_pos, cand_pos).length_squared()
		if dist_sq >= best_dist_sq:
			continue
		var cand: Node3D = SquadManager.spatial_nodes[idx]
		if not _is_valid_hostile_target(cand):
			continue
		best_dist_sq = dist_sq
		best = cand

	return best


func _find_alternative_free_target(excluded_leader: Node3D, leader_for_leash: Node3D) -> Node3D:
	var search_range: float = stats.get_effective_detection_range()
	var search_range_sq: float = search_range * search_range
	var max_leader_sq: float = max_target_distance_from_leader * max_target_distance_from_leader
	var has_leash_leader: bool = is_instance_valid(leader_for_leash)
	var leader_pos: Vector3 = leader_for_leash.global_position if has_leash_leader else global_position
	var my_pos: Vector3 = global_position
	var max_dy: float = melee_combat_component.max_vertical_attack_delta

	var best: Node3D = null
	var best_dist_sq: float = search_range_sq

	for idx: int in SquadManager.query_spatial(my_pos, search_range):
		var cand: Node3D = SquadManager.spatial_nodes[idx]
		if cand == excluded_leader:
			continue
		var cand_pos: Vector3 = SquadManager.spatial_positions[idx]
		if absf(cand_pos.y - my_pos.y) > max_dy:
			continue
		if has_leash_leader and _horizontal_delta(leader_pos, cand_pos).length_squared() > max_leader_sq:
			continue
		var dist_sq: float = _horizontal_delta(my_pos, cand_pos).length_squared()
		if dist_sq >= best_dist_sq:
			continue
		if not _is_valid_hostile_target(cand):
			continue
		if SquadManager.is_faction_leader_node(cand) and not SquadManager.has_free_attack_slot(cand, self):
			continue
		best_dist_sq = dist_sq
		best = cand

	return best


func _compute_orbit_wait_velocity(to_enemy: Vector3, dist: float, move_speed: float) -> Vector3:
	var dir_to: Vector3 = to_enemy / maxf(0.001, dist)
	var tangent: Vector3 = dir_to.cross(Vector3.UP).normalized() * _orbit_sign
	var radial: Vector3 = Vector3.ZERO

	if dist < _orbit_radius - 0.4:
		radial = -dir_to * 0.9
	elif dist > _orbit_radius + 0.5:
		radial = dir_to * 0.75

	var orbit_vec: Vector3 = radial + tangent * 0.65
	if orbit_vec.length_squared() < 0.001:
		return Vector3.ZERO

	# Yörüngede bir engele dayanırsa dönüş yönünü tersine çevir (duvara sürtünüp beklemesin).
	if _orbit_flip_cooldown <= 0.0:
		var nav: GridNavigator = _get_navigator()
		if nav != null:
			var probe_end: Vector3 = global_position + orbit_vec.normalized() * 0.9
			if not nav.has_clear_line(global_position, probe_end):
				_orbit_sign = -_orbit_sign
				_orbit_flip_cooldown = ORBIT_FLIP_COOLDOWN_SEC
				tangent = -tangent
				orbit_vec = radial + tangent * 0.65
				if orbit_vec.length_squared() < 0.001:
					return Vector3.ZERO

	return orbit_vec.normalized() * (move_speed * 0.72)


func _compute_formation_slot_position(leader: Node3D) -> Vector3:
	# Üye listesinde kendi sıranı bulmak O(N); bunu her kare yerine aralıklı yenile.
	var members: Array[Node3D] = SquadManager.get_faction_members_raw(faction_id)
	if _slot_refresh_timer <= 0.0 or _slot_cached_count != members.size():
		_slot_refresh_timer = SLOT_INDEX_REFRESH_SEC + randf() * 0.1
		_slot_cached_count = members.size()
		_slot_cached_index = members.find(self)
	var count: int = maxi(1, _slot_cached_count)
	var idx: int = _slot_cached_index
	if idx == -1:
		idx = get_instance_id() % count

	var leader_forward: Vector3 = Vector3.RIGHT
	if leader.get("facing_dir") is Vector3:
		var lf: Vector3 = leader.get("facing_dir") as Vector3
		if lf.length_squared() > 0.001:
			leader_forward = lf.normalized()

	var is_pivot_leader: bool = SquadManager.is_non_combatant_pivot(leader)
	if is_pivot_leader and count == 1:
		return leader.global_position

	var base_radius: float = follow_stop_distance
	var forward_bias: float = 0.0
	match get_class_type():
		UnitClassProfile.UnitClassType.LARGE:
			base_radius = follow_stop_distance * 0.88
			forward_bias = 0.65
		UnitClassProfile.UnitClassType.SMALL:
			base_radius = follow_stop_distance * 1.25
			forward_bias = -0.45
		UnitClassProfile.UnitClassType.MEDIUM:
			base_radius = follow_stop_distance * 1.05
			forward_bias = 0.15
		UnitClassProfile.UnitClassType.KING:
			base_radius = follow_stop_distance * 1.15
			forward_bias = -0.15

	if is_pivot_leader:
		base_radius *= 0.78

	var ring_tier: int = idx / 6
	var ring_radius: float = base_radius + float(ring_tier) * 1.15
	var angle: float = (TAU * float(idx % 6) / float(mini(6, count))) + float(ring_tier) * 0.55
	var offset: Vector3 = Vector3(cos(angle) * ring_radius, 0.0, sin(angle) * ring_radius)
	var leader_pos: Vector3 = leader.global_position
	var slot: Vector3 = leader_pos + offset + leader_forward * forward_bias
	# Slot bir engelin içine / arkasına düşüyorsa liderden görünen en uzak güvenli noktaya çek.
	# Izgara çizgi taraması pahalı olduğundan kırpma oranı aralıklı hesaplanır ve her kare uygulanır.
	var nav: GridNavigator = _get_navigator()
	if nav == null:
		return slot
	if _slot_clip_timer <= 0.0:
		_slot_clip_timer = SLOT_CLIP_REFRESH_SEC + randf() * 0.05
		var raw_len: float = _horizontal_delta(leader_pos, slot).length()
		if raw_len > 0.001:
			var clipped: Vector3 = nav.clip_line(leader_pos, slot)
			_slot_clip_ratio = clampf(_horizontal_delta(leader_pos, clipped).length() / raw_len, 0.0, 1.0)
		else:
			_slot_clip_ratio = 1.0
	if _slot_clip_ratio >= 0.999:
		return slot
	return leader_pos + (slot - leader_pos) * _slot_clip_ratio


func _get_navigator() -> GridNavigator:
	if not use_grid_navigation or faction_id == SquadManager.NEUTRAL_FACTION_ID:
		return null
	return SquadManager.get_navigator(get_world_3d())


func _tick_nav_timers(delta: float) -> void:
	_nav_repath_timer = maxf(0.0, _nav_repath_timer - delta)
	_nav_los_timer = maxf(0.0, _nav_los_timer - delta)
	_nav_smooth_timer = maxf(0.0, _nav_smooth_timer - delta)
	_nav_force_path_timer = maxf(0.0, _nav_force_path_timer - delta)
	_orbit_flip_cooldown = maxf(0.0, _orbit_flip_cooldown - delta)
	_slot_refresh_timer -= delta
	_slot_clip_timer -= delta


func _clear_nav_path() -> void:
	if not _nav_path.is_empty():
		_nav_path = PackedVector3Array()
	_nav_path_index = 0


## goal noktasına giden hız vektörü: düz çizgi açıksa doğrudan, kapalıysa A* ara noktalarını izleyerek.
func _navigate_velocity(goal: Vector3, speed: float) -> Vector3:
	var to_goal: Vector3 = _horizontal_delta(global_position, goal)
	var dist: float = to_goal.length()
	if dist < 0.001:
		_clear_nav_path()
		return Vector3.ZERO
	var direct: Vector3 = (to_goal / dist) * speed

	var nav: GridNavigator = _get_navigator()
	if nav == null or (dist <= nav_direct_distance and _nav_force_path_timer <= 0.0):
		_clear_nav_path()
		return direct

	# Düz çizgi kontrolü (kısıtlı sıklıkta veya hedef belirgin şekilde yer değiştirince).
	if _nav_los_timer <= 0.0 or _horizontal_delta(_nav_los_goal, goal).length_squared() > 0.5625:
		_nav_los_timer = NAV_LOS_INTERVAL_SEC + randf() * 0.05
		_nav_los_goal = goal
		_nav_direct_clear = _nav_force_path_timer <= 0.0 and nav.has_clear_line(global_position, goal)

	if _nav_direct_clear:
		_clear_nav_path()
		return direct

	if (
		_nav_path.is_empty()
		or _nav_path_index >= _nav_path.size()
		or _nav_repath_timer <= 0.0
		or _horizontal_delta(_nav_path_goal, goal).length_squared() > 1.0
	):
		_nav_path = nav.find_path(global_position, goal)
		_nav_path_index = 0
		_nav_path_goal = goal
		_nav_repath_timer = nav_repath_interval + randf() * 0.15
		_nav_smooth_timer = 0.0
		if _nav_path.is_empty():
			return direct

	# Ulaşılan ara noktaları atla.
	var reach_sq: float = nav_waypoint_reach_distance * nav_waypoint_reach_distance
	while (
		_nav_path_index < _nav_path.size() - 1
		and _horizontal_delta(global_position, _nav_path[_nav_path_index]).length_squared() <= reach_sq
	):
		_nav_path_index += 1

	# Yol düzleştirme: görünür olan bir sonraki ara noktaya doğrudan yönel (zikzak yapmasın).
	if _nav_smooth_timer <= 0.0:
		_nav_smooth_timer = NAV_SMOOTH_INTERVAL_SEC
		var checks: int = 0
		while (
			checks < 3
			and _nav_path_index < _nav_path.size() - 1
			and nav.has_clear_line(global_position, _nav_path[_nav_path_index + 1])
		):
			_nav_path_index += 1
			checks += 1

	var waypoint: Vector3 = _nav_path[_nav_path_index]
	if _nav_path_index == _nav_path.size() - 1 and _horizontal_delta(waypoint, goal).length_squared() < 1.0:
		waypoint = goal
	var to_wp: Vector3 = _horizontal_delta(global_position, waypoint)
	if to_wp.length_squared() < 0.0001:
		return direct
	return to_wp.normalized() * speed


## İstenen yönde hareket ettiği halde ilerleyemeyen takipçiyi algılar ve bir süre yol izlemeye zorlar.
func _update_stuck_detection(delta: float, desired_move_xz: Vector3) -> void:
	if faction_id == SquadManager.NEUTRAL_FACTION_ID or is_faction_leader or not use_grid_navigation:
		return
	var desired_speed: float = desired_move_xz.length()
	if desired_speed < 0.5:
		_stuck_sample_timer = 0.0
		_stuck_expected_dist = 0.0
		_stuck_sample_pos = global_position
		return

	if _stuck_sample_timer <= 0.0:
		_stuck_sample_pos = global_position
	_stuck_sample_timer += delta
	_stuck_expected_dist += desired_speed * delta
	if _stuck_sample_timer < STUCK_SAMPLE_INTERVAL_SEC:
		return

	var moved: float = _horizontal_delta(_stuck_sample_pos, global_position).length()
	if moved < _stuck_expected_dist * stuck_progress_ratio:
		_nav_force_path_timer = stuck_force_path_duration
		_nav_los_timer = 0.0
		_nav_repath_timer = 0.0
		_nav_direct_clear = false
		# Yol üzerinde de takıldıysa (ör. köşe), yörünge yönünü değiştir ki çember beklemede de sıkışmasın.
		_orbit_sign = -_orbit_sign
	_stuck_sample_timer = 0.0
	_stuck_expected_dist = 0.0
	_stuck_sample_pos = global_position


func _update_ai_facing(desired_move_xz: Vector3) -> void:
	if (
		current_state == AIState.ATTACK
		or current_state == AIState.CHASE
		or current_state == AIState.ORBIT_WAIT
		or (current_state == AIState.BOT_LEADER and _current_target != null)
	) and _is_valid_hostile_target(_current_target):
		var to_enemy: Vector3 = _horizontal_delta(global_position, _current_target.global_position)
		if to_enemy.length_squared() > 0.0001:
			set_facing_dir(to_enemy)
			return
	elif _current_target != null and not _is_valid_hostile_target(_current_target):
		_current_target = null

	# Lidere koşarken yakındaki düşmana yüzünü dönüp vurur (geri geri koşar gibi).
	if current_state == AIState.FORCE_RETURN and _return_strike_target != null:
		if _is_valid_hostile_target(_return_strike_target):
			var to_striker: Vector3 = _horizontal_delta(global_position, _return_strike_target.global_position)
			if to_striker.length_squared() > 0.0001:
				set_facing_dir(to_striker)
				return
		else:
			_return_strike_target = null

	if desired_move_xz.length_squared() > 0.04:
		set_facing_dir(desired_move_xz)


func _compute_separation_force() -> Vector3:
	if separation_radius <= 0.0 or separation_weight <= 0.0:
		return Vector3.ZERO

	var push: Vector3 = Vector3.ZERO
	var my_pos: Vector3 = global_position

	# Uzamsal ızgara: sadece ayrışma yarıçapındaki aynı fraksiyondan birimler (lider dahil, pivot hariç).
	for idx: int in SquadManager.query_spatial(my_pos, separation_radius):
		var ally: Node3D = SquadManager.spatial_nodes[idx]
		if ally == self:
			continue
		var ally_health: HealthComponent = SquadManager.spatial_healths[idx]
		if not is_instance_valid(ally_health) or ally_health.faction_id != faction_id:
			continue
		push += _separation_push_from(SquadManager.spatial_positions[idx], my_pos)

	if push.length_squared() <= 0.00001:
		return Vector3.ZERO

	var max_sep_speed: float = stats.get_effective_move_speed() * 0.85
	var result: Vector3 = push * separation_weight
	if result.length_squared() > max_sep_speed * max_sep_speed:
		result = result.normalized() * max_sep_speed
	return result


func _separation_push_from(ally_pos: Vector3, my_pos: Vector3) -> Vector3:
	var offset: Vector3 = _horizontal_delta(ally_pos, my_pos)
	var dist_sq: float = offset.length_squared()
	if dist_sq >= separation_radius * separation_radius:
		return Vector3.ZERO

	var dir: Vector3
	var dist: float = sqrt(dist_sq)
	if dist < 0.001:
		var angle: float = fposmod(float(get_instance_id() % 360), 360.0) * (PI / 180.0)
		dir = Vector3(cos(angle), 0.0, sin(angle))
	else:
		dir = offset / dist

	var strength: float = (separation_radius - dist) / separation_radius
	return dir * strength


func _apply_faction_visuals(faction_color: Color) -> void:
	faction_ring.set_class_type(get_class_type())
	faction_ring.set_faction_color(faction_color)
	facing_indicator.set_indicator_color(faction_color)

	# - Tarafsız düşmanlar: kırmızı
	# - Oyuncu safına geçenler: beyaz
	# - Rakip bot liderleri ve safına kattığı askerler: kendi farklı fraksiyon renkleri
	var base_tint: Color
	if faction_id == SquadManager.NEUTRAL_FACTION_ID:
		base_tint = Color(1.0, 0.22, 0.22, 1.0)
	elif faction_id == SquadManager.PLAYER_FACTION_ID:
		base_tint = Color.WHITE
	elif is_faction_leader:
		base_tint = Color.WHITE.lerp(faction_color, 0.82)
	else:
		base_tint = Color.WHITE.lerp(faction_color, 0.70)

	body_visual.set_base_tint(base_tint)
	health_bar_3d.set_bar_color(faction_color)
	_apply_unit_outline(faction_color)


func _apply_unit_outline(_faction_color: Color) -> void:
	if not (sprite is SpriteOutlineSync):
		return
	var outline_sync: SpriteOutlineSync = sprite as SpriteOutlineSync
	outline_sync.set_outline_color(uniform_outline_color)
	outline_sync.set_outline_width(outline_width)
	outline_sync.sync_outline()


func _ensure_bot_brain() -> void:
	if is_instance_valid(_bot_brain):
		_sync_bot_brain_bonuses()
		_bot_brain.setup(self, health_component)
		return
	_bot_brain = get_node_or_null("BotBrainComponent") as BotBrainComponent
	if _bot_brain == null:
		_bot_brain = BotBrainComponent.new()
		_bot_brain.name = "BotBrainComponent"
		add_child(_bot_brain)
	_sync_bot_brain_bonuses()
	_bot_brain.setup(self, health_component)


func _sync_bot_brain_bonuses() -> void:
	if not is_instance_valid(_bot_brain):
		return
	_bot_brain.rival_leader_hp_multiplier = rival_leader_hp_multiplier
	_bot_brain.rival_leader_damage_multiplier = rival_leader_damage_multiplier
	_bot_brain.rival_leader_speed_multiplier = rival_leader_speed_multiplier
	_bot_brain.rival_leader_block_bonus = rival_leader_block_bonus


func _apply_rival_leader_bonuses(apply_bonus: bool, reset_full_hp: bool) -> void:
	if stats == null:
		return
	var is_rival_faction: bool = faction_id > SquadManager.PLAYER_FACTION_ID
	var hp_mult: float = 1.0
	var dmg_mult: float = 1.0
	var spd_mult: float = 1.0
	var block_bonus: float = 0.0

	if is_rival_faction and is_instance_valid(ProgressionManager) and ProgressionManager.has_method("get_rival_hp_multiplier"):
		hp_mult = float(ProgressionManager.call("get_rival_hp_multiplier", apply_bonus))
		dmg_mult = float(ProgressionManager.call("get_rival_damage_multiplier", apply_bonus))
		spd_mult = float(ProgressionManager.call("get_rival_speed_multiplier", apply_bonus))
		block_bonus = float(ProgressionManager.call("get_rival_block_bonus", apply_bonus))
	elif apply_bonus:
		hp_mult = rival_leader_hp_multiplier
		dmg_mult = rival_leader_damage_multiplier
		spd_mult = rival_leader_speed_multiplier
		block_bonus = rival_leader_block_bonus
		if is_instance_valid(_bot_brain):
			hp_mult = _bot_brain.rival_leader_hp_multiplier
			dmg_mult = _bot_brain.rival_leader_damage_multiplier
			spd_mult = _bot_brain.rival_leader_speed_multiplier
			block_bonus = _bot_brain.rival_leader_block_bonus
	elif is_rival_faction:
		hp_mult = rival_follower_hp_multiplier
		dmg_mult = rival_follower_damage_multiplier
		spd_mult = rival_follower_speed_multiplier

	stats.max_hp_multiplier = maxf(0.1, hp_mult)
	stats.damage_multiplier = maxf(0.1, dmg_mult)
	stats.move_speed_multiplier = maxf(0.2, spd_mult)
	stats.attack_cooldown_multiplier = 1.0

	if faction_id == SquadManager.PLAYER_FACTION_ID:
		if is_instance_valid(ProgressionManager):
			# Ordu askerinin canı sınıf + seviyesine göre (yüksek seviyeli düşmanı katmak daha değerli).
			if ProgressionManager.has_method("get_army_unit_base_hp"):
				stats.max_hp = float(ProgressionManager.call("get_army_unit_base_hp", get_class_type(), class_level))
			stats.max_hp_multiplier *= float(ProgressionManager.get_army_hp_multiplier())
			stats.damage_multiplier *= float(ProgressionManager.get_army_damage_multiplier())
			if ProgressionManager.has_method("get_army_speed_multiplier"):
				stats.move_speed_multiplier *= float(ProgressionManager.call("get_army_speed_multiplier"))
		# Askerin kendi seçtiği kartlar.
		get_build().apply_to_stats(stats)
	else:
		# Oyun başında düşmanlar 1-2 canla başlar, oyun ilerledikçe can ve hasarları artar.
		# Rakip bot liderleri ve askerleri ekstra can çarpanlarını (hp_mult) korur.
		if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("get_scaled_enemy_max_hp"):
			var ctype: UnitClassProfile.UnitClassType = get_class_type()
			var scaled_hp: float = float(ProgressionManager.call("get_scaled_enemy_max_hp", ctype, is_faction_leader, class_level))
			stats.max_hp = scaled_hp
			if is_rival_faction:
				stats.max_hp_multiplier = maxf(0.1, hp_mult * difficulty_hp_multiplier)
			else:
				stats.max_hp_multiplier = maxf(0.1, difficulty_hp_multiplier)
		else:
			stats.max_hp_multiplier = maxf(0.1, stats.max_hp_multiplier * difficulty_hp_multiplier)

		if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("get_scaled_enemy_damage_multiplier"):
			var scaled_dmg_mult: float = float(ProgressionManager.call("get_scaled_enemy_damage_multiplier", is_rival_faction, is_faction_leader))
			stats.damage_multiplier = maxf(0.1, scaled_dmg_mult * difficulty_damage_multiplier)
		else:
			stats.damage_multiplier = maxf(0.1, stats.damage_multiplier * difficulty_damage_multiplier)

		# Slowdown Everything kartı haritadaki düşmanların (tarafsız + rakip) yürüme ve saldırı hızını yavaşlatır.
		if is_instance_valid(ProgressionManager):
			if ProgressionManager.has_method("get_enemy_speed_multiplier"):
				stats.move_speed_multiplier = maxf(0.15, stats.move_speed_multiplier * float(ProgressionManager.call("get_enemy_speed_multiplier")))
			if ProgressionManager.has_method("get_enemy_attack_cooldown_multiplier"):
				stats.attack_cooldown_multiplier = maxf(0.25, float(ProgressionManager.call("get_enemy_attack_cooldown_multiplier")))

	if is_instance_valid(melee_combat_component) and class_profile != null:
		# Blok yalnızca LARGE sınıfına özeldir; rakip lider blok bonusu da sadece onlara eklenir.
		if class_profile.can_block():
			melee_combat_component.auto_block_chance = clampf(class_profile.get_effective_auto_block_chance(class_level) + block_bonus, 0.0, 0.85)
		else:
			melee_combat_component.auto_block_chance = 0.0
		# Herkes sınıf/seviye dodge'una sahip; düşmanlar ayrıca el ilerledikçe oyuncu kartlarını dengeleyen küçük bir pay alır.
		var class_dodge: float = class_profile.get_effective_dodge_chance(class_level)
		if faction_id != SquadManager.PLAYER_FACTION_ID and is_instance_valid(ProgressionManager) and ProgressionManager.has_method("get_enemy_dodge_chance"):
			class_dodge = float(ProgressionManager.call("get_enemy_dodge_chance", class_dodge))
		melee_combat_component.dodge_chance = class_dodge
		melee_combat_component.instant_death_chance = class_profile.get_effective_instant_death_chance(class_level)
		if faction_id == SquadManager.PLAYER_FACTION_ID and is_instance_valid(ProgressionManager):
			# Oyuncu askeri: sınıf tabanı + kendi kart build'i (dodge / blok / anında öldürme / kritik / regen ...).
			ProgressionManager.apply_player_combat_bonuses(melee_combat_component, class_profile, class_level, get_build(), false)
		else:
			melee_combat_component.crit_chance = 0.0
			melee_combat_component.one_shot_vulnerability_chance = 0.0
			if is_instance_valid(health_component):
				health_component.regen_per_second = 0.0

	if is_instance_valid(health_component):
		var new_max: float = stats.get_effective_max_hp()
		if reset_full_hp:
			health_component.initialize(new_max, faction_id)
		else:
			health_component.set_max_hp(new_max, false)


func _remove_bot_brain() -> void:
	if is_instance_valid(_bot_brain):
		_bot_brain.queue_free()
		_bot_brain = null


func _is_valid_hostile_target(node: Node3D) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion() or node == self:
		return false
	if SquadManager.is_non_combatant_pivot(node):
		return false
	var h: HealthComponent = SquadManager.get_unit_health(node)
	if h == null or h.is_dead:
		return false
	if not SquadManager.is_hostile(faction_id, h.faction_id):
		return false
	if faction_id != SquadManager.PLAYER_FACTION_ID and SquadManager.is_player_protected_by_grace():
		if node == SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID):
			return false
	return true


## Adım sesi (SoundLibrary > Yürüme - Düşmanlar / Birimler).
func _on_step_landed_sfx(strength: float) -> void:
	if not is_instance_valid(AudioManager):
		return
	AudioManager.play_footstep(global_position, false, strength)


func _on_damaged(_amount: float, _current_hp: float, _max_hp: float) -> void:
	if is_instance_valid(health_component.last_attacker):
		_provoked_target = health_component.last_attacker
		_provoked_timer = 5.0

	if melee_combat_component.last_melee_feedback_frame != Engine.get_physics_frames():
		body_visual.play_hit_flash()


func _on_health_changed(current_hp: float, max_hp: float) -> void:
	health_bar_3d.update_health(current_hp, max_hp)


func _on_died(_victim: Node3D, killer: Node3D, killer_faction_id: int) -> void:
	SquadManager.release_attack_slot(self)
	var was_bot_leader: bool = is_faction_leader
	died_as_leader = was_bot_leader
	var old_faction_id: int = faction_id
	var death_pos: Vector3 = global_position
	# Buldozer çarpışmasıyla patlayanlar safına katılamaz, doğrudan parçalanır.
	var forced_explode: bool = _force_explode_death
	_force_explode_death = false
	_launch_active = false

	if was_bot_leader:
		is_faction_leader = false
		_remove_bot_brain()
		faction_ring.set_leader_style(false)
		SquadManager.unregister_leader(old_faction_id, self)

	if forced_explode:
		SquadManager.notify_enemy_killed(self, old_faction_id, killer_faction_id, false, killer)
	elif killer_faction_id > SquadManager.NEUTRAL_FACTION_ID:
		var recruit_chance: float = 0.25
		if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("get_recruit_chance_for_faction"):
			recruit_chance = float(ProgressionManager.call("get_recruit_chance_for_faction", killer_faction_id, killer))
		var did_recruit: bool = randf() < recruit_chance
		SquadManager.notify_enemy_killed(self, old_faction_id, killer_faction_id, did_recruit, killer)
		if did_recruit:
			SquadManager.convert_unit(self, killer_faction_id)
			if was_bot_leader:
				SquadManager.promote_new_leader(old_faction_id, death_pos)
			return
	else:
		SquadManager.notify_enemy_killed(self, old_faction_id, killer_faction_id, false)

	# Katılma olasılığı tutmadıysa veya tarafsız tarafından öldürüldüyse sahneden silinir.
	if is_instance_valid(AudioManager) and AudioManager.has_method("play_unit_death"):
		AudioManager.call("play_unit_death", death_pos)
	_is_dying = true
	melee_combat_component.enabled = false
	if is_instance_valid(bounce_animator):
		bounce_animator.set_enabled(false)
	SquadManager.unregister_unit(old_faction_id, self)
	if was_bot_leader:
		SquadManager.promote_new_leader(old_faction_id, death_pos)
	health_bar_3d.visible = false
	facing_indicator.visible = false
	set_physics_process(false)

	var hit_dir: Vector3 = Vector3.ZERO
	if forced_explode and _explode_dir.length_squared() > 0.0001:
		hit_dir = _explode_dir
	elif is_instance_valid(killer):
		hit_dir = death_pos - killer.global_position
		hit_dir.y = 0.0
	var scene_root: Node = get_tree().current_scene if get_tree() != null else get_parent()
	var did_dismember: bool = false
	if forced_explode and scene_root != null:
		CombatEffects.spawn_blood_splash(scene_root, death_pos + Vector3(0.0, 0.3, 0.0), hit_dir, true)
		CombatEffects.spawn_gib_thud_dust(scene_root, death_pos)
	if scene_root != null and is_instance_valid(body_visual):
		did_dismember = CombatEffects.spawn_enemy_dismemberment(
			scene_root,
			body_visual.get_sprite(),
			hit_dir,
			body_visual.get_base_tint()
		)
	if did_dismember:
		if is_instance_valid(sprite):
			sprite.visible = false
		queue_free()
	else:
		body_visual.play_death_fade(queue_free)


func _horizontal_delta(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	var diff: Vector3 = to_pos - from_pos
	diff.y = 0.0
	return diff
