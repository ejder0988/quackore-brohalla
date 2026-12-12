class_name CombatEffects
extends RefCounted

static var particles_globally_enabled: bool = true
static var _shared_hit_box: BoxMesh = null
static var _shared_spark_box: BoxMesh = null
static var _shared_flash_box: BoxMesh = null
static var _shared_blood_drop_box: BoxMesh = null
static var _shared_clash_ring: ArrayMesh = null
static var _hit_mat_cache: Dictionary = {}
static var _blood_decal_textures: Array[ImageTexture] = []
static var _active_blood_decals: Array[Decal] = []
const MAX_BLOOD_DECALS: int = 110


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


## Ultra Instinct (Anubis tarzı) ani sıyrılma: eski konumdan yeni konuma ardıl hayalet silüetler + şok halkası.
static func spawn_ultra_instinct_dodge(
	parent: Node,
	start_pos: Vector3,
	end_pos: Vector3,
	source_sprite: Sprite3D
) -> void:
	if not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	# 1. Eski konumdan yeni konuma 4 adet parlayan gümüş/camgöbeği hayalet silüet (afterimage)
	if is_instance_valid(source_sprite) and source_sprite.texture != null:
		var sprite_local_offset: Vector3 = source_sprite.position
		var ghost_count: int = 4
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
			var start_alpha: float = lerpf(0.72, 0.42, t)
			var tint: Color = Color(0.72, 0.96, 1.55, start_alpha).lerp(Color(1.45, 1.65, 1.95, start_alpha), t)
			ghost.modulate = tint

			parent.add_child(ghost)
			ghost.global_position = ghost_pos
			ghost.scale = Vector3(source_sprite.scale.x * 1.18, source_sprite.scale.y * 0.92, source_sprite.scale.z)

			var fade_dur: float = lerpf(0.26, 0.16, t)
			var tw: Tween = ghost.create_tween().set_parallel(true)
			tw.tween_property(ghost, "modulate:a", 0.0, fade_dur) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(ghost, "scale", source_sprite.scale * 0.94, fade_dur) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.chain().tween_callback(ghost.queue_free)

	# 2. Çıkış noktasında keskin dikey hız halkası (sonic snap ring)
	if particles_globally_enabled:
		var ring := MeshInstance3D.new()
		ring.layers = 4
		ring.mesh = _get_clash_ring()
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ring_mat.albedo_color = Color(1.4, 2.2, 2.8, 0.88)
		ring.material_override = ring_mat

		parent.add_child(ring)
		ring.global_position = start_pos + Vector3(0.0, 0.14, 0.0)
		ring.scale = Vector3(0.22, 1.0, 0.22)

		var ring_tw: Tween = ring.create_tween().set_parallel(true)
		ring_tw.tween_property(ring, "scale", Vector3(1.45, 1.0, 1.45), 0.18) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		ring_tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.18) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		ring_tw.chain().tween_callback(ring.queue_free)

		# 3. Hızlı gümüş-camgöbeği kıvılcım çizgisi
		var sparks := CPUParticles3D.new()
		sparks.layers = 4
		sparks.mesh = _get_hit_box()
		sparks.material_override = _get_hit_material(Color(0.55, 0.92, 1.0, 1.0))
		var dash_vec: Vector3 = end_pos - start_pos
		dash_vec.y = 0.0
		var burst_dir: Vector3 = (-dash_vec.normalized()) if dash_vec.length_squared() > 0.001 else Vector3.UP
		sparks.one_shot = true
		sparks.emitting = false
		sparks.explosiveness = 1.0
		sparks.amount = 10
		sparks.lifetime = 0.20
		sparks.direction = Vector3(burst_dir.x, 0.25, burst_dir.z).normalized()
		sparks.spread = 42.0
		sparks.initial_velocity_min = 2.6
		sparks.initial_velocity_max = 5.4
		sparks.gravity = Vector3(0.0, -2.0, 0.0)
		sparks.scale_amount_min = 0.45
		sparks.scale_amount_max = 0.95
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
		blood.amount = 12 if is_lethal else 7
		blood.lifetime = 0.34 if is_lethal else 0.28
		blood.direction = Vector3(flat_dir.x, 0.42, flat_dir.z).normalized()
		blood.spread = 38.0
		blood.initial_velocity_min = 1.9
		blood.initial_velocity_max = 4.2 if is_lethal else 3.3
		blood.gravity = Vector3(0.0, -14.5, 0.0)
		blood.scale_amount_min = 0.55
		blood.scale_amount_max = 1.2 if is_lethal else 1.0
		blood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		parent.add_child(blood)
		blood.global_position = world_pos + Vector3(0.0, 0.44, 0.0) + flat_dir * 0.12
		blood.emitting = true

		var cleanup: Tween = blood.create_tween()
		cleanup.tween_interval(blood.lifetime + 0.16)
		cleanup.tween_callback(blood.queue_free)

	# 2. Zemine düşen kan lekeleri (Decal, sadece zemin layer 1'e yansır)
	var perp := Vector3(-flat_dir.z, 0.0, flat_dir.x)
	var main_offset: Vector3 = flat_dir * randf_range(0.25, 0.72) + perp * randf_range(-0.26, 0.26)
	var main_size: float = randf_range(1.05, 1.45) if is_lethal else randf_range(0.85, 1.20)
	_spawn_ground_blood_decal(parent, world_pos + main_offset, main_size, 0.07)

	# İkincil sıçrama damlaları (her vuruşta 1, öldürücü vuruşta 2 ekstra leke)
	var extra_count: int = 2 if is_lethal else 1
	for k: int in range(extra_count):
		var extra_offset: Vector3 = flat_dir * randf_range(0.45, 1.25) + perp * randf_range(-0.55, 0.55)
		var extra_size: float = randf_range(0.48, 0.82) if is_lethal else randf_range(0.42, 0.68)
		_spawn_ground_blood_decal(parent, world_pos + extra_offset, extra_size, 0.11 + float(k) * 0.04)


static func _spawn_ground_blood_decal(
	parent: Node,
	approx_pos: Vector3,
	splat_size: float,
	appear_delay: float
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
	tw.tween_property(decal, "scale", Vector3.ONE, 0.14) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(decal, "modulate:a", 0.95, 0.10)
	tw.tween_interval(55.0)
	tw.tween_property(decal, "modulate:a", 0.0, 2.5)
	tw.tween_callback(func() -> void:
		_active_blood_decals.erase(decal)
		if is_instance_valid(decal):
			decal.queue_free()
	)
