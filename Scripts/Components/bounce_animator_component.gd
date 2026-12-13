class_name BounceAnimatorComponent
extends Node

signal step_landed(strength: float)

@export var body_path: NodePath = NodePath("..")
@export var body_visual_path: NodePath = NodePath("../BodyVisualComponent")

@export_group("Yürüme Zıplama Animasyonu")
@export var enabled: bool = true
@export_range(0.05, 2.0, 0.05) var move_speed_threshold: float = 0.35
@export_range(0.5, 6.0, 0.05) var step_frequency: float = 2.6
@export_range(0.04, 0.6, 0.01) var hop_height: float = 0.20
@export_range(0.15, 0.50, 0.02) var squash_phase_ratio: float = 0.28
@export_range(0.0, 0.35, 0.01) var walk_squash_amount: float = 0.16
@export_range(0.0, 0.30, 0.01) var walk_stretch_amount: float = 0.12
@export_range(0.0, 1.5, 0.05) var speed_frequency_scale: float = 0.18
@export_range(0.2, 2.5, 0.05) var dust_strength: float = 1.0

@export_group("Duruşta İniş Tozu")
@export var emit_dust_on_stop_landing: bool = true
@export_range(0.01, 0.30, 0.005) var stop_landing_min_hop_y: float = 0.045
@export_range(4.0, 28.0, 0.5) var settle_speed: float = 14.0

@export_group("Idle Nefes Animasyonu (Zıplamasız)")
@export var enable_idle_breathing: bool = true
@export_range(0.5, 5.0, 0.1) var idle_breath_speed: float = 2.4
@export_range(0.0, 0.12, 0.005) var idle_breath_amount: float = 0.04

@export_group("Zıplama (Jump) Bounce Animasyonu")
@export var enable_jump_bounce: bool = true
@export_range(0.05, 0.50, 0.01) var jump_takeoff_stretch: float = 0.28
@export_range(0.05, 0.45, 0.01) var jump_air_stretch_max: float = 0.20
@export_range(0.05, 0.50, 0.01) var jump_land_squash: float = 0.30
@export_range(0.08, 0.45, 0.01) var jump_land_duration: float = 0.22
@export_range(0.2, 2.5, 0.05) var jump_dust_multiplier: float = 1.35

var is_moving: bool = false
var is_action_override: bool = false

var _body: CharacterBody3D = null
var _body_visual: BodyVisualComponent = null
var _walk_phase: float = 0.0
var _idle_time: float = 0.0
var _current_hop_y: float = 0.0
var _current_scale_mult: Vector3 = Vector3.ONE
var _was_moving: bool = false
var _was_on_floor: bool = true
var _peak_fall_speed: float = 0.0
var _land_bounce_timer: float = 0.0
var _land_bounce_intensity: float = 0.0
var _pending_stop_landing_dust: bool = false
var _pending_stop_landing_strength: float = 0.0


func _ready() -> void:
	_resolve_references()
	_idle_time = randf_range(0.0, TAU)


func _exit_tree() -> void:
	if is_instance_valid(_body_visual):
		_body_visual.reset_bounce_transform()


func apply_class_profile(profile: UnitClassProfile) -> void:
	if profile == null:
		return
	step_frequency = profile.walk_bounce_frequency
	hop_height = profile.walk_hop_height


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		reset_state()


func reset_state() -> void:
	is_moving = false
	_was_moving = false
	_was_on_floor = true
	_peak_fall_speed = 0.0
	_land_bounce_timer = 0.0
	_land_bounce_intensity = 0.0
	_walk_phase = 0.0
	_current_hop_y = 0.0
	_current_scale_mult = Vector3.ONE
	_pending_stop_landing_dust = false
	_pending_stop_landing_strength = 0.0
	if is_instance_valid(_body_visual):
		_body_visual.reset_bounce_transform()


func _process(delta: float) -> void:
	if not is_instance_valid(_body_visual):
		_resolve_references()
		if not is_instance_valid(_body_visual):
			return

	if not enabled or not is_instance_valid(_body):
		_apply_visual_transform()
		return

	# Ekran dışındaki birimin yürüme zıplaması / tozu görünmez; hesaplamayı atla.
	if not BodyVisualComponent.is_point_on_screen(self, _body.global_position):
		_was_on_floor = _body.is_on_floor()
		return

	var gameplay_active: bool = is_instance_valid(SquadManager) and SquadManager.is_gameplay_active()
	is_action_override = _body_visual.is_action_override_active()

	if not gameplay_active:
		# INTRO veya GAME_OVER dondurmasında yürüme ve toz tamamen kapalı.
		is_moving = false
		_was_moving = false
		_walk_phase = 0.0
		_pending_stop_landing_dust = false
		_current_hop_y = move_toward(_current_hop_y, 0.0, settle_speed * delta)
		_current_scale_mult = _current_scale_mult.move_toward(Vector3.ONE, settle_speed * delta)
		_apply_visual_transform()
		return

	var horizontal_speed: float = Vector2(_body.velocity.x, _body.velocity.z).length()
	var on_floor: bool = _body.is_on_floor()
	is_moving = on_floor and horizontal_speed >= move_speed_threshold

	if enable_jump_bounce and not is_action_override:
		# Zıplama başlangıcı (Takeoff): yerden ayrıldığı an dikey esneme + toz
		if _was_on_floor and not on_floor and _body.velocity.y > 0.5:
			_land_bounce_timer = 0.0
			_peak_fall_speed = 0.0
			_current_hop_y = 0.0
			var sy_takeoff: float = 1.0 + jump_takeoff_stretch
			var sx_takeoff: float = 1.0 - jump_takeoff_stretch * 0.65
			_current_scale_mult = Vector3(sx_takeoff, sy_takeoff, 1.0)
			step_landed.emit(dust_strength * jump_dust_multiplier)
		# Yere iniş (Landing): havadan yere değdiği an güçlü squash + elastik toparlanma + toz
		elif not _was_on_floor and on_floor:
			var impact: float = clampf(_peak_fall_speed / 5.5, 0.45, 1.15)
			_land_bounce_intensity = impact
			_land_bounce_timer = jump_land_duration
			_peak_fall_speed = 0.0
			_current_hop_y = 0.0
			step_landed.emit(dust_strength * jump_dust_multiplier * impact)

	if not on_floor and enable_jump_bounce and not is_action_override:
		_pending_stop_landing_dust = false
		_update_airborne_bounce(delta)
	elif _land_bounce_timer > 0.0 and enable_jump_bounce and not is_action_override:
		_pending_stop_landing_dust = false
		_update_landing_bounce(delta)
	elif is_moving and not is_action_override:
		_pending_stop_landing_dust = false
		_update_walk_cycle(delta, horizontal_speed, on_floor)
	else:
		# Yürümeyi yeni bıraktıysa ve anlamlı bir yükseklikteyse iniş tozunu hazırla.
		if (
			emit_dust_on_stop_landing
			and _was_moving
			and not is_moving
			and on_floor
			and not is_action_override
			and _current_hop_y >= stop_landing_min_hop_y
		):
			var height_ratio: float = clampf(_current_hop_y / maxf(0.01, hop_height), 0.45, 1.0)
			_pending_stop_landing_dust = true
			_pending_stop_landing_strength = dust_strength * height_ratio

		_update_idle_or_settle(delta, on_floor)

	_was_moving = is_moving
	_was_on_floor = on_floor
	_apply_visual_transform()


func _update_airborne_bounce(delta: float) -> void:
	_walk_phase = 0.0
	_current_hop_y = move_toward(_current_hop_y, 0.0, settle_speed * delta)
	var vy: float = _body.velocity.y
	if vy < 0.0:
		_peak_fall_speed = maxf(_peak_fall_speed, -vy)

	# Yükselirken ve düşerken hıza göre dikey esneme, tepe noktasında (vy ≈ 0) hafif toparlanma
	var speed_ratio: float = clampf(absf(vy) / 5.0, 0.0, 1.0)
	var stretch: float = jump_air_stretch_max * speed_ratio
	var target_scale := Vector3(1.0 - stretch * 0.58, 1.0 + stretch, 1.0)
	_current_scale_mult = _current_scale_mult.move_toward(target_scale, settle_speed * 1.15 * delta)


func _update_landing_bounce(delta: float) -> void:
	_walk_phase = 0.0
	_current_hop_y = 0.0
	_land_bounce_timer = maxf(0.0, _land_bounce_timer - delta)
	var duration: float = maxf(0.01, jump_land_duration)
	var progress: float = 1.0 - (_land_bounce_timer / duration)

	# İlk yarıda güçlü bastırma (squash), ikinci yarıda hafif elastik esneme (rebound)
	var sy: float = 1.0
	var sx: float = 1.0
	if progress < 0.55:
		var t: float = progress / 0.55
		var squash: float = sin(t * PI) * jump_land_squash * _land_bounce_intensity
		sy = 1.0 - squash
		sx = 1.0 + squash * 0.78
	else:
		var t: float = (progress - 0.55) / 0.45
		var rebound: float = sin(t * PI) * jump_land_squash * 0.28 * _land_bounce_intensity
		sy = 1.0 + rebound
		sx = 1.0 - rebound * 0.55

	_current_scale_mult = Vector3(sx, sy, 1.0)


func _update_walk_cycle(delta: float, horizontal_speed: float, on_floor: bool) -> void:
	var dynamic_freq: float = step_frequency * (1.0 + maxf(0.0, horizontal_speed - 3.5) * speed_frequency_scale)
	var prev_phase: float = _walk_phase
	_walk_phase += delta * dynamic_freq

	# Faz 2 (zıplama) bitip 1.0 sınırını aşarak Faz 1'e (0.0 bastırma) döndüğü tam an.
	if _walk_phase >= 1.0:
		_walk_phase = fposmod(_walk_phase, 1.0)
		if prev_phase >= squash_phase_ratio and on_floor and not is_action_override:
			step_landed.emit(dust_strength)

	if _walk_phase < squash_phase_ratio:
		# Faz 1: Bastırma / Squash
		var t: float = _walk_phase / maxf(0.001, squash_phase_ratio)
		var squash_curve: float = sin(t * PI)
		_current_hop_y = 0.0
		var sy: float = 1.0 - walk_squash_amount * squash_curve
		var sx: float = 1.0 + walk_squash_amount * 0.72 * squash_curve
		_current_scale_mult = Vector3(sx, sy, 1.0)
	else:
		# Faz 2: Zıplama / Hop
		var t: float = (_walk_phase - squash_phase_ratio) / maxf(0.001, 1.0 - squash_phase_ratio)
		var hop_arc: float = sin(t * PI)
		_current_hop_y = hop_arc * hop_height
		var stretch_curve: float = sin(t * PI)
		var sy: float = 1.0 + walk_stretch_amount * stretch_curve
		var sx: float = 1.0 - walk_stretch_amount * 0.55 * stretch_curve
		_current_scale_mult = Vector3(sx, sy, 1.0)


func _update_idle_or_settle(delta: float, on_floor: bool) -> void:
	_walk_phase = 0.0

	if _current_hop_y > 0.001:
		_current_hop_y = move_toward(_current_hop_y, 0.0, settle_speed * 0.35 * delta)
		if _current_hop_y <= 0.001:
			_current_hop_y = 0.0
			if _pending_stop_landing_dust:
				_pending_stop_landing_dust = false
				if on_floor and not is_action_override:
					step_landed.emit(_pending_stop_landing_strength)
	else:
		_current_hop_y = 0.0
		_pending_stop_landing_dust = false

	if is_action_override or not enable_idle_breathing or not on_floor:
		_current_scale_mult = _current_scale_mult.move_toward(Vector3.ONE, settle_speed * delta)
		return

	# Zıplamasız, hafif nefes alma IDLE animasyonu (kesinlikle step_landed üretmez).
	_idle_time += delta * idle_breath_speed
	var breath: float = sin(_idle_time) * idle_breath_amount
	var target_scale := Vector3(1.0 - breath * 0.65, 1.0 + breath, 1.0)
	_current_scale_mult = _current_scale_mult.move_toward(target_scale, settle_speed * delta)


func _apply_visual_transform() -> void:
	if not is_instance_valid(_body_visual):
		return
	if is_action_override:
		_body_visual.set_bounce_transform(Vector3(0.0, _current_hop_y, 0.0), Vector3.ONE)
	else:
		_body_visual.set_bounce_transform(Vector3(0.0, _current_hop_y, 0.0), _current_scale_mult)


func _resolve_references() -> void:
	if not body_path.is_empty():
		_body = get_node_or_null(body_path) as CharacterBody3D
	if _body == null:
		_body = get_parent() as CharacterBody3D

	if not body_visual_path.is_empty():
		_body_visual = get_node_or_null(body_visual_path) as BodyVisualComponent
	if _body_visual == null and get_parent() != null:
		_body_visual = get_parent().get_node_or_null("BodyVisualComponent") as BodyVisualComponent
