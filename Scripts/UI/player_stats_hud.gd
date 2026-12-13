class_name PlayerStatsHUD
extends CanvasLayer

## Sol altta, kontrol edilen karakterin tüm yetenekleri (sahne: Scenes/UI/player_stats_hud.tscn).
## Görsel düzen tamamen sahnede: düğümleri editörde taşıyıp boyutlandırabilir, ikon/yazı tipi/renkleri değiştirebilirsin.
##  - %RegenColumn (HudRegenColumn) : Regeneration seviyesi
##  - %HeartStack (HudHeartStack)   : Can (kafadaki can gibi istiflenen kalpler)
##  - %SwordMeter (HudSwordMeter)   : Hasar
##  - %RecruitValue / %SpeedValue / %CooldownValue / %DodgeValue : yüzdeler
##  - %SpecialRow                   : Sınıf özelliği (Medium kuru kafa, Large kalkan, King taç; Small'da gizli)
## Pivot modunda gizlenir; Q ile asker değiştirildiğinde yenilenip "pop" yapar.

@export_group("Değerler")
## Hız yüzdesi bu hıza göre hesaplanır (bu hız = %100).
@export var speed_reference: float = 5.0
@export_range(0.02, 1.0, 0.01, "suffix:sn") var refresh_interval: float = 0.1
@export_range(0.05, 2.0, 0.05, "suffix:sn") var portrait_refresh_interval: float = 0.25

@export_group("Sınıf İsimleri")
## Sınıf etiketinde sınıf tipine göre gösterilen isim (seviye "LV" ile yanına eklenir).
@export var small_class_name: String = "SKINNY"
@export var medium_class_name: String = "MUSCULAR"
@export var large_class_name: String = "FAT"
@export var king_class_name: String = "KING"

@export_group("Renkler")
@export var negative_value_color: Color = Color(1.0, 0.28, 0.22, 1.0)

@export_group("İkonlar")
@export var cooldown_down_icon: Texture2D = null
@export var cooldown_up_icon: Texture2D = null
@export var medium_special_icon: Texture2D = null
@export var large_special_icon: Texture2D = null
@export var king_special_icon: Texture2D = null

@export_group("Animasyon")
@export_range(1.0, 1.5, 0.01) var swap_pop_scale: float = 1.12
@export_range(0.05, 1.0, 0.01, "suffix:sn") var swap_pop_duration: float = 0.22
@export_range(0.5, 20.0, 0.5) var fade_speed: float = 6.0

@onready var _root: Control = %Root
@onready var _regen: HudRegenColumn = %RegenColumn
@onready var _hearts: HudHeartStack = %HeartStack
@onready var _sword: HudSwordMeter = %SwordMeter
@onready var _recruit_value: Label = %RecruitValue
@onready var _speed_value: Label = %SpeedValue
@onready var _cooldown_icon: TextureRect = %CooldownIcon
@onready var _cooldown_value: Label = %CooldownValue
@onready var _dodge_value: Label = %DodgeValue
@onready var _special_row: Control = %SpecialRow
@onready var _special_icon: TextureRect = %SpecialIcon
@onready var _special_value: Label = %SpecialValue
@onready var _name_label: Label = %NameLabel
@onready var _class_label: Label = %ClassLabel
@onready var _portrait: TextureRect = %Portrait

var _player: Player = null
var _refresh_t: float = 0.0
var _portrait_t: float = 0.0
var _pop_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if cooldown_down_icon == null:
		cooldown_down_icon = HudIcons.icon(HudIcons.REGION_COOLDOWN_DOWN)
	if cooldown_up_icon == null:
		cooldown_up_icon = HudIcons.icon(HudIcons.REGION_COOLDOWN_UP)
	if medium_special_icon == null:
		medium_special_icon = HudIcons.icon(HudIcons.REGION_SKULL)
	if large_special_icon == null:
		large_special_icon = HudIcons.icon(HudIcons.REGION_SHIELD)
	if king_special_icon == null:
		king_special_icon = HudIcons.icon(HudIcons.REGION_CROWN)
	_root.modulate.a = 0.0


func _process(delta: float) -> void:
	_track_player()
	var target_a: float = 1.0 if _should_show() else 0.0
	_root.modulate.a = move_toward(_root.modulate.a, target_a, delta * fade_speed)
	if target_a <= 0.0 and _root.modulate.a <= 0.001:
		return
	_refresh_t -= delta
	_portrait_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = refresh_interval
		var with_portrait: bool = _portrait_t <= 0.0
		if with_portrait:
			_portrait_t = portrait_refresh_interval
		_refresh(with_portrait)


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
	_portrait_t = 0.0
	_refresh_t = 0.0
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_root.pivot_offset = Vector2(0.0, _root.size.y)
	_root.scale = Vector2.ONE * swap_pop_scale
	_pop_tween = create_tween()
	_pop_tween.tween_property(_root, "scale", Vector2.ONE, swap_pop_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _refresh(refresh_portrait: bool) -> void:
	if not is_instance_valid(_player):
		return
	var p: Player = _player
	var stats: UnitStats = p.stats
	var combat: MeleeCombatComponent = p.melee_combat_component
	var health: HealthComponent = p.health_component

	var regen_level: int = ProgressionManager.get_controlled_regen_level() if is_instance_valid(ProgressionManager) else 0
	if _regen.level != regen_level:
		_regen.level = regen_level
	if is_instance_valid(health):
		_hearts.set_health(health.current_hp, health.max_hp)
	_sword.set_damage(stats.get_effective_damage() if stats != null else 0.0)

	var recruit_pct: float = 0.0
	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("get_recruit_chance_for_faction"):
		recruit_pct = float(ProgressionManager.call("get_recruit_chance_for_faction", SquadManager.PLAYER_FACTION_ID)) * 100.0
	_set_pct(_recruit_value, recruit_pct)

	var eff_speed: float = stats.get_effective_move_speed() if stats != null else p.speed
	_set_pct(_speed_value, eff_speed / maxf(0.01, speed_reference) * 100.0)

	var cd_pct: float = 0.0
	if stats != null and stats.attack_cooldown > 0.0:
		cd_pct = (1.0 - stats.get_effective_attack_cooldown() / stats.attack_cooldown) * 100.0
	_set_pct(_cooldown_value, cd_pct)
	_cooldown_icon.texture = cooldown_down_icon if cd_pct >= -0.5 else cooldown_up_icon

	_set_pct(_dodge_value, (combat.dodge_chance if is_instance_valid(combat) else 0.0) * 100.0)

	var profile: UnitClassProfile = p.starting_class_profile
	var lvl: int = p.class_level
	var has_special: bool = false
	if profile != null:
		match profile.class_type:
			UnitClassProfile.UnitClassType.MEDIUM:
				has_special = true
				_special_icon.texture = medium_special_icon
				_set_pct(_special_value, (combat.instant_death_chance if is_instance_valid(combat) else 0.0) * 100.0)
			UnitClassProfile.UnitClassType.LARGE:
				has_special = true
				_special_icon.texture = large_special_icon
				_set_pct(_special_value, (combat.auto_block_chance if is_instance_valid(combat) else 0.0) * 100.0)
			UnitClassProfile.UnitClassType.KING:
				has_special = true
				_special_icon.texture = king_special_icon
				_set_pct(_special_value, profile.get_effective_recruit_chance_bonus(lvl) * 100.0)
		_class_label.text = "%s LV%d" % [_get_class_title(profile), lvl]
	else:
		_class_label.text = ""
	_special_row.visible = has_special
	_name_label.text = p.get_controlled_body_name().to_upper()

	if refresh_portrait:
		_portrait.texture = HudIcons.make_portrait(p)


func _get_class_title(profile: UnitClassProfile) -> String:
	match profile.class_type:
		UnitClassProfile.UnitClassType.SMALL:
			return small_class_name
		UnitClassProfile.UnitClassType.MEDIUM:
			return medium_class_name
		UnitClassProfile.UnitClassType.LARGE:
			return large_class_name
		UnitClassProfile.UnitClassType.KING:
			return king_class_name
	return profile.display_name.to_upper()


func _set_pct(label: Label, v: float) -> void:
	var n: int = int(round(v))
	var text: String = ("-%%%d" % absi(n)) if n < 0 else ("%%%d" % n)
	if label.text != text:
		label.text = text
		# Pozitif değerde sahnedeki Label rengi kullanılır; negatifte kırmızıya döner.
		if not label.has_meta("base_font_color"):
			label.set_meta("base_font_color", label.get_theme_color("font_color"))
		var base: Color = label.get_meta("base_font_color") as Color
		label.add_theme_color_override("font_color", negative_value_color if n < 0 else base)
