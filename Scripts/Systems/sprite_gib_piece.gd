class_name SpriteGibPiece
extends Node3D

## Ölen düşmanların kafa, kol, gövde ve bacak sprite parçaları.
## Paylaşımlı gölge materyali, kare başına tek kamera yaw önbelleği ve
## havuzlu GPU parçacık tozu ile yüksek performansta çalışır.

static var _shared_shadow_mesh: ArrayMesh = null
static var _shared_shadow_mat: StandardMaterial3D = null
static var _shared_push_sphere: SphereShape3D = null
static var _cam_yaw_frame: int = -1
static var _cached_cam_yaw: float = 0.0
static var _cached_cam_valid: bool = false

var velocity: Vector3 = Vector3.ZERO
var gravity: float = 32.0
## False ise (örn. kırılan varil/sandık parçaları) yere çarpınca kan lekesi bırakmaz.
var emit_blood: bool = true
var stay_duration: float = 6.0
var fade_duration: float = 1.2

var _visual_pivot: Node3D = null
var _sprite: Sprite3D = null
var _shadow: MeshInstance3D = null
var _push_area: Area3D = null
var _push_cooldown: float = 0.0
var _despawn_started: bool = false

var _base_scale: Vector3 = Vector3.ONE
var _shadow_base_radius: float = 0.24
var _last_applied_yaw: float = INF
var _roll_angle: float = 0.0
var _angular_vel: float = 0.0
var _rest_angle: float = 0.0
var _half_height: float = 0.14
var _ground_y: float = 0.0
var _has_ground: bool = false
var _spawn_y: float = 0.0
var _bounces: int = 0
var _settled: bool = false
var _fading: bool = false
var _air_time: float = 0.0
var _is_heavy_part: bool = false
var _squash_tween: Tween = null


func setup_piece(
	piece_tex: ImageTexture,
	px_size: float,
	piece_scale: Vector3,
	flip_h: bool,
	base_tint: Color,
	is_heavy_part: bool = false
) -> void:
	_base_scale = piece_scale
	_is_heavy_part = is_heavy_part

	_visual_pivot = Node3D.new()
	add_child(_visual_pivot)

	_sprite = Sprite3D.new()
	_sprite.layers = 2
	_sprite.texture = piece_tex
	_sprite.pixel_size = px_size
	_sprite.flip_h = flip_h
	_sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.shaded = false
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.modulate = base_tint
	_sprite.render_priority = -1
	_sprite.scale = piece_scale
	_visual_pivot.add_child(_sprite)

	var tex_h: float = float(piece_tex.get_height()) if piece_tex != null else 8.0
	var tex_w: float = float(piece_tex.get_width()) if piece_tex != null else 8.0
	_half_height = maxf(0.06, minf(tex_w, tex_h) * 0.42 * px_size * piece_scale.y)

	# Paylaşımlı gölge mesh + paylaşımlı materyal (0 yeni materyal tahsisi)
	_shadow = MeshInstance3D.new()
	_shadow.layers = 4
	_shadow.mesh = _get_shared_shadow_mesh()
	_shadow.material_override = _get_shared_shadow_mat()
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_base_radius = clampf(maxf(tex_w, tex_h) * 0.48 * px_size * piece_scale.x, 0.14, 0.42)
	_shadow.scale = Vector3(_shadow_base_radius, 1.0, _shadow_base_radius)
	add_child(_shadow)

	# Oyuncunun itebilmesi için fizik alanını yalnızca ağır ana parçalara (kafa & gövde) ekle (%67 daha az Area3D)
	if is_heavy_part:
		_push_area = Area3D.new()
		_push_area.collision_layer = 0
		_push_area.collision_mask = 2
		_push_area.monitoring = true
		_push_area.monitorable = false
		var push_col := CollisionShape3D.new()
		push_col.shape = _get_shared_push_sphere()
		_push_area.add_child(push_col)
		_push_area.body_entered.connect(_on_push_body_entered)
		add_child(_push_area)


func launch(
	p_velocity: Vector3,
	p_angular_vel: float,
	p_rest_angle: float,
	p_stay_duration: float = 6.0,
	p_fade_duration: float = 1.2
) -> void:
	velocity = p_velocity
	_angular_vel = p_angular_vel
	_rest_angle = p_rest_angle
	stay_duration = maxf(0.5, p_stay_duration)
	fade_duration = maxf(0.2, p_fade_duration)
	_spawn_y = global_position.y
	_bounces = 0
	_settled = false
	_fading = false
	_despawn_started = false
	_push_cooldown = 0.0
	_air_time = 0.0
	_roll_angle = 0.0
	_last_applied_yaw = INF
	if is_instance_valid(_push_area):
		_push_area.monitoring = true
	_sync_camera_yaw()
	_update_ground_shadow()
	set_physics_process(true)
	set_process(true)


func force_fade_out(duration: float = 0.30) -> void:
	if _fading:
		return
	_fading = true
	if is_instance_valid(_push_area):
		_push_area.set_deferred("monitoring", false)
	set_physics_process(false)
	var tw: Tween = create_tween().set_parallel(true)
	if is_instance_valid(_sprite):
		tw.tween_property(_sprite, "modulate:a", 0.0, maxf(0.1, duration)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if is_instance_valid(_shadow):
		tw.tween_property(_shadow, "scale", Vector3(0.01, 1.0, 0.01), maxf(0.1, duration)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(queue_free)


func _process(delta: float) -> void:
	if _push_cooldown > 0.0:
		_push_cooldown = maxf(0.0, _push_cooldown - delta)
	_sync_camera_yaw()


func _on_push_body_entered(body: Node3D) -> void:
	if _fading or _push_cooldown > 0.0:
		return
	if not (body is Player):
		return
	var player_body: CharacterBody3D = body as CharacterBody3D
	var away := global_position - player_body.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		away = away.normalized()
	else:
		var ang: float = randf_range(0.0, TAU)
		away = Vector3(cos(ang), 0.0, sin(ang))

	var p_vel := Vector3(player_body.velocity.x, 0.0, player_body.velocity.z)
	var p_speed: float = p_vel.length()
	var push_dir: Vector3 = away
	if p_speed > 0.35:
		push_dir = (away * 0.55 + p_vel.normalized() * 0.45).normalized()

	var weight_mult: float = 0.78 if _is_heavy_part else 1.05
	var push_speed: float = clampf(maxf(2.2, p_speed * 0.85), 2.2, 7.5) * weight_mult
	var hop_speed: float = (randf_range(0.8, 1.5) if _is_heavy_part else randf_range(1.2, 2.2))

	velocity = Vector3(push_dir.x * push_speed, maxf(velocity.y, hop_speed), push_dir.z * push_speed)
	var spin_sign: float = -1.0 if push_dir.x >= 0.0 else 1.0
	_angular_vel = spin_sign * randf_range(5.5, 10.5) * weight_mult
	_rest_angle = _roll_angle + spin_sign * randf_range(1.0, 2.2)
	_settled = false
	_bounces = 1
	_air_time = 0.0
	_push_cooldown = 0.14
	_play_impact_squash(0.32)
	if _has_ground and emit_blood:
		var parent_node: Node = get_parent()
		if is_instance_valid(parent_node):
			CombatEffects.spawn_ground_blood_drop(
				parent_node,
				Vector3(global_position.x, _ground_y, global_position.z),
				randf_range(0.45, 0.75)
			)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _settled or _fading:
		set_physics_process(false)
		return

	_air_time += delta
	var prev_pos: Vector3 = global_position
	velocity.y -= gravity * delta
	velocity.x *= maxf(0.0, 1.0 - 0.65 * delta)
	velocity.z *= maxf(0.0, 1.0 - 0.65 * delta)
	var next_pos: Vector3 = prev_pos + velocity * delta

	_roll_angle += _angular_vel * delta
	if is_instance_valid(_sprite):
		_sprite.rotation.z = _roll_angle

	var world: World3D = get_world_3d()
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state if world != null else null
	if space_state != null:
		var ray_from := Vector3(next_pos.x, maxf(prev_pos.y, next_pos.y) + 0.45, next_pos.z)
		var ray_to := Vector3(next_pos.x, next_pos.y - 3.5, next_pos.z)
		var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1)
		var hit: Dictionary = space_state.intersect_ray(query)
		if not hit.is_empty():
			_ground_y = (hit.get("position") as Vector3).y
			_has_ground = true
		else:
			_has_ground = false

	if _has_ground and velocity.y <= 0.0 and next_pos.y <= _ground_y + _half_height:
		next_pos.y = _ground_y + _half_height
		global_position = next_pos
		var impact_speed: float = absf(velocity.y)
		if impact_speed > 2.2 and _bounces < 2:
			var restitution: float = 0.22 if _is_heavy_part else 0.28
			velocity.y = impact_speed * restitution
			velocity.x *= 0.42
			velocity.z *= 0.42
			_angular_vel *= 0.40
			_play_impact_squash(clampf(impact_speed / 8.5, 0.35, 1.0))
			if _bounces == 0:
				_spawn_thud_dust()
			else:
				_spawn_bounce_blood()
			_bounces += 1
			_update_ground_shadow()
			return

		_play_impact_squash(0.45)
		if _bounces == 0:
			_spawn_thud_dust()
		_settle_on_ground()
		return

	global_position = next_pos
	_update_ground_shadow()

	if global_position.y < _spawn_y - 12.0 or _air_time > 4.5:
		queue_free()


func _settle_on_ground() -> void:
	_settled = true
	velocity = Vector3.ZERO
	_angular_vel = 0.0
	global_position.y = _ground_y + _half_height
	_update_ground_shadow()
	set_physics_process(false)

	if is_instance_valid(_sprite):
		var settle_tw: Tween = create_tween()
		settle_tw.tween_property(_sprite, "rotation:z", _rest_angle, 0.10) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if not _despawn_started:
		_despawn_started = true
		var tw: Tween = create_tween()
		tw.tween_interval(stay_duration)
		tw.tween_callback(func() -> void:
			_fading = true
			if is_instance_valid(_push_area):
				_push_area.set_deferred("monitoring", false)
		)
		tw.tween_property(_sprite, "modulate:a", 0.0, fade_duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		if is_instance_valid(_shadow):
			tw.parallel().tween_property(_shadow, "scale", Vector3(0.01, 1.0, 0.01), fade_duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(queue_free)


func _play_impact_squash(intensity: float) -> void:
	if not is_instance_valid(_sprite):
		return
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	var sx: float = 1.0 + 0.24 * intensity
	var sy: float = 1.0 - 0.26 * intensity
	_sprite.scale = Vector3(_base_scale.x * sx, _base_scale.y * sy, _base_scale.z)
	_squash_tween = create_tween()
	_squash_tween.tween_property(_sprite, "scale", _base_scale, 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spawn_thud_dust() -> void:
	var parent_node: Node = get_parent()
	if is_instance_valid(parent_node):
		CombatEffects.spawn_gib_thud_dust(parent_node, Vector3(global_position.x, _ground_y + 0.03, global_position.z))
		if not emit_blood:
			return
		CombatEffects.spawn_ground_blood_drop(
			parent_node,
			Vector3(global_position.x, _ground_y, global_position.z),
			randf_range(0.75, 1.25)
		)


func _spawn_bounce_blood() -> void:
	var parent_node: Node = get_parent()
	if is_instance_valid(parent_node) and emit_blood:
		CombatEffects.spawn_ground_blood_drop(
			parent_node,
			Vector3(global_position.x, _ground_y, global_position.z),
			randf_range(0.45, 0.78)
		)


func _sync_camera_yaw() -> void:
	if not is_instance_valid(_visual_pivot):
		return
	var frame_id: int = Engine.get_process_frames()
	if _cam_yaw_frame != frame_id:
		_cam_yaw_frame = frame_id
		_cached_cam_valid = false
		var vp: Viewport = get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if is_instance_valid(cam):
			var cf: Vector3 = cam.global_transform.basis.z
			cf.y = 0.0
			if cf.length_squared() > 0.0001:
				_cached_cam_yaw = atan2(cf.x, cf.z)
				_cached_cam_valid = true

	if _cached_cam_valid and absf(_cached_cam_yaw - _last_applied_yaw) > 0.0005:
		_last_applied_yaw = _cached_cam_yaw
		_visual_pivot.rotation.y = _cached_cam_yaw


func _update_ground_shadow() -> void:
	if not is_instance_valid(_shadow):
		return
	if not _has_ground:
		_shadow.visible = false
		return
	_shadow.visible = true
	var height_above: float = maxf(0.0, global_position.y - _ground_y - _half_height)
	_shadow.global_position = Vector3(global_position.x, _ground_y + 0.016, global_position.z)
	if not _fading:
		var height_factor: float = clampf(1.0 - height_above * 0.45, 0.35, 1.0)
		var r: float = _shadow_base_radius * height_factor
		_shadow.scale = Vector3(r, 1.0, r)


static func _get_shared_shadow_mesh() -> ArrayMesh:
	if _shared_shadow_mesh != null:
		return _shared_shadow_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 10
	var center := Vector3.ZERO
	for i: int in range(segs):
		var a0: float = (TAU * float(i)) / float(segs)
		var a1: float = (TAU * float(i + 1)) / float(segs)
		var p0 := Vector3(cos(a0), 0.0, sin(a0))
		var p1 := Vector3(cos(a1), 0.0, sin(a1))
		st.set_normal(Vector3.UP)
		st.add_vertex(center)
		st.add_vertex(p0)
		st.add_vertex(p1)
	_shared_shadow_mesh = st.commit()
	return _shared_shadow_mesh


static func _get_shared_shadow_mat() -> StandardMaterial3D:
	if _shared_shadow_mat == null:
		_shared_shadow_mat = StandardMaterial3D.new()
		_shared_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shared_shadow_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.34)
		_shared_shadow_mat.render_priority = -2
	return _shared_shadow_mat


static func _get_shared_push_sphere() -> SphereShape3D:
	if _shared_push_sphere == null:
		_shared_push_sphere = SphereShape3D.new()
		_shared_push_sphere.radius = 0.34
	return _shared_push_sphere
