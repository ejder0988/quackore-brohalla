class_name UpgradeRow
extends PanelContainer

## Güçlendirmeler penceresinde tek bir kalıcı yükseltme kartı: sadece logo ve fiyat.
## İsim, açıklama ve seviye yalnızca üzerine gelince ipucu (tooltip) olarak görünür.
## Satın alma StatsManager.buy_meta_upgrade üzerinden yapılır.

signal purchased(upgrade: MetaUpgradeData)

@onready var _icon: TextureRect = %Icon
@onready var _buy_button: Button = %BuyButton
@onready var _gold_icon: TextureRect = %GoldIcon
@onready var _cost_label: Label = %CostLabel

var upgrade: MetaUpgradeData = null


func _ready() -> void:
	_buy_button.pressed.connect(_on_buy_pressed)


func setup(upg: MetaUpgradeData) -> void:
	upgrade = upg
	if not is_node_ready():
		await ready
	_icon.texture = upg.get_effective_icon()
	refresh()


func refresh() -> void:
	if upgrade == null or not is_instance_valid(StatsManager):
		return
	var lvl: int = StatsManager.get_meta_level(upgrade.id)
	var cost: int = StatsManager.get_meta_next_cost(upgrade)
	var maxed: bool = cost < 0

	if maxed:
		_cost_label.text = "MAKS"
		_buy_button.disabled = true
	else:
		_cost_label.text = str(cost)
		_buy_button.disabled = not StatsManager.can_buy_meta_upgrade(upgrade)
	_gold_icon.visible = not maxed
	_cost_label.modulate = Color(1, 1, 1, 0.45) if _buy_button.disabled else Color.WHITE
	tooltip_text = _build_tooltip(lvl, maxed)
	_buy_button.tooltip_text = tooltip_text


func _build_tooltip(lvl: int, maxed: bool) -> String:
	var reward: int = int(upgrade.reward_type)
	var effect: String
	if lvl <= 0:
		effect = "Sonraki: %s" % AchievementCatalog.format_reward(reward, upgrade.get_total_value(1))
	elif maxed:
		effect = "Şu an: %s" % AchievementCatalog.format_reward(reward, upgrade.get_total_value(lvl))
	else:
		effect = "%s  →  %s" % [
			AchievementCatalog.format_reward(reward, upgrade.get_total_value(lvl)),
			AchievementCatalog.format_reward(reward, upgrade.get_total_value(lvl + 1)),
		]
	return "%s  (SV. %d/%d)\n%s\n%s" % [upgrade.title, lvl, upgrade.max_level, upgrade.description, effect]


func _on_buy_pressed() -> void:
	if upgrade == null or not is_instance_valid(StatsManager):
		return
	if not StatsManager.buy_meta_upgrade(upgrade):
		return
	if is_instance_valid(AudioManager):
		AudioManager.play_card_land(true)
	pivot_offset = size * 0.5
	scale = Vector2(1.06, 1.06)
	var tw: Tween = create_tween().set_ignore_time_scale(true)
	tw.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	purchased.emit(upgrade)
