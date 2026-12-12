class_name Player
extends CharacterBody3D

signal game_over()
signal leader_transferred(new_position: Vector3, remaining_members: int)

@export var speed: float = 5.2
@export var jump_velocity: float = 4.5
@export var faction_id: int = 1
@export var faction_color: Color = Color(0.2, 0.78, 1.0, 1.0)
@export var starting_class_profile: UnitClassProfile = null
@export var body_index: int = 0
@export var stats: UnitStats = null

@export_group("Savaş ve Geri Bildirim")
@export var show_facing_indicator: bool = true
@export var transfer_adopt_unit_body_index: bool = true
@export var transfer_invulnerability_time: float = 0.55
@export var knockback_decay: float = 16.0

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
@onready var health_bar_3d: HealthBar3D = $HealthBar3D

var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
var is_game_over: bool = false
var facing_dir: Vector3 = Vector3.RIGHT

var _knockback_velocity: Vector3 = Vector3.ZERO


func _ready() -> void:
	var active_profile: UnitClassProfile = starting_class_profile
	if is_instance_valid(ProgressionManager):
		var prog_profile: UnitClassProfile = ProgressionManager.get_active_player_class_profile()
		if prog_profile != null:
			active_profile = prog_profile
	if active_profile == null:
		active_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.NORMAL)

	starting_class_profile = active_profile
	stats = active_profile.create_unit_stats()
	speed = active_profile.move_speed

	if active_profile.class_type == UnitClassProfile.UnitClassType.NORMAL:
		if not active_profile.frame_indices.is_empty():
			if body_index < 0 or not active_profile.frame_indices.has(body_index):
				body_index = active_profile.pick_random_body_index(body_visual.body_count)
		else:
			body_index = maxi(0, body_index)
	else:
		if not active_profile.frame_indices.is_empty():
			body_index = active_profile.pick_random_body_index(body_visual.body_count)
		elif body_index < 0:
			body_index = 0

	body_visual.set_body_index(maxi(0, body_index))
	facing_indicator.show_indicator = show_facing_indicator

	SquadManager.register_leader(faction_id, self, faction_color)

	health_component.initialize(stats.get_effective_max_hp(), faction_id)
	health_component.damaged.connect(_on_damaged)
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	melee_combat_component.setup(self, health_component, stats, body_visual, faction_id)
	_apply_profile_to_components(active_profile)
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


func apply_class_profile(profile: UnitClassProfile) -> void:
	if profile == null:
		return
	starting_class_profile = profile
	stats = profile.create_unit_stats()
	speed = profile.move_speed
	if not profile.frame_indices.is_empty():
		set_body_index(profile.pick_random_body_index(body_visual.body_count))
	health_component.initialize(stats.get_effective_max_hp(), faction_id)
	melee_combat_component.setup(self, health_component, stats, body_visual, faction_id)
	_apply_profile_to_components(profile)
	melee_combat_component.pre_attack_windup = 0.0
	health_bar_3d.update_health(health_component.current_hp, health_component.max_hp)


func _apply_profile_to_components(profile: UnitClassProfile) -> void:
	if profile == null:
		return
	if is_instance_valid(melee_combat_component):
		melee_combat_component.apply_class_profile(profile)
	if is_instance_valid(bounce_animator):
		bounce_animator.apply_class_profile(profile)
	if is_instance_valid(step_dust):
		step_dust.apply_class_profile(profile)


func _exit_tree() -> void:
	if is_instance_valid(SquadManager):
		SquadManager.unregister_leader(faction_id, self)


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


func trigger_camera_shake(intensity: float = 0.11, duration: float = 0.08, punch_dir: Vector3 = Vector3.ZERO) -> void:
	if not SquadManager.is_gameplay_active():
		return
	var rig: CameraRig = camera_pivot_y as CameraRig
	if rig != null:
		rig.add_screen_shake(intensity, duration, punch_dir)


func _physics_process(delta: float) -> void:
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

	if melee_combat_component.is_in_hitstop():
		velocity.x = _knockback_velocity.x
		velocity.z = _knockback_velocity.z
	elif direction != Vector3.ZERO:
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
	var successor: Node3D = SquadManager.get_nearest_squad_member(faction_id, global_position, self)
	if is_instance_valid(successor):
		var transfer_pos: Vector3 = successor.global_position
		var adopted_body_index: int = get_body_index()
		if transfer_adopt_unit_body_index and successor.has_method("get_body_index"):
			adopted_body_index = int(successor.call("get_body_index"))
		var adopted_profile: UnitClassProfile = null
		if successor.has_method("get_class_profile"):
			adopted_profile = successor.call("get_class_profile") as UnitClassProfile

		if successor.has_method("deactivate_for_transfer"):
			successor.call("deactivate_for_transfer")
		else:
			SquadManager.unregister_unit(faction_id, successor)
			successor.queue_free()

		global_position = transfer_pos
		velocity = Vector3.ZERO
		_knockback_velocity = Vector3.ZERO
		if is_instance_valid(bounce_animator):
			bounce_animator.reset_state()
			if adopted_profile != null:
				bounce_animator.apply_class_profile(adopted_profile)
		if adopted_profile != null and is_instance_valid(step_dust):
			step_dust.apply_class_profile(adopted_profile)
		if transfer_adopt_unit_body_index:
			set_body_index(adopted_body_index)
		health_component.reset_health()
		health_component.set_invulnerable(transfer_invulnerability_time)
		body_visual.set_pose(BodyVisualComponent.Pose.IDLE)
		body_visual.play_transfer_pop(faction_color)
		faction_ring.play_pulse()

		var remaining: int = SquadManager.get_faction_members(faction_id).size()
		print("Lider devredildi! Kalan asker: %d" % remaining)
		leader_transferred.emit(transfer_pos, remaining)
		return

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
	print("GAME OVER")
	game_over.emit()
