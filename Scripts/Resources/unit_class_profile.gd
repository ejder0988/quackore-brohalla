class_name UnitClassProfile
extends Resource

const MAX_CLASS_LEVEL: int = 5
const SMALLS_SHEET_PATH: String = "res://Sprites/Character/Smalls.png"
const NORMAL_HIT_CLIP_PATH: String = "res://Resources/Animations/normal_man_hit_clip.tres"

enum UnitClassType {
	SMALL,
	MEDIUM,
	LARGE,
	NORMAL,
	SPECIAL
}

@export var class_type: UnitClassType = UnitClassType.MEDIUM
@export var display_name: String = "Medium"
## Sınıf seçim kartında özel önizleme ikonu/portresi göstermek istersen buraya sürükle.
@export var preview_icon: Texture2D = null

@export_group("Vücut Kare İndeksleri (Sırasız)")
@export var frame_indices: Array[int] = []

@export_group("Poz Animasyonları (Varsayılan / Normal)")
## Atanan pozlar tek kare yerine kare kare animasyon olarak oynatılır.
## Normal sınıfı bu alanları kullanır; Small/Medium/Large için seviye verileri önceliklidir.
@export var idle_animation: SpriteAnimationClip = null
@export var punch_animation: SpriteAnimationClip = null
@export var block_animation: SpriteAnimationClip = null
@export var dodge_animation: SpriteAnimationClip = null

@export_group("Seviye Verileri (Max 5 Seviye)")
## Small, Medium ve Large için 1..5 arası seviye animasyonları ve istatistikleri.
@export var levels: Array[ClassLevelData] = []

@export_group("Sınıf Geliştirme Kartları")
## Bu sınıf seçildikten sonra her parlamada süre bitince çıkacak özel geliştirme kartları.
## Inspector üzerinden istediğin gibi kart ekleyebilir, silebilir veya buff/nerf değerlerini değiştirebilirsin.
@export var upgrade_cards: Array[UpgradeCardData] = []

@export_group("Taban Savaş ve Hareket İstatistikleri")
@export var max_hp: float = 3.0
@export var move_speed: float = 4.1
@export var damage: float = 1.25
@export var attack_cooldown: float = 1.15
@export var attack_range: float = 1.9
@export var detection_range: float = 7.5
@export_range(0.0, 0.95, 0.01) var dodge_chance: float = 0.0
## Yalnızca LARGE sınıfı blok yapabilir; diğer sınıflarda bu değer yok sayılır.
@export_range(0.0, 1.0) var auto_block_chance: float = 0.0
@export_range(0.0, 1.0) var knockback_resistance: float = 0.20
@export var knockback_dealt_multiplier: float = 1.0
@export_range(0.0, 1.0) var flee_hp_ratio: float = 0.15
@export var power_weight: float = 1.0

@export_group("Yürüme Zıplama ve İniş Tozu")
@export_range(0.5, 6.0, 0.05) var walk_bounce_frequency: float = 2.6
@export_range(0.04, 0.6, 0.01) var walk_hop_height: float = 0.20
@export_range(1, 32) var dust_amount: int = 6
@export_range(0.2, 3.0, 0.05) var dust_scale_multiplier: float = 1.0
@export_range(0.08, 1.5, 0.02) var dust_lifetime: float = 0.30
@export_range(0.2, 5.0, 0.05) var dust_velocity: float = 1.4
@export_range(0.05, 1.2, 0.02) var dust_emission_radius: float = 0.24
@export var dust_heavy_ring: bool = false


func can_block() -> bool:
	return class_type == UnitClassType.LARGE


func get_max_level() -> int:
	if class_type == UnitClassType.NORMAL:
		return 1
	return MAX_CLASS_LEVEL


func get_level_data(class_level: int) -> ClassLevelData:
	if class_type == UnitClassType.NORMAL or levels.is_empty():
		return null
	var clamped: int = clampi(class_level, 1, MAX_CLASS_LEVEL)
	for entry: ClassLevelData in levels:
		if entry != null and entry.level == clamped:
			return entry
	var idx: int = clampi(clamped - 1, 0, levels.size() - 1)
	return levels[idx]


## Sınıf kuralı uygulanmış (Large değilse 0) otomatik blok şansı.
func get_effective_auto_block_chance(class_level: int = 1) -> float:
	if not can_block():
		return 0.0
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null:
		return clampf(lvl.auto_block_chance, 0.0, 1.0)
	return clampf(auto_block_chance, 0.0, 1.0)


func get_effective_dodge_chance(class_level: int = 1) -> float:
	if class_type == UnitClassType.NORMAL:
		return 0.0
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null:
		return clampf(lvl.dodge_chance, 0.0, 0.95)
	return clampf(dodge_chance, 0.0, 0.95)


func get_idle_clip_for_level(class_level: int = 1) -> SpriteAnimationClip:
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null and lvl.idle_animation != null and lvl.idle_animation.is_valid_clip():
		return lvl.idle_animation
	if idle_animation != null and idle_animation.is_valid_clip():
		return idle_animation
	return null


func get_attack_clips_for_level(class_level: int = 1) -> Array[SpriteAnimationClip]:
	var result: Array[SpriteAnimationClip] = []
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null:
		for clip: SpriteAnimationClip in lvl.attack_animations:
			if clip != null and clip.is_valid_clip():
				result.append(clip)
	if not result.is_empty():
		return result
	if punch_animation != null and punch_animation.is_valid_clip():
		result.append(punch_animation)
	return result


func get_dodge_clip_for_level(class_level: int = 1) -> SpriteAnimationClip:
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null and lvl.dodge_animation != null and lvl.dodge_animation.is_valid_clip():
		return lvl.dodge_animation
	if dodge_animation != null and dodge_animation.is_valid_clip():
		return dodge_animation
	return null


func get_block_clip_for_level(class_level: int = 1) -> SpriteAnimationClip:
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null and lvl.block_animation != null and lvl.block_animation.is_valid_clip():
		return lvl.block_animation
	if block_animation != null and block_animation.is_valid_clip():
		return block_animation
	return null


func pick_random_body_index(body_count: int) -> int:
	var max_idx: int = maxi(0, body_count - 1)
	var valid_indices: Array[int] = []

	for idx: int in frame_indices:
		if idx >= 0 and idx <= max_idx and not valid_indices.has(idx):
			valid_indices.append(idx)

	if not valid_indices.is_empty():
		return valid_indices[randi() % valid_indices.size()]

	# Liste boşsa veya aralık dışıysa güvenli fallback uygula.
	return randi_range(0, max_idx)


func create_unit_stats(class_level: int = 1) -> UnitStats:
	var runtime_stats := UnitStats.new()
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null:
		runtime_stats.max_hp = lvl.max_hp
		runtime_stats.damage = lvl.damage
		runtime_stats.attack_cooldown = lvl.attack_cooldown
		runtime_stats.move_speed = lvl.move_speed
	else:
		runtime_stats.max_hp = max_hp
		runtime_stats.damage = damage
		runtime_stats.attack_cooldown = attack_cooldown
		runtime_stats.move_speed = move_speed
	runtime_stats.attack_range = attack_range
	runtime_stats.detection_range = detection_range
	return runtime_stats


static func build_default_small_levels() -> Array[ClassLevelData]:
	var result: Array[ClassLevelData] = []
	var smalls_sheet: Texture2D = load(SMALLS_SHEET_PATH) as Texture2D
	# Small: 3 canla başlar; her seviyede canı azalır, kaçınma (dodge) şansı artar,
	# çok seri ama düşük hasarlı 2 ayrı vuruş animasyonu oynatır.
	var hp_curve: Array[float] = [3.0, 2.5, 2.0, 1.5, 1.0]
	var dmg_curve: Array[float] = [0.45, 0.50, 0.55, 0.62, 0.70]
	var cd_curve: Array[float] = [0.42, 0.37, 0.32, 0.27, 0.22]
	var spd_curve: Array[float] = [5.2, 5.45, 5.7, 5.95, 6.2]
	var dodge_curve: Array[float] = [0.15, 0.28, 0.42, 0.56, 0.70]
	var row_y: Array[int] = [160, 208, 256, 304, 352]
	var cell := Vector2i(48, 48)

	for i: int in range(MAX_CLASS_LEVEL):
		var data := ClassLevelData.new()
		data.level = i + 1
		data.max_hp = hp_curve[i]
		data.damage = dmg_curve[i]
		data.attack_cooldown = cd_curve[i]
		data.move_speed = spd_curve[i]
		data.dodge_chance = dodge_curve[i]
		data.auto_block_chance = 0.0
		if smalls_sheet != null:
			var y: int = row_y[i]
			data.idle_animation = SpriteAnimationClip.create_region_clip(smalls_sheet, Vector2i(64, y), cell, 1, 12.0, true, true)
			var atk1: SpriteAnimationClip = SpriteAnimationClip.create_region_clip(smalls_sheet, Vector2i(160, y), cell, 2, 14.0, false, true)
			var atk2: SpriteAnimationClip = SpriteAnimationClip.create_region_clip(smalls_sheet, Vector2i(304, y), cell, 2, 14.0, false, true)
			data.attack_animations = [atk1, atk2]
			data.dodge_animation = SpriteAnimationClip.create_region_clip(smalls_sheet, Vector2i(448, y), cell, 1, 12.0, false, true)
		result.append(data)
	return result


static func build_default_medium_levels() -> Array[ClassLevelData]:
	var result: Array[ClassLevelData] = []
	# Medium (Kaslı): Small'a göre daha yavaş ama çok daha sert vurur; canı seviyeyle artar.
	# Animasyonlar hazır olduğunda her seviyenin idle_animation / attack_animations alanlarına eklenecek.
	var hp_curve: Array[float] = [3.0, 3.5, 4.0, 4.5, 5.0]
	var dmg_curve: Array[float] = [1.25, 1.55, 1.90, 2.30, 2.75]
	var cd_curve: Array[float] = [1.15, 1.12, 1.10, 1.08, 1.05]
	var spd_curve: Array[float] = [4.1, 4.15, 4.2, 4.25, 4.3]

	for i: int in range(MAX_CLASS_LEVEL):
		var data := ClassLevelData.new()
		data.level = i + 1
		data.max_hp = hp_curve[i]
		data.damage = dmg_curve[i]
		data.attack_cooldown = cd_curve[i]
		data.move_speed = spd_curve[i]
		data.dodge_chance = 0.0
		data.auto_block_chance = 0.0
		result.append(data)
	return result


static func build_default_large_levels() -> Array[ClassLevelData]:
	var result: Array[ClassLevelData] = []
	# Large (Şişman/Tank): Yüksek can, blok yapabilen tek sınıf, yavaş ve ağır.
	# Animasyonlar hazır olduğunda her seviyenin idle_animation / attack_animations / block_animation alanlarına eklenecek.
	var hp_curve: Array[float] = [3.0, 4.2, 5.5, 7.0, 8.5]
	var dmg_curve: Array[float] = [0.90, 1.05, 1.20, 1.35, 1.55]
	var cd_curve: Array[float] = [1.35, 1.35, 1.35, 1.35, 1.35]
	var spd_curve: Array[float] = [3.2, 3.15, 3.1, 3.05, 3.0]
	var block_curve: Array[float] = [0.30, 0.38, 0.46, 0.54, 0.62]

	for i: int in range(MAX_CLASS_LEVEL):
		var data := ClassLevelData.new()
		data.level = i + 1
		data.max_hp = hp_curve[i]
		data.damage = dmg_curve[i]
		data.attack_cooldown = cd_curve[i]
		data.move_speed = spd_curve[i]
		data.dodge_chance = 0.0
		data.auto_block_chance = block_curve[i]
		result.append(data)
	return result


static func build_default_special_levels() -> Array[ClassLevelData]:
	var result: Array[ClassLevelData] = []
	# 4. Sınıf (Special / Özel): Dengeli ve hızlı, kritik/hız odaklı, tamamen özelleştirilebilir.
	var hp_curve: Array[float] = [3.0, 3.3, 3.6, 4.0, 4.4]
	var dmg_curve: Array[float] = [1.0, 1.2, 1.45, 1.7, 2.0]
	var cd_curve: Array[float] = [0.78, 0.72, 0.66, 0.60, 0.54]
	var spd_curve: Array[float] = [4.7, 4.9, 5.1, 5.3, 5.5]
	var dodge_curve: Array[float] = [0.08, 0.12, 0.16, 0.20, 0.25]

	for i: int in range(MAX_CLASS_LEVEL):
		var data := ClassLevelData.new()
		data.level = i + 1
		data.max_hp = hp_curve[i]
		data.damage = dmg_curve[i]
		data.attack_cooldown = cd_curve[i]
		data.move_speed = spd_curve[i]
		data.dodge_chance = dodge_curve[i]
		data.auto_block_chance = 0.0
		result.append(data)
	return result


static func create_default(p_type: UnitClassType) -> UnitClassProfile:
	var profile := UnitClassProfile.new()
	profile.class_type = p_type
	var default_punch_clip: SpriteAnimationClip = load(NORMAL_HIT_CLIP_PATH) as SpriteAnimationClip
	if default_punch_clip != null:
		profile.punch_animation = default_punch_clip

	match p_type:
		UnitClassType.SMALL:
			profile.display_name = "Small"
			profile.max_hp = 3.0
			profile.move_speed = 5.2
			profile.damage = 0.45
			profile.attack_cooldown = 0.42
			profile.attack_range = 1.75
			profile.detection_range = 8.0
			profile.dodge_chance = 0.15
			profile.auto_block_chance = 0.0
			profile.knockback_resistance = 0.0
			profile.knockback_dealt_multiplier = 0.75
			profile.flee_hp_ratio = 0.40
			profile.power_weight = 0.90
			profile.walk_bounce_frequency = 3.2
			profile.walk_hop_height = 0.22
			profile.dust_amount = 4
			profile.dust_scale_multiplier = 0.75
			profile.dust_lifetime = 0.22
			profile.dust_velocity = 1.0
			profile.dust_emission_radius = 0.18
			profile.dust_heavy_ring = false
			profile.levels = build_default_small_levels()
		UnitClassType.MEDIUM:
			profile.display_name = "Medium"
			profile.max_hp = 3.0
			profile.move_speed = 4.1
			profile.damage = 1.25
			profile.attack_cooldown = 1.15
			profile.attack_range = 1.9
			profile.detection_range = 7.5
			profile.dodge_chance = 0.0
			profile.auto_block_chance = 0.0
			profile.knockback_resistance = 0.25
			profile.knockback_dealt_multiplier = 1.35
			profile.flee_hp_ratio = 0.15
			profile.power_weight = 1.15
			profile.walk_bounce_frequency = 2.6
			profile.walk_hop_height = 0.20
			profile.dust_amount = 6
			profile.dust_scale_multiplier = 1.0
			profile.dust_lifetime = 0.30
			profile.dust_velocity = 1.4
			profile.dust_emission_radius = 0.24
			profile.dust_heavy_ring = false
			profile.levels = build_default_medium_levels()
		UnitClassType.LARGE:
			profile.display_name = "Large"
			profile.max_hp = 3.0
			profile.move_speed = 3.2
			profile.damage = 0.90
			profile.attack_cooldown = 1.35
			profile.attack_range = 1.95
			profile.detection_range = 7.0
			profile.dodge_chance = 0.0
			profile.auto_block_chance = 0.30
			profile.knockback_resistance = 0.65
			profile.knockback_dealt_multiplier = 1.10
			profile.flee_hp_ratio = 0.0
			profile.power_weight = 1.25
			profile.walk_bounce_frequency = 2.05
			profile.walk_hop_height = 0.17
			profile.dust_amount = 11
			profile.dust_scale_multiplier = 1.45
			profile.dust_lifetime = 0.42
			profile.dust_velocity = 1.9
			profile.dust_emission_radius = 0.38
			profile.dust_heavy_ring = true
			profile.levels = build_default_large_levels()
		UnitClassType.NORMAL:
			profile.display_name = "Normal"
			profile.max_hp = 3.0
			profile.move_speed = 4.6
			profile.damage = 1.0
			profile.attack_cooldown = 0.85
			profile.attack_range = 1.95
			profile.detection_range = 7.5
			profile.dodge_chance = 0.0
			profile.auto_block_chance = 0.0
			profile.knockback_resistance = 0.15
			profile.knockback_dealt_multiplier = 1.0
			profile.flee_hp_ratio = 0.15
			profile.power_weight = 1.0
			profile.walk_bounce_frequency = 2.6
			profile.walk_hop_height = 0.20
			profile.dust_amount = 6
			profile.dust_scale_multiplier = 1.0
			profile.dust_lifetime = 0.30
			profile.dust_velocity = 1.4
			profile.dust_emission_radius = 0.24
			profile.dust_heavy_ring = false
		UnitClassType.SPECIAL:
			profile.display_name = "Special"
			profile.max_hp = 3.0
			profile.move_speed = 4.7
			profile.damage = 1.0
			profile.attack_cooldown = 0.78
			profile.attack_range = 2.05
			profile.detection_range = 8.0
			profile.dodge_chance = 0.08
			profile.auto_block_chance = 0.0
			profile.knockback_resistance = 0.15
			profile.knockback_dealt_multiplier = 1.15
			profile.flee_hp_ratio = 0.20
			profile.power_weight = 1.10
			profile.walk_bounce_frequency = 2.8
			profile.walk_hop_height = 0.21
			profile.dust_amount = 6
			profile.dust_scale_multiplier = 1.0
			profile.dust_lifetime = 0.28
			profile.dust_velocity = 1.35
			profile.dust_emission_radius = 0.22
			profile.dust_heavy_ring = false
			profile.levels = build_default_special_levels()

	return profile


func get_upgrade_cards() -> Array[UpgradeCardData]:
	var valid: Array[UpgradeCardData] = []
	for card: UpgradeCardData in upgrade_cards:
		if card != null:
			valid.append(card)
	if not valid.is_empty():
		return valid
	return build_default_upgrade_cards(class_type)


static func build_default_upgrade_cards(p_type: UnitClassType) -> Array[UpgradeCardData]:
	var paths: Array[String] = []
	match p_type:
		UnitClassType.SMALL:
			paths = [
				"res://Resources/Cards/Small/small_glass_phantom.tres",
				"res://Resources/Cards/Small/small_wind_step.tres",
				"res://Resources/Cards/Small/small_rapid_flurry.tres",
				"res://Resources/Cards/Small/small_shadow_blade.tres"
			]
		UnitClassType.MEDIUM:
			paths = [
				"res://Resources/Cards/Medium/medium_berserker_blow.tres",
				"res://Resources/Cards/Medium/medium_brawler_grit.tres",
				"res://Resources/Cards/Medium/medium_heavy_combo.tres",
				"res://Resources/Cards/Medium/medium_iron_reach.tres"
			]
		UnitClassType.LARGE:
			paths = [
				"res://Resources/Cards/Large/large_fortress_guard.tres",
				"res://Resources/Cards/Large/large_titan_body.tres",
				"res://Resources/Cards/Large/large_quake_slam.tres",
				"res://Resources/Cards/Large/large_juggernaut.tres"
			]
		UnitClassType.SPECIAL:
			paths = [
				"res://Resources/Cards/Special/special_crit_surge.tres",
				"res://Resources/Cards/Special/special_swift_strike.tres",
				"res://Resources/Cards/Special/special_vital_flow.tres",
				"res://Resources/Cards/Special/special_reckless_edge.tres"
			]
	var loaded: Array[UpgradeCardData] = []
	for p: String in paths:
		var res: UpgradeCardData = load(p) as UpgradeCardData
		if res != null:
			loaded.append(res)
	return loaded
