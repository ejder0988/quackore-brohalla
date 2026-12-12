class_name CombatEffects
extends RefCounted

static var particles_globally_enabled: bool = true
static var _shared_hit_box: BoxMesh = null
static var _shared_spark_box: BoxMesh = null
static var _shared_flash_box: BoxMesh = null
static var _shared_clash_ring: ArrayMesh = null
static var _hit_mat_cache: Dictionary = {}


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
