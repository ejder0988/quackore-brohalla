extends Node

signal progression_changed(level: int, recruits: int, required: int)
signal level_up_triggered(next_level: int)
signal class_selected(profile: UnitClassProfile)

@export_group("Seviye İlerleme Eğrisi")
@export var recruits_required_per_level: Array[int] = [1, 3, 6, 10, 15]
@export var extra_recruits_per_level_after_array: int = 5

@export_group("Harita ve Sınıf Kaynakları")
@export var map_scenes: Array[PackedScene] = []
@export var class_registry: UnitClassRegistry = preload("res://Resources/Classes/unit_class_registry.tres")

var current_level: int = 1
var recruits_this_level: int = 0
var selected_class_type: UnitClassProfile.UnitClassType = UnitClassProfile.UnitClassType.NORMAL
var selected_class_profile: UnitClassProfile = null

var _hud: ProgressionHUD = null
var _class_ui: ClassSelectionUI = null
var _is_level_transition_pending: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_registry()
	if selected_class_profile == null:
		selected_class_profile = class_registry.get_profile(UnitClassProfile.UnitClassType.NORMAL)
		selected_class_type = selected_class_profile.class_type

	_ensure_ui_nodes()
	_connect_signals()
	_refresh_hud()


func _exit_tree() -> void:
	if is_instance_valid(SquadManager):
		if SquadManager.unit_converted.is_connected(_on_unit_converted):
			SquadManager.unit_converted.disconnect(_on_unit_converted)
		if SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.disconnect(_on_match_state_changed)


func get_recruits_required_for_level(level: int) -> int:
	var idx: int = maxi(0, level - 1)
	if recruits_required_per_level.is_empty():
		return maxi(1, 1 + idx * maxi(1, extra_recruits_per_level_after_array))
	if idx < recruits_required_per_level.size():
		return maxi(1, recruits_required_per_level[idx])
	var last_val: int = maxi(1, recruits_required_per_level[recruits_required_per_level.size() - 1])
	var overflow: int = idx - (recruits_required_per_level.size() - 1)
	return maxi(1, last_val + overflow * maxi(1, extra_recruits_per_level_after_array))


func get_active_player_class_profile() -> UnitClassProfile:
	_ensure_registry()
	if selected_class_profile != null:
		return selected_class_profile
	selected_class_profile = class_registry.get_profile(selected_class_type)
	return selected_class_profile


func reset_progression() -> void:
	_ensure_registry()
	current_level = 1
	recruits_this_level = 0
	selected_class_type = UnitClassProfile.UnitClassType.NORMAL
	selected_class_profile = class_registry.get_profile(UnitClassProfile.UnitClassType.NORMAL)
	_is_level_transition_pending = false
	if is_instance_valid(_class_ui):
		_class_ui.hide_selection()
	_refresh_hud()


func _connect_signals() -> void:
	if not is_instance_valid(SquadManager):
		return
	if not SquadManager.unit_converted.is_connected(_on_unit_converted):
		SquadManager.unit_converted.connect(_on_unit_converted)
	if not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
		SquadManager.match_state_changed.connect(_on_match_state_changed)


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if is_instance_valid(_hud):
		_hud.set_hud_visible(new_state != SquadManager.MatchState.GAME_OVER)


func _on_unit_converted(_unit: Node3D, old_faction_id: int, new_faction_id: int) -> void:
	if _is_level_transition_pending:
		return
	if not is_instance_valid(SquadManager) or not SquadManager.is_gameplay_active():
		return
	if new_faction_id != SquadManager.PLAYER_FACTION_ID:
		return
	if old_faction_id == SquadManager.PLAYER_FACTION_ID:
		return

	recruits_this_level += 1
	var required: int = get_recruits_required_for_level(current_level)
	_refresh_hud()
	progression_changed.emit(current_level, recruits_this_level, required)

	if recruits_this_level >= required:
		_trigger_level_up()


func _trigger_level_up() -> void:
	if _is_level_transition_pending:
		return
	_is_level_transition_pending = true

	HitFeedbackController.reset_all()
	Engine.time_scale = 1.0

	if is_instance_valid(SquadManager):
		SquadManager.set_match_state(SquadManager.MatchState.LEVEL_UP)
		var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
		if is_instance_valid(player_node):
			var cam_pivot: Node = player_node.get_node_or_null("CameraPivotY")
			if cam_pivot != null and cam_pivot.has_method("set_input_enabled"):
				cam_pivot.call("set_input_enabled", false)

	_ensure_registry()
	_ensure_ui_nodes()

	var preview_sheet: Texture2D = null
	var body_count: int = 15
	if is_instance_valid(SquadManager):
		var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
		if is_instance_valid(player_node):
			var body_vis: BodyVisualComponent = player_node.get_node_or_null("BodyVisualComponent") as BodyVisualComponent
			if body_vis != null:
				body_count = body_vis.body_count
				if body_vis.idle_sheet != null:
					preview_sheet = body_vis.idle_sheet
				elif is_instance_valid(body_vis.get_sprite()):
					preview_sheet = body_vis.get_sprite().texture

	var choices: Array[UnitClassProfile] = class_registry.get_all_profiles()
	level_up_triggered.emit(current_level + 1)
	_class_ui.show_selection(current_level + 1, choices, preview_sheet, body_count)


func _on_class_chosen(profile: UnitClassProfile) -> void:
	if profile == null:
		_ensure_registry()
		profile = class_registry.get_profile(UnitClassProfile.UnitClassType.MUSCULAR)

	selected_class_profile = profile
	selected_class_type = profile.class_type
	current_level += 1
	recruits_this_level = 0
	class_selected.emit(profile)
	_refresh_hud()
	progression_changed.emit(current_level, recruits_this_level, get_recruits_required_for_level(current_level))

	call_deferred("_transition_to_next_map")


func _transition_to_next_map() -> void:
	HitFeedbackController.reset_all()
	Engine.time_scale = 1.0
	if is_instance_valid(SquadManager):
		SquadManager.reset_for_scene_change()

	var valid_maps: Array[PackedScene] = []
	for scene: PackedScene in map_scenes:
		if scene != null:
			valid_maps.append(scene)

	var tree: SceneTree = get_tree()
	if tree == null:
		_is_level_transition_pending = false
		return

	if valid_maps.size() > 1:
		var map_idx: int = (current_level - 1) % valid_maps.size()
		tree.change_scene_to_packed(valid_maps[map_idx])
	elif valid_maps.size() == 1:
		tree.change_scene_to_packed(valid_maps[0])
	else:
		tree.reload_current_scene()

	_is_level_transition_pending = false


func _ensure_registry() -> void:
	if class_registry == null:
		class_registry = load("res://Resources/Classes/unit_class_registry.tres") as UnitClassRegistry
	if class_registry == null:
		class_registry = UnitClassRegistry.create_default()


func _ensure_ui_nodes() -> void:
	if not is_instance_valid(_hud):
		_hud = ProgressionHUD.new()
		_hud.name = "ProgressionHUD"
		add_child(_hud)

	if not is_instance_valid(_class_ui):
		_class_ui = ClassSelectionUI.new()
		_class_ui.name = "ClassSelectionUI"
		_class_ui.class_chosen.connect(_on_class_chosen)
		add_child(_class_ui)


func _refresh_hud() -> void:
	if not is_instance_valid(_hud):
		return
	var required: int = get_recruits_required_for_level(current_level)
	var profile: UnitClassProfile = get_active_player_class_profile()
	var label_name: String = profile.display_name if profile != null else "Normal"
	_hud.update_display(current_level, recruits_this_level, required, label_name)
