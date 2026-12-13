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
## Takıma bir kart etkisi (buff/nerf) uygulandı. `value` sürpriz kartlarda çekilen gerçek değerdir.
signal squad_effect_applied(target: Node3D, entry: CardEffectEntry, value: float)

@export_group("El Barı (Safa Katılım)")
## El barı zamana bağlı değil: safımıza katılan her adam barı biraz ilerletir, bar dolunca el biter.
## Her el için barı doldurmak gereken katılım sayısı (sırayla 1., 2., 3. el ...).
@export var recruits_per_round: Array[int] = [3, 4, 5, 6]
## Dizi bittikten sonraki her el için gereken katılıma eklenecek artış.
@export_range(0, 20) var extra_recruits_per_round_after_array: int = 1
## Barın yeni hedefe yumuşak kayma hızı (1/sn). 0 = anında.
@export_range(0.0, 30.0, 0.5) var bar_fill_smoothing: float = 6.0
## 0 ise eller aynı haritada kesintisiz devam eder. > 0 ise her N elde bir sonraki biyoma geçilir.
@export_range(0, 20) var transition_biome_every_n_rounds: int = 0

@export_group("Asker Seviyesi (Öldürme Başına)")
## Safımızdaki her asker bir bar boyunca bu kadar adam öldürür/döverse, bar dolunca bir kez seviye atlar.
## Sayaç bu değerde durur (stoklanmaz) ve her bar sonunda sıfırlanır.
@export_range(1, 20) var kills_per_unit_level: int = 3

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

@export_group("El Sonu Ses Senkronu")
## El sonu sesi (level up.wav) bar dolduğu an başlatılır; barın son kısmı sesin patlama anına kilitlenir,
## patlama bar animasyonunun "çarpışma" karesine (sondan 5. kare) ve elin bittiği ana tam denk gelir.
@export var sync_round_end_sound: bool = true
## Sesin başından patlama anına kadar geçen süre (level up.wav için ölçülen: 2.540 sn).
@export_range(0.0, 10.0, 0.001, "suffix:sn") var round_end_sound_impact_sec: float = 2.540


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
## Açıkken sıra ağırlıkları yok sayılır: katalogdaki tüm genel kartlar eşit şansla gelir
## (eldeki kartlar birbirinden farklı, tamamen rastgele). Kapalıyken aşağıdaki sıra ağırlıkları kullanılır.
@export var equal_card_chance: bool = true
## Genel sıra 1..5 için çıkma ağırlığı (%). Eldeki her kart için sıra ayrı ayrı zarla seçilir,
## sonra o sıradan (eldekiler hariç) rastgele bir kart gelir.
@export var general_tier_weights: Array[float] = [32.0, 28.0, 20.0, 13.0, 7.0]
## Sıra zarı bağımsız zar yerine "torba" ile çekilir: her `tier_bag_size` kartlık torbada her sıra
## tam ağırlığı kadar bulunur (100'lük torbada %7 = tam 7 kart). Böylece nadir sıralar seri gelmez.
@export_range(10, 400, 1) var tier_bag_size: int = 100
## Aynı sıra tekrar çıkmadan önce en az kaç kart geçmeli (Sıra 1..5). Nadir kartların arka arkaya gelmesini önler.
@export var tier_min_gap: Array[int] = [0, 0, 1, 3, 7]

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
## Bu elde safımıza katılan adam sayısı (barı ilerletir).
var recruits_this_level: int = 0
## Ekranda gösterilen bar ilerlemesi (0..1), hedefe yumuşakça kayar.
var bar_display_progress: float = 0.0
## Safımızdaki en az bir asker bu bar için öldürme eşiğini doldurdu (bar parlar).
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
var _stat_change_feed: StatChangeFeedUI = null
var _round_timer_ui: RoundTimerUI = null
## El sonu sesi erken başlatıldı mı; başladıysa elin biteceği gerçek zaman (Time.get_ticks_usec).
var _round_end_sound_started: bool = false
var _round_end_deadline_usec: int = 0
var _is_level_transition_pending: bool = false
var _pending_card_phase: CardPhase = CardPhase.NONE
## Bar doldu, el sonu sesi çalıyor; patlama anında el biter.
var _round_ending: bool = false
## El sonu sesi başladığında barın gösterilen ilerlemesi (oradan 1.0'a gerçek zamanla kayar).
var _round_ending_from_progress: float = 0.0

## Kontrol edilen bedenin kendi kart build'i (Player bu nesneyi paylaşır; Q ile beden değişince değişir).
var player_build: UnitBuild = UnitBuild.new()

## El sonu kart sırası: safımızdaki her asker sırayla kendi 3'lü kartını seçer.
var _pick_queue: Array[Node3D] = []
var _pick_total: int = 0
var _pick_target: Node3D = null
var _pick_levels_up: bool = false
var _round_was_glowing: bool = false

## Genel kart sırası torbası (bkz. _roll_general_tier).
var _tier_bag: Array[int] = []
## Sıra -> en son çekildiği andaki _tier_draw_count
var _tier_last_draw: Dictionary = {}
var _tier_draw_count: int = 0
var _card_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_card_rng.randomize()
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
		if SquadManager.unit_converted.is_connected(_on_unit_converted):
			SquadManager.unit_converted.disconnect(_on_unit_converted)
		if SquadManager.kill_credited.is_connected(_on_kill_credited):
			SquadManager.kill_credited.disconnect(_on_kill_credited)


func _process(delta: float) -> void:
	if _is_level_transition_pending:
		return
	# ESC menüsü (duraklatma) açıkken bar ilerlemez.
	if get_tree().paused:
		return
	if not is_instance_valid(SquadManager) or not SquadManager.is_gameplay_active():
		return

	if _round_ending:
		if _round_end_deadline_usec > 0:
			# Ses çalıyor: barın son kısmı sesin patlama anına kilitli (gerçek zaman; hitstop/time_scale etkilemez).
			var time_left: float = float(_round_end_deadline_usec - Time.get_ticks_usec()) / 1000000.0
			var t: float = 1.0 - clampf(time_left / maxf(0.01, round_end_sound_impact_sec), 0.0, 1.0)
			bar_display_progress = 1.0 if time_left <= 0.0 else lerpf(_round_ending_from_progress, 1.0, t)
		else:
			bar_display_progress = 1.0
	else:
		var target: float = get_bar_target_progress()
		if bar_fill_smoothing <= 0.0:
			bar_display_progress = target
		else:
			bar_display_progress = lerpf(bar_display_progress, target, 1.0 - exp(-delta * bar_fill_smoothing))
			if absf(target - bar_display_progress) < 0.001:
				bar_display_progress = target

	_push_bar_to_ui()

	if _round_ending and bar_display_progress >= 1.0:
		_on_round_timer_finished()


## Safa katılım sayısına göre barın hedef doluluğu (0..1).
func get_bar_target_progress() -> float:
	return clampf(float(recruits_this_level) / float(get_recruits_required_for_evolution()), 0.0, 1.0)


func _push_bar_to_ui() -> void:
	if is_instance_valid(_hud):
		_hud.update_round_timer(
			bar_display_progress,
			0.0,
			0.0,
			recruits_this_level,
			get_recruits_required_for_evolution(),
			is_evolution_ready
		)
	if is_instance_valid(_round_timer_ui):
		_round_timer_ui.update_progress(bar_display_progress, is_evolution_ready)


## Bar doldu: el sonu sesi başlar, barın son kısmı sesin patlama anına kilitlenir ve o anda el biter.
func _begin_round_ending() -> void:
	if _round_ending or _is_level_transition_pending:
		return
	_round_ending = true
	_round_ending_from_progress = bar_display_progress
	if sync_round_end_sound:
		_start_round_end_sound()


## El sonu sesini patlama anı elin bitişine denk gelecek şekilde başlatır. Ses çıkış gecikmesi telafi edilir.
func _start_round_end_sound() -> void:
	_round_end_sound_started = true
	if is_instance_valid(AudioManager):
		AudioManager.play_round_end()
	var latency: float = AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency()
	_round_end_deadline_usec = Time.get_ticks_usec() + int((round_end_sound_impact_sec + latency) * 1000000.0)
	if is_instance_valid(_round_timer_ui):
		_round_timer_ui.set_impact_deadline(_round_end_deadline_usec)


func _reset_round_end_sound_sync() -> void:
	_round_end_sound_started = false
	_round_end_deadline_usec = 0
	_round_ending = false
	_round_ending_from_progress = 0.0
	if is_instance_valid(_round_timer_ui):
		_round_timer_ui.set_impact_deadline(0)


func get_recruits_required_for_level(level: int) -> int:
	var idx: int = maxi(0, level - 1)
	return _get_required_at_index(idx)


## Bu elin barını doldurmak için gereken safa katılım sayısı.
func get_recruits_required_for_evolution() -> int:
	return get_recruits_required_for_level(current_level)


func _get_required_at_index(idx: int) -> int:
	var safe_idx: int = maxi(0, idx)
	if recruits_per_round.is_empty():
		return maxi(1, 3 + safe_idx * maxi(0, extra_recruits_per_round_after_array))
	if safe_idx < recruits_per_round.size():
		return maxi(1, recruits_per_round[safe_idx])
	var last_val: int = maxi(1, recruits_per_round[recruits_per_round.size() - 1])
	var overflow: int = safe_idx - (recruits_per_round.size() - 1)
	return maxi(1, last_val + overflow * maxi(0, extra_recruits_per_round_after_array))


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


## Kontrol edilen beden: player_* (kalıcı güçlendirme ödülleri) + bedenin kendi kart build'i.
func apply_player_mutations_to_stats(stats: UnitStats, build: UnitBuild = null) -> void:
	if stats == null:
		return
	stats.max_hp_multiplier = maxf(0.15, player_hp_mult)
	stats.flat_max_hp_bonus = player_bonus_max_hp
	stats.damage_multiplier = maxf(0.15, player_damage_mult)
	stats.move_speed_multiplier = maxf(0.25, player_speed_mult)
	stats.attack_speed_multiplier = maxf(0.20, player_attack_speed_mult)
	stats.attack_cooldown_multiplier = clampf(player_cooldown_mult, 0.25, 3.0)
	stats.range_multiplier = maxf(0.30, player_range_mult)
	var b: UnitBuild = build if build != null else player_build
	if b != null:
		b.apply_to_stats(stats)


## Savaş bonuslarını sınıf/seviye tabanının üzerine yazar.
## include_meta = true: kontrol edilen beden (güçlendirme ödülleri dahil); false: yapay zeka askeri (sadece build).
func apply_player_combat_bonuses(
	combat: MeleeCombatComponent,
	profile: UnitClassProfile,
	class_level: int = 1,
	build: UnitBuild = null,
	include_meta: bool = true
) -> void:
	if not is_instance_valid(combat):
		return
	var b: UnitBuild = build if build != null else player_build
	if b == null:
		b = UnitBuild.new()
	var m: float = 1.0 if include_meta else 0.0

	var base_dodge: float = profile.get_effective_dodge_chance(class_level) if profile != null else 0.0
	combat.dodge_chance = clampf(base_dodge + player_dodge_bonus * m + b.dodge_bonus, 0.0, 0.90)

	if profile != null and profile.can_block():
		var base_block: float = profile.get_effective_auto_block_chance(class_level)
		combat.auto_block_chance = clampf(base_block + player_block_bonus * m + b.block_bonus, 0.0, 0.95)
	else:
		combat.auto_block_chance = 0.0

	var base_instadeath: float = profile.get_effective_instant_death_chance(class_level) if profile != null else 0.0
	combat.instant_death_chance = clampf(base_instadeath + player_instant_death_bonus * m + b.instant_death_bonus, 0.0, 1.0)

	var base_kb_res: float = profile.knockback_resistance if profile != null else 0.0
	combat.knockback_resistance = clampf(base_kb_res + player_knockback_res_bonus * m + b.knockback_res_bonus, 0.0, 0.95)
	combat.one_shot_vulnerability_chance = clampf(player_one_shot_risk * m + b.one_shot_risk, 0.0, 0.95)
	combat.crit_chance = clampf(player_crit_chance * m + b.crit_chance, 0.0, 0.95)

	var owner_health: HealthComponent = combat.get_node_or_null("../HealthComponent") as HealthComponent
	if owner_health != null:
		owner_health.regen_per_second = float(get_unit_regen_level(b, include_meta)) * regen_per_level


## Regen seviyesi = (kontrol edilen bedense güçlendirme ödülü) + askerin kendi kartları.
func get_unit_regen_level(build: UnitBuild, include_meta: bool) -> int:
	var lvl: int = build.regen_level if build != null else 0
	if include_meta:
		lvl += player_regen_level
	return clampi(lvl, 0, max_regen_level)


## Kontrol edilen bedenin regen seviyesi (HUD).
func get_controlled_regen_level() -> int:
	return get_unit_regen_level(player_build, true)


func get_player_regen_per_second() -> float:
	return float(get_controlled_regen_level()) * regen_per_level


## Kontrol edilen beden değişince (Q, lider devri, sınıf/seviye değişimi) Player çağırır.
func sync_controlled_body(profile: UnitClassProfile, level: int, build: UnitBuild) -> void:
	if profile != null:
		selected_class_profile = profile
		selected_class_type = profile.class_type
	selected_class_level = clampi(level, 1, UnitClassProfile.MAX_CLASS_LEVEL)
	if build != null:
		player_build = build
	_refresh_hud()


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


## killer verilirse oyuncu tarafında öldüren askerin kendi sınıfı ve kart build'i kullanılır;
## verilmezse kontrol edilen beden baz alınır.
func get_recruit_chance_for_faction(faction_id: int, killer: Node3D = null) -> float:
	if faction_id == SquadManager.PLAYER_FACTION_ID:
		var base_pct: float = float(starting_recruit_pct.get("player", 25.0))
		var profile: UnitClassProfile = get_active_player_class_profile()
		var lvl: int = selected_class_level
		var build: UnitBuild = player_build
		if is_instance_valid(killer):
			var kp: UnitClassProfile = _get_node_profile(killer)
			if kp != null:
				profile = kp
				lvl = _get_node_level(killer)
			var kb: UnitBuild = _get_node_build(killer)
			if kb != null:
				build = kb
		var class_bonus: float = profile.get_effective_recruit_chance_bonus(lvl) if profile != null else 0.0
		var build_bonus: float = build.recruit_bonus if build != null else 0.0
		return clampf((base_pct / 100.0) + class_bonus + player_recruit_chance_bonus + build_bonus, 0.0, 1.0)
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
	bar_display_progress = 0.0
	_reset_round_end_sound_sync()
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
	player_build = UnitBuild.new()
	_clear_pick_queue()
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


## Satın alınmış güçlendirmelerin kalıcı ödüllerini taban değerlerin üzerine ekler (koşu başında).
func _apply_meta_bonuses() -> void:
	if not is_instance_valid(StatsManager):
		return
	var totals: Dictionary = StatsManager.get_reward_totals()
	for reward: Variant in totals.keys():
		_add_meta_reward(int(reward), float(totals[reward]))


## Koşu sırasında yeni alınan güçlendirme ödülünü anında uygular.
func apply_meta_reward(reward: int, value: float) -> void:
	_add_meta_reward(reward, value)
	_refresh_live_player_stats(reward == AchievementCatalog.RewardType.MAX_HP_FLAT or reward == AchievementCatalog.RewardType.MAX_HP_PCT)
	if reward == AchievementCatalog.RewardType.ARMY_HP_PCT or reward == AchievementCatalog.RewardType.ARMY_DAMAGE_PCT:
		_refresh_live_army_stats()
	if reward == AchievementCatalog.RewardType.ENEMY_SLOW_PCT:
		_refresh_live_enemy_stats()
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
		AchievementCatalog.RewardType.MAX_HP_PCT:
			player_hp_mult += pct
		AchievementCatalog.RewardType.COOLDOWN_DOWN_PCT:
			player_cooldown_mult = clampf(player_cooldown_mult - pct, 0.25, 3.0)
		AchievementCatalog.RewardType.INSTANT_DEATH_PCT:
			player_instant_death_bonus = clampf(player_instant_death_bonus + pct, 0.0, 1.0)
		AchievementCatalog.RewardType.ENEMY_SLOW_PCT:
			enemy_slowdown_pct = clampf(enemy_slowdown_pct + pct, 0.0, 0.70)


## Ana menüdeyken oyun içi HUD katmanlarını gizler/gösterir.
func set_gameplay_ui_visible(should_show: bool) -> void:
	_ensure_ui_nodes()
	var layers: Array[CanvasLayer] = [_hud, _player_stats_hud, _kill_feed, _round_timer_ui, _stat_change_feed]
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
	if not SquadManager.unit_converted.is_connected(_on_unit_converted):
		SquadManager.unit_converted.connect(_on_unit_converted)
	if not SquadManager.kill_credited.is_connected(_on_kill_credited):
		SquadManager.kill_credited.connect(_on_kill_credited)


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if is_instance_valid(_hud):
		_hud.set_hud_visible(new_state != SquadManager.MatchState.GAME_OVER)
	if is_instance_valid(_round_timer_ui):
		_round_timer_ui.visible = new_state != SquadManager.MatchState.GAME_OVER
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
	# Bar artık safa katılımla ilerler (bkz. _on_unit_converted); seviye hakkı asker başı öldürmeyle (_on_kill_credited).


## Oyuncu safına yeni adam katıldı: bar bir adım ilerler, dolarsa el sonu başlar.
func _on_unit_converted(_unit: Node3D, old_faction_id: int, new_faction_id: int) -> void:
	if new_faction_id != SquadManager.PLAYER_FACTION_ID or old_faction_id == SquadManager.PLAYER_FACTION_ID:
		return
	if _is_level_transition_pending or _round_ending or not SquadManager.is_gameplay_active():
		return
	var required: int = get_recruits_required_for_evolution()
	recruits_this_level = mini(recruits_this_level + 1, required)
	progression_changed.emit(current_level, recruits_this_level, required)
	if recruits_this_level >= required:
		_begin_round_ending()
	_refresh_hud()


## Safımızdaki bir asker öldürdü/dövdü: bu bar için sayacı artar (kills_per_unit_level'da durur, stoklanmaz).
## Eşiğe ulaşan asker bar dolunca bir kez seviye atlar (Small son seviyede ise sınıf seçimi / evrim).
func _on_kill_credited(killer: Node3D, _victim: Node3D, old_faction_id: int, killer_faction_id: int) -> void:
	if killer_faction_id != SquadManager.PLAYER_FACTION_ID or old_faction_id == SquadManager.PLAYER_FACTION_ID:
		return
	if _is_level_transition_pending or not SquadManager.is_gameplay_active():
		return
	if not _is_valid_pick_target(killer):
		return
	var build: UnitBuild = _get_node_build(killer)
	if build == null:
		return
	build.kill_count += 1
	var cap: int = maxi(1, kills_per_unit_level)
	if build.round_kills >= cap:
		return
	build.round_kills += 1
	if build.round_kills < cap:
		return
	if not _can_target_advance(killer):
		return

	var level: int = _get_node_level(killer)
	var profile: UnitClassProfile = _get_node_profile(killer)
	var max_level: int = profile.get_max_level() if profile != null else UnitClassProfile.MAX_CLASS_LEVEL
	if is_instance_valid(_hud):
		var msg: String = "%s seviyeye hazır!" % _get_node_display_name(killer) if level < max_level \
			else "%s evrime hazır!" % _get_node_display_name(killer)
		_hud.show_banner(msg, timer_glow_color, 1.4)

	if not is_evolution_ready:
		is_evolution_ready = true
		evolution_glow_started.emit(current_level, recruits_this_level, get_recruits_required_for_evolution())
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

	# Senkron ses başlamadıysa (ör. debug ile süre atlandı) eski davranış: bitişte çal.
	if not _round_end_sound_started and is_instance_valid(AudioManager):
		AudioManager.play_round_end()
	_reset_round_end_sound_sync()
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

	# Ana karakter yok: safımızdaki her asker sırayla kendi 3'lü kartını seçer (önce kontrol edilen beden).
	# Parlama varsa: Small -> 3 genel (+1 seviye), Medium/Large/King -> 2 genel + 1 özel (+1 seviye),
	# Small Lv.5 -> önce o askere sınıf seçimi. Parlama yoksa herkese 3 genel kart (seviye sabit).
	_round_was_glowing = is_evolution_ready

	# Kartlar süre animasyonu tamamen bitince (son kareler + yukarı süzülme) açılır.
	if is_instance_valid(_round_timer_ui) and _round_timer_ui.play_finish():
		if not _round_timer_ui.finish_frames_done.is_connected(_on_round_timer_finish_frames_done):
			_round_timer_ui.finish_frames_done.connect(_on_round_timer_finish_frames_done, CONNECT_ONE_SHOT)
	else:
		_start_squad_card_queue()


func _on_round_timer_finish_frames_done() -> void:
	# Beklerken oyun yeniden başlatıldıysa / el sonu iptal olduysa kart açma.
	if not _is_level_transition_pending:
		return
	if is_instance_valid(SquadManager) and SquadManager.match_state != SquadManager.MatchState.LEVEL_UP:
		return
	_start_squad_card_queue()


# --- El sonu kart sırası (asker başı) -------------------------------------------

func _clear_pick_queue() -> void:
	_pick_queue.clear()
	_pick_total = 0
	_pick_target = null
	_pick_levels_up = false
	_round_was_glowing = false


func _start_squad_card_queue() -> void:
	_pick_queue = _get_player_squad_bodies()
	_pick_total = _pick_queue.size()
	_advance_card_queue()


## Kontrol edilen beden (pivot modunda değilse) + yaşayan tüm asker; kontrol edilen önce.
func _get_player_squad_bodies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_instance_valid(SquadManager):
		return out
	var leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if _is_valid_pick_target(leader):
		out.append(leader)
	for member: Node3D in SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID):
		if _is_valid_pick_target(member) and not out.has(member):
			out.append(member)
	return out


func _is_valid_pick_target(node: Node3D) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return false
	if SquadManager.is_non_combatant_pivot(node):
		return false
	var h: HealthComponent = SquadManager.get_unit_health(node)
	return h == null or not h.is_dead


func _advance_card_queue() -> void:
	while not _pick_queue.is_empty():
		var target: Node3D = _pick_queue.pop_front()
		if not _is_valid_pick_target(target):
			continue
		_pick_target = target
		_show_cards_for_target(target, false)
		return
	_pick_target = null
	_finalize_round_advance()


## evolved_now: asker bu el sınıf değiştirdi (seviye atlama onun yerine geçer) -> 3 genel kart, seviye sabit.
func _show_cards_for_target(target: Node3D, evolved_now: bool) -> void:
	var profile: UnitClassProfile = _get_node_profile(target)
	var level: int = _get_node_level(target)
	var max_level: int = profile.get_max_level() if profile != null else UnitClassProfile.MAX_CLASS_LEVEL
	var ctype: UnitClassProfile.UnitClassType = profile.class_type if profile != null else UnitClassProfile.UnitClassType.SMALL
	var is_small: bool = ctype == UnitClassProfile.UnitClassType.SMALL
	var build: UnitBuild = _get_node_build(target)

	# Bu bar boyunca öldürme eşiğini dolduran asker bir kez seviye atlar; sayaç her durumda sıfırlanır.
	var earned: bool = build != null and not evolved_now and build.round_kills >= maxi(1, kills_per_unit_level)
	if build != null:
		build.round_kills = 0

	# Small son seviyede eşiği doldurduysa önce sınıf seçimi (evrim).
	if earned and is_small and level >= max_level:
		_show_class_selection_for(target)
		return

	# Seviye kart seçildikten sonra verilir; seviye atlayan askere build/özel kart sunulur.
	var glow_upgrade: bool = earned and level < max_level
	_pick_levels_up = glow_upgrade
	_pending_card_phase = CardPhase.BUILD_UPGRADE if glow_upgrade else CardPhase.GENERAL_ROUND

	var offer_count: int = maxi(1, cards_offered_per_pick)
	var hand: Array[UpgradeCardData] = []
	if glow_upgrade and not is_small:
		hand = _build_special_hand(profile, offer_count)
	else:
		hand = _draw_general_hand(offer_count)

	if hand.is_empty():
		# Kart yoksa bile parlamanın seviyesi verilir.
		if _pick_levels_up:
			_level_up_target(target)
		_advance_card_queue()
		return

	var cls_name: String = profile.display_name.to_upper() if profile != null else "SMALL"
	var title: String = "%s  •  %s LV.%d" % [_get_node_display_name(target), cls_name, level]
	_mutation_ui.show_upgrade_cards(title, "", hand, _build_pick_preview(target, profile, level, _pick_levels_up))


func _show_class_selection_for(target: Node3D) -> void:
	var preview_sheet: Texture2D = null
	var body_count: int = 15
	var body_vis: BodyVisualComponent = target.get_node_or_null("BodyVisualComponent") as BodyVisualComponent
	if body_vis != null:
		body_count = body_vis.body_count
		if body_vis.idle_sheet != null:
			preview_sheet = body_vis.idle_sheet
		elif is_instance_valid(body_vis.get_sprite()):
			preview_sheet = body_vis.get_sprite().texture

	# Kart ekranı sıradaki asker için açık bekliyor olabilir; sınıf ekranının üstünde kalmasın.
	if is_instance_valid(_mutation_ui):
		_mutation_ui.hide_selection()

	# Small Lv.5 sonrası tam 3 kart: Medium, Large ve King.
	var choices: Array[UnitClassProfile] = class_registry.get_evolved_profiles()
	if is_instance_valid(_hud):
		_hud.show_banner("%s evrimleşiyor!" % _get_node_display_name(target), timer_glow_color, 2.0)
	var profile: UnitClassProfile = _get_node_profile(target)
	var level: int = _get_node_level(target)
	var cls_name: String = profile.display_name if profile != null else "Small"
	var unit_preview: Dictionary = {
		"name": _get_node_display_name(target),
		"counter": _pick_counter_text(),
		"accent": SquadManager.get_faction_color(SquadManager.PLAYER_FACTION_ID),
		"before_tex": _make_class_portrait(profile, level, target),
		"before_text": "%s Lv.%d" % [cls_name, level],
		"after_tex": null,
		"after_text": "Medium / Large / King Lv.1",
		"level_up": true,
	}
	_class_ui.show_selection(current_level, choices, preview_sheet, body_count, unit_preview)


func _on_class_chosen(profile: UnitClassProfile) -> void:
	if profile == null:
		_ensure_registry()
		profile = class_registry.get_profile(UnitClassProfile.UnitClassType.MEDIUM)

	var target: Node3D = _pick_target
	if not _is_valid_pick_target(target):
		_advance_card_queue()
		return

	# Seçilen tür adamla artık oyun sonuna kadar gidilir.
	_apply_class_to_target(target, profile)
	class_selected.emit(profile)
	_refresh_hud()

	# Sınıf değişiminden sonra aynı askere 3 genel kart sunulur.
	_show_cards_for_target(target, true)


func _on_upgrade_card_chosen(card: UpgradeCardData) -> void:
	var target: Node3D = _pick_target
	var was_build_phase: bool = (_pending_card_phase == CardPhase.BUILD_UPGRADE)
	var levels_up: bool = _pick_levels_up
	_pick_levels_up = false
	_apply_upgrade_card(card, target)
	card_selected.emit(card, was_build_phase)
	if levels_up and _is_valid_pick_target(target):
		_level_up_target(target)
	_refresh_hud()
	_advance_card_queue()


func _level_up_target(target: Node3D) -> void:
	var profile: UnitClassProfile = _get_node_profile(target)
	var level: int = _get_node_level(target)
	if profile == null or level >= profile.get_max_level():
		return
	if target is Player:
		_apply_profile_to_live_player(profile, level + 1, true)
	elif target.has_method("apply_level_up"):
		target.call("apply_level_up", level + 1, true)


## Asker bar sonunda ilerleyebilir mi: seviye atlayabilir ya da Small son seviyede evrimleşebilir.
func _can_target_advance(target: Node3D) -> bool:
	var profile: UnitClassProfile = _get_node_profile(target)
	if profile == null or profile.class_type == UnitClassProfile.UnitClassType.SMALL:
		return true
	return _get_node_level(target) < profile.get_max_level()


func _apply_class_to_target(target: Node3D, profile: UnitClassProfile) -> void:
	if target is Player:
		_apply_profile_to_live_player(profile, 1, true)
	elif target.has_method("apply_class_change"):
		target.call("apply_class_change", profile, 1)


# --- Asker bilgisi yardımcıları -----------------------------------------------

func _get_node_profile(node: Node3D) -> UnitClassProfile:
	if not is_instance_valid(node):
		return null
	if node is Player:
		return (node as Player).starting_class_profile
	if node.has_method("get_class_profile"):
		return node.call("get_class_profile") as UnitClassProfile
	return null


func _get_node_level(node: Node3D) -> int:
	if is_instance_valid(node) and node.has_method("get_class_level"):
		return clampi(int(node.call("get_class_level")), 1, UnitClassProfile.MAX_CLASS_LEVEL)
	return 1


func _get_node_build(node: Node3D) -> UnitBuild:
	if is_instance_valid(node) and node.has_method("get_build"):
		return node.call("get_build") as UnitBuild
	return null


func _get_node_display_name(node: Node3D) -> String:
	if node is Player:
		return (node as Player).get_controlled_body_name()
	return UnitNameGenerator.get_display_name(node)


## Kart ekranının ortasındaki "şu an -> kart sonrası" önizlemesi.
## Sağ taraf her zaman askerin bir üst seviyesini gösterir (Lv.5'te Small için evrim, diğerleri için MAX).
## levels_up: bu kart seçimiyle o seviyeye gerçekten geçiliyor mu (ok/yazı vurgusu).
func _build_pick_preview(target: Node3D, profile: UnitClassProfile, level: int, levels_up: bool) -> Dictionary:
	var max_level: int = profile.get_max_level() if profile != null else UnitClassProfile.MAX_CLASS_LEVEL
	var cls_name: String = profile.display_name if profile != null else "Small"
	var before_tex: Texture2D = _make_class_portrait(profile, level, target)
	var after_tex: Texture2D = before_tex
	var after_text: String = "%s MAX" % cls_name
	if level < max_level:
		after_tex = _make_class_portrait(profile, level + 1, target)
		after_text = "%s Lv.%d" % [cls_name, level + 1]
	elif profile == null or profile.class_type == UnitClassProfile.UnitClassType.SMALL:
		var evolved: Array[UnitClassProfile] = class_registry.get_evolved_profiles()
		if not evolved.is_empty() and evolved[0] != null:
			after_tex = _make_class_portrait(evolved[0], 1, target)
		after_text = "Evrim"
	if after_tex == null:
		after_tex = before_tex
	return {
		"name": _get_node_display_name(target),
		"counter": _pick_counter_text(),
		"before_tex": before_tex,
		"before_text": "%s Lv.%d" % [cls_name, level],
		"after_tex": after_tex,
		"after_text": after_text,
		"level_up": levels_up,
		"has_next": not _pick_queue.is_empty(),
		"accent": SquadManager.get_faction_color(SquadManager.PLAYER_FACTION_ID) if is_instance_valid(SquadManager) else Color.WHITE,
	}


## "2 - 5" (ka1 yazı tipinde "/" yok). Tek asker varsa boş (sayaç gizlenir).
func _pick_counter_text() -> String:
	if _pick_total <= 1:
		return ""
	return "%d - %d" % [clampi(_pick_total - _pick_queue.size(), 1, _pick_total), _pick_total]


## Sınıfın o seviyedeki bekleme animasyonunun ilk karesi; klip yoksa askerin o anki sprite karesi.
func _make_class_portrait(profile: UnitClassProfile, level: int, fallback_node: Node3D) -> Texture2D:
	var clip: SpriteAnimationClip = profile.get_idle_clip_for_level(level) if profile != null else null
	if clip != null and clip.is_valid_clip():
		var atlas := AtlasTexture.new()
		atlas.atlas = clip.sheet
		if clip.use_region:
			atlas.region = clip.get_frame_region(0)
		else:
			var frames: int = maxi(1, clip.get_frame_count())
			var fw: float = float(clip.sheet.get_width()) / float(frames)
			atlas.region = Rect2(0.0, 0.0, fw, float(clip.sheet.get_height()))
		return atlas
	if profile != null and profile.preview_icon != null:
		return profile.preview_icon
	return HudIcons.make_portrait(fallback_node)


func _finalize_round_advance() -> void:
	current_level += 1
	recruits_this_level = 0
	bar_display_progress = 0.0
	_reset_round_end_sound_sync()
	# Bar sonu: kart sırasına girmeyen (ör. o arada ölen) askerlerin sayaçları da sıfırlanır (stoklanmaz).
	for body: Node3D in _get_player_squad_bodies():
		var b: UnitBuild = _get_node_build(body)
		if b != null:
			b.round_kills = 0
	is_evolution_ready = false
	_pending_card_phase = CardPhase.NONE
	_clear_pick_queue()
	# Sıradaki asker beklenirken açık kalan kart ekranı (örn. sıradaki asker o arada öldüyse) kapanır.
	if is_instance_valid(_mutation_ui) and not _mutation_ui.is_open():
		_mutation_ui.hide_selection()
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
	bar_display_progress = get_bar_target_progress()
	_reset_round_end_sound_sync()
	_refresh_hud()
	if is_instance_valid(_hud) and not biome_name.is_empty():
		_hud.show_banner("Biyom: %s" % biome_name, accent, 2.8)


## Kartı seçen askere uygular. Asker başı etkiler (PLAYER_*) o askerin build'ine yazılır;
## ordu / harita geneli etkiler ve iyileştirmeler herkese aittir. target null ise kontrol edilen beden.
func _apply_upgrade_card(card: UpgradeCardData, target: Node3D = null) -> void:
	if card == null:
		return
	if not is_instance_valid(target) and is_instance_valid(SquadManager):
		target = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	var build: UnitBuild = _get_node_build(target)
	if build == null:
		build = player_build

	var cid: String = card.id if not card.id.is_empty() else card.title
	acquired_mutations.append(cid)
	acquired_card_counts[cid] = int(acquired_card_counts.get(cid, 0)) + 1
	build.card_count += 1

	var target_dirty: bool = false
	var player_dirty: bool = false
	var army_dirty: bool = false
	var enemies_dirty: bool = false
	var flags: Dictionary = {}

	for entry: CardEffectEntry in card.effects:
		if entry == null:
			continue
		# Sürpriz kartlarda (random_max_value) değer burada bir kez çekilir.
		var value: float = entry.roll_value()
		squad_effect_applied.emit(target, entry, value)
		if build.apply_effect(entry.effect_type, value, max_regen_level, flags):
			target_dirty = true
			continue
		var pct: float = value / 100.0
		var abs_pct: float = absf(value) / 100.0
		match entry.effect_type:
			CardEffectEntry.EffectType.PLAYER_HEAL_FLAT:
				# Elma kartları: can, takımda en çok ihtiyacı olandan başlayarak dağıtılır.
				_distribute_heal_hearts(absf(value))
			CardEffectEntry.EffectType.HEAL_PLAYER_PCT:
				_heal_neediest_pct(clampf(value / 100.0, 0.0, 1.0))
			CardEffectEntry.EffectType.SLOWDOWN_EVERYTHING_PCT:
				enemy_slowdown_pct = clampf(enemy_slowdown_pct + abs_pct, 0.0, 0.70)
				enemies_dirty = true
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
			CardEffectEntry.EffectType.SPAWN_ALLY_UNITS:
				_spawn_player_allies(maxi(1, int(round(absf(value)))), false)
			CardEffectEntry.EffectType.SPAWN_RANDOM_CLASS_ALLIES:
				_spawn_player_allies(maxi(1, int(round(absf(value)))), true)

	var fill_hp: bool = bool(flags.get("hp", false))
	if target_dirty and is_instance_valid(target):
		if target is Player:
			_refresh_live_player_stats(fill_hp)
			player_dirty = false
		elif target.has_method("refresh_build_stats"):
			target.call("refresh_build_stats", fill_hp)
	if player_dirty:
		_refresh_live_player_stats(false)
	if army_dirty:
		_refresh_live_army_stats()
	if enemies_dirty:
		_refresh_live_enemy_stats()


func _heal_wounded_allies(count: int) -> void:
	var candidates: Array[Dictionary] = []
	for member: Node3D in _get_player_squad_bodies():
		var h: HealthComponent = SquadManager.get_unit_health(member)
		if h == null or h.is_dead or h.current_hp >= h.max_hp:
			continue
		candidates.append({"node": member, "health": h, "ratio": h.get_health_ratio()})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["ratio"]) < float(b["ratio"])
	)

	for i: int in range(mini(count, candidates.size())):
		var h: HealthComponent = candidates[i]["health"] as HealthComponent
		h.heal(h.max_hp)
		_play_heal_feedback(candidates[i]["node"] as Node3D)


func _heal_all_player_units_pct(ratio: float) -> void:
	if ratio <= 0.0:
		return
	for unit_node: Node3D in _get_player_squad_bodies():
		var h: HealthComponent = SquadManager.get_unit_health(unit_node)
		if h != null and not h.is_dead:
			if h.heal(h.max_hp * ratio) > 0.0:
				_play_heal_feedback(unit_node)


## Can oranı en düşük (canı eksik) yaşayan asker; yoksa null.
func _find_neediest_squad_body() -> Node3D:
	var best: Node3D = null
	var lowest: float = 2.0
	for member: Node3D in _get_player_squad_bodies():
		var h: HealthComponent = SquadManager.get_unit_health(member)
		if h == null or h.is_dead or h.current_hp >= h.max_hp - 0.001:
			continue
		var r: float = h.get_health_ratio()
		if r < lowest:
			lowest = r
			best = member
	return best


## Kalpleri yarım kalp adımlarla, her adımda o an en çok ihtiyacı olana dağıtır (max can asla geçilmez).
func _distribute_heal_hearts(hearts: float) -> void:
	if hearts <= 0.0 or not is_instance_valid(SquadManager):
		return
	const STEP: float = 0.5
	var remaining: float = hearts
	var healed_nodes: Array[Node3D] = []
	while remaining > 0.001:
		var target: Node3D = _find_neediest_squad_body()
		if target == null:
			break
		var h: HealthComponent = SquadManager.get_unit_health(target)
		var healed: float = h.heal(minf(STEP, remaining))
		if healed <= 0.0:
			break
		remaining -= healed
		if not healed_nodes.has(target):
			healed_nodes.append(target)
	for n: Node3D in healed_nodes:
		_play_heal_feedback(n)


func _heal_neediest_pct(ratio: float) -> void:
	if ratio <= 0.0 or not is_instance_valid(SquadManager):
		return
	var target: Node3D = _find_neediest_squad_body()
	if target == null:
		return
	var h: HealthComponent = SquadManager.get_unit_health(target)
	if h.heal(h.max_hp * ratio) > 0.0:
		_play_heal_feedback(target)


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
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_ONE_SHOT_RISK_PCT, 1.0, true)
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
					CardEffectEntry.create(CardEffectEntry.EffectType.PLAYER_ONE_SHOT_RISK_PCT, 1.0, true),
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
			CardStatRollEntry.create(CardEffectEntry.EffectType.PLAYER_ONE_SHOT_RISK_PCT, 12.0, false, 0.0, 0.0, 0.0, true, 1.0, 1.0, 1.0),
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


## Genel kart sırası (1..5) seçer. Bağımsız zar yerine karıştırılmış bir "torba" kullanılır:
## torbada her sıra ağırlığı kadar bulunur (100'lük torbada %32 / %28 / %20 / %13 / %7 = 32/28/20/13/7 kart)
## ve torba bitene kadar yerine konmaz. Ayrıca `tier_min_gap` kadar kart geçmeden aynı nadir sıra
## tekrar çekilmez (sıradaki uygun kart alınır, bekletilen kart torbada kalır).
func _roll_general_tier() -> int:
	if _tier_bag.is_empty():
		_refill_tier_bag()
	if _tier_bag.is_empty():
		return 1
	var pick_idx: int = 0
	for i: int in range(_tier_bag.size()):
		if _is_tier_gap_ok(_tier_bag[i]):
			pick_idx = i
			break
	var tier: int = _tier_bag[pick_idx]
	_tier_bag.remove_at(pick_idx)
	_tier_draw_count += 1
	_tier_last_draw[tier] = _tier_draw_count
	return tier


func _is_tier_gap_ok(tier: int) -> bool:
	var idx: int = tier - 1
	if idx < 0 or idx >= tier_min_gap.size() or not _tier_last_draw.has(tier):
		return true
	return _tier_draw_count - int(_tier_last_draw[tier]) >= maxi(0, tier_min_gap[idx])


## Torbayı ağırlıklara göre (en büyük kalan yöntemiyle tam sayıya yuvarlayarak) doldurup karıştırır.
func _refill_tier_bag() -> void:
	_tier_bag.clear()
	var total: float = 0.0
	for w: float in general_tier_weights:
		total += maxf(0.0, w)
	if total <= 0.0:
		return
	var bag_n: int = maxi(10, tier_bag_size)
	var counts: Array[int] = []
	var remainders: Array[float] = []
	var used: int = 0
	for w: float in general_tier_weights:
		var exact: float = maxf(0.0, w) / total * float(bag_n)
		var c: int = int(floor(exact))
		counts.append(c)
		remainders.append(exact - float(c))
		used += c
	while used < bag_n:
		var best: int = 0
		for i: int in range(remainders.size()):
			if remainders[i] > remainders[best]:
				best = i
		counts[best] += 1
		remainders[best] = -1.0
		used += 1
	for i: int in range(counts.size()):
		for _k: int in range(counts[i]):
			_tier_bag.append(i + 1)
	# Fisher-Yates karıştırma (kendi RNG'si ile).
	for i: int in range(_tier_bag.size() - 1, 0, -1):
		var j: int = _card_rng.randi_range(0, i)
		var tmp: int = _tier_bag[i]
		_tier_bag[i] = _tier_bag[j]
		_tier_bag[j] = tmp


## Seçilen sıradan rastgele `count` genel kart çeker. Sırada yeterli kart yoksa eksikler önce
## ALT sıralardan, alt sıralarda da yoksa üst sıralardan tamamlanır (boş sıra nadir kart çıkarmasın).
func _draw_tiered_general_cards(count: int, p_tier: int, exclude: Array[UpgradeCardData] = []) -> Array[UpgradeCardData]:
	var hand: Array[UpgradeCardData] = []
	if card_catalog == null or count <= 0:
		return hand
	var tier_order: Array[int] = [p_tier]
	for t: int in range(p_tier - 1, 0, -1):
		tier_order.append(t)
	for t: int in range(p_tier + 1, 6):
		tier_order.append(t)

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


## Eşit şans: sıra fark etmeksizin tüm uygun genel kartlardan `count` tane farklı kart rastgele seçilir.
func _draw_equal_general_cards(count: int, exclude: Array[UpgradeCardData] = []) -> Array[UpgradeCardData]:
	var pool: Array[UpgradeCardData] = []
	for c: UpgradeCardData in card_catalog.general_cards:
		if _is_card_available(c) and not exclude.has(c) and not pool.has(c):
			pool.append(c)
	# Fisher-Yates karıştırma (kendi RNG'si ile).
	for i: int in range(pool.size() - 1, 0, -1):
		var j: int = _card_rng.randi_range(0, i)
		var tmp: UpgradeCardData = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var hand: Array[UpgradeCardData] = []
	for c: UpgradeCardData in pool:
		if hand.size() >= count:
			break
		hand.append(c)
	return hand


## Genel el: her kart için sıra (1..5) torbadan ayrı ayrı çekilir (%32 / %28 / %20 / %13 / %7),
## sonra o sıradan eldekiler hariç rastgele bir kart gelir.
func _draw_general_hand(count: int) -> Array[UpgradeCardData]:
	var hand: Array[UpgradeCardData] = []
	if _has_card_catalog() and equal_card_chance:
		hand = _draw_equal_general_cards(maxi(1, count))
	elif _has_card_catalog():
		for _i: int in range(maxi(1, count)):
			var picked: Array[UpgradeCardData] = _draw_tiered_general_cards(1, _roll_general_tier(), hand)
			if picked.is_empty():
				break
			hand.append(picked[0])
	elif use_recipe_card_generator and not card_recipes.is_empty() and not general_stat_pool.is_empty():
		hand = _generate_cards_from_recipes(card_recipes, general_stat_pool, count, "gen")
	if hand.is_empty():
		_ensure_general_cards()
		hand = _draw_cards_from_pool(general_round_cards, count)
	return hand


## Özel el (parlama + Medium/Large/King): 2 genel + sınıfa özgü 1 özel kart, özel kart rastgele bir slotta.
## Sınıfın özel kartı yoksa tamamı genel gelir.
func _build_special_hand(profile: UnitClassProfile, offer_count: int) -> Array[UpgradeCardData]:
	if not _has_card_catalog():
		# Katalog yoksa eski sınıf build üreticileri.
		if profile != null and not profile.class_stat_pool.is_empty():
			var recipes: Array[CardRecipeRule] = profile.class_card_recipes if not profile.class_card_recipes.is_empty() else card_recipes
			return _generate_cards_from_recipes(recipes, profile.class_stat_pool, offer_count, "build_" + profile.display_name.to_lower())
		return _generate_character_build_cards(profile, offer_count)

	var ctype: UnitClassProfile.UnitClassType = profile.class_type if profile != null else UnitClassProfile.UnitClassType.SMALL
	var specials: Array[UpgradeCardData] = []
	for c: UpgradeCardData in card_catalog.get_special_cards(ctype):
		if _is_card_available(c):
			specials.append(c)
	if specials.is_empty():
		return _draw_general_hand(offer_count)

	var special: UpgradeCardData = specials[randi() % specials.size()]
	var hand: Array[UpgradeCardData] = _draw_general_hand(maxi(0, offer_count - 1))
	hand.insert(randi() % (hand.size() + 1), special)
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
	if not is_instance_valid(_stat_change_feed):
		_stat_change_feed = get_node_or_null("StatChangeFeedUI") as StatChangeFeedUI
		if _stat_change_feed == null:
			_stat_change_feed = StatChangeFeedUI.new()
			_stat_change_feed.name = "StatChangeFeedUI"
			add_child(_stat_change_feed)
	if not is_instance_valid(_round_timer_ui):
		_round_timer_ui = _get_or_instance_ui("RoundTimerUI", "res://Scenes/UI/round_timer_ui.tscn") as RoundTimerUI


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
	_push_bar_to_ui()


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
	var b: UnitBuild = UnitBuild.new()
	player_build = b
	if is_instance_valid(SquadManager):
		var leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
		if leader is Player:
			(leader as Player).build = b
	_refresh_live_player_stats(false)
	_refresh_hud()


## Raund barını doldurur -> el sonu sesi, ardından kart / sınıf seçimi akışı başlar.
func debug_finish_round() -> void:
	recruits_this_level = get_recruits_required_for_evolution()
	_begin_round_ending()
	_refresh_hud()


## Safımızdaki herkesin öldürme eşiğini dolmuş sayar (bar dolunca herkes seviye atlar / evrimleşir).
func debug_set_evolution_ready() -> void:
	for body: Node3D in _get_player_squad_bodies():
		var b: UnitBuild = _get_node_build(body)
		if b != null:
			b.round_kills = maxi(1, kills_per_unit_level)
	is_evolution_ready = true
	_set_player_evolution_glow(true)
	_refresh_hud()
