class_name CombatEffects
extends RefCounted

static var particles_globally_enabled: bool = true
static var blood_decals_visible: bool = true

static var _shared_hit_box: BoxMesh = null
static var _shared_spark_box: BoxMesh = null
static var _shared_flash_box: BoxMesh = null
static var _shared_blood_drop_box: BoxMesh = null
static var _shared_clash_ring: ArrayMesh = null
static var _shared_dodge_streak_box: BoxMesh = null
static var _hit_mat_cache: Dictionary = {}
static var _blood_splat_texture: ImageTexture = null
static var _blood_splat_material: StandardMaterial3D = null
static var _blood_splat_quad: QuadMesh = null

static var _gib_slice_cache: Dictionary = {}
static var _decoded_image_cache: Dictionary = {}
static var _active_gibs: Array[SpriteGibPiece] = []
static var _gore_part_textures: Array[ImageTexture] = []
static var _gore_parts_loaded: bool = false

const GORE_SPRITE_SHEET_PATH: String = "res://Sprites/GoreV1.png"
const GORE_CELL_SIZE: int = 16
const MAX_BLOOD_SPLATS: int = 180
const MAX_ACTIVE_GIBS: int = 96
const GPU_PARTICLE_POOL_SIZE: int = 14

static var _vfx_pool_scene_id: int = -1
static var _vfx_gpu_pool: Array[GPUParticles3D] = []
static var _vfx_gpu_mats: Array[ParticleProcessMaterial] = []
static var _vfx_gpu_cursor: int = 0

static var _blood_pool_scene_id: int = -1
static var _blood_pool_manager: _BloodSplatPoolNode = null


## Tek MultiMeshInstance3D ile tüm zemin kan lekelerini 1 draw call'da yöneten hafif düğüm.
class _BloodSplatPoolNode extends Node:
	const CAPACITY: int = 180
	const STAY_DURATION: float = 28.0
	const FADE_DURATION: float = 2.2

	var mm_inst: MultiMeshInstance3D = null
	var mm: MultiMesh = null
	var _active: PackedByteArray = PackedByteArray()
	var _age: PackedFloat32Array = PackedFloat32Array()
	var _delay: PackedFloat32Array = PackedFloat32Array()
	var _grow_dur: PackedFloat32Array = PackedFloat32Array()
	var _target_size: PackedFloat32Array = PackedFloat32Array()
	var _rot_y: PackedFloat32Array = PackedFloat32Array()
	var _pos: PackedVector3Array = PackedVector3Array()
	var _tint: PackedColorArray = PackedColorArray()
	var _cursor: int = 0
	var _active_count: int = 0

	func setup(quad: QuadMesh, mat: StandardMaterial3D, is_visible: bool) -> void:
		name = "BloodSplatMultiMeshPool"
		_active.resize(CAPACITY)
		_age.resize(CAPACITY)
		_delay.resize(CAPACITY)
		_grow_dur.resize(CAPACITY)
		_target_size.resize(CAPACITY)
		_rot_y.resize(CAPACITY)
		_pos.resize(CAPACITY)
		_tint.resize(CAPACITY)

		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = CAPACITY
		var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
		for i: int in range(CAPACITY):
			_active[i] = 0
			mm.set_instance_transform(i, hidden_xf)
			mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))

		mm_inst = MultiMeshInstance3D.new()
		mm_inst.name = "BloodSplatMultiMesh"
		mm_inst.layers = 1
		mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mm_inst.extra_cull_margin = 48.0
		mm_inst.material_override = mat
		mm_inst.multimesh = mm
		mm_inst.visible = is_visible
		add_child(mm_inst)
		set_process(false)

	func add_splat(world_pos: Vector3, splat_size: float, appear_delay: float, grow_duration: float) -> void:
		if mm == null:
			return
		var idx: int = _cursor
		_cursor = (_cursor + 1) % CAPACITY
		if _active[idx] == 0:
			_active[idx] = 1
			_active_count += 1
		_age[idx] = 0.0
		_delay[idx] = maxf(0.0, appear_delay)
		_grow_dur[idx] = maxf(0.05, grow_duration)
		_target_size[idx] = splat_size
		_rot_y[idx] = randf_range(0.0, TAU)
		# Hafif Y mikro ofseti z-fighting'i önler
		_pos[idx] = Vector3(world_pos.x, world_pos.y + 0.014 + float(idx % 7) * 0.0006, world_pos.z)
		var shade: float = randf_range(0.84, 1.08)
		_tint[idx] = Color(shade, shade * 0.96, shade * 0.96, 1.0)
		mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), _pos[idx]))
		mm.set_instance_color(idx, Color(shade, shade, shade, 0.0))
		set_process(true)

	func clear_all() -> void:
		if mm == null:
			return
		var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
		for i: int in range(CAPACITY):
			if _active[i] != 0:
				_active[i] = 0
				mm.set_instance_transform(i, hidden_xf)
				mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
		_active_count = 0
		set_process(false)

	func set_splats_visible(is_vis: bool) -> void:
		if is_instance_valid(mm_inst):
			mm_inst.visible = is_vis

	func _process(delta: float) -> void:
		if _active_count <= 0 or mm == null:
			set_process(false)
			return

		var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
		var alive: int = 0
		for i: int in range(CAPACITY):
			if _active[i] == 0:
				continue
			var prev_age: float = _age[i]
			var age: float = prev_age + delta
			_age[i] = age

			var d: float = _delay[i]
			var g: float = _grow_dur[i]
			var fade_start: float = d + g + STAY_DURATION
			var total_life: float = fade_start + FADE_DURATION

			if age >= total_life:
				_active[i] = 0
				mm.set_instance_transform(i, hidden_xf)
				mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
				continue

			alive += 1
			if age < d:
				continue

			var t_after_delay: float = age - d
			if t_after_delay <= g + delta:
				var grow_t: float = clampf(t_after_delay / g, 0.0, 1.0)
				# Ease out quad
				var eased: float = 1.0 - (1.0 - grow_t) * (1.0 - grow_t)
				var s: float = lerpf(0.35, 1.0, eased) * _target_size[i]
				var rot_basis: Basis = Basis(Vector3.UP, _rot_y[i]).scaled(Vector3(s, 1.0, s))
				mm.set_instance_transform(i, Transform3D(rot_basis, _pos[i]))
				var alpha_in: float = clampf(t_after_delay / 0.10, 0.0, 1.0) * 0.94
				var c_in: Color = _tint[i]
				mm.set_instance_color(i, Color(c_in.r, c_in.g, c_in.b, alpha_in))
			elif age >= fade_start:
				var fade_t: float = clampf((age - fade_start) / FADE_DURATION, 0.0, 1.0)
				var alpha_out: float = (1.0 - fade_t) * 0.94
				var c_out: Color = _tint[i]
				mm.set_instance_color(i, Color(c_out.r, c_out.g, c_out.b, alpha_out))

		_active_count = alive
		if _active_count <= 0:
			set_process(false)


static func set_blood_decals_visible(enabled: bool) -> void:
	blood_decals_visible = enabled
	if is_instance_valid(_blood_pool_manager):
		_blood_pool_manager.set_splats_visible(enabled)


static func stop_all_pooled_particles() -> void:
	for em: GPUParticles3D in _vfx_gpu_pool:
		if is_instance_valid(em):
			em.emitting = false
			em.visible = false
	CombatVFXPool.stop_all()


static func clear_blood_splats() -> void:
	if is_instance_valid(_blood_pool_manager):
		_blood_pool_manager.clear_all()


static func _ensure_vfx_gpu_pool(host: Node) -> void:
	var host_id: int = host.get_instance_id()
	if _vfx_pool_scene_id == host_id and not _vfx_gpu_pool.is_empty() and is_instance_valid(_vfx_gpu_pool[0]):
		return

	_vfx_pool_scene_id = host_id
	_vfx_gpu_pool.clear()
	_vfx_gpu_mats.clear()
	_vfx_gpu_cursor = 0

	var holder := Node3D.new()
	holder.name = "CombatVFXGPUPool"
	host.add_child(holder)

	var default_box: BoxMesh = _get_hit_box()
	for i: int in range(GPU_PARTICLE_POOL_SIZE):
		var proc_mat := ParticleProcessMaterial.new()
		proc_mat.direction = Vector3(0.0, 1.0, 0.0)
		proc_mat.spread = 58.0
		proc_mat.initial_velocity_min = 2.0
		proc_mat.initial_velocity_max = 4.0
		proc_mat.gravity = Vector3(0.0, -9.5, 0.0)

		var emitter := GPUParticles3D.new()
		emitter.name = "CombatVFXGPU_%d" % i
		emitter.layers = 4
		emitter.local_coords = false
		emitter.one_shot = true
		emitter.explosiveness = 0.95
		emitter.emitting = false
		emitter.visible = false
		emitter.amount = 10
		emitter.lifetime = 0.28
		emitter.visibility_aabb = AABB(Vector3(-4.0, -4.0, -4.0), Vector3(8.0, 8.0, 8.0))
		emitter.process_material = proc_mat
		emitter.draw_pass_1 = default_box
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		emitter.finished.connect(_on_vfx_emitter_finished.bind(emitter))
		holder.add_child(emitter)

		_vfx_gpu_pool.append(emitter)
		_vfx_gpu_mats.append(proc_mat)


static func _on_vfx_emitter_finished(emitter: GPUParticles3D) -> void:
	if is_instance_valid(emitter) and not emitter.emitting:
		emitter.visible = false


static func _acquire_vfx_slot(host: Node) -> int:
	_ensure_vfx_gpu_pool(host)
	var n: int = _vfx_gpu_pool.size()
	if n == 0:
		return -1
	for i: int in range(n):
		var idx: int = (_vfx_gpu_cursor + i) % n
		var em: GPUParticles3D = _vfx_gpu_pool[idx]
		if is_instance_valid(em) and not em.emitting:
			_vfx_gpu_cursor = (idx + 1) % n
			return idx
	var chosen: int = _vfx_gpu_cursor
	_vfx_gpu_cursor = (_vfx_gpu_cursor + 1) % n
	return chosen


static func _emit_gpu_burst(
	parent: Node,
	world_pos: Vector3,
	draw_mesh: Mesh,
	mat_override: Material,
	amount: int,
	lifetime: float,
	explosiveness: float,
	direction: Vector3,
	spread: float,
	vel_min: float,
	vel_max: float,
	gravity: Vector3,
	scale_min: float,
	scale_max: float,
	use_ring_emission: bool = false,
	ring_radius: float = 0.30,
	ring_inner: float = 0.12
) -> void:
	var slot: int = _acquire_vfx_slot(parent)
	if slot < 0:
		return
	var emitter: GPUParticles3D = _vfx_gpu_pool[slot]
	var proc_mat: ParticleProcessMaterial = _vfx_gpu_mats[slot]
	if not is_instance_valid(emitter) or proc_mat == null:
		return

	if use_ring_emission:
		proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		proc_mat.emission_ring_axis = Vector3.UP
		proc_mat.emission_ring_height = 0.05
		proc_mat.emission_ring_radius = ring_radius
		proc_mat.emission_ring_inner_radius = ring_inner
	else:
		proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT

	proc_mat.direction = direction
	proc_mat.spread = spread
	proc_mat.initial_velocity_min = vel_min
	proc_mat.initial_velocity_max = vel_max
	proc_mat.gravity = gravity
	proc_mat.scale_min = scale_min
	proc_mat.scale_max = scale_max

	emitter.draw_pass_1 = draw_mesh
	emitter.material_override = mat_override
	if emitter.amount != amount:
		emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.explosiveness = explosiveness
	emitter.global_position = world_pos
	emitter.visible = true
	emitter.restart()
	emitter.emitting = true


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


static func _get_blood_splat_resources() -> void:
	if _blood_splat_texture == null:
		_blood_splat_texture = _generate_blood_splatter_texture(43)
	if _blood_splat_material == null:
		_blood_splat_material = StandardMaterial3D.new()
		_blood_splat_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blood_splat_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blood_splat_material.vertex_color_use_as_albedo = true
		_blood_splat_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_blood_splat_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_blood_splat_material.albedo_texture = _blood_splat_texture
		_blood_splat_material.render_priority = -3
	if _blood_splat_quad == null:
		_blood_splat_quad = QuadMesh.new()
		_blood_splat_quad.size = Vector2(1.0, 1.0)
		_blood_splat_quad.orientation = PlaneMesh.FACE_Y


static func _ensure_blood_pool(parent: Node) -> _BloodSplatPoolNode:
	var host_id: int = parent.get_instance_id()
	if _blood_pool_scene_id == host_id and is_instance_valid(_blood_pool_manager):
		return _blood_pool_manager

	_get_blood_splat_resources()
	_blood_pool_scene_id = host_id
	_blood_pool_manager = _BloodSplatPoolNode.new()
	parent.add_child(_blood_pool_manager)
	_blood_pool_manager.setup(_blood_splat_quad, _blood_splat_material, blood_decals_visible)
	return _blood_pool_manager


static func _generate_blood_splatter_texture(seed_val: int) -> ImageTexture:
	var res: int = 32
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var blobs: Array[Dictionary] = []
	blobs.append({
		"cx": float(res) * 0.5 + rng.randf_range(-1.5, 1.5),
		"cy": float(res) * 0.5 + rng.randf_range(-1.5, 1.5),
		"rx": rng.randf_range(5.2, 7.2),
		"ry": rng.randf_range(4.2, 6.4)
	})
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


static func spawn_gib_thud_dust(parent: Node, world_pos: Vector3) -> void:
	if not particles_globally_enabled or not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return
	_emit_gpu_burst(
		parent,
		world_pos,
		_get_hit_box(),
		_get_hit_material(Color(0.80, 0.78, 0.72, 1.0)),
		3,
		0.20,
		1.0,
		Vector3(0.0, 0.6, 0.0),
		85.0,
		0.6,
		1.4,
		Vector3(0.0, -4.0, 0.0),
		0.35,
		0.65
	)


static func spawn_spawn_puff(parent: Node, world_pos: Vector3, accent_color: Color) -> void:
	if not particles_globally_enabled or not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	var puff_pos: Vector3 = world_pos + Vector3(0.0, 0.12, 0.0)
	_emit_gpu_burst(
		parent,
		puff_pos,
		_get_hit_box(),
		_get_hit_material(accent_color.lerp(Color(0.92, 0.90, 0.82, 1.0), 0.55)),
		8,
		0.34,
		0.92,
		Vector3(0.0, 1.0, 0.0),
		68.0,
		1.1,
		2.4,
		Vector3(0.0, -4.5, 0.0),
		0.55,
		1.05,
		true,
		0.30,
		0.12
	)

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


## Takıma katılma halkası: ayak altından dışa doğru büyüyüp saydamlaşan Unshaded halka.
## Paylaşımlı mesh + tek materyal, iki Tween; GPU partikülü kullanmaz.
static func spawn_recruit_ripple(
	parent: Node,
	world_pos: Vector3,
	ring_color: Color,
	duration: float = 0.45,
	end_scale: float = 2.6
) -> void:
	if not is_instance_valid(parent):
		return

	var ring := MeshInstance3D.new()
	ring.layers = 4
	ring.mesh = _get_recruit_ring()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_mat.albedo_color = Color(ring_color.r, ring_color.g, ring_color.b, 0.95)
	ring.material_override = ring_mat

	parent.add_child(ring)
	ring.global_position = world_pos + Vector3(0.0, 0.04, 0.0)
	ring.scale = Vector3(0.35, 1.0, 0.35)

	var t: Tween = ring.create_tween().set_parallel(true)
	t.tween_property(ring, "scale", Vector3(end_scale, 1.0, end_scale), duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(ring_mat, "albedo_color:a", 0.0, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(ring.queue_free)


static var _shared_recruit_ring: ArrayMesh = null


static func _get_recruit_ring() -> ArrayMesh:
	if _shared_recruit_ring != null:
		return _shared_recruit_ring
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in: float = 0.40
	var r_out: float = 0.50
	var segs: int = 28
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
	_shared_recruit_ring = st.commit()
	return _shared_recruit_ring


## Eski dağınık darbe kıvılcımı yerine CombatVFXPool'un yönlü kıvılcım + piksel yıldızını kullanır
## (sınıf yeteneği / fırlatma çarpması gibi melee dışı çağıranlar için uyumluluk sarmalayıcısı).
static func spawn_hit_sparks(parent: Node, world_pos: Vector3, impact_dir: Vector3, _accent_color: Color) -> void:
	if not particles_globally_enabled or not is_instance_valid(parent):
		return
	var pool: CombatVFXPool = CombatVFXPool.get_pool(parent)
	if pool != null:
		pool.spawn_hit_impact(world_pos + Vector3(0.0, 0.38, 0.0), impact_dir, 1.0)


static func spawn_block_clash(parent: Node, midpoint: Vector3) -> void:
	if not particles_globally_enabled or not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return

	var clash_pos: Vector3 = midpoint + Vector3(0.0, 0.44, 0.0)

	# 1. Parlak sarı/beyaz piksel blok kıvılcımları (havuzlu GPU)
	_emit_gpu_burst(
		parent,
		clash_pos,
		_get_spark_box(),
		null,
		14,
		0.28,
		1.0,
		Vector3(0.0, 0.4, 0.0),
		180.0,
		3.2,
		6.2,
		Vector3(0.0, -8.0, 0.0),
		0.75,
		1.35
	)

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

	_emit_gpu_burst(
		parent,
		world_pos + Vector3(0.0, 0.32, 0.0),
		_get_hit_box(),
		_get_hit_material(Color(0.35, 0.96, 0.62, 1.0)),
		6,
		0.22,
		0.95,
		Vector3(0.0, 0.8, 0.0),
		80.0,
		1.4,
		2.8,
		Vector3(0.0, -3.5, 0.0),
		0.55,
		0.95
	)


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
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active() and SquadManager.match_state != SquadManager.MatchState.GAME_OVER:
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

	# 2. Hareket hattı boyunca keskin rüzgar / hız çizgileri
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

		# 4. Hızlı gümüş-camgöbeği kıvılcım çizgisi (havuzlu GPU)
		var burst_dir: Vector3 = (-dash_delta.normalized()) if dash_delta.length_squared() > 0.001 else Vector3.UP
		_emit_gpu_burst(
			parent,
			start_pos + Vector3(0.0, 0.38, 0.0),
			_get_hit_box(),
			_get_hit_material(Color(0.55, 0.92, 1.0, 1.0)),
			14 if is_player else 10,
			0.22,
			1.0,
			Vector3(burst_dir.x, 0.25, burst_dir.z).normalized(),
			46.0,
			2.8,
			5.8,
			Vector3(0.0, -2.0, 0.0),
			0.48,
			1.0
		)


## Yumruk yiyen taraftan yere doğru kan sıçraması + tek MultiMesh havuzunda zemin kan lekeleri.
static func spawn_blood_splash(
	parent: Node,
	world_pos: Vector3,
	hit_direction: Vector3,
	is_lethal: bool = false
) -> void:
	if not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active() and SquadManager.match_state != SquadManager.MatchState.GAME_OVER:
		return

	if is_instance_valid(AudioManager):
		AudioManager.play_blood_splash(world_pos, is_lethal)

	var flat_dir := Vector3(hit_direction.x, 0.0, hit_direction.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	else:
		flat_dir = flat_dir.normalized()

	# 1. Yumruk yiyen taraftan yere doğru yay çizen kan damlacıkları (havuzlu GPU)
	if particles_globally_enabled:
		_emit_gpu_burst(
			parent,
			world_pos + Vector3(0.0, 0.44, 0.0) + flat_dir * 0.12,
			_get_blood_drop_box(),
			null,
			34 if is_lethal else 7,
			0.52 if is_lethal else 0.26,
			0.92,
			Vector3(flat_dir.x, 0.48, flat_dir.z).normalized(),
			62.0 if is_lethal else 38.0,
			2.4 if is_lethal else 1.9,
			5.8 if is_lethal else 3.2,
			Vector3(0.0, -14.5, 0.0),
			0.75 if is_lethal else 0.55,
			1.65 if is_lethal else 1.0
		)
		if is_lethal:
			# Ölüm anında her yöne patlayan ikinci kan fışkırması
			_emit_gpu_burst(
				parent,
				world_pos + Vector3(0.0, 0.38, 0.0),
				_get_blood_drop_box(),
				null,
				26,
				0.58,
				0.95,
				Vector3.UP,
				85.0,
				2.0,
				5.2,
				Vector3(0.0, -15.5, 0.0),
				0.65,
				1.50
			)

	# 2. Zemine düşen kan lekeleri (tek raycast + tek MultiMesh havuzu -> 0 Decal düğümü)
	var world_3d: World3D = null
	if parent is Node3D:
		world_3d = (parent as Node3D).get_world_3d()
	elif parent.get_viewport() != null:
		world_3d = parent.get_viewport().world_3d

	var ground_y: float = world_pos.y - 0.45
	if world_3d != null and world_3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
			world_pos + Vector3(0.0, 0.9, 0.0),
			world_pos + Vector3(0.0, -1.8, 0.0),
			1
		)
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return
		ground_y = (hit.get("position") as Vector3).y

	var pool: _BloodSplatPoolNode = _ensure_blood_pool(parent)
	var perp := Vector3(-flat_dir.z, 0.0, flat_dir.x)

	if is_lethal:
		var pool_offset := Vector3(randf_range(-0.18, 0.18), 0.0, randf_range(-0.18, 0.18))
		pool.add_splat(
			Vector3(world_pos.x + pool_offset.x, ground_y, world_pos.z + pool_offset.z),
			randf_range(2.15, 2.95),
			0.04,
			0.62
		)
		var main_offset: Vector3 = flat_dir * randf_range(0.35, 1.05) + perp * randf_range(-0.36, 0.36)
		pool.add_splat(
			Vector3(world_pos.x + main_offset.x, ground_y, world_pos.z + main_offset.z),
			randf_range(1.55, 2.20),
			0.07,
			0.44
		)
		var extra_splats: int = randi_range(6, 8)
		for k: int in range(extra_splats):
			var spread_dir: Vector3 = flat_dir * randf_range(-0.85, 2.15) + perp * randf_range(-1.45, 1.45)
			pool.add_splat(
				Vector3(world_pos.x + spread_dir.x, ground_y, world_pos.z + spread_dir.z),
				randf_range(0.70, 1.45),
				0.08 + float(k) * 0.032,
				0.30
			)
	else:
		var main_offset: Vector3 = flat_dir * randf_range(0.25, 0.68) + perp * randf_range(-0.24, 0.24)
		pool.add_splat(
			Vector3(world_pos.x + main_offset.x, ground_y, world_pos.z + main_offset.z),
			randf_range(0.82, 1.15),
			0.07,
			0.14
		)


## Gore parçası yere çarptığında doğrudan bilinen zemin yüksekliğine küçük kan lekesi bırakır (raycast gerektirmez).
static func spawn_ground_blood_drop(
	parent: Node,
	ground_pos: Vector3,
	size_scale: float = 0.65
) -> void:
	if not is_instance_valid(parent):
		return
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active() and SquadManager.match_state != SquadManager.MatchState.GAME_OVER:
		return
	var pool: _BloodSplatPoolNode = _ensure_blood_pool(parent)
	pool.add_splat(
		ground_pos,
		size_scale,
		0.0,
		0.12
	)


## Ölen düşmandan GoreV1.png içindeki rastgele vücut parçalarını yere saçar ve kan sıçratır.
static func spawn_enemy_dismemberment(
	parent: Node,
	source_sprite: Sprite3D,
	hit_direction: Vector3 = Vector3.ZERO,
	_tint_override: Color = Color(0.0, 0.0, 0.0, 0.0),
	stay_duration: float = 10.0,
	fade_duration: float = 1.4
) -> bool:
	if not is_instance_valid(parent) or not is_instance_valid(source_sprite):
		return false

	var gore_textures: Array[ImageTexture] = _get_gore_part_textures()
	if gore_textures.is_empty():
		return false

	var piece_count: int = randi_range(10, 15)

	if is_instance_valid(AudioManager):
		AudioManager.play_gore_burst(source_sprite.global_position)

	var idx_clean: int = _active_gibs.size() - 1
	while idx_clean >= 0:
		if not is_instance_valid(_active_gibs[idx_clean]):
			_active_gibs.remove_at(idx_clean)
		idx_clean -= 1

	while _active_gibs.size() + piece_count > MAX_ACTIVE_GIBS and not _active_gibs.is_empty():
		var oldest: SpriteGibPiece = _active_gibs.pop_front() as SpriteGibPiece
		if is_instance_valid(oldest):
			oldest.force_fade_out(0.28)

	var sprite_world_pos: Vector3 = source_sprite.global_position
	var sprite_scale: Vector3 = source_sprite.scale
	var px_size: float = source_sprite.pixel_size

	var flat_hit := Vector3(hit_direction.x, 0.0, hit_direction.z)
	if flat_hit.length_squared() > 0.0001:
		flat_hit = flat_hit.normalized()
	else:
		var ang: float = randf_range(0.0, TAU)
		flat_hit = Vector3(cos(ang), 0.0, sin(ang))

	# Ölüm anında yere ve havaya yoğun kan sıçraması
	spawn_blood_splash(parent, sprite_world_pos, flat_hit, true)

	# GoreV1.png parçalarından rastgele seçim yap
	var pool_indices: Array[int] = []
	for idx: int in range(gore_textures.size()):
		pool_indices.append(idx)
	pool_indices.shuffle()

	for i: int in range(piece_count):
		var tex_idx: int = pool_indices[i % pool_indices.size()]
		var piece_tex: ImageTexture = gore_textures[tex_idx]
		if piece_tex == null:
			continue

		var is_heavy: bool = (i < 5)
		var size_mult: float = randf_range(1.05, 1.45)
		var piece_scale: Vector3 = sprite_scale * size_mult
		var piece_flip: bool = randf() < 0.5

		var piece := SpriteGibPiece.new()
		parent.add_child(piece)
		piece.setup_piece(piece_tex, px_size, piece_scale, piece_flip, Color.WHITE, is_heavy)

		var spawn_offset := Vector3(
			randf_range(-0.24, 0.24),
			randf_range(0.08, 0.52),
			randf_range(-0.24, 0.24)
		)
		piece.global_position = sprite_world_pos + spawn_offset

		var rand_angle: float = randf_range(0.0, TAU)
		var radial_dir := Vector3(cos(rand_angle), 0.0, sin(rand_angle))
		var horiz_vel: Vector3 = radial_dir * randf_range(1.8, 4.4) + flat_hit * randf_range(0.9, 2.6)
		var up_speed: float = randf_range(2.6, 5.8)
		var spin_sign: float = -1.0 if randf() < 0.5 else 1.0
		var ang_vel: float = spin_sign * randf_range(7.0, 15.0)
		var rest_angle: float = randf_range(-PI, PI)

		var launch_vel := Vector3(horiz_vel.x, up_speed, horiz_vel.z)
		var piece_stay: float = stay_duration + randf_range(-0.8, 1.8)
		piece.launch(launch_vel, ang_vel, rest_angle, piece_stay, fade_duration)
		_active_gibs.append(piece)

	return true


static func _get_gore_part_textures() -> Array[ImageTexture]:
	if _gore_parts_loaded:
		return _gore_part_textures
	_gore_parts_loaded = true

	var tex: Texture2D = load(GORE_SPRITE_SHEET_PATH) as Texture2D
	if tex == null:
		push_warning("CombatEffects: Gore sprite sheet yüklenemedi: %s" % GORE_SPRITE_SHEET_PATH)
		return _gore_part_textures

	var src_img: Image = _get_decoded_texture_image(tex)
	if src_img == null:
		return _gore_part_textures

	var cols: int = src_img.get_width() / GORE_CELL_SIZE
	var rows: int = src_img.get_height() / GORE_CELL_SIZE

	for cy: int in range(rows):
		for cx: int in range(cols):
			var cell_rect := Rect2i(cx * GORE_CELL_SIZE, cy * GORE_CELL_SIZE, GORE_CELL_SIZE, GORE_CELL_SIZE)
			var sub_img: Image = src_img.get_region(cell_rect)
			var sub_used: Rect2i = sub_img.get_used_rect()
			if sub_used.size.x <= 0 or sub_used.size.y <= 0:
				continue

			var pw: int = sub_used.size.x
			var ph: int = sub_used.size.y
			var piece_img := Image.create(pw + 2, ph + 2, false, Image.FORMAT_RGBA8)
			piece_img.fill(Color(0.0, 0.0, 0.0, 0.0))
			piece_img.blit_rect(sub_img, sub_used, Vector2i(1, 1))

			# 8-komşu siyah piksel-art dış çizgisi (kemik ve organların zeminde net görünmesi için)
			var iw: int = pw + 2
			var ih: int = ph + 2
			var src_data: PackedByteArray = piece_img.get_data()
			var out_data: PackedByteArray = src_data.duplicate()
			for iy: int in range(ih):
				var row_off: int = iy * iw
				for ix: int in range(iw):
					var p_idx: int = (row_off + ix) * 4
					if src_data[p_idx + 3] > 25:
						continue
					var has_neighbor: bool = false
					for dy: int in range(-1, 2):
						var ny: int = iy + dy
						if ny < 0 or ny >= ih:
							continue
						var nrow: int = ny * iw
						for dx: int in range(-1, 2):
							if dx == 0 and dy == 0:
								continue
							var nx: int = ix + dx
							if nx >= 0 and nx < iw:
								if src_data[(nrow + nx) * 4 + 3] > 25:
									has_neighbor = true
									break
						if has_neighbor:
							break
					if has_neighbor:
						out_data[p_idx] = 0
						out_data[p_idx + 1] = 0
						out_data[p_idx + 2] = 0
						out_data[p_idx + 3] = 255

			var outline_img: Image = Image.create_from_data(iw, ih, false, Image.FORMAT_RGBA8, out_data)
			var piece_tex: ImageTexture = ImageTexture.create_from_image(outline_img)
			_gore_part_textures.append(piece_tex)

	return _gore_part_textures


static func _get_decoded_texture_image(tex: Texture2D) -> Image:
	var rid_id: int = tex.get_rid().get_id()
	if _decoded_image_cache.has(rid_id):
		return _decoded_image_cache[rid_id] as Image
	var src_img: Image = tex.get_image()
	if src_img == null:
		return null
	if src_img.is_compressed():
		src_img.decompress()
	if src_img.get_format() != Image.FORMAT_RGBA8:
		src_img.convert(Image.FORMAT_RGBA8)
	_decoded_image_cache[rid_id] = src_img
	return src_img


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

	# GPU'dan tekrar tekrar texture okumamak için çözülmüş Image'ı sheet bazında önbellekle
	var src_img: Image = _get_decoded_texture_image(tex)
	if src_img == null:
		return []

	var fw: int = frame_rect.size.x
	var fh: int = frame_rect.size.y
	var frame_img: Image = src_img.get_region(frame_rect)

	# C++ get_used_rect() ile sıkı piksel sınırlarını anında bul (GDScript döngüsü yok)
	var used: Rect2i = frame_img.get_used_rect()
	var result: Array[Dictionary] = []
	if used.size.x <= 0 or used.size.y <= 0:
		_gib_slice_cache[cache_key] = result
		return result

	var min_x: int = used.position.x
	var min_y: int = used.position.y
	var max_x: int = used.position.x + used.size.x - 1
	var max_y: int = used.position.y + used.size.y - 1
	var bw: float = float(used.size.x)
	var bh: float = float(used.size.y)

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

		var sub_img: Image = frame_img.get_region(Rect2i(sx0, sy0, sx1 - sx0 + 1, sy1 - sy0 + 1))
		var sub_used: Rect2i = sub_img.get_used_rect()
		if sub_used.size.x <= 0 or sub_used.size.y <= 0:
			continue

		var pw: int = sub_used.size.x
		var ph: int = sub_used.size.y
		var p_min_x: int = sx0 + sub_used.position.x
		var p_min_y: int = sy0 + sub_used.position.y
		var p_max_x: int = p_min_x + pw - 1
		var p_max_y: int = p_min_y + ph - 1

		var piece_img := Image.create(pw + 2, ph + 2, false, Image.FORMAT_RGBA8)
		piece_img.fill(Color(0.0, 0.0, 0.0, 0.0))
		piece_img.blit_rect(sub_img, sub_used, Vector2i(1, 1))

		# 8-komşu siyah piksel-art dış çizgisi (doğrudan ham RGBA8 byte dizisi ile hızlı tarama)
		var iw: int = pw + 2
		var ih: int = ph + 2
		var src_data: PackedByteArray = piece_img.get_data()
		var out_data: PackedByteArray = src_data.duplicate()
		for iy: int in range(ih):
			var row_off: int = iy * iw
			for ix: int in range(iw):
				var p_idx: int = (row_off + ix) * 4
				if src_data[p_idx + 3] > 25:
					continue
				var has_neighbor: bool = false
				for dy: int in range(-1, 2):
					var ny: int = iy + dy
					if ny < 0 or ny >= ih:
						continue
					var nrow: int = ny * iw
					for dx: int in range(-1, 2):
						if dx == 0 and dy == 0:
							continue
						var nx: int = ix + dx
						if nx >= 0 and nx < iw:
							if src_data[(nrow + nx) * 4 + 3] > 25:
								has_neighbor = true
								break
					if has_neighbor:
						break
				if has_neighbor:
					out_data[p_idx] = 0
					out_data[p_idx + 1] = 0
					out_data[p_idx + 2] = 0
					out_data[p_idx + 3] = 255

		var outline_img: Image = Image.create_from_data(iw, ih, false, Image.FORMAT_RGBA8, out_data)
		var piece_tex: ImageTexture = ImageTexture.create_from_image(outline_img)
		var piece_cx: float = (float(p_min_x + p_max_x) * 0.5) + 0.5
		var piece_cy: float = (float(p_min_y + p_max_y) * 0.5) + 0.5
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
