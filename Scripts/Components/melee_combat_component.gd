class_name MeleeCombatComponent
extends Node3D

signal attacked(target: Node3D, damage: float)
signal hit_landed(target: Node3D, damage: float)
signal hit_blocked(attacker: Node3D, defender: Node3D)
signal blocked_incoming(attacker: Node3D)
signal hit_dodged(attacker: Node3D, defender: Node3D)
signal dodged_incoming(attacker: Node3D)

enum HitOutcome {
	IGNORED,
	HIT,
	BLOCKED,
	DODGED
}

class MeleeHitData:
	var damage: float = 0.0
	var attacker: Node3D = null
	var attacker_combat: MeleeCombatComponent = null
	var attacker_faction_id: int = 0
	var hit_direction: Vector3 = Vector3.RIGHT
	var knockback_multiplier: float = 1.0
	var is_instant_death: bool = false
	var is_crit: bool = false

	func _init(
		p_damage: float,
		p_attacker: Node3D,
		p_attacker_combat: MeleeCombatComponent,
		p_attacker_faction_id: int,
		p_hit_direction: Vector3,
		p_knockback_multiplier: float = 1.0,
		p_is_instant_death: bool = false,
		p_is_crit: bool = false
	) -> void:
		damage = p_damage
		attacker = p_attacker
		attacker_combat = p_attacker_combat
		attacker_faction_id = p_attacker_faction_id
		hit_direction = p_hit_direction
		knockback_multiplier = p_knockback_multiplier
		is_instant_death = p_is_instant_death
		is_crit = p_is_crit

@export var enabled: bool = true
@export var faction_id: int = 0

@export_group("Yakın Dövüş Ayarları")
@export var attack_arc_degrees: float = 110.0
@export var hit_all_in_arc: bool = false
@export var auto_turn_to_rear_enemy: bool = true
@export var punch_pose_duration: float = 0.18
@export var pre_attack_windup: float = 0.12
@export var lunge_distance: float = 0.38
@export var max_vertical_attack_delta: float = 2.0

@export_group("Kaçınma (Dodge) Ayarları")
@export_range(0.0, 0.95) var dodge_chance: float = 0.0
@export var dodge_dash_distance: float = 1.8
@export var dodge_dash_duration: float = 0.08
@export var dodge_hold_duration: float = 0.14
@export var dodge_return_duration: float = 0.08
@export var dodge_post_return_invuln: float = 0.45

@export_group("Kritik ve Risk Ayarları")
@export_range(0.0, 0.95, 0.01) var crit_chance: float = 0.0
@export var crit_damage_multiplier: float = 2.0
## Medium Build: 0'dan büyükse vuruşun bloklanmadığı/kaçınılmadığı durumlarda hedefi anında öldürme şansı.
@export_range(0.0, 1.0, 0.01) var instant_death_chance: float = 0.0
## Broke Bone: 0'dan büyükse, kaçınılmayan/bloklanmayan her darbede bu ihtimalle direk tek yer.
@export_range(0.0, 0.95, 0.01) var one_shot_vulnerability_chance: float = 0.0

@export_group("Blok Ayarları")
@export_range(0.0, 1.0) var auto_block_chance: float = 0.28
@export var block_cooldown: float = 1.4
@export var block_pose_duration: float = 0.28
@export_range(0.0, 1.0) var block_damage_multiplier: float = 0.0
@export var auto_face_attacker_on_block: bool = true
@export var allow_manual_block: bool = true

@export_group("Darbe ve Blok Hissiyatı")
@export var hit_knockback_impulse: float = 3.6
@export var guard_pushback_impulse: float = 4.6
@export var attacker_recoil_impulse: float = 4.2
@export var block_hitstop_duration: float = 0.05
@export_range(0.0, 1.0) var knockback_resistance: float = 0.0
@export var knockback_dealt_multiplier: float = 1.0

@export_group("Vuruş Hissiyatı (Game Feel)")
## Kritik / anında öldürme / bitirici darbede kurban tepkisi (titreme + ezilme) çarpanı.
@export_range(1.0, 2.0, 0.05) var heavy_impact_reaction_mult: float = 1.45
## Ağır gövdeli kurban (knockback_resistance) bu oranda daha az sarsılır (kütle hissi).
@export_range(0.0, 1.0, 0.05) var mass_reaction_damping: float = 0.5
## Kritik / bitirici darbede beyaz silüet flaşının süresi (normal isabet 0.15 sn).
@export_range(0.1, 0.5, 0.01, "suffix:sn") var heavy_flash_duration: float = 0.24
@export_subgroup("Knockback Sürtünme Tozu")
@export var knockback_dust_enabled: bool = true
## Açıkken toz yalnızca oyuncunun vurduğu / vurulduğu darbelerde çıkar (sürü savaşında kaos olmasın).
@export var knockback_dust_player_only: bool = true
## Bu itme şiddetinin altındaki darbeler toz çıkarmaz.
@export_range(0.5, 10.0, 0.1) var knockback_dust_min_impulse: float = 2.4
@export_range(0.35, 2.0, 0.05) var knockback_dust_strength: float = 1.15
@export_subgroup("Kütle Farkı Geri Sekmesi")
@export var mass_recoil_enabled: bool = true
## Kurbanın knockback direnci saldırgandan en az bu kadar fazlaysa (ör. Zayıf -> Şişman) saldırgan geri seker.
@export_range(0.05, 1.0, 0.05) var mass_recoil_threshold: float = 0.3
## Geri sekme itmesi (kütle farkıyla ölçeklenir; milimetrik kalmalı).
@export_range(0.0, 6.0, 0.1) var mass_recoil_impulse: float = 2.0
@export_subgroup("Ses Pitch Dinamiği")
## Oyuncunun art arda isabetlerinde her vuruşta eklenen ton yükselişi.
@export_range(0.0, 0.1, 0.005) var combo_pitch_step: float = 0.025
@export_range(0.0, 0.4, 0.01) var combo_pitch_max: float = 0.14
## Bu süreden uzun ara verilirse kombo tonu sıfırlanır (gerçek zaman).
@export_range(0.2, 2.0, 0.05, "suffix:sn") var combo_window: float = 0.9
## Kritik / bitirici darbede pitch çarpanı (daha pes, tok).
@export_range(0.5, 1.0, 0.01) var heavy_hit_pitch_mult: float = 0.86
## knockback_resistance = 1 olan ağır gövdede uygulanacak pes çarpanı (aradaki değerler doğrusal).
@export_range(0.5, 1.0, 0.01) var heavy_body_pitch_mult: float = 0.86

@export_group("Vuruş VFX (Smear / Darbe)")
@export var punch_smear_enabled: bool = true
## Normal yumruk hilalinin iç bant rengi (dış kenar her zaman beyazdır).
@export var smear_tint: Color = Color(1.0, 0.97, 0.78, 0.95)
## Oyuncu yumruklarında sıcak sarı vurgu.
@export var player_smear_tint: Color = Color(1.0, 0.86, 0.38, 1.0)
## Kritik / anında öldürme yumruklarında turuncu vurgu.
@export var heavy_smear_tint: Color = Color(1.0, 0.58, 0.16, 1.0)
## Temas noktasının hedef gövde merkezinden yüksekliği.
@export var impact_height_offset: float = 0.36
## Temas noktasının hedeften saldırgana doğru çekilme mesafesi.
@export var impact_contact_pull: float = 0.28

@export_group("Ses Efektleri (SFX)")
## Saldırı / yumruk sallama sesleri (istediğin kadar ekle, rastgele çalar)
@export var attack_sounds: Array[AudioStream] = []
## Yumruk isabet / hasar sesleri (istediğin kadar ekle, rastgele çalar)
@export var hit_sounds: Array[AudioStream] = []
## Kaçınma (dodge) sesleri (istediğin kadar ekle, rastgele çalar)
@export var dodge_sounds: Array[AudioStream] = []
## Blok sesleri (opsiyonel, istediğin kadar ekle, rastgele çalar)
@export var block_sounds: Array[AudioStream] = []
@export_range(-24.0, 12.0, 0.5) var sfx_volume_db: float = 0.0
@export_range(-12.0, 24.0, 0.5) var hit_sfx_volume_boost_db: float = 6.0
@export_range(0.0, 12.0, 0.25) var hit_sfx_gain_variation_db: float = 2.5
## Dodge sesine eklenen ekstra güç (dB).
@export_range(-12.0, 24.0, 0.5) var dodge_sfx_volume_boost_db: float = 9.0
@export_range(0.0, 0.3, 0.01) var sfx_pitch_variation: float = 0.08
@export var sfx_max_distance: float = 28.0

var facing_dir: Vector3 = Vector3.RIGHT
var current_target: Node3D = null
var is_manual_blocking: bool = false
## Aktif (otomatik) sınıf yeteneği sürerken otomatik saldırı ve poz yönetimi durdurulur.
var ability_override: bool = false
var last_melee_feedback_frame: int = -1

var _owner_node: Node3D = null
var _owner_health: HealthComponent = null
var _stats: UnitStats = null
var _body_visual: BodyVisualComponent = null

var _attack_cooldown_timer: float = 0.0
var _block_cooldown_timer: float = 0.0
var _pose_timer: float = 0.0
var _hitstop_timer: float = 0.0
var _windup_timer: float = 0.0
var _facing_lock_timer: float = 0.0
var _is_winding_up: bool = false
var _active_pose: BodyVisualComponent.Pose = BodyVisualComponent.Pose.IDLE
var _dodge_side_sign: float = 1.0
var _cooldown_scan_timer: float = 0.0
var _smear_flip: bool = false
var _combo_count: int = 0
var _last_combo_hit_msec: int = -100000
var _owner_step_dust: StepDustComponent = null

var _last_sfx_indices: Dictionary = {}
## Sınıfa özel vuruş sesleri (UnitClassProfile.class_hit_sounds; örn. Kaslı -> hard hit).
var _class_hit_sounds: Array[AudioStream] = []
var _class_hit_volume_boost_db: float = 0.0
var _class_hit_gain_variation_db: float = 0.0
var _class_hit_pitch_variation: float = 0.08

const DEFAULT_HIT_SOUNDS: Array[String] = [
	"res://Sounds/hit1.wav",
	"res://Sounds/hit2.wav"
]
const DEFAULT_DODGE_SOUNDS: Array[String] = [
	"res://Sounds/dodge1.wav",
	"res://Sounds/dodge2.wav"
]

const READY_SCAN_INTERVAL_SEC: float = 0.05
var _is_ai_owner: bool = false
var _half_rate_skip: bool = false
var _half_rate_accum: float = 0.0


func _ready() -> void:
	_cleanup_legacy_detection_area()
	_ensure_default_sfx()

func _ensure_default_sfx() -> void:
	if hit_sounds.is_empty():
		for p: String in DEFAULT_HIT_SOUNDS:
			var s: AudioStream = load(p) as AudioStream
			if s != null:
				hit_sounds.append(s)
	if dodge_sounds.is_empty():
		for p: String in DEFAULT_DODGE_SOUNDS:
			var s: AudioStream = load(p) as AudioStream
			if s != null:
				dodge_sounds.append(s)


func setup(
	p_owner: Node3D,
	p_health: HealthComponent,
	p_stats: UnitStats,
	p_body_visual: BodyVisualComponent,
	p_faction_id: int
) -> void:
	_owner_node = p_owner
	_is_ai_owner = not (p_owner is Player)
	_half_rate_skip = randf() < 0.5
	_owner_health = p_health
	_stats = p_stats
	_body_visual = p_body_visual
	faction_id = p_faction_id
	_cleanup_legacy_detection_area()
	sync_detection_radius()


func apply_class_profile(profile: UnitClassProfile, class_level: int = 1) -> void:
	if profile == null:
		return
	dodge_chance = profile.get_effective_dodge_chance(class_level)
	auto_block_chance = profile.get_effective_auto_block_chance(class_level)
	instant_death_chance = profile.get_effective_instant_death_chance(class_level)
	# Blok (otomatik + manuel) yalnızca LARGE sınıfına özeldir.
	allow_manual_block = profile.can_block()
	if not allow_manual_block and is_manual_blocking:
		set_manual_blocking(false)
	knockback_resistance = profile.knockback_resistance
	knockback_dealt_multiplier = profile.knockback_dealt_multiplier
	_class_hit_sounds = profile.class_hit_sounds
	_class_hit_volume_boost_db = profile.class_hit_volume_boost_db
	_class_hit_gain_variation_db = profile.class_hit_gain_variation_db
	_class_hit_pitch_variation = profile.class_hit_pitch_variation
	sync_detection_radius()


func set_faction_id(new_faction_id: int) -> void:
	faction_id = new_faction_id
	_is_winding_up = false
	_windup_timer = 0.0
	if current_target != null and not _is_valid_target(current_target):
		current_target = null


func set_facing_dir(dir_xz: Vector3) -> void:
	var flat: Vector3 = Vector3(dir_xz.x, 0.0, dir_xz.z)
	if flat.length_squared() < 0.0001:
		return
	facing_dir = flat.normalized()


func set_manual_blocking(blocking: bool) -> void:
	var new_state: bool = allow_manual_block and blocking
	if is_manual_blocking == new_state:
		return
	is_manual_blocking = new_state
	if is_manual_blocking:
		_is_winding_up = false
		_windup_timer = 0.0
		_set_pose(BodyVisualComponent.Pose.BLOCK)
	elif _pose_timer <= 0.0:
		_set_pose(BodyVisualComponent.Pose.IDLE)


func set_ability_override(active: bool) -> void:
	ability_override = active
	_is_winding_up = false
	_windup_timer = 0.0
	if not active:
		_pose_timer = 0.0
		_set_pose(BodyVisualComponent.Pose.BLOCK if is_manual_blocking else BodyVisualComponent.Pose.IDLE)


func play_hit_sfx() -> void:
	_play_random_sfx(hit_sounds, &"hit")


func play_dodge_sfx() -> void:
	_play_random_sfx(dodge_sounds, &"dodge")


func play_attack_sfx() -> void:
	_play_random_sfx(attack_sounds, &"attack")


func has_class_hit_sounds() -> bool:
	return not _class_hit_sounds.is_empty()


## Bu karakterin isabet sesi havuzu (sınıf sesi varsa o, yoksa normal vuruş sesleri). Deathcam kullanır.
func get_impact_sound_pool() -> Array[AudioStream]:
	return _class_hit_sounds if not _class_hit_sounds.is_empty() else hit_sounds


## Saldıranın sınıfına özel vuruş sesini (örn. Kaslı -> hard hit) her seferinde farklı gain/pitch ile çalar.
func play_class_hit_sfx(pitch_mult: float = 1.0) -> void:
	_play_random_sfx(_class_hit_sounds, &"class_hit", pitch_mult)

## Saldırgan tarafında çağrılır: oyuncunun art arda isabetlerinde tonu hafifçe yükseltir,
## ağır darbede ve ağır gövdeli kurbanda pesleştirir. Kombo sayacını ilerletir.
func consume_hit_pitch_scale(is_heavy: bool, victim_knockback_resistance: float) -> float:
	var pitch: float = 1.0
	if _owner_node is Player:
		var now_msec: int = Time.get_ticks_msec()
		if now_msec - _last_combo_hit_msec <= int(combo_window * 1000.0):
			_combo_count += 1
		else:
			_combo_count = 0
		_last_combo_hit_msec = now_msec
		pitch += minf(combo_pitch_max, float(_combo_count) * combo_pitch_step)
	if is_heavy:
		pitch *= heavy_hit_pitch_mult
	pitch *= lerpf(1.0, heavy_body_pitch_mult, clampf(victim_knockback_resistance, 0.0, 1.0))
	return pitch


## Kendisinden çok daha ağır bir gövdeye vuran saldırganın milimetrik geri sekmesi.
func apply_mass_recoil(away_dir: Vector3, mass_diff: float) -> void:
	if not mass_recoil_enabled or not is_instance_valid(_owner_node):
		return
	var k: float = clampf(mass_diff / 0.65, 0.35, 1.0)
	if _owner_node.has_method("apply_knockback_impulse"):
		_owner_node.call("apply_knockback_impulse", away_dir * (mass_recoil_impulse * k))
	if is_instance_valid(_body_visual):
		_body_visual.play_impact_reaction(away_dir, 0.3 * k, _owner_node is Player)


func is_in_hitstop() -> bool:
	return _hitstop_timer > 0.0


func is_facing_locked() -> bool:
	return _facing_lock_timer > 0.0


func sync_detection_radius() -> void:
	# Savaşçı taraması SquadManager bellek önbelleğinden yapılır; fizik küresi kullanılmaz.
	pass


func _physics_process(delta: float) -> void:
	# Yapay zeka birimlerinde bileşen kaydırmalı olarak 30 Hz çalışır (zamanlayıcılar biriken delta ile ilerler);
	# oyuncu her kare çalışır ki tepkisi gecikmesin.
	if _is_ai_owner:
		_half_rate_accum += delta
		_half_rate_skip = not _half_rate_skip
		if _half_rate_skip:
			return
		delta = _half_rate_accum
		_half_rate_accum = 0.0
	_physics_tick(delta)


func _physics_tick(delta: float) -> void:
	if not SquadManager.is_gameplay_active():
		_is_winding_up = false
		_windup_timer = 0.0
		return

	if not is_instance_valid(_owner_node) or _stats == null:
		return
	if _owner_health != null and _owner_health.is_dead:
		return
	if ability_override:
		_is_winding_up = false
		_windup_timer = 0.0
		return

	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - delta)
		return

	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	if _block_cooldown_timer > 0.0:
		_block_cooldown_timer = maxf(0.0, _block_cooldown_timer - delta)
	if _facing_lock_timer > 0.0:
		_facing_lock_timer = maxf(0.0, _facing_lock_timer - delta)

	if _pose_timer > 0.0:
		_pose_timer = maxf(0.0, _pose_timer - delta)
		if _pose_timer <= 0.0:
			if is_manual_blocking:
				_set_pose(BodyVisualComponent.Pose.BLOCK)
			else:
				_set_pose(BodyVisualComponent.Pose.IDLE)
	elif is_manual_blocking and _active_pose != BodyVisualComponent.Pose.BLOCK:
		_set_pose(BodyVisualComponent.Pose.BLOCK)

	if not enabled or is_manual_blocking:
		_is_winding_up = false
		_windup_timer = 0.0
		return

	if current_target != null and not _is_valid_target(current_target):
		current_target = null

	var attack_range: float = _stats.get_effective_attack_range()

	if _is_winding_up:
		_windup_timer -= delta
		if _windup_timer <= 0.0:
			_is_winding_up = false
			var targets_now: Array[Node3D] = find_enemies_in_attack_arc(attack_range * 1.08)
			if targets_now.is_empty():
				var prop_now: BreakableProp = _find_breakable_target(attack_range * 1.08, false)
				if prop_now != null:
					targets_now.append(prop_now)
			if not targets_now.is_empty():
				_perform_melee_attack(targets_now)
		return

	# Saldırı bekleme süresindeyken hedef taramasını her kare yapmak yerine 12.5 Hz'e düşür.
	# Saldırıya hazırken de yapay zeka birimleri 20 Hz tarar (oyuncu her kare tarar, tepki gecikmesin).
	if _attack_cooldown_timer > 0.08:
		_cooldown_scan_timer -= delta
		if _cooldown_scan_timer > 0.0:
			return
		_cooldown_scan_timer = 0.08
	elif _owner_node is Player:
		_cooldown_scan_timer = 0.0
	else:
		_cooldown_scan_timer -= delta
		if _cooldown_scan_timer > 0.0:
			return
		_cooldown_scan_timer = READY_SCAN_INTERVAL_SEC * randf_range(0.8, 1.2)

	var targets: Array[Node3D] = find_enemies_in_attack_arc(attack_range)
	if targets.is_empty() and auto_turn_to_rear_enemy and _attack_cooldown_timer <= 0.0:
		var rear_enemy: Node3D = find_nearest_enemy(attack_range, false)
		if rear_enemy != null:
			var to_enemy: Vector3 = rear_enemy.global_position - _owner_node.global_position
			to_enemy.y = 0.0
			if to_enemy.length_squared() > 0.0001:
				var turn_dir: Vector3 = to_enemy.normalized()
				facing_dir = turn_dir
				if _owner_node.has_method("set_facing_dir"):
					_owner_node.call("set_facing_dir", turn_dir)
				elif is_instance_valid(_body_visual):
					_body_visual.set_facing_dir(turn_dir)
				_facing_lock_timer = maxf(_facing_lock_timer, minf(punch_pose_duration, 0.16))
			targets = find_enemies_in_attack_arc(attack_range)
			if targets.is_empty():
				targets.append(rear_enemy)

	# Menzilde düşman yoksa oyuncu yakındaki kırılabilir objeye (varil/çömlek/sandık) vurur.
	if targets.is_empty() and _attack_cooldown_timer <= 0.0:
		var prop: BreakableProp = _find_breakable_target(attack_range, true)
		if prop != null:
			targets.append(prop)

	current_target = targets[0] if not targets.is_empty() and not (targets[0] is BreakableProp) else null

	if not targets.is_empty() and _attack_cooldown_timer <= 0.0:
		if pre_attack_windup > 0.0:
			_is_winding_up = true
			_windup_timer = pre_attack_windup
			if is_instance_valid(_body_visual):
				var back_local: Vector3 = (_owner_node.global_transform.basis.inverse() * (-facing_dir)).normalized()
				_body_visual.play_punch_lunge(back_local, 0.12, pre_attack_windup * 0.7, 0.05)
				_body_visual.play_attack_anticipation(pre_attack_windup)
		else:
			_perform_melee_attack(targets)


func is_in_attack_arc(target_pos: Vector3) -> bool:
	if not is_instance_valid(_owner_node):
		return false
	var to_target: Vector3 = target_pos - _owner_node.global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.0001:
		return true
	to_target = to_target.normalized()
	var min_dot: float = cos(deg_to_rad(attack_arc_degrees * 0.5))
	return facing_dir.dot(to_target) >= min_dot


func find_nearest_enemy(max_range: float = -1.0, require_arc: bool = false) -> Node3D:
	if not is_instance_valid(_owner_node) or _stats == null:
		return null

	var search_range: float = max_range if max_range > 0.0 else _stats.get_effective_detection_range()
	var origin: Vector3 = _owner_node.global_position
	var min_dot: float = cos(deg_to_rad(attack_arc_degrees * 0.5)) if require_arc else -2.0
	var protect_player: bool = faction_id != SquadManager.PLAYER_FACTION_ID and SquadManager.is_player_protected_by_grace()
	var player_leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID) if protect_player else null

	var nearest: Node3D = null
	var nearest_dist_sq: float = search_range * search_range

	# Uzamsal ızgara: sadece menzil içindeki hücrelerdeki adaylar taranır.
	for idx: int in SquadManager.query_spatial(origin, search_range):
		var delta_vec: Vector3 = SquadManager.spatial_positions[idx] - origin
		if absf(delta_vec.y) > max_vertical_attack_delta:
			continue
		delta_vec.y = 0.0
		var dist_sq: float = delta_vec.length_squared()
		if dist_sq > nearest_dist_sq:
			continue
		if require_arc and dist_sq >= 0.0001:
			var inv_dist: float = 1.0 / sqrt(dist_sq)
			if facing_dir.dot(delta_vec * inv_dist) < min_dot:
				continue
		if not _is_valid_spatial_target(idx, protect_player, player_leader):
			continue
		nearest_dist_sq = dist_sq
		nearest = SquadManager.spatial_nodes[idx]

	return nearest


func find_enemies_in_attack_arc(max_range: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if not is_instance_valid(_owner_node) or _stats == null:
		return result

	var range_sq: float = max_range * max_range
	var origin: Vector3 = _owner_node.global_position
	var min_dot: float = cos(deg_to_rad(attack_arc_degrees * 0.5))
	var protect_player: bool = faction_id != SquadManager.PLAYER_FACTION_ID and SquadManager.is_player_protected_by_grace()
	var player_leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID) if protect_player else null
	var nearby: PackedInt32Array = SquadManager.query_spatial(origin, max_range)

	if not hit_all_in_arc:
		var best_node: Node3D = null
		var best_dist_sq: float = range_sq
		for idx: int in nearby:
			var delta_vec: Vector3 = SquadManager.spatial_positions[idx] - origin
			if absf(delta_vec.y) > max_vertical_attack_delta:
				continue
			delta_vec.y = 0.0
			var dist_sq: float = delta_vec.length_squared()
			if dist_sq > best_dist_sq:
				continue
			if dist_sq >= 0.0001:
				var inv_dist: float = 1.0 / sqrt(dist_sq)
				if facing_dir.dot(delta_vec * inv_dist) < min_dot:
					continue
			if not _is_valid_spatial_target(idx, protect_player, player_leader):
				continue
			best_dist_sq = dist_sq
			best_node = SquadManager.spatial_nodes[idx]
		if best_node != null:
			result.append(best_node)
		return result

	var scored: Array[Dictionary] = []
	for idx: int in nearby:
		var delta_vec: Vector3 = SquadManager.spatial_positions[idx] - origin
		if absf(delta_vec.y) > max_vertical_attack_delta:
			continue
		delta_vec.y = 0.0
		var dist_sq: float = delta_vec.length_squared()
		if dist_sq > range_sq:
			continue
		if dist_sq >= 0.0001:
			var inv_dist: float = 1.0 / sqrt(dist_sq)
			if facing_dir.dot(delta_vec * inv_dist) < min_dot:
				continue
		if not _is_valid_spatial_target(idx, protect_player, player_leader):
			continue
		scored.append({
			"node": SquadManager.spatial_nodes[idx],
			"dist_sq": dist_sq
		})

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)

	for entry: Dictionary in scored:
		result.append(entry["node"] as Node3D)

	return result


## Uzamsal ızgara girdisi için hızlı geçerlilik kontrolü (pivot/ölü/silinen düğümler ızgaraya zaten girmez).
func _is_valid_spatial_target(idx: int, protect_player: bool, player_leader: Node3D) -> bool:
	var candidate: Node3D = SquadManager.spatial_nodes[idx]
	if candidate == _owner_node or not is_instance_valid(candidate):
		return false
	var target_health: HealthComponent = SquadManager.spatial_healths[idx]
	if not is_instance_valid(target_health) or target_health.is_dead:
		return false
	if not SquadManager.is_hostile(faction_id, target_health.faction_id):
		return false
	if protect_player and candidate == player_leader:
		return false
	return true


func receive_melee_hit(hit_data: MeleeHitData) -> HitOutcome:
	if not SquadManager.is_gameplay_active():
		return HitOutcome.IGNORED
	if not is_instance_valid(_owner_node) or _owner_health == null or _owner_health.is_dead:
		return HitOutcome.IGNORED
	if _owner_health.is_invulnerable():
		return HitOutcome.IGNORED
	if not SquadManager.is_hostile(hit_data.attacker_faction_id, faction_id):
		return HitOutcome.IGNORED

	# Kaçınma (Dodge) kontrolü — özellikle Small sınıfı için seviye arttıkça yükselir.
	if dodge_chance > 0.0 and randf() <= dodge_chance:
		last_melee_feedback_frame = Engine.get_physics_frames()
		_handle_dodged_hit(hit_data)
		return HitOutcome.DODGED

	var to_attacker: Vector3 = Vector3.ZERO
	if is_instance_valid(hit_data.attacker):
		to_attacker = hit_data.attacker.global_position - _owner_node.global_position
		to_attacker.y = 0.0
		if to_attacker.length_squared() > 0.0001:
			to_attacker = to_attacker.normalized()

	var is_from_front: bool = to_attacker == Vector3.ZERO or facing_dir.dot(to_attacker) >= 0.0
	var did_block: bool = false

	if is_manual_blocking and (auto_face_attacker_on_block or is_from_front):
		did_block = true
	elif _block_cooldown_timer <= 0.0 and auto_block_chance > 0.0 and (auto_face_attacker_on_block or is_from_front):
		if randf() <= auto_block_chance:
			did_block = true
			_block_cooldown_timer = block_cooldown

	last_melee_feedback_frame = Engine.get_physics_frames()

	if did_block:
		_handle_blocked_hit(hit_data, to_attacker)
		return HitOutcome.BLOCKED

	_handle_unblocked_hit(hit_data)
	return HitOutcome.HIT


func apply_blocked_recoil(recoil_dir: Vector3, hitstop_duration: float) -> void:
	_is_winding_up = false
	_windup_timer = 0.0
	_hitstop_timer = maxf(_hitstop_timer, hitstop_duration)
	_pose_timer = maxf(_pose_timer, hitstop_duration + 0.08)
	_set_pose(BodyVisualComponent.Pose.PUNCH)

	if is_instance_valid(_body_visual):
		_body_visual.play_recoil_hitstop(hitstop_duration)

	if is_instance_valid(_owner_node):
		var kb_factor: float = clampf(1.0 - knockback_resistance * 0.5, 0.25, 1.0)
		if _owner_node.has_method("apply_knockback_impulse"):
			_owner_node.call("apply_knockback_impulse", recoil_dir * (attacker_recoil_impulse * kb_factor))


func _perform_melee_attack(targets: Array[Node3D]) -> void:
	_attack_cooldown_timer = _stats.get_effective_attack_cooldown()
	var damage_amount: float = _stats.get_effective_damage()
	var is_crit: bool = crit_chance > 0.0 and randf() < crit_chance
	if is_crit:
		damage_amount *= maxf(1.2, crit_damage_multiplier)

	var triggered_instant_death: bool = (instant_death_chance > 0.0 and randf() < instant_death_chance)

	if is_instance_valid(_body_visual):
		# Birden fazla vuruş klibi varsa (örn. Small'da 2 attack) her vuruşta sıradaki animasyona geç.
		_body_visual.set_instant_death_punch(triggered_instant_death)
		if not triggered_instant_death:
			_body_visual.advance_punch_animation()

	_set_pose(BodyVisualComponent.Pose.PUNCH)
	_pose_timer = punch_pose_duration
	_play_random_sfx(attack_sounds, &"attack")
	_spawn_punch_smear(is_crit or triggered_instant_death)

	if is_instance_valid(_body_visual):
		# Kare kare yumruk animasyonu varsa pozu animasyon bitene kadar koru.
		_body_visual.restart_pose_animation()
		var anim_len: float = _body_visual.get_pose_animation_length(BodyVisualComponent.Pose.PUNCH)
		if anim_len > 0.0:
			_pose_timer = maxf(_pose_timer, anim_len)
		if _attack_cooldown_timer > 0.05:
			_pose_timer = minf(_pose_timer, _attack_cooldown_timer * 0.92)
		var local_dir: Vector3 = (_owner_node.global_transform.basis.inverse() * facing_dir).normalized()
		var lunge_out: float = minf(0.06, _pose_timer * 0.35)
		var lunge_ret: float = maxf(0.05, _pose_timer - lunge_out)
		_body_visual.play_punch_lunge(local_dir, lunge_distance, lunge_out, lunge_ret)
		_body_visual.play_attack_release()

	for target: Node3D in targets:
		if not is_instance_valid(target):
			continue
		if target is BreakableProp:
			var prop_dir: Vector3 = target.global_position - _owner_node.global_position
			prop_dir.y = 0.0
			prop_dir = prop_dir.normalized() if prop_dir.length_squared() > 0.0001 else facing_dir
			if not target.is_queued_for_deletion():
				(target as BreakableProp).receive_player_hit(_owner_node, prop_dir, is_crit or triggered_instant_death)
			continue
		if not _is_valid_target(target):
			continue

		var hit_dir: Vector3 = target.global_position - _owner_node.global_position
		hit_dir.y = 0.0
		hit_dir = hit_dir.normalized() if hit_dir.length_squared() > 0.0001 else facing_dir

		var target_health_for_bonus: HealthComponent = _get_health_component(target)
		var final_attack_damage: float = damage_amount
		# Rival botlar oyuncu dışındaki düşmanlara (tarafsızlar ve diğer rakip botlar) karşı daha güçlü vurur.
		if faction_id > SquadManager.PLAYER_FACTION_ID and target_health_for_bonus != null and target_health_for_bonus.faction_id != SquadManager.PLAYER_FACTION_ID:
			final_attack_damage *= 1.85

		attacked.emit(target, final_attack_damage)

		var target_combat: MeleeCombatComponent = _get_combat_component(target)
		if target_combat != null:
			var hit_data := MeleeHitData.new(
				final_attack_damage,
				_owner_node,
				self,
				faction_id,
				hit_dir,
				knockback_dealt_multiplier,
				triggered_instant_death,
				is_crit
			)
			var outcome: HitOutcome = target_combat.receive_melee_hit(hit_data)
			if outcome == HitOutcome.BLOCKED:
				hit_blocked.emit(_owner_node, target)
			elif outcome == HitOutcome.DODGED:
				if is_instance_valid(AudioManager):
					AudioManager.play_miss_whoosh(_owner_node.global_position)
				hit_dodged.emit(_owner_node, target)
			elif outcome == HitOutcome.HIT:
				if _owner_node is Player:
					StatsManager.record_player_hit(is_crit, triggered_instant_death)
				hit_landed.emit(target, final_attack_damage)
		else:
			var target_health: HealthComponent = target_health_for_bonus
			if target_health != null:
				var final_dmg: float = maxf(final_attack_damage, target_health.current_hp + 1.0) if triggered_instant_death else final_attack_damage
				var was_lethal: bool = (
					not target_health.is_dead
					and not target_health.is_invulnerable()
					and final_dmg >= target_health.current_hp
				)
				target_health.take_damage(final_dmg, _owner_node, faction_id)
				if _owner_node is Player:
					HitFeedbackController.trigger_player_hit(was_lethal, hit_dir)
					StatsManager.record_player_hit(is_crit, triggered_instant_death)
				hit_landed.emit(target, final_dmg)

	if current_target != null and not _is_valid_target(current_target):
		current_target = null


func trigger_ultra_instinct_dodge(incoming_hit_dir: Vector3, attacker: Node3D = null) -> void:
	if not is_instance_valid(_owner_node):
		return

	var start_pos: Vector3 = _owner_node.global_position
	var dodge_target: Vector3 = _compute_safe_back_dodge_target(incoming_hit_dir)
	var dodge_vec: Vector3 = dodge_target - start_pos
	dodge_vec.y = 0.0
	var dodge_dir: Vector3 = dodge_vec.normalized() if dodge_vec.length_squared() > 0.0001 else Vector3.BACK

	_is_winding_up = false
	_windup_timer = 0.0

	var total_dodge_time: float = dodge_dash_duration + dodge_hold_duration + dodge_return_duration
	if _owner_health != null:
		_owner_health.set_invulnerable(total_dodge_time + dodge_post_return_invuln)

	_play_random_sfx(dodge_sounds, &"dodge")

	var is_player_dodge: bool = _owner_node is Player
	var scene_root: Node = _get_vfx_parent()
	if scene_root != null:
		var src_sprite: Sprite3D = _body_visual.get_sprite() if is_instance_valid(_body_visual) else null
		CombatEffects.spawn_ultra_instinct_dodge(scene_root, start_pos, dodge_target, src_sprite, is_player_dodge)

	if _owner_node.has_method("perform_dodge_boomerang"):
		_owner_node.call(
			"perform_dodge_boomerang",
			dodge_target,
			dodge_dash_duration,
			dodge_hold_duration,
			dodge_return_duration,
			dodge_post_return_invuln
		)

	if is_instance_valid(_body_visual):
		var local_dir: Vector3 = (_owner_node.global_transform.basis.inverse() * dodge_dir).normalized()
		_body_visual.play_dodge_feedback(local_dir)

	if _owner_node is Player:
		HitFeedbackController.trigger_player_dodge(dodge_dir)

	if is_instance_valid(attacker):
		dodged_incoming.emit(attacker)


func _handle_dodged_hit(hit_data: MeleeHitData) -> void:
	trigger_ultra_instinct_dodge(hit_data.hit_direction, hit_data.attacker)


func _compute_safe_back_dodge_target(incoming_hit_dir: Vector3) -> Vector3:
	var origin: Vector3 = _owner_node.global_position
	var back_dir := Vector3(incoming_hit_dir.x, 0.0, incoming_hit_dir.z)
	if back_dir.length_squared() < 0.0001:
		back_dir = -facing_dir
	else:
		back_dir = back_dir.normalized()

	var perp: Vector3 = back_dir.cross(Vector3.UP).normalized()
	var s: float = _dodge_side_sign
	_dodge_side_sign = -_dodge_side_sign

	# Öncelik: tam 3 birim geri! Duvar veya ada kenarı varsa güvenli mesafeye kısalt,
	# o da mümkün değilse çapraz/yan güvenli konuma geç.
	var dir_candidates: Array[Vector3] = [
		back_dir,
		(back_dir * 0.8 + perp * (s * 0.6)).normalized(),
		(back_dir * 0.8 - perp * (s * 0.6)).normalized(),
		perp * s,
		-perp * s
	]

	var world: World3D = _owner_node.get_world_3d()
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state if world != null else null
	if space_state == null:
		return origin + back_dir * dodge_dash_distance

	for dir: Vector3 in dir_candidates:
		var max_dist: float = dodge_dash_distance
		var wall_q := PhysicsRayQueryParameters3D.create(
			origin + Vector3(0.0, 0.35, 0.0),
			origin + dir * (dodge_dash_distance + 0.35) + Vector3(0.0, 0.35, 0.0),
			1
		)
		var wall_hit: Dictionary = space_state.intersect_ray(wall_q)
		if not wall_hit.is_empty():
			var hit_pos: Vector3 = wall_hit.get("position") as Vector3
			var hit_flat: Vector3 = hit_pos - origin
			hit_flat.y = 0.0
			max_dist = maxf(0.0, hit_flat.length() - 0.45)

		if max_dist < 0.55:
			continue

		# İneceği noktada sağlam zemin bulana kadar max_dist'ten geriye doğru tara
		var test_dist: float = max_dist
		while test_dist >= 0.55:
			var land_pt: Vector3 = origin + dir * test_dist
			var ground_q := PhysicsRayQueryParameters3D.create(
				land_pt + Vector3(0.0, 0.65, 0.0),
				land_pt + Vector3(0.0, -1.65, 0.0),
				1
			)
			if not space_state.intersect_ray(ground_q).is_empty():
				return land_pt
			test_dist -= 0.45

	return origin + back_dir * minf(1.0, dodge_dash_distance)


func _handle_blocked_hit(hit_data: MeleeHitData, to_attacker: Vector3) -> void:
	if auto_face_attacker_on_block and to_attacker.length_squared() > 0.0001:
		facing_dir = to_attacker
		if _owner_node.has_method("set_facing_dir"):
			_owner_node.call("set_facing_dir", to_attacker)
		elif is_instance_valid(_body_visual):
			_body_visual.set_facing_dir(to_attacker)

	_set_pose(BodyVisualComponent.Pose.BLOCK)
	_pose_timer = maxf(_pose_timer, block_pose_duration)
	if not block_sounds.is_empty():
		_play_random_sfx(block_sounds, &"block")
	elif is_instance_valid(AudioManager):
		AudioManager.play_block(_owner_node.global_position)

	if is_instance_valid(_body_visual):
		_body_visual.play_guard_flash()

	var kb_scale: float = clampf(1.0 - knockback_resistance, 0.1, 1.0) * hit_data.knockback_multiplier
	var guard_impulse: Vector3 = hit_data.hit_direction * (guard_pushback_impulse * kb_scale)
	if _owner_node.has_method("apply_knockback_impulse"):
		_owner_node.call("apply_knockback_impulse", guard_impulse)
	var player_in_clash: bool = hit_data.attacker is Player or _owner_node is Player
	# Blokta geriye kayan savunanın ayak altından sürtünme tozu.
	if knockback_dust_enabled and (player_in_clash or not knockback_dust_player_only):
		if guard_impulse.length() >= knockback_dust_min_impulse:
			_emit_knockback_dust(knockback_dust_strength)

	if is_instance_valid(hit_data.attacker_combat):
		hit_data.attacker_combat.apply_blocked_recoil(-hit_data.hit_direction, block_hitstop_duration)

	var scene_root: Node = _get_vfx_parent()
	if scene_root != null:
		var midpoint: Vector3 = _owner_node.global_position
		if is_instance_valid(hit_data.attacker):
			midpoint = hit_data.attacker.global_position.lerp(_owner_node.global_position, 0.5)
		CombatEffects.spawn_block_clash(scene_root, midpoint)
		if player_in_clash:
			var vfx_pool: CombatVFXPool = CombatVFXPool.get_pool(_owner_node)
			if vfx_pool != null:
				vfx_pool.spawn_impact_light(midpoint + Vector3(0.0, impact_height_offset, 0.0), 0.8)

	# Yalnızca Player saldıran veya savunan ise Hit Stop + Screen Shake tetiklenir.
	if hit_data.attacker is Player:
		HitFeedbackController.trigger_player_block_clash(true, hit_data.hit_direction)
	elif _owner_node is Player:
		HitFeedbackController.trigger_player_block_clash(false, -hit_data.hit_direction)

	if block_damage_multiplier > 0.0:
		var chip_damage: float = hit_data.damage * block_damage_multiplier
		if chip_damage > 0.0:
			_owner_health.take_damage(chip_damage, hit_data.attacker, hit_data.attacker_faction_id)

	blocked_incoming.emit(hit_data.attacker)


func _handle_unblocked_hit(hit_data: MeleeHitData) -> void:
	var attacker_combat: MeleeCombatComponent = hit_data.attacker_combat if is_instance_valid(hit_data.attacker_combat) else null
	var player_involved: bool = hit_data.attacker is Player or _owner_node is Player

	var kb_scale: float = clampf(1.0 - knockback_resistance, 0.1, 1.0) * hit_data.knockback_multiplier
	var kb_impulse: Vector3 = hit_data.hit_direction * (hit_knockback_impulse * kb_scale)
	if _owner_node.has_method("apply_knockback_impulse"):
		_owner_node.call("apply_knockback_impulse", kb_impulse)

	var effective_damage: float = hit_data.damage
	# Rakip botlar oyuncuya ve oyuncu ordusuna karşı daha güçsüz vurur; oyuncu ise rakip botlara biraz daha fazla vurur.
	if hit_data.attacker_faction_id > SquadManager.PLAYER_FACTION_ID:
		if _owner_node is Player:
			effective_damage *= 0.65
		elif faction_id == SquadManager.PLAYER_FACTION_ID:
			effective_damage *= 0.80
	elif hit_data.attacker is Player and faction_id > SquadManager.PLAYER_FACTION_ID:
		effective_damage *= 1.25
	if hit_data.is_instant_death and _owner_health != null and not _owner_health.is_dead and not _owner_health.is_invulnerable():
		effective_damage = maxf(effective_damage, _owner_health.current_hp + 1.0)
	if one_shot_vulnerability_chance > 0.0 and _owner_health != null and not _owner_health.is_dead and not _owner_health.is_invulnerable():
		if randf() < one_shot_vulnerability_chance:
			effective_damage = maxf(effective_damage, _owner_health.current_hp + 1.0)

	# Öldürme/safına katma tespiti take_damage öncesinde yapılmalıdır (convert_unit canı sıfırlayıp yeniler).
	var was_lethal: bool = (
		_owner_health != null
		and not _owner_health.is_dead
		and not _owner_health.is_invulnerable()
		and effective_damage >= _owner_health.current_hp
	)
	var is_heavy: bool = was_lethal or hit_data.is_crit or hit_data.is_instant_death

	# --- Kurban görsel tepkisi: beyaz silüet flaşı + yönlü titreme + ezilip geriye yatma ---
	if is_instance_valid(_body_visual):
		_body_visual.play_hit_flash(heavy_flash_duration if is_heavy else 0.15)
		var reaction: float = (heavy_impact_reaction_mult if is_heavy else 1.0) \
			* (1.0 - clampf(knockback_resistance, 0.0, 1.0) * mass_reaction_damping)
		_body_visual.play_impact_reaction(hit_data.hit_direction, reaction, player_involved)

	# --- Katmanlı vuruş sesi: kombo ile yükselen, ağır darbede / ağır gövdede pesleşen ton ---
	var pitch_mult: float = 1.0
	if attacker_combat != null:
		pitch_mult = attacker_combat.consume_hit_pitch_scale(is_heavy, knockback_resistance)
	if attacker_combat != null and attacker_combat.has_class_hit_sounds():
		attacker_combat.play_class_hit_sfx(pitch_mult)
	elif not hit_sounds.is_empty():
		_play_random_sfx(hit_sounds, &"hit", pitch_mult)
	elif attacker_combat != null and not attacker_combat.hit_sounds.is_empty():
		_play_random_sfx(attacker_combat.hit_sounds, &"hit", pitch_mult)

	# --- Knockback sürtünme tozu (mevcut toz havuzu) ---
	if knockback_dust_enabled and (player_involved or not knockback_dust_player_only):
		if kb_impulse.length() >= knockback_dust_min_impulse:
			_emit_knockback_dust(knockback_dust_strength * (1.25 if is_heavy else 1.0))

	# --- Kütle farkı: hafif saldırgan ağır gövdeye vurunca milimetrik geri seker ---
	if attacker_combat != null and attacker_combat.mass_recoil_enabled:
		var mass_diff: float = knockback_resistance - attacker_combat.knockback_resistance
		if mass_diff >= attacker_combat.mass_recoil_threshold:
			attacker_combat.apply_mass_recoil(-hit_data.hit_direction, mass_diff)

	var scene_root: Node = _get_vfx_parent()
	if scene_root != null:
		_spawn_hit_impact(hit_data, was_lethal, player_involved)
		CombatEffects.spawn_blood_splash(scene_root, _owner_node.global_position, hit_data.hit_direction, was_lethal)

	var owner_max_hp: float = _owner_health.max_hp if _owner_health != null else 100.0

	_owner_health.take_damage(effective_damage, hit_data.attacker, hit_data.attacker_faction_id)

	# Yalnızca Player etkileşiminde merkezi Hit Stop, yönlü Screen Shake ve Zoom Punch uygula.
	if hit_data.attacker is Player:
		HitFeedbackController.trigger_player_hit(was_lethal, hit_data.hit_direction, is_heavy)
	elif _owner_node is Player:
		HitFeedbackController.trigger_player_damaged(effective_damage, owner_max_hp, hit_data.hit_direction)


## Sert darbeyle geriye kayan birimin ayak altından kısa sürtünme tozu (StepDust GPU havuzu; düğüm üretmez).
func _emit_knockback_dust(strength: float) -> void:
	if not StepDustComponent.particles_globally_enabled or not is_instance_valid(_owner_node):
		return
	if not is_instance_valid(_owner_step_dust):
		_owner_step_dust = _owner_node.get_node_or_null("StepDustComponent") as StepDustComponent
		if _owner_step_dust == null:
			return
	if not BodyVisualComponent.is_point_on_screen(self, _owner_node.global_position):
		return
	_owner_step_dust.trigger_dust(strength)


## PUNCH pozuna geçildiği anda karakterin önünde piksel hilal (havuzdan, yeni düğüm üretmez).
func _spawn_punch_smear(is_heavy: bool) -> void:
	if not punch_smear_enabled or not CombatEffects.particles_globally_enabled:
		return
	if not is_instance_valid(_owner_node) or _stats == null:
		return
	var pool: CombatVFXPool = CombatVFXPool.get_pool(_owner_node)
	if pool == null:
		return
	var tint: Color = smear_tint
	if is_heavy:
		tint = heavy_smear_tint
	elif _owner_node is Player:
		tint = player_smear_tint
	_smear_flip = not _smear_flip
	pool.spawn_punch_smear(_owner_node.global_position, facing_dir, _stats.get_effective_attack_range(), _smear_flip, tint)


## Bloklanmamış isabette temas noktasında 35°'lik yönlü kıvılcım + 0.06 sn beyaz piksel yıldız.
func _spawn_hit_impact(hit_data: MeleeHitData, was_lethal: bool, player_involved: bool = false) -> void:
	if not CombatEffects.particles_globally_enabled:
		return
	var pool: CombatVFXPool = CombatVFXPool.get_pool(_owner_node)
	if pool == null:
		return
	var punch_dir := Vector3(hit_data.hit_direction.x, 0.0, hit_data.hit_direction.z)
	if punch_dir.length_squared() < 0.0001 and is_instance_valid(hit_data.attacker_combat):
		punch_dir = hit_data.attacker_combat.facing_dir
	punch_dir = punch_dir.normalized() if punch_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var contact: Vector3 = _owner_node.global_position + Vector3(0.0, impact_height_offset, 0.0) - punch_dir * impact_contact_pull
	var intensity: float = 1.0
	if was_lethal or hit_data.is_instant_death:
		intensity = 1.45
	elif hit_data.attacker is Player:
		intensity = 1.15
	if hit_data.is_crit:
		intensity = maxf(intensity, 1.35)
	pool.spawn_hit_impact(contact, punch_dir, intensity)
	# Temas ışığı yalnızca oyuncu etkileşiminde (uzak bot savaşları ışık bütçesini tüketmez).
	if player_involved:
		pool.spawn_impact_light(contact, intensity)


func play_recruit_pose(duration: float = 0.45) -> void:
	if not is_instance_valid(_body_visual):
		return
	if not _body_visual.has_pose_animation(BodyVisualComponent.Pose.RECRUIT):
		return
	var anim_len: float = _body_visual.get_pose_animation_length(BodyVisualComponent.Pose.RECRUIT)
	_pose_timer = maxf(_pose_timer, maxf(duration, anim_len))
	_set_pose(BodyVisualComponent.Pose.RECRUIT)
	_body_visual.restart_pose_animation()


## Oyuncunun grubundaki herkes (kontrol edilen karakter + takım arkadaşları) kırılabilir objeleri hedefler;
## tarafsız ve rakip AI'lar dokunmaz. Çıkan ganimet kıran birime ayrılır (bkz. BreakableProp._drop_loot).
func _find_breakable_target(max_range: float, turn_to_face: bool) -> BreakableProp:
	if BreakableProp.active_props.is_empty():
		return null
	if faction_id != SquadManager.PLAYER_FACTION_ID:
		return null
	if SquadManager.is_non_combatant_pivot(_owner_node):
		return null
	var prop: BreakableProp = BreakableProp.find_target(
		_owner_node.global_position, facing_dir, max_range, false, 0.0, max_vertical_attack_delta
	)
	if prop == null or not turn_to_face:
		return prop
	var to_prop: Vector3 = prop.global_position - _owner_node.global_position
	to_prop.y = 0.0
	if to_prop.length_squared() > 0.0001:
		var turn_dir: Vector3 = to_prop.normalized()
		facing_dir = turn_dir
		if _owner_node.has_method("set_facing_dir"):
			_owner_node.call("set_facing_dir", turn_dir)
		elif is_instance_valid(_body_visual):
			_body_visual.set_facing_dir(turn_dir)
		_facing_lock_timer = maxf(_facing_lock_timer, minf(punch_pose_duration, 0.16))
	return prop


func _set_pose(pose: BodyVisualComponent.Pose) -> void:
	_active_pose = pose
	if is_instance_valid(_body_visual):
		_body_visual.set_pose(pose)


func _is_valid_target(candidate: Node3D) -> bool:
	var protect_player: bool = faction_id != SquadManager.PLAYER_FACTION_ID and SquadManager.is_player_protected_by_grace()
	var player_leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID) if protect_player else null
	return _is_valid_target_fast(candidate, protect_player, player_leader)


func _is_valid_target_fast(candidate: Node3D, protect_player: bool, player_leader: Node3D) -> bool:
	if candidate == _owner_node or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
		return false
	if SquadManager.is_non_combatant_pivot(candidate):
		return false
	var target_health: HealthComponent = SquadManager.get_unit_health(candidate)
	if target_health == null or target_health.is_dead:
		return false
	if not SquadManager.is_hostile(faction_id, target_health.faction_id):
		return false
	if protect_player and candidate == player_leader:
		return false
	return true


func _cleanup_legacy_detection_area() -> void:
	var legacy_area: Area3D = get_node_or_null("DetectionArea") as Area3D
	if legacy_area != null:
		legacy_area.monitoring = false
		legacy_area.monitorable = false
		legacy_area.queue_free()


func _get_vfx_parent() -> Node:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	if tree.current_scene != null:
		return tree.current_scene
	return tree.root


func _get_health_component(node: Node3D) -> HealthComponent:
	return SquadManager.get_unit_health(node)


func _get_combat_component(node: Node3D) -> MeleeCombatComponent:
	return SquadManager.get_unit_combat(node)


func _play_random_sfx(pool: Array[AudioStream], category: StringName, pitch_mult: float = 1.0) -> void:
	if pool.is_empty():
		return
	var valid_indices: Array[int] = []
	for i: int in range(pool.size()):
		if pool[i] != null:
			valid_indices.append(i)
	if valid_indices.is_empty():
		return

	var chosen_idx: int = valid_indices[randi() % valid_indices.size()]
	if valid_indices.size() > 1:
		var prev_idx: int = int(_last_sfx_indices.get(category, -1))
		if chosen_idx == prev_idx:
			var pos: int = valid_indices.find(chosen_idx)
			chosen_idx = valid_indices[(pos + 1 + (randi() % (valid_indices.size() - 1))) % valid_indices.size()]
	_last_sfx_indices[category] = chosen_idx

	var stream: AudioStream = pool[chosen_idx]
	var final_volume_db: float = sfx_volume_db
	var pitch_var: float = sfx_pitch_variation
	if category == &"hit":
		final_volume_db += hit_sfx_volume_boost_db
		if hit_sfx_gain_variation_db > 0.001:
			final_volume_db += randf_range(-hit_sfx_gain_variation_db, hit_sfx_gain_variation_db)
	elif category == &"class_hit":
		final_volume_db += hit_sfx_volume_boost_db + _class_hit_volume_boost_db
		if _class_hit_gain_variation_db > 0.001:
			final_volume_db += randf_range(-_class_hit_gain_variation_db, _class_hit_gain_variation_db)
		pitch_var = _class_hit_pitch_variation
	elif category == &"dodge":
		final_volume_db += dodge_sfx_volume_boost_db
	var pitch_val: float = (1.0 + randf_range(-pitch_var, pitch_var)) if pitch_var > 0.001 else 1.0
	pitch_val = clampf(pitch_val * pitch_mult, 0.5, 2.0)
	var sound_pos: Vector3 = _owner_node.global_position if is_instance_valid(_owner_node) else global_position

	if is_instance_valid(AudioManager) and AudioManager.has_method("play_3d_stream"):
		AudioManager.play_3d_stream(
			stream,
			sound_pos,
			final_volume_db,
			pitch_val,
			sfx_max_distance,
			6.0,
			maxf(3.0, final_volume_db + 3.0)
		)
		return

	var parent_node: Node = _get_vfx_parent()
	if parent_node == null:
		return
	var player_3d := AudioStreamPlayer3D.new()
	if AudioServer.get_bus_index(&"SFX") >= 0:
		player_3d.bus = &"SFX"
	player_3d.stream = stream
	player_3d.volume_db = final_volume_db
	player_3d.max_db = maxf(3.0, final_volume_db + 3.0)
	player_3d.max_distance = sfx_max_distance
	player_3d.unit_size = 6.0
	player_3d.pitch_scale = pitch_val
	parent_node.add_child(player_3d)
	player_3d.global_position = sound_pos
	player_3d.finished.connect(player_3d.queue_free)
	player_3d.play()
