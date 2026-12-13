class_name UnitProfilePanel
extends Control

## Tek bir askerin profil/detay paneli (sahne: Scenes/UI/unit_profile_panel.tscn).
## PlayerStatsHUD takımdaki her asker için bundan bir tane üretir, ölçekleyip sağa doğru dizer.
## Görsel düzen tamamen sahnede: düğümleri editörde taşıyıp boyutlandırabilirsin.
##  - %RegenColumn (HudRegenColumn) : Regeneration seviyesi
##  - %HeartStack (HudHeartStack)   : Can
##  - %SwordMeter (HudSwordMeter)   : Hasar (yumruk)
##  - %RecruitValue / %SpeedValue / %CooldownValue / %DodgeValue : yüzdeler
##  - %SpecialIcon / %SpecialValue  : Sınıf özelliği (Medium kuru kafa, Large kalkan, King taç; Small'da gizli)

@export_group("Değerler")
## Hız yüzdesi bu hıza göre hesaplanır (bu hız = %100).
@export var speed_reference: float = 5.0

@export_group("Yerleşim")
## Panelin görünen alanı (panel koordinatlarında). Boyutu 0 ise çocuk düğümlerden otomatik hesaplanır.
## HUD sıralamada genişlik ve hizalama için bunu kullanır.
@export var visual_rect: Rect2 = Rect2()

@export_group("Sınıf İsimleri")
## Sınıf etiketinde sınıf tipine göre gösterilen isim (seviye "LV" ile yanına eklenir).
@export var small_class_name: String = "SKINNY"
@export var medium_class_name: String = "MUSCULAR"
@export var large_class_name: String = "FAT"
@export var king_class_name: String = "KING"

@export_group("Renkler")
@export var negative_value_color: Color = Color(0.62, 0.66, 0.78, 1.0)

@export_group("İkonlar")
@export var cooldown_down_icon: Texture2D = null
@export var cooldown_up_icon: Texture2D = null
@export var medium_special_icon: Texture2D = null
@export var large_special_icon: Texture2D = null
@export var king_special_icon: Texture2D = null

@onready var _regen: HudRegenColumn = %RegenColumn
@onready var _hearts: HudHeartStack = %HeartStack
@onready var _sword: HudSwordMeter = %SwordMeter
@onready var _recruit_value: Label = %RecruitValue
@onready var _speed_value: Label = %SpeedValue
@onready var _cooldown_icon: TextureRect = %CooldownIcon
@onready var _cooldown_value: Label = %CooldownValue
@onready var _dodge_value: Label = %DodgeValue
@onready var _special_icon: TextureRect = %SpecialIcon
@onready var _special_value: Label = %SpecialValue
## İsteğe bağlı: sahnede %NameLabel yoksa isim gösterilmez.
@onready var _name_label: Label = get_node_or_null("%NameLabel") as Label
@onready var _class_label: Label = %ClassLabel
@onready var _portrait: TextureRect = %Portrait

## Panelin gösterdiği beden (Player ya da Unit).
var body: Node3D = null
## HUD'un yerleşim animasyonu için kullandığı değerler.
var layout_scale: float = 0.0
var pop_mul: float = 1.0
var removing: bool = false
var placed: bool = false
## Panelin sol-alt noktasının HUD kökündeki konumu.
var layout_pos: Vector2 = Vector2.ZERO

## Odak (en büyük panel) tespiti için: hasar (yumruk) ve anlık can hariç gösterilen değerlerin imzası.
var focus_signature: String = ""
var current_hp: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	if visual_rect.size.x <= 0.0 or visual_rect.size.y <= 0.0:
		visual_rect = _compute_children_rect()


func _compute_children_rect() -> Rect2:
	var r: Rect2 = Rect2()
	var first: bool = true
	for c: Node in get_children():
		var ctrl: Control = c as Control
		if ctrl == null:
			continue
		var cr: Rect2 = Rect2(ctrl.position, ctrl.size)
		r = cr if first else r.merge(cr)
		first = false
	return r if not first else Rect2(Vector2.ZERO, size)


func bind(p_body: Node3D) -> void:
	body = p_body


func is_body_valid() -> bool:
	return is_instance_valid(body) and not body.is_queued_for_deletion()


func refresh(refresh_portrait: bool) -> void:
	if not is_body_valid():
		return
	var b: Node3D = body
	var is_player: bool = b is Player
	var stats: UnitStats = b.get("stats") as UnitStats
	var combat: MeleeCombatComponent = b.get("melee_combat_component") as MeleeCombatComponent
	var health: HealthComponent = b.get("health_component") as HealthComponent
	var build: UnitBuild = (b.call("get_build") as UnitBuild) if b.has_method("get_build") else null
	var profile: UnitClassProfile = (b.call("get_class_profile") as UnitClassProfile) if b.has_method("get_class_profile") else null
	var lvl: int = int(b.call("get_class_level")) if b.has_method("get_class_level") else 1

	var regen_level: int = 0
	if is_instance_valid(ProgressionManager):
		regen_level = ProgressionManager.get_unit_regen_level(build, is_player)
	if _regen.level != regen_level:
		_regen.level = regen_level

	var max_hp: float = 0.0
	if is_instance_valid(health):
		current_hp = health.current_hp
		max_hp = health.max_hp
		_hearts.set_health(health.current_hp, health.max_hp)
	_sword.set_damage(stats.get_effective_damage() if stats != null else 0.0)

	var recruit_pct: float = 0.0
	if is_instance_valid(ProgressionManager):
		recruit_pct = ProgressionManager.get_recruit_chance_for_faction(SquadManager.PLAYER_FACTION_ID, b) * 100.0
	var recruit_n: int = _set_pct(_recruit_value, recruit_pct)

	var eff_speed: float = stats.get_effective_move_speed() if stats != null else 0.0
	var speed_n: int = _set_pct(_speed_value, eff_speed / maxf(0.01, speed_reference) * 100.0)

	var cd_pct: float = 0.0
	if stats != null and stats.attack_cooldown > 0.0:
		cd_pct = (1.0 - stats.get_effective_attack_cooldown() / stats.attack_cooldown) * 100.0
	var cd_n: int = _set_pct(_cooldown_value, cd_pct)
	_cooldown_icon.texture = cooldown_down_icon if cd_pct >= -0.5 else cooldown_up_icon

	var dodge_n: int = _set_pct(_dodge_value, (combat.dodge_chance if is_instance_valid(combat) else 0.0) * 100.0)

	var has_special: bool = false
	var special_n: int = 0
	if profile != null:
		match profile.class_type:
			UnitClassProfile.UnitClassType.MEDIUM:
				has_special = true
				_special_icon.texture = medium_special_icon
				special_n = _set_pct(_special_value, (combat.instant_death_chance if is_instance_valid(combat) else 0.0) * 100.0)
			UnitClassProfile.UnitClassType.LARGE:
				has_special = true
				_special_icon.texture = large_special_icon
				special_n = _set_pct(_special_value, (combat.auto_block_chance if is_instance_valid(combat) else 0.0) * 100.0)
			UnitClassProfile.UnitClassType.KING:
				has_special = true
				_special_icon.texture = king_special_icon
				special_n = _set_pct(_special_value, profile.get_effective_recruit_chance_bonus(lvl) * 100.0)
		_class_label.text = "LV%d" % lvl
	else:
		_class_label.text = ""
	_special_icon.visible = has_special
	_special_value.visible = has_special
	if _name_label != null:
		_name_label.text = _get_body_name(b).to_upper()

	focus_signature = "%s|%d|%.2f|%d|%d|%d|%d|%d|%d" % [
		_class_label.text, regen_level, max_hp, recruit_n, speed_n, cd_n, dodge_n, special_n, int(has_special)]

	if refresh_portrait:
		_portrait.texture = HudIcons.make_portrait(b)


func _get_body_name(b: Node3D) -> String:
	if b is Player:
		return (b as Player).get_controlled_body_name()
	return UnitNameGenerator.get_display_name(b)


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


func _set_pct(label: Label, v: float) -> int:
	var n: int = int(round(v))
	var text: String = ("-%%%d" % absi(n)) if n < 0 else ("%%%d" % n)
	if label.text != text:
		label.text = text
		# Pozitif değerde sahnedeki Label rengi kullanılır; negatifte kırmızıya döner.
		if not label.has_meta("base_font_color"):
			label.set_meta("base_font_color", label.get_theme_color("font_color"))
		var base: Color = label.get_meta("base_font_color") as Color
		label.add_theme_color_override("font_color", negative_value_color if n < 0 else base)
	return n
