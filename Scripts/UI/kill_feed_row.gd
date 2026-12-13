class_name KillFeedRow
extends HBoxContainer

## Kill feed'deki tek satır (sahne: Scenes/UI/kill_feed_row.tscn). Düzeni sahnede değiştirebilirsin.
## [%VictimPortrait] %VictimName [%DeathIcon] %ByLabel [%KillerPortrait] %KillerName [%RecruitIcon]

## Normal ölüm ikonu (mezar taşı).
@export var death_icon: Texture2D = null
## Fraksiyon lideri ölünce gösterilen ikon (kuru kafa).
@export var leader_death_icon: Texture2D = null
## Portreler fraksiyon rengine bu oranla boyanır (0 = boyama yok, 1 = tam renk).
@export_range(0.0, 1.0, 0.05) var portrait_tint_strength: float = 0.85

@onready var _victim_portrait: TextureRect = %VictimPortrait
@onready var _victim_name: Label = %VictimName
@onready var _death_icon: TextureRect = %DeathIcon
@onready var _killer_frame: Control = %KillerFrame
@onready var _killer_portrait: TextureRect = %KillerPortrait
@onready var _killer_name: Label = %KillerName
@onready var _recruit_icon: TextureRect = %RecruitIcon


func setup(victim: Node, victim_color: Color, killer: Node, killer_color: Color, was_recruited: bool, was_leader: bool) -> void:
	_victim_portrait.texture = HudIcons.make_portrait(victim)
	_victim_portrait.modulate = Color.WHITE.lerp(victim_color, portrait_tint_strength)
	_victim_name.text = UnitNameGenerator.get_display_name(victim)
	_victim_name.add_theme_color_override("font_color", victim_color)

	var dicon: Texture2D = leader_death_icon if was_leader else death_icon
	if dicon == null:
		dicon = HudIcons.icon(HudIcons.REGION_SKULL if was_leader else HudIcons.REGION_TOMBSTONE)
	_death_icon.texture = dicon

	var has_killer: bool = is_instance_valid(killer)
	_killer_frame.visible = has_killer
	if has_killer:
		_killer_portrait.texture = HudIcons.make_portrait(killer)
		_killer_portrait.modulate = Color.WHITE.lerp(killer_color, portrait_tint_strength)
	_killer_name.text = UnitNameGenerator.get_display_name(killer) if has_killer else "???"
	_killer_name.add_theme_color_override("font_color", killer_color)
	_recruit_icon.visible = was_recruited
