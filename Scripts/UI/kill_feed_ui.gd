class_name KillFeedUI
extends CanvasLayer

## Sağ altta kim kimi öldürdü akışı (sahne: Scenes/UI/kill_feed_ui.tscn).
## Yeni satırlar en alttan girer, eskiler yukarı kayar.
## Akışın konumu/boyutu sahnedeki %Feed kutusundan, satır görünümü row_scene'den (kill_feed_row.tscn) gelir.
##  - Mezar taşı: normal ölüm, kuru kafa: bir fraksiyon lideri öldü.
## İsimler: bizim taraf mavi, ölen kırmızı, bizim dışımızdaki öldüren beyaz. Oyuncunun kendi ölümü de akışa düşer.
##  - Oyuncunun kendi öldürmeleri altın çerçeveli, büyük, parlayarak girer ve daha uzun kalır.

@export var row_scene: PackedScene = null
@export_range(1, 12) var max_rows: int = 6
@export_range(0.5, 15.0, 0.1, "suffix:sn") var row_lifetime: float = 5.0
@export_range(0.05, 2.0, 0.05, "suffix:sn") var fade_duration: float = 0.45
## Satır girerken sağdan kayma mesafesi (piksel) ve süresi.
@export_range(0.0, 300.0, 1.0) var slide_in_distance: float = 60.0
@export_range(0.01, 1.0, 0.01, "suffix:sn") var slide_in_duration: float = 0.18
@export var show_neutral_vs_neutral: bool = true

@export_group("İsim Renkleri")
## Bizim fraksiyonumuzdaki birimlerin ismi (öldüren de ölen de olsa).
@export var our_name_color: Color = Color(0.35, 0.62, 1.0, 1.0)
## Ölen (bizden olmayan) birimin ismi.
@export var victim_name_color: Color = Color(1.0, 0.25, 0.25, 1.0)
## Bizim dışımızdaki öldürenin ismi.
@export var killer_name_color: Color = Color(1.0, 1.0, 1.0, 1.0)

@export_group("Oyuncu Öldürmesi")
## Oyuncunun kendi öldürmeleri bu kadar daha uzun ekranda kalır.
@export_range(1.0, 3.0, 0.1) var player_kill_lifetime_mult: float = 1.6
## Girişte satırın büyüyüp oturduğu ölçek (1 = efekt yok).
@export_range(1.0, 2.0, 0.05) var player_kill_punch_scale: float = 1.35
@export_range(0.05, 1.0, 0.01, "suffix:sn") var player_kill_punch_duration: float = 0.3
## Satır girerken bir anlık parlama (modulate) gücü.
@export_range(0.0, 2.0, 0.05) var player_kill_flash: float = 0.8

@onready var _feed: VBoxContainer = %Feed

var _rows: Array[Dictionary] = []   # {node: Control, t: float, player: bool}
var _tracked_player: Player = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	if row_scene == null:
		row_scene = load("res://Scenes/UI/kill_feed_row.tscn") as PackedScene
	if is_instance_valid(SquadManager):
		SquadManager.enemy_killed.connect(_on_enemy_killed)
		SquadManager.match_state_changed.connect(_on_match_state_changed)


func _exit_tree() -> void:
	if is_instance_valid(SquadManager):
		if SquadManager.enemy_killed.is_connected(_on_enemy_killed):
			SquadManager.enemy_killed.disconnect(_on_enemy_killed)
		if SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.disconnect(_on_match_state_changed)


func _process(delta: float) -> void:
	_track_player()
	for i: int in range(_rows.size() - 1, -1, -1):
		var row: Dictionary = _rows[i]
		var node: Control = row["node"] as Control
		var t: float = float(row["t"]) + delta
		row["t"] = t
		if not is_instance_valid(node):
			_rows.remove_at(i)
			continue
		var enter: float = clampf(t / slide_in_duration, 0.0, 1.0)
		node.position.x = (1.0 - enter) * slide_in_distance
		var is_player_kill: bool = row.get("player", false) == true
		var lifetime: float = row_lifetime * (player_kill_lifetime_mult if is_player_kill else 1.0)
		if is_player_kill:
			var p: float = clampf(t / player_kill_punch_duration, 0.0, 1.0)
			var s: float = lerpf(player_kill_punch_scale, 1.0, 1.0 - pow(1.0 - p, 3.0))
			node.pivot_offset = Vector2(node.size.x, node.size.y * 0.5)
			node.scale = Vector2.ONE * s
			var fl: float = (1.0 - p) * player_kill_flash
			node.modulate = Color(1.0 + fl, 1.0 + fl, 1.0 + fl * 0.6, node.modulate.a)
		if t > lifetime:
			node.modulate.a = 1.0 - clampf((t - lifetime) / fade_duration, 0.0, 1.0)
			if t > lifetime + fade_duration:
				node.queue_free()
				_rows.remove_at(i)


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state == SquadManager.MatchState.INTRO:
		for row: Dictionary in _rows:
			var node: Control = row["node"] as Control
			if is_instance_valid(node):
				node.queue_free()
		_rows.clear()


func _track_player() -> void:
	if is_instance_valid(_tracked_player):
		return
	_tracked_player = null
	if not is_instance_valid(SquadManager):
		return
	var leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if leader is Player:
		_tracked_player = leader as Player
		var h: HealthComponent = _tracked_player.health_component
		if is_instance_valid(h) and not h.died.is_connected(_on_player_died):
			h.died.connect(_on_player_died)


func _on_player_died(victim: Node3D, killer: Node3D, killer_faction_id: int) -> void:
	if not is_instance_valid(victim):
		return
	# Pivot modunda oyuncu savaşmaz; o haldeki "ölüm" sinyali akışa düşmesin.
	if victim is Player and (victim as Player).is_pivot_mode():
		return
	push_entry(victim, SquadManager.PLAYER_FACTION_ID, killer, killer_faction_id, false, true)


func _on_enemy_killed(victim: Node3D, old_faction_id: int, killer_faction_id: int, was_recruited: bool) -> void:
	if not is_instance_valid(victim):
		return
	if not show_neutral_vs_neutral and old_faction_id == SquadManager.NEUTRAL_FACTION_ID and killer_faction_id == SquadManager.NEUTRAL_FACTION_ID:
		return
	var killer: Node3D = null
	var h: HealthComponent = SquadManager.get_unit_health(victim)
	if h != null and is_instance_valid(h.last_attacker):
		killer = h.last_attacker
	var was_leader: bool = victim.get("died_as_leader") == true
	push_entry(victim, old_faction_id, killer, killer_faction_id, was_recruited, was_leader)


## Akışa yeni bir satır ekler (dışarıdan da çağrılabilir).
func push_entry(victim: Node3D, victim_faction_id: int, killer: Node3D, killer_faction_id: int, was_recruited: bool, was_leader: bool) -> void:
	if row_scene == null or not is_instance_valid(_feed):
		return
	var row: KillFeedRow = row_scene.instantiate() as KillFeedRow
	if row == null:
		return
	_feed.add_child(row)
	var victim_ours: bool = victim_faction_id == SquadManager.PLAYER_FACTION_ID
	var killer_ours: bool = killer_faction_id == SquadManager.PLAYER_FACTION_ID and is_instance_valid(killer)
	row.setup(
		victim,
		HudIcons.readable_color(HudIcons.faction_color(victim_faction_id)),
		killer,
		HudIcons.readable_color(HudIcons.faction_color(killer_faction_id)),
		was_recruited,
		was_leader,
		our_name_color if victim_ours else victim_name_color,
		our_name_color if killer_ours else killer_name_color
	)
	var is_player_kill: bool = killer is Player and victim != killer
	if is_player_kill:
		row.set_player_kill(true)
	_rows.append({"node": row, "t": 0.0, "player": is_player_kill})
	while _rows.size() > max_rows:
		var old: Dictionary = _rows.pop_front()
		var old_node: Control = old["node"] as Control
		if is_instance_valid(old_node):
			old_node.queue_free()
