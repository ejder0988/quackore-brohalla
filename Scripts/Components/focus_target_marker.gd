class_name FocusTargetMarker
extends Node3D

## Odaklanılan düşmanın ayak altında nabız gibi atan kırmızı nişangah halkası
## ve başının üstünde süzülen hedef oku gösterir.

@export var marker_color: Color = Color(1.0, 0.18, 0.16, 1.0)
@export var pulse_speed: float = 6.0
@export var spin_speed: float = 2.1
@export var foot_offset_y: float = -0.44
@export var overhead_offset_y: float = 1.95
@export var enable_lock_sound: bool = true

var _target: Node3D = null
var _time: float = 0.0
var _pop_scale: float = 1.0

var _ring_root: Node3D = null
var _arrow_mesh: MeshInstance3D = null
var _ring_mat: StandardMaterial3D = null
var _arrow_mat: StandardMaterial3D = null
var _pop_tween: Tween = null
var _audio_player: AudioStreamPlayer = null


func _ready() -> void:
	visible = false
	_build_visuals()
	_build_lock_audio()
	set_process(false)


func _process(delta: float) -> void:
	if not is_instance_valid(_target) or _target.is_queued_for_deletion():
		if visible:
			visible = false
		_target = null
		set_process(false)
		return

	var health: HealthComponent = SquadManager.get_unit_health(_target)
	if health != null and (health.is_dead or health.faction_id == SquadManager.PLAYER_FACTION_ID):
		visible = false
		_target = null
		set_process(false)
		return

	global_position = _target.global_position
	_time += delta

	var pulse: float = 1.0 + sin(_time * pulse_speed) * 0.10
	if is_instance_valid(_ring_root):
		_ring_root.rotation.y += spin_speed * delta
		var s: float = pulse * _pop_scale
		_ring_root.scale = Vector3(s, 1.0, s)

	if is_instance_valid(_arrow_mesh):
		var bob: float = sin(_time * (pulse_speed * 1.15)) * 0.10
		_arrow_mesh.position.y = overhead_offset_y + bob
		_arrow_mesh.rotation.y += spin_speed * 1.4 * delta
		var arrow_s: float = _pop_scale * (0.95 + sin(_time * pulse_speed) * 0.08)
		_arrow_mesh.scale = Vector3(arrow_s, arrow_s, arrow_s)

	if _ring_mat != null:
		var glow: float = 1.65 + sin(_time * pulse_speed) * 0.45
		_ring_mat.emission_energy_multiplier = glow
	if _arrow_mat != null:
		var arrow_glow: float = 1.85 + sin(_time * pulse_speed) * 0.45
		_arrow_mat.emission_energy_multiplier = arrow_glow


func set_target(new_target: Node3D) -> void:
	if new_target == _target and is_instance_valid(_target):
		return
	_target = new_target
	if not is_instance_valid(_target):
		_target = null
		visible = false
		set_process(false)
		return

	global_position = _target.global_position
	visible = true
	set_process(true)
	_play_lock_feedback()


func get_target() -> Node3D:
	return _target if is_instance_valid(_target) else null


func _play_lock_feedback() -> void:
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_pop_scale = 1.55
	_pop_tween = create_tween()
	_pop_tween.tween_property(self, "_pop_scale", 1.0, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if enable_lock_sound:
		_play_lock_beep()


func _build_visuals() -> void:
	_ring_root = Node3D.new()
	_ring_root.name = "ReticleRingRoot"
	_ring_root.position = Vector3(0.0, foot_offset_y, 0.0)
	add_child(_ring_root)

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(marker_color.r, marker_color.g, marker_color.b, 0.92)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = marker_color
	_ring_mat.emission_energy_multiplier = 1.8

	# Dış halka + 4 yönlü nişangah çentikleri
	var ring_mesh_inst := MeshInstance3D.new()
	ring_mesh_inst.name = "ReticleRingMesh"
	ring_mesh_inst.layers = 2
	ring_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_mesh_inst.mesh = _build_reticle_ring_mesh(0.56, 0.72, 28)
	ring_mesh_inst.material_override = _ring_mat
	_ring_root.add_child(ring_mesh_inst)

	# 4 köşe nişangah çubuğu
	var tick_box := BoxMesh.new()
	tick_box.size = Vector3(0.24, 0.03, 0.08)
	for i: int in range(4):
		var angle: float = float(i) * (PI * 0.5)
		var tick := MeshInstance3D.new()
		tick.layers = 2
		tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tick.mesh = tick_box
		tick.material_override = _ring_mat
		tick.position = Vector3(cos(angle) * 0.78, 0.01, sin(angle) * 0.78)
		tick.rotation.y = -angle
		_ring_root.add_child(tick)

	# Baş üstü aşağı bakan kırmızı hedef oku (ters koni)
	_arrow_mat = _ring_mat.duplicate() as StandardMaterial3D
	_arrow_mat.albedo_color = Color(marker_color.r, marker_color.g, marker_color.b, 0.96)

	var cone := CylinderMesh.new()
	cone.top_radius = 0.20
	cone.bottom_radius = 0.001
	cone.height = 0.34
	cone.radial_segments = 4

	_arrow_mesh = MeshInstance3D.new()
	_arrow_mesh.name = "OverheadArrow"
	_arrow_mesh.layers = 2
	_arrow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow_mesh.mesh = cone
	_arrow_mesh.material_override = _arrow_mat
	_arrow_mesh.position = Vector3(0.0, overhead_offset_y, 0.0)
	add_child(_arrow_mesh)


func _build_reticle_ring_mesh(inner_r: float, outer_r: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(segments):
		var a0: float = (TAU * float(i)) / float(segments)
		var a1: float = (TAU * float(i + 1)) / float(segments)
		var in0 := Vector3(cos(a0) * inner_r, 0.0, sin(a0) * inner_r)
		var out0 := Vector3(cos(a0) * outer_r, 0.0, sin(a0) * outer_r)
		var in1 := Vector3(cos(a1) * inner_r, 0.0, sin(a1) * inner_r)
		var out1 := Vector3(cos(a1) * outer_r, 0.0, sin(a1) * outer_r)
		st.set_normal(Vector3.UP)
		st.add_vertex(in0)
		st.add_vertex(out0)
		st.add_vertex(out1)
		st.add_vertex(in0)
		st.add_vertex(out1)
		st.add_vertex(in1)
	return st.commit()


func _build_lock_audio() -> void:
	_audio_player = AudioStreamPlayer.new()
	_audio_player.name = "LockSoundPlayer"
	_audio_player.volume_db = -12.0
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.stereo = false
	var sample_count: int = int(22050 * 0.075)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		var t: float = float(i) / 22050.0
		var env: float = (1.0 - float(i) / float(sample_count))
		var freq: float = 680.0 if t < 0.032 else 980.0
		var val: float = sin(TAU * freq * t) * env * 0.45
		var s16: int = clampi(int(round(val * 32767.0)), -32768, 32767)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	stream.data = data
	_audio_player.stream = stream
	add_child(_audio_player)


func _play_lock_beep() -> void:
	if is_instance_valid(_audio_player):
		_audio_player.play()
