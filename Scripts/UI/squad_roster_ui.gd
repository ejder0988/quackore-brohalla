class_name SquadRosterUI
extends CanvasLayer

## Oyuncunun safındaki askerleri üst üste binmiş kartlar halinde listeler (sahne: Scenes/UI/squad_roster_ui.tscn).
## Listenin konumu, kart üst üste binme miktarı (separation) vb. sahnedeki %Roster kutusundan,
## kart görünümü card_scene'den (squad_card.tscn) gelir. Fazlası %MoreLabel'da "+N" yazar.

@export var card_scene: PackedScene = null
@export_range(1, 30) var max_cards: int = 10
@export_range(0.05, 2.0, 0.05, "suffix:sn") var refresh_interval: float = 0.25
## Portre / isim / sınıf yazılarının yenilenme aralığı.
@export_range(0.1, 5.0, 0.1, "suffix:sn") var full_refresh_interval: float = 1.0

@onready var _roster: VBoxContainer = %Roster
@onready var _more_label: Label = %MoreLabel

var _cards: Dictionary = {}          # instance_id -> SquadCard
var _order: Array[int] = []
var _refresh_t: float = 0.0
var _full_t: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if card_scene == null:
		card_scene = load("res://Scenes/UI/squad_card.tscn") as PackedScene
	_more_label.visible = false


func _process(delta: float) -> void:
	_refresh_t -= delta
	_full_t -= delta
	if _refresh_t > 0.0:
		return
	_refresh_t = refresh_interval
	var full: bool = _full_t <= 0.0
	if full:
		_full_t = full_refresh_interval

	var should_show: bool = false
	if is_instance_valid(SquadManager):
		var st: SquadManager.MatchState = SquadManager.match_state
		should_show = st == SquadManager.MatchState.PLAYING or st == SquadManager.MatchState.LEVEL_UP
	_roster.visible = should_show
	if not should_show:
		return

	var members: Array[Node3D] = _collect_members()
	var visible_members: Array[Node3D] = members.slice(0, max_cards)
	var visible_ids: Array[int] = []
	for m: Node3D in visible_members:
		visible_ids.append(m.get_instance_id())
	if visible_ids != _order:
		_rebuild(visible_members)

	var extra: int = members.size() - visible_members.size()
	_more_label.visible = extra > 0
	_more_label.text = "+%d" % extra

	for id: int in _order:
		var card: SquadCard = _cards.get(id) as SquadCard
		if is_instance_valid(card):
			card.refresh(full)


func _collect_members() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_instance_valid(SquadManager):
		return out
	for m: Node3D in SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID):
		if not is_instance_valid(m) or m.is_queued_for_deletion() or m is Player:
			continue
		var h: HealthComponent = SquadManager.get_unit_health(m)
		if h != null and h.is_dead:
			continue
		out.append(m)
	return out


func _rebuild(members: Array[Node3D]) -> void:
	var keep: Dictionary = {}
	for m: Node3D in members:
		keep[m.get_instance_id()] = true
	for id: int in _cards.keys():
		if not keep.has(id):
			var old: SquadCard = _cards[id] as SquadCard
			if is_instance_valid(old):
				old.queue_free()
			_cards.erase(id)

	_order.clear()
	_roster.move_child(_more_label, 0)
	var idx: int = 1
	for m: Node3D in members:
		var id: int = m.get_instance_id()
		var card: SquadCard = _cards.get(id) as SquadCard
		if not is_instance_valid(card):
			card = card_scene.instantiate() as SquadCard
			if card == null:
				continue
			_roster.add_child(card)
			card.bind(m)
			_cards[id] = card
		_roster.move_child(card, idx)
		idx += 1
		_order.append(id)
