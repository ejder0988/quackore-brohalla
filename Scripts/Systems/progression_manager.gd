extends Node

enum RoomModifier {
	NONE,
	SWARM,
	ELITE,
	MUTATION
}

enum CardPhase {
	NONE,
	CLASS_UPGRADE,
	GENERAL_ROUND
}

signal progression_changed(round_index: int, kills: int, required: int)
signal evolution_glow_started(round_index: int, kills: int, required: int)
signal level_up_triggered(next_round: int)
signal class_selected(profile: UnitClassProfile)
signal card_selected(card: UpgradeCardData, is_class_card: bool)
signal room_modifier_changed(modifier: RoomModifier)

@export_group("El Süreleri ve Parlama (Gelişim) Eğrisi")
## Her el için ayrı süre (saniye). Sağ ve soldaki iki sprite tam bu süre bittiğinde ortada birbirine değer.
@export var round_durations: Array[float] = [30.0, 35.0, 40.0, 45.0]
## Dizi bittikten sonraki eller için kullanılacak varsayılan el süresi (saniye).
@export_range(5.0, 300.0, 1.0, "suffix:sn") var fallback_round_duration: float = 45.0
## Sırayla her parlama (gelişim) aşaması için gereken öldürme/safına katma sayısı.
## İlk aşama 1 adam, sonrakiler giderek artar.
@export var recruits_required_per_level: Array[int] = [1, 3, 6, 10, 15]
@export var extra_recruits_per_level_after_array: int = 5
## 0 ise eller aynı haritada kesintisiz devam eder (ordun ve iyileştirme kartları korunur).
## > 0 ise her N elde bir sonraki biyoma geçilir.
@export_range(0, 20) var transition_biome_every_n_rounds: int = 0

@export_group("Üst Yaklaşan Sprite Animasyonu (Sol & Sağ)")
## Ekranın sol dışından girip ortaya doğru ilerleyecek sprite.
@export var left_approach_sprite: Texture2D = null
## Ekranın sağ dışından girip ortaya doğru ilerleyecek sprite (boşsa sol sprite yatay aynalanır).
@export var right_approach_sprite: Texture2D = null
## Parlama (gelişim hazır) durumundayken soldaki sprite için alternatif görsel (opsiyonel).
@export var left_approach_glow_sprite: Texture2D = null
## Parlama (gelişim hazır) durumundayken sağdaki sprite için alternatif görsel (opsiyonel).
@export var right_approach_glow_sprite: Texture2D = null
## İki sprite'ın ekrandaki boyutu (piksel).
@export var approach_sprite_size: Vector2 = Vector2(96.0, 96.0)
## Ekranın üst kenarından boşluk (piksel).
@export var approach_top_margin: float = 16.0
## Sprite kenarlarında şeffaf boşluk varsa tam temas anını ince ayarlamak için (pozitif = biraz daha yaklaşır).
@export var approach_meeting_overlap_px: float = 0.0
## Sağdaki sprite'ı yatay çevir (ayna).
@export var flip_right_sprite_h: bool = false
## Parlama (gelişim hazır) rengi.
@export var timer_glow_color: Color = Color(1.0, 0.88, 0.30, 1.0)

@export_group("El Sonu Genel Kart Havuzu")
## Her el kapandığında rastgele 4 tanesi çıkan genel kartlar (Inspector'dan tamamen düzenlenebilir).
@export var general_round_cards: Array[UpgradeCardData] = []
@export_range(1, 6) var cards_offered_per_pick: int = 4

@export_group("Harita ve Sınıf Kaynakları")
@export var map_scenes: Array[PackedScene] = []
@export var class_registry: UnitClassRegistry = preload("res://Resources/Classes/unit_class_registry.tres")

var current_level: int = 1
var evolution_stage: int = 0
var recruits_this_level: int = 0
var round_elapsed: float = 0.0
var is_evolution_ready: bool = false

var selected_class_type: UnitClassProfile.UnitClassType = UnitClassProfile.UnitClassType.NORMAL
var selected_class_profile: UnitClassProfile = null
var selected_class_level: int = 1

var active_room_modifier: RoomModifier = RoomModifier.NONE
var pending_room_modifier: RoomModifier = RoomModifier.NONE

# Biriken kart / mutasyon çarpanları ve eklemeli bonuslar
var player_hp_mult: float = 1.0
var player_damage_mult: float = 1.0
var player_speed_mult: float = 1.0
var player_attack_speed_mult: float = 1.0
var player_range_mult: float = 1.0
var player_dodge_bonus: float = 0.0
var player_block_bonus: float = 0.0
var player_one_shot_risk: float = 0.0
var player_knockback_res_bonus: float = 0.0
var player_crit_chance: float = 0.0

var army_hp_mult: float = 1.0
var army_damage_mult: float = 1.0
var army_speed_mult: float = 1.0

var acquired_mutations: Array[String] = []
var acquired_card_counts: Dictionary = {}

var _hud: ProgressionHUD = null
var _class_ui: ClassSelectionUI = null
var _mutation_ui: MutationSelectionUI = null
var _is_level_transition_pending: bool = false
var _pending_card_phase: CardPhase = CardPhase.NONE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_registry()
	_ensure_general_cards()
	if selected_class_profile == null:
		selected_class_profile = class_registry.get_profile(UnitClassProfile.UnitClassType.NORMAL)
		selected_class_type = selected_class_profile.class_type

	_ensure_ui_nodes()
	_configure_hud_timer_visuals()
	_connect_signals()
	_refresh_hud()


func _exit_tree() -> void:
	if is_instance_valid(SquadManager):
		if SquadManager.unit_converted.is_connected(_on_unit_converted):
			SquadManager.unit_converted.disconnect(_on_unit_converted)
		if SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.disconnect(_on_match_state_changed)


func _process(delta: float) -> void:
	if _is_level_transition_pending:
		return
	if not is_instance_valid(SquadManager) or not SquadManager.is_gameplay_active():
		return

	var total_dur: float = get_current_round_duration()
	round_elapsed = minf(total_dur, round_elapsed + delta)
	var progress: float = clampf(round_elapsed / total_dur, 0.0, 1.0)
	var remaining: float = maxf(0.0, total_dur - round_elapsed)

	if is_instance_valid(_hud):
		_hud.update_round_timer(
			progress,
			remaining,
			total_dur,
			recruits_this_level,
			get_recruits_required_for_evolution(),
			is_evolution_ready
		)

	if round_elapsed >= total_dur:
		_on_round_timer_finished()


func get_current_round_duration() -> float:
	return get_round_duration(current_level)


func get_round_duration(round_index: int) -> float:
	var idx: int = maxi(0, round_index - 1)
	if not round_durations.is_empty():
		if idx < round_durations.size():
			return maxf(1.0, round_durations[idx])
		return maxf(1.0, round_durations[round_durations.size() - 1])
	return maxf(1.0, fallback_round_duration)


func get_recruits_required_for_level(level: int) -> int:
	var idx: int = maxi(0, level - 1)
	return _get_required_at_index(idx)


func get_recruits_required_for_evolution() -> int:
	return _get_required_at_index(evolution_stage)


func _get_required_at_index(idx: int) -> int:
	var safe_idx: int = maxi(0, idx)
	if recruits_required_per_level.is_empty():
		return maxi(1, 1 + safe_idx * maxi(1, extra_recruits_per_level_after_array))
	if safe_idx < recruits_required_per_level.size():
		return maxi(1, recruits_required_per_level[safe_idx])
	var last_val: int = maxi(1, recruits_required_per_level[recruits_required_per_level.size() - 1])
	var overflow: int = safe_idx - (recruits_required_per_level.size() - 1)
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
	_apply_profile_to_live_player(profile, selected_class_level)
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
	stats.max_hp_multiplier = maxf(0.15, player_hp_mult)
	stats.damage_multiplier = maxf(0.15, player_damage_mult)
	stats.move_speed_multiplier = maxf(0.20, player_speed_mult)
	stats.attack_speed_multiplier = maxf(0.20, player_attack_speed_mult)
	stats.range_multiplier = maxf(0.30, player_range_mult)


func apply_player_combat_bonuses(combat: MeleeCombatComponent, profile: UnitClassProfile, class_level: int = 1) -> void:
	if not is_instance_valid(combat):
		return
	var base_dodge: float = profile.get_effective_dodge_chance(class_level) if profile != null else 0.0
	combat.dodge_chance = clampf(base_dodge + player_dodge_bonus, 0.0, 0.90)

	if profile != null and profile.can_block():
		var base_block: float = profile.get_effective_auto_block_chance(class_level)
		combat.auto_block_chance = clampf(base_block + player_block_bonus, 0.0, 0.90)
	else:
		combat.auto_block_chance = 0.0

	var base_kb_res: float = profile.knockback_resistance if profile != null else 0.0
	combat.knockback_resistance = clampf(base_kb_res + player_knockback_res_bonus, 0.0, 0.95)
	combat.one_shot_vulnerability_chance = clampf(player_one_shot_risk, 0.0, 0.95)
	combat.crit_chance = clampf(player_crit_chance, 0.0, 0.95)


func get_army_hp_multiplier() -> float:
	return maxf(0.15, army_hp_mult)


func get_army_damage_multiplier() -> float:
	return maxf(0.15, army_damage_mult)


func get_army_speed_multiplier() -> float:
	return maxf(0.25, army_speed_mult)


func reset_progression() -> void:
	_ensure_registry()
	current_level = 1
	evolution_stage = 0
	recruits_this_level = 0
	round_elapsed = 0.0
	is_evolution_ready = false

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
	player_dodge_bonus = 0.0
	player_block_bonus = 0.0
	player_one_shot_risk = 0.0
	player_knockback_res_bonus = 0.0
	player_crit_chance = 0.0

	army_hp_mult = 1.0
	army_damage_mult = 1.0
	army_speed_mult = 1.0

	acquired_mutations.clear()
	acquired_card_counts.clear()
	_is_level_transition_pending = false
	_pending_card_phase = CardPhase.NONE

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
	var required: int = get_recruits_required_for_evolution()
	progression_changed.emit(current_level, recruits_this_level, required)

	# Adam öldürünce direk kart çıkmaz! Hedef dolarsa yaklaşan sprite'lar parlamaya başlar.
	if not is_evolution_ready and recruits_this_level >= required:
		is_evolution_ready = true
		evolution_glow_started.emit(current_level, recruits_this_level, required)

	_refresh_hud()


func _on_round_timer_finished() -> void:
	if _is_level_transition_pending:
		return
	_is_level_transition_pending = true

	HitFeedbackController.reset_all()
	Engine.time_scale = 1.0

	if is_instance_valid(SquadManager):
		SquadManager.set_match_state(SquadManager.MatchState.LEVEL_UP)
		_set_player_camera_input(false)

	_ensure_registry()
	_ensure_general_cards()
	_ensure_ui_nodes()

	if is_instance_valid(_hud):
		_hud.play_meeting_flash()

	level_up_triggered.emit(current_level + 1)

	# 1) Süre dolmadan parladıysa: önce sınıf seçimi (ilk kez — 4 tür) veya seçilen sınıfın 4 geliştirme kartı.
	if is_evolution_ready:
		if selected_class_type == UnitClassProfile.UnitClassType.NORMAL:
			_show_class_selection()
			return
		else:
			_show_class_upgrade_cards()
			return

	# 2) Parlamadıysa bile her el kapandığında genel kartlar verilir.
	_show_general_round_cards()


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
	_class_ui.show_selection(current_level, choices, preview_sheet, body_count)


func _on_class_chosen(profile: UnitClassProfile) -> void:
	if profile == null:
		_ensure_registry()
		profile = class_registry.get_profile(UnitClassProfile.UnitClassType.MEDIUM)

	# Seçilen adam türü artık kalıcı default sınıf olur.
	selected_class_profile = profile
	selected_class_type = profile.class_type
	selected_class_level = 1
	evolution_stage += 1

	_apply_profile_to_live_player(profile, selected_class_level)
	class_selected.emit(profile)
	_refresh_hud()

	# Sınıf seçildikten sonra her el sonu olduğu gibi genel kart ekranına geç.
	_show_general_round_cards()


func _show_class_upgrade_cards() -> void:
	_pending_card_phase = CardPhase.CLASS_UPGRADE
	var profile: UnitClassProfile = get_active_player_class_profile()
	var pool: Array[UpgradeCardData] = profile.get_upgrade_cards() if profile != null else []
	var hand: Array[UpgradeCardData] = _draw_cards_from_pool(pool, cards_offered_per_pick)

	if hand.is_empty():
		_show_general_round_cards()
		return

	var cls_name: String = profile.display_name.to_upper() if profile != null else "SINIF"
	var next_cls_lv: int = mini(profile.get_max_level() if profile != null else 5, selected_class_level + 1)
	var title: String = "%s  •  LV.%d" % [cls_name, next_cls_lv]
	_mutation_ui.show_upgrade_cards(title, "", hand)


func _show_general_round_cards() -> void:
	_pending_card_phase = CardPhase.GENERAL_ROUND
	_ensure_general_cards()
	var hand: Array[UpgradeCardData] = _draw_cards_from_pool(general_round_cards, cards_offered_per_pick)

	if hand.is_empty():
		_finalize_round_advance()
		return

	var title: String = "EL %d" % current_level
	_mutation_ui.show_upgrade_cards(title, "", hand)


func _on_upgrade_card_chosen(card: UpgradeCardData) -> void:
	var was_class_phase: bool = (_pending_card_phase == CardPhase.CLASS_UPGRADE)
	_apply_upgrade_card(card)
	card_selected.emit(card, was_class_phase)

	if was_class_phase:
		evolution_stage += 1
		if selected_class_profile != null and selected_class_type != UnitClassProfile.UnitClassType.NORMAL:
			selected_class_level = mini(selected_class_profile.get_max_level(), selected_class_level + 1)
			_apply_profile_to_live_player(selected_class_profile, selected_class_level, true)
		_refresh_hud()
		_show_general_round_cards()
	else:
		_refresh_hud()
		_finalize_round_advance()


func _finalize_round_advance() -> void:
	current_level += 1
	recruits_this_level = 0
	round_elapsed = 0.0
	is_evolution_ready = false
	_pending_card_phase = CardPhase.NONE

	_refresh_hud()
	progression_changed.emit(current_level, recruits_this_level, get_recruits_required_for_evolution())

	if transition_biome_every_n_rounds > 0 and ((current_level - 1) % transition_biome_every_n_rounds) == 0:
		call_deferred("_transition_to_next_map")
		return

	_is_level_transition_pending = false
	if is_instance_valid(SquadManager):
		SquadManager.start_opening_grace(0.85)
		SquadManager.set_match_state(SquadManager.MatchState.PLAYING)
	_set_player_camera_input(true)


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
	round_elapsed = 0.0
	_refresh_hud()
	if is_instance_valid(_hud) and not biome_name.is_empty():
		_hud.show_banner("Biyom: %s" % biome_name, accent, 2.8)


func _apply_upgrade_card(card: UpgradeCardData) -> void:
	if card == null:
		return
	var cid: String = card.id if not card.id.is_empty() else card.title
	acquired_mutations.append(cid)
	acquired_card_counts[cid] = int(acquired_card_counts.get(cid, 0)) + 1

	var player_dirty: bool = false
	var army_dirty: bool = false

	for entry: CardEffectEntry in card.effects:
		if entry == null:
			continue
		var pct: float = entry.value / 100.0
		match entry.effect_type:
			CardEffectEntry.EffectType.PLAYER_MAX_HP_PCT:
				player_hp_mult = maxf(0.15, player_hp_mult * (1.0 + pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_DAMAGE_PCT:
				player_damage_mult = maxf(0.15, player_damage_mult * (1.0 + pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_MOVE_SPEED_PCT:
				player_speed_mult = maxf(0.20, player_speed_mult * (1.0 + pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_ATTACK_SPEED_PCT:
				player_attack_speed_mult = maxf(0.20, player_attack_speed_mult * (1.0 + pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_RANGE_PCT:
				player_range_mult = maxf(0.30, player_range_mult * (1.0 + pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_DODGE_CHANCE_PCT:
				player_dodge_bonus = clampf(player_dodge_bonus + pct, -0.50, 0.85)
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_BLOCK_CHANCE_PCT:
				player_block_bonus = clampf(player_block_bonus + pct, -0.50, 0.85)
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_ONE_SHOT_RISK_PCT:
				player_one_shot_risk = clampf(player_one_shot_risk + pct, 0.0, 0.95)
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_KNOCKBACK_RES_PCT:
				player_knockback_res_bonus = clampf(player_knockback_res_bonus + pct, -0.50, 0.90)
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_CRIT_CHANCE_PCT:
				player_crit_chance = clampf(player_crit_chance + pct, 0.0, 0.95)
				player_dirty = true
			CardEffectEntry.EffectType.ARMY_MAX_HP_PCT:
				army_hp_mult = maxf(0.15, army_hp_mult * (1.0 + pct))
				army_dirty = true
			CardEffectEntry.EffectType.ARMY_DAMAGE_PCT:
				army_damage_mult = maxf(0.15, army_damage_mult * (1.0 + pct))
				army_dirty = true
			CardEffectEntry.EffectType.ARMY_MOVE_SPEED_PCT:
				army_speed_mult = maxf(0.25, army_speed_mult * (1.0 + pct))
				army_dirty = true
			CardEffectEntry.EffectType.GENERAL_DAMAGE_PCT:
				player_damage_mult = maxf(0.15, player_damage_mult * (1.0 + pct))
				army_damage_mult = maxf(0.15, army_damage_mult * (1.0 + pct))
				player_dirty = true
				army_dirty = true
			CardEffectEntry.EffectType.HEAL_ALLY_UNITS_COUNT:
				_heal_wounded_allies(maxi(1, int(round(absf(entry.value)))))
			CardEffectEntry.EffectType.HEAL_ALL_UNITS_PCT:
				_heal_all_player_units_pct(clampf(entry.value / 100.0, 0.0, 1.0))
			CardEffectEntry.EffectType.HEAL_PLAYER_PCT:
				_heal_player_pct(clampf(entry.value / 100.0, 0.0, 1.0))

	if player_dirty:
		_refresh_live_player_stats()
	if army_dirty:
		_refresh_live_army_stats()


func _heal_wounded_allies(count: int) -> void:
	if not is_instance_valid(SquadManager):
		return
	var members: Array[Node3D] = SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID)
	var candidates: Array[Dictionary] = []
	for member: Node3D in members:
		if not is_instance_valid(member):
			continue
		var h: HealthComponent = SquadManager.get_unit_health(member)
		if h == null or h.is_dead:
			continue
		candidates.append({
			"node": member,
			"health": h,
			"ratio": h.get_health_ratio()
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["ratio"]) < float(b["ratio"])
	)

	var healed_count: int = 0
	for item: Dictionary in candidates:
		if healed_count >= count:
			break
		var h: HealthComponent = item["health"] as HealthComponent
		var node: Node3D = item["node"] as Node3D
		if h.current_hp < h.max_hp:
			h.heal(h.max_hp)
			_play_heal_feedback(node)
			healed_count += 1

	if healed_count < count:
		var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
		var ph: HealthComponent = SquadManager.get_unit_health(player_node)
		if ph != null and not ph.is_dead and ph.current_hp < ph.max_hp:
			ph.heal(ph.max_hp)
			_play_heal_feedback(player_node)


func _heal_all_player_units_pct(ratio: float) -> void:
	if not is_instance_valid(SquadManager) or ratio <= 0.0:
		return
	var allies: Array[Node3D] = SquadManager.get_faction_allies(SquadManager.PLAYER_FACTION_ID)
	for unit_node: Node3D in allies:
		var h: HealthComponent = SquadManager.get_unit_health(unit_node)
		if h != null and not h.is_dead:
			if h.heal(h.max_hp * ratio) > 0.0:
				_play_heal_feedback(unit_node)


func _heal_player_pct(ratio: float) -> void:
	if not is_instance_valid(SquadManager) or ratio <= 0.0:
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	var h: HealthComponent = SquadManager.get_unit_health(player_node)
	if h != null and not h.is_dead:
		if h.heal(h.max_hp * ratio) > 0.0:
			_play_heal_feedback(player_node)


func _play_heal_feedback(unit_node: Node3D) -> void:
	if not is_instance_valid(unit_node):
		return
	var ring: Node = unit_node.get_node_or_null("FactionRing")
	if ring != null and ring.has_method("play_pulse"):
		ring.call("play_pulse")


func _apply_profile_to_live_player(profile: UnitClassProfile, p_level: int, preserve_hp_ratio: bool = false) -> void:
	if not is_instance_valid(SquadManager) or profile == null:
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if not is_instance_valid(player_node):
		return
	var prev_ratio: float = 1.0
	if preserve_hp_ratio:
		var h: HealthComponent = SquadManager.get_unit_health(player_node)
		if h != null:
			prev_ratio = h.get_health_ratio()
	if player_node.has_method("apply_class_profile"):
		player_node.call("apply_class_profile", profile, p_level)
	if preserve_hp_ratio:
		var h2: HealthComponent = SquadManager.get_unit_health(player_node)
		if h2 != null:
			h2.current_hp = clampf(h2.max_hp * prev_ratio, 0.1, h2.max_hp)
			h2.health_changed.emit(h2.current_hp, h2.max_hp)


func _refresh_live_player_stats() -> void:
	if not is_instance_valid(SquadManager):
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if is_instance_valid(player_node) and player_node.has_method("refresh_mutation_stats"):
		player_node.call("refresh_mutation_stats")


func _refresh_live_army_stats() -> void:
	if not is_instance_valid(SquadManager):
		return
	for member: Node3D in SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID):
		if is_instance_valid(member) and member.has_method("refresh_army_mutation_bonuses"):
			member.call("refresh_army_mutation_bonuses")


func _set_player_camera_input(enabled: bool) -> void:
	if not is_instance_valid(SquadManager):
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if is_instance_valid(player_node):
		var cam_pivot: Node = player_node.get_node_or_null("CameraPivotY")
		if cam_pivot != null and cam_pivot.has_method("set_input_enabled"):
			cam_pivot.call("set_input_enabled", enabled)


func _draw_cards_from_pool(pool: Array[UpgradeCardData], count: int) -> Array[UpgradeCardData]:
	var eligible: Array[UpgradeCardData] = []
	for card: UpgradeCardData in pool:
		if card == null:
			continue
		if card.max_stacks > 0:
			var cid: String = card.id if not card.id.is_empty() else card.title
			if int(acquired_card_counts.get(cid, 0)) >= card.max_stacks:
				continue
		eligible.append(card)

	eligible.shuffle()
	var hand: Array[UpgradeCardData] = []
	for i: int in range(mini(maxi(1, count), eligible.size())):
		hand.append(eligible[i])
	return hand


func _ensure_general_cards() -> void:
	var valid: Array[UpgradeCardData] = []
	for c: UpgradeCardData in general_round_cards:
		if c != null:
			valid.append(c)
	if not valid.is_empty():
		general_round_cards = valid
		return

	var default_paths: Array[String] = [
		"res://Resources/Cards/General/general_field_medic.tres",
		"res://Resources/Cards/General/general_damage_training.tres",
		"res://Resources/Cards/General/general_blood_oath.tres",
		"res://Resources/Cards/General/general_steel_banner.tres",
		"res://Resources/Cards/General/general_forced_march.tres",
		"res://Resources/Cards/General/general_war_cry.tres"
	]
	for p: String in default_paths:
		var res: UpgradeCardData = load(p) as UpgradeCardData
		if res != null:
			general_round_cards.append(res)


func _get_room_accent(mod: RoomModifier) -> Color:
	match mod:
		RoomModifier.SWARM:
			return Color(0.22, 0.62, 1.0, 1.0)
		RoomModifier.ELITE:
			return Color(1.0, 0.24, 0.22, 1.0)
		RoomModifier.MUTATION:
			return Color(1.0, 0.84, 0.18, 1.0)
		_:
			return Color(0.75, 0.78, 0.84, 1.0)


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
		_mutation_ui.upgrade_card_chosen.connect(_on_upgrade_card_chosen)
		add_child(_mutation_ui)


func _configure_hud_timer_visuals() -> void:
	if not is_instance_valid(_hud):
		return
	_hud.configure_approach_sprites(
		left_approach_sprite,
		right_approach_sprite,
		left_approach_glow_sprite,
		right_approach_glow_sprite,
		approach_sprite_size,
		approach_top_margin,
		approach_meeting_overlap_px,
		flip_right_sprite_h,
		timer_glow_color
	)


func _refresh_hud() -> void:
	if not is_instance_valid(_hud):
		return
	var required: int = get_recruits_required_for_evolution()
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
	var total_dur: float = get_current_round_duration()
	_hud.update_round_timer(
		clampf(round_elapsed / total_dur, 0.0, 1.0),
		maxf(0.0, total_dur - round_elapsed),
		total_dur,
		recruits_this_level,
		required,
		is_evolution_ready
	)
