extends Node

## Merkezi Oyun ve Biyom Yöneticisi (Autoload).
## - Her biyom sahnesi açıldığında oyuncuyu (player.tscn) PlayerSpawn konumunda dinamik olarak üretir.
## - Biyomlar arası (Yeşil Çayır -> Yağmur Ormanı -> Çöl -> Karlı Zirveler) yumuşak geçişleri yönetir.

enum BiomeType {
	GRASSLAND,
	RAINFOREST,
	DESERT,
	SNOW
}

signal biome_changed(new_biome: BiomeType, display_name: String)
signal player_spawned(player: Player, biome: BiomeType)

const PLAYER_SCENE: PackedScene = preload("res://Scenes/player.tscn")
## "Yeniden Başla" (Game Over / Duraklatma menüsü / Ctrl+R) her zaman bu sahneyi açar.
const RESTART_SCENE_PATH: String = "res://Scenes/maingame.tscn"
## Ana menü (güçlendirmeler ve istatistikler burada).
const MAIN_MENU_SCENE_PATH: String = "res://Scenes/main_menu.tscn"

const BIOME_DEFS: Array[Dictionary] = [
	{
		"type": BiomeType.GRASSLAND,
		"name": "Yeşil Çayır",
		"path": "res://Scenes/game.tscn",
		"accent": Color(0.45, 0.88, 0.36, 1.0)
	},
	{
		"type": BiomeType.RAINFOREST,
		"name": "Yağmur Ormanı",
		"path": "res://Scenes/game_rainforest.tscn",
		"accent": Color(0.22, 0.86, 0.56, 1.0)
	},
	{
		"type": BiomeType.DESERT,
		"name": "Kavurucu Çöl",
		"path": "res://Scenes/game_desert.tscn",
		"accent": Color(0.98, 0.74, 0.30, 1.0)
	},
	{
		"type": BiomeType.SNOW,
		"name": "Karlı Zirveler",
		"path": "res://Scenes/game_snow.tscn",
		"accent": Color(0.56, 0.86, 1.0, 1.0)
	}
]

var current_biome: BiomeType = BiomeType.GRASSLAND
var current_player: Player = null

var _initialized_scene_id: int = 0
var _is_transitioning: bool = false
var _fade_layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _fade_tween: Tween = null
var _game_over_ui: GameOverUI = null
## Ölüm ekranı sahnesi (görünüm buradan düzenlenir).
const GAME_OVER_UI_SCENE: PackedScene = preload("res://Scenes/UI/game_over_ui.tscn")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_transition_overlay()
	_build_game_over_ui()
	if is_instance_valid(SquadManager):
		if not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.connect(_on_match_state_changed)
	var tree: SceneTree = get_tree()
	if tree != null:
		if not tree.node_added.is_connected(_on_tree_node_added):
			tree.node_added.connect(_on_tree_node_added)
		if tree.current_scene != null:
			call_deferred("_initialize_biome_scene", tree.current_scene)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.ctrl_pressed and key_ev.keycode == KEY_R:
			get_viewport().set_input_as_handled()
			restart_game()


## Oyunu tüm ilerleme ve sahne verileriyle birlikte baştan başlatır (Ctrl+R veya Yeniden Başla).
func restart_game() -> void:
	if _is_transitioning:
		return
	_abort_current_run()
	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("reset_progression"):
		ProgressionManager.call("reset_progression")
	if RESTART_SCENE_PATH.is_empty() or not ResourceLoader.exists(RESTART_SCENE_PATH):
		transition_to_biome(BiomeType.GRASSLAND)
		return
	_transition_to_scene_path(RESTART_SCENE_PATH, _detect_biome_from_path(RESTART_SCENE_PATH))


## Aktif koşuyu bırakıp ana menüye döner.
func go_to_main_menu() -> void:
	if _is_transitioning:
		return
	_abort_current_run()
	_transition_to_scene_path(MAIN_MENU_SCENE_PATH, current_biome)


func is_in_main_menu() -> bool:
	var tree: SceneTree = get_tree()
	return tree != null and tree.current_scene != null and tree.current_scene.scene_file_path == MAIN_MENU_SCENE_PATH


func _abort_current_run() -> void:
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false
	DeathCamController.abort_active()
	Engine.time_scale = 1.0
	HitFeedbackController.reset_all()
	if is_instance_valid(_game_over_ui):
		_game_over_ui.hide_game_over()
	if is_instance_valid(StatsManager):
		StatsManager.end_run(false)


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if not is_instance_valid(_game_over_ui):
		return
	if new_state == SquadManager.MatchState.GAME_OVER:
		# Deathcam ölüm anını gösterirken Game Over UI bekler; bitince devralır.
		# (Player, GAME_OVER state'inden hemen sonra aynı karede deathcam'i başlatır.)
		await get_tree().process_frame
		var dc: DeathCamController = DeathCamController.get_active()
		if dc != null and DeathCamController.is_playing_now():
			var completed: bool = await dc.finished
			if not completed:
				return
		if SquadManager.match_state != SquadManager.MatchState.GAME_OVER or _is_transitioning:
			return
		_game_over_ui.show_game_over()
	else:
		_game_over_ui.hide_game_over()


func _build_game_over_ui() -> void:
	_game_over_ui = GAME_OVER_UI_SCENE.instantiate() as GameOverUI
	_game_over_ui.name = "GameOverUI"
	_game_over_ui.restart_requested.connect(restart_game)
	_game_over_ui.main_menu_requested.connect(go_to_main_menu)
	add_child(_game_over_ui)


func get_biome_defs() -> Array[Dictionary]:
	return BIOME_DEFS


func get_biome_display_name(biome: BiomeType = current_biome) -> String:
	for d: Dictionary in BIOME_DEFS:
		if int(d["type"]) == int(biome):
			return String(d["name"])
	return "Bilinmeyen Biyom"


func get_biome_accent(biome: BiomeType = current_biome) -> Color:
	for d: Dictionary in BIOME_DEFS:
		if int(d["type"]) == int(biome):
			return d["accent"] as Color
	return Color(0.32, 0.88, 1.0, 1.0)


func get_biome_scene_path(biome: BiomeType) -> String:
	for d: Dictionary in BIOME_DEFS:
		if int(d["type"]) == int(biome):
			return String(d["path"])
	return "res://Scenes/game.tscn"


func get_next_biome(from_biome: BiomeType = current_biome) -> BiomeType:
	var idx: int = int(from_biome)
	var next_idx: int = (idx + 1) % BIOME_DEFS.size()
	return int(BIOME_DEFS[next_idx]["type"]) as BiomeType


func is_transitioning() -> bool:
	return _is_transitioning


## Bir sonraki biyoma yumuşak kararma geçişiyle geçer.
func transition_to_next_biome() -> void:
	transition_to_biome(get_next_biome(current_biome))


## Belirtilen biyoma yumuşak kararma geçişiyle geçer.
func transition_to_biome(target_biome: BiomeType) -> void:
	if _is_transitioning:
		return
	_transition_to_scene_path(get_biome_scene_path(target_biome), target_biome)


func _transition_to_scene_path(scene_path: String, target_biome: BiomeType) -> void:
	if _is_transitioning or scene_path.is_empty():
		return

	_is_transitioning = true
	current_biome = target_biome
	_fade_to(1.0, 0.22, func() -> void:
		_perform_scene_switch(scene_path)
	)


func _perform_scene_switch(scene_path: String) -> void:
	HitFeedbackController.reset_all()
	Engine.time_scale = 1.0
	current_player = null
	_initialized_scene_id = 0

	if is_instance_valid(SquadManager):
		SquadManager.reset_for_scene_change()

	var tree: SceneTree = get_tree()
	if tree == null:
		_is_transitioning = false
		_fade_to(0.0, 0.22)
		return

	var err: Error = tree.change_scene_to_file(scene_path)
	if err != OK:
		push_warning("GameManager: Biyom sahnesi yüklenemedi: %s (err=%d)" % [scene_path, int(err)])
		_is_transitioning = false
		_fade_to(0.0, 0.22)


func _on_tree_node_added(node: Node) -> void:
	var tree: SceneTree = get_tree()
	if tree == null or node == null or node == self:
		return
	if node.get_parent() != tree.root:
		return
	if node.scene_file_path.is_empty():
		return
	call_deferred("_initialize_biome_scene", node)


func _initialize_biome_scene(scene_root: Node) -> void:
	if not is_instance_valid(scene_root) or not scene_root.is_inside_tree():
		return
	var sid: int = scene_root.get_instance_id()
	if _initialized_scene_id == sid:
		return
	if not _is_gameplay_biome_scene(scene_root):
		# Menü gibi oynanış dışı sahneye geçildiyse kararmayı kaldır.
		if _is_transitioning and scene_root == get_tree().current_scene:
			_is_transitioning = false
			_fade_to(0.0, 0.28)
		return

	_initialized_scene_id = sid
	current_biome = _detect_biome_from_path(scene_root.scene_file_path)
	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("set_gameplay_ui_visible"):
		ProgressionManager.call("set_gameplay_ui_visible", true)

	ensure_player_spawned(scene_root)

	var biome_name: String = get_biome_display_name(current_biome)
	biome_changed.emit(current_biome, biome_name)

	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("on_biome_scene_entered"):
		ProgressionManager.call("on_biome_scene_entered", biome_name, get_biome_accent(current_biome))

	if _is_transitioning:
		_is_transitioning = false
		_fade_to(0.0, 0.28)


## Mevcut biyom sahnesinde oyuncu yoksa PlayerSpawn konumunda (veya güvenli GridMap merkezinde) üretir.
func ensure_player_spawned(scene_root: Node) -> Player:
	if not is_instance_valid(scene_root):
		return null

	var existing: Player = _find_existing_player(scene_root)
	if existing != null:
		current_player = existing
		_register_player_exclusion(existing)
		return existing

	if PLAYER_SCENE == null:
		push_warning("GameManager: player.tscn yüklenemedi.")
		return null

	var inst: Node = PLAYER_SCENE.instantiate()
	var spawned: Player = inst as Player
	if spawned == null:
		inst.queue_free()
		return null

	spawned.name = "player"
	_register_player_exclusion(spawned)

	var spawn_xform: Transform3D = _resolve_player_spawn_transform(scene_root)
	scene_root.add_child(spawned)
	spawned.global_transform = spawn_xform

	# Intro kamerası aktifse oyuncu kamerasının girdisini hemen kilitle (tek kare sıçrama olmasın)
	if is_instance_valid(SquadManager) and SquadManager.match_state == SquadManager.MatchState.INTRO:
		var cam_pivot: Node = spawned.get_node_or_null("CameraPivotY")
		if cam_pivot != null and cam_pivot.has_method("set_input_enabled"):
			cam_pivot.call("set_input_enabled", false)
		var intro_cam: Camera3D = _find_intro_camera(scene_root)
		if intro_cam != null:
			intro_cam.current = true

	current_player = spawned
	player_spawned.emit(spawned, current_biome)
	return spawned


func _register_player_exclusion(player_node: Node3D) -> void:
	if not player_node.is_in_group("scatter_exclusion"):
		player_node.add_to_group("scatter_exclusion")
	if not player_node.has_meta("exclusion_radius"):
		player_node.set_meta("exclusion_radius", 1.9)


func _resolve_player_spawn_transform(scene_root: Node) -> Transform3D:
	var marker: Node3D = scene_root.get_node_or_null("PlayerSpawn") as Node3D
	if marker != null:
		return marker.global_transform

	var grid_map: GridMap = _find_grid_map(scene_root)
	if grid_map != null and grid_map.mesh_library != null:
		var valid_ids: Dictionary = {}
		for id: int in grid_map.mesh_library.get_item_list():
			if grid_map.mesh_library.get_item_mesh(id) != null:
				valid_ids[id] = true

		# (0, *, 0) veya merkeze en yakın geçerli bloğu seç
		var best_pos := Vector3(0.5, 1.96, 0.5)
		var best_dist_sq: float = INF
		for cell: Vector3i in grid_map.get_used_cells():
			if not valid_ids.has(grid_map.get_cell_item(cell)):
				continue
			var wp: Vector3 = grid_map.to_global(grid_map.map_to_local(cell))
			var d_sq: float = wp.x * wp.x + wp.z * wp.z
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_pos = Vector3(wp.x, wp.y + grid_map.cell_size.y * 0.5 + 1.46, wp.z)
		return Transform3D(Basis.IDENTITY, best_pos)

	return Transform3D(Basis.IDENTITY, Vector3(0.5, 1.96, 0.5))


func _find_existing_player(scene_root: Node) -> Player:
	var direct: Player = scene_root.get_node_or_null("player") as Player
	if direct != null:
		return direct
	for child: Node in scene_root.get_children():
		if child is Player:
			return child as Player
	return null


func _find_grid_map(scene_root: Node) -> GridMap:
	for child: Node in scene_root.get_children():
		if child is GridMap:
			return child as GridMap
	return null


func _find_intro_camera(scene_root: Node) -> Camera3D:
	for child: Node in scene_root.get_children():
		if child is MatchIntroController:
			return child.get_node_or_null("IntroCameraPivotY/IntroCameraPivotX/IntroCamera3D") as Camera3D
	return null


func _is_gameplay_biome_scene(scene_root: Node) -> bool:
	if not (scene_root is Node3D):
		return false
	var has_grid: bool = false
	var has_gameplay_anchor: bool = false
	for child: Node in scene_root.get_children():
		if child is GridMap:
			has_grid = true
		if child is EnemySpawner or child is MatchIntroController or child.name == "PlayerSpawn":
			has_gameplay_anchor = true
	return has_grid and has_gameplay_anchor


func _detect_biome_from_path(path: String) -> BiomeType:
	for d: Dictionary in BIOME_DEFS:
		if String(d["path"]) == path:
			return int(d["type"]) as BiomeType
	var lower: String = path.to_lower()
	if lower.contains("rainforest"):
		return BiomeType.RAINFOREST
	if lower.contains("desert"):
		return BiomeType.DESERT
	if lower.contains("snow"):
		return BiomeType.SNOW
	return BiomeType.GRASSLAND


func _build_transition_overlay() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "BiomeTransitionLayer"
	_fade_layer.layer = 110
	add_child(_fade_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.03, 0.04, 0.06, 0.0)
	_fade_rect.visible = false
	_fade_layer.add_child(_fade_rect)


func _fade_to(target_alpha: float, duration: float, on_complete: Callable = Callable()) -> void:
	if not is_instance_valid(_fade_rect):
		if on_complete.is_valid():
			on_complete.call()
		return

	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()

	_fade_rect.visible = true
	_fade_tween = create_tween().set_ignore_time_scale(true)
	_fade_tween.tween_property(_fade_rect, "color:a", clampf(target_alpha, 0.0, 1.0), maxf(0.04, duration)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_fade_tween.tween_callback(func() -> void:
		if is_instance_valid(_fade_rect) and target_alpha <= 0.01:
			_fade_rect.visible = false
		if on_complete.is_valid():
			on_complete.call()
	)
