extends Node

enum RoomModifier {
	NONE,
	SWARM,
	ELITE,
	MUTATION
}

signal progression_changed(level: int, recruits: int, required: int)
signal level_up_triggered(next_level: int)
signal class_selected(profile: UnitClassProfile)
signal mutation_selected(mutation: Dictionary)
signal room_modifier_changed(modifier: RoomModifier)

@export_group("Seviye İlerleme Eğrisi")
@export var recruits_required_per_level: Array[int] = [1, 3, 6, 10, 15]
@export var extra_recruits_per_level_after_array: int = 5
## True ise her seviyede sınıf değiştirilebilir; false ise yalnızca NORMAL sınıftayken sınıf seçimi açılır.
@export var allow_class_reselection_every_level: bool = false

@export_group("Harita ve Sınıf Kaynakları")
@export var map_scenes: Array[PackedScene] = []
@export var class_registry: UnitClassRegistry = preload("res://Resources/Classes/unit_class_registry.tres")

var current_level: int = 1
var recruits_this_level: int = 0
var selected_class_type: UnitClassProfile.UnitClassType = UnitClassProfile.UnitClassType.NORMAL
var selected_class_profile: UnitClassProfile = null
var selected_class_level: int = 1

var active_room_modifier: RoomModifier = RoomModifier.NONE
var pending_room_modifier: RoomModifier = RoomModifier.NONE

# Biriken mutasyon çarpanları
var player_hp_mult: float = 1.0
var player_damage_mult: float = 1.0
var player_speed_mult: float = 1.0
var player_attack_speed_mult: float = 1.0
var player_range_mult: float = 1.0
var army_hp_mult: float = 1.0
var army_damage_mult: float = 1.0
var acquired_mutations: Array[String] = []

var _hud: ProgressionHUD = null
var _class_ui: ClassSelectionUI = null
var _mutation_ui: MutationSelectionUI = null
var _is_level_transition_pending: bool = false
var _remaining_mutation_picks: int = 0
var _total_mutation_picks_this_transition: int = 0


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


func get_active_player_class_level() -> int:
	if selected_class_type == UnitClassProfile.UnitClassType.NORMAL:
		return 1
	return clampi(selected_class_level, 1, UnitClassProfile.MAX_CLASS_LEVEL)


## Debug veya sınıf yükseltme akışı için oyuncunun sınıfını ve seviyesini (1..5) anında uygular.
func set_player_class_and_level(class_type: UnitClassProfile.UnitClassType, class_level: int = 1) -> void:
	_ensure_registry()
	var profile: UnitClassProfile = class_registry.get_profile(class_type)
	selected_class_type = class_type
	selected_class_profile = profile
	selected_class_level = 1 if class_type == UnitClassProfile.UnitClassType.NORMAL else clampi(class_level, 1, profile.get_max_level())
	if is_instance_valid(SquadManager):
		var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
		if is_instance_valid(player_node) and player_node.has_method("apply_class_profile"):
			player_node.call("apply_class_profile", profile, selected_class_level)
	class_selected.emit(profile)
	_refresh_hud()


func get_active_room_modifier() -> RoomModifier:
	return active_room_modifier


func get_room_modifier_display_name(mod: RoomModifier) -> String:
	match mod:
		RoomModifier.SWARM:
			return "Sürü Odası"
		RoomModifier.ELITE:
			return "Elit Arena"
		RoomModifier.MUTATION:
			return "Mutasyon Odası"
		_:
			return ""


func apply_player_mutations_to_stats(stats: UnitStats) -> void:
	if stats == null:
		return
	stats.max_hp_multiplier = maxf(0.1, player_hp_mult)
	stats.damage_multiplier = maxf(0.1, player_damage_mult)
	stats.move_speed_multiplier = maxf(0.1, player_speed_mult)
	stats.attack_speed_multiplier = maxf(0.1, player_attack_speed_mult)
	stats.range_multiplier = maxf(0.1, player_range_mult)


func get_army_hp_multiplier() -> float:
	return maxf(0.1, army_hp_mult)


func get_army_damage_multiplier() -> float:
	return maxf(0.1, army_damage_mult)


func reset_progression() -> void:
	_ensure_registry()
	current_level = 1
	recruits_this_level = 0
	selected_class_type = UnitClassProfile.UnitClassType.NORMAL
	selected_class_profile = class_registry.get_profile(UnitClassProfile.UnitClassType.NORMAL)
	selected_class_level = 1
	active_room_modifier = RoomModifier.NONE
	pending_room_modifier = RoomModifier.NONE
	player_hp_mult = 1.0
	player_damage_mult = 1.0
	player_speed_mult = 1.0
	player_attack_speed_mult = 1.0
	player_range_mult = 1.0
	army_hp_mult = 1.0
	army_damage_mult = 1.0
	acquired_mutations.clear()
	_is_level_transition_pending = false
	_remaining_mutation_picks = 0
	_total_mutation_picks_this_transition = 0
	if is_instance_valid(_class_ui):
		_class_ui.hide_selection()
	if is_instance_valid(_mutation_ui):
		_mutation_ui.hide_selection()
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
	if new_state == SquadManager.MatchState.PLAYING and active_room_modifier != RoomModifier.NONE:
		var room_label: String = get_room_modifier_display_name(active_room_modifier)
		if not room_label.is_empty() and is_instance_valid(_hud):
			_hud.show_banner("Aktif Oda: %s" % room_label, _get_room_accent(active_room_modifier), 2.4)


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
		_trigger_level_up(int(RoomModifier.NONE))


func _trigger_level_up(room_modifier_int: int = 0) -> void:
	if _is_level_transition_pending:
		return
	_is_level_transition_pending = true

	pending_room_modifier = clampi(room_modifier_int, 0, int(RoomModifier.MUTATION)) as RoomModifier
	room_modifier_changed.emit(pending_room_modifier)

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

	# Mutasyon kartı hakkı: taban 1, Mutasyon Odası seçildiyse +1, Elit Arena tamamlandıysa +1
	var picks: int = 1
	if pending_room_modifier == RoomModifier.MUTATION:
		picks += 1
	if active_room_modifier == RoomModifier.ELITE:
		picks += 1
	_remaining_mutation_picks = picks
	_total_mutation_picks_this_transition = picks

	level_up_triggered.emit(current_level + 1)

	var should_pick_class: bool = (
		selected_class_type == UnitClassProfile.UnitClassType.NORMAL
		or allow_class_reselection_every_level
	)
	if should_pick_class:
		_show_class_selection()
	else:
		_show_next_mutation_selection()


func _show_class_selection() -> void:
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
	_class_ui.show_selection(current_level + 1, choices, preview_sheet, body_count)


func _on_class_chosen(profile: UnitClassProfile) -> void:
	if profile == null:
		_ensure_registry()
		profile = class_registry.get_profile(UnitClassProfile.UnitClassType.MEDIUM)

	var was_same_class: bool = (selected_class_type == profile.class_type and profile.class_type != UnitClassProfile.UnitClassType.NORMAL)
	selected_class_profile = profile
	selected_class_type = profile.class_type
	if profile.class_type == UnitClassProfile.UnitClassType.NORMAL:
		selected_class_level = 1
	elif was_same_class:
		selected_class_level = mini(profile.get_max_level(), selected_class_level + 1)
	else:
		selected_class_level = 1
	class_selected.emit(profile)
	_refresh_hud()

	if _remaining_mutation_picks > 0:
		_show_next_mutation_selection()
	else:
		_finalize_level_advance()


func _show_next_mutation_selection() -> void:
	var pick_idx: int = (_total_mutation_picks_this_transition - _remaining_mutation_picks) + 1
	var title: String = "MUTASYON KARTI SEÇ"
	if _total_mutation_picks_this_transition > 1:
		title = "MUTASYON KARTI SEÇ (%d / %d)" % [pick_idx, _total_mutation_picks_this_transition]

	var room_name: String = get_room_modifier_display_name(pending_room_modifier)
	var subtitle: String = "Sıradaki oda: %s — Kalıcı bir güçlendirme seç" % (room_name if not room_name.is_empty() else "Standart Arena")
	var hand: Array[Dictionary] = _draw_mutation_hand(3)
	_mutation_ui.show_mutations(title, subtitle, hand)


func _on_mutation_chosen(mutation: Dictionary) -> void:
	_apply_mutation_card(mutation)
	mutation_selected.emit(mutation)
	_remaining_mutation_picks = maxi(0, _remaining_mutation_picks - 1)
	_refresh_hud()

	if _remaining_mutation_picks > 0:
		_show_next_mutation_selection()
	else:
		_finalize_level_advance()


func _finalize_level_advance() -> void:
	current_level += 1
	recruits_this_level = 0
	if selected_class_type != UnitClassProfile.UnitClassType.NORMAL and not allow_class_reselection_every_level:
		# İlk kez sınıf seçildikten sonraki seviye atlamalarında sınıf seviyesi 5'e kadar yükselir.
		if current_level > 2:
			selected_class_level = mini(UnitClassProfile.MAX_CLASS_LEVEL, selected_class_level + 1)
	active_room_modifier = pending_room_modifier
	pending_room_modifier = RoomModifier.NONE

	_refresh_hud()
	progression_changed.emit(current_level, recruits_this_level, get_recruits_required_for_level(current_level))
	call_deferred("_transition_to_next_map")


func _transition_to_next_map() -> void:
	if is_instance_valid(GameManager):
		_is_level_transition_pending = false
		GameManager.transition_to_next_biome()
		return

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


func on_biome_scene_entered(biome_name: String, accent: Color) -> void:
	_is_level_transition_pending = false
	_refresh_hud()
	if is_instance_valid(_hud) and not biome_name.is_empty():
		_hud.show_banner("Biyom: %s" % biome_name, accent, 2.8)


func _apply_mutation_card(mutation: Dictionary) -> void:
	var mid: String = String(mutation.get("id", "unknown"))
	acquired_mutations.append(mid)
	var effects: Dictionary = mutation.get("effects", {}) as Dictionary
	player_hp_mult *= float(effects.get("player_hp", 1.0))
	player_damage_mult *= float(effects.get("player_damage", 1.0))
	player_speed_mult *= float(effects.get("player_speed", 1.0))
	player_attack_speed_mult *= float(effects.get("player_attack_speed", 1.0))
	player_range_mult *= float(effects.get("player_range", 1.0))
	army_hp_mult *= float(effects.get("army_hp", 1.0))
	army_damage_mult *= float(effects.get("army_damage", 1.0))


func _draw_mutation_hand(count: int) -> Array[Dictionary]:
	var pool: Array[Dictionary] = _get_mutation_pool()
	pool.shuffle()
	var hand: Array[Dictionary] = []
	for i: int in range(mini(count, pool.size())):
		hand.append(pool[i])
	return hand


func _get_mutation_pool() -> Array[Dictionary]:
	return [
		{
			"id": "titan_blood",
			"tag": "LİDER DAYANIKLILIĞI",
			"title": "Titan Kanı",
			"stat_text": "+%25 Lider Canı",
			"description": "Maksimum canın kalıcı olarak artar ve uzun çatışmalarda ayakta kalmanı sağlar.",
			"accent": Color(0.32, 0.90, 0.56, 1.0),
			"effects": {"player_hp": 1.25}
		},
		{
			"id": "iron_fists",
			"tag": "LİDER SALDIRISI",
			"title": "Demir Yumruk",
			"stat_text": "+%22 Lider Hasarı",
			"description": "Yumrukların çok daha sert vurur, düşmanları hızla safına katarsın.",
			"accent": Color(0.98, 0.42, 0.26, 1.0),
			"effects": {"player_damage": 1.22}
		},
		{
			"id": "adrenaline_rush",
			"tag": "HIZ & TEMPO",
			"title": "Adrenalin Patlaması",
			"stat_text": "+%14 Hız  |  +%18 Saldırı Hızı",
			"description": "Daha çevik hareket eder ve art arda daha hızlı yumruk atarsın.",
			"accent": Color(0.28, 0.84, 1.0, 1.0),
			"effects": {"player_speed": 1.14, "player_attack_speed": 1.18}
		},
		{
			"id": "war_banner",
			"tag": "ORDU GÜCÜ",
			"title": "Savaş Sancağı",
			"stat_text": "+%20 Ordu Hasarı",
			"description": "Safına kattığın tüm askerlerin yakın dövüş hasarı kalıcı olarak yükselir.",
			"accent": Color(0.98, 0.72, 0.20, 1.0),
			"effects": {"army_damage": 1.20}
		},
		{
			"id": "steel_phalanx",
			"tag": "ORDU SAVUNMASI",
			"title": "Çelik Falanks",
			"stat_text": "+%25 Ordu Canı",
			"description": "Takipçilerin daha fazla darbe emer ve büyük savaşlarda dağılmaz.",
			"accent": Color(0.52, 0.68, 1.0, 1.0),
			"effects": {"army_hp": 1.25}
		},
		{
			"id": "long_reach",
			"tag": "MENZİL & KONTROL",
			"title": "Uzun Erişim",
			"stat_text": "+%18 Menzil  |  +%12 Hasar",
			"description": "Saldırı ve algılama menzilin genişler, ilk vuruşu hep sen yaparsın.",
			"accent": Color(0.78, 0.48, 1.0, 1.0),
			"effects": {"player_range": 1.18, "player_damage": 1.12}
		}
	]


func _get_room_accent(mod: RoomModifier) -> Color:
	match mod:
		RoomModifier.SWARM:
			return Color(0.22, 0.62, 1.0, 1.0)
		RoomModifier.ELITE:
			return Color(1.0, 0.24, 0.22, 1.0)
		RoomModifier.MUTATION:
			return Color(1.0, 0.84, 0.18, 1.0)
		_:
			return Color(0.32, 0.88, 1.0, 1.0)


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

	if not is_instance_valid(_mutation_ui):
		_mutation_ui = MutationSelectionUI.new()
		_mutation_ui.name = "MutationSelectionUI"
		_mutation_ui.mutation_chosen.connect(_on_mutation_chosen)
		add_child(_mutation_ui)


func _refresh_hud() -> void:
	if not is_instance_valid(_hud):
		return
	var required: int = get_recruits_required_for_level(current_level)
	var profile: UnitClassProfile = get_active_player_class_profile()
	var label_name: String = profile.display_name if profile != null else "Normal"
	if profile != null and profile.class_type != UnitClassProfile.UnitClassType.NORMAL:
		label_name = "%s Lv.%d" % [label_name, get_active_player_class_level()]
	var room_name: String = get_room_modifier_display_name(active_room_modifier)
	var biome_name: String = GameManager.get_biome_display_name() if is_instance_valid(GameManager) else ""
	_hud.update_display(
		current_level,
		recruits_this_level,
		required,
		label_name,
		room_name,
		acquired_mutations.size(),
		biome_name
	)
