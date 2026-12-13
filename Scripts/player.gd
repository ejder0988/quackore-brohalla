class_name Player
extends CharacterBody3D

enum ControlMode {
	INDIVIDUAL,
	PIVOT
}

const DEFAULT_UNIT_SCENE: PackedScene = preload("res://Scenes/unit.tscn")

signal game_over()
signal leader_transferred(new_position: Vector3, remaining_members: int)
signal control_mode_changed(is_pivot: bool)
## Q ile asker değiştirildiğinde veya lider devrinde kontrol edilen beden değişince yayılır (HUD yenilemesi için).
signal controlled_body_changed()

@export var speed: float = 5.2
@export var faction_id: int = 1
@export var faction_color: Color = Color(0.2, 0.78, 1.0, 1.0)
@export var starting_class_profile: UnitClassProfile = null
@export_range(1, 5) var class_level: int = 1
@export var body_index: int = 0
@export var stats: UnitStats = null
## Kill feed ve HUD'da görünen oyuncu adı (ileride isim değiştirme ekranı buraya yazar).
@export var player_display_name: String = "Player"

@export_group("Savaş ve Geri Bildirim")
@export var show_facing_indicator: bool = true
@export var transfer_adopt_unit_body_index: bool = true
@export var transfer_invulnerability_time: float = 0.55
@export_range(0.1, 1.5, 0.05) var transfer_transition_duration: float = 0.45
@export var knockback_decay: float = 16.0

@export_group("Outline")
@export var player_outline_color: Color = Color(0.0, 0.0, 0.0, 1.0):
	set(value):
		player_outline_color = value
		if is_node_ready():
			_apply_player_outline()
@export_range(0.0, 10.0, 0.1) var player_outline_width: float = 1.0:
	set(value):
		player_outline_width = value
		if is_node_ready():
			_apply_player_outline()
@export var occlusion_silhouette_enabled: bool = true:
	set(value):
		occlusion_silhouette_enabled = value
		if is_node_ready():
			_apply_player_outline()
@export var occlusion_silhouette_color: Color = Color(0.08, 0.14, 0.22, 0.45):
	set(value):
		occlusion_silhouette_color = value
		if is_node_ready():
			_apply_player_outline()
@export var occlusion_silhouette_outline_color: Color = Color(0.35, 0.85, 1.0, 0.95):
	set(value):
		occlusion_silhouette_outline_color = value
		if is_node_ready():
			_apply_player_outline()

@export_group("Ordu Odak Emri (Mouse)")
@export var enable_mouse_focus_command: bool = true
@export var focus_pick_radius: float = 1.35
@export var focus_leash_bonus: float = 3.0
@export var focus_max_distance_from_player: float = 18.0

@export_group("Kontrol Modu (Pivot / Bireysel)")
@export var unit_scene: PackedScene = null
@export_range(0.15, 1.0, 0.05, "suffix:sn") var mode_switch_hold_duration: float = 0.32
@export_range(0.0, 0.5, 0.02, "suffix:sn") var camera_swap_glide_duration: float = 0.18
@export var pivot_move_speed_multiplier: float = 1.0

@export_group("Kemik Kırılması")
@export var enable_bone_fracture: bool = true
## Düşmandan hasar alınan her darbede kemiğin kırılma şansı (%).
@export_range(0.0, 100.0, 0.5, "suffix:%") var bone_fracture_chance_pct: float = 8.0
## Kırıkken hareket hızı çarpanı.
@export_range(0.1, 1.0, 0.05) var bone_fracture_speed_multiplier: float = 0.5
## Kendiliğinden iyileşme süresi (0 = sadece can tamamen dolunca, ör. elma ile).
@export_range(0.0, 120.0, 1.0, "suffix:sn") var bone_fracture_duration: float = 15.0
## Can tamamen dolunca (elma vb.) kırık hemen iyileşir.
@export var bone_fracture_heals_on_full_hp: bool = true
@export var bone_fracture_icon: Texture2D = preload("res://Resources/Icons/icon_oneshot.tres")

@export_group("Ölüm Kamerası (Deathcam)")
@export var enable_death_cam: bool = true
## Ölümden önceki bu süre içinde alınan toplam hasar "ani ölüm" analizi için toplanır.
@export_range(0.1, 1.5, 0.05, "suffix:sn") var death_burst_window: float = 0.45
## Pencere içindeki toplam hasar max HP'nin bu oranını geçerse ölüm "tek atma / kuşatılma" sayılır.
@export_range(0.2, 1.0, 0.05) var death_burst_damage_ratio: float = 0.6
## Tek bir darbe max HP'nin bu oranını geçerse direkt "tek vuruş" sayılır.
@export_range(0.2, 1.0, 0.05) var death_one_shot_hit_ratio: float = 0.45
## Asker devri olan (oyun bitmeyen) ölümlerde ölüm anı için kısa donma.
@export_range(0.0, 0.4, 0.01, "suffix:sn") var transfer_death_beat_duration: float = 0.12
@export_range(0.0, 0.6, 0.01, "suffix:sn") var transfer_burst_death_beat_duration: float = 0.26

@onready var sprite: Sprite3D = $Sprite3D
@onready var camera_pivot_y: Node3D = $CameraPivotY
@onready var camera_3d: Camera3D = $CameraPivotY/CameraPivotX/Camera3D
@onready var body_visual: BodyVisualComponent = $BodyVisualComponent
@onready var bounce_animator: BounceAnimatorComponent = $BounceAnimatorComponent
@onready var step_dust: StepDustComponent = $StepDustComponent
@onready var health_component: HealthComponent = $HealthComponent
@onready var melee_combat_component: MeleeCombatComponent = $MeleeCombatComponent
@onready var faction_ring: FactionRing = $FactionRing
@onready var facing_indicator: FacingIndicator = $FacingIndicator
@onready var health_bar_3d: HealthBar3D = $Sprite3D/HealthBar3D

## Belirli aralıklarla otomatik tetiklenen sınıf yeteneği (sahnede yoksa _ready'de kodla eklenir).
var class_ability: ClassAbilityComponent = null
## Hareketsiz beklemede ekran dışı düşmanları gösteren hissetme modu (sahnede yoksa _ready'de kodla eklenir).
var sense_focus: SenseFocusComponent = null

var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
var is_game_over: bool = false
var facing_dir: Vector3 = Vector3.RIGHT
var control_mode: ControlMode = ControlMode.INDIVIDUAL

var _default_collision_layer: int = 2
var _q_held: bool = false
var _q_hold_timer: float = 0.0
var _q_hold_triggered: bool = false
var _is_switching_control: bool = false
var _recent_swap_unit_ids: Array[int] = []
var _camera_glide_tween: Tween = null
var _damage_log: Array[Dictionary] = []  # {t: msec, amount: float, attacker_id: int}

var _knockback_velocity: Vector3 = Vector3.ZERO
var _dodge_phase: int = 0  # 0: yok, 1: geri atılım, 2: bekleme, 3: eski konuma dönüş
var _dodge_phase_timer: float = 0.0
var _dodge_start_pos: Vector3 = Vector3.ZERO
var _dodge_back_pos: Vector3 = Vector3.ZERO
var _dodge_out_duration: float = 0.08
var _dodge_hold_duration: float = 0.14
var _dodge_return_duration: float = 0.08
var _dodge_post_invuln: float = 0.42
var _is_focus_drag_held: bool = false
var _focus_marker: FocusTargetMarker = null
## Q ile devralınan askerin adı; beden tekrar askere dönüşünce aynı isimle geri verilir.
var _carried_unit_name: String = ""
var _is_evolution_glowing: bool = false
## Kontrol edilen bedenin kendi kart build'i (ProgressionManager.player_build ile aynı nesne).
var build: UnitBuild = null
var _evolution_glow_color: Color = Color(1.0, 0.88, 0.30, 1.0)
var _evolution_glow_time: float = 0.0
var _is_transferring_leader: bool = false
var _transfer_successor: Node3D = null
var _transfer_start_pos: Vector3 = Vector3.ZERO
var _transfer_target_pos: Vector3 = Vector3.ZERO
var _transfer_elapsed: float = 0.0
var _transfer_duration: float = 0.45
var _transfer_orb: MeshInstance3D = null
var _bone_fracture_timer: float = 0.0
var _is_bone_fractured: bool = false
var _bone_fracture_sprite: Sprite3D = null
var _bone_fracture_anim_t: float = 0.0


func _ready() -> void:
	var active_profile: UnitClassProfile = starting_class_profile
	var active_level: int = class_level
	if is_instance_valid(ProgressionManager):
		var prog_profile: UnitClassProfile = ProgressionManager.get_active_player_class_profile()
		if prog_profile != null:
			active_profile = prog_profile
		active_level = ProgressionManager.get_active_player_class_level()
	if active_profile == null:
		active_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.SMALL)

	starting_class_profile = active_profile
	class_level = clampi(active_level, 1, active_profile.get_max_level())
	if is_instance_valid(ProgressionManager) and ProgressionManager.player_build != null:
		build = ProgressionManager.player_build
	else:
		build = UnitBuild.new()
	stats = active_profile.create_unit_stats(class_level)
	_apply_player_mutation_multipliers()
	speed = stats.move_speed

	if not active_profile.frame_indices.is_empty():
		body_index = active_profile.pick_random_body_index(body_visual.body_count)
	elif body_index < 0:
		body_index = 0

	body_visual.set_body_index(maxi(0, body_index))
	body_visual.apply_class_animations(active_profile, class_level)
	facing_indicator.show_indicator = show_facing_indicator

	SquadManager.register_leader(faction_id, self, faction_color)

	health_component.initialize(stats.get_effective_max_hp(), faction_id)
	health_component.damaged.connect(_on_damaged)
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	melee_combat_component.setup(self, health_component, stats, body_visual, faction_id)
	_apply_profile_to_components(active_profile, class_level)
	if is_instance_valid(bounce_animator) and is_instance_valid(step_dust):
		if not bounce_animator.step_landed.is_connected(step_dust.trigger_dust):
			bounce_animator.step_landed.connect(step_dust.trigger_dust)
	if is_instance_valid(bounce_animator) and not bounce_animator.step_landed.is_connected(_on_step_landed_sfx):
		bounce_animator.step_landed.connect(_on_step_landed_sfx)
	melee_combat_component.pre_attack_windup = 0.0
	set_facing_dir(facing_dir)

	faction_ring.set_leader_style(true)
	faction_ring.set_faction_color(faction_color)
	facing_indicator.set_indicator_color(faction_color)
	health_bar_3d.set_bar_color(faction_color)
	health_bar_3d.update_health(health_component.current_hp, health_component.max_hp)
	_apply_player_outline()

	_default_collision_layer = collision_layer
	if is_instance_valid(SquadManager):
		if not SquadManager.enemy_killed.is_connected(_on_squad_enemy_killed):
			SquadManager.enemy_killed.connect(_on_squad_enemy_killed)
		if not SquadManager.unit_unregistered.is_connected(_on_squad_unit_unregistered):
			SquadManager.unit_unregistered.connect(_on_squad_unit_unregistered)
		if not SquadManager.unit_converted.is_connected(_on_squad_unit_converted):
			SquadManager.unit_converted.connect(_on_squad_unit_converted)
	_setup_focus_command()
	_ensure_class_ability()
	_ensure_sense_focus()


func _ensure_class_ability() -> void:
	class_ability = get_node_or_null("ClassAbilityComponent") as ClassAbilityComponent
	if class_ability == null:
		class_ability = ClassAbilityComponent.new()
		class_ability.name = "ClassAbilityComponent"
		add_child(class_ability)
	class_ability.setup(self)


func _ensure_sense_focus() -> void:
	sense_focus = get_node_or_null("SenseFocusComponent") as SenseFocusComponent
	if sense_focus == null:
		sense_focus = SenseFocusComponent.new()
		sense_focus.name = "SenseFocusComponent"
		add_child(sense_focus)


## Hissetme modunu çalışma zamanında açar/kapatır (kalıcı kayıt için SenseFocusComponent.set_global_sense_enabled).
func set_sense_enabled(enabled: bool) -> void:
	if is_instance_valid(sense_focus):
		sense_focus.set_sense_enabled(enabled)


## Hissetme modu için "boşta" kontrolü: blok, saldırı pozu, hitstop, dodge, yetenek veya odak emri yoksa true.
func is_sense_idle() -> bool:
	if _q_held or _is_focus_drag_held or _dodge_phase != 0:
		return false
	if is_instance_valid(melee_combat_component):
		if melee_combat_component.is_manual_blocking or melee_combat_component.is_in_hitstop() \
				or melee_combat_component.is_facing_locked():
			return false
	if is_instance_valid(class_ability) and class_ability.is_driving_movement():
		return false
	return true


## Lider devri, asker değiştirme veya kamera kayması sürerken hissetme modu tetiklenmez.
func is_sense_context_ready() -> bool:
	if _is_transferring_leader or _is_switching_control:
		return false
	if _camera_glide_tween != null and _camera_glide_tween.is_valid() and _camera_glide_tween.is_running():
		return false
	return true


func _cancel_class_ability() -> void:
	if is_instance_valid(class_ability):
		class_ability.cancel()


func _apply_player_outline() -> void:
	if sprite is SpriteOutlineSync:
		var outline_sync: SpriteOutlineSync = sprite as SpriteOutlineSync
		outline_sync.set_outline_color(player_outline_color)
		outline_sync.set_outline_width(player_outline_width)
		outline_sync.set_occlusion_silhouette(
			occlusion_silhouette_enabled,
			occlusion_silhouette_color,
			occlusion_silhouette_outline_color
		)
		outline_sync.sync_outline()

func apply_class_profile(profile: UnitClassProfile, p_class_level: int = -1) -> void:
	if profile == null:
		return
	starting_class_profile = profile
	if p_class_level > 0:
		class_level = clampi(p_class_level, 1, profile.get_max_level())
	else:
		class_level = clampi(class_level, 1, profile.get_max_level())
	stats = profile.create_unit_stats(class_level)
	_apply_player_mutation_multipliers()
	speed = stats.move_speed
	if not profile.frame_indices.is_empty():
		set_body_index(profile.pick_random_body_index(body_visual.body_count))
	body_visual.apply_class_animations(profile, class_level)
	health_component.initialize(stats.get_effective_max_hp(), faction_id)
	melee_combat_component.setup(self, health_component, stats, body_visual, faction_id)
	_apply_profile_to_components(profile, class_level)
	melee_combat_component.pre_attack_windup = 0.0
	body_visual.set_pose(BodyVisualComponent.Pose.IDLE)
	health_bar_3d.update_health(health_component.current_hp, health_component.max_hp)
	if is_pivot_mode():
		_apply_pivot_visual_and_combat_state()
	_sync_controlled_body()


func get_class_level() -> int:
	return class_level


func get_class_profile() -> UnitClassProfile:
	return starting_class_profile


func get_build() -> UnitBuild:
	if build == null:
		build = UnitBuild.new()
	return build


## ProgressionManager'a kontrol edilen bedenin sınıfını, seviyesini ve build'ini bildirir.
func _sync_controlled_body() -> void:
	if is_instance_valid(ProgressionManager):
		ProgressionManager.sync_controlled_body(starting_class_profile, class_level, get_build())


func _apply_player_mutation_multipliers() -> void:
	if stats == null or not is_instance_valid(ProgressionManager):
		return
	ProgressionManager.apply_player_mutations_to_stats(stats, get_build())


## Yeni kart / mutasyon seçildiğinde tüm istatistik ve savaş bonuslarını yeniler.
## Max can artmadıysa mevcut can korunur (asla max canı geçemez).
func refresh_mutation_stats(fill_gained_max_hp: bool = false) -> void:
	if stats == null or not is_instance_valid(health_component):
		return
	_apply_player_mutation_multipliers()
	speed = stats.move_speed
	var new_max: float = stats.get_effective_max_hp()
	health_component.set_max_hp(new_max, fill_gained_max_hp)
	if is_instance_valid(melee_combat_component):
		if starting_class_profile != null:
			melee_combat_component.apply_class_profile(starting_class_profile, class_level)
		if is_instance_valid(ProgressionManager):
			ProgressionManager.apply_player_combat_bonuses(melee_combat_component, starting_class_profile, class_level, get_build(), true)
		melee_combat_component.sync_detection_radius()


## Süre dolmadan hedef tamamlandığında oyuncunun parlamasını açar/kapatır.
func set_evolution_glow(active: bool, glow_color: Color = Color(1.0, 0.88, 0.30, 1.0)) -> void:
	_is_evolution_glowing = active
	_evolution_glow_color = glow_color
	if is_pivot_mode():
		if not active:
			_evolution_glow_time = 0.0
		return
	if active:
		if is_instance_valid(faction_ring):
			faction_ring.play_pulse()
	else:
		_evolution_glow_time = 0.0
		_apply_player_outline()
		if is_instance_valid(faction_ring):
			faction_ring.set_faction_color(faction_color)


func _apply_profile_to_components(profile: UnitClassProfile, p_class_level: int = 1) -> void:
	if profile == null:
		return
	if is_instance_valid(melee_combat_component):
		melee_combat_component.apply_class_profile(profile, p_class_level)
		if is_instance_valid(ProgressionManager):
			ProgressionManager.apply_player_combat_bonuses(melee_combat_component, profile, p_class_level, get_build(), true)
	if is_instance_valid(bounce_animator):
		bounce_animator.apply_class_profile(profile)
	if is_instance_valid(step_dust):
		step_dust.apply_class_profile(profile)


func _exit_tree() -> void:
	if _camera_glide_tween != null and _camera_glide_tween.is_valid():
		_camera_glide_tween.kill()
		_camera_glide_tween = null
	if is_instance_valid(_focus_marker):
		_focus_marker.queue_free()
		_focus_marker = null
	if is_instance_valid(SquadManager):
		if SquadManager.enemy_killed.is_connected(_on_squad_enemy_killed):
			SquadManager.enemy_killed.disconnect(_on_squad_enemy_killed)
		if SquadManager.unit_unregistered.is_connected(_on_squad_unit_unregistered):
			SquadManager.unit_unregistered.disconnect(_on_squad_unit_unregistered)
		if SquadManager.unit_converted.is_connected(_on_squad_unit_converted):
			SquadManager.unit_converted.disconnect(_on_squad_unit_converted)
		if SquadManager.focused_target_changed.is_connected(_on_focused_target_changed):
			SquadManager.focused_target_changed.disconnect(_on_focused_target_changed)
		if SquadManager.match_state_changed.is_connected(_on_focus_match_state_changed):
			SquadManager.match_state_changed.disconnect(_on_focus_match_state_changed)
		SquadManager.clear_focused_target(faction_id)
		SquadManager.unregister_leader(faction_id, self)


func _setup_focus_command() -> void:
	if is_instance_valid(SquadManager):
		SquadManager.set_focus_leash_bonus(faction_id, focus_leash_bonus)
		if not SquadManager.focused_target_changed.is_connected(_on_focused_target_changed):
			SquadManager.focused_target_changed.connect(_on_focused_target_changed)
		if not SquadManager.match_state_changed.is_connected(_on_focus_match_state_changed):
			SquadManager.match_state_changed.connect(_on_focus_match_state_changed)

	_focus_marker = FocusTargetMarker.new()
	_focus_marker.name = "FocusTargetMarker"
	var parent_node: Node = get_parent()
	if parent_node != null:
		parent_node.call_deferred("add_child", _focus_marker)
	else:
		add_child(_focus_marker)


func _unhandled_input(event: InputEvent) -> void:
	if is_game_over or _is_transferring_leader or not SquadManager.is_gameplay_active():
		return

	if _is_switch_control_event(event):
		if event.is_echo():
			return
		if event.is_pressed():
			_q_held = true
			_q_hold_timer = 0.0
			_q_hold_triggered = false
		else:
			_handle_q_released()
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		return

	if not enable_mouse_focus_command:
		return
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if _is_pointer_over_ui():
		if not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_is_focus_drag_held = false
		return

	if mb.button_index == MOUSE_BUTTON_LEFT:
		_is_focus_drag_held = mb.pressed
		if mb.pressed:
			_try_pick_focus_target(mb.position)
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		_is_focus_drag_held = false
		SquadManager.clear_focused_target(faction_id)


func _process(delta: float) -> void:
	_tick_switch_control_hold(delta)

	if _is_evolution_glowing and not is_game_over and not is_pivot_mode():
		_evolution_glow_time += delta * 6.0
		var pulse: float = 0.5 + 0.5 * sin(_evolution_glow_time)
		if sprite is SpriteOutlineSync:
			var outline_sync: SpriteOutlineSync = sprite as SpriteOutlineSync
			outline_sync.set_outline_color(player_outline_color.lerp(_evolution_glow_color, 0.65 + pulse * 0.35))
			outline_sync.set_outline_width(player_outline_width + 0.10 + pulse * 0.15)
			outline_sync.sync_outline()
		if is_instance_valid(faction_ring):
			faction_ring.set_faction_color(faction_color.lerp(_evolution_glow_color, 0.45 + pulse * 0.45))

	if not enable_mouse_focus_command:
		_is_focus_drag_held = false
		if SquadManager.get_focused_target(faction_id) != null:
			SquadManager.clear_focused_target(faction_id)
		return

	if is_game_over or not SquadManager.is_gameplay_active():
		_is_focus_drag_held = false
		return

	SquadManager.set_focus_leash_bonus(faction_id, focus_leash_bonus)

	if _is_focus_drag_held:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_is_focus_drag_held = false
		elif not _is_pointer_over_ui():
			var vp: Viewport = get_viewport()
			if vp != null:
				_try_pick_focus_target(vp.get_mouse_position())

	var current_focus: Node3D = SquadManager.get_focused_target(faction_id)
	if current_focus != null:
		var diff: Vector3 = current_focus.global_position - global_position
		diff.y = 0.0
		if diff.length_squared() > focus_max_distance_from_player * focus_max_distance_from_player:
			SquadManager.clear_focused_target(faction_id)


func _is_pointer_over_ui() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	return vp.gui_get_hovered_control() != null


func _try_pick_focus_target(screen_pos: Vector2) -> void:
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else camera_3d
	if not is_instance_valid(cam):
		return

	var ray_origin: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = cam.project_ray_normal(screen_pos)
	if ray_dir.length_squared() < 0.0001:
		return
	ray_dir = ray_dir.normalized()

	var world: World3D = get_world_3d()
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state if world != null else null

	# 1. Doğrudan birim (layer 2) 3D raycast kontrolü
	if space_state != null:
		var unit_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			ray_origin,
			ray_origin + ray_dir * 200.0,
			2
		)
		unit_query.exclude = [get_rid()]
		var unit_hit: Dictionary = space_state.intersect_ray(unit_query)
		if not unit_hit.is_empty():
			var collider: Node3D = unit_hit.get("collider") as Node3D
			if _is_valid_focus_enemy(collider):
				SquadManager.set_focused_target(faction_id, collider)
				return

	# 2. Zemin kesişimi (layer 1 raycast veya yatay düzlem fallback)
	var has_ground_point: bool = false
	var ground_point: Vector3 = Vector3.ZERO
	if space_state != null:
		var world_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			ray_origin,
			ray_origin + ray_dir * 200.0,
			1
		)
		var world_hit: Dictionary = space_state.intersect_ray(world_query)
		if not world_hit.is_empty():
			ground_point = world_hit.get("position") as Vector3
			has_ground_point = true

	if not has_ground_point:
		var ground_plane := Plane(Vector3.UP, global_position.y - 0.45)
		var plane_hit: Variant = ground_plane.intersects_ray(ray_origin, ray_dir)
		if plane_hit is Vector3:
			ground_point = plane_hit as Vector3
			has_ground_point = true

	# 3. Zemin kesişimi etrafında focus_pick_radius toleransıyla en yakın canlı düşmanı seç
	var radius: float = maxf(0.25, focus_pick_radius)
	var radius_sq: float = radius * radius
	var best_enemy: Node3D = null
	var best_score_sq: float = radius_sq

	for cand: Node3D in SquadManager.get_all_combatants_cached():
		if not _is_valid_focus_enemy(cand):
			continue

		var candidate_dist_sq: float = INF
		if has_ground_point:
			var dx: float = cand.global_position.x - ground_point.x
			var dz: float = cand.global_position.z - ground_point.z
			candidate_dist_sq = dx * dx + dz * dz

		# İzometrik piksel sprite merkezi için ışına dik mesafeyi de değerlendir
		var sprite_center: Vector3 = cand.global_position + Vector3(0.0, 0.55, 0.0)
		var to_sprite: Vector3 = sprite_center - ray_origin
		var proj: float = to_sprite.dot(ray_dir)
		if proj > 0.0:
			var closest_on_ray: Vector3 = ray_origin + ray_dir * proj
			var ray_dist_sq: float = sprite_center.distance_squared_to(closest_on_ray)
			candidate_dist_sq = minf(candidate_dist_sq, ray_dist_sq)

		if candidate_dist_sq <= best_score_sq:
			best_score_sq = candidate_dist_sq
			best_enemy = cand

	if best_enemy != null:
		SquadManager.set_focused_target(faction_id, best_enemy)


func _is_valid_focus_enemy(node: Node3D) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion() or node == self:
		return false
	var h: HealthComponent = SquadManager.get_unit_health(node)
	if h == null or h.is_dead:
		return false
	return h.faction_id != faction_id


func _on_squad_enemy_killed(_victim: Node3D, old_faction_id: int, killer_faction_id: int, _was_recruited: bool) -> void:
	if is_game_over or killer_faction_id != faction_id or old_faction_id == faction_id:
		return
	if starting_class_profile != null and starting_class_profile.class_type == UnitClassProfile.UnitClassType.KING:
		if is_instance_valid(melee_combat_component):
			melee_combat_component.play_recruit_pose(0.45)
		if is_instance_valid(faction_ring):
			faction_ring.play_pulse()


func _on_focused_target_changed(changed_faction_id: int, new_target: Node3D) -> void:
	if changed_faction_id != faction_id:
		return
	if is_instance_valid(_focus_marker):
		_focus_marker.set_target(new_target)


func _on_focus_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state != SquadManager.MatchState.PLAYING:
		_is_focus_drag_held = false
		SquadManager.clear_focused_target(faction_id)


func is_pivot_mode() -> bool:
	return control_mode == ControlMode.PIVOT


func get_display_name() -> String:
	return player_display_name if not player_display_name.strip_edges().is_empty() else UnitNameGenerator.DEFAULT_PLAYER_NAME


## Şu an kontrol edilen bedenin (devralınan askerin) adı; yoksa oyuncu adı.
func get_controlled_body_name() -> String:
	return _carried_unit_name if not _carried_unit_name.is_empty() else get_display_name()


func get_faction_id() -> int:
	return faction_id


func get_power_weight() -> float:
	if starting_class_profile != null:
		return starting_class_profile.power_weight * (1.0 + 0.12 * float(class_level - 1))
	return 1.2


func get_body_index() -> int:
	if is_instance_valid(body_visual):
		return body_visual.get_body_index()
	return body_index


func set_body_index(index: int) -> void:
	body_index = index
	if is_instance_valid(body_visual):
		body_visual.set_body_index(index)
		body_index = body_visual.get_body_index()


func set_facing_dir(dir_xz: Vector3) -> void:
	var flat: Vector3 = Vector3(dir_xz.x, 0.0, dir_xz.z)
	if flat.length_squared() < 0.0001:
		return
	facing_dir = flat.normalized()
	if is_instance_valid(body_visual):
		body_visual.set_facing_dir(facing_dir)
	if is_instance_valid(melee_combat_component):
		melee_combat_component.set_facing_dir(facing_dir)
	if is_instance_valid(facing_indicator):
		facing_indicator.set_facing_direction(facing_dir)


func apply_knockback_impulse(impulse: Vector3) -> void:
	_knockback_velocity = Vector3(impulse.x, 0.0, impulse.z)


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
	if is_instance_valid(faction_ring):
		faction_ring.play_pulse()
	if is_instance_valid(step_dust):
		step_dust.trigger_dust(1.25)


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
					CombatEffects.spawn_ultra_instinct_dodge(scene_root, global_position, _dodge_start_pos, body_visual.get_sprite(), true)
					body_visual.play_dodge_feedback()
				if is_instance_valid(step_dust):
					step_dust.trigger_dust(1.0)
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


func trigger_camera_shake(intensity: float = 0.11, duration: float = 0.08, punch_dir: Vector3 = Vector3.ZERO) -> void:
	if not SquadManager.is_gameplay_active():
		return
	var rig: CameraRig = camera_pivot_y as CameraRig
	if rig != null:
		rig.add_screen_shake(intensity, duration, punch_dir)


func _physics_process(delta: float) -> void:
	if _is_transferring_leader:
		_tick_leader_transfer(delta)
		return

	# Yerçekimi (INTRO ve GAME_OVER dahil her zaman blok yüzeyine otursun)
	if not is_on_floor():
		velocity.y -= gravity * delta

	if is_game_over or not SquadManager.is_gameplay_active():
		_cancel_class_ability()
		melee_combat_component.set_manual_blocking(false)
		velocity.x = move_toward(velocity.x, 0.0, speed)
		velocity.z = move_toward(velocity.z, 0.0, speed)
		move_and_slide()
		return

	# Girdi alma (WASD)
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	# Hareket yönünü kameranın yatay (Y) açısına göre çevir
	var direction: Vector3 = (camera_pivot_y.global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	direction.y = 0.0

	if is_pivot_mode():
		melee_combat_component.set_manual_blocking(false)
		var pivot_speed: float = speed * stats.move_speed_multiplier * pivot_move_speed_multiplier
		if direction != Vector3.ZERO:
			set_facing_dir(direction)
			velocity.x = direction.x * pivot_speed
			velocity.z = direction.z * pivot_speed
		else:
			velocity.x = move_toward(velocity.x, 0.0, pivot_speed)
			velocity.z = move_toward(velocity.z, 0.0, pivot_speed)
		move_and_slide()
		return

	# Otomatik sınıf yeteneği: Medium hücum, Large buldozer, King ferman (Small zaten otomatik dodge atar).
	if is_instance_valid(class_ability):
		if class_ability.try_auto_activate():
			_dodge_phase = 0
			_knockback_velocity = Vector3.ZERO
		if class_ability.is_driving_movement():
			melee_combat_component.set_manual_blocking(false)
			var drive_vel: Vector3 = class_ability.tick_drive(delta)
			velocity.x = drive_vel.x
			velocity.z = drive_vel.z
			move_and_slide()
			class_ability.post_move()
			return

	# İsteğe bağlı manuel blok (Shift)
	var manual_block_held: bool = InputMap.has_action("block") and Input.is_action_pressed("block")
	melee_combat_component.set_manual_blocking(manual_block_held)

	var effective_speed: float = speed * stats.move_speed_multiplier
	_tick_bone_fracture(delta)
	if _is_bone_fractured:
		effective_speed *= bone_fracture_speed_multiplier
	if melee_combat_component.is_manual_blocking:
		effective_speed *= 0.55

	_knockback_velocity = _knockback_velocity.move_toward(Vector3.ZERO, knockback_decay * delta)

	if _tick_dodge_boomerang(delta):
		pass
	elif melee_combat_component.is_in_hitstop():
		velocity.x = _knockback_velocity.x
		velocity.z = _knockback_velocity.z
	elif direction != Vector3.ZERO:
		if not melee_combat_component.is_facing_locked():
			set_facing_dir(direction)
		velocity.x = direction.x * effective_speed + _knockback_velocity.x
		velocity.z = direction.z * effective_speed + _knockback_velocity.z
	else:
		velocity.x = move_toward(velocity.x, _knockback_velocity.x, effective_speed)
		velocity.z = move_toward(velocity.z, _knockback_velocity.z, effective_speed)

	move_and_slide()


## Adım sesi (SoundLibrary > Yürüme - Oyuncu).
func _on_step_landed_sfx(strength: float) -> void:
	if is_game_over or not is_instance_valid(AudioManager):
		return
	AudioManager.play_footstep(global_position, true, strength)


func _on_damaged(amount: float, _current_hp: float, _max_hp: float) -> void:
	_record_damage_event(amount, health_component.last_attacker)
	if is_pivot_mode():
		return
	_try_bone_fracture(amount)
	if melee_combat_component.last_melee_feedback_frame != Engine.get_physics_frames():
		body_visual.play_hit_flash()


func _on_health_changed(current_hp: float, max_hp: float) -> void:
	health_bar_3d.update_health(current_hp, max_hp)
	if _is_bone_fractured and bone_fracture_heals_on_full_hp and max_hp > 0.0 and current_hp >= max_hp - 0.01:
		_heal_bone_fracture(true)


# --- Kemik Kırılması -------------------------------------------------------------

func is_bone_fractured() -> bool:
	return _is_bone_fractured


func _try_bone_fracture(amount: float) -> void:
	if not enable_bone_fracture or _is_bone_fractured or amount <= 0.0 or is_game_over:
		return
	if health_component.current_hp <= 0.0:
		return
	if randf() * 100.0 >= bone_fracture_chance_pct:
		return
	_is_bone_fractured = true
	_bone_fracture_timer = bone_fracture_duration
	_bone_fracture_anim_t = 0.0
	_ensure_bone_fracture_sprite()
	if is_instance_valid(_bone_fracture_sprite):
		_bone_fracture_sprite.visible = true
	var parent_node: Node = get_parent()
	if parent_node != null:
		FloatingText3D.spawn(parent_node, global_position + Vector3(0.0, 2.0, 0.0), "KEMİK KIRILDI!", Color(1.0, 0.35, 0.3, 1.0), 40, 1.0, 1.1)
	ProceduralSfx.play_at(ProceduralSfx.get_wood_crack(false), global_position, -2.0, 0.1)


func _heal_bone_fracture(show_feedback: bool) -> void:
	if not _is_bone_fractured:
		return
	_is_bone_fractured = false
	_bone_fracture_timer = 0.0
	if is_instance_valid(_bone_fracture_sprite):
		_bone_fracture_sprite.visible = false
	if show_feedback and is_inside_tree() and get_parent() != null:
		FloatingText3D.spawn(get_parent(), global_position + Vector3(0.0, 2.0, 0.0), "İYİLEŞTİ", Color(0.45, 1.0, 0.5, 1.0), 34, 0.9, 0.9)


func _tick_bone_fracture(delta: float) -> void:
	if not _is_bone_fractured:
		return
	if bone_fracture_duration > 0.0:
		_bone_fracture_timer -= delta
		if _bone_fracture_timer <= 0.0:
			_heal_bone_fracture(true)
			return
	# Kafanın üstündeki kırık kemik ikonu hafifçe nabız atar.
	if is_instance_valid(_bone_fracture_sprite):
		_bone_fracture_anim_t += delta
		var s: float = 1.0 + sin(_bone_fracture_anim_t * 6.0) * 0.12
		_bone_fracture_sprite.scale = Vector3(s, s, s)


func _ensure_bone_fracture_sprite() -> void:
	if is_instance_valid(_bone_fracture_sprite) or bone_fracture_icon == null:
		return
	_bone_fracture_sprite = Sprite3D.new()
	_bone_fracture_sprite.name = "BoneFractureIcon"
	_bone_fracture_sprite.texture = bone_fracture_icon
	_bone_fracture_sprite.pixel_size = 0.045
	_bone_fracture_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bone_fracture_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_bone_fracture_sprite.no_depth_test = true
	_bone_fracture_sprite.render_priority = 10
	_bone_fracture_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bone_fracture_sprite.layers = 2
	_bone_fracture_sprite.visible = false
	add_child(_bone_fracture_sprite)
	_bone_fracture_sprite.position = Vector3(0.0, 2.45, 0.0)


func _on_died(_victim: Node3D, killer: Node3D, _killer_faction_id: int) -> void:
	if _is_transferring_leader or is_pivot_mode():
		return
	# Deathcam mevcut kamera size'ını baz aldığı için hissetme yakınlaşması önce anında geri alınır.
	if is_instance_valid(sense_focus):
		sense_focus.cancel_sense_immediately()

	# Oyuncunun safına kattığı başka adamları varsa kontrol en yakın askere smooth animasyonla geçer.
	var successor: Node3D = SquadManager.get_nearest_squad_member(faction_id, global_position, self)
	if is_instance_valid(successor):
		_play_transfer_death_beat(killer)
		_start_leader_transfer(successor)
		return

	_trigger_game_over(killer)


# --- Ölüm Analizi / Deathcam ---------------------------------------------------

func _record_damage_event(amount: float, attacker: Node3D) -> void:
	var now: int = Time.get_ticks_msec()
	var attacker_id: int = attacker.get_instance_id() if is_instance_valid(attacker) else 0
	_damage_log.append({"t": now, "amount": amount, "attacker_id": attacker_id})
	_prune_damage_log(now)


func _prune_damage_log(now_msec: int) -> void:
	var cutoff: int = now_msec - int(death_burst_window * 1000.0)
	while not _damage_log.is_empty() and int(_damage_log[0]["t"]) < cutoff:
		_damage_log.pop_front()


## Son anlardaki hasarı analiz eder: kaç saldırgan, ne kadar hasar, tek atma mı?
func _build_death_report(killer: Node3D) -> Dictionary:
	_prune_damage_log(Time.get_ticks_msec())
	var total: float = 0.0
	var biggest_hit: float = 0.0
	var attacker_ids: Dictionary = {}
	for entry: Dictionary in _damage_log:
		var amount: float = float(entry["amount"])
		total += amount
		biggest_hit = maxf(biggest_hit, amount)
		var id: int = int(entry["attacker_id"])
		if id != 0:
			attacker_ids[id] = true
	if is_instance_valid(killer):
		attacker_ids[killer.get_instance_id()] = true

	var max_hp: float = maxf(0.1, health_component.max_hp)
	var is_burst: bool = total >= max_hp * death_burst_damage_ratio or biggest_hit >= max_hp * death_one_shot_hit_ratio
	return {
		"is_burst": is_burst,
		"burst_damage": total,
		"attacker_count": maxi(1, attacker_ids.size()),
		"window": death_burst_window,
		"army_wiped": false,
	}


## Asker devri olan ölümlerde de ölüm anı hissedilsin: kısa freeze + sarsıntı (tek atmada daha uzun).
func _play_transfer_death_beat(killer: Node3D) -> void:
	var report: Dictionary = _build_death_report(killer)
	_damage_log.clear()
	var is_burst: bool = bool(report["is_burst"])
	var beat: float = transfer_burst_death_beat_duration if is_burst else transfer_death_beat_duration
	if beat > 0.001 and is_instance_valid(HitFeedbackController.instance):
		HitFeedbackController.instance.trigger_hit_stop(0.03 if is_burst else 0.06, beat)
	var punch: Vector3 = Vector3.ZERO
	if is_instance_valid(killer):
		punch = global_position - killer.global_position
		punch.y = 0.0
	trigger_camera_shake(0.30 if is_burst else 0.18, 0.22, punch)


func _start_death_cam(killer: Node3D, report: Dictionary) -> void:
	var rig: CameraRig = camera_pivot_y as CameraRig
	if not enable_death_cam:
		if rig != null:
			rig.set_input_enabled(false)
		return
	DeathCamController.abort_active()
	var dc := DeathCamController.new()
	dc.name = "DeathCam"
	var host: Node = get_tree().current_scene if get_tree() != null else null
	if host == null:
		host = get_parent()
	host.add_child(dc)
	dc.play(global_position, killer, rig, report)


func _trigger_game_over(killer: Node3D = null) -> void:
	if is_game_over:
		return
	# Hiç asker kalmadıysa Game Over -> yeniden başlatıldığında Small Lv.1'den en baştan başlar.
	set_evolution_glow(false)
	_cancel_class_ability()
	is_game_over = true
	_q_held = false
	_q_hold_timer = 0.0
	_q_hold_triggered = false
	SquadManager.set_match_state(SquadManager.MatchState.GAME_OVER)
	HitFeedbackController.reset_all()
	melee_combat_component.enabled = false
	melee_combat_component.set_manual_blocking(false)
	if is_instance_valid(bounce_animator):
		bounce_animator.set_enabled(false)
	velocity = Vector3.ZERO
	_knockback_velocity = Vector3.ZERO
	health_bar_3d.visible = false
	facing_indicator.visible = false
	if not is_pivot_mode():
		var hit_dir: Vector3 = Vector3.ZERO
		if is_instance_valid(killer):
			hit_dir = global_position - killer.global_position
			hit_dir.y = 0.0
		var scene_root: Node = get_tree().current_scene if get_tree() != null else get_parent()
		var did_explode: bool = false
		if scene_root != null and is_instance_valid(body_visual):
			did_explode = CombatEffects.spawn_enemy_dismemberment(
				scene_root,
				body_visual.get_sprite(),
				hit_dir,
				body_visual.get_base_tint(),
				14.0,
				1.8
			)
		if did_explode:
			if is_instance_valid(body_visual):
				var visual_sprite: Sprite3D = body_visual.get_sprite()
				if is_instance_valid(visual_sprite):
					visual_sprite.visible = false
		else:
			body_visual.set_game_over_visual()
	if is_instance_valid(AudioManager) and AudioManager.has_method("play_player_death"):
		AudioManager.call("play_player_death")
	# Deathcam: öldüren düşmanın yumruğu çok güçlü duyulsun, ölüm hissedilsin.
	if is_instance_valid(AudioManager) and not is_pivot_mode():
		AudioManager.play_killing_blow(killer)
	var report: Dictionary = _build_death_report(killer)
	if is_pivot_mode():
		report["army_wiped"] = true
		report["is_burst"] = false
	_damage_log.clear()
	_start_death_cam(killer, report)
	print("GAME OVER")
	game_over.emit()


func _start_leader_transfer(successor: Node3D) -> void:
	_cancel_class_ability()
	_is_transferring_leader = true
	_transfer_successor = successor
	_transfer_start_pos = global_position
	_transfer_target_pos = successor.global_position
	_transfer_elapsed = 0.0
	var dist: float = _transfer_start_pos.distance_to(_transfer_target_pos)
	_transfer_duration = clampf(maxf(transfer_transition_duration, dist / 16.0), 0.25, 0.85)

	velocity = Vector3.ZERO
	_knockback_velocity = Vector3.ZERO
	_dodge_phase = 0

	if is_instance_valid(melee_combat_component):
		melee_combat_component.enabled = false
		melee_combat_component.set_manual_blocking(false)
	if is_instance_valid(bounce_animator):
		bounce_animator.reset_state()

	# Geçiş boyunca hem oyuncu hem hedef asker hasar almasın
	health_component.reset_health()
	health_component.set_invulnerable(_transfer_duration + transfer_invulnerability_time)
	var succ_health: HealthComponent = SquadManager.get_unit_health(successor)
	if is_instance_valid(succ_health):
		succ_health.set_invulnerable(_transfer_duration + 0.25)

	# Eski gövdeyi gizle, yerine ruh/liderlik küresi uçsun
	sprite.visible = false
	faction_ring.visible = false
	facing_indicator.visible = false
	health_bar_3d.visible = false
	if is_instance_valid(step_dust):
		step_dust.trigger_dust(1.1)
	_spawn_transfer_orb()


func _tick_leader_transfer(delta: float) -> void:
	if is_instance_valid(_transfer_successor) and not _transfer_successor.is_queued_for_deletion():
		_transfer_target_pos = _transfer_successor.global_position

	_transfer_elapsed += delta
	var t: float = clampf(_transfer_elapsed / maxf(0.01, _transfer_duration), 0.0, 1.0)
	# Smoothstep (cubic ease-in-out)
	var eased: float = t * t * (3.0 - 2.0 * t)

	global_position = _transfer_start_pos.lerp(_transfer_target_pos, eased)

	if is_instance_valid(_transfer_orb):
		var arc_height: float = sin(t * PI) * 1.15
		_transfer_orb.position = Vector3(0.0, 0.65 + arc_height, 0.0)
		var pulse: float = 0.85 + sin(t * PI) * 0.45
		_transfer_orb.scale = Vector3.ONE * pulse

	if t >= 1.0:
		_finish_leader_transfer()


func _finish_leader_transfer() -> void:
	if is_instance_valid(_transfer_orb):
		_transfer_orb.queue_free()
		_transfer_orb = null

	# Ana karakter yok: kontrol, halefin kendi bedenine (sınıf, seviye, can, kartlar) geçer.
	var adopted_successor: bool = false
	if is_instance_valid(_transfer_successor) and not _transfer_successor.is_queued_for_deletion():
		_transfer_target_pos = _transfer_successor.global_position
		_adopt_unit_as_player(_transfer_successor)
		adopted_successor = true
	_transfer_successor = null

	global_position = _transfer_target_pos
	velocity = Vector3.ZERO
	_knockback_velocity = Vector3.ZERO
	_is_transferring_leader = false

	sprite.visible = true
	faction_ring.visible = true
	facing_indicator.visible = show_facing_indicator
	health_bar_3d.visible = true

	if is_instance_valid(melee_combat_component):
		melee_combat_component.enabled = true
	if is_instance_valid(bounce_animator):
		bounce_animator.reset_state()

	if not adopted_successor:
		health_component.reset_health()
	health_component.set_invulnerable(transfer_invulnerability_time)
	body_visual.set_pose(BodyVisualComponent.Pose.IDLE)
	body_visual.play_transfer_pop(faction_color)
	faction_ring.play_pulse()
	if is_instance_valid(step_dust):
		step_dust.trigger_dust(1.25)

	var remaining: int = SquadManager.get_faction_members(faction_id).size()
	print("Lider devredildi! Kalan asker: %d" % remaining)
	leader_transferred.emit(_transfer_target_pos, remaining)


func _spawn_transfer_orb() -> void:
	if is_instance_valid(_transfer_orb):
		_transfer_orb.queue_free()
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.28
	sphere.height = 0.56
	sphere.radial_segments = 16
	sphere.rings = 10
	orb.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = faction_color.lightened(0.35)
	mat.emission_enabled = true
	mat.emission = faction_color
	mat.emission_energy_multiplier = 2.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.92
	orb.material_override = mat

	add_child(orb)
	orb.position = Vector3(0.0, 0.65, 0.0)
	_transfer_orb = orb


# --- Kontrol Modu (Pivot <-> Bireysel) ve Q ile Asker Değiştirme --------------

func _is_switch_control_event(event: InputEvent) -> bool:
	if InputMap.has_action("switch_control"):
		return event.is_action("switch_control")
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		return key_ev.physical_keycode == KEY_Q or key_ev.keycode == KEY_Q
	return false


func _is_switch_control_pressed() -> bool:
	if InputMap.has_action("switch_control"):
		return Input.is_action_pressed("switch_control")
	return Input.is_key_pressed(KEY_Q)


func _tick_switch_control_hold(delta: float) -> void:
	if is_game_over or _is_transferring_leader or not SquadManager.is_gameplay_active():
		_q_held = false
		_q_hold_timer = 0.0
		_q_hold_triggered = false
		return

	if not _q_held:
		return

	if not _is_switch_control_pressed():
		_handle_q_released()
		return

	if not _q_hold_triggered:
		_q_hold_timer += delta
		if _q_hold_timer >= mode_switch_hold_duration:
			_q_hold_triggered = true
			_toggle_control_mode()


func _handle_q_released() -> void:
	var should_tap_swap: bool = _q_held and not _q_hold_triggered and control_mode == ControlMode.INDIVIDUAL
	_q_held = false
	_q_hold_timer = 0.0
	_q_hold_triggered = false
	if should_tap_swap and not is_game_over and not _is_transferring_leader and SquadManager.is_gameplay_active():
		_try_swap_to_next_squad_member()


func _toggle_control_mode() -> void:
	if control_mode == ControlMode.INDIVIDUAL:
		_enter_pivot_mode()
	else:
		_exit_pivot_mode()


func _enter_pivot_mode() -> void:
	if is_pivot_mode() or is_game_over or _is_transferring_leader:
		return

	_cancel_class_ability()
	_is_switching_control = true
	_spawn_follower_from_current_body()

	control_mode = ControlMode.PIVOT
	_dodge_phase = 0
	_knockback_velocity = Vector3.ZERO
	_recent_swap_unit_ids.clear()
	_apply_pivot_visual_and_combat_state()

	SquadManager.clear_attack_slots_targeting(self)
	SquadManager.mark_combatants_dirty()
	_sync_controlled_body()
	_is_switching_control = false
	control_mode_changed.emit(true)


func _apply_pivot_visual_and_combat_state() -> void:
	collision_layer = 0
	if is_instance_valid(melee_combat_component):
		melee_combat_component.enabled = false
		melee_combat_component.set_manual_blocking(false)
	if is_instance_valid(bounce_animator):
		bounce_animator.set_enabled(false)
		bounce_animator.reset_state()
	if is_instance_valid(sprite):
		sprite.visible = false
	if is_instance_valid(faction_ring):
		faction_ring.visible = false
	if is_instance_valid(facing_indicator):
		facing_indicator.visible = false
	if is_instance_valid(health_bar_3d):
		health_bar_3d.visible = false


func _exit_pivot_mode() -> void:
	if not is_pivot_mode() or is_game_over or _is_transferring_leader:
		return

	var target_unit: Node3D = SquadManager.get_nearest_squad_member(faction_id, global_position, self)
	if not is_instance_valid(target_unit):
		return

	_is_switching_control = true
	var old_cam_pos: Vector3 = camera_pivot_y.global_position if is_instance_valid(camera_pivot_y) else global_position

	control_mode = ControlMode.INDIVIDUAL
	_adopt_unit_as_player(target_unit)

	collision_layer = _default_collision_layer
	if is_instance_valid(sprite):
		sprite.visible = true
	if is_instance_valid(faction_ring):
		faction_ring.visible = true
	if is_instance_valid(facing_indicator):
		facing_indicator.visible = show_facing_indicator
	if is_instance_valid(health_bar_3d):
		health_bar_3d.visible = true
	if is_instance_valid(melee_combat_component):
		melee_combat_component.enabled = true
	if is_instance_valid(bounce_animator):
		bounce_animator.set_enabled(true)
		bounce_animator.reset_state()

	SquadManager.mark_combatants_dirty()
	_start_camera_glide(old_cam_pos)
	body_visual.play_transfer_pop(faction_color)
	faction_ring.play_pulse()
	if is_instance_valid(step_dust):
		step_dust.trigger_dust(1.1)

	_is_switching_control = false
	control_mode_changed.emit(false)


func _try_swap_to_next_squad_member() -> void:
	if is_pivot_mode() or is_game_over or _is_transferring_leader:
		return

	var target_unit: Node3D = _pick_next_swap_target()
	if not is_instance_valid(target_unit):
		return

	_is_switching_control = true
	var old_cam_pos: Vector3 = camera_pivot_y.global_position if is_instance_valid(camera_pivot_y) else global_position

	var spawned_old_self: Unit = _spawn_follower_from_current_body()
	if is_instance_valid(spawned_old_self):
		_recent_swap_unit_ids.append(spawned_old_self.get_instance_id())

	_adopt_unit_as_player(target_unit)
	SquadManager.clear_attack_slots_targeting(self)
	SquadManager.mark_combatants_dirty()

	_start_camera_glide(old_cam_pos)
	body_visual.play_transfer_pop(faction_color)
	faction_ring.play_pulse()
	if is_instance_valid(step_dust):
		step_dust.trigger_dust(1.1)

	_is_switching_control = false


func _pick_next_swap_target() -> Node3D:
	var members: Array[Node3D] = SquadManager.get_faction_members(faction_id)
	var alive_members: Array[Node3D] = []
	for member: Node3D in members:
		if not is_instance_valid(member) or member.is_queued_for_deletion() or member == self:
			continue
		var h: HealthComponent = SquadManager.get_unit_health(member)
		if h != null and h.is_dead:
			continue
		alive_members.append(member)

	if alive_members.is_empty():
		_recent_swap_unit_ids.clear()
		return null

	var unvisited: Array[Node3D] = []
	for member: Node3D in alive_members:
		if not _recent_swap_unit_ids.has(member.get_instance_id()):
			unvisited.append(member)

	var pool: Array[Node3D] = unvisited
	if pool.is_empty():
		var last_id: int = _recent_swap_unit_ids[-1] if not _recent_swap_unit_ids.is_empty() else -1
		_recent_swap_unit_ids.clear()
		for member: Node3D in alive_members:
			if alive_members.size() > 1 and member.get_instance_id() == last_id:
				continue
			pool.append(member)
		if pool.is_empty():
			pool = alive_members

	var best: Node3D = null
	var best_dist_sq: float = INF
	for cand: Node3D in pool:
		var diff: Vector3 = cand.global_position - global_position
		diff.y = 0.0
		var dist_sq: float = diff.length_squared()
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best = cand

	return best


func _spawn_follower_from_current_body() -> Unit:
	var scene_to_spawn: PackedScene = unit_scene if unit_scene != null else DEFAULT_UNIT_SCENE
	if scene_to_spawn == null:
		return null

	var spawned: Unit = scene_to_spawn.instantiate() as Unit
	if spawned == null:
		return null

	spawned.faction_id = faction_id
	spawned.is_faction_leader = false
	spawned.class_profile = starting_class_profile
	spawned.class_level = class_level
	spawned.body_index = get_body_index()
	# Bedenin kartları askere geri döner; Player yeni bedeni devralana kadar boş build taşır.
	spawned.build = get_build()
	build = UnitBuild.new()
	if not _carried_unit_name.is_empty():
		spawned.unit_display_name = _carried_unit_name
		_carried_unit_name = ""

	var parent_node: Node = get_parent()
	if parent_node == null:
		spawned.queue_free()
		return null

	var preserved_hp_ratio: float = health_component.get_health_ratio() if is_instance_valid(health_component) else 1.0
	var spawn_pos: Vector3 = global_position
	var spawn_facing: Vector3 = facing_dir

	parent_node.add_child(spawned)
	spawned.global_position = spawn_pos
	spawned.set_facing_dir(spawn_facing)

	if is_instance_valid(spawned.health_component):
		var preserved_hp: float = clampf(spawned.health_component.max_hp * preserved_hp_ratio, 0.1, spawned.health_component.max_hp)
		spawned.health_component.current_hp = preserved_hp
		spawned.health_component.health_changed.emit(preserved_hp, spawned.health_component.max_hp)
		spawned.health_component.set_invulnerable(0.25)

	return spawned


func _adopt_unit_as_player(target_unit: Node3D) -> void:
	_cancel_class_ability()
	_heal_bone_fracture(false)  # Kırık eski bedende kalır; yeni beden sağlam gelir.
	var target_pos: Vector3 = target_unit.global_position
	var target_facing: Vector3 = facing_dir
	if target_unit.get("facing_dir") is Vector3:
		var tf: Vector3 = target_unit.get("facing_dir") as Vector3
		if tf.length_squared() > 0.001:
			target_facing = tf.normalized()

	var target_profile: UnitClassProfile = starting_class_profile
	if target_unit.has_method("get_class_profile"):
		var p: UnitClassProfile = target_unit.call("get_class_profile") as UnitClassProfile
		if p != null:
			target_profile = p

	var target_level: int = class_level
	if target_unit.has_method("get_class_level"):
		target_level = int(target_unit.call("get_class_level"))

	var target_body_idx: int = get_body_index()
	if target_unit.has_method("get_body_index"):
		target_body_idx = int(target_unit.call("get_body_index"))

	var target_hp_ratio: float = 1.0
	var target_health: HealthComponent = SquadManager.get_unit_health(target_unit)
	if is_instance_valid(target_health):
		target_hp_ratio = target_health.get_health_ratio()

	# Ana karakter yok: devralınan askerin kendi kartları bedenle birlikte gelir.
	var target_build: UnitBuild = null
	if target_unit.has_method("get_build"):
		target_build = target_unit.call("get_build") as UnitBuild
	build = target_build if target_build != null else UnitBuild.new()

	_carried_unit_name = UnitNameGenerator.get_display_name(target_unit)
	if target_unit.has_method("deactivate_for_transfer"):
		target_unit.call("deactivate_for_transfer")
	else:
		SquadManager.unregister_unit(faction_id, target_unit)
		target_unit.queue_free()

	global_position = target_pos
	velocity = Vector3.ZERO
	_knockback_velocity = Vector3.ZERO
	_dodge_phase = 0

	if target_profile != null:
		starting_class_profile = target_profile
		class_level = clampi(target_level, 1, target_profile.get_max_level())
		stats = target_profile.create_unit_stats(class_level)
		_apply_player_mutation_multipliers()
		speed = stats.move_speed
		set_body_index(maxi(0, target_body_idx))
		body_visual.apply_class_animations(target_profile, class_level)
		health_component.initialize(stats.get_effective_max_hp(), faction_id)
		melee_combat_component.setup(self, health_component, stats, body_visual, faction_id)
		_apply_profile_to_components(target_profile, class_level)
		melee_combat_component.pre_attack_windup = 0.0

	var new_hp: float = clampf(health_component.max_hp * target_hp_ratio, 0.1, health_component.max_hp)
	health_component.current_hp = new_hp
	health_component.health_changed.emit(new_hp, health_component.max_hp)
	health_component.set_invulnerable(0.25)

	set_facing_dir(target_facing)
	body_visual.set_pose(BodyVisualComponent.Pose.IDLE)
	health_bar_3d.update_health(health_component.current_hp, health_component.max_hp)
	_apply_player_outline()
	_sync_controlled_body()
	controlled_body_changed.emit()


func _start_camera_glide(old_cam_global_pos: Vector3) -> void:
	if not is_instance_valid(camera_pivot_y):
		return
	if _camera_glide_tween != null and _camera_glide_tween.is_valid():
		_camera_glide_tween.kill()
		_camera_glide_tween = null
	if camera_swap_glide_duration <= 0.001:
		camera_pivot_y.position = Vector3.ZERO
		return
	camera_pivot_y.position = to_local(old_cam_global_pos)
	_camera_glide_tween = create_tween()
	_camera_glide_tween.tween_property(camera_pivot_y, "position", Vector3.ZERO, camera_swap_glide_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_squad_unit_unregistered(unreg_faction_id: int, _unit: Node3D) -> void:
	if unreg_faction_id != faction_id:
		return
	_check_pivot_army_wiped()


func _on_squad_unit_converted(_unit: Node3D, old_faction_id: int, _new_faction_id: int) -> void:
	if old_faction_id != faction_id:
		return
	_check_pivot_army_wiped()


func _check_pivot_army_wiped() -> void:
	if not is_pivot_mode() or _is_switching_control or is_game_over or not SquadManager.is_gameplay_active():
		return
	if SquadManager.get_faction_follower_count(faction_id) <= 0:
		_trigger_game_over()
