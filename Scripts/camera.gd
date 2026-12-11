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

@onready var pivot_x: Node3D = $CameraPivotX

var base_yaw: float
var base_pitch: float
var tilt_yaw: float = 0.0
var tilt_pitch: float = 0.0

var last_move_input: Vector2 = Vector2.ZERO
var active_tween: Tween
var input_enabled: bool = true

func _ready() -> void:
	base_yaw = rotation_degrees.y
	base_pitch = pivot_x.rotation_degrees.x

func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		if active_tween and active_tween.is_valid():
			active_tween.kill()
		tilt_yaw = 0.0
		tilt_pitch = 0.0
		last_move_input = Vector2.ZERO
		rotation_degrees.y = base_yaw
		pivot_x.rotation_degrees.x = clampf(base_pitch, -89.0, 0.0)
	else:
		last_move_input = Vector2.ZERO

func _process(delta: float) -> void:
	if not input_enabled:
		rotation_degrees.y = base_yaw + tilt_yaw
		pivot_x.rotation_degrees.x = clampf(base_pitch + tilt_pitch, -89.0, 0.0)
		return
	# 1. Yön tuşlarıyla ana açıyı (base) güncelle
	var arrow_x := float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
	var arrow_y := float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))

	if arrow_x != 0.0:
		var x_dir := 1.0 if invert_arrow_x else -1.0
		base_yaw += arrow_x * rotation_speed_x * delta * x_dir
		if limit_horizontal:
			base_yaw = clampf(base_yaw, min_yaw, max_yaw)

	if arrow_y != 0.0:
		var y_dir := 1.0 if invert_arrow_y else -1.0
		base_pitch = clampf(base_pitch + (arrow_y * rotation_speed_y * delta * y_dir), min_pitch, max_pitch)

	# 2. WASD hareketiyle eğim (tilt) Tween'ini tetikle
	var move_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if move_input != last_move_input:
		last_move_input = move_input
		_animate_camera_tilt(move_input)

	# 3. Ana açı + eğim açısını birleştirip uygula
	rotation_degrees.y = base_yaw + tilt_yaw
	pivot_x.rotation_degrees.x = clampf(base_pitch + tilt_pitch, -89.0, 0.0)

func _animate_camera_tilt(input_dir: Vector2) -> void:
	if active_tween and active_tween.is_valid():
		active_tween.kill()

	var dir := 1.0 if invert_tilt else -1.0
	var target_tilt_yaw := input_dir.x * yaw_tilt_amount * dir
	var target_tilt_pitch := input_dir.y * pitch_tilt_amount * dir
	var duration := return_duration if input_dir == Vector2.ZERO else tilt_duration

	active_tween = create_tween().set_parallel(true)
	active_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	active_tween.tween_property(self, "tilt_yaw", target_tilt_yaw, duration)
	active_tween.tween_property(self, "tilt_pitch", target_tilt_pitch, duration)
