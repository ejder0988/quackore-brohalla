class_name ShopWindow
extends MenuWindow

## Güçlendirmeler penceresi: altınla kalıcı yükseltme satın alma.
## Yükseltmeler Resources/MetaUpgrades/meta_upgrade_catalog.tres içinden gelir.

@export var row_scene: PackedScene = preload("res://Scenes/UI/Menu/upgrade_row.tscn")

@onready var _gold_label: Label = %GoldLabel
@onready var _grid: GridContainer = %Grid

var _rows: Array[UpgradeRow] = []


func _on_window_ready() -> void:
	if is_instance_valid(StatsManager):
		StatsManager.currency_changed.connect(_on_currency_changed)


func _on_currency_changed(_amount: int, _delta: int) -> void:
	_refresh_all()


func _on_window_opening() -> void:
	if _rows.is_empty():
		_build_rows()
	_refresh_all()


func _build_rows() -> void:
	for c: Node in _grid.get_children():
		c.queue_free()
	_rows.clear()
	if not is_instance_valid(StatsManager):
		return
	for upg: MetaUpgradeData in StatsManager.get_meta_upgrades():
		var row: UpgradeRow = row_scene.instantiate() as UpgradeRow
		_grid.add_child(row)
		row.setup(upg)
		_rows.append(row)


func _refresh_all() -> void:
	if not is_node_ready():
		return
	_gold_label.text = str(StatsManager.get_currency()) if is_instance_valid(StatsManager) else "0"
	for row: UpgradeRow in _rows:
		if is_instance_valid(row):
			row.refresh()
