class_name MatchIntroController
extends Node3D

signal intro_started()
signal intro_finished()

enum IntroPhase {
	INACTIVE,
	ORBIT,
	TRANSITION,
	DONE
}

@export var grid_map_path: NodePath
@export var player_path: NodePath
@export var spawner_path: NodePath

@export_group("Kamera Turu Ayarları")
@export var play_intro_on_ready: bool = true
@export var allow_skip_intro: bool = true
@export var intro_pullout_duration: float = 2.6
@export var intro_orbit_duration: float = 5.0
@export var intro_transition_duration: float = 1.2
@export var skip_transition_duration: float = 0.65
@export var intro_zoom_padding: float = 1.25
@export var intro_pitch_degrees: float = -35.264
@export var intro_camera_distance: float = 28.0

@export_group("Maç Başlangıcı Dengesi")
@export var opening_grace_duration: float = 2.0

var _phase: IntroPhase = IntroPhase.INACTIVE
var _grid_map: GridMap = null
var _player: Node3D = null
var _player_camera_pivot_y: Node3D = null
var _player_camera: Camera3D = null
var _spawner: EnemySpawner = null

var _intro_pivot_y: Node3D = null
var _intro_pivot_x: Node3D = null
var _intro_camera: Camera3D = null

var _active_tween: Tween = null
var _pullout_start_pivot_pos: Vector3 = Vector3.ZERO
var _pullout_start_pitch: float = -35.264
var _pullout_start_dist: float = 15.0
var _pullout_start_size: float = 10.0
var _orbit_map_center: Vector3 = Vector3.ZERO
var _orbit_wide_size: float = 20.0
var _orbit_start_yaw: float = 45.0
var _transition_start_transform: Transform3D = Transform3D.IDENTITY
var _transition_start_size: float = 20.0


func _ready() -> void:
	SquadManager.reset_match_runtime()

	if not play_intro_on_ready:
		_phase = IntroPhase.DONE
		SquadManager.start_opening_grace(opening_grace_duration)
		SquadManager.set_match_state(SquadManager.MatchState.PLAYING)
		return

	SquadManager.set_match_state(SquadManager.MatchState.INTRO)
	_resolve_references()
	_set_player_camera_input(false)
	_setup_initial_intro_camera()
	call_deferred("_begin_intro_sequence")


func _unhandled_input(event: InputEvent) -> void:
	if _phase != IntroPhase.ORBIT and _phase != IntroPhase.TRANSITION:
		return
	if not allow_skip_intro:
		return

	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			var is_skip_key: bool = (
				key_event.keycode == KEY_SPACE
				or key_event.keycode == KEY_ENTER
				or key_event.keycode == KEY_KP_ENTER
			)
			if is_skip_key:
				get_viewport().set_input_as_handled()
				if _phase == IntroPhase.ORBIT:
					_start_transition_to_player(true)


func _setup_initial_intro_camera() -> void:
	# İlk karede doğrudan karakterin kendi kamera açısından başla (sıçrama olmasın).
	if is_instance_valid(_player_camera):
		_player_camera.current = true
		return
	var bounds_info: Dictionary = _compute_valid_map_bounds()
	var map_center: Vector3 = bounds_info["center"] as Vector3
	var wide_size: float = float(bounds_info["wide_size"])
	var start_yaw: float = _resolve_player_base_yaw()
	_create_intro_camera_rig(map_center, start_yaw, wide_size)


func _begin_intro_sequence() -> void:
	if _player == null and is_instance_valid(GameManager) and get_parent() != null:
		GameManager.ensure_player_spawned(get_parent())
	_resolve_references()
	_set_player_camera_input(false)

	if _spawner != null and not _spawner.has_spawned:
		await _spawner.spawning_finished

	if _player_camera == null:
		push_warning("MatchIntroController: Player Camera3D bulunamadı, intro atlanıyor.")
		_finish_intro()
		return

	var bounds_info: Dictionary = _compute_valid_map_bounds()
	_orbit_map_center = bounds_info["center"] as Vector3
	_orbit_wide_size = float(bounds_info["wide_size"])
	_orbit_start_yaw = _resolve_player_base_yaw()

	# Karakterin mevcut kamera başlangıç parametrelerini al
	_pullout_start_pivot_pos = _player_camera_pivot_y.global_position if is_instance_valid(_player_camera_pivot_y) else _player.global_position
	var player_pivot_x: Node3D = _player_camera.get_parent() as Node3D
	_pullout_start_pitch = player_pivot_x.rotation_degrees.x if is_instance_valid(player_pivot_x) else intro_pitch_degrees
	_pullout_start_dist = _player_camera.position.z
	_pullout_start_size = _player_camera.size

	if not is_instance_valid(_intro_pivot_y) or not is_instance_valid(_intro_camera):
		_create_intro_camera_rig(_pullout_start_pivot_pos, _orbit_start_yaw, _pullout_start_size)

	_intro_pivot_y.global_position = _pullout_start_pivot_pos
	_intro_pivot_y.rotation_degrees = Vector3(0.0, _orbit_start_yaw, 0.0)
	_intro_pivot_x.rotation_degrees = Vector3(_pullout_start_pitch, 0.0, 0.0)
	_intro_camera.position = Vector3(0.0, 0.0, _pullout_start_dist)
	_intro_camera.rotation = Vector3.ZERO
	_intro_camera.size = _pullout_start_size
	_intro_camera.current = true

	_phase = IntroPhase.ORBIT
	intro_started.emit()

	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	var total_dur: float = maxf(0.1, intro_orbit_duration)
	_active_tween = create_tween()
	_active_tween.tween_method(_apply_spiral_orbit_progress, 0.0, 1.0, total_dur)
	_active_tween.tween_callback(_start_transition_to_player.bind(false))


func _apply_spiral_orbit_progress(t: float) -> void:
	if not is_instance_valid(_intro_pivot_y) or not is_instance_valid(_intro_pivot_x) or not is_instance_valid(_intro_camera):
		return

	# 1. Kesintisiz 360 derece dönüş (SINE EASE_IN_OUT eğrisi)
	var yaw_weight: float = 0.5 - 0.5 * cos(t * PI)
	_intro_pivot_y.rotation_degrees = Vector3(0.0, _orbit_start_yaw + 360.0 * yaw_weight, 0.0)

	# 2. Dönerken aynı anda yavaşça karakterden geniş harita açısına geri çekilme (duraksamasız)
	var total_dur: float = maxf(0.1, intro_orbit_duration)
	var pull_dur: float = clampf(intro_pullout_duration, 0.1, total_dur)
	var pull_raw: float = clampf((t * total_dur) / pull_dur, 0.0, 1.0)
	var pull_w: float = pull_raw * pull_raw * (3.0 - 2.0 * pull_raw)

	_intro_pivot_y.global_position = _pullout_start_pivot_pos.lerp(_orbit_map_center, pull_w)
	_intro_pivot_x.rotation_degrees = Vector3(lerpf(_pullout_start_pitch, intro_pitch_degrees, pull_w), 0.0, 0.0)
	_intro_camera.position = Vector3(0.0, 0.0, lerpf(_pullout_start_dist, intro_camera_distance, pull_w))
	_intro_camera.size = lerpf(_pullout_start_size, _orbit_wide_size, pull_w)


func _start_transition_to_player(was_skipped: bool) -> void:
	if _phase == IntroPhase.TRANSITION or _phase == IntroPhase.DONE:
		return

	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	if not is_instance_valid(_intro_camera) or not is_instance_valid(_player_camera):
		_finish_intro()
		return

	_phase = IntroPhase.TRANSITION
	_transition_start_transform = _intro_camera.global_transform.orthonormalized()
	_transition_start_size = _intro_camera.size

	var duration: float = (
		minf(intro_transition_duration, skip_transition_duration)
		if was_skipped
		else intro_transition_duration
	)
	duration = maxf(0.05, duration)

	_active_tween = create_tween()
	_active_tween.tween_method(_apply_transition_progress, 0.0, 1.0, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_active_tween.tween_callback(_finish_intro)


func _apply_transition_progress(weight: float) -> void:
	if not is_instance_valid(_intro_camera) or not is_instance_valid(_player_camera):
		return
	var target_transform: Transform3D = _player_camera.global_transform.orthonormalized()
	_intro_camera.global_transform = _transition_start_transform.interpolate_with(
		target_transform,
		weight
	)
	_intro_camera.size = lerpf(_transition_start_size, _player_camera.size, weight)


func _finish_intro() -> void:
	if _phase == IntroPhase.DONE:
		return
	_phase = IntroPhase.DONE

	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	if is_instance_valid(_player_camera):
		_player_camera.current = true

	if is_instance_valid(_intro_pivot_y):
		_intro_pivot_y.queue_free()
		_intro_pivot_y = null
		_intro_pivot_x = null
		_intro_camera = null

	_set_player_camera_input(true)
	SquadManager.start_opening_grace(opening_grace_duration)
	SquadManager.set_match_state(SquadManager.MatchState.PLAYING)
	intro_finished.emit()


func _create_intro_camera_rig(map_center: Vector3, start_yaw: float, wide_size: float) -> void:
	if is_instance_valid(_intro_pivot_y):
		_intro_pivot_y.queue_free()

	_intro_pivot_y = Node3D.new()
	_intro_pivot_y.name = "IntroCameraPivotY"
	add_child(_intro_pivot_y)
	_intro_pivot_y.global_position = map_center
	_intro_pivot_y.rotation_degrees = Vector3(0.0, start_yaw, 0.0)

	_intro_pivot_x = Node3D.new()
	_intro_pivot_x.name = "IntroCameraPivotX"
	_intro_pivot_y.add_child(_intro_pivot_x)
	_intro_pivot_x.rotation_degrees = Vector3(intro_pitch_degrees, 0.0, 0.0)

	_intro_camera = Camera3D.new()
	_intro_camera.name = "IntroCamera3D"
	_intro_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_intro_camera.size = wide_size
	_intro_camera.near = 0.25
	_intro_camera.far = 220.0
	_intro_pivot_x.add_child(_intro_camera)
	_intro_camera.position = Vector3(0.0, 0.0, intro_camera_distance)
	_intro_camera.current = true


func _compute_valid_map_bounds() -> Dictionary:
	var fallback_center: Vector3 = _player.global_position if is_instance_valid(_player) else Vector3.ZERO
	var fallback_result: Dictionary = {
		"center": fallback_center,
		"wide_size": 24.0
	}

	if _grid_map == null or _grid_map.mesh_library == null:
		return fallback_result

	var mesh_lib: MeshLibrary = _grid_map.mesh_library
	var valid_item_ids: Dictionary = {}
	for id: int in mesh_lib.get_item_list():
		if mesh_lib.get_item_mesh(id) != null:
			valid_item_ids[id] = true

	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	var max_y: float = -INF
	var found_any: bool = false

	for cell: Vector3i in _grid_map.get_used_cells():
		var item_id: int = _grid_map.get_cell_item(cell)
		if not valid_item_ids.has(item_id):
			continue
		var world_pos: Vector3 = _grid_map.to_global(_grid_map.map_to_local(cell))
		min_x = minf(min_x, world_pos.x)
		max_x = maxf(max_x, world_pos.x)
		min_z = minf(min_z, world_pos.z)
		max_z = maxf(max_z, world_pos.z)
		max_y = maxf(max_y, world_pos.y)
		found_any = true

	if not found_any:
		return fallback_result

	var center := Vector3(
		(min_x + max_x) * 0.5,
		max_y + (_grid_map.cell_size.y * 0.5),
		(min_z + max_z) * 0.5
	)

	var span_x: float = (max_x - min_x) + _grid_map.cell_size.x
	var span_z: float = (max_z - min_z) + _grid_map.cell_size.z
	var map_diagonal: float = sqrt(span_x * span_x + span_z * span_z)

	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = viewport_size.x / maxf(1.0, viewport_size.y)
	var pitch_sin: float = sin(deg_to_rad(absf(intro_pitch_degrees)))

	var required_vertical: float = map_diagonal * pitch_sin + 4.0
	var required_horizontal: float = map_diagonal / maxf(1.0, aspect)
	var wide_size: float = clampf(maxf(required_vertical, required_horizontal) * intro_zoom_padding, 16.0, 96.0)

	return {
		"center": center,
		"wide_size": wide_size
	}


func _resolve_player_base_yaw() -> float:
	if is_instance_valid(_player_camera_pivot_y):
		var raw_yaw: Variant = _player_camera_pivot_y.get("base_yaw")
		if raw_yaw is float or raw_yaw is int:
			return float(raw_yaw)
		return _player_camera_pivot_y.rotation_degrees.y
	return 45.0


func _set_player_camera_input(enabled: bool) -> void:
	if is_instance_valid(_player_camera_pivot_y) and _player_camera_pivot_y.has_method("set_input_enabled"):
		_player_camera_pivot_y.call("set_input_enabled", enabled)


func _resolve_references() -> void:
	var parent_node: Node = get_parent()

	if _grid_map == null:
		if not grid_map_path.is_empty():
			_grid_map = get_node_or_null(grid_map_path) as GridMap
		if _grid_map == null and parent_node != null:
			for child: Node in parent_node.get_children():
				if child is GridMap:
					_grid_map = child as GridMap
					break

	if _player == null:
		if not player_path.is_empty():
			_player = get_node_or_null(player_path) as Node3D
		if _player == null and parent_node != null:
			_player = parent_node.get_node_or_null("player") as Node3D
		if _player == null:
			_player = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)

	if is_instance_valid(_player):
		_player_camera_pivot_y = _player.get_node_or_null("CameraPivotY") as Node3D
		_player_camera = _player.get_node_or_null("CameraPivotY/CameraPivotX/Camera3D") as Camera3D

	if _spawner == null:
		if not spawner_path.is_empty():
			_spawner = get_node_or_null(spawner_path) as EnemySpawner
		if _spawner == null and parent_node != null:
			for child: Node in parent_node.get_children():
				if child is EnemySpawner:
					_spawner = child as EnemySpawner
					break
