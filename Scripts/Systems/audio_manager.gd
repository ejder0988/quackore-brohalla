extends Node

## Merkezi Ses ve Müzik Yöneticisi (Autoload).
## - Sounds/ klasöründeki müzik ve efektleri yönetir.
## - ESC tuşuyla açılan ayarlar menüsünden Master ses seviyesini ayarlar ve kaydeder.

const SETTINGS_PATH: String = "user://audio_settings.cfg"

const MUSIC_GAMEPLAY_PATH: String = "res://Sounds/mastermusic.wav"
const MUSIC_MAIN_MENU_PATH: String = "res://Sounds/mainmenu.mp3"

const SFX_DEATH_PATH: String = "res://Sounds/deadth.wav"
const SFX_PLAYER_DEATH_PATH: String = "res://Sounds/playerDeadth.wav"
const SFX_RECRUIT_PATH: String = "res://Sounds/RecruitEnemey.wav"

@export_group("Müzik Ayarları")
@export_range(-36.0, 6.0, 0.5) var music_volume_db: float = -10.0
@export_range(-24.0, 12.0, 0.5) var sfx_volume_db: float = -2.0

const BUS_MASTER: StringName = &"Master"
const BUS_SFX: StringName = &"SFX"
const BUS_MUSIC: StringName = &"Music"

var master_volume: float = 0.85
var sfx_volume: float = 0.85
var music_volume: float = 0.85
var is_muted: bool = false

const SFX_POOL_2D_SIZE: int = 4
const SFX_POOL_3D_SIZE: int = 12

var _music_player: AudioStreamPlayer = null
var _current_music_path: String = ""
var _sfx_death: AudioStream = null
var _sfx_player_death: AudioStream = null
var _sfx_recruit: AudioStream = null
var _pause_menu: PauseMenuUI = null
var _music_duck_tween: Tween = null
var _sfx_2d_pool: Array[AudioStreamPlayer] = []
var _sfx_2d_cursor: int = 0
var _sfx_3d_pool: Array[AudioStreamPlayer3D] = []
var _sfx_3d_cursor: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()
	_load_audio_assets()
	_load_master_settings()
	_apply_all_buses()
	_setup_music_player()
	_setup_sfx_pools()
	_setup_pause_menu()

	if is_instance_valid(SquadManager):
		if not SquadManager.unit_converted.is_connected(_on_unit_converted):
			SquadManager.unit_converted.connect(_on_unit_converted)
		if not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.connect(_on_match_state_changed)

	var tree: SceneTree = get_tree()
	if tree != null:
		if not tree.node_added.is_connected(_on_tree_node_added):
			tree.node_added.connect(_on_tree_node_added)
		if tree.current_scene != null:
			call_deferred("_sync_music_for_scene", tree.current_scene)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
			if is_instance_valid(_pause_menu):
				get_viewport().set_input_as_handled()
				_pause_menu.toggle_menu()


func set_master_volume(linear_value: float) -> void:
	master_volume = clampf(linear_value, 0.0, 1.0)
	if master_volume > 0.001 and is_muted:
		is_muted = false
	_apply_all_buses()
	_save_master_settings()


func set_sfx_volume(linear_value: float) -> void:
	sfx_volume = clampf(linear_value, 0.0, 1.0)
	_apply_all_buses()
	_save_master_settings()


func set_music_volume(linear_value: float) -> void:
	music_volume = clampf(linear_value, 0.0, 1.0)
	_apply_all_buses()
	_save_master_settings()


func set_muted(muted: bool) -> void:
	is_muted = muted
	_apply_all_buses()
	_save_master_settings()


func get_master_volume() -> float:
	return master_volume


func get_sfx_volume() -> float:
	return sfx_volume


func get_music_volume() -> float:
	return music_volume


func play_gameplay_music() -> void:
	_play_music_path(MUSIC_GAMEPLAY_PATH)


func play_main_menu_music() -> void:
	_play_music_path(MUSIC_MAIN_MENU_PATH)


func play_unit_death(world_pos: Vector3) -> void:
	if _sfx_death == null:
		return
	_play_3d_sfx(_sfx_death, world_pos, sfx_volume_db - 2.0, 0.09)


func play_player_death() -> void:
	if _sfx_player_death == null:
		return
	_duck_music(true)
	_play_2d_sfx(_sfx_player_death, sfx_volume_db + 1.0, 0.0)


func play_recruit_enemy(world_pos: Vector3, is_player_recruit: bool) -> void:
	if _sfx_recruit == null:
		return
	if is_player_recruit:
		_play_2d_sfx(_sfx_recruit, sfx_volume_db - 1.0, 0.06)
	else:
		_play_3d_sfx(_sfx_recruit, world_pos, sfx_volume_db - 6.0, 0.08)


func _on_unit_converted(unit: Node3D, old_faction_id: int, new_faction_id: int) -> void:
	if not is_instance_valid(unit):
		return
	if old_faction_id == new_faction_id:
		return
	play_recruit_enemy(unit.global_position, new_faction_id == SquadManager.PLAYER_FACTION_ID)


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state == SquadManager.MatchState.GAME_OVER:
		_duck_music(true)
	else:
		_duck_music(false)


func _on_tree_node_added(node: Node) -> void:
	var tree: SceneTree = get_tree()
	if tree == null or node == null or node == self:
		return
	if node.get_parent() != tree.root or node.scene_file_path.is_empty():
		return
	call_deferred("_sync_music_for_scene", node)


func _sync_music_for_scene(scene_root: Node) -> void:
	if not is_instance_valid(scene_root):
		return
	var path_lower: String = scene_root.scene_file_path.to_lower()
	if path_lower.contains("menu") or path_lower.contains("title"):
		play_main_menu_music()
	else:
		play_gameplay_music()


func _play_music_path(path: String) -> void:
	if not is_instance_valid(_music_player):
		return
	if _current_music_path == path and _music_player.playing:
		return
	var stream: AudioStream = load(path) as AudioStream
	if stream == null:
		return
	_current_music_path = path
	_music_player.stream = stream
	_music_player.volume_db = music_volume_db
	_music_player.play()


func _duck_music(ducked: bool) -> void:
	if not is_instance_valid(_music_player):
		return
	if _music_duck_tween != null and _music_duck_tween.is_valid():
		_music_duck_tween.kill()
	var target_db: float = music_volume_db - 12.0 if ducked else music_volume_db
	_music_duck_tween = create_tween().set_ignore_time_scale(true)
	_music_duck_tween.tween_property(_music_player, "volume_db", target_db, 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _setup_music_player() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = BUS_MUSIC
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player.volume_db = music_volume_db
	_music_player.finished.connect(func() -> void:
		if is_instance_valid(_music_player) and _music_player.stream != null:
			_music_player.play()
	)
	add_child(_music_player)


func _setup_pause_menu() -> void:
	_pause_menu = PauseMenuUI.new()
	_pause_menu.name = "PauseMenuUI"
	add_child(_pause_menu)


func _load_audio_assets() -> void:
	_sfx_death = load(SFX_DEATH_PATH) as AudioStream
	_sfx_player_death = load(SFX_PLAYER_DEATH_PATH) as AudioStream
	_sfx_recruit = load(SFX_RECRUIT_PATH) as AudioStream


func play_3d_stream(
	stream: AudioStream,
	world_pos: Vector3,
	vol_db: float = 0.0,
	pitch_scale_val: float = 1.0,
	max_dist: float = 28.0,
	u_size: float = 6.0,
	max_db_val: float = 3.0
) -> void:
	if stream == null:
		return
	if _sfx_3d_pool.is_empty():
		_setup_sfx_pools()
	var player_3d: AudioStreamPlayer3D = _acquire_3d_player()
	if player_3d == null:
		return
	player_3d.bus = BUS_SFX if AudioServer.get_bus_index(BUS_SFX) >= 0 else BUS_MASTER
	player_3d.stream = stream
	player_3d.volume_db = vol_db
	player_3d.max_db = max_db_val
	player_3d.max_distance = max_dist
	player_3d.unit_size = u_size
	player_3d.pitch_scale = clampf(pitch_scale_val, 0.5, 2.0)
	player_3d.global_position = world_pos
	player_3d.play()


func _setup_sfx_pools() -> void:
	if _sfx_2d_pool.is_empty():
		for i: int in range(SFX_POOL_2D_SIZE):
			var p2d := AudioStreamPlayer.new()
			p2d.name = "Sfx2DPool_%d" % i
			p2d.bus = BUS_SFX
			p2d.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(p2d)
			_sfx_2d_pool.append(p2d)
	if _sfx_3d_pool.is_empty():
		for i: int in range(SFX_POOL_3D_SIZE):
			var p3d := AudioStreamPlayer3D.new()
			p3d.name = "Sfx3DPool_%d" % i
			p3d.bus = BUS_SFX
			p3d.max_distance = 28.0
			p3d.unit_size = 6.0
			add_child(p3d)
			_sfx_3d_pool.append(p3d)


func _acquire_2d_player() -> AudioStreamPlayer:
	for i: int in range(_sfx_2d_pool.size()):
		var idx: int = (_sfx_2d_cursor + i) % _sfx_2d_pool.size()
		var p: AudioStreamPlayer = _sfx_2d_pool[idx]
		if is_instance_valid(p) and not p.playing:
			_sfx_2d_cursor = (idx + 1) % _sfx_2d_pool.size()
			return p
	var fallback: AudioStreamPlayer = _sfx_2d_pool[_sfx_2d_cursor]
	_sfx_2d_cursor = (_sfx_2d_cursor + 1) % _sfx_2d_pool.size()
	return fallback


func _acquire_3d_player() -> AudioStreamPlayer3D:
	for i: int in range(_sfx_3d_pool.size()):
		var idx: int = (_sfx_3d_cursor + i) % _sfx_3d_pool.size()
		var p: AudioStreamPlayer3D = _sfx_3d_pool[idx]
		if is_instance_valid(p) and not p.playing:
			_sfx_3d_cursor = (idx + 1) % _sfx_3d_pool.size()
			return p
	var fallback: AudioStreamPlayer3D = _sfx_3d_pool[_sfx_3d_cursor]
	_sfx_3d_cursor = (_sfx_3d_cursor + 1) % _sfx_3d_pool.size()
	return fallback


func _play_2d_sfx(stream: AudioStream, vol_db: float, pitch_var: float) -> void:
	if stream == null:
		return
	if _sfx_2d_pool.is_empty():
		_setup_sfx_pools()
	var player: AudioStreamPlayer = _acquire_2d_player()
	if player == null:
		return
	player.bus = BUS_SFX
	player.stream = stream
	player.volume_db = vol_db
	player.pitch_scale = randf_range(1.0 - pitch_var, 1.0 + pitch_var) if pitch_var > 0.001 else 1.0
	player.play()


func _play_3d_sfx(stream: AudioStream, world_pos: Vector3, vol_db: float, pitch_var: float) -> void:
	var pitch_val: float = randf_range(1.0 - pitch_var, 1.0 + pitch_var) if pitch_var > 0.001 else 1.0
	play_3d_stream(stream, world_pos, vol_db, pitch_val, 28.0, 6.0, maxf(3.0, vol_db + 3.0))


func _ensure_audio_buses() -> void:
	if AudioServer.get_bus_index(BUS_SFX) < 0:
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS_SFX)
		AudioServer.set_bus_send(idx, BUS_MASTER)
	if AudioServer.get_bus_index(BUS_MUSIC) < 0:
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS_MUSIC)
		AudioServer.set_bus_send(idx, BUS_MASTER)


func _apply_all_buses() -> void:
	_apply_bus(BUS_MASTER, master_volume, is_muted)
	_apply_bus(BUS_SFX, sfx_volume, false)
	_apply_bus(BUS_MUSIC, music_volume, false)


func _apply_bus(bus_name: StringName, linear_val: float, force_mute: bool) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	var muted: bool = force_mute or linear_val <= 0.001
	AudioServer.set_bus_mute(bus_idx, muted)
	if not muted:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(linear_val))


func _save_master_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "muted", is_muted)
	cfg.save(SETTINGS_PATH)


func _load_master_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.85)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.85)), 0.0, 1.0)
	is_muted = bool(cfg.get_value("audio", "muted", false))
