class_name Portal3D
extends Area3D

## Tüm portal türleri (Taktik Çift Yönlü + Çıkış Portalları: Sürü / Elit / Mutasyon)
## için ortak temel 3D portal sahnesi.

enum PortalKind {
	TACTICAL,
	EXIT_SWARM,
	EXIT_ELITE,
	EXIT_MUTATION
}

signal actor_entered_tactical(portal: Portal3D, actor: Node3D)
signal exit_portal_activated(portal: Portal3D, portal_kind: PortalKind)

@export var portal_kind: PortalKind = PortalKind.TACTICAL
@export var portal_color: Color = Color(0.14, 0.92, 0.88, 1.0)
@export var title_text: String = "IŞINLANMA"
@export var subtitle_text: String = ""
@export var trigger_radius: float = 1.05
@export var charge_duration: float = 0.4

var linked_portal: Portal3D = null

var _visual_root: Node3D = null
var _outer_ring: MeshInstance3D = null
var _inner_vortex: MeshInstance3D = null
var _progress_ring: MeshInstance3D = null
var _progress_mat: ShaderMaterial = null
var _particles: CPUParticles3D = null
var _title_label: Label3D = null
var _subtitle_label: Label3D = null
var _collision_shape: CollisionShape3D = null

var _time: float = 0.0
var _charge_progress: float = 0.0
var _player_inside: bool = false
var _activated: bool = false
var _spawn_tween: Tween = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false

	_ensure_collision_shape()
	_build_visuals()
	_apply_portal_style()

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)


func configure(
	p_kind: PortalKind,
	p_color: Color,
	p_title: String,
	p_subtitle: String = "",
	p_charge_duration: float = 0.4
) -> void:
	portal_kind = p_kind
	portal_color = p_color
	title_text = p_title
	subtitle_text = p_subtitle
	charge_duration = maxf(0.1, p_charge_duration)
	_activated = false
	_charge_progress = 0.0
	_player_inside = false
	if is_node_ready():
		_apply_portal_style()


func is_exit_portal() -> bool:
	return portal_kind != PortalKind.TACTICAL


func play_spawn_pop() -> void:
	if not is_instance_valid(_visual_root):
		return
	if _spawn_tween != null and _spawn_tween.is_valid():
		_spawn_tween.kill()
	_visual_root.scale = Vector3(0.05, 0.05, 0.05)
	_spawn_tween = create_tween()
	_spawn_tween.tween_property(_visual_root, "scale", Vector3.ONE, 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func play_teleport_burst() -> void:
	if is_instance_valid(_visual_root):
		if _spawn_tween != null and _spawn_tween.is_valid():
			_spawn_tween.kill()
		_visual_root.scale = Vector3(1.28, 1.18, 1.28)
		_spawn_tween = create_tween()
		_spawn_tween.tween_property(_visual_root, "scale", Vector3.ONE, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var parent_node: Node = get_parent()
	if parent_node != null:
		CombatEffects.spawn_spawn_puff(parent_node, global_position + Vector3(0.0, 0.4, 0.0), portal_color)


func _process(delta: float) -> void:
	_time += delta

	if is_instance_valid(_outer_ring):
		_outer_ring.rotation.z += 1.65 * delta
	if is_instance_valid(_inner_vortex):
		_inner_vortex.rotation.z -= 2.8 * delta
		var pulse: float = 0.92 + sin(_time * 4.5) * 0.08
		_inner_vortex.scale = Vector3(pulse, pulse, 1.0)
	if is_instance_valid(_title_label):
		_title_label.position.y = 2.28 + sin(_time * 2.8) * 0.07
	if is_instance_valid(_subtitle_label):
		_subtitle_label.position.y = 1.98 + sin(_time * 2.8) * 0.07

	if is_exit_portal():
		_update_exit_charge(delta)


func _update_exit_charge(delta: float) -> void:
	if _activated or not SquadManager.is_gameplay_active():
		return

	if _player_inside:
		_charge_progress = minf(1.0, _charge_progress + delta / maxf(0.1, charge_duration))
		if _charge_progress >= 1.0:
			_activated = true
			_update_progress_shader(1.0)
			play_teleport_burst()
			exit_portal_activated.emit(self, portal_kind)
			return
	else:
		if _charge_progress > 0.0:
			_charge_progress = maxf(0.0, _charge_progress - delta * 2.5)

	_update_progress_shader(_charge_progress)


func _update_progress_shader(progress: float) -> void:
	if _progress_mat != null:
		_progress_mat.set_shader_parameter("progress", progress)
	if is_instance_valid(_progress_ring):
		_progress_ring.visible = is_exit_portal() and progress > 0.01


func _on_body_entered(body: Node3D) -> void:
	if not SquadManager.is_gameplay_active():
		return
	if not is_instance_valid(body):
		return

	if is_exit_portal():
		if body is Player:
			_player_inside = true
	else:
		if body is Player or body is Unit:
			actor_entered_tactical.emit(self, body)


func _on_body_exited(body: Node3D) -> void:
	if is_exit_portal() and body is Player:
		_player_inside = false


func _ensure_collision_shape() -> void:
	_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collision_shape == null:
		_collision_shape = CollisionShape3D.new()
		_collision_shape.name = "CollisionShape3D"
		add_child(_collision_shape)
	var cyl := CylinderShape3D.new()
	cyl.radius = trigger_radius
	cyl.height = 2.0
	_collision_shape.shape = cyl
	_collision_shape.position = Vector3(0.0, 0.9, 0.0)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	# Dikey duran stilize portal halkası (izometrik kamera açısından net okunur)
	var ring_holder := Node3D.new()
	ring_holder.name = "RingHolder"
	ring_holder.position = Vector3(0.0, 1.05, 0.0)
	_visual_root.add_child(ring_holder)

	_outer_ring = MeshInstance3D.new()
	_outer_ring.name = "OuterRing"
	_outer_ring.layers = 2
	_outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outer_ring.mesh = _build_ring_mesh(0.70, 0.94, 16, true)
	ring_holder.add_child(_outer_ring)

	_inner_vortex = MeshInstance3D.new()
	_inner_vortex.name = "InnerVortex"
	_inner_vortex.layers = 2
	_inner_vortex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inner_vortex.mesh = _build_vortex_mesh(0.70, 16)
	ring_holder.add_child(_inner_vortex)

	# Zemin üzerinde parlayan taban halkası
	var base_ring := MeshInstance3D.new()
	base_ring.name = "BaseGlowRing"
	base_ring.layers = 2
	base_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	base_ring.position = Vector3(0.0, 0.04, 0.0)
	base_ring.mesh = _build_ring_mesh(0.62, 0.98, 24, false)
	_visual_root.add_child(base_ring)

	# Çıkış portalları için 0.4 sn dolma halkası (radial shader)
	_progress_ring = MeshInstance3D.new()
	_progress_ring.name = "ChargeProgressRing"
	_progress_ring.layers = 2
	_progress_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_progress_ring.position = Vector3(0.0, 0.07, 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.4, 2.4)
	quad.orientation = PlaneMesh.FACE_Y
	_progress_ring.mesh = quad
	_progress_mat = _create_radial_progress_material()
	_progress_ring.material_override = _progress_mat
	_progress_ring.visible = false
	_visual_root.add_child(_progress_ring)

	# Piksel partiküller (yukarı süzülen küçük küpler)
	_particles = CPUParticles3D.new()
	_particles.name = "PortalParticles"
	_particles.position = Vector3(0.0, 0.25, 0.0)
	_particles.layers = 2
	_particles.amount = 14
	_particles.lifetime = 1.15
	_particles.explosiveness = 0.0
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_particles.emission_ring_radius = 0.82
	_particles.emission_ring_inner_radius = 0.50
	_particles.emission_ring_height = 0.25
	_particles.direction = Vector3.UP
	_particles.spread = 18.0
	_particles.gravity = Vector3(0.0, 0.6, 0.0)
	_particles.initial_velocity_min = 0.55
	_particles.initial_velocity_max = 1.25
	_particles.scale_amount_min = 0.6
	_particles.scale_amount_max = 1.2
	_particles.emitting = CombatEffects.particles_globally_enabled
	var p_mesh := BoxMesh.new()
	p_mesh.size = Vector3(0.08, 0.08, 0.08)
	_particles.mesh = p_mesh
	_visual_root.add_child(_particles)

	# Yüzen 3D etiketler
	_title_label = Label3D.new()
	_title_label.name = "TitleLabel"
	_title_label.position = Vector3(0.0, 2.28, 0.0)
	_title_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_title_label.font_size = 38
	_title_label.outline_size = 10
	_title_label.outline_modulate = Color(0.04, 0.05, 0.08, 0.95)
	_title_label.pixel_size = 0.0085
	_title_label.no_depth_test = false
	_visual_root.add_child(_title_label)

	_subtitle_label = Label3D.new()
	_subtitle_label.name = "SubtitleLabel"
	_subtitle_label.position = Vector3(0.0, 1.98, 0.0)
	_subtitle_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_subtitle_label.font_size = 24
	_subtitle_label.outline_size = 7
	_subtitle_label.outline_modulate = Color(0.04, 0.05, 0.08, 0.92)
	_subtitle_label.pixel_size = 0.008
	_subtitle_label.modulate = Color(0.92, 0.95, 1.0, 0.92)
	_visual_root.add_child(_subtitle_label)


func _apply_portal_style() -> void:
	if is_instance_valid(_outer_ring):
		var outer_mat := StandardMaterial3D.new()
		outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		outer_mat.albedo_color = portal_color.lerp(Color.WHITE, 0.18)
		outer_mat.emission_enabled = true
		outer_mat.emission = portal_color
		outer_mat.emission_energy_multiplier = 2.1
		_outer_ring.material_override = outer_mat

	if is_instance_valid(_inner_vortex):
		var vortex_mat := StandardMaterial3D.new()
		vortex_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		vortex_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		vortex_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		vortex_mat.albedo_color = Color(portal_color.r, portal_color.g, portal_color.b, 0.42)
		vortex_mat.emission_enabled = true
		vortex_mat.emission = portal_color.lerp(Color.WHITE, 0.35)
		vortex_mat.emission_energy_multiplier = 1.4
		_inner_vortex.material_override = vortex_mat

	var base_ring: MeshInstance3D = _visual_root.get_node_or_null("BaseGlowRing") as MeshInstance3D
	if is_instance_valid(base_ring):
		var base_mat := StandardMaterial3D.new()
		base_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		base_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		base_mat.albedo_color = Color(portal_color.r, portal_color.g, portal_color.b, 0.55)
		base_mat.emission_enabled = true
		base_mat.emission = portal_color
		base_mat.emission_energy_multiplier = 1.6
		base_ring.material_override = base_mat

	if _progress_mat != null:
		_progress_mat.set_shader_parameter("ring_color", portal_color.lerp(Color.WHITE, 0.25))
		_progress_mat.set_shader_parameter("progress", 0.0)

	if is_instance_valid(_particles) and _particles.mesh is BoxMesh:
		var p_mat := StandardMaterial3D.new()
		p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		p_mat.albedo_color = portal_color.lerp(Color.WHITE, 0.35)
		p_mat.emission_enabled = true
		p_mat.emission = portal_color
		p_mat.emission_energy_multiplier = 2.0
		(_particles.mesh as BoxMesh).material = p_mat

	if is_instance_valid(_title_label):
		_title_label.text = title_text
		_title_label.modulate = portal_color.lerp(Color.WHITE, 0.35)
	if is_instance_valid(_subtitle_label):
		_subtitle_label.text = subtitle_text
		_subtitle_label.visible = not subtitle_text.is_empty()


func _build_ring_mesh(inner_r: float, outer_r: float, segments: int, vertical_xy: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(segments):
		var a0: float = (TAU * float(i)) / float(segments)
		var a1: float = (TAU * float(i + 1)) / float(segments)
		var in0: Vector3
		var out0: Vector3
		var in1: Vector3
		var out1: Vector3
		if vertical_xy:
			in0 = Vector3(cos(a0) * inner_r, sin(a0) * inner_r, 0.0)
			out0 = Vector3(cos(a0) * outer_r, sin(a0) * outer_r, 0.0)
			in1 = Vector3(cos(a1) * inner_r, sin(a1) * inner_r, 0.0)
			out1 = Vector3(cos(a1) * outer_r, sin(a1) * outer_r, 0.0)
			st.set_normal(Vector3.BACK)
		else:
			in0 = Vector3(cos(a0) * inner_r, 0.0, sin(a0) * inner_r)
			out0 = Vector3(cos(a0) * outer_r, 0.0, sin(a0) * outer_r)
			in1 = Vector3(cos(a1) * inner_r, 0.0, sin(a1) * inner_r)
			out1 = Vector3(cos(a1) * outer_r, 0.0, sin(a1) * outer_r)
			st.set_normal(Vector3.UP)
		st.add_vertex(in0)
		st.add_vertex(out0)
		st.add_vertex(out1)
		st.add_vertex(in0)
		st.add_vertex(out1)
		st.add_vertex(in1)
	return st.commit()


func _build_vortex_mesh(radius: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(segments):
		var a0: float = (TAU * float(i)) / float(segments)
		var a1: float = (TAU * float(i + 1)) / float(segments)
		var r0: float = radius * (1.0 if (i % 2 == 0) else 0.78)
		var r1: float = radius * (1.0 if ((i + 1) % 2 == 0) else 0.78)
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(a0) * r0, sin(a0) * r0, 0.0))
		st.add_vertex(Vector3(cos(a1) * r1, sin(a1) * r1, 0.0))
	return st.commit()


func _create_radial_progress_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 ring_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float dist = length(p);
	if (dist < 0.74 || dist > 0.96) {
		discard;
	}
	float angle = atan(p.y, p.x);
	float norm = fract((angle + 1.5707963) / 6.2831853);
	if (norm > progress) {
		ALBEDO = ring_color.rgb * 0.35;
		ALPHA = 0.25;
	} else {
		ALBEDO = ring_color.rgb * 2.2;
		ALPHA = 0.95;
	}
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat
