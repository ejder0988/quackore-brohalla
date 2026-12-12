@tool
class_name BiomeWeatherParticles
extends GPUParticles3D

## Biyoma özel hafif GPU hava durumu parçacık sistemi:
## - RAINFOREST_RAIN: Açılı yağan tropikal yağmur damlası çizgileri
## - DESERT_SAND_WIND: Rüzgar yönünde süzülen sıcak çöl kumu / toz akıntıları
## Aktif kameranın odak noktasını takip eder ve F3 parçacık anahtarına uyar.

enum WeatherType {
	RAINFOREST_RAIN,
	DESERT_SAND_WIND,
	SNOWFALL
}

@export var use_procedural_setup: bool = true:
	set(value):
		use_procedural_setup = value
		if is_node_ready() and use_procedural_setup:
			_configure_weather()

@export var weather_type: WeatherType = WeatherType.RAINFOREST_RAIN:
	set(value):
		weather_type = value
		if is_node_ready():
			_configure_weather()

@export var follow_camera: bool = true
@export var focus_distance: float = 15.0

var _follow_accum: float = 0.0


func _ready() -> void:
	layers = 4
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if use_procedural_setup:
		_configure_weather()


func _notification(what: int) -> void:
	if not Engine.is_editor_hint() or not use_procedural_setup:
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		# Prosedürel parçacık kaynaklarının .tscn dosyasına gömülmesini engelle.
		process_material = null
		draw_pass_1 = null
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_configure_weather()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	var allowed: bool = StepDustComponent.particles_globally_enabled
	if visible != allowed:
		visible = allowed
		emitting = allowed
	if not allowed or not follow_camera:
		return

	_follow_accum += delta
	if _follow_accum < 0.14:
		return
	_follow_accum = 0.0

	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return
	var cam_fwd: Vector3 = -cam.global_transform.basis.z
	var focus_pos: Vector3 = cam.global_position + cam_fwd * maxf(1.0, focus_distance)
	var height_y: float = 9.5 if weather_type == WeatherType.RAINFOREST_RAIN else (8.5 if weather_type == WeatherType.SNOWFALL else 1.8)
	global_position = Vector3(focus_pos.x, height_y, focus_pos.z)


func _configure_weather() -> void:
	if not use_procedural_setup:
		return
	var proc := ParticleProcessMaterial.new()
	var quad := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var alpha_grad := Gradient.new()

	if weather_type == WeatherType.RAINFOREST_RAIN:
		amount = 96
		lifetime = 1.15
		preprocess = 1.0
		randomness = 0.25
		visibility_aabb = AABB(Vector3(-24, -14, -24), Vector3(48, 22, 48))
		if Engine.is_editor_hint():
			position = Vector3(0.0, 9.5, 0.0)

		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = Vector3(15.0, 2.0, 15.0)
		proc.direction = Vector3(0.18, -1.0, 0.08).normalized()
		proc.spread = 4.0
		proc.initial_velocity_min = 9.5
		proc.initial_velocity_max = 12.5
		proc.gravity = Vector3(0.6, -4.0, 0.3)
		proc.scale_min = 0.85
		proc.scale_max = 1.25

		alpha_grad.offsets = PackedFloat32Array([0.0, 0.15, 0.82, 1.0])
		alpha_grad.colors = PackedColorArray([
			Color(0.80, 0.95, 1.0, 0.0),
			Color(0.80, 0.95, 1.0, 0.42),
			Color(0.75, 0.92, 0.98, 0.36),
			Color(0.75, 0.92, 0.98, 0.0)
		])
		var grad_tex := GradientTexture1D.new()
		grad_tex.gradient = alpha_grad
		proc.color_ramp = grad_tex

		mat.albedo_color = Color(0.82, 0.96, 1.0, 0.55)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		quad.size = Vector2(0.035, 0.52)
	elif weather_type == WeatherType.SNOWFALL:
		amount = 88
		lifetime = 4.6
		preprocess = 3.0
		randomness = 0.35
		visibility_aabb = AABB(Vector3(-26, -12, -26), Vector3(52, 20, 52))
		if Engine.is_editor_hint():
			position = Vector3(0.0, 8.5, 0.0)

		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = Vector3(16.0, 2.5, 16.0)
		proc.direction = Vector3(0.35, -1.0, 0.16).normalized()
		proc.spread = 22.0
		proc.initial_velocity_min = 1.6
		proc.initial_velocity_max = 2.6
		proc.gravity = Vector3(0.32, -0.65, 0.14)
		proc.scale_min = 0.65
		proc.scale_max = 1.45
		proc.turbulence_enabled = true
		proc.turbulence_noise_strength = 0.65
		proc.turbulence_noise_scale = 2.4
		proc.turbulence_influence_min = 0.16
		proc.turbulence_influence_max = 0.36

		alpha_grad.offsets = PackedFloat32Array([0.0, 0.14, 0.80, 1.0])
		alpha_grad.colors = PackedColorArray([
			Color(0.96, 0.98, 1.0, 0.0),
			Color(0.96, 0.98, 1.0, 0.88),
			Color(0.90, 0.96, 1.0, 0.82),
			Color(0.90, 0.96, 1.0, 0.0)
		])
		var grad_tex := GradientTexture1D.new()
		grad_tex.gradient = alpha_grad
		proc.color_ramp = grad_tex

		var snow_dot := Gradient.new()
		snow_dot.offsets = PackedFloat32Array([0.0, 0.58, 1.0])
		snow_dot.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.94, 0.98, 1.0, 0.78),
			Color(0.94, 0.98, 1.0, 0.0)
		])
		var snow_tex := GradientTexture2D.new()
		snow_tex.gradient = snow_dot
		snow_tex.width = 16
		snow_tex.height = 16
		snow_tex.fill = GradientTexture2D.FILL_RADIAL
		snow_tex.fill_from = Vector2(0.5, 0.5)
		snow_tex.fill_to = Vector2(0.5, 0.0)

		mat.albedo_texture = snow_tex
		mat.albedo_color = Color(0.96, 0.99, 1.0, 0.92)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.particles_anim_h_frames = 1
		mat.particles_anim_v_frames = 1
		mat.particles_anim_loop = false
		quad.size = Vector2(0.14, 0.14)
	else:
		amount = 48
		lifetime = 4.2
		preprocess = 2.0
		randomness = 0.35
		visibility_aabb = AABB(Vector3(-26, -6, -26), Vector3(52, 14, 52))
		if Engine.is_editor_hint():
			position = Vector3(0.0, 1.8, 0.0)

		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = Vector3(16.0, 2.2, 16.0)
		proc.direction = Vector3(0.92, -0.06, 0.38).normalized()
		proc.spread = 16.0
		proc.initial_velocity_min = 2.4
		proc.initial_velocity_max = 4.2
		proc.gravity = Vector3(0.65, -0.08, 0.25)
		proc.scale_min = 0.75
		proc.scale_max = 1.55
		proc.turbulence_enabled = true
		proc.turbulence_noise_strength = 0.48
		proc.turbulence_noise_scale = 3.2
		proc.turbulence_influence_min = 0.10
		proc.turbulence_influence_max = 0.28

		alpha_grad.offsets = PackedFloat32Array([0.0, 0.20, 0.75, 1.0])
		alpha_grad.colors = PackedColorArray([
			Color(0.98, 0.84, 0.58, 0.0),
			Color(0.98, 0.84, 0.58, 0.30),
			Color(0.94, 0.76, 0.48, 0.24),
			Color(0.94, 0.76, 0.48, 0.0)
		])
		var grad_tex := GradientTexture1D.new()
		grad_tex.gradient = alpha_grad
		proc.color_ramp = grad_tex

		var soft_dot := Gradient.new()
		soft_dot.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		soft_dot.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(1.0, 1.0, 1.0, 0.65),
			Color(1.0, 1.0, 1.0, 0.0)
		])
		var dot_tex := GradientTexture2D.new()
		dot_tex.gradient = soft_dot
		dot_tex.width = 16
		dot_tex.height = 16
		dot_tex.fill = GradientTexture2D.FILL_RADIAL
		dot_tex.fill_from = Vector2(0.5, 0.5)
		dot_tex.fill_to = Vector2(0.5, 0.0)

		mat.albedo_texture = dot_tex
		mat.albedo_color = Color(1.0, 0.88, 0.64, 0.52)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.particles_anim_h_frames = 1
		mat.particles_anim_v_frames = 1
		mat.particles_anim_loop = false
		quad.size = Vector2(0.45, 0.14)

	quad.material = mat
	process_material = proc
	draw_pass_1 = quad
	emitting = true
	visible = true
