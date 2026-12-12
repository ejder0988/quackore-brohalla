class_name SpriteGibPiece
extends Node3D

## Ölen düşmanların kafa, kol, gövde ve bacak sprite parçaları.
## 3D kalınlaştırma olmadan ağırlık hissi için:
## - Kameraya dönük (Y-billboard) kalarak kağıt gibi incelmez, 2D eksende devrilir/yuvarlanır.
## - Ağır yerçekimi, zeminde squash-stretch darbesi, temas gölgesi ve kısa kayma sürtünmesi uygular.

static var _shared_shadow_mesh: ArrayMesh = null

var velocity: Vector3 = Vector3.ZERO
var gravity: float = 32.0
var stay_duration: float = 6.0
var fade_duration: float = 1.0

var _visual_pivot: Node3D = null
var _sprite: Sprite3D = null
var _shadow: MeshInstance3D = null
var _shadow_mat: StandardMaterial3D = null

var _base_scale: Vector3 = Vector3.ONE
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
	# Parça yere devrildiğinde zemine tam oturması için görsel yarı yükseklik
	_half_height = maxf(0.06, minf(tex_w, tex_h) * 0.42 * px_size * piece_scale.y)

	# Ağırlık hissinin anahtarı: her parçanın altında zemine oturan yumuşak temas gölgesi
	_shadow = MeshInstance3D.new()
	_shadow.layers = 4
	_shadow.mesh = _get_shared_shadow_mesh()
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shadow_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.34)
	_shadow_mat.render_priority = -2
	_shadow.material_override = _shadow_mat
	var shadow_radius: float = clampf(maxf(tex_w, tex_h) * 0.48 * px_size * piece_scale.x, 0.14, 0.42)
	_shadow.scale = Vector3(shadow_radius, 1.0, shadow_radius)
	add_child(_shadow)


func launch(
	p_velocity: Vector3,
	p_angular_vel: float,
	p_rest_angle: float,
	p_stay_duration: float = 6.0,
	p_fade_duration: float = 1.0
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
	_air_time = 0.0
	_roll_angle = 0.0
	_sync_camera_yaw()
	_update_ground_shadow()
	set_physics_process(true)
	set_process(true)


func force_fade_out(duration: float = 0.40) -> void:
	if _fading:
		return
	_fading = true
	set_physics_process(false)
	var tw: Tween = create_tween().set_parallel(true)
	if is_instance_valid(_sprite):
		tw.tween_property(_sprite, "modulate:a", 0.0, maxf(0.1, duration)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if _shadow_mat != null:
		tw.tween_property(_shadow_mat, "albedo_color:a", 0.0, maxf(0.1, duration)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(queue_free)


func _process(_delta: float) -> void:
	_sync_camera_yaw()


func _physics_process(delta: float) -> void:
	if _settled or _fading:
		set_physics_process(false)
		return

	_air_time += delta
	var prev_pos: Vector3 = global_position
	velocity.y -= gravity * delta
	# Havada çok hafif hava direnci, yere değdiğinde sert sürtünme
	velocity.x *= maxf(0.0, 1.0 - 0.65 * delta)
	velocity.z *= maxf(0.0, 1.0 - 0.65 * delta)
	var next_pos: Vector3 = prev_pos + velocity * delta

	_roll_angle += _angular_vel * delta
	if is_instance_valid(_sprite):
		_sprite.rotation.z = _roll_angle

	# Layer 1 zemin testi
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
			# Ağır çarpma: düşük sekme, güçlü yatay sürtünme, squash-stretch ve ufak toz
			var restitution: float = 0.22 if _is_heavy_part else 0.28
			velocity.y = impact_speed * restitution
			velocity.x *= 0.42
			velocity.z *= 0.42
			_angular_vel *= 0.40
			_play_impact_squash(clampf(impact_speed / 8.5, 0.35, 1.0))
			if _bounces == 0:
				_spawn_thud_dust()
			_bounces += 1
			_update_ground_shadow()
			return

		# Son oturma darbesi
		_play_impact_squash(0.45)
		if _bounces == 0:
			_spawn_thud_dust()
		_settle_on_ground()
		return

	global_position = next_pos
	_update_ground_shadow()

	# Adadan aşağı düşen parçaları temizle
	if global_position.y < _spawn_y - 12.0 or _air_time > 4.5:
		queue_free()


func _settle_on_ground() -> void:
	_settled = true
	velocity = Vector3.ZERO
	_angular_vel = 0.0
	global_position.y = _ground_y + _half_height
	_update_ground_shadow()
	set_physics_process(false)

	# Yere otururken son devrilme açısına yumuşak ama ağır geçiş
	if is_instance_valid(_sprite):
		var settle_tw: Tween = create_tween()
		settle_tw.tween_property(_sprite, "rotation:z", _rest_angle, 0.10) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var tw: Tween = create_tween()
	tw.tween_interval(stay_duration)
	tw.tween_callback(func() -> void:
		_fading = true
	)
	tw.tween_property(_sprite, "modulate:a", 0.0, fade_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if _shadow_mat != null:
		tw.parallel().tween_property(_shadow_mat, "albedo_color:a", 0.0, fade_duration) \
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
	if not CombatEffects.particles_globally_enabled:
		return
	var parent_node: Node = get_parent()
	if not is_instance_valid(parent_node):
		return
	var dust := CPUParticles3D.new()
	dust.layers = 4
	dust.mesh = CombatEffects._get_hit_box()
	dust.material_override = CombatEffects._get_hit_material(Color(0.80, 0.78, 0.72, 1.0))
	dust.one_shot = true
	dust.emitting = false
	dust.explosiveness = 1.0
	dust.amount = 3
	dust.lifetime = 0.20
	dust.direction = Vector3(0.0, 0.6, 0.0)
	dust.spread = 85.0
	dust.initial_velocity_min = 0.6
	dust.initial_velocity_max = 1.4
	dust.gravity = Vector3(0.0, -4.0, 0.0)
	dust.scale_amount_min = 0.35
	dust.scale_amount_max = 0.65
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_node.add_child(dust)
	dust.global_position = Vector3(global_position.x, _ground_y + 0.03, global_position.z)
	dust.emitting = true
	var cleanup: Tween = dust.create_tween()
	cleanup.tween_interval(dust.lifetime + 0.12)
	cleanup.tween_callback(dust.queue_free)


func _sync_camera_yaw() -> void:
	if not is_instance_valid(_visual_pivot):
		return
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if not is_instance_valid(cam):
		return
	var cf: Vector3 = cam.global_transform.basis.z
	cf.y = 0.0
	if cf.length_squared() > 0.0001:
		_visual_pivot.rotation.y = atan2(cf.x, cf.z)


func _update_ground_shadow() -> void:
	if not is_instance_valid(_shadow) or _shadow_mat == null:
		return
	if not _has_ground:
		_shadow.visible = false
		return
	_shadow.visible = true
	var height_above: float = maxf(0.0, global_position.y - _ground_y - _half_height)
	_shadow.global_position = Vector3(global_position.x, _ground_y + 0.016, global_position.z)
	if not _fading:
		var height_factor: float = clampf(1.0 - height_above * 0.45, 0.25, 1.0)
		_shadow_mat.albedo_color.a = 0.36 * height_factor


static func _get_shared_shadow_mesh() -> ArrayMesh:
	if _shared_shadow_mesh != null:
		return _shared_shadow_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 12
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
