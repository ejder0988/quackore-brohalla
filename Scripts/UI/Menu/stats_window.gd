class_name StatsWindow
extends MenuWindow

## İstatistikler penceresi: AchievementCatalog.STAT_SECTIONS bölümlerini kartlar halinde listeler.

@export_group("Görünüm")
## Koddan oluşturulan istatistik kartlarının paneli.
@export var card_style: StyleBox

@onready var _grid: GridContainer = %Grid
@onready var _reset_button: Button = %ResetButton
@onready var _summary: Label = %Summary

var _reset_armed: bool = false


func _on_window_ready() -> void:
	_reset_button.pressed.connect(_on_reset_pressed)


func _on_window_opening() -> void:
	_disarm_reset()
	_rebuild()


func _rebuild() -> void:
	for c: Node in _grid.get_children():
		c.queue_free()
	if is_instance_valid(StatsManager):
		_summary.text = "%s OYUN  •  %d KOŞU" % [
			AchievementCatalog.format_stat("play_time_s", StatsManager.get_stat("play_time_s")).to_upper(),
			int(StatsManager.get_stat("runs_started")),
		]
	for section: Dictionary in AchievementCatalog.STAT_SECTIONS:
		var panel := PanelContainer.new()
		if card_style != null:
			panel.add_theme_stylebox_override("panel", card_style)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.add_child(panel)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		panel.add_child(v)

		var header := Label.new()
		header.theme_type_variation = &"HeaderLabel"
		header.add_theme_font_size_override("font_size", 20)
		header.text = String(section["title"]).to_upper()
		v.add_child(header)
		v.add_child(HSeparator.new())

		for key: Variant in (section["keys"] as Array):
			var k: String = String(key)
			var row := HBoxContainer.new()
			v.add_child(row)
			var name_lbl := Label.new()
			name_lbl.theme_type_variation = &"DescLabel"
			name_lbl.text = AchievementCatalog.get_stat_name(k)
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name_lbl)
			var val_lbl := Label.new()
			val_lbl.theme_type_variation = &"KaLabel"
			val_lbl.add_theme_font_size_override("font_size", 17)
			var val: float = StatsManager.get_stat(k) if is_instance_valid(StatsManager) else 0.0
			val_lbl.text = AchievementCatalog.format_stat(k, val)
			row.add_child(val_lbl)


func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset_button.text = "EMİN MİSİN? TEKRAR BAS"
		_reset_button.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4, 1.0))
		return
	_disarm_reset()
	if is_instance_valid(StatsManager):
		StatsManager.reset_all_stats()
	_rebuild()


func _disarm_reset() -> void:
	_reset_armed = false
	_reset_button.text = "İLERLEMEYİ SIFIRLA"
	_reset_button.remove_theme_color_override("font_color")
