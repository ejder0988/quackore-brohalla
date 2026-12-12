class_name CombatEffects
extends RefCounted

static var particles_globally_enabled: bool = true
static var _shared_hit_box: BoxMesh = null
static var _shared_spark_box: BoxMesh = null
static var _shared_flash_box: BoxMesh = null
static var _shared_blood_drop_box: BoxMesh = null
static var _shared_clash_ring: ArrayMesh = null
static var _shared_dodge_streak_box: BoxMesh = null
static var _hit_mat_cache: Dictionary = {}
static var _blood_decal_textures: Array[ImageTexture] = []
static var _active_blood_decals: Array[Decal] = []
static var _gib_slice_cache: Dictionary = {}
static var _active_gibs: Array[SpriteGibPiece] = []
const MAX_BLOOD_DECALS: int = 220
const MAX_ACTIVE_GIBS: int = 120


static func _get_hit_box() -> BoxMesh:
	if _shared_hit_box == null:
		_shared_hit_box = BoxMesh.new()
		_shared_hit_box.size = Vector3(0.09, 0.09, 0.09)
	return _shared_hit_box


static func _get_spark_box() -> BoxMesh:
	if _shared_spark_box == null:
		_shared_spark_box = BoxMesh.new()
		_shared_spark_box.size = Vector3(0.11, 0.11, 0.11)
		var spark_mat := StandardMaterial3D.new()
		spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_mat.albedo_color = Color(2.6, 2.3, 1.1, 1.0)
		_shared_spark_box.material = spark_mat
	return _shared_spark_box


static func _get_flash_box() -> BoxMesh:
	if _shared_flash_box == null:
		_shared_flash_box = BoxMesh.new()
		_shared_flash_box.size = Vector3(0.38, 0.38, 0.38)
	return _shared_flash_box


static func _get_dodge_streak_box() -> BoxMesh:
	if _shared_dodge_streak_box == null:
		_shared_dodge_streak_box = BoxMesh.new()
		_shared_dodge_streak_box.size = Vector3(0.055, 0.045, 1.0)
	return _shared_dodge_streak_box


static func _get_blood_drop_box() -> BoxMesh:
	if _shared_blood_drop_box == null:
		_shared_blood_drop_box = BoxMesh.new()
		_shared_blood_drop_box.size = Vector3(0.068, 0.068, 0.068)
		var blood_mat := StandardMaterial3D.new()
		blood_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		blood_mat.albedo_color = Color(0.68, 0.04, 0.05, 1.0)
		_shared_blood_drop_box.material = blood_mat
	return _shared_blood_drop_box


static func _get_blood_decal_texture() -> ImageTexture:
	if _blood_decal_textures.is_empty():
		var seeds: Array[int] = [17, 43, 89, 131]
		for s: int in seeds:
			_blood_decal_textures.append(_generate_blood_splatter_texture(s))
	return _blood_decal_textures[randi() % _blood_decal_textures.size()]


static func _generate_blood_splatter_texture(seed_val: int) -> ImageTexture:
	var res: int = 32
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# Merkez ana kan lekesi + etrafa dağılmış küçük damlacıklar (piksel-art uyumlu)
	var blobs: Array[Dictionary] = []
	blobs.append({
		"cx": float(res) * 0.5 + rng.randf_range(-1.5, 1.5),
		"cy": float(res) * 0.5 + rng.randf_range(-1.5, 1.5),
		"rx": rng.randf_range(5.2, 7.2),
		"ry": rng.randf_range(4.2, 6.4)
	})
	# 2-3 bitişik organik çıkıntı
	var lobe_count: int = rng.randi_range(2, 3)
	for _i: int in range(lobe_count):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(3.0, 6.2)
		blobs.append({
			"cx": float(res) * 0.5 + cos(ang) * dist,
			"cy": float(res) * 0.5 + sin(ang) * dist,
			"rx": rng.randf_range(2.2, 3.8),
			"ry": rng.randf_range(2.0, 3.4)
		})
	# 4-6 küçük sıçrama damlası
	var drop_count: int = rng.randi_range(4, 6)
	for _j: int in range(drop_count):
		var ang2: float = rng.randf_range(0.0, TAU)
		var dist2: float = rng.randf_range(7.0, 12.2)
		var r: float = rng.randf_range(1.1, 2.2)
		blobs.append({
			"cx": float(res) * 0.5 + cos(ang2) * dist2,
			"cy": float(res) * 0.5 + sin(ang2) * dist2,
			"rx": r,
			"ry": r * rng.randf_range(0.75, 1.25)
		})

	var dark_blood := Color(0.36, 0.02, 0.03, 0.90)
	var mid_blood := Color(0.56, 0.04, 0.05, 0.86)

	for y: int in range(res):
		for x: int in range(res):
			var best_norm_dist: float = 999.0
			for b: Dictionary in blobs:
				var dx: float = (float(x) + 0.5 - float(b["cx"])) / float(b["rx"])
				var dy: float = (float(y) + 0.5 - float(b["cy"])) / float(b["ry"])
				var d: float = sqrt(dx * dx + dy * dy)
				if d < best_norm_dist:
					best_norm_dist = d
			if best_norm_dist <= 1.0:
				var edge_t: float = clampf((1.0 - best_norm_dist) * 2.2, 0.0, 1.0)
				var col: Color = mid_blood.lerp(dark_blood, edge_t * 0.65)
				col.a *= clampf(edge_t * 1.15, 0.45, 1.0)
				img.set_pixel(x, y, col)

	return ImageTexture.create_from_image(img)


static func _get_clash_ring() -> ArrayMesh:
	if _shared_clash_ring != null:
		return _shared_clash_ring
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in: float = 0.24
	var r_out: float = 0.36
	var segs: int = 20
	for i: int in range(segs):
		var a0: float = (TAU * float(i)) / float(segs)
		var a1: float = (TAU * float(i + 1)) / float(segs)
		var in0 := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var out0 := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var in1 := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		var out1 := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		st.set_normal(Vector3.UP)
		st.add_vertex(in0); st.add_vertex(out0); st.add_vertex(out1)
		st.add_vertex(in0); st.add_vertex(out1); st.add_vertex(in1)
	_shared_clash_ring = st.commit()
	return _shared_clash_ring


static func _get_hit_material(accent_color: Color) -> StandardMaterial3D:
	var key: String = accent_color.to_html()
	if _hit_mat_cache.has(key):
		return _hit_mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = accent_color.lerp(Color.WHITE, 0.55) * 1.4
	mat.albedo_color.a = 1.0
	_hit_mat_cache[key] = mat
	return mat


static func spawn_spawn_puff(parent: Node, world_pos: Vector3, accent_color: Color) -> void:
	if not particles_globally_enabled or not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	var puff_pos: Vector3 = world_pos + Vector3(0.0, 0.12, 0.0)

	var dust := CPUParticles3D.new()
	dust.layers = 4
	dust.mesh = _get_hit_box()
	dust.material_override = _get_hit_material(accent_color.lerp(Color(0.92, 0.90, 0.82, 1.0), 0.55))
	dust.one_shot = true
	dust.emitting = false
	dust.explosiveness = 0.92
	dust.amount = 8
	dust.lifetime = 0.34
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_radius = 0.30
	dust.emission_ring_inner_radius = 0.12
	dust.emission_ring_height = 0.05
	dust.direction = Vector3(0.0, 1.0, 0.0)
	dust.spread = 68.0
	dust.initial_velocity_min = 1.1
	dust.initial_velocity_max = 2.4
	dust.gravity = Vector3(0.0, -4.5, 0.0)
	dust.scale_amount_min = 0.55
	dust.scale_amount_max = 1.05
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	parent.add_child(dust)
	dust.global_position = puff_pos
	dust.emitting = true

	var dust_cleanup: Tween = dust.create_tween()
	dust_cleanup.tween_interval(dust.lifetime + 0.16)
	dust_cleanup.tween_callback(dust.queue_free)

	var ring := MeshInstance3D.new()
	ring.layers = 4
	ring.mesh = _get_clash_ring()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glow_col: Color = accent_color.lerp(Color.WHITE, 0.45) * 1.35
	ring_mat.albedo_color = Color(glow_col.r, glow_col.g, glow_col.b, 0.78)
	ring.material_override = ring_mat

	parent.add_child(ring)
	ring.global_position = puff_pos
	ring.scale = Vector3(0.18, 1.0, 0.18)

	var ring_tween: Tween = ring.create_tween().set_parallel(true)
	ring_tween.tween_property(ring, "scale", Vector3(1.35, 1.0, 1.35), 0.24) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ring_tween.tween_property(ring_mat, "albedo_color:a", 0.0, 0.24) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ring_tween.chain().tween_callback(ring.queue_free)


static func spawn_hit_sparks(parent: Node, world_pos: Vector3, impact_dir: Vector3, accent_color: Color) -> void:
	if not particles_globally_enabled or not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	var particles := CPUParticles3D.new()
	particles.layers = 4
	particles.mesh = _get_hit_box()
	particles.material_override = _get_hit_material(accent_color)

	var dir: Vector3 = Vector3(impact_dir.x, 0.35, impact_dir.z)
	if dir.length_squared() < 0.0001:
		dir = Vector3(0.0, 1.0, 0.0)
	else:
		dir = dir.normalized()

	particles.one_shot = true
	particles.emitting = false
	particles.explosiveness = 0.95
	particles.amount = 9
	particles.lifetime = 0.24
	particles.direction = dir
	particles.spread = 58.0
	particles.initial_velocity_min = 2.4
	particles.initial_velocity_max = 4.6
	particles.gravity = Vector3(0.0, -9.5, 0.0)
	particles.scale_amount_min = 0.65
	particles.scale_amount_max = 1.15
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	parent.add_child(particles)
	particles.global_position = world_pos + Vector3(0.0, 0.42, 0.0)
	particles.emitting = true

	var cleanup: Tween = particles.create_tween()
	cleanup.tween_interval(particles.lifetime + 0.18)
	cleanup.tween_callback(particles.queue_free)


static func spawn_block_clash(parent: Node, midpoint: Vector3) -> void:
	if not particles_globally_enabled or not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	var clash_pos: Vector3 = midpoint + Vector3(0.0, 0.44, 0.0)

	# 1. Parlak sarı/beyaz piksel blok kıvılcımları
	var sparks := CPUParticles3D.new()
	sparks.layers = 4
	sparks.mesh = _get_spark_box()
	sparks.one_shot = true
	sparks.emitting = false
	sparks.explosiveness = 1.0
	sparks.amount = 14
	sparks.lifetime = 0.28
	sparks.direction = Vector3(0.0, 0.4, 0.0)
	sparks.spread = 180.0
	sparks.initial_velocity_min = 3.2
	sparks.initial_velocity_max = 6.2
	sparks.gravity = Vector3(0.0, -8.0, 0.0)
	sparks.scale_amount_min = 0.75
	sparks.scale_amount_max = 1.35
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	parent.add_child(sparks)
	sparks.global_position = clash_pos
	sparks.emitting = true

	var spark_cleanup: Tween = sparks.create_tween()
	spark_cleanup.tween_interval(sparks.lifetime + 0.18)
	spark_cleanup.tween_callback(sparks.queue_free)

	# 2. Hızlı büyüyüp kaybolan 3D şok halkası (paylaşımlı düz halka)
	var ring := MeshInstance3D.new()
	ring.layers = 4
	ring.mesh = _get_clash_ring()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_mat.albedo_color = Color(2.2, 2.4, 2.8, 0.95)
	ring.material_override = ring_mat

	parent.add_child(ring)
	ring.global_position = clash_pos
	ring.scale = Vector3(0.25, 1.0, 0.25)

	var ring_tween: Tween = ring.create_tween().set_parallel(true)
	ring_tween.tween_property(ring, "scale", Vector3(1.55, 1.0, 1.55), 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ring_tween.tween_property(ring_mat, "albedo_color:a", 0.0, 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ring_tween.chain().tween_callback(ring.queue_free)

	# 3. Merkezde belirgin kare/elmas blok parlaması
	var flash := MeshInstance3D.new()
	flash.layers = 4
	flash.mesh = _get_flash_box()
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.albedo_color = Color(2.6, 2.2, 1.0, 0.95)
	flash.material_override = flash_mat

	parent.add_child(flash)
	flash.global_position = clash_pos
	flash.rotation = Vector3(PI * 0.25, randf_range(0.0, TAU), PI * 0.25)
	flash.scale = Vector3(0.45, 0.45, 0.45)

	var flash_tween: Tween = flash.create_tween().set_parallel(true)
	flash_tween.tween_property(flash, "scale", Vector3(1.25, 1.25, 1.25), 0.14) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flash_tween.tween_property(flash_mat, "albedo_color:a", 0.0, 0.14) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	flash_tween.chain().tween_callback(flash.queue_free)


static func spawn_dodge_puff(parent: Node, world_pos: Vector3) -> void:
	if not particles_globally_enabled or not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	var puff_pos: Vector3 = world_pos + Vector3(0.0, 0.32, 0.0)
	var dust := CPUParticles3D.new()
	dust.layers = 4
	dust.mesh = _get_hit_box()
	dust.material_override = _get_hit_material(Color(0.35, 0.96, 0.62, 1.0))
	dust.one_shot = true
	dust.emitting = false
	dust.explosiveness = 0.95
	dust.amount = 6
	dust.lifetime = 0.22
	dust.direction = Vector3(0.0, 0.8, 0.0)
	dust.spread = 80.0
	dust.initial_velocity_min = 1.4
	dust.initial_velocity_max = 2.8
	dust.gravity = Vector3(0.0, -3.5, 0.0)
	dust.scale_amount_min = 0.55
	dust.scale_amount_max = 0.95
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	parent.add_child(dust)
	dust.global_position = puff_pos
	dust.emitting = true

	var cleanup: Tween = dust.create_tween()
	cleanup.tween_interval(dust.lifetime + 0.14)
	cleanup.tween_callback(dust.queue_free)


## Ultra Instinct (Anubis tarzı) ani sıyrılma: eski konumdan yeni konuma ardıl hayalet silüetler + hız çizgileri + şok halkası.
static func spawn_ultra_instinct_dodge(
	parent: Node,
	start_pos: Vector3,
	end_pos: Vector3,
	source_sprite: Sprite3D,
	is_player: bool = false
) -> void:
	if not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	# 1. Eski konumdan yeni konuma parlayan gümüş/camgöbeği hayalet silüetler (afterimage)
	if is_instance_valid(source_sprite) and source_sprite.texture != null:
		var sprite_local_offset: Vector3 = source_sprite.position
		var ghost_count: int = 5 if is_player else 4
		for i: int in range(ghost_count):
			var t: float = float(i) / float(ghost_count)
			var ghost_pos: Vector3 = start_pos.lerp(end_pos, t) + sprite_local_offset
			var ghost := Sprite3D.new()
			ghost.layers = 2
			ghost.texture = source_sprite.texture
			ghost.region_enabled = source_sprite.region_enabled
			ghost.region_rect = source_sprite.region_rect
			ghost.hframes = source_sprite.hframes
			ghost.vframes = source_sprite.vframes
			ghost.frame = source_sprite.frame
			ghost.flip_h = source_sprite.flip_h
			ghost.pixel_size = source_sprite.pixel_size
			ghost.offset = source_sprite.offset
			ghost.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			ghost.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			ghost.shaded = false
			ghost.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
			ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ghost.render_priority = 6

			# İlk iz daha soluk mavi-gümüş, son iz daha parlak beyaz-camgöbeği
			var start_alpha: float = lerpf(0.82 if is_player else 0.72, 0.45, t)
			var tint: Color = Color(0.68, 0.96, 1.65, start_alpha).lerp(Color(1.55, 1.85, 2.2, start_alpha), t)
			ghost.modulate = tint

			parent.add_child(ghost)
			ghost.global_position = ghost_pos
			ghost.scale = Vector3(source_sprite.scale.x * 1.24, source_sprite.scale.y * 0.88, source_sprite.scale.z)

			var fade_dur: float = lerpf(0.30 if is_player else 0.25, 0.17, t)
			var tw: Tween = ghost.create_tween().set_parallel(true)
			tw.tween_property(ghost, "modulate:a", 0.0, fade_dur) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(ghost, "scale", source_sprite.scale * 0.92, fade_dur) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.chain().tween_callback(ghost.queue_free)

	# 2. Hareket hattı boyunca keskin rüzgar / hız çizgileri (dodge animasyonu olmadan hız hissiyatı)
	var dash_delta: Vector3 = end_pos - start_pos
	dash_delta.y = 0.0
	var dash_len: float = dash_delta.length()
	if dash_len > 0.15:
		var dash_dir: Vector3 = dash_delta / dash_len
		var perp_dir := Vector3(-dash_dir.z, 0.0, dash_dir.x)
		var streak_count: int = 3 if is_player else 2
		for s_idx: int in range(streak_count):
			var streak := MeshInstance3D.new()
			streak.layers = 4
			streak.mesh = _get_dodge_streak_box()
			streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

			var streak_mat := StandardMaterial3D.new()
			streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			streak_mat.albedo_color = Color(1.55, 2.25, 2.85, 0.88 if is_player else 0.72)
			streak.material_override = streak_mat

			parent.add_child(streak)
			var y_off: float = 0.26 + float(s_idx) * 0.24
			var side_off: float = (float(s_idx) - float(streak_count - 1) * 0.5) * 0.18
			var mid_pos: Vector3 = start_pos.lerp(end_pos, 0.45) + Vector3(0.0, y_off, 0.0) + perp_dir * side_off
			streak.global_position = mid_pos
			streak.rotation.y = atan2(dash_dir.x, dash_dir.z)
			streak.scale = Vector3(1.0, 1.0, maxf(0.45, dash_len * 0.95))

			var s_tw: Tween = streak.create_tween().set_parallel(true)
			s_tw.tween_property(streak, "global_position", end_pos + Vector3(0.0, y_off, 0.0) + perp_dir * side_off, 0.14) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			s_tw.tween_property(streak, "scale:z", 0.08, 0.16) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			s_tw.tween_property(streak_mat, "albedo_color:a", 0.0, 0.16) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			s_tw.chain().tween_callback(streak.queue_free)

	# 3. Çıkış noktasında keskin dikey hız halkası (sonic snap ring)
	if particles_globally_enabled:
		var ring := MeshInstance3D.new()
		ring.layers = 4
		ring.mesh = _get_clash_ring()
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ring_mat.albedo_color = Color(1.55, 2.35, 3.0, 0.95 if is_player else 0.85)
		ring.material_override = ring_mat

		parent.add_child(ring)
		ring.global_position = start_pos + Vector3(0.0, 0.14, 0.0)
		ring.scale = Vector3(0.24, 1.0, 0.24)

		var target_ring_scale: float = 1.78 if is_player else 1.45
		var ring_tw: Tween = ring.create_tween().set_parallel(true)
		ring_tw.tween_property(ring, "scale", Vector3(target_ring_scale, 1.0, target_ring_scale), 0.20) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		ring_tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.20) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		ring_tw.chain().tween_callback(ring.queue_free)

		# 4. Hızlı gümüş-camgöbeği kıvılcım çizgisi
		var sparks := CPUParticles3D.new()
		sparks.layers = 4
		sparks.mesh = _get_hit_box()
		sparks.material_override = _get_hit_material(Color(0.55, 0.92, 1.0, 1.0))
		var burst_dir: Vector3 = (-dash_delta.normalized()) if dash_delta.length_squared() > 0.001 else Vector3.UP
		sparks.one_shot = true
		sparks.emitting = false
		sparks.explosiveness = 1.0
		sparks.amount = 14 if is_player else 10
		sparks.lifetime = 0.22
		sparks.direction = Vector3(burst_dir.x, 0.25, burst_dir.z).normalized()
		sparks.spread = 46.0
		sparks.initial_velocity_min = 2.8
		sparks.initial_velocity_max = 5.8
		sparks.gravity = Vector3(0.0, -2.0, 0.0)
		sparks.scale_amount_min = 0.48
		sparks.scale_amount_max = 1.0
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		parent.add_child(sparks)
		sparks.global_position = start_pos + Vector3(0.0, 0.38, 0.0)
		sparks.emitting = true

		var spark_cleanup: Tween = sparks.create_tween()
		spark_cleanup.tween_interval(sparks.lifetime + 0.14)
		spark_cleanup.tween_callback(sparks.queue_free)


## Yumruk yiyen taraftan yere doğru kan sıçraması + zeminde ölçülü kan lekesi (Decal).
static func spawn_blood_splash(
	parent: Node,
	world_pos: Vector3,
	hit_direction: Vector3,
	is_lethal: bool = false
) -> void:
	if not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	var flat_dir := Vector3(hit_direction.x, 0.0, hit_direction.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	else:
		flat_dir = flat_dir.normalized()

	# 1. Yumruk yiyen taraftan yere doğru yay çizen kan damlacıkları
	if particles_globally_enabled:
		var blood := CPUParticles3D.new()
		blood.layers = 4
		blood.mesh = _get_blood_drop_box()
		blood.one_shot = true
		blood.emitting = false
		blood.explosiveness = 0.92
		blood.amount = 24 if is_lethal else 7
		blood.lifetime = 0.44 if is_lethal else 0.28
		blood.direction = Vector3(flat_dir.x, 0.42, flat_dir.z).normalized()
		blood.spread = 52.0 if is_lethal else 38.0
		blood.initial_velocity_min = 1.9
		blood.initial_velocity_max = 4.8 if is_lethal else 3.3
		blood.gravity = Vector3(0.0, -14.5, 0.0)
		blood.scale_amount_min = 0.65 if is_lethal else 0.55
		blood.scale_amount_max = 1.45 if is_lethal else 1.0
		blood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		parent.add_child(blood)
		blood.global_position = world_pos + Vector3(0.0, 0.44, 0.0) + flat_dir * 0.12
		blood.emitting = true

		var cleanup: Tween = blood.create_tween()
		cleanup.tween_interval(blood.lifetime + 0.16)
		cleanup.tween_callback(blood.queue_free)

	# 2. Zemine düşen kan lekeleri (Decal, sadece zemin layer 1'e yansır)
	var perp := Vector3(-flat_dir.z, 0.0, flat_dir.x)
	if is_lethal:
		# Ölen düşmanın tam altında yere yayılan büyük kan gölü
		var pool_offset := Vector3(randf_range(-0.18, 0.18), 0.0, randf_range(-0.18, 0.18))
		var pool_size: float = randf_range(1.85, 2.55)
		_spawn_ground_blood_decal(parent, world_pos + pool_offset, pool_size, 0.05, 0.65)

		# Darbe yönünde fışkıran ana kan birikintisi
		var main_offset: Vector3 = flat_dir * randf_range(0.35, 0.95) + perp * randf_range(-0.35, 0.35)
		var main_size: float = randf_range(1.45, 2.05)
		_spawn_ground_blood_decal(parent, world_pos + main_offset, main_size, 0.08, 0.42)

		# Etrafa ve darbe yönüne yayılan bol miktarda ek kan lekeleri
		for k: int in range(6):
			var spread_dir: Vector3 = flat_dir * randf_range(-0.45, 1.85) + perp * randf_range(-1.15, 1.15)
			var extra_size: float = randf_range(0.65, 1.35)
			_spawn_ground_blood_decal(parent, world_pos + spread_dir, extra_size, 0.10 + float(k) * 0.045, 0.32)
	else:
		var main_offset: Vector3 = flat_dir * randf_range(0.25, 0.72) + perp * randf_range(-0.26, 0.26)
		var main_size: float = randf_range(0.85, 1.20)
		_spawn_ground_blood_decal(parent, world_pos + main_offset, main_size, 0.07)

		# İkincil sıçrama damlası
		var extra_offset: Vector3 = flat_dir * randf_range(0.45, 1.25) + perp * randf_range(-0.55, 0.55)
		var extra_size: float = randf_range(0.42, 0.68)
		_spawn_ground_blood_decal(parent, world_pos + extra_offset, extra_size, 0.11)


static func _spawn_ground_blood_decal(
	parent: Node,
	approx_pos: Vector3,
	splat_size: float,
	appear_delay: float,
	grow_duration: float = 0.14
) -> void:
	# Geçersiz referansları temizle ve maksimum leke sınırını koru
	var i: int = _active_blood_decals.size() - 1
	while i >= 0:
		if not is_instance_valid(_active_blood_decals[i]):
			_active_blood_decals.remove_at(i)
		i -= 1

	while _active_blood_decals.size() >= MAX_BLOOD_DECALS:
		var oldest: Decal = _active_blood_decals.pop_front() as Decal
		if is_instance_valid(oldest):
			var fade_old: Tween = oldest.create_tween()
			fade_old.tween_property(oldest, "modulate:a", 0.0, 0.45)
			fade_old.tween_callback(oldest.queue_free)

	var ground_pos: Vector3 = approx_pos
	var world_3d: World3D = null
	if parent is Node3D:
		world_3d = (parent as Node3D).get_world_3d()
	elif parent.get_viewport() != null:
		world_3d = parent.get_viewport().world_3d

	if world_3d != null and world_3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
			approx_pos + Vector3(0.0, 0.9, 0.0),
			approx_pos + Vector3(0.0, -1.8, 0.0),
			1
		)
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return
		ground_pos = hit.get("position") as Vector3

	var decal := Decal.new()
	decal.texture_albedo = _get_blood_decal_texture()
	decal.cull_mask = 1
	decal.size = Vector3(splat_size, 0.8, splat_size)
	decal.albedo_mix = 0.94
	decal.upper_fade = 0.25
	decal.lower_fade = 0.25
	decal.modulate = Color(1.0, 1.0, 1.0, 0.0)

	parent.add_child(decal)
	decal.global_position = ground_pos
	decal.rotation.y = randf_range(0.0, TAU)
	decal.scale = Vector3(0.35, 1.0, 0.35)
	_active_blood_decals.append(decal)

	var tw: Tween = decal.create_tween()
	tw.tween_interval(appear_delay)
	tw.tween_property(decal, "scale", Vector3.ONE, grow_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(decal, "modulate:a", 0.95, 0.10)
	tw.tween_interval(55.0)
	tw.tween_property(decal, "modulate:a", 0.0, 2.5)
	tw.tween_callback(func() -> void:
		_active_blood_decals.erase(decal)
		if is_instance_valid(decal):
			decal.queue_free()
	)


## Ölen düşmanın sprite'ını kafa, kollar, gövde ve bacaklara ayırıp yere savurur; yerde kalıp sonra kaybolur.
static func spawn_enemy_dismemberment(
	parent: Node,
	source_sprite: Sprite3D,
	hit_direction: Vector3 = Vector3.ZERO,
	tint_override: Color = Color(0.0, 0.0, 0.0, 0.0),
	stay_duration: float = 6.0,
	fade_duration: float = 1.0
) -> bool:
	if not is_instance_valid(parent) or not is_instance_valid(source_sprite):
		return false
	if source_sprite.texture == null:
		return false

	var slices: Array[Dictionary] = _get_or_build_gib_slices(source_sprite)
	if slices.is_empty():
		return false

	# Geçersiz referansları temizle ve maksimum parça sınırını koru
	var idx_clean: int = _active_gibs.size() - 1
	while idx_clean >= 0:
		if not is_instance_valid(_active_gibs[idx_clean]):
			_active_gibs.remove_at(idx_clean)
		idx_clean -= 1

	while _active_gibs.size() + slices.size() > MAX_ACTIVE_GIBS and not _active_gibs.is_empty():
		var oldest: SpriteGibPiece = _active_gibs.pop_front() as SpriteGibPiece
		if is_instance_valid(oldest):
			oldest.force_fade_out(0.35)

	var sprite_world_pos: Vector3 = source_sprite.global_position
	var sprite_scale: Vector3 = source_sprite.scale
	var px_size: float = source_sprite.pixel_size
	var flip_sign: float = -1.0 if source_sprite.flip_h else 1.0

	# Kamera sağ yönünü al (parçaların tam karakterin silüetinden kopması için)
	var cam_right: Vector3 = Vector3.RIGHT
	var vp: Viewport = parent.get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if is_instance_valid(cam):
		var cr: Vector3 = cam.global_transform.basis.x
		cr.y = 0.0
		if cr.length_squared() > 0.0001:
			cam_right = cr.normalized()

	var flat_hit := Vector3(hit_direction.x, 0.0, hit_direction.z)
	if flat_hit.length_squared() > 0.0001:
		flat_hit = flat_hit.normalized()
	else:
		var ang: float = randf_range(0.0, TAU)
		flat_hit = Vector3(cos(ang), 0.0, sin(ang))

	var base_tint: Color = tint_override if tint_override.a > 0.01 else Color(source_sprite.modulate.r, source_sprite.modulate.g, source_sprite.modulate.b, 1.0)
	base_tint.a = 1.0

	for i: int in range(slices.size()):
		var entry: Dictionary = slices[i]
		var part_name: String = str(entry["part"])
		var piece_tex: ImageTexture = entry["texture"] as ImageTexture
		var offset_px: Vector2 = entry["offset_px"] as Vector2
		if piece_tex == null:
			continue

		var is_heavy: bool = (part_name == "torso" or part_name == "head")
		var piece := SpriteGibPiece.new()
		parent.add_child(piece)
		piece.setup_piece(piece_tex, px_size, sprite_scale, source_sprite.flip_h, base_tint, is_heavy)

		var world_offset: Vector3 = (
			cam_right * (offset_px.x * flip_sign * px_size * sprite_scale.x)
			+ Vector3.UP * (offset_px.y * px_size * sprite_scale.y)
		)
		piece.global_position = sprite_world_pos + world_offset

		# Roblox tarzı eklem kopması: havai fişek gibi uçmak yerine yerinden ağır ve tok şekilde dağılıp yere yığılma
		var rand_angle: float = randf_range(0.0, TAU)
		var radial_dir := Vector3(cos(rand_angle), 0.0, sin(rand_angle))
		var knock_dir: Vector3 = flat_hit
		var fall_side: float = -1.0 if (knock_dir.dot(cam_right) >= 0.0) else 1.0
		var horiz_vel: Vector3 = Vector3.ZERO
		var up_speed: float = 1.6
		var ang_vel: float = 0.0
		var rest_angle: float = fall_side * randf_range(1.25, 1.65)

		match part_name:
			"head":
				# Kafa omuzdan hafifçe fırlayıp ağır bir yayla düşer ve yuvarlanır
				horiz_vel = knock_dir * randf_range(1.1, 2.0) + radial_dir * randf_range(0.5, 1.2)
				up_speed = randf_range(2.6, 3.8)
				ang_vel = fall_side * randf_range(6.5, 10.5)
				rest_angle = fall_side * randf_range(1.1, 2.2)
			"torso":
				# Gövde en ağır parça: çok yükselmeden darbe yönüne devrilir
				horiz_vel = knock_dir * randf_range(0.8, 1.5) + radial_dir * randf_range(0.2, 0.6)
				up_speed = randf_range(1.1, 1.9)
				ang_vel = fall_side * randf_range(3.5, 5.5)
				rest_angle = fall_side * randf_range(1.42, 1.62)
			"arm_l":
				horiz_vel = -cam_right * flip_sign * randf_range(1.2, 2.2) + knock_dir * randf_range(0.6, 1.3) + radial_dir * 0.4
				up_speed = randf_range(1.6, 2.6)
				ang_vel = randf_range(5.0, 9.0)
				rest_angle = randf_range(1.2, 1.75)
			"arm_r":
				horiz_vel = cam_right * flip_sign * randf_range(1.2, 2.2) + knock_dir * randf_range(0.6, 1.3) + radial_dir * 0.4
				up_speed = randf_range(1.6, 2.6)
				ang_vel = -randf_range(5.0, 9.0)
				rest_angle = -randf_range(1.2, 1.75)
			"leg_l":
				# Bacaklar yere yakın kopar, yana açılıp hızla zemine sürtünerek durur
				horiz_vel = -cam_right * flip_sign * randf_range(0.9, 1.7) + knock_dir * randf_range(0.4, 1.0) + radial_dir * 0.45
				up_speed = randf_range(0.8, 1.6)
				ang_vel = randf_range(4.0, 7.5)
				rest_angle = randf_range(1.3, 1.75)
			"leg_r":
				horiz_vel = cam_right * flip_sign * randf_range(0.9, 1.7) + knock_dir * randf_range(0.4, 1.0) + radial_dir * 0.45
				up_speed = randf_range(0.8, 1.6)
				ang_vel = -randf_range(4.0, 7.5)
				rest_angle = -randf_range(1.3, 1.75)

		var launch_vel := Vector3(horiz_vel.x, up_speed, horiz_vel.z)
		var piece_stay: float = stay_duration + randf_range(-0.6, 1.1)
		piece.launch(launch_vel, ang_vel, rest_angle, piece_stay, fade_duration)
		_active_gibs.append(piece)

	return true


static func _get_or_build_gib_slices(source_sprite: Sprite3D) -> Array[Dictionary]:
	var tex: Texture2D = source_sprite.texture
	if tex == null:
		return []

	var frame_rect: Rect2i = _compute_sprite_frame_rect(source_sprite)
	if frame_rect.size.x <= 0 or frame_rect.size.y <= 0:
		return []

	var cache_key: String = "%d_%d_%d_%d_%d" % [
		tex.get_rid().get_id(),
		frame_rect.position.x,
		frame_rect.position.y,
		frame_rect.size.x,
		frame_rect.size.y
	]
	if _gib_slice_cache.has(cache_key):
		return _gib_slice_cache[cache_key] as Array[Dictionary]

	var src_img: Image = tex.get_image()
	if src_img == null:
		return []
	if src_img.is_compressed():
		src_img.decompress()
	if src_img.get_format() != Image.FORMAT_RGBA8:
		src_img.convert(Image.FORMAT_RGBA8)

	var fw: int = frame_rect.size.x
	var fh: int = frame_rect.size.y
	var frame_img: Image = src_img.get_region(frame_rect)

	# Karakterin kare içindeki sıkı piksel sınırlarını (bounding box) bul
	var min_x: int = fw
	var min_y: int = fh
	var max_x: int = -1
	var max_y: int = -1
	for y: int in range(fh):
		for x: int in range(fw):
			if frame_img.get_pixel(x, y).a > 0.1:
				if x < min_x: min_x = x
				if x > max_x: max_x = x
				if y < min_y: min_y = y
				if y > max_y: max_y = y

	var result: Array[Dictionary] = []
	if max_x < min_x or max_y < min_y:
		_gib_slice_cache[cache_key] = result
		return result

	var bw: float = float(max_x - min_x + 1)
	var bh: float = float(max_y - min_y + 1)

	# Kafa, sol kol, gövde, sağ kol, sol bacak, sağ bacak dilimleri (normalize bounding box koordinatları)
	var slice_defs: Array[Dictionary] = [
		{"part": "head",  "x0": 0.00, "x1": 1.00, "y0": 0.00, "y1": 0.30},
		{"part": "arm_l", "x0": 0.00, "x1": 0.36, "y0": 0.30, "y1": 0.65},
		{"part": "torso", "x0": 0.36, "x1": 0.64, "y0": 0.30, "y1": 0.65},
		{"part": "arm_r", "x0": 0.64, "x1": 1.00, "y0": 0.30, "y1": 0.65},
		{"part": "leg_l", "x0": 0.00, "x1": 0.50, "y0": 0.65, "y1": 1.00},
		{"part": "leg_r", "x0": 0.50, "x1": 1.00, "y0": 0.65, "y1": 1.00}
	]

	var frame_center_x: float = float(fw) * 0.5
	var frame_center_y: float = float(fh) * 0.5

	for def: Dictionary in slice_defs:
		var sx0: int = clampi(min_x + int(floor(bw * float(def["x0"]))), min_x, max_x)
		var sx1: int = clampi(min_x + int(ceil(bw * float(def["x1"]))) - 1, sx0, max_x)
		var sy0: int = clampi(min_y + int(floor(bh * float(def["y0"]))), min_y, max_y)
		var sy1: int = clampi(min_y + int(ceil(bh * float(def["y1"]))) - 1, sy0, max_y)

		var p_min_x: int = sx1 + 1
		var p_min_y: int = sy1 + 1
		var p_max_x: int = sx0 - 1
		var p_max_y: int = sy0 - 1
		var opaque_count: int = 0

		for py: int in range(sy0, sy1 + 1):
			for px: int in range(sx0, sx1 + 1):
				if frame_img.get_pixel(px, py).a > 0.1:
					opaque_count += 1
					if px < p_min_x: p_min_x = px
					if px > p_max_x: p_max_x = px
					if py < p_min_y: p_min_y = py
					if py > p_max_y: p_max_y = py

		if opaque_count < 2:
			continue

		var pw: int = p_max_x - p_min_x + 1
		var ph: int = p_max_y - p_min_y + 1
		# 1 piksellik siyah piksel-art dış çizgi (outline) için her kenarda 1px boşluk bırak
		var piece_img := Image.create(pw + 2, ph + 2, false, Image.FORMAT_RGBA8)
		piece_img.fill(Color(0.0, 0.0, 0.0, 0.0))

		for py: int in range(p_min_y, p_max_y + 1):
			for px: int in range(p_min_x, p_max_x + 1):
				var col: Color = frame_img.get_pixel(px, py)
				if col.a > 0.1:
					piece_img.set_pixel(px - p_min_x + 1, py - p_min_y + 1, col)

		# Canlı karakterdeki 8-komşu siyah outline'ı parçaya işle
		var outline_img: Image = piece_img.duplicate() as Image
		var iw: int = pw + 2
		var ih: int = ph + 2
		for iy: int in range(ih):
			for ix: int in range(iw):
				if piece_img.get_pixel(ix, iy).a > 0.1:
					continue
				var has_neighbor: bool = false
				for dy: int in range(-1, 2):
					if has_neighbor:
						break
					for dx: int in range(-1, 2):
						if dx == 0 and dy == 0:
							continue
						var nx: int = ix + dx
						var ny: int = iy + dy
						if nx >= 0 and nx < iw and ny >= 0 and ny < ih:
							if piece_img.get_pixel(nx, ny).a > 0.1:
								has_neighbor = true
								break
				if has_neighbor:
					outline_img.set_pixel(ix, iy, Color(0.0, 0.0, 0.0, 1.0))

		var piece_tex: ImageTexture = ImageTexture.create_from_image(outline_img)
		var piece_cx: float = (float(p_min_x + p_max_x) * 0.5) + 0.5
		var piece_cy: float = (float(p_min_y + p_max_y) * 0.5) + 0.5
		# Image Y aşağı doğru artar; 3D Sprite3D Y yukarı doğru artar
		var offset_px := Vector2(piece_cx - frame_center_x, frame_center_y - piece_cy)

		result.append({
			"part": str(def["part"]),
			"texture": piece_tex,
			"offset_px": offset_px
		})

	_gib_slice_cache[cache_key] = result
	return result


static func _compute_sprite_frame_rect(source_sprite: Sprite3D) -> Rect2i:
	var tex: Texture2D = source_sprite.texture
	if tex == null:
		return Rect2i()

	var tex_w: int = tex.get_width()
	var tex_h: int = tex.get_height()
	var base_rect := Rect2i(0, 0, tex_w, tex_h)
	if source_sprite.region_enabled:
		var r: Rect2 = source_sprite.region_rect
		base_rect = Rect2i(int(round(r.position.x)), int(round(r.position.y)), int(round(r.size.x)), int(round(r.size.y)))

	var hf: int = maxi(1, source_sprite.hframes)
	var vf: int = maxi(1, source_sprite.vframes)
	var clamped_frame: int = clampi(source_sprite.frame, 0, hf * vf - 1)
	var col: int = clamped_frame % hf
	var row: int = clamped_frame / hf
	var cell_w: int = maxi(1, base_rect.size.x / hf)
	var cell_h: int = maxi(1, base_rect.size.y / vf)

	var rx: int = clampi(base_rect.position.x + col * cell_w, 0, maxi(0, tex_w - 1))
	var ry: int = clampi(base_rect.position.y + row * cell_h, 0, maxi(0, tex_h - 1))
	var rw: int = mini(cell_w, tex_w - rx)
	var rh: int = mini(cell_h, tex_h - ry)
	return Rect2i(rx, ry, rw, rh)
