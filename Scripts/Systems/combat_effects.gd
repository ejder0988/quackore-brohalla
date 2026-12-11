class_name CombatEffects
extends RefCounted


static func spawn_hit_sparks(parent: Node, world_pos: Vector3, impact_dir: Vector3, accent_color: Color) -> void:
	if not is_instance_valid(parent):
		return

	var particles := CPUParticles3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.09, 0.09, 0.09)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = accent_color.lerp(Color.WHITE, 0.55) * 1.4
	mat.albedo_color.a = 1.0
	box_mesh.material = mat

	var dir: Vector3 = Vector3(impact_dir.x, 0.35, impact_dir.z)
	if dir.length_squared() < 0.0001:
		dir = Vector3(0.0, 1.0, 0.0)
	else:
		dir = dir.normalized()

	particles.mesh = box_mesh
	particles.one_shot = true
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
	if not is_instance_valid(parent):
		return

	var clash_pos: Vector3 = midpoint + Vector3(0.0, 0.44, 0.0)

	# 1. Parlak sarı/beyaz piksel blok kıvılcımları
	var sparks := CPUParticles3D.new()
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.11, 0.11, 0.11)

	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = Color(2.6, 2.3, 1.1, 1.0)
	spark_mesh.material = spark_mat

	sparks.mesh = spark_mesh
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 16
	sparks.lifetime = 0.30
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
	spark_cleanup.tween_interval(sparks.lifetime + 0.2)
	spark_cleanup.tween_callback(sparks.queue_free)

	# 2. Hızlı büyüyüp kaybolan 3D şok halkası
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.24
	torus.outer_radius = 0.36
	torus.rings = 20
	torus.ring_segments = 8
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_mat.albedo_color = Color(2.2, 2.4, 2.8, 0.95)
	ring.material_override = ring_mat

	parent.add_child(ring)
	ring.global_position = clash_pos
	ring.scale = Vector3(0.25, 0.12, 0.25)

	var ring_tween: Tween = ring.create_tween().set_parallel(true)
	ring_tween.tween_property(ring, "scale", Vector3(1.55, 0.08, 1.55), 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ring_tween.tween_property(ring_mat, "albedo_color:a", 0.0, 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ring_tween.chain().tween_callback(ring.queue_free)

	# 3. Merkezde belirgin kare/elmas blok parlaması
	var flash := MeshInstance3D.new()
	var flash_mesh := BoxMesh.new()
	flash_mesh.size = Vector3(0.38, 0.38, 0.38)
	flash.mesh = flash_mesh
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
