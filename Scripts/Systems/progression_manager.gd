extends Node

enum RoomModifier {
	NONE,
	SWARM,
	ELITE,
	MUTATION
}

enum CardPhase {
	NONE,
	BUILD_UPGRADE,
	GENERAL_ROUND
}

signal progression_changed(round_index: int, kills: int, required: int)
signal evolution_glow_started(round_index: int, kills: int, required: int)
signal level_up_triggered(next_round: int)
signal class_selected(profile: UnitClassProfile)
signal card_selected(card: UpgradeCardData, is_build_card: bool)
signal room_modifier_changed(modifier: RoomModifier)

@export_group("El Süreleri ve Parlama (Gelişim) Eğrisi")
## Her el için ayrı süre (saniye). Sağ ve soldaki iki sprite tam bu süre bittiğinde ortada birbirine değer.
@export var round_durations: Array[float] = [30.0, 35.0, 40.0, 45.0]
## Dizi bittikten sonraki eller için kullanılacak varsayılan el süresi (saniye).
@export_range(5.0, 300.0, 1.0, "suffix:sn") var fallback_round_duration: float = 45.0
## Sırayla her parlama (gelişim) aşaması için gereken öldürme/safına katma sayısı.
@export var recruits_required_per_level: Array[int] = [1, 3, 6, 10, 15]
@export var extra_recruits_per_level_after_array: int = 5
## 0 ise eller aynı haritada kesintisiz devam eder. > 0 ise her N elde bir sonraki biyoma geçilir.
@export_range(0, 20) var transition_biome_every_n_rounds: int = 0

@export_group("Üst Yaklaşan Sprite Animasyonu (Sol & Sağ)")
@export var left_approach_sprite: Texture2D = null
@export var right_approach_sprite: Texture2D = null
@export var left_approach_glow_sprite: Texture2D = null
@export var right_approach_glow_sprite: Texture2D = null
@export var approach_sprite_size: Vector2 = Vector2(96.0, 96.0)
@export var approach_top_margin: float = 16.0
@export var approach_meeting_overlap_px: float = 0.0
@export var flip_right_sprite_h: bool = false
@export var timer_glow_color: Color = Color(1.0, 0.88, 0.30, 1.0)

@export_group("Katılma (Recruit) ve Rakip Ölçekleme Tablosu")
@export var starting_recruit_pct: Dictionary = {
	"player": 25.0,
	"rival_bot": 25.0
}
@export var rival_round_table: Array[RivalRoundScaling] = []
## Tablo bittikten sonraki her el için ek çarpan (düşman seviyeleri zaten büyüdüğü için düşük tutulur).
@export_range(0.0, 1.0, 0.01) var overflow_hp_growth_per_round: float = 0.06
@export_range(0.0, 1.0, 0.01) var overflow_damage_growth_per_round: float = 0.04
@export_range(0.0, 0.25, 0.005) var overflow_speed_growth_per_round: float = 0.02
@export_range(1.0, 2.5, 0.05) var max_rival_speed_mult: float = 1.35

@export_group("Düşman Seviye Eğrisi (Oyuncuyla Birlikte Güçlenme)")
## Her el için düşmanların taban sınıf seviyesi (1..5). Dizi bitince son değer kullanılır.
## Oyuncu ~her el 1 seviye atlar (Small 1-5, sonra Medium/Large/King 1-5); düşmanlar yarım hızla takip eder.
@export var enemy_level_by_round: Array[int] = [1, 1, 2, 2, 3, 3, 3, 4, 4, 5]
## Doğan düşmanın tabandan +1 seviye ile gelme olasılığı (çeşitlilik).
@export_range(0.0, 1.0, 0.01) var enemy_bonus_level_chance: float = 0.25
## Rakip bot askerleri / liderleri için taban seviyeye eklenen sabit bonus.
@export_range(0, 4) var rival_follower_level_bonus: int = 0
@export_range(0, 4) var rival_leader_level_bonus: int = 1
## Rakip lider, ordusunun öldürdüğü düşman sayısı bu eşikleri geçtikçe ek seviye atlar (oyuncu gibi).
@export var rival_leader_kills_per_level: Array[int] = [4, 10, 18, 28]

@export_group("Düşman Can ve Hasar Eğrisi")
## Sınıf başına Lv.1 düşman canı (kalp). Small < King < Medium < Large.
@export var enemy_small_base_hp: float = 1.0
@export var enemy_medium_base_hp: float = 1.6
@export var enemy_large_base_hp: float = 2.2
@export var enemy_king_base_hp: float = 1.4
## Her sınıf seviyesi için can artışı (Lv.5 = 1 + 4 x bu değer).
@export_range(0.0, 1.0, 0.01) var enemy_hp_growth_per_level: float = 0.30
## Seviyeden bağımsız her el için ek can artışı (sonsuz ilerlemede baskı).
@export_range(0.0, 0.5, 0.01) var enemy_hp_growth_per_round: float = 0.06
## Tarafsız düşman hasar çarpanı: başlangıç + el başına artış (seviye hasarı ayrıca gelir).
@export_range(0.1, 2.0, 0.01) var neutral_damage_mult_start: float = 0.70
@export_range(0.0, 0.5, 0.01) var neutral_damage_growth_per_round: float = 0.05
## Yapay zeka düşmanlarının saldırı bekleme süresi çarpanı (oyuncu sınıf eğrileri düşmana birebir uygulanınca
## Small Lv.5 gibi çok hızlı vuranlar haksız olmasın).
@export_range(1.0, 3.0, 0.05) var enemy_attack_cooldown_mult: float = 1.3

@export_group("Düşman Dodge Eğrisi (Oyuncuyla Dengeli)")
## Düşmanlar oyuncuyla aynı sınıf dodge eğrisini kullanır (yeni özellik almaz).
## Oyuncunun kartlardan kazandığı dodge'u dengelemek için her el sınıf dodge'una eklenen pay.
@export_range(0.0, 0.05, 0.0025) var enemy_dodge_growth_per_round: float = 0.01
## El başı dodge bonusunun üst sınırı.
@export_range(0.0, 0.5, 0.01) var enemy_max_dodge_bonus: float = 0.12
## Düşmanların toplam (sınıf + el) dodge şansı üst sınırı.
@export_range(0.0, 0.9, 0.01) var enemy_max_total_dodge: float = 0.55
## Safına katılan askerin canı = düşman taban canı (el artışı hariç) x bu çarpan.
@export_range(0.5, 3.0, 0.05) var army_unit_hp_mult: float = 1.5

@export_group("Kart Sıraları (Cards.png)")
## Genel ve özel kartların tamamı. Boşsa eski üretici (tarif / sabit havuz) kullanılır.
@export var card_catalog: CardCatalog = preload("res://Resources/Cards/card_catalog.tres")
## Genel sıra 1..5 için çıkma ağırlığı (%). Önce sıra seçilir, sonra o sıradan rastgele kartlar gelir.
@export var general_tier_weights: Array[float] = [30.0, 25.0, 20.0, 15.0, 10.0]
## Özel ekranda (süre doldu + hedef tamamlandı) gösterilecek genel kart sayısı; yanına 1 özel kart eklenir.
@export_range(0, 5) var special_screen_general_count: int = 2

@export_group("General Kart Üretici (Her Süre Bitiminde 3 Kart)")
@export var use_recipe_card_generator: bool = true
@export var card_recipes: Array[CardRecipeRule] = []
@export var general_stat_pool: Array[CardStatRollEntry] = []

@export_group("El Sonu Sabit Kart Havuzu (Opsiyonel)")
@export var general_round_cards: Array[UpgradeCardData] = []
@export_range(1, 6) var cards_offered_per_pick: int = 3

@export_group("Harita ve Sınıf Kaynakları")
@export var map_scenes: Array[PackedScene] = []
@export var class_registry: UnitClassRegistry = preload("res://Resources/Classes/unit_class_registry.tres")

@export_group("Yenilenme (Regen)")
## Her regen seviyesinin saniyede yenilediği can (kalp). HUD'daki yeşil sarmaşık seviye sayısını gösterir.
@export_range(0.0, 1.0, 0.005, "suffix:kalp/sn") var regen_per_level: float = 0.04
@export_range(1, 20) var max_regen_level: int = 10

var current_level: int = 1
var evolution_stage: int = 0
var recruits_this_level: int = 0
var round_elapsed: float = 0.0
var is_evolution_ready: bool = false

## Artık Normal sınıf yok: her koşu Small Lv.1 ile başlar.
var selected_class_type: UnitClassProfile.UnitClassType = UnitClassProfile.UnitClassType.SMALL
var selected_class_profile: UnitClassProfile = null
var selected_class_level: int = 1

var active_room_modifier: RoomModifier = RoomModifier.NONE
var pending_room_modifier: RoomModifier = RoomModifier.NONE

# Biriken kart / build / general bonusları
var player_hp_mult: float = 1.0
var player_bonus_max_hp: float = 0.0
var player_damage_mult: float = 1.0
var player_speed_mult: float = 1.0
var player_attack_speed_mult: float = 1.0
var player_cooldown_mult: float = 1.0
var player_range_mult: float = 1.0
var player_dodge_bonus: float = 0.0
var player_block_bonus: float = 0.0
var player_instant_death_bonus: float = 0.0
var player_one_shot_risk: float = 0.0
var player_knockback_res_bonus: float = 0.0
var player_crit_chance: float = 0.0
var player_recruit_chance_bonus: float = 0.0
var player_regen_level: int = 0

## General: Slowdown Everything -> haritadaki tüm düşmanları yavaşlatır (0.0 .. 0.70)
var enemy_slowdown_pct: float = 0.0

var army_hp_mult: float = 1.0
var army_damage_mult: float = 1.0
var army_speed_mult: float = 1.0

var acquired_mutations: Array[String] = []
var acquired_card_counts: Dictionary = {}

## Rakip fraksiyon id -> o fraksiyonun bu haritada yaptığı öldürme sayısı (lider seviyesi için).
var rival_kill_counts: Dictionary = {}

var _hud: ProgressionHUD = null
var _class_ui: ClassSelectionUI = null
var _mutation_ui: MutationSelectionUI = null
var _recruit_popup: RecruitBudgetPopupUI = null
var _player_stats_hud: PlayerStatsHUD = null
var _kill_feed: KillFeedUI = null
var _squad_roster: SquadRosterUI = null
var _is_level_transition_pending: bool = false
var _pending_card_phase: CardPhase = CardPhase.NONE
## Açık olan build/özel ekranı kart kataloğundan (2 genel + 1 özel) mı üretildi?
var _special_screen_from_catalog: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	cards_offered_per_pick = 3
	_ensure_registry()
	_ensure_balance_tables()
	_ensure_general_cards()
	if selected_class_profile == null:
		selected_class_type = UnitClassProfile.UnitClassType.SMALL
		selected_class_profile = class_registry.get_profile(UnitClassProfile.UnitClassType.SMALL)
		selected_class_level = 1

	_apply_meta_bonuses()
	_ensure_ui_nodes()
	_configure_hud_timer_visuals()
	_connect_signals()
	_refresh_hud()


func _exit_tree() -> void:
	if is_instance_valid(SquadManager):
		if SquadManager.enemy_killed.is_connected(_on_enemy_killed):
			SquadManager.enemy_killed.disconnect(_on_enemy_killed)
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
	return clampi(selected_class_level, 1, UnitClassProfile.MAX_CLASS_LEVEL)


## Debug veya sınıf yükseltme akışı için oyuncunun sınıfını ve seviyesini (1..5) anında uygular.
func set_player_class_and_level(class_type: UnitClassProfile.UnitClassType, class_level: int = 1) -> void:
	_ensure_registry()
	var profile: UnitClassProfile = class_registry.get_profile(class_type)
	selected_class_type = class_type
	selected_class_profile = profile
	selected_class_level = clampi(class_level, 1, profile.get_max_level())
	_apply_profile_to_live_player(profile, selected_class_level, false)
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
	stats.flat_max_hp_bonus = player_bonus_max_hp
	stats.damage_multiplier = maxf(0.15, player_damage_mult)
	stats.move_speed_multiplier = maxf(0.25, player_speed_mult)
	stats.attack_speed_multiplier = maxf(0.20, player_attack_speed_mult)
	stats.attack_cooldown_multiplier = clampf(player_cooldown_mult, 0.25, 3.0)
	stats.range_multiplier = maxf(0.30, player_range_mult)


func apply_player_combat_bonuses(combat: MeleeCombatComponent, profile: UnitClassProfile, class_level: int = 1) -> void:
	if not is_instance_valid(combat):
		return
	var base_dodge: float = profile.get_effective_dodge_chance(class_level) if profile != null else 0.0
	combat.dodge_chance = clampf(base_dodge + player_dodge_bonus, 0.0, 0.90)

	if profile != null and profile.can_block():
		var base_block: float = profile.get_effective_auto_block_chance(class_level)
		combat.auto_block_chance = clampf(base_block + player_block_bonus, 0.0, 0.95)
	else:
		combat.auto_block_chance = 0.0

	var base_instadeath: float = profile.get_effective_instant_death_chance(class_level) if profile != null else 0.0
	combat.instant_death_chance = clampf(base_instadeath + player_instant_death_bonus, 0.0, 1.0)

	var base_kb_res: float = profile.knockback_resistance if profile != null else 0.0
	combat.knockback_resistance = clampf(base_kb_res + player_knockback_res_bonus, 0.0, 0.95)
	combat.one_shot_vulnerability_chance = clampf(player_one_shot_risk, 0.0, 0.95)
	combat.crit_chance = clampf(player_crit_chance, 0.0, 0.95)

	var owner_health: HealthComponent = combat.get_node_or_null("../HealthComponent") as HealthComponent
	if owner_health != null:
		owner_health.regen_per_second = get_player_regen_per_second()


func get_player_regen_per_second() -> float:
	return float(player_regen_level) * regen_per_level


func get_army_hp_multiplier() -> float:
	return maxf(0.15, army_hp_mult)


func get_army_damage_multiplier() -> float:
	return maxf(0.15, army_damage_mult)


func get_army_speed_multiplier() -> float:
	return maxf(0.25, army_speed_mult)


func get_enemy_speed_multiplier() -> float:
	return clampf(1.0 - enemy_slowdown_pct, 0.25, 1.0)


func get_enemy_attack_cooldown_multiplier() -> float:
	return clampf(1.0 + enemy_slowdown_pct, 1.0, 2.25) * maxf(1.0, enemy_attack_cooldown_mult)


## Düşman (tarafsız + rakip) dodge şansı = sınıf seviyesi dodge'u + el ilerledikçe gelen küçük bonus.
func get_enemy_dodge_chance(base_class_dodge: float) -> float:
	var r: int = maxi(1, current_level)
	var bonus: float = minf(enemy_max_dodge_bonus, float(r - 1) * enemy_dodge_growth_per_round)
	return clampf(base_class_dodge + bonus, 0.0, enemy_max_total_dodge)


## Bu elde düşmanların taban sınıf seviyesi.
func get_enemy_base_level_for_round(round_index: int = -1) -> int:
	var r: int = maxi(1, current_level if round_index < 1 else round_index)
	if enemy_level_by_round.is_empty():
		return clampi(1 + (r - 1) / 2, 1, UnitClassProfile.MAX_CLASS_LEVEL)
	var idx: int = clampi(r - 1, 0, enemy_level_by_round.size() - 1)
	return clampi(enemy_level_by_round[idx], 1, UnitClassProfile.MAX_CLASS_LEVEL)


## Rakip liderin kendi ordusunun öldürmelerinden kazandığı ek seviye.
func get_rival_kill_level_bonus(faction_id: int) -> int:
	var kills: int = int(rival_kill_counts.get(faction_id, 0))
	var bonus: int = 0
	for threshold: int in rival_leader_kills_per_level:
		if kills >= threshold:
			bonus += 1
	return bonus


## Var olan bir düşmanın ulaşması gereken minimum seviye (el atlayınca / lider olunca yükselir).
func get_enemy_target_level(faction_id: int, is_leader: bool) -> int:
	var lvl: int = get_enemy_base_level_for_round()
	if faction_id > SquadManager.PLAYER_FACTION_ID:
		if is_leader:
			lvl += rival_leader_level_bonus + get_rival_kill_level_bonus(faction_id)
		else:
			lvl += rival_follower_level_bonus
	return clampi(lvl, 1, UnitClassProfile.MAX_CLASS_LEVEL)


## Yeni doğan düşmanın seviyesi: hedef seviye + rastgele +1 şansı.
func get_enemy_spawn_level(faction_id: int, is_leader: bool) -> int:
	var lvl: int = get_enemy_target_level(faction_id, is_leader)
	if randf() < enemy_bonus_level_chance:
		lvl += 1
	return clampi(lvl, 1, UnitClassProfile.MAX_CLASS_LEVEL)


func reset_rival_kill_levels() -> void:
	rival_kill_counts.clear()


func _get_enemy_class_base_hp(class_type: UnitClassProfile.UnitClassType) -> float:
	match class_type:
		UnitClassProfile.UnitClassType.MEDIUM:
			return enemy_medium_base_hp
		UnitClassProfile.UnitClassType.LARGE:
			return enemy_large_base_hp
		UnitClassProfile.UnitClassType.KING:
			return enemy_king_base_hp
		_:
			return enemy_small_base_hp


## Düşman canı = sınıf taban canı x seviye artışı x el artışı (0.5 kalbe yuvarlanır).
## Rakip çarpanları (rival_round_table) bunun üzerine Unit tarafında uygulanır.
## Örnek: El 1 Small Lv1 = 1 kalp, Medium = 1.5, Large = 2; El 10 Large Lv5 = ~7.5 kalp.
func get_scaled_enemy_max_hp(class_type: UnitClassProfile.UnitClassType, _is_leader: bool, class_level: int = 1) -> float:
	var r: int = maxi(1, current_level)
	var lvl: int = clampi(class_level, 1, UnitClassProfile.MAX_CLASS_LEVEL)
	var hp: float = _get_enemy_class_base_hp(class_type)
	hp *= 1.0 + float(lvl - 1) * enemy_hp_growth_per_level
	hp *= 1.0 + float(r - 1) * enemy_hp_growth_per_round
	return maxf(1.0, round(hp * 2.0) / 2.0)


## Safına katılmış ordu askerinin taban canı (el artışı yok, seviye artışı var).
func get_army_unit_base_hp(class_type: UnitClassProfile.UnitClassType, class_level: int = 1) -> float:
	var lvl: int = clampi(class_level, 1, UnitClassProfile.MAX_CLASS_LEVEL)
	var hp: float = _get_enemy_class_base_hp(class_type) * (1.0 + float(lvl - 1) * enemy_hp_growth_per_level)
	return maxf(1.0, round(hp * army_unit_hp_mult * 2.0) / 2.0)


## Düşman hasar çarpanı. Sınıf seviyesinin hasarı ayrıca stats.damage'dan gelir;
## bu çarpan el ilerledikçe yumuşak bir ek baskı sağlar.
func get_scaled_enemy_damage_multiplier(is_rival: bool, is_leader: bool) -> float:
	var r: int = maxi(1, current_level)
	if is_rival:
		return get_rival_damage_multiplier(is_leader)
	return neutral_damage_mult_start + float(r - 1) * neutral_damage_growth_per_round


func get_recruit_chance_for_faction(faction_id: int) -> float:
	if faction_id == SquadManager.PLAYER_FACTION_ID:
		var base_pct: float = float(starting_recruit_pct.get("player", 25.0))
		var class_bonus: float = 0.0
		var profile: UnitClassProfile = get_active_player_class_profile()
		if profile != null:
			class_bonus = profile.get_effective_recruit_chance_bonus(selected_class_level)
		return clampf((base_pct / 100.0) + class_bonus + player_recruit_chance_bonus, 0.0, 1.0)
	if faction_id > SquadManager.PLAYER_FACTION_ID:
		var entry: RivalRoundScaling = _get_rival_round_entry(current_level)
		if entry != null:
			return clampf(entry.rival_recruit_pct / 100.0, 0.0, 1.0)
		var rival_base_pct: float = float(starting_recruit_pct.get("rival_bot", 25.0))
		return clampf(rival_base_pct / 100.0, 0.0, 1.0)
	return 0.0


func get_rival_hp_multiplier(is_leader: bool) -> float:
	var entry: RivalRoundScaling = _get_rival_round_entry(current_level)
	var base_mult: float = 1.15 if is_leader else 1.00
	if entry != null:
		base_mult = entry.leader_hp_mult if is_leader else entry.follower_hp_mult
	var overflow: int = _get_rival_table_overflow(current_level)
	return maxf(0.2, base_mult * (1.0 + float(overflow) * overflow_hp_growth_per_round))


func get_rival_damage_multiplier(is_leader: bool) -> float:
	var entry: RivalRoundScaling = _get_rival_round_entry(current_level)
	var base_mult: float = 1.05 if is_leader else 1.00
	if entry != null:
		base_mult = entry.leader_damage_mult if is_leader else entry.follower_damage_mult
	var overflow: int = _get_rival_table_overflow(current_level)
	return maxf(0.2, base_mult * (1.0 + float(overflow) * overflow_damage_growth_per_round))


func get_rival_speed_multiplier(is_leader: bool) -> float:
	var entry: RivalRoundScaling = _get_rival_round_entry(current_level)
	var base_mult: float = 1.02 if is_leader else 1.00
	if entry != null:
		base_mult = entry.leader_speed_mult if is_leader else entry.follower_speed_mult
	var overflow: int = _get_rival_table_overflow(current_level)
	var scaled: float = base_mult * (1.0 + float(overflow) * overflow_speed_growth_per_round)
	return clampf(scaled, 0.3, maxf(1.0, max_rival_speed_mult))


func get_rival_block_bonus(is_leader: bool) -> float:
	if not is_leader:
		return 0.0
	var entry: RivalRoundScaling = _get_rival_round_entry(current_level)
	if entry != null:
		return clampf(entry.leader_block_bonus, 0.0, 0.8)
	return 0.08


func _get_rival_round_entry(round_index: int) -> RivalRoundScaling:
	if rival_round_table.is_empty():
		return null
	var idx: int = clampi(round_index - 1, 0, rival_round_table.size() - 1)
	return rival_round_table[idx]


func _get_rival_table_overflow(round_index: int) -> int:
	if rival_round_table.is_empty():
		return maxi(0, round_index - 1)
	return maxi(0, round_index - rival_round_table.size())


func reset_progression() -> void:
	_ensure_registry()
	current_level = 1
	evolution_stage = 0
	recruits_this_level = 0
	round_elapsed = 0.0
	is_evolution_ready = false

	selected_class_type = UnitClassProfile.UnitClassType.SMALL
	selected_class_profile = class_registry.get_profile(UnitClassProfile.UnitClassType.SMALL)
	selected_class_level = 1
	active_room_modifier = RoomModifier.NONE
	pending_room_modifier = RoomModifier.NONE

	player_hp_mult = 1.0
	player_bonus_max_hp = 0.0
	player_damage_mult = 1.0
	player_speed_mult = 1.0
	player_attack_speed_mult = 1.0
	player_cooldown_mult = 1.0
	player_range_mult = 1.0
	player_dodge_bonus = 0.0
	player_block_bonus = 0.0
	player_instant_death_bonus = 0.0
	player_one_shot_risk = 0.0
	player_knockback_res_bonus = 0.0
	player_crit_chance = 0.0
	player_regen_level = 0
	player_recruit_chance_bonus = 0.0
	enemy_slowdown_pct = 0.0

	army_hp_mult = 1.0
	army_damage_mult = 1.0
	army_speed_mult = 1.0

	acquired_mutations.clear()
	acquired_card_counts.clear()
	_special_screen_from_catalog = false
	rival_kill_counts.clear()
	_apply_meta_bonuses()
	_is_level_transition_pending = false
	_pending_card_phase = CardPhase.NONE

	_set_player_evolution_glow(false)
	if is_instance_valid(_class_ui):
		_class_ui.hide_selection()
	if is_instance_valid(_mutation_ui):
		_mutation_ui.hide_selection()
	_refresh_hud()


## Açılmış başarımların kalıcı ödüllerini taban değerlerin üzerine ekler (koşu başında).
func _apply_meta_bonuses() -> void:
	if not is_instance_valid(StatsManager):
		return
	var totals: Dictionary = StatsManager.get_reward_totals()
	for reward: Variant in totals.keys():
		_add_meta_reward(int(reward), float(totals[reward]))


## Koşu sırasında yeni açılan başarım ödülünü anında uygular.
func apply_meta_reward(reward: int, value: float) -> void:
	_add_meta_reward(reward, value)
	_refresh_live_player_stats(reward == AchievementCatalog.RewardType.MAX_HP_FLAT)
	if reward == AchievementCatalog.RewardType.ARMY_HP_PCT or reward == AchievementCatalog.RewardType.ARMY_DAMAGE_PCT:
		_refresh_live_army_stats()
	_refresh_hud()


func _add_meta_reward(reward: int, value: float) -> void:
	var pct: float = value / 100.0
	match reward:
		AchievementCatalog.RewardType.DAMAGE_PCT:
			player_damage_mult += pct
		AchievementCatalog.RewardType.MAX_HP_FLAT:
			player_bonus_max_hp += value
		AchievementCatalog.RewardType.SPEED_PCT:
			player_speed_mult += pct
		AchievementCatalog.RewardType.ATTACK_SPEED_PCT:
			player_attack_speed_mult += pct
		AchievementCatalog.RewardType.CRIT_PCT:
			player_crit_chance = clampf(player_crit_chance + pct, 0.0, 0.95)
		AchievementCatalog.RewardType.DODGE_PCT:
			player_dodge_bonus += pct
		AchievementCatalog.RewardType.BLOCK_PCT:
			player_block_bonus += pct
		AchievementCatalog.RewardType.REGEN_LEVEL:
			player_regen_level = clampi(player_regen_level + int(round(value)), 0, max_regen_level)
		AchievementCatalog.RewardType.RECRUIT_PCT:
			player_recruit_chance_bonus = clampf(player_recruit_chance_bonus + pct, -0.5, 1.0)
		AchievementCatalog.RewardType.KNOCKBACK_RES_PCT:
			player_knockback_res_bonus += pct
		AchievementCatalog.RewardType.RANGE_PCT:
			player_range_mult += pct
		AchievementCatalog.RewardType.ARMY_HP_PCT:
			army_hp_mult += pct
		AchievementCatalog.RewardType.ARMY_DAMAGE_PCT:
			army_damage_mult += pct


## Ana menüdeyken oyun içi HUD katmanlarını gizler/gösterir.
func set_gameplay_ui_visible(should_show: bool) -> void:
	_ensure_ui_nodes()
	var layers: Array[CanvasLayer] = [_hud, _player_stats_hud, _kill_feed, _squad_roster]
	for layer_node: CanvasLayer in layers:
		if is_instance_valid(layer_node):
			layer_node.visible = should_show
	if not should_show:
		if is_instance_valid(_class_ui):
			_class_ui.hide_selection()
		if is_instance_valid(_mutation_ui):
			_mutation_ui.hide_selection()


func _connect_signals() -> void:
	if not is_instance_valid(SquadManager):
		return
	if not SquadManager.enemy_killed.is_connected(_on_enemy_killed):
		SquadManager.enemy_killed.connect(_on_enemy_killed)
	if not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
		SquadManager.match_state_changed.connect(_on_match_state_changed)


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if is_instance_valid(_hud):
		_hud.set_hud_visible(new_state != SquadManager.MatchState.GAME_OVER)
	if new_state == SquadManager.MatchState.PLAYING and active_room_modifier != RoomModifier.NONE:
		var room_label: String = get_room_modifier_display_name(active_room_modifier)
		if not room_label.is_empty() and is_instance_valid(_hud):
			_hud.show_banner("Aktif Oda: %s" % room_label, _get_room_accent(active_room_modifier), 2.4)


func _on_enemy_killed(_victim: Node3D, old_faction_id: int, killer_faction_id: int, _was_recruited: bool) -> void:
	if _is_level_transition_pending:
		return
	if not is_instance_valid(SquadManager) or not SquadManager.is_gameplay_active():
		return
	if killer_faction_id > SquadManager.PLAYER_FACTION_ID and old_faction_id != killer_faction_id:
		_register_rival_kill(killer_faction_id)
		return
	if killer_faction_id != SquadManager.PLAYER_FACTION_ID:
		return
	if old_faction_id == SquadManager.PLAYER_FACTION_ID:
		return

	recruits_this_level += 1
	var required: int = get_recruits_required_for_evolution()
	progression_changed.emit(current_level, recruits_this_level, required)

	# Hedef dolduğunda hem üstteki süre sprite'ları hem oyuncu parlamaya başlar.
	if not is_evolution_ready and recruits_this_level >= required:
		is_evolution_ready = true
		_set_player_evolution_glow(true)
		evolution_glow_started.emit(current_level, recruits_this_level, required)

	_refresh_hud()


## Rakip ordunun öldürmelerini sayar; eşik geçilince lider anında seviye atlar.
func _register_rival_kill(rival_faction_id: int) -> void:
	var prev_bonus: int = get_rival_kill_level_bonus(rival_faction_id)
	rival_kill_counts[rival_faction_id] = int(rival_kill_counts.get(rival_faction_id, 0)) + 1
	if get_rival_kill_level_bonus(rival_faction_id) <= prev_bonus:
		return
	var leader: Node3D = SquadManager.get_faction_leader(rival_faction_id)
	if is_instance_valid(leader) and leader.has_method("apply_level_up"):
		leader.call("apply_level_up", get_enemy_target_level(rival_faction_id, true), true)


func _on_round_timer_finished() -> void:
	if _is_level_transition_pending:
		return
	_is_level_transition_pending = true

	if is_instance_valid(AudioManager):
		AudioManager.play_round_end()
	HitFeedbackController.reset_all()
	Engine.time_scale = 1.0
	_set_player_evolution_glow(false)

	if is_instance_valid(SquadManager):
		SquadManager.set_match_state(SquadManager.MatchState.LEVEL_UP)
		_set_player_camera_input(false)

	_ensure_registry()
	_ensure_balance_tables()
	_ensure_general_cards()
	_ensure_ui_nodes()

	if is_instance_valid(_hud):
		_hud.play_meeting_flash()

	level_up_triggered.emit(current_level + 1)

	# 1) Süre dolmadan talep karşılandıysa ve oyuncu parladıysa:
	#    - Small Lv.5'e ulaştıysa -> Medium / Large / King (3 kart) sınıf seçimi!
	#    - Değilse -> Aktif karaktere özgü 3 Build kartı!
	if is_evolution_ready:
		if selected_class_type == UnitClassProfile.UnitClassType.SMALL and selected_class_level >= UnitClassProfile.MAX_CLASS_LEVEL:
			_show_class_selection()
			return
		else:
			_show_build_cards()
			return

	# 2) Parlamadıysa bile her el bitiminde Build'den ayrı 3 General kartı gelir.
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

	# Small Lv.5 sonrası tam 3 kart: Medium, Large ve King.
	var choices: Array[UnitClassProfile] = class_registry.get_evolved_profiles()
	_class_ui.show_selection(current_level, choices, preview_sheet, body_count)


func _on_class_chosen(profile: UnitClassProfile) -> void:
	if profile == null:
		_ensure_registry()
		profile = class_registry.get_profile(UnitClassProfile.UnitClassType.MEDIUM)

	# Seçilen tür adamla artık oyun sonuna kadar gidilir (ölünürse Small Lv.1'den baştan başlar).
	selected_class_profile = profile
	selected_class_type = profile.class_type
	selected_class_level = 1
	evolution_stage += 1

	_apply_profile_to_live_player(profile, selected_class_level, true)
	class_selected.emit(profile)
	_refresh_hud()

	# Build/Sınıf aşaması bittikten sonra ayrı olarak 3 General kartı sunulur.
	_show_general_round_cards()


func _show_build_cards() -> void:
	_pending_card_phase = CardPhase.BUILD_UPGRADE
	var profile: UnitClassProfile = get_active_player_class_profile()
	var offer_count: int = maxi(1, cards_offered_per_pick)
	var hand: Array[UpgradeCardData] = []

	# Kart sıraları: 2 genel (zarla gelen sıradan) + 1 özel (sınıfa özgü, ortada) -> biri seçilir.
	_special_screen_from_catalog = _has_card_catalog()
	if _special_screen_from_catalog:
		hand = _build_special_screen_hand(offer_count)
		if hand.is_empty():
			_finalize_round_advance()
			return
		var sp_cls: String = profile.display_name.to_upper() if profile != null else "ÖZEL"
		var sp_lv: int = mini(profile.get_max_level() if profile != null else 5, selected_class_level + 1)
		_mutation_ui.show_upgrade_cards("ÖZEL  •  %s LV.%d" % [sp_cls, sp_lv], "", hand)
		return

	if profile != null and not profile.class_stat_pool.is_empty():
		var recipes: Array[CardRecipeRule] = profile.class_card_recipes if not profile.class_card_recipes.is_empty() else card_recipes
		hand = _generate_cards_from_recipes(recipes, profile.class_stat_pool, offer_count, "build_" + profile.display_name.to_lower())
	else:
		hand = _generate_character_build_cards(profile, offer_count)

	if hand.is_empty():
		_show_general_round_cards()
		return

	var cls_name: String = profile.display_name.to_upper() if profile != null else "BUILD"
	var next_cls_lv: int = mini(profile.get_max_level() if profile != null else 5, selected_class_level + 1)
	var title: String = "BUILD  •  %s LV.%d" % [cls_name, next_cls_lv]
	_mutation_ui.show_upgrade_cards(title, "", hand)


func _show_general_round_cards() -> void:
	_pending_card_phase = CardPhase.GENERAL_ROUND
	_ensure_balance_tables()
	_ensure_general_cards()

	var offer_count: int = maxi(1, cards_offered_per_pick)
	var hand: Array[UpgradeCardData] = []
	if _has_card_catalog():
		hand = _draw_tiered_general_cards(offer_count, _roll_general_tier())
	elif use_recipe_card_generator and not card_recipes.is_empty() and not general_stat_pool.is_empty():
		hand = _generate_cards_from_recipes(card_recipes, general_stat_pool, offer_count, "gen")
	if hand.is_empty():
		hand = _draw_cards_from_pool(general_round_cards, offer_count)

	if hand.is_empty():
		_finalize_round_advance()
		return

	var title: String = "GENEL  •  EL %d" % current_level
	_mutation_ui.show_upgrade_cards(title, "", hand)


func _on_upgrade_card_chosen(card: UpgradeCardData) -> void:
	var was_build_phase: bool = (_pending_card_phase == CardPhase.BUILD_UPGRADE)
	_apply_upgrade_card(card)
	card_selected.emit(card, was_build_phase)

	if was_build_phase:
		evolution_stage += 1
		if selected_class_profile != null and selected_class_level < selected_class_profile.get_max_level():
			selected_class_level = mini(selected_class_profile.get_max_level(), selected_class_level + 1)
			_apply_profile_to_live_player(selected_class_profile, selected_class_level, true)
		_refresh_hud()
		if _special_screen_from_catalog:
			# Özel ekranda tek seçim yapılır (2 genel + 1 özel); ardından ayrı genel ekran gelmez.
			_special_screen_from_catalog = false
			_finalize_round_advance()
			return
		# Build kartı seçildikten sonra her el sonu olduğu gibi ayrı 3 General kartı gelir.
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
	_set_player_evolution_glow(false)

	_refresh_hud()
	_refresh_live_enemy_stats()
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
	var player_max_hp_increased: bool = false
	var army_dirty: bool = false
	var enemies_dirty: bool = false

	for entry: CardEffectEntry in card.effects:
		if entry == null:
			continue
		# Sürpriz kartlarda (random_max_value) değer burada bir kez çekilir.
		var value: float = entry.roll_value()
		var pct: float = value / 100.0
		var abs_pct: float = absf(value) / 100.0
		match entry.effect_type:
			CardEffectEntry.EffectType.PLAYER_MAX_HP_PCT:
				player_hp_mult = maxf(0.25, player_hp_mult * (1.0 + pct))
				player_dirty = true
				if pct > 0.0:
					player_max_hp_increased = true
			CardEffectEntry.EffectType.PLAYER_MAX_HP_FLAT:
				player_bonus_max_hp += value
				player_dirty = true
				if value > 0.0:
					player_max_hp_increased = true
			CardEffectEntry.EffectType.PLAYER_HEAL_FLAT:
				_heal_player_flat(absf(value))
			CardEffectEntry.EffectType.PLAYER_REGEN_LEVEL:
				player_regen_level = clampi(player_regen_level + int(round(value)), 0, max_regen_level)
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_DAMAGE_PCT:
				player_damage_mult = maxf(0.15, player_damage_mult * (1.0 + pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_MOVE_SPEED_PCT:
				player_speed_mult = maxf(0.25, player_speed_mult * (1.0 + pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_SLOWDOWN_WALK_PCT:
				player_speed_mult = maxf(0.25, player_speed_mult * (1.0 - abs_pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_ATTACK_SPEED_PCT:
				player_attack_speed_mult = maxf(0.20, player_attack_speed_mult * (1.0 + pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_COOLDOWN_UP_PCT:
				player_cooldown_mult = clampf(player_cooldown_mult * (1.0 + abs_pct), 0.25, 3.0)
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_COOLDOWN_DOWN_PCT:
				player_cooldown_mult = clampf(player_cooldown_mult * (1.0 - abs_pct), 0.25, 3.0)
				player_dirty = true
			CardEffectEntry.EffectType.SLOWDOWN_EVERYTHING_PCT:
				enemy_slowdown_pct = clampf(enemy_slowdown_pct + abs_pct, 0.0, 0.70)
				enemies_dirty = true
			CardEffectEntry.EffectType.PLAYER_RANGE_PCT:
				player_range_mult = maxf(0.30, player_range_mult * (1.0 + pct))
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_DODGE_CHANCE_PCT:
				player_dodge_bonus = clampf(player_dodge_bonus + pct, -0.50, 0.85)
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_BLOCK_CHANCE_PCT:
				player_block_bonus = clampf(player_block_bonus + pct, -0.50, 0.90)
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_INSTANT_DEATH_CHANCE_PCT:
				player_instant_death_bonus = clampf(player_instant_death_bonus + abs_pct, 0.0, 1.0)
				player_dirty = true
			CardEffectEntry.EffectType.PLAYER_KING_RECRUIT_PCT:
				player_recruit_chance_bonus = clampf(player_recruit_chance_bonus + abs_pct, 0.0, 1.0)
			CardEffectEntry.EffectType.PLAYER_ONE_SHOT_RISK_PCT:
				player_one_shot_risk = clampf(player_one_shot_risk + abs_pct, 0.0, 0.95)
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
				_heal_wounded_allies(maxi(1, int(round(absf(value)))))
			CardEffectEntry.EffectType.HEAL_ALL_UNITS_PCT:
				_heal_all_player_units_pct(clampf(value / 100.0, 0.0, 1.0))
			CardEffectEntry.EffectType.HEAL_PLAYER_PCT:
				_heal_player_pct(clampf(value / 100.0, 0.0, 1.0))
			CardEffectEntry.EffectType.PLAYER_RECRUIT_CHANCE_PCT:
				player_recruit_chance_bonus = clampf(player_recruit_chance_bonus + pct, -0.50, 1.0)
			CardEffectEntry.EffectType.SPAWN_ALLY_UNITS:
				_spawn_player_allies(maxi(1, int(round(absf(value)))), false)
			CardEffectEntry.EffectType.SPAWN_RANDOM_CLASS_ALLIES:
				_spawn_player_allies(maxi(1, int(round(absf(value)))), true)

	if player_dirty:
		_refresh_live_player_stats(player_max_hp_increased)
	if army_dirty:
		_refresh_live_army_stats()
	if enemies_dirty:
		_refresh_live_enemy_stats()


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
		if not SquadManager.is_non_combatant_pivot(player_node):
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
	if SquadManager.is_non_combatant_pivot(player_node):
		_heal_all_player_units_pct(ratio)
		return
	var h: HealthComponent = SquadManager.get_unit_health(player_node)
	if h != null and not h.is_dead:
		if h.heal(h.max_hp * ratio) > 0.0:
			_play_heal_feedback(player_node)


func _heal_player_flat(hearts: float) -> void:
	if not is_instance_valid(SquadManager) or hearts <= 0.0:
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if SquadManager.is_non_combatant_pivot(player_node):
		var members: Array[Node3D] = SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID)
		var best_member: Node3D = null
		var best_h: HealthComponent = null
		var lowest_ratio: float = 2.0
		for member: Node3D in members:
			var mh: HealthComponent = SquadManager.get_unit_health(member)
			if mh != null and not mh.is_dead and mh.current_hp < mh.max_hp:
				var r: float = mh.get_health_ratio()
				if r < lowest_ratio:
					lowest_ratio = r
					best_member = member
					best_h = mh
		if best_h != null and best_h.heal(hearts) > 0.0:
			_play_heal_feedback(best_member)
		return
	var h: HealthComponent = SquadManager.get_unit_health(player_node)
	if h != null and not h.is_dead and h.current_hp < h.max_hp:
		# Max can kesinlikle geçilemez (HealthComponent.heal minf(max_hp, ...) uygular).
		if h.heal(hearts) > 0.0:
			_play_heal_feedback(player_node)


func _play_heal_feedback(unit_node: Node3D) -> void:
	if not is_instance_valid(unit_node):
		return
	var ring: Node = unit_node.get_node_or_null("FactionRing")
	if ring != null and ring.has_method("play_pulse"):
		ring.call("play_pulse")


func _set_player_evolution_glow(active: bool) -> void:
	if not is_instance_valid(SquadManager):
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if is_instance_valid(player_node) and player_node.has_method("set_evolution_glow"):
		player_node.call("set_evolution_glow", active, timer_glow_color)


func _apply_profile_to_live_player(profile: UnitClassProfile, p_level: int, preserve_current_hp: bool = false) -> void:
	if not is_instance_valid(SquadManager) or profile == null:
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if not is_instance_valid(player_node):
		return
	var prev_hp: float = -1.0
	var prev_max: float = -1.0
	if preserve_current_hp:
		var h: HealthComponent = SquadManager.get_unit_health(player_node)
		if h != null:
			prev_hp = h.current_hp
			prev_max = h.max_hp
	if player_node.has_method("apply_class_profile"):
		player_node.call("apply_class_profile", profile, p_level)
	if preserve_current_hp and prev_hp > 0.0:
		var h2: HealthComponent = SquadManager.get_unit_health(player_node)
		if h2 != null:
			# Max can arttıysa artan kısım kadar eklenir; azaldıysa yeni max canla sınırlanır.
			var gained_max: float = maxf(0.0, h2.max_hp - prev_max)
			h2.current_hp = clampf(prev_hp + gained_max, 0.1, h2.max_hp)
			h2.health_changed.emit(h2.current_hp, h2.max_hp)


func _refresh_live_player_stats(fill_gained_max_hp: bool = false) -> void:
	if not is_instance_valid(SquadManager):
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if is_instance_valid(player_node) and player_node.has_method("refresh_mutation_stats"):
		player_node.call("refresh_mutation_stats", fill_gained_max_hp)


func _refresh_live_army_stats() -> void:
	if not is_instance_valid(SquadManager):
		return
	for member: Node3D in SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID):
		if is_instance_valid(member) and member.has_method("refresh_army_mutation_bonuses"):
			member.call("refresh_army_mutation_bonuses")


func _refresh_live_rival_stats() -> void:
	if not is_instance_valid(SquadManager):
		return
	for rival_fid: int in SquadManager.get_active_rival_factions():
		var leader: Node3D = SquadManager.get_faction_leader(rival_fid)
		if is_instance_valid(leader) and leader.has_method("refresh_army_mutation_bonuses"):
			leader.call("refresh_army_mutation_bonuses")
		for member: Node3D in SquadManager.get_faction_members(rival_fid):
			if is_instance_valid(member) and member.has_method("refresh_army_mutation_bonuses"):
				member.call("refresh_army_mutation_bonuses")


func _refresh_live_enemy_stats() -> void:
	_refresh_live_rival_stats()
	if not is_instance_valid(SquadManager):
		return
	for neutral: Node3D in SquadManager.get_faction_members(SquadManager.NEUTRAL_FACTION_ID):
		if is_instance_valid(neutral) and neutral.has_method("refresh_army_mutation_bonuses"):
			neutral.call("refresh_army_mutation_bonuses")


func _set_player_camera_input(enabled: bool) -> void:
	if not is_instance_valid(SquadManager):
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if is_instance_valid(player_node):
		var cam_pivot: Node = player_node.get_node_or_null("CameraPivotY")
		if cam_pivot != null and cam_pivot.has_method("set_input_enabled"):
			cam_pivot.call("set_input_enabled", enabled)


## Seçili karaktere özgü 3 Build kartı üretir (Large: Block, Medium: Instant Death, King: 100% Recruit, Small: Dodge/Tempo).
func _generate_character_build_cards(profile: UnitClassProfile, count: int) -> Array[UpgradeCardData]:
	var ctype: UnitClassProfile.UnitClassType = profile.class_type if profile != null else UnitClassProfile.UnitClassType.SMALL
	var pool: Array[UpgradeCardData] = []
	var lv_tag: String = "r%d_e%d" % [current_level, evolution_stage]

	match ctype:
		UnitClassProfile.UnitClassType.SMALL:
			pool = [
				UpgradeCardData.create("build_small_dodge_" + lv_tag, "Çevik Kaçış", "BUILD • SMALL", "", Color(0.32, 0.92, 0.56, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_DODGE_CHANCE_PCT, 12.0, false)
				]),
				UpgradeCardData.create("build_small_tempo_" + lv_tag, "Seri Refleks", "BUILD • SMALL", "", Color(0.32, 0.92, 0.56, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_DODGE_CHANCE_PCT, 10.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_COOLDOWN_DOWN_PCT, 12.0, false)
				]),
				UpgradeCardData.create("build_small_glass_" + lv_tag, "Hayalet Adım", "BUILD • SMALL", "", Color(0.32, 0.92, 0.56, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_DODGE_CHANCE_PCT, 20.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_MOVE_SPEED_PCT, 12.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_ONE_SHOT_RISK_PCT, 6.0, true)
				]),
				UpgradeCardData.create("build_small_vital_" + lv_tag, "Çevik Kalp", "BUILD • SMALL", "", Color(0.32, 0.92, 0.56, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_COOLDOWN_DOWN_PCT, 14.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_MAX_HP_FLAT, 1.0, false)
				]),
				UpgradeCardData.create("build_small_regen_" + lv_tag, "Taze Kan", "BUILD • SMALL", "", Color(0.32, 0.92, 0.56, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_REGEN_LEVEL, 2.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_DODGE_CHANCE_PCT, 6.0, false)
				])
			]
		UnitClassProfile.UnitClassType.LARGE:
			# Large Build: BLOCK (mavi kalkan) odaklı
			pool = [
				UpgradeCardData.create("build_large_block_pure_" + lv_tag, "Demir Kalkan", "BUILD • LARGE", "", Color(0.32, 0.72, 1.0, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_BLOCK_CHANCE_PCT, 16.0, false)
				]),
				UpgradeCardData.create("build_large_block_heart_" + lv_tag, "Kale Duvarı", "BUILD • LARGE", "", Color(0.32, 0.72, 1.0, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_BLOCK_CHANCE_PCT, 24.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_MAX_HP_FLAT, 1.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_SLOWDOWN_WALK_PCT, 10.0, true)
				]),
				UpgradeCardData.create("build_large_block_titan_" + lv_tag, "Dev Siper", "BUILD • LARGE", "", Color(0.32, 0.72, 1.0, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_BLOCK_CHANCE_PCT, 18.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_MAX_HP_FLAT, 2.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_SLOWDOWN_WALK_PCT, 14.0, true)
				]),
				UpgradeCardData.create("build_large_block_heal_" + lv_tag, "Sarsılmaz Gard", "BUILD • LARGE", "", Color(0.32, 0.72, 1.0, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_BLOCK_CHANCE_PCT, 14.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_HEAL_FLAT, 2.0, false)
				])
			]
		UnitClassProfile.UnitClassType.MEDIUM:
			# Medium Build: INSTANT DEATH (beyaz kuru kafa) odaklı
			pool = [
				UpgradeCardData.create("build_medium_death_pure_" + lv_tag, "Ölümcül Darbe", "BUILD • MEDIUM", "", Color(0.95, 0.95, 0.98, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_INSTANT_DEATH_CHANCE_PCT, 15.0, false)
				]),
				UpgradeCardData.create("build_medium_death_heavy_" + lv_tag, "İnfaz", "BUILD • MEDIUM", "", Color(0.95, 0.95, 0.98, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_INSTANT_DEATH_CHANCE_PCT, 28.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_COOLDOWN_UP_PCT, 14.0, true)
				]),
				UpgradeCardData.create("build_medium_death_heal_" + lv_tag, "Kanlı İnfaz", "BUILD • MEDIUM", "", Color(0.95, 0.95, 0.98, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_INSTANT_DEATH_CHANCE_PCT, 20.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_HEAL_FLAT, 2.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_COOLDOWN_UP_PCT, 10.0, true)
				]),
				UpgradeCardData.create("build_medium_death_heart_" + lv_tag, "Kırılmaz Yumruk", "BUILD • MEDIUM", "", Color(0.95, 0.95, 0.98, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_INSTANT_DEATH_CHANCE_PCT, 18.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_MAX_HP_FLAT, 1.0, false)
				])
			]
		UnitClassProfile.UnitClassType.KING:
			# King Build: 100% RECRUIT (sarı taç) odaklı
			pool = [
				UpgradeCardData.create("build_king_crown_full_" + lv_tag, "Mutlak Hükümdar", "BUILD • KING", "", Color(1.0, 0.84, 0.22, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_KING_RECRUIT_PCT, 100.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_ONE_SHOT_RISK_PCT, 10.0, true),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_SLOWDOWN_WALK_PCT, 12.0, true)
				]),
				UpgradeCardData.create("build_king_crown_oath_" + lv_tag, "Kraliyet Çağrısı", "BUILD • KING", "", Color(1.0, 0.84, 0.22, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_KING_RECRUIT_PCT, 35.0, false)
				]),
				UpgradeCardData.create("build_king_crown_legion_" + lv_tag, "Taç Sancağı", "BUILD • KING", "", Color(1.0, 0.84, 0.22, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_KING_RECRUIT_PCT, 50.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_MAX_HP_FLAT, 1.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_COOLDOWN_UP_PCT, 12.0, true)
				]),
				UpgradeCardData.create("build_king_crown_army_" + lv_tag, "Kralın Ordusu", "BUILD • KING", "", Color(1.0, 0.84, 0.22, 1.0), [
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_KING_RECRUIT_PCT, 40.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.ARMY_MAX_HP_PCT, 20.0, false),
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_SLOWDOWN_WALK_PCT, 8.0, true)
				])
			]

	pool.shuffle()
	var hand: Array[UpgradeCardData] = []
	for i: int in range(mini(maxi(1, count), pool.size())):
		hand.append(pool[i])
	return hand


func _generate_cards_from_recipes(
	recipes: Array[CardRecipeRule],
	stat_pool: Array[CardStatRollEntry],
	count: int,
	id_prefix: String
) -> Array[UpgradeCardData]:
	var valid_recipes: Array[CardRecipeRule] = []
	for r: CardRecipeRule in recipes:
		if r != null and r.weight_pct > 0.0:
			valid_recipes.append(r)
	var valid_stats: Array[CardStatRollEntry] = []
	for s: CardStatRollEntry in stat_pool:
		if s != null and s.roll_weight > 0.0:
			valid_stats.append(s)
	if valid_recipes.is_empty() or valid_stats.is_empty():
		return []

	var result: Array[UpgradeCardData] = []
	for card_i: int in range(maxi(1, count)):
		var recipe: CardRecipeRule = _pick_weighted_recipe(valid_recipes)
		if recipe == null:
			continue
		var effects: Array[CardEffectEntry] = []
		var used_types: Dictionary = {}

		# Buff'ları ekle (Büyük -> Orta -> Küçük)
		for _b: int in range(recipe.large_buff_count):
			_try_append_rolled_effect(effects, valid_stats, used_types, false, 2)
		for _b: int in range(recipe.medium_buff_count):
			_try_append_rolled_effect(effects, valid_stats, used_types, false, 1)
		for _b: int in range(recipe.small_buff_count):
			_try_append_rolled_effect(effects, valid_stats, used_types, false, 0)

		# Nerf'leri ekle
		for _n: int in range(recipe.large_nerf_count):
			_try_append_rolled_effect(effects, valid_stats, used_types, true, 2)
		for _n: int in range(recipe.medium_nerf_count):
			_try_append_rolled_effect(effects, valid_stats, used_types, true, 1)
		for _n: int in range(recipe.small_nerf_count):
			_try_append_rolled_effect(effects, valid_stats, used_types, true, 0)

		if not effects.is_empty():
			var cid: String = "%s_r%d_%d" % [id_prefix, current_level, card_i]
			result.append(UpgradeCardData.create(
				cid,
				recipe.recipe_name,
				id_prefix.to_upper(),
				"",
				Color(0.76, 0.78, 0.84, 1.0),
				effects
			))
	return result


func _pick_weighted_recipe(recipes: Array[CardRecipeRule]) -> CardRecipeRule:
	var total_w: float = 0.0
	for r: CardRecipeRule in recipes:
		total_w += maxf(0.0, r.weight_pct)
	if total_w <= 0.0001:
		return recipes[0]
	var roll: float = randf() * total_w
	var acc: float = 0.0
	for r: CardRecipeRule in recipes:
		acc += maxf(0.0, r.weight_pct)
		if roll <= acc:
			return r
	return recipes[recipes.size() - 1]


func _try_append_rolled_effect(
	out_effects: Array[CardEffectEntry],
	stat_pool: Array[CardStatRollEntry],
	used_types: Dictionary,
	is_nerf_roll: bool,
	tier: int
) -> void:
	var candidates: Array[CardStatRollEntry] = []
	var total_w: float = 0.0
	for s: CardStatRollEntry in stat_pool:
		var etype: int = int(s.effect_type)
		if used_types.has(etype):
			continue
		# Aynı kartta hem cooldown down hem cooldown up çıkmasını engelle.
		if etype == int(CardEffectEntry.EffectType.PLAYER_COOLDOWN_UP_PCT) and used_types.has(int(CardEffectEntry.EffectType.PLAYER_COOLDOWN_DOWN_PCT)):
			continue
		if etype == int(CardEffectEntry.EffectType.PLAYER_COOLDOWN_DOWN_PCT) and used_types.has(int(CardEffectEntry.EffectType.PLAYER_COOLDOWN_UP_PCT)):
			continue
		if is_nerf_roll and not s.allow_as_nerf:
			continue
		if not is_nerf_roll and not s.allow_as_buff:
			continue
		candidates.append(s)
		total_w += maxf(0.0, s.roll_weight)

	if candidates.is_empty() or total_w <= 0.0001:
		return

	var roll: float = randf() * total_w
	var acc: float = 0.0
	var chosen: CardStatRollEntry = candidates[candidates.size() - 1]
	for c: CardStatRollEntry in candidates:
		acc += maxf(0.0, c.roll_weight)
		if roll <= acc:
			chosen = c
			break

	used_types[int(chosen.effect_type)] = true
	var val: float = chosen.get_nerf_value(tier) if is_nerf_roll else chosen.get_buff_value(tier)
	out_effects.append(CardEffectEntry.create(chosen.effect_type, val, is_nerf_roll, "", chosen.icon))


func _ensure_balance_tables() -> void:
	if not starting_recruit_pct.has("player"):
		starting_recruit_pct["player"] = 25.0
	if not starting_recruit_pct.has("rival_bot"):
		starting_recruit_pct["rival_bot"] = 25.0

	if rival_round_table.is_empty():
		var rival_start: float = float(starting_recruit_pct.get("rival_bot", 25.0))
		rival_round_table = [
			RivalRoundScaling.create(rival_start, 1.15, 1.05, 1.02, 0.08, 1.00, 1.00, 1.00),
			RivalRoundScaling.create(rival_start + 3.0, 1.30, 1.15, 1.04, 0.10, 1.12, 1.08, 1.02),
			RivalRoundScaling.create(rival_start + 7.0, 1.48, 1.26, 1.07, 0.12, 1.26, 1.18, 1.04),
			RivalRoundScaling.create(rival_start + 12.0, 1.68, 1.38, 1.10, 0.14, 1.42, 1.28, 1.06),
			RivalRoundScaling.create(rival_start + 17.0, 1.90, 1.52, 1.13, 0.16, 1.60, 1.40, 1.08)
		]

	if card_recipes.is_empty():
		# Tekli kartlar + çoklu buff/nerf kombinasyonları (örn: dodge +10% + cooldown down - broke bone)
		card_recipes = [
			CardRecipeRule.create("1 Küçük Buff", 22.0, 1, 0, 0, 0, 0, 0),
			CardRecipeRule.create("1 Orta Buff", 18.0, 0, 1, 0, 0, 0, 0),
			CardRecipeRule.create("2 Küçük Buff", 15.0, 2, 0, 0, 0, 0, 0),
			CardRecipeRule.create("1 Orta Buff + 1 Küçük Nerf", 15.0, 0, 1, 0, 1, 0, 0),
			CardRecipeRule.create("2 Orta Buff + 1 Küçük Nerf", 18.0, 0, 2, 0, 1, 0, 0),
			CardRecipeRule.create("1 Büyük Buff + 1 Orta Nerf", 12.0, 0, 0, 1, 0, 1, 0)
		]

	if general_stat_pool.is_empty():
		# General havuzu: dodge, broke bone, cooldown up, cooldown down,
		# slowdown everything, slowdown walk, recruit + kalp (max hp / heal)
		general_stat_pool = [
			CardStatRollEntry.create(CardEffectEntry.EffectType.PLAYER_DODGE_CHANCE_PCT, 14.0, true, 6.0, 10.0, 18.0, false, 0.0, 0.0, 0.0),
			CardStatRollEntry.create(CardEffectEntry.EffectType.PLAYER_COOLDOWN_DOWN_PCT, 14.0, true, 8.0, 14.0, 22.0, false, 0.0, 0.0, 0.0),
			CardStatRollEntry.create(CardEffectEntry.EffectType.SLOWDOWN_EVERYTHING_PCT, 12.0, true, 10.0, 18.0, 28.0, false, 0.0, 0.0, 0.0),
			CardStatRollEntry.create(CardEffectEntry.EffectType.PLAYER_RECRUIT_CHANCE_PCT, 14.0, true, 6.0, 12.0, 20.0, false, 0.0, 0.0, 0.0),
			CardStatRollEntry.create(CardEffectEntry.EffectType.PLAYER_MAX_HP_FLAT, 11.0, true, 1.0, 1.0, 2.0, false, 0.0, 0.0, 0.0),
			CardStatRollEntry.create(CardEffectEntry.EffectType.PLAYER_HEAL_FLAT, 11.0, true, 1.0, 2.0, 3.0, false, 0.0, 0.0, 0.0),
			CardStatRollEntry.create(CardEffectEntry.EffectType.PLAYER_ONE_SHOT_RISK_PCT, 12.0, false, 0.0, 0.0, 0.0, true, 5.0, 9.0, 15.0),
			CardStatRollEntry.create(CardEffectEntry.EffectType.PLAYER_COOLDOWN_UP_PCT, 12.0, false, 0.0, 0.0, 0.0, true, 8.0, 14.0, 22.0),
			CardStatRollEntry.create(CardEffectEntry.EffectType.PLAYER_SLOWDOWN_WALK_PCT, 12.0, false, 0.0, 0.0, 0.0, true, 8.0, 14.0, 22.0)
		]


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


# --- Kart Sıraları (Cards.png) ----------------------------------------------------

func _has_card_catalog() -> bool:
	return card_catalog != null and card_catalog.has_general_cards()


func _is_card_available(card: UpgradeCardData) -> bool:
	if card == null:
		return false
	if card.max_stacks <= 0:
		return true
	var cid: String = card.id if not card.id.is_empty() else card.title
	return int(acquired_card_counts.get(cid, 0)) < card.max_stacks


## Ağırlıklara göre genel kart sırası (1..5) seçer: varsayılan %30 / %25 / %20 / %15 / %10.
func _roll_general_tier() -> int:
	var total: float = 0.0
	for w: float in general_tier_weights:
		total += maxf(0.0, w)
	if total <= 0.0:
		return 1
	var roll: float = randf() * total
	for i: int in range(general_tier_weights.size()):
		roll -= maxf(0.0, general_tier_weights[i])
		if roll <= 0.0:
			return i + 1
	return general_tier_weights.size()


## Seçilen sıradan rastgele `count` genel kart çeker. Sırada yeterli kart yoksa
## (örn. Sıra 5'te 2 kart var) eksikler en yakın sıralardan (önce alt sıra) tamamlanır.
func _draw_tiered_general_cards(count: int, p_tier: int, exclude: Array[UpgradeCardData] = []) -> Array[UpgradeCardData]:
	var hand: Array[UpgradeCardData] = []
	if card_catalog == null or count <= 0:
		return hand
	var tier_order: Array[int] = [p_tier]
	for dist: int in range(1, 5):
		if p_tier - dist >= 1:
			tier_order.append(p_tier - dist)
		if p_tier + dist <= 5:
			tier_order.append(p_tier + dist)

	for t: int in tier_order:
		var pool: Array[UpgradeCardData] = []
		for c: UpgradeCardData in card_catalog.get_general_cards_in_tier(t):
			if _is_card_available(c) and not exclude.has(c) and not hand.has(c):
				pool.append(c)
		pool.shuffle()
		for c: UpgradeCardData in pool:
			if hand.size() >= count:
				return hand
			hand.append(c)
		if hand.size() >= count:
			break
	return hand


## Özel ekran: zarla gelen sıradan 2 genel + sınıfa özgü 1 özel kart (ortada).
## Sınıfın özel kartı yoksa (örn. Small) 3 genel kart gelir.
func _build_special_screen_hand(offer_count: int) -> Array[UpgradeCardData]:
	var special: UpgradeCardData = null
	var specials: Array[UpgradeCardData] = []
	for c: UpgradeCardData in card_catalog.get_special_cards(selected_class_type):
		if _is_card_available(c):
			specials.append(c)
	if not specials.is_empty():
		special = specials[randi() % specials.size()]

	var general_count: int = special_screen_general_count if special != null else offer_count
	var hand: Array[UpgradeCardData] = _draw_tiered_general_cards(general_count, _roll_general_tier())
	if special != null:
		hand.insert(floori(hand.size() / 2.0), special)
	return hand


## Beyaz adam / siyah ? kartları: oyuncunun yanına anında asker doğurup safına katar.
func _spawn_player_allies(count: int, random_class: bool) -> void:
	if not is_instance_valid(SquadManager):
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	var spawner: EnemySpawner = _find_enemy_spawner()
	if not is_instance_valid(player_node) or spawner == null:
		push_warning("Asker kartı: oyuncu veya EnemySpawner bulunamadı.")
		return
	var all_types: Array[UnitClassProfile.UnitClassType] = [
		UnitClassProfile.UnitClassType.SMALL,
		UnitClassProfile.UnitClassType.MEDIUM,
		UnitClassProfile.UnitClassType.LARGE,
		UnitClassProfile.UnitClassType.KING,
	]
	for i: int in range(count):
		var ctype: UnitClassProfile.UnitClassType = selected_class_type
		if random_class:
			ctype = all_types[randi() % all_types.size()]
		spawner.spawn_player_ally_near(player_node.global_position, ctype)


func _find_enemy_spawner() -> EnemySpawner:
	var root: Node = get_tree().current_scene
	if root == null:
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is EnemySpawner:
			return n as EnemySpawner
		stack.append_array(n.get_children())
	return null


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

	if not is_instance_valid(_recruit_popup):
		_recruit_popup = RecruitBudgetPopupUI.new()
		_recruit_popup.name = "RecruitBudgetPopupUI"
		add_child(_recruit_popup)

	# Bu HUD'lar progression_manager.tscn içinde sahne olarak duruyor (editörden düzenlenebilir);
	# sahnede yoksa .tscn'den oluşturulur.
	if not is_instance_valid(_player_stats_hud):
		_player_stats_hud = _get_or_instance_ui("PlayerStatsHUD", "res://Scenes/UI/player_stats_hud.tscn") as PlayerStatsHUD
	if not is_instance_valid(_kill_feed):
		_kill_feed = _get_or_instance_ui("KillFeedUI", "res://Scenes/UI/kill_feed_ui.tscn") as KillFeedUI
	if not is_instance_valid(_squad_roster):
		_squad_roster = _get_or_instance_ui("SquadRosterUI", "res://Scenes/UI/squad_roster_ui.tscn") as SquadRosterUI


func _get_or_instance_ui(node_name: String, scene_path: String) -> Node:
	var existing: Node = get_node_or_null(node_name)
	if existing != null:
		return existing
	var scene: PackedScene = load(scene_path) as PackedScene
	if scene == null:
		push_warning("UI sahnesi yüklenemedi: %s" % scene_path)
		return null
	var inst: Node = scene.instantiate()
	inst.name = node_name
	add_child(inst)
	return inst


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
	var label_name: String = profile.display_name if profile != null else "Small"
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


# --- Debug (F3 paneli) ----------------------------------------------------------

## Tek bir kart etkisini oyuncuya anında uygular (debug).
func debug_apply_effect(effect_type: CardEffectEntry.EffectType, value: float) -> void:
	var entry: CardEffectEntry = CardEffectEntry.create(effect_type, value, false)
	var effects: Array[CardEffectEntry] = [entry]
	var card: UpgradeCardData = UpgradeCardData.create("debug_%d_%d" % [int(effect_type), Time.get_ticks_msec()], "Debug", "DEBUG", "", Color.WHITE, effects)
	_apply_upgrade_card(card)
	_refresh_hud()


## Kartlardan gelen tüm oyuncu bonuslarını sıfırlar (raund / sınıf korunur).
func debug_reset_player_bonuses() -> void:
	player_hp_mult = 1.0
	player_bonus_max_hp = 0.0
	player_damage_mult = 1.0
	player_speed_mult = 1.0
	player_attack_speed_mult = 1.0
	player_cooldown_mult = 1.0
	player_range_mult = 1.0
	player_dodge_bonus = 0.0
	player_block_bonus = 0.0
	player_instant_death_bonus = 0.0
	player_one_shot_risk = 0.0
	player_knockback_res_bonus = 0.0
	player_crit_chance = 0.0
	player_recruit_chance_bonus = 0.0
	player_regen_level = 0
	_refresh_live_player_stats(false)
	_refresh_hud()


## Raund süresini bitirir -> kart / sınıf seçimi akışı hemen başlar.
func debug_finish_round() -> void:
	round_elapsed = get_current_round_duration()


## Raund hedefini tamamlanmış sayar (oyuncu parlar; raund sonunda build kartları / sınıf seçimi gelir).
func debug_set_evolution_ready() -> void:
	recruits_this_level = maxi(recruits_this_level, get_recruits_required_for_evolution())
	is_evolution_ready = true
	_set_player_evolution_glow(true)
	_refresh_hud()
