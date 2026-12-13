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
## Genel ses efektleri kütüphanesi (adım, çalı, kan, organ, kart, süre, deathcam ...).
const SOUND_LIBRARY_PATH: String = "res://Resources/Audio/sound_library.tres"
const FALLBACK_WHOOSH_PATH: String = "res://Sounds/whoosh.mp3"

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
## Adım / çalı / kan gibi sık ve önemsiz sesler ayrı havuzda çalar; savaş seslerinin kanallarını çalmaz.
const AMBIENT_POOL_3D_SIZE: int = 8

var sound_library: SoundLibrary = null
var _ambient_3d_pool: Array[AudioStreamPlayer3D] = []
var _ambient_3d_cursor: int = 0
var _last_pick_indices: Dictionary = {}
var _last_unit_footstep_msec: int = -100000
var _last_blood_msec: int = -100000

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


## Oyun içi duraklatma menüsünü (ayarlar penceresi, OYNANIŞ sekmesi) açar.
## Pencere odağı kaybedilince SettingsManager de bunu çağırır.
func open_settings_menu() -> void:
	if is_instance_valid(_pause_menu):
		_pause_menu.open_menu()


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
	if ResourceLoader.exists(SOUND_LIBRARY_PATH):
		sound_library = load(SOUND_LIBRARY_PATH) as SoundLibrary
	if sound_library == null:
		sound_library = SoundLibrary.new()
	if sound_library.miss_whoosh_sounds.is_empty():
		var whoosh: AudioStream = load(FALLBACK_WHOOSH_PATH) as AudioStream
		if whoosh != null:
			sound_library.miss_whoosh_sounds.append(whoosh)


# --- Genel Ses Efektleri (SoundLibrary) -------------------------------------------

## Adım sesi. Oyuncu ve birimler kütüphanede ayrı ayrı ayarlanır.
func play_footstep(world_pos: Vector3, is_player: bool, strength: float = 1.0) -> void:
	var lib: SoundLibrary = sound_library
	if lib == null or not _is_gameplay_audio_active():
		return
	var strength_db: float = clampf(linear_to_db(clampf(strength, 0.35, 2.0)), -6.0, 4.0)
	if is_player:
		var stream: AudioStream = _pick_stream(lib.player_footstep_sounds, &"step_player")
		if stream == null:
			return
		var vol: float = sfx_volume_db + lib.player_footstep_volume_db + strength_db + _gain_jitter(lib.player_footstep_gain_variation_db)
		_play_ambient_3d(stream, world_pos, vol, _pitch_jitter(lib.player_footstep_pitch_variation), 22.0)
		return

	if lib.unit_footstep_sounds.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_unit_footstep_msec < int(lib.unit_footstep_global_min_interval * 1000.0):
		return
	if not _is_near_player(world_pos, lib.unit_footstep_max_distance):
		return
	var unit_stream: AudioStream = _pick_stream(lib.unit_footstep_sounds, &"step_unit")
	if unit_stream == null:
		return
	_last_unit_footstep_msec = now
	var unit_vol: float = sfx_volume_db + lib.unit_footstep_volume_db + strength_db + _gain_jitter(lib.unit_footstep_gain_variation_db)
	_play_ambient_3d(unit_stream, world_pos, unit_vol, _pitch_jitter(lib.unit_footstep_pitch_variation), lib.unit_footstep_max_distance + 6.0)


## Yumruk dodge'landığında saldıranın yerinde "whoosh".
func play_miss_whoosh(world_pos: Vector3) -> void:
	var lib: SoundLibrary = sound_library
	if lib == null:
		return
	var stream: AudioStream = _pick_stream(lib.miss_whoosh_sounds, &"whoosh")
	if stream == null:
		return
	_play_3d_sfx_pitch(stream, world_pos, sfx_volume_db + lib.miss_whoosh_volume_db, _pitch_jitter(lib.miss_whoosh_pitch_variation))


## Blok sesi (karakterin kendi block_sounds dizisi boşsa kullanılır). Ses çaldıysa true döner.
func play_block(world_pos: Vector3) -> bool:
	var lib: SoundLibrary = sound_library
	if lib == null:
		return false
	var stream: AudioStream = _pick_stream(lib.block_sounds, &"block")
	if stream == null:
		return false
	_play_3d_sfx_pitch(stream, world_pos, sfx_volume_db + lib.block_volume_db, _pitch_jitter(lib.block_pitch_variation))
	return true


## Sandık/varil vuruş sesi. Kütüphanede ses yoksa false döner (prosedürel yedek çalınsın diye).
func play_prop_hit(world_pos: Vector3) -> bool:
	var lib: SoundLibrary = sound_library
	if lib == null:
		return false
	var stream: AudioStream = _pick_stream(lib.prop_hit_sounds, &"prop_hit")
	if stream == null:
		return false
	_play_3d_sfx_pitch(stream, world_pos, sfx_volume_db + lib.prop_hit_volume_db, _pitch_jitter(lib.prop_pitch_variation))
	return true


## Sandık/varil kırılma sesi. Kütüphanede ses yoksa false döner.
func play_prop_break(world_pos: Vector3) -> bool:
	var lib: SoundLibrary = sound_library
	if lib == null:
		return false
	var stream: AudioStream = _pick_stream(lib.prop_break_sounds, &"prop_break")
	if stream == null:
		return false
	_play_3d_sfx_pitch(stream, world_pos, sfx_volume_db + lib.prop_break_volume_db, _pitch_jitter(lib.prop_pitch_variation))
	return true


## Çalının içinden geçme hışırtısı.
func play_bush_rustle(world_pos: Vector3, is_player: bool) -> void:
	var lib: SoundLibrary = sound_library
	if lib == null or lib.bush_rustle_sounds.is_empty() or not _is_gameplay_audio_active():
		return
	if lib.bush_rustle_player_only and not is_player:
		return
	if not is_player and not _is_near_player(world_pos, lib.bush_rustle_max_distance):
		return
	var stream: AudioStream = _pick_stream(lib.bush_rustle_sounds, &"bush")
	if stream == null:
		return
	_play_ambient_3d(stream, world_pos, sfx_volume_db + lib.bush_rustle_volume_db, _pitch_jitter(lib.bush_rustle_pitch_variation), lib.bush_rustle_max_distance + 6.0)


## Tur süresi dolduğunda.
func play_round_end() -> void:
	var lib: SoundLibrary = sound_library
	if lib == null:
		return
	var stream: AudioStream = _pick_stream(lib.round_end_sounds, &"round_end")
	if stream == null:
		return
	_play_2d_sfx(stream, sfx_volume_db + lib.round_end_volume_db, 0.0)


## Sağ üstteki altın popup'ı parladığında. combo: art arda kaçıncı altın (1 = ilk).
## Kütüphanede ses yoksa false döner (çağıran prosedürel sese düşebilir).
func play_coin_gain(combo: int = 1) -> bool:
	var lib: SoundLibrary = sound_library
	if lib == null:
		return false
	var stream: AudioStream = _pick_stream(lib.coin_gain_sounds, &"coin_gain")
	if stream == null:
		return false
	var pitch: float = minf(lib.coin_combo_pitch_max, 1.0 + lib.coin_combo_pitch_step * float(maxi(0, combo - 1)))
	pitch += randf_range(-lib.coin_gain_pitch_variation, lib.coin_gain_pitch_variation)
	_play_2d_sfx_pitch(stream, sfx_volume_db + lib.coin_gain_volume_db, pitch)
	return true


## Sınıf / upgrade kartı seçildiğinde.
func play_card_select() -> void:
	var lib: SoundLibrary = sound_library
	var stream: AudioStream = _pick_stream(lib.card_select_sounds, &"card_select") if lib != null else null
	var vol: float = lib.card_select_volume_db if lib != null else 0.0
	if stream == null:
		stream = CardSfxSynth.select()
		vol -= 3.0
	_play_2d_sfx(stream, sfx_volume_db + vol, lib.card_select_pitch_variation if lib != null else 0.03)


## Kart dönerek ekrana gelirken. order: kaçıncı kart (her kart biraz daha tiz).
func play_card_deal(order: int = 0) -> void:
	var lib: SoundLibrary = sound_library
	var stream: AudioStream = _pick_stream(lib.card_deal_sounds, &"card_deal") if lib != null else null
	var vol: float = lib.card_deal_volume_db if lib != null else -4.0
	if stream == null:
		stream = CardSfxSynth.deal()
	_play_2d_sfx_pitch(stream, sfx_volume_db + vol, 1.0 + 0.06 * float(order) + randf_range(-0.03, 0.03))


## Kart yerine sertçe çarptığında. heavy: nadir / özel kart (daha tok ve yüksek).
func play_card_land(heavy: bool = false) -> void:
	var lib: SoundLibrary = sound_library
	var stream: AudioStream = _pick_stream(lib.card_land_sounds, &"card_land") if lib != null else null
	var vol: float = lib.card_land_volume_db if lib != null else 0.0
	if stream == null:
		stream = CardSfxSynth.land()
	var pitch: float = randf_range(0.82, 0.88) if heavy else randf_range(0.97, 1.06)
	_play_2d_sfx_pitch(stream, sfx_volume_db + vol + (2.5 if heavy else 0.0), pitch)


## Mouse kartın üzerine geldiğinde.
func play_card_hover() -> void:
	var lib: SoundLibrary = sound_library
	var stream: AudioStream = _pick_stream(lib.card_hover_sounds, &"card_hover") if lib != null else null
	var vol: float = lib.card_hover_volume_db if lib != null else -8.0
	if stream == null:
		stream = CardSfxSynth.hover()
	_play_2d_sfx_pitch(stream, sfx_volume_db + vol, randf_range(0.95, 1.08))


## Düşman parçalanıp organları saçıldığında.
func play_gore_burst(world_pos: Vector3) -> void:
	var lib: SoundLibrary = sound_library
	if lib == null:
		return
	var stream: AudioStream = _pick_stream(lib.gore_burst_sounds, &"gore")
	if stream == null:
		return
	_play_3d_sfx_pitch(stream, world_pos, sfx_volume_db + lib.gore_burst_volume_db, _pitch_jitter(lib.gore_burst_pitch_variation))


## Kan sıçradığında.
func play_blood_splash(world_pos: Vector3, is_lethal: bool) -> void:
	var lib: SoundLibrary = sound_library
	if lib == null or lib.blood_splash_sounds.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	if not is_lethal and now - _last_blood_msec < int(lib.blood_splash_min_interval * 1000.0):
		return
	var stream: AudioStream = _pick_stream(lib.blood_splash_sounds, &"blood")
	if stream == null:
		return
	_last_blood_msec = now
	var vol: float = sfx_volume_db + lib.blood_splash_volume_db + (lib.blood_splash_lethal_boost_db if is_lethal else 0.0)
	_play_ambient_3d(stream, world_pos, vol, _pitch_jitter(lib.blood_splash_pitch_variation), 28.0)


## Oyuncu tamamen öldüğünde (deathcam başlarken) katilin yumruğunu çok güçlü çalar.
func play_killing_blow(killer: Node3D) -> void:
	var lib: SoundLibrary = sound_library
	if lib == null:
		return
	var stream: AudioStream = _pick_stream(lib.killing_blow_sounds, &"killing_blow")
	if stream == null and is_instance_valid(killer) and is_instance_valid(SquadManager):
		var killer_combat: MeleeCombatComponent = SquadManager.get_unit_combat(killer)
		if killer_combat != null:
			stream = _pick_stream(killer_combat.get_impact_sound_pool(), &"killing_blow_fallback")
	if stream == null:
		return
	var vol: float = sfx_volume_db + lib.killing_blow_volume_boost_db
	_play_2d_sfx_pitch(stream, vol, lib.killing_blow_pitch)
	if lib.killing_blow_low_layer:
		_play_2d_sfx_pitch(stream, vol - 3.0, lib.killing_blow_low_layer_pitch)


func _pick_stream(pool: Array[AudioStream], key: StringName) -> AudioStream:
	if pool.is_empty():
		return null
	var valid: Array[int] = []
	for i: int in range(pool.size()):
		if pool[i] != null:
			valid.append(i)
	if valid.is_empty():
		return null
	var chosen: int = valid[randi() % valid.size()]
	if valid.size() > 1 and chosen == int(_last_pick_indices.get(key, -1)):
		var pos: int = valid.find(chosen)
		chosen = valid[(pos + 1 + (randi() % (valid.size() - 1))) % valid.size()]
	_last_pick_indices[key] = chosen
	return pool[chosen]


func _pitch_jitter(variation: float) -> float:
	return randf_range(1.0 - variation, 1.0 + variation) if variation > 0.001 else 1.0


func _gain_jitter(variation_db: float) -> float:
	return randf_range(-variation_db, variation_db) if variation_db > 0.001 else 0.0


func _is_gameplay_audio_active() -> bool:
	return not is_instance_valid(SquadManager) or SquadManager.is_gameplay_active()


func _is_near_player(world_pos: Vector3, max_dist: float) -> bool:
	if not is_instance_valid(SquadManager):
		return true
	var leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if not is_instance_valid(leader):
		return true
	return leader.global_position.distance_squared_to(world_pos) <= max_dist * max_dist


func _play_3d_sfx_pitch(stream: AudioStream, world_pos: Vector3, vol_db: float, pitch_val: float) -> void:
	play_3d_stream(stream, world_pos, vol_db, pitch_val, 28.0, 6.0, maxf(3.0, vol_db + 3.0))


func _play_2d_sfx_pitch(stream: AudioStream, vol_db: float, pitch_val: float) -> void:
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
	player.pitch_scale = clampf(pitch_val, 0.3, 2.0)
	player.play()


func _play_ambient_3d(stream: AudioStream, world_pos: Vector3, vol_db: float, pitch_val: float, max_dist: float) -> void:
	if stream == null:
		return
	if _ambient_3d_pool.is_empty():
		_setup_sfx_pools()
	var p: AudioStreamPlayer3D = null
	for i: int in range(_ambient_3d_pool.size()):
		var idx: int = (_ambient_3d_cursor + i) % _ambient_3d_pool.size()
		if is_instance_valid(_ambient_3d_pool[idx]) and not _ambient_3d_pool[idx].playing:
			p = _ambient_3d_pool[idx]
			_ambient_3d_cursor = (idx + 1) % _ambient_3d_pool.size()
			break
	if p == null:
		p = _ambient_3d_pool[_ambient_3d_cursor]
		_ambient_3d_cursor = (_ambient_3d_cursor + 1) % _ambient_3d_pool.size()
	if not is_instance_valid(p):
		return
	p.bus = BUS_SFX if AudioServer.get_bus_index(BUS_SFX) >= 0 else BUS_MASTER
	p.stream = stream
	p.volume_db = vol_db
	p.max_db = maxf(3.0, vol_db + 3.0)
	p.max_distance = max_dist
	p.unit_size = 6.0
	p.pitch_scale = clampf(pitch_val, 0.5, 2.0)
	p.global_position = world_pos
	p.play()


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
	if _ambient_3d_pool.is_empty():
		for i: int in range(AMBIENT_POOL_3D_SIZE):
			var a3d := AudioStreamPlayer3D.new()
			a3d.name = "Ambient3DPool_%d" % i
			a3d.bus = BUS_SFX
			a3d.max_distance = 20.0
			a3d.unit_size = 6.0
			add_child(a3d)
			_ambient_3d_pool.append(a3d)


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
