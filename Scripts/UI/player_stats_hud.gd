class_name PlayerStatsHUD
extends CanvasLayer

## Sol altta takımdaki her askerin profil paneli (sahne: Scenes/UI/player_stats_hud.tscn).
## Tek panelin görünümü ayrı sahnede: Scenes/UI/unit_profile_panel.tscn (UnitProfilePanel).
## Sıralama:
##  - En solda her zaman kontrol edilen (seçili) asker durur (ana boyut).
##  - Hemen sağında aynı boyutta "odak" paneli: en son verisi değişen (kart/yetenek, can, seviye, yeni katılım)
##    asker. Yalnızca hasar (yumruk) değişimi odağı değiştirmez.
##  - Arkasında kalanlar katılma sırasına göre (kronolojik) dizilir: ilki ana panelin yarısı,
##    sonrakiler sağa gittikçe küçülür (alt sınır: min_scale).
## Pivot modunda gizlenir.

@export_group("Paneller")
@export var panel_scene: PackedScene = preload("res://Scenes/UI/unit_profile_panel.tscn")
## Ana (en büyük) panelin ölçeği. 1 = sahnedeki gerçek boyut.
@export_range(0.1, 1.5, 0.01) var main_scale: float = 0.7
## Sıradaki ilk panelin ana panele oranı (yarısı = 0.5).
@export_range(0.1, 1.0, 0.01) var second_scale_ratio: float = 0.5
## Sonraki her panelde ölçek bu oranla çarpılır (küçük = daha hızlı küçülme).
@export_range(0.3, 1.0, 0.01) var falloff_per_slot: float = 0.7
## Panellerin küçülebileceği en düşük ölçek (detaylar okunur kalsın).
@export_range(0.05, 1.0, 0.01) var min_scale: float = 0.17
## Paneller arası boşluk (ekran pikseli).
@export_range(0.0, 200.0, 1.0, "suffix:px") var panel_gap: float = 8.0
## Gösterilecek en fazla panel (0 = sınırsız).
@export_range(0, 64) var max_panels: int = 0
## Sıralama/ölçek geçişlerinin hızı.
@export_range(1.0, 30.0, 0.5) var layout_speed: float = 9.0

@export_group("Odak")
## Bir seferde en az bu kadar can alan asker ana panele geçer (regen bunun altında kalır).
@export_range(0.05, 5.0, 0.05, "suffix:kalp") var heal_focus_min: float = 0.4
## Q ile beden değişince değerler yeniden hesaplanırken odak tespiti bu süre beklenir.
@export_range(0.0, 2.0, 0.05, "suffix:sn") var swap_grace: float = 0.4

@export_group("Değerler")
@export_range(0.02, 1.0, 0.01, "suffix:sn") var refresh_interval: float = 0.1
@export_range(0.05, 2.0, 0.05, "suffix:sn") var portrait_refresh_interval: float = 0.25

@export_group("Animasyon")
@export_range(1.0, 1.5, 0.01) var swap_pop_scale: float = 1.12
@export_range(0.05, 1.0, 0.01, "suffix:sn") var swap_pop_duration: float = 0.22
@export_range(0.5, 20.0, 0.5) var fade_speed: float = 6.0

@onready var _root: Control = %Root

var _player: Player = null
var _refresh_t: float = 0.0
var _portrait_t: float = 0.0
var _grace_t: float = 0.0

## UnitBuild instance id -> UnitProfilePanel. Build, Q ile beden değişse de askerle birlikte gider.
var _panels: Dictionary = {}
## Panellerin katılma sırası (kronolojik). Ekrandaki sıra _get_display_order ile kurulur.
var _order: Array[int] = []
## Seçili askerin sağındaki odak panelinin anahtarı (-1 = yok, en yeni katılan gösterilir).
var _focus_key: int = -1
## Odak tespiti için önceki değerler: key -> [signature, hp]
var _baseline: Dictionary = {}
## Arka arkaya kaç senkronda bulunamadı (anlık beden devrinde titremesin).
var _miss: Dictionary = {}
var _dying_panels: Array[UnitProfilePanel] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.modulate.a = 0.0


func _process(delta: float) -> void:
	_track_player()
	var target_a: float = 1.0 if _should_show() else 0.0
	_root.modulate.a = move_toward(_root.modulate.a, target_a, delta * fade_speed)
	_grace_t = maxf(0.0, _grace_t - delta)
	_update_dying(delta)
	if target_a <= 0.0 and _root.modulate.a <= 0.001:
		return
	_refresh_t -= delta
	_portrait_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = refresh_interval
		var with_portrait: bool = _portrait_t <= 0.0
		if with_portrait:
			_portrait_t = portrait_refresh_interval
		_sync_squad()
		_refresh_panels(with_portrait)
	_update_layout(delta)


func _track_player() -> void:
	if is_instance_valid(_player) and not _player.is_queued_for_deletion():
		return
	_player = null
	if not is_instance_valid(SquadManager):
		return
	var leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if leader is Player:
		_player = leader as Player
		if not _player.controlled_body_changed.is_connected(_on_body_changed):
			_player.controlled_body_changed.connect(_on_body_changed)
		_on_body_changed()


func _should_show() -> bool:
	if not is_instance_valid(_player) or _player.is_game_over or _player.is_pivot_mode():
		return false
	if not is_instance_valid(SquadManager):
		return false
	var st: SquadManager.MatchState = SquadManager.match_state
	return st == SquadManager.MatchState.PLAYING or st == SquadManager.MatchState.LEVEL_UP


func _on_body_changed() -> void:
	_grace_t = swap_grace
	_portrait_t = 0.0
	_refresh_t = 0.0


# --- Takım senkronu ----------------------------------------------------------

func _get_squad_bodies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_instance_valid(SquadManager):
		return out
	var leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if _is_valid_body(leader):
		out.append(leader)
	for member: Node3D in SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID):
		if _is_valid_body(member) and not out.has(member):
			out.append(member)
	return out


func _is_valid_body(node: Node3D) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return false
	if not node.has_method("get_build"):
		return false
	if SquadManager.is_non_combatant_pivot(node):
		return false
	var h: HealthComponent = SquadManager.get_unit_health(node)
	return h == null or not h.is_dead


func _sync_squad() -> void:
	var seen: Dictionary = {}
	for body: Node3D in _get_squad_bodies():
		var build: UnitBuild = body.call("get_build") as UnitBuild
		if build == null:
			continue
		var key: int = build.get_instance_id()
		if seen.has(key):
			continue
		seen[key] = true
		_miss.erase(key)
		var panel: UnitProfilePanel = _panels.get(key) as UnitProfilePanel
		var is_new: bool = panel == null
		if is_new:
			panel = _create_panel()
			_panels[key] = panel
			_order.append(key)
		panel.bind(body)
		# Yeni katılan asker odak paneline gelir (seçili asker zaten en solda).
		if is_new and key != _get_player_key():
			_focus(key)

	for key: int in _panels.keys():
		if seen.has(key):
			continue
		var misses: int = int(_miss.get(key, 0)) + 1
		_miss[key] = misses
		if misses >= 2:
			_remove_panel(key)


func _create_panel() -> UnitProfilePanel:
	var panel: UnitProfilePanel = panel_scene.instantiate() as UnitProfilePanel
	_root.add_child(panel)
	panel.layout_scale = 0.0
	panel.placed = false
	return panel


func _remove_panel(key: int) -> void:
	var panel: UnitProfilePanel = _panels.get(key) as UnitProfilePanel
	_panels.erase(key)
	_order.erase(key)
	_baseline.erase(key)
	_miss.erase(key)
	if _focus_key == key:
		_focus_key = -1
	if is_instance_valid(panel):
		panel.removing = true
		_dying_panels.append(panel)


func _update_dying(delta: float) -> void:
	for i: int in range(_dying_panels.size() - 1, -1, -1):
		var panel: UnitProfilePanel = _dying_panels[i]
		if not is_instance_valid(panel):
			_dying_panels.remove_at(i)
			continue
		panel.modulate.a = move_toward(panel.modulate.a, 0.0, delta * fade_speed)
		if panel.modulate.a <= 0.001:
			_dying_panels.remove_at(i)
			panel.queue_free()


# --- Yenileme ve odak --------------------------------------------------------

func _refresh_panels(with_portrait: bool) -> void:
	var candidates: Array[int] = []
	for key: int in _order:
		var panel: UnitProfilePanel = _panels.get(key) as UnitProfilePanel
		if panel == null or not panel.is_body_valid():
			continue
		panel.refresh(with_portrait)
		var prev: Array = _baseline.get(key, []) as Array
		if not prev.is_empty() and _grace_t <= 0.0:
			var sig_changed: bool = String(prev[0]) != panel.focus_signature
			var healed: bool = panel.current_hp - float(prev[1]) >= heal_focus_min
			if sig_changed or healed:
				candidates.append(key)
		_baseline[key] = [panel.focus_signature, panel.current_hp]

	# Seçili asker her zaman en solda; odak paneli için sayılmaz.
	candidates.erase(_get_player_key())
	if candidates.is_empty():
		return
	# Ordu geneli kartlarda herkes değişir: odaktaki de değiştiyse yerinde kalır.
	if candidates.has(_focus_key):
		return
	# Birden fazla değiştiyse en son katılan öne çıkar.
	_focus(candidates[candidates.size() - 1])


func _focus(key: int) -> void:
	if key == _focus_key or key == _get_player_key():
		return
	_focus_key = key
	var panel: UnitProfilePanel = _panels.get(key) as UnitProfilePanel
	if panel == null:
		return
	_root.move_child(panel, -1)
	panel.pop_mul = swap_pop_scale
	var tw: Tween = panel.create_tween()
	tw.tween_property(panel, "pop_mul", 1.0, swap_pop_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Yerleşim ----------------------------------------------------------------

## Kontrol edilen bedenin panel anahtarı (build instance id), yoksa -1.
func _get_player_key() -> int:
	if not is_instance_valid(_player) or _player.is_queued_for_deletion():
		return -1
	var build: UnitBuild = _player.get_build()
	return build.get_instance_id() if build != null else -1


## Ekran sırası: [seçili asker, odak (aynı boyut), kalanlar kronolojik].
func _get_display_order() -> Array[int]:
	var out: Array[int] = []
	var player_key: int = _get_player_key()
	if _panels.has(player_key):
		out.append(player_key)
	var focus: int = _focus_key
	if not _panels.has(focus) or focus == player_key:
		# Odak yoksa (ör. odaktaki askere Q ile geçildi) en son katılan gösterilir.
		focus = -1
		for i: int in range(_order.size() - 1, -1, -1):
			if _order[i] != player_key:
				focus = _order[i]
				break
	if focus != -1:
		out.append(focus)
	for key: int in _order:
		if not out.has(key):
			out.append(key)
	return out


func _get_slot_scale(index: int) -> float:
	if max_panels > 0 and index >= max_panels:
		return 0.0
	# 0: seçili asker, 1: odak paneli -> ikisi de ana boyutta.
	if index <= 1:
		return main_scale
	var s: float = main_scale * second_scale_ratio * pow(falloff_per_slot, float(index - 2))
	return maxf(min_scale, s)


func _update_layout(delta: float) -> void:
	var t: float = 1.0 - exp(-layout_speed * delta)
	var baseline_y: float = _root.size.y
	var cursor: float = 0.0
	var display: Array[int] = _get_display_order()
	for i: int in display.size():
		var panel: UnitProfilePanel = _panels.get(display[i]) as UnitProfilePanel
		if panel == null:
			continue
		var vr: Rect2 = panel.visual_rect
		var target_s: float = _get_slot_scale(i)
		# Panelin sol-alt noktası (görsel sol kenar, sahnedeki taban çizgisi) bu noktaya oturur.
		var target_anchor: Vector2 = Vector2(cursor, baseline_y)
		cursor += vr.size.x * target_s + (panel_gap if target_s > 0.0 else 0.0)
		if not panel.placed:
			panel.placed = true
			panel.layout_pos = target_anchor
		panel.layout_pos = panel.layout_pos.lerp(target_anchor, t)
		panel.layout_scale = lerpf(panel.layout_scale, target_s, t)
		_apply_panel_transform(panel, baseline_y)

	for panel: UnitProfilePanel in _dying_panels:
		if is_instance_valid(panel):
			panel.layout_scale = lerpf(panel.layout_scale, 0.0, t)
			_apply_panel_transform(panel, baseline_y)


func _apply_panel_transform(panel: UnitProfilePanel, baseline_y: float) -> void:
	var s: float = maxf(0.0001, panel.layout_scale * panel.pop_mul)
	var anchor_local: Vector2 = Vector2(panel.visual_rect.position.x, panel.size.y)
	panel.scale = Vector2(s, s)
	panel.position = panel.layout_pos - anchor_local * s
	panel.visible = panel.layout_scale > 0.005
