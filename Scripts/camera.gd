class_name CameraRig
extends Node3D

@export_group("Yön Tuşları Ayarları")
@export var rotation_speed_x: float = 90.0    # Sağ / Sol dönüş hızı (derece/saniye)
@export var rotation_speed_y: float = 60.0    # Yukarı / Aşağı dönüş hızı (derece/saniye)
@export var invert_arrow_x: bool = false      # Yön tuşları sağ/sol ters çevirme
@export var invert_arrow_y: bool = false      # Yön tuşları yukarı/aşağı ters çevirme

@export_group("Dikey Limitler (Yukarı / Aşağı)")
@export_range(-89.0, 0.0) var min_pitch: float = -70.0  # En fazla ne kadar tepeden bakabilir
@export_range(-89.0, 0.0) var max_pitch: float = -15.0  # En fazla ne kadar yere yaklaşabilir

@export_group("Yatay Limitler (Sağ / Sol)")
@export var limit_horizontal: bool = false    # True yaparsan 360 derece dönmez, sınırda durur
@export var min_yaw: float = -45.0            # Sola en fazla gidebileceği açı
@export var max_yaw: float = 135.0            # Sağa en fazla gidebileceği açı

@export_group("WASD Eğim (Tilt) Ayarları")
@export var yaw_tilt_amount: float = 8.0      # A/D basıldığında sağa/sola kaç derece dönsün
@export var pitch_tilt_amount: float = 5.0    # W/S basıldığında yukarı/aşağı kaç derece eğilsin
@export var invert_tilt: bool = false         # True: Yukarı giderken aşağı, sağa giderken sola bakar

@export_group("Tween Hız Ayarları")
@export var tilt_duration: float = 0.35       # Tuşa basınca dönme süresi (saniye)
@export var return_duration: float = 0.5      # Durunca eski haline dönme süresi (saniye)

@export_group("Vuruş Sarsıntısı (Screen Shake)")
@export_range(0.0, 1.0, 0.05) var directional_kick_ratio: float = 0.65
@export_range(10.0, 90.0, 1.0, "suffix:Hz") var shake_frequency_hz: float = 42.0
@export_range(0.1, 1.0, 0.02) var max_shake_intensity: float = 0.42

@export_group("Ölüm Kamerası (Deathcam)")
@export_range(2.0, 20.0, 0.5, "suffix:m") var death_cam_max_frame_distance: float = 9.0  # Katil bu mesafeden uzaksa sadece kurbana odaklan
@export_range(0.0, 60.0, 1.0) var death_cam_max_yaw_deg: float = 38.0       # Katil-kurban hattını yataya oturtmak için max dönüş
@export_range(-45.0, 45.0, 1.0) var death_cam_default_yaw_deg: float = 22.0  # Katil yoksa yapılacak dönüş
@export_range(-20.0, 20.0, 0.5) var death_cam_pitch_delta_deg: float = 7.0   # Pozitif = daha alçak, sinematik açı
@export_range(0.0, 15.0, 0.5) var death_cam_roll_deg: float = 3.5            # Dutch tilt
@export_range(0.2, 1.0, 0.02) var death_cam_min_zoom: float = 0.40
@export_range(0.3, 1.0, 0.02) var death_cam_max_zoom: float = 0.85

@onready var pivot_x: Node3D = $CameraPivotX
@onready var camera_3d: Camera3D = $CameraPivotX/Camera3D

var base_yaw: float = 0.0
var base_pitch: float = 0.0
var tilt_yaw: float = 0.0
var tilt_pitch: float = 0.0

var last_move_input: Vector2 = Vector2.ZERO
var active_tween: Tween = null
var input_enabled: bool = true

var _shake_active: bool = false
var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_elapsed: float = 0.0
var _shake_kick_dir_2d: Vector2 = Vector2.ZERO
var _shake_phase: float = 0.0
var _last_real_usec: int = 0
var _death_tween: Tween = null
var _death_zoom_tween: Tween = null


func _ready() -> void:
	base_yaw = rotation_degrees.y
	base_pitch = pivot_x.rotation_degrees.x
	_last_real_usec = Time.get_ticks_usec()


func _exit_tree() -> void:
	if _death_tween != null and _death_tween.is_valid():
		_death_tween.kill()
	if _death_zoom_tween != null and _death_zoom_tween.is_valid():
		_death_zoom_tween.kill()
	reset_screen_shake()


## Deathcam kamera hareketi (DeathCamController tarafından çağrılır). Zaman ölçeğine dokunmaz;
## tüm tween'ler gerçek zamanlıdır, böylece freeze-frame sırasında da kamera akar.
## - Darbe anında hızlı punch-in (zoom), ardından yavaş sinematik yaklaşma
## - Katil yakındaysa ikisinin orta noktasına kayar ve aralarındaki çizgi ekranda yatay görünecek şekilde döner
## - Hafif "dutch" yatma (roll) ve daha alçak açı
func play_death_cam(
	victim_pos: Vector3,
	killer_pos: Vector3,
	has_killer: bool,
	duration: float,
	is_burst: bool = false
) -> void:
	set_input_enabled(false)
	if _death_tween != null and _death_tween.is_valid():
		_death_tween.kill()

	var total: float = maxf(0.5, duration)
	var focus: Vector3 = victim_pos
	var frame_dist: float = 0.0
	var yaw_delta: float = death_cam_default_yaw_deg

	if has_killer:
		var to_killer: Vector3 = killer_pos - victim_pos
		to_killer.y = 0.0
		var dist: float = to_killer.length()
		if dist > 0.05 and dist <= death_cam_max_frame_distance:
			frame_dist = dist
			# Kurban biraz daha merkezde kalsın
			focus = victim_pos.lerp(killer_pos, 0.42)
			var right: Vector3 = global_transform.basis.x
			right.y = 0.0
			if right.length_squared() > 0.0001:
				var a: float = right.signed_angle_to(to_killer, Vector3.UP)
				var b: float = right.signed_angle_to(-to_killer, Vector3.UP)
				var best: float = a if absf(a) <= absf(b) else b
				yaw_delta = clampf(rad_to_deg(best), -death_cam_max_yaw_deg, death_cam_max_yaw_deg)
				# Çok küçük açılarda yine de hafif bir sinematik dönüş olsun
				if absf(yaw_delta) < 6.0:
					yaw_delta = 6.0 * (1.0 if yaw_delta >= 0.0 else -1.0)

	var target_yaw: float = base_yaw + yaw_delta
	var target_pitch: float = clampf(base_pitch + death_cam_pitch_delta_deg, -89.0, -12.0)
	var roll: float = -signf(yaw_delta) * death_cam_roll_deg * (1.3 if is_burst else 1.0)

	var parent_3d: Node3D = get_parent() as Node3D
	var target_local: Vector3 = parent_3d.to_local(focus) if parent_3d != null else focus
	target_local.y = position.y

	var punch_t: float = 0.09 if is_burst else 0.12
	_death_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_death_tween.tween_property(self, "position", target_local, total * 0.7) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_death_tween.tween_property(self, "base_yaw", target_yaw, total) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_death_tween.tween_property(self, "base_pitch", target_pitch, total) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if not is_instance_valid(camera_3d):
		return
	_death_tween.tween_property(camera_3d, "rotation_degrees:z", roll, total * 0.8) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	if _death_zoom_tween != null and _death_zoom_tween.is_valid():
		_death_zoom_tween.kill()
	_death_zoom_tween = create_tween().set_ignore_time_scale(true)
	if camera_3d.projection == Camera3D.PROJECTION_ORTHOGONAL:
		var s0: float = camera_3d.size
		# Katili de kadraja alacak kadar geniş, ama mümkün olduğunca yakın
		var final_size: float = clampf(frame_dist * 1.35 + 3.4, s0 * death_cam_min_zoom, s0 * death_cam_max_zoom)
		var punch_size: float = lerpf(s0, final_size, 0.65 if is_burst else 0.5)
		_death_zoom_tween.tween_property(camera_3d, "size", punch_size, punch_t) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_death_zoom_tween.tween_property(camera_3d, "size", final_size, maxf(0.2, total - punch_t)) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		var z0: float = camera_3d.position.z
		var final_z: float = clampf(frame_dist * 1.2 + 3.0, z0 * death_cam_min_zoom, z0 * death_cam_max_zoom)
		var punch_z: float = lerpf(z0, final_z, 0.6)
		_death_zoom_tween.tween_property(camera_3d, "position:z", punch_z, punch_t) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_death_zoom_tween.tween_property(camera_3d, "position:z", final_z, maxf(0.2, total - punch_t)) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		if active_tween != null and active_tween.is_valid():
			active_tween.kill()
		tilt_yaw = 0.0
		tilt_pitch = 0.0
		last_move_input = Vector2.ZERO
		rotation_degrees.y = base_yaw
		pivot_x.rotation_degrees.x = clampf(base_pitch, -89.0, 0.0)
		reset_screen_shake()
	else:
		last_move_input = Vector2.ZERO


## Mevcut rotasyonu (base_yaw, base_pitch, WASD tilt) bozmadan yalnızca Camera3D h_offset / v_offset
## üzerinden yönlü tekme + yüksek frekanslı sönümlenen gerçek zamanlı sarsıntı uygular.
func add_screen_shake(intensity: float, duration: float, punch_dir: Vector3 = Vector3.ZERO) -> void:
	if intensity <= 0.001 or duration <= 0.001:
		return
	if not is_instance_valid(camera_3d):
		return

	var clamped_intensity: float = minf(max_shake_intensity, intensity)
	var safe_duration: float = maxf(0.02, duration)

	if _shake_active:
		var remaining: float = maxf(0.0, _shake_duration - _shake_elapsed)
		var remaining_strength: float = _shake_intensity * (remaining / maxf(0.01, _shake_duration))
		_shake_intensity = minf(max_shake_intensity, maxf(clamped_intensity, remaining_strength + clamped_intensity * 0.25))
		_shake_duration = maxf(safe_duration, remaining)
		_shake_elapsed = 0.0
	else:
		_shake_active = true
		_shake_intensity = clamped_intensity
		_shake_duration = safe_duration
		_shake_elapsed = 0.0
		_shake_phase = randf_range(0.0, TAU)
		_last_real_usec = Time.get_ticks_usec()

	_shake_kick_dir_2d = _project_world_dir_to_camera_2d(punch_dir)
	# İlk karede yönlü tekme anında hissedilsin (Hit Stop sırasında donuk görünmez).
	_apply_shake_offsets(0.0)


func reset_screen_shake() -> void:
	_shake_active = false
	_shake_intensity = 0.0
	_shake_duration = 0.0
	_shake_elapsed = 0.0
	_shake_kick_dir_2d = Vector2.ZERO
	if is_instance_valid(camera_3d):
		camera_3d.h_offset = 0.0
		camera_3d.v_offset = 0.0


func _process(delta: float) -> void:
	var now_usec: int = Time.get_ticks_usec()
	var unscaled_dt: float = clampf(float(now_usec - _last_real_usec) / 1_000_000.0, 0.0, 0.05)
	_last_real_usec = now_usec

	if _shake_active:
		_update_screen_shake(unscaled_dt)

	if not input_enabled:
		rotation_degrees.y = base_yaw + tilt_yaw
		pivot_x.rotation_degrees.x = clampf(base_pitch + tilt_pitch, -89.0, 0.0)
		return

	# 1. Yön tuşlarıyla ana açıyı (base) güncelle
	var arrow_x: float = float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
	var arrow_y: float = float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))

	if arrow_x != 0.0:
		var x_dir: float = 1.0 if invert_arrow_x else -1.0
		base_yaw += arrow_x * rotation_speed_x * delta * x_dir
		if limit_horizontal:
			base_yaw = clampf(base_yaw, min_yaw, max_yaw)

	if arrow_y != 0.0:
		var y_dir: float = 1.0 if invert_arrow_y else -1.0
		base_pitch = clampf(base_pitch + (arrow_y * rotation_speed_y * delta * y_dir), min_pitch, max_pitch)

	# 2. WASD hareketiyle eğim (tilt) Tween'ini tetikle
	var move_input: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if move_input != last_move_input:
		last_move_input = move_input
		_animate_camera_tilt(move_input)

	# 3. Ana açı + eğim açısını birleştirip uygula
	rotation_degrees.y = base_yaw + tilt_yaw
	pivot_x.rotation_degrees.x = clampf(base_pitch + tilt_pitch, -89.0, 0.0)


func _update_screen_shake(unscaled_dt: float) -> void:
	if not is_instance_valid(camera_3d):
		reset_screen_shake()
		return

	_shake_elapsed += unscaled_dt
	if _shake_elapsed >= _shake_duration:
		reset_screen_shake()
		return

	_shake_phase += unscaled_dt * shake_frequency_hz * TAU
	var progress: float = clampf(_shake_elapsed / maxf(0.01, _shake_duration), 0.0, 1.0)
	_apply_shake_offsets(progress)


func _apply_shake_offsets(progress: float) -> void:
	if not is_instance_valid(camera_3d):
		return

	# İlk anda vuruş yönünde keskin itme (kick), ardından hızlı ease-out sönümleme
	var kick_env: float = pow(clampf(1.0 - progress * 1.9, 0.0, 1.0), 1.6)
	var kick_offset: Vector2 = _shake_kick_dir_2d * (_shake_intensity * directional_kick_ratio * kick_env)

	# Hit Stop anında yumuşak mikro titreşim, zaman normale döndüğünde net sönümleme
	var tremor_scale: float = 0.72 if Engine.time_scale < 0.5 else 1.0
	var tremor_env: float = pow(1.0 - progress, 1.8) * tremor_scale
	var tremor_mag: float = _shake_intensity * (1.0 - directional_kick_ratio * 0.40) * tremor_env

	var tremor := Vector2(
		sin(_shake_phase) * 0.72 + cos(_shake_phase * 2.13) * 0.28,
		cos(_shake_phase * 1.37) * 0.72 + sin(_shake_phase * 2.51) * 0.28
	) * tremor_mag

	camera_3d.h_offset = clampf(kick_offset.x + tremor.x, -max_shake_intensity, max_shake_intensity)
	camera_3d.v_offset = clampf(kick_offset.y + tremor.y, -max_shake_intensity, max_shake_intensity)


func _project_world_dir_to_camera_2d(world_dir: Vector3) -> Vector2:
	if world_dir.length_squared() < 0.0001 or not is_instance_valid(camera_3d):
		return Vector2.ZERO

	var dir_norm: Vector3 = world_dir.normalized()
	var cam_basis: Basis = camera_3d.global_transform.basis
	var proj := Vector2(dir_norm.dot(cam_basis.x), dir_norm.dot(cam_basis.y))
	if proj.length_squared() < 0.0001:
		return Vector2.ZERO
	return proj.normalized()


func _animate_camera_tilt(input_dir: Vector2) -> void:
	if active_tween != null and active_tween.is_valid():
		active_tween.kill()

	var dir: float = 1.0 if invert_tilt else -1.0
	var target_tilt_yaw: float = input_dir.x * yaw_tilt_amount * dir
	var target_tilt_pitch: float = input_dir.y * pitch_tilt_amount * dir
	var duration: float = return_duration if input_dir == Vector2.ZERO else tilt_duration

	active_tween = create_tween().set_parallel(true)
	active_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	active_tween.tween_property(self, "tilt_yaw", target_tilt_yaw, duration)
	active_tween.tween_property(self, "tilt_pitch", target_tilt_pitch, duration)
