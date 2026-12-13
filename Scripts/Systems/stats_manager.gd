extends Node

## Kalıcı Oyuncu İstatistikleri ve Başarımlar (Autoload: StatsManager).
## - Tüm koşular boyunca biriken istatistikleri (mesafe, hasar, öldürme...) tutar ve user:// altına kaydeder.
## - Başarım eşikleri aşıldığında kalıcı ödülü açar; ödüller ProgressionManager üzerinden oyuncuya uygulanır.
## - Tanımlar AchievementCatalog içinde.

signal achievement_unlocked(achievement: Dictionary)
signal stats_reset()

const SAVE_PATH: String = "user://player_profile.json"
const SAVE_VERSION: int = 1

@export_group("Kayıt")
@export_range(5.0, 300.0, 1.0, "suffix:sn") var autosave_interval: float = 30.0

@export_group("Mesafe Takibi")
## Tek karede bundan uzun yer değiştirme ışınlanma sayılır ve mesafeye eklenmez.
@export_range(0.5, 10.0, 0.1, "suffix:m") var max_step_distance: float = 2.5

## Kalıcı (tüm zamanlar) istatistikler: anahtar -> float
var lifetime: Dictionary = {}
## Aktif koşunun istatistikleri (rekorlar için).
var run: Dictionary = {}
## Açılan başarımlar: id -> unix zamanı
var unlocked: Dictionary = {}
var visited_biomes: Array[String] = []

var _run_active: bool = false
var _player: Player = null
var _last_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false
var _autosave_timer: float = 0.0
var _dirty: bool = false
var _ach_by_stat: Dictionary = {}
var _toast: AchievementToastUI = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_index()
	load_profile()
	_toast = AchievementToastUI.new()
	_toast.name = "AchievementToastUI"
	add_child(_toast)
	call_deferred("_connect_signals")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if _dirty:
			save_profile()


func _connect_signals() -> void:
	if is_instance_valid(SquadManager):
		SquadManager.enemy_killed.connect(_on_enemy_killed)
		SquadManager.unit_registered.connect(_on_unit_registered)
		SquadManager.faction_eliminated.connect(_on_faction_eliminated)
		SquadManager.match_state_changed.connect(_on_match_state_changed)
	if is_instance_valid(GameManager):
		GameManager.player_spawned.connect(_on_player_spawned)
		GameManager.biome_changed.connect(_on_biome_changed)
	if is_instance_valid(ProgressionManager):
		ProgressionManager.level_up_triggered.connect(_on_level_up)
		ProgressionManager.class_selected.connect(_on_class_selected)
		ProgressionManager.card_selected.connect(_on_card_selected)


func _process(delta: float) -> void:
	if _is_tracking():
		_add("play_time_s", delta)
	_autosave_timer += delta
	if _autosave_timer >= autosave_interval:
		_autosave_timer = 0.0
		if _dirty:
			save_profile()


func _physics_process(_delta: float) -> void:
	if not _is_tracking() or not is_instance_valid(_player) or _player.is_game_over:
		_has_last_pos = false
		return
	if _player._is_transferring_leader:
		_has_last_pos = false
		return
	var pos: Vector3 = _player.global_position
	if _has_last_pos:
		var d: Vector3 = pos - _last_pos
		d.y = 0.0
		var step: float = d.length()
		if step > 0.0005 and step <= max_step_distance:
			_add("distance_m", step)
	_last_pos = pos
	_has_last_pos = true


# --- Genel API ------------------------------------------------------------------

func get_stat(key: String) -> float:
	return float(lifetime.get(key, 0.0))


func get_run_stat(key: String) -> float:
	return float(run.get(key, 0.0))


func is_unlocked(id: String) -> bool:
	return unlocked.has(id)


func get_unlocked_count() -> int:
	return unlocked.size()


func get_achievement_progress(ach: Dictionary) -> float:
	var target: float = maxf(0.0001, float(ach["target"]))
	return clampf(get_stat(String(ach["stat"])) / target, 0.0, 1.0)


## Açılmış tüm başarımların ödüllerini tipe göre toplar: RewardType -> toplam değer.
func get_reward_totals() -> Dictionary:
	var totals: Dictionary = {}
	for ach: Dictionary in AchievementCatalog.ACHIEVEMENTS:
		if not unlocked.has(String(ach["id"])):
			continue
		var r: int = int(ach["reward"])
		totals[r] = float(totals.get(r, 0.0)) + float(ach["value"])
	return totals


## Başka sistemlerin sayaç artırması için (ör. elma toplama, obje kırma).
func add_stat(key: String, amount: float = 1.0) -> void:
	if not _is_tracking():
		return
	_add(key, amount)


## Oyuncunun kontrol ettiği karakterin dahil olduğu hasar olayları (HealthComponent.take_damage).
func record_damage(victim_health: HealthComponent, amount: float, attacker: Node3D, attacker_faction_id: int) -> void:
	if amount <= 0.0 or not _is_tracking() or victim_health == null:
		return
	var victim: Node = victim_health.get_parent()
	if victim is Player:
		_add("damage_taken", amount)
		return
	if attacker is Player:
		_add("damage_dealt", amount)
		_add("hits_landed", 1.0)
	elif attacker_faction_id == SquadManager.PLAYER_FACTION_ID and victim_health.faction_id != SquadManager.PLAYER_FACTION_ID:
		_add("army_damage_dealt", amount)


func record_heal(health: HealthComponent, healed: float) -> void:
	if healed <= 0.0 or not _is_tracking() or health == null:
		return
	if health.get_parent() is Player:
		_add("healing_received", healed)


func record_player_hit(is_crit: bool, is_instant_kill: bool) -> void:
	if not _is_tracking():
		return
	if is_crit:
		_add("crits", 1.0)
	if is_instant_kill:
		_add("instant_kills", 1.0)


## Yeni koşu başlatır (GameManager oyuncu doğurduğunda otomatik çağrılır).
func begin_run() -> void:
	if _run_active:
		return
	_run_active = true
	run.clear()
	_add("runs_started", 1.0)
	_set_max("best_round", 1.0)


## Aktif koşuyu bitirir. died = oyun sonu ekranıyla mı bitti.
func end_run(died: bool) -> void:
	if not _run_active:
		return
	_run_active = false
	if died:
		_add("deaths", 1.0)
	_player = null
	_has_last_pos = false
	save_profile()


func reset_all_stats() -> void:
	lifetime.clear()
	run.clear()
	unlocked.clear()
	visited_biomes.clear()
	save_profile()
	stats_reset.emit()


# --- Kayıt ---------------------------------------------------------------------

func save_profile() -> void:
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"stats": lifetime,
		"unlocked": unlocked,
		"biomes": visited_biomes,
	}
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("StatsManager: Profil kaydedilemedi (%s)." % SAVE_PATH)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	_dirty = false


func load_profile() -> void:
	lifetime.clear()
	unlocked.clear()
	visited_biomes.clear()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var text: String = FileAccess.get_file_as_string(SAVE_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("StatsManager: Profil dosyası okunamadı, sıfırdan başlanıyor.")
		return
	var data: Dictionary = parsed as Dictionary
	var stats_v: Variant = data.get("stats", {})
	if stats_v is Dictionary:
		for k: Variant in (stats_v as Dictionary).keys():
			lifetime[String(k)] = float((stats_v as Dictionary)[k])
	var unl_v: Variant = data.get("unlocked", {})
	if unl_v is Dictionary:
		for k: Variant in (unl_v as Dictionary).keys():
			unlocked[String(k)] = float((unl_v as Dictionary)[k])
	var bio_v: Variant = data.get("biomes", [])
	if bio_v is Array:
		for b: Variant in (bio_v as Array):
			visited_biomes.append(String(b))
	# Katalog güncellendiyse eski kayıttaki eşiği geçmiş başarımları sessizce aç.
	for ach: Dictionary in AchievementCatalog.ACHIEVEMENTS:
		var id: String = String(ach["id"])
		if not unlocked.has(id) and get_stat(String(ach["stat"])) >= float(ach["target"]):
			unlocked[id] = Time.get_unix_time_from_system()
			_dirty = true


# --- İç İşleyiş ----------------------------------------------------------------

func _is_tracking() -> bool:
	return _run_active and is_instance_valid(SquadManager) and SquadManager.is_gameplay_active()


func _build_index() -> void:
	_ach_by_stat.clear()
	for ach: Dictionary in AchievementCatalog.ACHIEVEMENTS:
		var key: String = String(ach["stat"])
		if not _ach_by_stat.has(key):
			_ach_by_stat[key] = []
		(_ach_by_stat[key] as Array).append(ach)


func _add(key: String, amount: float) -> void:
	lifetime[key] = get_stat(key) + amount
	run[key] = get_run_stat(key) + amount
	_dirty = true
	if AchievementCatalog.RUN_RECORDS.has(key):
		_set_max(String(AchievementCatalog.RUN_RECORDS[key]), get_run_stat(key))
	_check_achievements(key)


func _set_max(key: String, value: float) -> void:
	if value <= get_stat(key):
		return
	lifetime[key] = value
	_dirty = true
	_check_achievements(key)


func _check_achievements(key: String) -> void:
	if not _ach_by_stat.has(key):
		return
	var value: float = get_stat(key)
	for ach: Dictionary in (_ach_by_stat[key] as Array):
		var id: String = String(ach["id"])
		if unlocked.has(id) or value < float(ach["target"]):
			continue
		_unlock(ach)


func _unlock(ach: Dictionary) -> void:
	unlocked[String(ach["id"])] = Time.get_unix_time_from_system()
	_dirty = true
	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("apply_meta_reward"):
		ProgressionManager.apply_meta_reward(int(ach["reward"]), float(ach["value"]))
	if is_instance_valid(_toast):
		_toast.push(ach)
	achievement_unlocked.emit(ach)
	save_profile()


# --- Sinyal Dinleyicileri ------------------------------------------------------

func _on_player_spawned(player: Player, _biome: int) -> void:
	_player = player
	_has_last_pos = false
	begin_run()
	if not player.melee_combat_component.dodged_incoming.is_connected(_on_player_dodged):
		player.melee_combat_component.dodged_incoming.connect(_on_player_dodged)
	if not player.melee_combat_component.blocked_incoming.is_connected(_on_player_blocked):
		player.melee_combat_component.blocked_incoming.connect(_on_player_blocked)
	if not player.leader_transferred.is_connected(_on_leader_transferred):
		player.leader_transferred.connect(_on_leader_transferred)
	if is_instance_valid(player.class_ability) and not player.class_ability.ability_activated.is_connected(_on_ability_activated):
		player.class_ability.ability_activated.connect(_on_ability_activated)
	if is_instance_valid(player.sense_focus) and not player.sense_focus.sense_activated.is_connected(_on_sense_activated):
		player.sense_focus.sense_activated.connect(_on_sense_activated)
	_update_class_level()


func _on_player_dodged(_attacker: Node3D) -> void:
	add_stat("dodges")


func _on_player_blocked(_attacker: Node3D) -> void:
	add_stat("blocks")


func _on_leader_transferred(_pos: Vector3, _remaining: int) -> void:
	add_stat("leader_transfers")


func _on_ability_activated(_class_type: int, _lvl: int) -> void:
	add_stat("abilities_used")


func _on_sense_activated() -> void:
	add_stat("sense_used")


func _on_enemy_killed(victim: Node3D, old_faction_id: int, killer_faction_id: int, was_recruited: bool) -> void:
	if not _is_tracking():
		return
	if killer_faction_id != SquadManager.PLAYER_FACTION_ID or old_faction_id == SquadManager.PLAYER_FACTION_ID:
		return
	_add("kills_total", 1.0)
	if was_recruited:
		_add("recruits", 1.0)
	var victim_unit: Unit = victim as Unit
	if victim_unit == null:
		return
	if is_instance_valid(victim_unit.health_component) and victim_unit.health_component.last_attacker is Player:
		_add("kills_personal", 1.0)
	if victim_unit.died_as_leader:
		_add("enemy_leaders_killed", 1.0)
	match victim_unit.get_class_type():
		UnitClassProfile.UnitClassType.SMALL: _add("kills_small", 1.0)
		UnitClassProfile.UnitClassType.MEDIUM: _add("kills_medium", 1.0)
		UnitClassProfile.UnitClassType.LARGE: _add("kills_large", 1.0)
		UnitClassProfile.UnitClassType.KING: _add("kills_king", 1.0)


func _on_unit_registered(faction_id: int, _unit: Node3D) -> void:
	if faction_id != SquadManager.PLAYER_FACTION_ID or not _is_tracking():
		return
	# Lider hariç asker sayısı
	_set_max("max_army_size", float(SquadManager.get_faction_members_raw(faction_id).size()))


func _on_faction_eliminated(faction_id: int) -> void:
	if faction_id > SquadManager.PLAYER_FACTION_ID:
		add_stat("factions_eliminated")


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state == SquadManager.MatchState.GAME_OVER:
		end_run(true)


func _on_biome_changed(_biome: int, display_name: String) -> void:
	if display_name.is_empty() or visited_biomes.has(display_name):
		return
	visited_biomes.append(display_name)
	_set_max("biomes_visited", float(visited_biomes.size()))


func _on_level_up(next_round: int) -> void:
	if not _run_active:
		return
	_add("rounds_completed", 1.0)
	_set_max("best_round", float(next_round))


func _on_class_selected(_profile: UnitClassProfile) -> void:
	if not _run_active:
		return
	_add("evolutions", 1.0)
	call_deferred("_update_class_level")


func _on_card_selected(_card: UpgradeCardData, _is_build_card: bool) -> void:
	if not _run_active:
		return
	_add("cards_picked", 1.0)
	call_deferred("_update_class_level")


func _update_class_level() -> void:
	if is_instance_valid(ProgressionManager):
		_set_max("max_class_level", float(ProgressionManager.get_active_player_class_level()))
