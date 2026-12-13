class_name KillFeedRow
extends HBoxContainer

## Kill feed'deki tek satır (sahne: Scenes/UI/kill_feed_row.tscn). Düzeni sahnede değiştirebilirsin.
## [%VictimPortrait] %VictimName [%DeathIcon] %ByLabel [%KillerPortrait] %KillerName

## Normal ölüm ikonu (mezar taşı).
@export var death_icon: Texture2D = null
## Fraksiyon lideri ölünce gösterilen ikon (kuru kafa).
@export var leader_death_icon: Texture2D = null
## Portreler fraksiyon rengine bu oranla boyanır (0 = boyama yok, 1 = tam renk).
@export_range(0.0, 1.0, 0.05) var portrait_tint_strength: float = 0.85

@export_group("Oyuncu Öldürmesi")
## Oyuncunun kendi öldürdüğü satırların arka plan kutusu (boşsa kodda varsayılan oluşturulur).
@export var player_kill_style: StyleBoxFlat = null
## Oyuncu öldürmesinde yazı boyutu (normal satırlar sahnedeki boyutu kullanır).
@export_range(8, 48, 1) var player_kill_font_size: int = 22
## Oyuncu öldürmesinde portre boyutu.
@export_range(16.0, 64.0, 1.0) var player_kill_portrait_size: float = 36.0
## Arka plan kutusunun içerikten taşma payı (piksel).
@export var player_kill_bg_padding: Vector2 = Vector2(10.0, 3.0)

var _is_player_kill: bool = false

@onready var _victim_portrait: TextureRect = %VictimPortrait
@onready var _victim_name: Label = %VictimName
@onready var _death_icon: TextureRect = %DeathIcon
@onready var _killer_frame: Control = %KillerFrame
@onready var _killer_portrait: TextureRect = %KillerPortrait
@onready var _killer_name: Label = %KillerName


## victim_color/killer_color portreleri boyar; isim renkleri victim_name_color/killer_name_color'dan gelir.
func setup(victim: Node, victim_color: Color, killer: Node, killer_color: Color, _was_recruited: bool, was_leader: bool,
		victim_name_color: Color = Color.RED, killer_name_color: Color = Color.WHITE) -> void:
	_victim_portrait.texture = HudIcons.make_portrait(victim)
	_victim_portrait.modulate = Color.WHITE.lerp(victim_color, portrait_tint_strength)
	_victim_name.text = UnitNameGenerator.get_display_name(victim)
	_victim_name.add_theme_color_override("font_color", victim_name_color)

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
	_killer_name.add_theme_color_override("font_color", killer_name_color)


## Oyuncunun kendi öldürmesi: büyük yazı/portre ve altın çerçeveli arka plan.
func set_player_kill(enabled: bool) -> void:
	_is_player_kill = enabled
	if enabled:
		if player_kill_style == null:
			player_kill_style = StyleBoxFlat.new()
			player_kill_style.bg_color = Color(0.32, 0.22, 0.04, 0.82)
			player_kill_style.border_color = Color(1.0, 0.82, 0.24, 1.0)
			player_kill_style.set_border_width_all(2)
			player_kill_style.set_corner_radius_all(4)
			player_kill_style.shadow_color = Color(0.0, 0.0, 0.0, 0.4)
			player_kill_style.shadow_size = 4
		for lbl: Label in [_victim_name, %ByLabel as Label, _killer_name]:
			lbl.add_theme_font_size_override("font_size", player_kill_font_size)
		for tr: TextureRect in [_victim_portrait, _killer_portrait]:
			tr.custom_minimum_size = Vector2.ONE * player_kill_portrait_size
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN and _is_player_kill:
		queue_redraw()


func _draw() -> void:
	if not _is_player_kill or player_kill_style == null:
		return
	# Satır tüm genişliği kaplar ama içerik sağa yaslı; kutuyu yalnızca görünür içeriğe çiz.
	var min_x: float = INF
	var max_x: float = -INF
	for c: Node in get_children():
		var ctrl: Control = c as Control
		if ctrl == null or not ctrl.visible:
			continue
		min_x = minf(min_x, ctrl.position.x)
		max_x = maxf(max_x, ctrl.position.x + ctrl.size.x)
	if min_x > max_x:
		return
	var rect := Rect2(
		Vector2(min_x - player_kill_bg_padding.x, -player_kill_bg_padding.y),
		Vector2(max_x - min_x + player_kill_bg_padding.x * 2.0, size.y + player_kill_bg_padding.y * 2.0)
	)
	draw_style_box(player_kill_style, rect)
