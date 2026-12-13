class_name SquadCard
extends PanelContainer

## Ordu listesindeki tek kart (sahne: Scenes/UI/squad_card.tscn): portre, isim, can barı, sınıf/seviye.
## Görünümü sahnede değiştirebilirsin.

## İsim rengi oyuncu fraksiyon rengini kullansın mı (kapalıysa sahnedeki Label rengi kalır).
@export var tint_name_with_faction: bool = true

@onready var _portrait: TextureRect = %Portrait
@onready var _name_label: Label = %NameLabel
@onready var _class_label: Label = %ClassLabel
@onready var _hp_back: Control = %HpBack
@onready var _hp_fill: Control = %HpFill

var unit: Node3D = null


func bind(p_unit: Node3D) -> void:
	unit = p_unit
	if tint_name_with_faction:
		_name_label.add_theme_color_override("font_color", HudIcons.readable_color(HudIcons.faction_color(SquadManager.PLAYER_FACTION_ID)))
	refresh(true)


func refresh(full: bool) -> void:
	if not is_instance_valid(unit):
		return
	var h: HealthComponent = SquadManager.get_unit_health(unit)
	var ratio: float = h.get_health_ratio() if h != null else 0.0
	_hp_fill.size = Vector2(_hp_back.size.x * ratio, _hp_back.size.y)
	if not full:
		return
	_portrait.texture = HudIcons.make_portrait(unit)
	_name_label.text = UnitNameGenerator.get_display_name(unit)
	var profile: UnitClassProfile = unit.call("get_class_profile") as UnitClassProfile if unit.has_method("get_class_profile") else null
	var lvl: int = int(unit.call("get_class_level")) if unit.has_method("get_class_level") else 1
	_class_label.text = ("%s LV%d" % [profile.display_name.to_upper(), lvl]) if profile != null else ""
