class_name StatChangeFeedUI
extends CanvasLayer

## Kill board'un hemen üstünde, takıma alınan buff/nerf'lerin yukarı doğru akan göstergesi.
## Her satır: solda oran (örn. +%15), sağda etkinin ikonu. Buff yeşil, nerf kırmızı.
## Satırlar yükseldikçe şeffaflaşır ve `rise_height` kadar yukarıda tamamen kaybolur.
## Kart seçim ekranı açıkken (LEVEL_UP) bekletilir, oyuna dönülünce sırayla akar.

@export_group("Yerleşim")
## Akış alanının ekranın sağından uzaklığı (kill board ile hizalı).
@export_range(0.0, 400.0, 1.0, "suffix:px") var right_margin: float = 18.0
## Akışın başladığı çizginin ekranın altından uzaklığı (kill board'un üst kenarının biraz üstü).
@export_range(0.0, 1000.0, 1.0, "suffix:px") var bottom_offset: float = 380.0
## Satırların çıkabileceği en yüksek mesafe (çok yükseğe çıkmasın).
@export_range(20.0, 600.0, 1.0, "suffix:px") var rise_height: float = 150.0
@export_range(40.0, 600.0, 1.0, "suffix:px") var lane_width: float = 260.0

@export_group("Hareket")
## Bir satırın alttan en üste çıkma süresi.
@export_range(0.3, 8.0, 0.05, "suffix:sn") var rise_time: float = 2.2
## Şeffaflaşmanın başladığı yükseklik oranı (0 = hemen, 1 = en üstte).
@export_range(0.0, 1.0, 0.01) var fade_start: float = 0.3
## Girişte satırın büyüyüp oturduğu ölçek.
@export_range(1.0, 2.0, 0.05) var pop_scale: float = 1.3
@export_range(0.02, 1.0, 0.01, "suffix:sn") var pop_duration: float = 0.18
## Yeni satır, önceki satır bu kadar yükselmeden çıkmaz (üst üste binmesin).
@export_range(0.0, 40.0, 1.0, "suffix:px") var row_gap: float = 6.0
## Aynı anda bekleyebilecek en fazla satır.
@export_range(1, 64, 1) var max_pending: int = 24

@export_group("Görünüm")
@export var buff_color: Color = Color(0.36, 1.0, 0.42, 1.0)
@export var nerf_color: Color = Color(1.0, 0.27, 0.24, 1.0)
@export var outline_color: Color = Color(0.04, 0.04, 0.05, 1.0)
@export_range(8, 96, 1) var font_size: int = 26
@export_range(0, 24, 1) var outline_size: int = 8
@export_range(8.0, 128.0, 1.0, "suffix:px") var icon_size: float = 34.0
## Oran ile ikon arasındaki boşluk.
@export_range(0, 40, 1) var icon_spacing: int = 8

var _lane: Control = null
var _active: Array[Dictionary] = []   # {node: Control, t: float}
var _pending: Array[Dictionary] = []  # {text: String, icon: Texture2D, nerf: bool}


func _ready() -> void:
	layer = 58
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	_build_lane()
	if is_instance_valid(ProgressionManager) and not ProgressionManager.squad_effect_applied.is_connected(_on_effect_applied):
		ProgressionManager.squad_effect_applied.connect(_on_effect_applied)
	if is_instance_valid(SquadManager) and not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
		SquadManager.match_state_changed.connect(_on_match_state_changed)


func _exit_tree() -> void:
	if is_instance_valid(ProgressionManager) and ProgressionManager.squad_effect_applied.is_connected(_on_effect_applied):
		ProgressionManager.squad_effect_applied.disconnect(_on_effect_applied)
	if is_instance_valid(SquadManager) and SquadManager.match_state_changed.is_connected(_on_match_state_changed):
		SquadManager.match_state_changed.disconnect(_on_match_state_changed)


func _build_lane() -> void:
	_lane = Control.new()
	_lane.name = "Lane"
	_lane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lane.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_lane.offset_right = -right_margin
	_lane.offset_left = -right_margin - lane_width
	_lane.offset_bottom = -bottom_offset
	_lane.offset_top = -bottom_offset - rise_height
	_lane.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_lane.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_lane)


func _process(delta: float) -> void:
	_try_spawn_pending()
	for i: int in range(_active.size() - 1, -1, -1):
		var row: Dictionary = _active[i]
		var node: Control = row["node"] as Control
		if not is_instance_valid(node):
			_active.remove_at(i)
			continue
		var t: float = float(row["t"]) + delta
		row["t"] = t
		var progress: float = clampf(t / rise_time, 0.0, 1.0)
		_layout_row(node, progress, t)
		if progress >= 1.0:
			node.queue_free()
			_active.remove_at(i)


func _layout_row(node: Control, progress: float, t: float) -> void:
	var sz: Vector2 = node.get_combined_minimum_size()
	node.size = sz
	var travel: float = maxf(0.0, rise_height - sz.y)
	node.position = Vector2(_lane.size.x - sz.x, rise_height - sz.y - travel * progress)
	node.pivot_offset = Vector2(sz.x, sz.y * 0.5)
	var p: float = clampf(t / pop_duration, 0.0, 1.0)
	node.scale = Vector2.ONE * lerpf(pop_scale, 1.0, 1.0 - pow(1.0 - p, 3.0))
	var fade: float = 0.0
	if progress > fade_start:
		fade = smoothstep(fade_start, 1.0, progress)
	node.modulate.a = 1.0 - fade


## Bekleyen satırı, önceki satır yeterince yükseldiyse çıkarır (kart ekranı açıkken bekler).
func _try_spawn_pending() -> void:
	if _pending.is_empty() or not visible:
		return
	if is_instance_valid(SquadManager) and SquadManager.match_state != SquadManager.MatchState.PLAYING:
		return
	if not _active.is_empty():
		var last: Dictionary = _active.back()
		var last_node: Control = last["node"] as Control
		if is_instance_valid(last_node):
			var need: float = last_node.size.y + row_gap
			var travel: float = maxf(1.0, rise_height - last_node.size.y)
			var risen: float = travel * clampf(float(last["t"]) / rise_time, 0.0, 1.0)
			if risen < need:
				return
	var data: Dictionary = _pending.pop_front()
	var node: Control = _make_row(String(data["text"]), data["icon"] as Texture2D, bool(data["nerf"]))
	_lane.add_child(node)
	_active.append({"node": node, "t": 0.0})
	_layout_row(node, 0.0, 0.0)


func _make_row(text: String, icon: Texture2D, is_nerf: bool) -> Control:
	var col: Color = nerf_color if is_nerf else buff_color
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", icon_spacing)

	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", HudIcons.FONT)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", outline_color)
	lbl.add_theme_constant_override("outline_size", outline_size)
	row.add_child(lbl)

	if icon != null:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.custom_minimum_size = Vector2(icon_size, icon_size)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tr)
	return row


func _on_effect_applied(_target: Node3D, entry: CardEffectEntry, value: float) -> void:
	if entry == null:
		return
	# Sürpriz kartlarda çekilen gerçek değer gösterilir; özel etiket yerine sadece oran yazılır.
	var shown: CardEffectEntry = entry.duplicate() as CardEffectEntry
	shown.value = value
	shown.random_max_value = 0.0
	shown.custom_label = ""
	_pending.append({
		"text": shown.get_value_text(),
		"icon": shown.get_effective_icon(),
		"nerf": shown.is_negative_effect(),
	})
	while _pending.size() > max_pending:
		_pending.pop_front()


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state == SquadManager.MatchState.GAME_OVER:
		clear()


## Akıştaki tüm satırları ve bekleyenleri temizler.
func clear() -> void:
	_pending.clear()
	for row: Dictionary in _active:
		var node: Control = row["node"] as Control
		if is_instance_valid(node):
			node.queue_free()
	_active.clear()
