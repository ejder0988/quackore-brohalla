class_name ClassAbilityComponent
extends Node

## Sınıfa özgü OTOMATİK yetenek (tuş yok; bekleme süresi dolunca menzilde düşman varsa kendiliğinden tetiklenir).
##  - Small  : Yetenek yok -> zaten MeleeCombatComponent içinde otomatik dodge atar.
##  - Medium : Boğa Hücumu     -> en yakın düşmana doğru koşar, içinden geçtiği düşmanları öldürür
##                                (liderler ağır hasar alır; Lv5: idle/vuruş karesi titreşimi)
##  - Large  : Buldozer        -> en yakın düşmana doğru koşup çarptıklarını hasar vererek fırlatır; fırlatma hızı
##                                seviyeyle artar. Fırlayan beden hızlıysa çarptığı kişiyi patlatır, varil/sandık
##                                gibi objeleri kırar, duvara çarparsa kendisi patlar (zincirleme)
##  - King   : Kraliyet Fermanı -> çevrede düşman varken zayıfları anında safına katar, kalanları savurur
## Tüm değerler seviye (1..5) dizileriyle ayarlanır. Oyuncu bu bileşeni sahnede bulamazsa kodla ekler.

signal ability_activated(class_type: int, class_level: int)

enum DriveMode {
	NONE,
	DASH,
	CHARGE
}

@export var enabled: bool = true
## Kartlardan gelen cooldown çarpanı (Cooldown Up / Down) yetenek bekleme süresine de uygulanır.
@export var apply_card_cooldown_multiplier: bool = true
@export var show_hud: bool = false
## Hücum sırasında yoldaki varil/çömlek/sandıkları da kırar.
@export var charge_breaks_props: bool = true

@export_group("Small • Hayalet Atılım (Dodge, otomatik tetiklenmez)")
@export var small_cooldowns: Array[float] = [3.2, 2.8, 2.4, 2.0, 1.6]
@export var small_dash_distances: Array[float] = [3.0, 3.3, 3.6, 3.9, 4.3]
@export_range(0.05, 0.5, 0.01, "suffix:sn") var small_dash_duration: float = 0.16
@export_range(0.0, 1.0, 0.01, "suffix:sn") var small_post_dash_invuln: float = 0.22
## Atılım sırasında içinden geçilen düşmanlara verilen hasar (0 = hasar yok).
@export var small_pass_damages: Array[float] = [0.0, 0.0, 0.6, 0.9, 1.3]
@export var small_pass_radius: float = 0.85

@export_group("Medium • Boğa Hücumu")
@export var medium_cooldowns: Array[float] = [3.0, 3.0, 3.0, 3.0, 3.0]
## Hücum, bu mesafede düşman varsa otomatik başlar (yoksa hazır bekler).
@export var medium_trigger_range: float = 5.0
## Açıkken içinden geçilen lider olmayan düşmanlar anında ölür; liderler medium_damages kadar hasar alır.
@export var medium_execute_non_leaders: bool = true
@export var medium_damages: Array[float] = [3.0, 4.0, 5.5, 7.0, 16.0]
@export var medium_charge_speeds: Array[float] = [13.0, 14.0, 15.0, 16.0, 18.0]
@export var medium_charge_durations: Array[float] = [0.34, 0.37, 0.40, 0.43, 0.50]
@export var medium_hit_radius: float = 0.95
@export var medium_side_knockback: float = 6.5
## Son seviyede (Lv5) animasyon yerine saniyede kaç kez idle <-> vuruş karesi arasında geçiş yapılır.
@export_range(4.0, 60.0, 1.0) var medium_max_level_flicker_rate: float = 30.0

@export_group("Large • Buldozer (Fırlatma)")
@export var large_cooldowns: Array[float] = [3.0, 3.0, 3.0, 3.0, 3.0]
## Hücum, bu mesafede düşman varsa otomatik başlar (yoksa hazır bekler).
@export var large_trigger_range: float = 4.5
@export var large_impact_damages: Array[float] = [0.8, 1.0, 1.25, 1.5, 1.8]
@export var large_charge_speeds: Array[float] = [10.0, 10.5, 11.0, 11.5, 12.5]
@export var large_charge_durations: Array[float] = [0.42, 0.46, 0.50, 0.54, 0.60]
## Seviyeye göre fırlatma hızı. launch_explode_speed üstündeyse çarptığı kişiyi patlatır / objeyi tek seferde kırar.
@export var large_launch_speeds: Array[float] = [7.5, 9.5, 11.5, 13.5, 16.5]
@export var large_launch_up_speed: float = 5.5
@export var large_hit_radius: float = 1.1
## Fırlatılan beden başka birine bu yatay hızın üzerinde çarparsa çarptığı kişi patlar.
@export var launch_explode_speed: float = 8.0
## Fırlatılan beden duvara bu hızın üzerinde çarparsa kendisi patlar.
@export var launch_wall_splat_speed: float = 9.0
## Yavaş çarpışmada zincirleme fırlatılan kişiye aktarılan hız oranı.
@export_range(0.1, 1.0, 0.05) var launch_chain_falloff: float = 0.7
@export var launch_collision_damage: float = 1.0
@export_range(0, 6) var launch_max_chain_depth: int = 3

@export_group("King • Kraliyet Fermanı")
@export var king_cooldowns: Array[float] = [14.0, 13.0, 12.0, 11.0, 10.0]
## Ferman, yarıçap içinde en az bu kadar düşman varken otomatik tetiklenir.
@export_range(1, 10) var king_min_targets: int = 2
@export var king_radii: Array[float] = [3.5, 4.0, 4.5, 5.0, 5.5]
## Bu can oranının altındaki (lider olmayan) düşmanlar anında safına katılır.
@export var king_convert_hp_ratios: Array[float] = [0.35, 0.45, 0.55, 0.65, 0.80]
@export var king_shockwave_damages: Array[float] = [0.5, 0.6, 0.75, 0.9, 1.1]
@export var king_knockback: float = 7.5

var _player: Player = null
var _cooldown: float = 0.0
var _cooldown_total: float = 1.0
var _mode: DriveMode = DriveMode.NONE
var _drive_class: UnitClassProfile.UnitClassType = UnitClassProfile.UnitClassType.SMALL
var _drive_level: int = 1
var _drive_dir: Vector3 = Vector3.RIGHT
var _drive_speed: float = 0.0
var _drive_timer: float = 0.0
var _hit_ids: Dictionary = {}
var _flicker_active: bool = false
var _flicker_timer: float = 0.0
var _flicker_hit_frame: bool = false
var _was_ready: bool = true

var _hud_layer: CanvasLayer = null
var _hud_root: Control = null
var _hud_fill: ColorRect = null
var _hud_label: Label = null


func setup(p_player: Player) -> void:
	_player = p_player
	if show_hud and _hud_layer == null:
		_build_hud()


func _exit_tree() -> void:
	if is_instance_valid(_hud_layer):
		_hud_layer.queue_free()
		_hud_layer = null


func _physics_process(delta: float) -> void:
	if not SquadManager.is_gameplay_active():
		return
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)


func _process(_delta: float) -> void:
	_update_hud()


# --- Genel API ---------------------------------------------------------------

func is_driving_movement() -> bool:
	return _mode != DriveMode.NONE


func is_ready() -> bool:
	return enabled and _cooldown <= 0.0 and _mode == DriveMode.NONE


func get_cooldown_ratio() -> float:
	if _cooldown <= 0.0:
		return 0.0
	return clampf(_cooldown / maxf(0.01, _cooldown_total), 0.0, 1.0)


func reset_cooldown() -> void:
	_cooldown = 0.0


static func get_ability_display_name(class_type: UnitClassProfile.UnitClassType) -> String:
	match class_type:
		UnitClassProfile.UnitClassType.MEDIUM:
			return "Boğa Hücumu"
		UnitClassProfile.UnitClassType.LARGE:
			return "Buldozer"
		UnitClassProfile.UnitClassType.KING:
			return "Kraliyet Fermanı"
		_:
			return "Hayalet Atılım"


## Oyuncu her fizik karesinde çağırır: bekleme bitmişse ve menzilde düşman varsa yeteneği kendiliğinden başlatır.
func try_auto_activate() -> bool:
	if not is_ready() or not is_instance_valid(_player):
		return false
	var profile: UnitClassProfile = _player.starting_class_profile
	if profile == null:
		return false
	if is_instance_valid(_player.melee_combat_component) and _player.melee_combat_component.is_in_hitstop():
		return false
	var lvl: int = clampi(_player.get_class_level(), 1, UnitClassProfile.MAX_CLASS_LEVEL)

	match profile.class_type:
		UnitClassProfile.UnitClassType.MEDIUM, UnitClassProfile.UnitClassType.LARGE:
			var is_medium: bool = profile.class_type == UnitClassProfile.UnitClassType.MEDIUM
			var target: Node3D = _find_nearest_hostile(medium_trigger_range if is_medium else large_trigger_range)
			if target == null:
				return false
			var dir: Vector3 = target.global_position - _player.global_position
			dir.y = 0.0
			dir = dir.normalized() if dir.length_squared() > 0.0001 else _player.facing_dir
			_start_charge(profile.class_type, dir, lvl)
		UnitClassProfile.UnitClassType.KING:
			if _count_hostiles(_lv(king_radii, lvl)) < maxi(1, king_min_targets):
				return false
			_do_king_decree(lvl)
		_:
			return false  # Small: otomatik dodge MeleeCombatComponent içinde

	_cooldown_total = _get_cooldown(profile.class_type, lvl)
	_cooldown = _cooldown_total
	_was_ready = false
	ability_activated.emit(int(profile.class_type), lvl)
	return true


func _is_valid_hostile(cand: Node3D, h: HealthComponent) -> bool:
	if cand == _player or not is_instance_valid(cand) or cand.is_queued_for_deletion():
		return false
	if not is_instance_valid(h) or h.is_dead:
		return false
	if not SquadManager.is_hostile(_player.faction_id, h.faction_id):
		return false
	return not SquadManager.is_non_combatant_pivot(cand)


func _find_nearest_hostile(max_range: float) -> Node3D:
	var origin: Vector3 = _player.global_position
	var best: Node3D = null
	var best_d: float = max_range * max_range
	for idx: int in SquadManager.query_spatial(origin, max_range + 0.5):
		var cand: Node3D = SquadManager.spatial_nodes[idx]
		if not _is_valid_hostile(cand, SquadManager.spatial_healths[idx]):
			continue
		var offset: Vector3 = cand.global_position - origin
		if absf(offset.y) > 1.6:
			continue
		offset.y = 0.0
		var d: float = offset.length_squared()
		if d <= best_d:
			best_d = d
			best = cand
	return best


func _count_hostiles(radius: float) -> int:
	var origin: Vector3 = _player.global_position
	var radius_sq: float = radius * radius
	var count: int = 0
	for idx: int in SquadManager.query_spatial(origin, radius + 0.5):
		var cand: Node3D = SquadManager.spatial_nodes[idx]
		if not _is_valid_hostile(cand, SquadManager.spatial_healths[idx]):
			continue
		var offset: Vector3 = cand.global_position - origin
		offset.y = 0.0
		if offset.length_squared() <= radius_sq:
			count += 1
	return count


## Oyuncu fizik karesinde çağırır: yeteneğin istediği yatay hızı döndürür.
func tick_drive(delta: float) -> Vector3:
	if _mode == DriveMode.NONE or not is_instance_valid(_player):
		return Vector3.ZERO
	_drive_timer -= delta

	match _mode:
		DriveMode.DASH:
			var pass_dmg: float = _lv(small_pass_damages, _drive_level)
			if pass_dmg > 0.0:
				_sweep_hits(small_pass_radius, Vector3.ZERO)
		DriveMode.CHARGE:
			var radius: float = medium_hit_radius if _drive_class == UnitClassProfile.UnitClassType.MEDIUM else large_hit_radius
			_sweep_hits(radius, _drive_dir * 0.35)
			if charge_breaks_props:
				_smash_props(radius)
			if _flicker_active:
				_tick_flicker(delta)

	var vel: Vector3 = _drive_dir * _drive_speed
	if _drive_timer <= 0.0:
		_end_drive(true)
	return vel


## move_and_slide sonrası: hücum duvara dayandıysa erken bitir.
func post_move() -> void:
	if _mode != DriveMode.CHARGE or not is_instance_valid(_player):
		return
	if _player.is_on_wall():
		_player.trigger_camera_shake(0.10, 0.10, _drive_dir)
		if is_instance_valid(_player.step_dust):
			_player.step_dust.trigger_dust(1.4)
		_end_drive(true)


func cancel() -> void:
	if _mode != DriveMode.NONE:
		_end_drive(false)


# --- Small: Hayalet Atılım ---------------------------------------------------

func _start_dash(dir: Vector3, lvl: int) -> void:
	_mode = DriveMode.DASH
	_drive_class = UnitClassProfile.UnitClassType.SMALL
	_drive_level = lvl
	_drive_dir = dir
	_hit_ids.clear()
	var dist: float = _lv(small_dash_distances, lvl)
	_drive_timer = maxf(0.05, small_dash_duration)
	_drive_speed = dist / _drive_timer

	if is_instance_valid(_player.health_component):
		_player.health_component.set_invulnerable(_drive_timer + small_post_dash_invuln)
	var start_pos: Vector3 = _player.global_position
	var scene_root: Node = _get_vfx_parent()
	if scene_root != null and is_instance_valid(_player.body_visual):
		CombatEffects.spawn_ultra_instinct_dodge(scene_root, start_pos, start_pos + dir * dist, _player.body_visual.get_sprite(), true)
	if is_instance_valid(_player.body_visual):
		_player.body_visual.play_dodge_feedback()
	if is_instance_valid(_player.step_dust):
		_player.step_dust.trigger_dust(1.25)
	if is_instance_valid(_player.melee_combat_component):
		_player.melee_combat_component.play_dodge_sfx()
	HitFeedbackController.trigger_player_dodge(dir)


# --- Medium / Large: Hücum ---------------------------------------------------

func _start_charge(class_type: UnitClassProfile.UnitClassType, dir: Vector3, lvl: int) -> void:
	_mode = DriveMode.CHARGE
	_drive_class = class_type
	_drive_level = lvl
	_drive_dir = dir
	_hit_ids.clear()
	var is_medium: bool = class_type == UnitClassProfile.UnitClassType.MEDIUM
	_drive_speed = _lv(medium_charge_speeds if is_medium else large_charge_speeds, lvl)
	_drive_timer = _lv(medium_charge_durations if is_medium else large_charge_durations, lvl)

	_player.set_facing_dir(dir)
	if is_instance_valid(_player.melee_combat_component):
		_player.melee_combat_component.set_ability_override(true)
		_player.melee_combat_component.play_attack_sfx()
	if is_instance_valid(_player.health_component):
		_player.health_component.set_invulnerable(_drive_timer + 0.1)

	_flicker_active = is_medium and lvl >= UnitClassProfile.MAX_CLASS_LEVEL
	_flicker_timer = 0.0
	_flicker_hit_frame = false
	if is_instance_valid(_player.body_visual):
		if _flicker_active:
			_player.body_visual.force_pose_frame(BodyVisualComponent.Pose.PUNCH, -1)
			_flicker_hit_frame = true
		else:
			_player.body_visual.set_pose(BodyVisualComponent.Pose.PUNCH)
			_player.body_visual.restart_pose_animation()

	if is_instance_valid(_player.step_dust):
		_player.step_dust.trigger_dust(1.5 if is_medium else 1.9)
	if is_instance_valid(_player.faction_ring):
		_player.faction_ring.play_pulse()
	_player.trigger_camera_shake(0.07 if is_medium else 0.10, 0.10, dir)


func _tick_flicker(delta: float) -> void:
	_flicker_timer -= delta
	if _flicker_timer > 0.0:
		return
	_flicker_timer = 1.0 / maxf(1.0, medium_max_level_flicker_rate)
	_flicker_hit_frame = not _flicker_hit_frame
	if is_instance_valid(_player.body_visual):
		var pose: BodyVisualComponent.Pose = BodyVisualComponent.Pose.PUNCH if _flicker_hit_frame else BodyVisualComponent.Pose.IDLE
		_player.body_visual.force_pose_frame(pose, -1)


func _end_drive(play_fx: bool) -> void:
	var ended_mode: DriveMode = _mode
	_mode = DriveMode.NONE
	_flicker_active = false
	if not is_instance_valid(_player):
		return
	if ended_mode == DriveMode.CHARGE:
		if is_instance_valid(_player.melee_combat_component):
			_player.melee_combat_component.set_ability_override(false)
		elif is_instance_valid(_player.body_visual):
			_player.body_visual.set_pose(BodyVisualComponent.Pose.IDLE)
		if play_fx and is_instance_valid(_player.step_dust):
			_player.step_dust.trigger_dust(1.2)
	elif ended_mode == DriveMode.DASH and play_fx:
		if is_instance_valid(_player.health_component):
			_player.health_component.set_invulnerable(small_post_dash_invuln)


## Oyuncu çevresindeki (ileri kaydırılmış) düşmanları tarar, her birine hücum başına bir kez vurur.
func _sweep_hits(radius: float, forward_offset: Vector3) -> void:
	var origin: Vector3 = _player.global_position + forward_offset
	var faction: int = _player.faction_id
	var max_dy: float = 1.6
	var radius_sq: float = radius * radius
	var victims: Array[Node3D] = []
	for idx: int in SquadManager.query_spatial(origin, radius + 0.5):
		var cand: Node3D = SquadManager.spatial_nodes[idx]
		if cand == _player or not is_instance_valid(cand) or cand.is_queued_for_deletion():
			continue
		var cid: int = cand.get_instance_id()
		if _hit_ids.has(cid):
			continue
		var h: HealthComponent = SquadManager.spatial_healths[idx]
		if not is_instance_valid(h) or h.is_dead:
			continue
		if not SquadManager.is_hostile(faction, h.faction_id):
			continue
		if SquadManager.is_non_combatant_pivot(cand):
			continue
		var offset: Vector3 = cand.global_position - origin
		if absf(offset.y) > max_dy:
			continue
		offset.y = 0.0
		if offset.length_squared() > radius_sq:
			continue
		_hit_ids[cid] = true
		victims.append(cand)

	for victim: Node3D in victims:
		if not is_instance_valid(victim):
			continue
		var vh: HealthComponent = SquadManager.get_unit_health(victim)
		if vh == null or vh.is_dead:
			continue
		match _mode:
			DriveMode.DASH:
				_apply_small_pass_hit(victim, vh)
			DriveMode.CHARGE:
				if _drive_class == UnitClassProfile.UnitClassType.MEDIUM:
					_apply_medium_hit(victim, vh)
				else:
					_apply_large_hit(victim, vh)


func _apply_small_pass_hit(target: Node3D, h: HealthComponent) -> void:
	var dmg: float = _lv(small_pass_damages, _drive_level) * _get_damage_multiplier()
	_deal_damage(target, h, dmg, _drive_dir, false)


func _apply_medium_hit(target: Node3D, h: HealthComponent) -> void:
	var dmg: float = _lv(medium_damages, _drive_level) * _get_damage_multiplier()
	if medium_execute_non_leaders and not SquadManager.is_faction_leader_node(target):
		dmg = maxf(dmg, h.current_hp + 9999.0)  # içinden geçilen sıradan düşman ölür (recruit şansı korunur)
	var away: Vector3 = target.global_position - _player.global_position
	away.y = 0.0
	var side: Vector3 = _drive_dir.cross(Vector3.UP).normalized()
	if away.dot(side) < 0.0:
		side = -side
	var push_dir: Vector3 = (side * 0.8 + _drive_dir * 0.6).normalized()
	_deal_damage(target, h, dmg, push_dir, true)
	if not h.is_dead and target.has_method("apply_knockback_impulse"):
		target.call("apply_knockback_impulse", push_dir * medium_side_knockback)
	_player.trigger_camera_shake(0.12, 0.08, _drive_dir)


func _apply_large_hit(target: Node3D, h: HealthComponent) -> void:
	var dmg: float = _lv(large_impact_damages, _drive_level) * _get_damage_multiplier()
	_deal_damage(target, h, dmg, _drive_dir, true)
	_player.trigger_camera_shake(0.14, 0.10, _drive_dir)
	if h.is_dead or not target.has_method("launch_from_impact"):
		return
	var away: Vector3 = target.global_position - _player.global_position
	away.y = 0.0
	var launch_dir: Vector3 = _drive_dir
	if away.length_squared() > 0.0001:
		launch_dir = (_drive_dir * 0.75 + away.normalized() * 0.45).normalized()
	var speed: float = _lv(large_launch_speeds, _drive_level)
	var launch_vel: Vector3 = launch_dir * speed + Vector3.UP * large_launch_up_speed
	target.call("launch_from_impact", launch_vel, _player, _player.faction_id, _make_launch_config(), 0, _player)


## Hücum yolundaki kırılabilir objeleri (varil, çömlek, sandık) tek seferde kırar.
func _smash_props(radius: float) -> void:
	if BreakableProp.active_props.is_empty():
		return
	var origin: Vector3 = _player.global_position + _drive_dir * 0.35
	for _i: int in range(4):
		var prop: BreakableProp = BreakableProp.find_target(origin, _drive_dir, radius, false, -1.0)
		if prop == null:
			return
		prop.force_break(_player, _drive_dir)


func _make_launch_config() -> Dictionary:
	return {
		"explode_speed": launch_explode_speed,
		"wall_splat_speed": launch_wall_splat_speed,
		"chain_falloff": launch_chain_falloff,
		"collision_damage": launch_collision_damage * _get_damage_multiplier(),
		"max_depth": launch_max_chain_depth,
		"up_speed": large_launch_up_speed
	}


func _deal_damage(target: Node3D, h: HealthComponent, dmg: float, hit_dir: Vector3, heavy: bool) -> void:
	if dmg <= 0.0:
		return
	var was_lethal: bool = not h.is_dead and not h.is_invulnerable() and dmg >= h.current_hp
	var scene_root: Node = _get_vfx_parent()
	if scene_root != null and not h.is_invulnerable():
		CombatEffects.spawn_hit_sparks(scene_root, target.global_position, hit_dir, _player.faction_color)
		CombatEffects.spawn_blood_splash(scene_root, target.global_position, hit_dir, was_lethal or heavy)
	var combat: MeleeCombatComponent = SquadManager.get_unit_combat(target)
	if combat != null:
		combat.last_melee_feedback_frame = Engine.get_physics_frames()
	var target_visual: BodyVisualComponent = target.get_node_or_null("BodyVisualComponent") as BodyVisualComponent
	if target_visual != null:
		target_visual.play_hit_flash(0.18)
	h.take_damage(dmg, _player, _player.faction_id)
	if is_instance_valid(_player.melee_combat_component):
		_player.melee_combat_component.play_hit_sfx()
	HitFeedbackController.trigger_player_hit(was_lethal, hit_dir)


# --- King: Kraliyet Fermanı --------------------------------------------------

func _do_king_decree(lvl: int) -> void:
	var origin: Vector3 = _player.global_position
	var radius: float = _lv(king_radii, lvl)
	var convert_ratio: float = _lv(king_convert_hp_ratios, lvl)
	var dmg: float = _lv(king_shockwave_damages, lvl) * _get_damage_multiplier()
	var faction: int = _player.faction_id
	var radius_sq: float = radius * radius

	var targets: Array[Node3D] = []
	for idx: int in SquadManager.query_spatial(origin, radius + 0.5):
		var cand: Node3D = SquadManager.spatial_nodes[idx]
		if cand == _player or not is_instance_valid(cand) or cand.is_queued_for_deletion():
			continue
		var h: HealthComponent = SquadManager.spatial_healths[idx]
		if not is_instance_valid(h) or h.is_dead or not SquadManager.is_hostile(faction, h.faction_id):
			continue
		var offset: Vector3 = cand.global_position - origin
		offset.y = 0.0
		if offset.length_squared() > radius_sq:
			continue
		targets.append(cand)

	var converted: int = 0
	for target: Node3D in targets:
		if not is_instance_valid(target):
			continue
		var h: HealthComponent = SquadManager.get_unit_health(target)
		if h == null or h.is_dead:
			continue
		var away: Vector3 = target.global_position - origin
		away.y = 0.0
		var push_dir: Vector3 = away.normalized() if away.length_squared() > 0.0001 else Vector3.RIGHT
		var is_leader: bool = SquadManager.is_faction_leader_node(target)
		if not is_leader and not h.is_invulnerable() and h.get_health_ratio() <= convert_ratio:
			var old_faction: int = h.faction_id
			SquadManager.notify_enemy_killed(target, old_faction, faction, true, _player)
			SquadManager.convert_unit(target, faction)
			converted += 1
			continue
		if target.has_method("apply_knockback_impulse"):
			target.call("apply_knockback_impulse", push_dir * king_knockback)
		_deal_damage(target, h, dmg, push_dir, false)

	var scene_root: Node = _get_vfx_parent()
	if scene_root != null:
		CombatEffects.spawn_spawn_puff(scene_root, origin, Color(1.0, 0.84, 0.22, 1.0))
		CombatEffects.spawn_block_clash(scene_root, origin + Vector3(0.0, 0.3, 0.0))
	if is_instance_valid(_player.melee_combat_component):
		_player.melee_combat_component.play_recruit_pose(0.5)
	if is_instance_valid(_player.faction_ring):
		_player.faction_ring.play_pulse()
	if is_instance_valid(_player.step_dust):
		_player.step_dust.trigger_dust(1.8)
	_player.trigger_camera_shake(0.12 + 0.02 * float(converted), 0.14, Vector3.ZERO)


# --- Yardımcılar -------------------------------------------------------------

func _get_cooldown(class_type: UnitClassProfile.UnitClassType, lvl: int) -> float:
	var base: float = 1.0
	match class_type:
		UnitClassProfile.UnitClassType.SMALL:
			base = _lv(small_cooldowns, lvl)
		UnitClassProfile.UnitClassType.MEDIUM:
			base = _lv(medium_cooldowns, lvl)
		UnitClassProfile.UnitClassType.LARGE:
			base = _lv(large_cooldowns, lvl)
		UnitClassProfile.UnitClassType.KING:
			base = _lv(king_cooldowns, lvl)
	if apply_card_cooldown_multiplier and is_instance_valid(ProgressionManager):
		var card_mult: Variant = ProgressionManager.get("player_cooldown_mult")
		if card_mult != null:
			base *= clampf(float(card_mult), 0.5, 2.0)
	return maxf(0.25, base)


func _get_damage_multiplier() -> float:
	if is_instance_valid(_player) and _player.stats != null:
		return maxf(0.15, _player.stats.damage_multiplier)
	return 1.0


func _lv(values: Array[float], lvl: int) -> float:
	if values.is_empty():
		return 0.0
	return values[clampi(lvl - 1, 0, values.size() - 1)]


func _get_vfx_parent() -> Node:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	return tree.current_scene if tree.current_scene != null else tree.root


# --- HUD (alt orta: yetenek adı + bekleme çubuğu) -----------------------------

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "ClassAbilityHUD"
	_hud_layer.layer = 4
	add_child(_hud_layer)

	_hud_root = Control.new()
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.anchor_left = 0.5
	_hud_root.anchor_right = 0.5
	_hud_root.anchor_top = 1.0
	_hud_root.anchor_bottom = 1.0
	_hud_root.offset_left = -130.0
	_hud_root.offset_right = 130.0
	_hud_root.offset_top = -62.0
	_hud_root.offset_bottom = -30.0
	_hud_layer.add_child(_hud_root)

	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.color = Color(0.04, 0.05, 0.08, 0.62)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.add_child(bg)

	_hud_fill = ColorRect.new()
	_hud_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_fill.anchor_left = 0.0
	_hud_fill.anchor_top = 0.0
	_hud_fill.anchor_bottom = 1.0
	_hud_fill.anchor_right = 1.0
	_hud_fill.color = Color(0.2, 0.78, 1.0, 0.55)
	_hud_root.add_child(_hud_fill)

	_hud_label = Label.new()
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud_label.add_theme_font_size_override("font_size", 15)
	_hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud_label.add_theme_constant_override("outline_size", 4)
	_hud_root.add_child(_hud_label)


func _update_hud() -> void:
	if not is_instance_valid(_hud_root) or not is_instance_valid(_player):
		return
	var should_show: bool = (
		show_hud
		and enabled
		and SquadManager.is_gameplay_active()
		and not _player.is_game_over
		and not _player.is_pivot_mode()
	)
	_hud_root.visible = should_show
	if not should_show:
		return

	var profile: UnitClassProfile = _player.starting_class_profile
	var ctype: UnitClassProfile.UnitClassType = profile.class_type if profile != null else UnitClassProfile.UnitClassType.SMALL
	if ctype == UnitClassProfile.UnitClassType.SMALL:
		_hud_root.visible = false  # Small'un otomatik yeteneği yok (dodge zaten otomatik)
		return
	var ready_now: bool = _cooldown <= 0.0 and _mode == DriveMode.NONE
	var ratio: float = 1.0 - get_cooldown_ratio()
	_hud_fill.anchor_right = ratio
	_hud_fill.offset_right = 0.0
	var base_col: Color = _player.faction_color
	_hud_fill.color = Color(base_col.r, base_col.g, base_col.b, 0.75 if ready_now else 0.38)

	var ability_name: String = get_ability_display_name(ctype)
	if ready_now:
		_hud_label.text = "%s HAZIR  Lv.%d" % [ability_name, _player.get_class_level()]
	else:
		_hud_label.text = "%s  %.1fsn" % [ability_name, _cooldown]

	if ready_now and not _was_ready:
		if is_instance_valid(_player.faction_ring):
			_player.faction_ring.play_pulse()
	_was_ready = ready_now
