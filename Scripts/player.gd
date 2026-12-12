class_name Player
extends CharacterBody3D

signal game_over()
signal leader_transferred(new_position: Vector3, remaining_members: int)

@export var speed: float = 5.2
@export var jump_velocity: float = 4.5
@export var faction_id: int = 1
@export var faction_color: Color = Color(0.2, 0.78, 1.0, 1.0)
@export var starting_class_profile: UnitClassProfile = null
@export_range(1, 5) var class_level: int = 1
@export var body_index: int = 0
@export var stats: UnitStats = null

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

var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
var is_game_over: bool = false
var facing_dir: Vector3 = Vector3.RIGHT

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
var _is_evolution_glowing: bool = false
var _evolution_glow_color: Color = Color(1.0, 0.88, 0.30, 1.0)
var _evolution_glow_time: float = 0.0
var _is_transferring_leader: bool = false
var _transfer_successor: Node3D = null
var _transfer_start_pos: Vector3 = Vector3.ZERO
var _transfer_target_pos: Vector3 = Vector3.ZERO
var _transfer_elapsed: float = 0.0
var _transfer_duration: float = 0.45
var _transfer_orb: MeshInstance3D = null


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
	melee_combat_component.pre_attack_windup = 0.0
	set_facing_dir(facing_dir)

	faction_ring.set_leader_style(true)
	faction_ring.set_faction_color(faction_color)
	facing_indicator.set_indicator_color(faction_color)
	health_bar_3d.set_bar_color(faction_color)
	health_bar_3d.update_health(health_component.current_hp, health_component.max_hp)
	_apply_player_outline()

	_setup_focus_command()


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


func get_class_level() -> int:
	return class_level


func _apply_player_mutation_multipliers() -> void:
	if stats == null or not is_instance_valid(ProgressionManager):
		return
	ProgressionManager.apply_player_mutations_to_stats(stats)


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
		if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("apply_player_combat_bonuses"):
			ProgressionManager.call("apply_player_combat_bonuses", melee_combat_component, starting_class_profile, class_level)
		melee_combat_component.sync_detection_radius()


## Süre dolmadan hedef tamamlandığında oyuncunun parlamasını açar/kapatır.
func set_evolution_glow(active: bool, glow_color: Color = Color(1.0, 0.88, 0.30, 1.0)) -> void:
	_is_evolution_glowing = active
	_evolution_glow_color = glow_color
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
		if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("apply_player_combat_bonuses"):
			ProgressionManager.call("apply_player_combat_bonuses", melee_combat_component, profile, p_class_level)
	if is_instance_valid(bounce_animator):
		bounce_animator.apply_class_profile(profile)
	if is_instance_valid(step_dust):
		step_dust.apply_class_profile(profile)


func _exit_tree() -> void:
	if is_instance_valid(_focus_marker):
		_focus_marker.queue_free()
		_focus_marker = null
	if is_instance_valid(SquadManager):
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
	if not enable_mouse_focus_command or is_game_over or not SquadManager.is_gameplay_active():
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
	if _is_evolution_glowing and not is_game_over:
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


func _on_focused_target_changed(changed_faction_id: int, new_target: Node3D) -> void:
	if changed_faction_id != faction_id:
		return
	if is_instance_valid(_focus_marker):
		_focus_marker.set_target(new_target)


func _on_focus_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state != SquadManager.MatchState.PLAYING:
		_is_focus_drag_held = false
		SquadManager.clear_focused_target(faction_id)


func get_faction_id() -> int:
	return faction_id


func get_power_weight() -> float:
	if starting_class_profile != null:
		return starting_class_profile.power_weight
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
		melee_combat_component.set_manual_blocking(false)
		velocity.x = move_toward(velocity.x, 0.0, speed)
		velocity.z = move_toward(velocity.z, 0.0, speed)
		move_and_slide()
		return

	# Zıplama
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# İsteğe bağlı manuel blok (Shift)
	var manual_block_held: bool = InputMap.has_action("block") and Input.is_action_pressed("block")
	melee_combat_component.set_manual_blocking(manual_block_held)

	# Girdi alma (WASD)
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	# Hareket yönünü kameranın yatay (Y) açısına göre çevir
	var direction: Vector3 = (camera_pivot_y.global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	direction.y = 0.0

	var effective_speed: float = speed * stats.move_speed_multiplier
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


func _on_damaged(_amount: float, _current_hp: float, _max_hp: float) -> void:
	if melee_combat_component.last_melee_feedback_frame != Engine.get_physics_frames():
		body_visual.play_hit_flash()


func _on_health_changed(current_hp: float, max_hp: float) -> void:
	health_bar_3d.update_health(current_hp, max_hp)


func _on_died(_victim: Node3D, _killer: Node3D, _killer_faction_id: int) -> void:
	if _is_transferring_leader:
		return

	# Oyuncunun safına kattığı başka adamları varsa kontrol en yakın askere smooth animasyonla geçer.
	var successor: Node3D = SquadManager.get_nearest_squad_member(faction_id, global_position, self)
	if is_instance_valid(successor):
		_start_leader_transfer(successor)
		return

	# Hiç asker kalmadıysa Game Over -> yeniden başlatıldığında Small Lv.1'den en baştan başlar.
	set_evolution_glow(false)
	is_game_over = true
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
	body_visual.set_game_over_visual()
	if is_instance_valid(AudioManager) and AudioManager.has_method("play_player_death"):
		AudioManager.call("play_player_death")
	var rig: CameraRig = camera_pivot_y as CameraRig
	if rig != null:
		rig.play_death_camera_sequence()
	print("GAME OVER")
	game_over.emit()


func _start_leader_transfer(successor: Node3D) -> void:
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

	if is_instance_valid(_transfer_successor) and not _transfer_successor.is_queued_for_deletion():
		_transfer_target_pos = _transfer_successor.global_position
		if _transfer_successor.has_method("deactivate_for_transfer"):
			_transfer_successor.call("deactivate_for_transfer")
		else:
			SquadManager.unregister_unit(faction_id, _transfer_successor)
			_transfer_successor.queue_free()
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
