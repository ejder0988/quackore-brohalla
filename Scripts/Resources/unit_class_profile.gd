class_name UnitClassProfile
extends Resource

const MAX_CLASS_LEVEL: int = 5
const TREE_SHEET_PATH: String = "res://Sprites/TREECHaseprite V1.png"
const NORMAL_HIT_CLIP_PATH: String = "res://Resources/Animations/normal_man_hit_clip.tres"

enum UnitClassType {
	SMALL,
	MEDIUM,
	LARGE,
	KING
}

@export var class_type: UnitClassType = UnitClassType.SMALL
@export var display_name: String = "Small"
## Sınıf seçim kartında özel önizleme ikonu/portresi göstermek istersen buraya sürükle.
@export var preview_icon: Texture2D = null

@export_group("Vücut Kare İndeksleri (Sırasız)")
@export var frame_indices: Array[int] = []

@export_group("Poz Animasyonları (Varsayılan)")
## Atanan pozlar tek kare yerine kare kare animasyon olarak oynatılır.
## Small/Medium/Large/King için seviye verileri önceliklidir.
@export var idle_animation: SpriteAnimationClip = null
@export var punch_animation: SpriteAnimationClip = null
@export var block_animation: SpriteAnimationClip = null
@export var recruit_animation: SpriteAnimationClip = null

@export_group("Seviye Verileri (Max 5 Seviye)")
## Small, Medium, Large ve King için 1..5 arası seviye animasyonları ve istatistikleri.
@export var levels: Array[ClassLevelData] = []

@export_group("Build Kartları (Sınıfa Özgü)")
## Bu sınıf için parlamada çıkacak sabit Build kartları (class_stat_pool boşsa kullanılır).
@export var upgrade_cards: Array[UpgradeCardData] = []
## Doldurulursa bu sınıf için Build kartları bu stat havuzundan dinamik olarak üretilir.
@export var class_stat_pool: Array[CardStatRollEntry] = []
## Doldurulursa bu sınıf için özel buff/nerf tarif yüzdelikleri kullanılır (boşsa ProgressionManager.build_card_recipes kullanılır).
@export var class_card_recipes: Array[CardRecipeRule] = []

@export_group("Taban Savaş ve Hareket İstatistikleri")
@export var max_hp: float = 3.0
@export var move_speed: float = 4.1
@export var damage: float = 1.25
@export var attack_cooldown: float = 1.15
@export var attack_range: float = 1.9
@export var detection_range: float = 7.5
@export_range(0.0, 0.95, 0.01) var dodge_chance: float = 0.0
## Yalnızca LARGE sınıfı blok yapabilir; diğer sınıflarda bu değer yok sayılır.
@export_range(0.0, 1.0, 0.01) var auto_block_chance: float = 0.0
## Medium sınıfı için vuruşta anında öldürme (Instant Death) şansı.
@export_range(0.0, 1.0, 0.01) var instant_death_chance: float = 0.0
## King sınıfı için safına katma (Recruit) olasılık bonusu (0.75..1.0 = %100'e kadar).
@export_range(0.0, 1.0, 0.01) var recruit_chance_bonus: float = 0.0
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

@export_group("Sınıf Vuruş Sesleri")
## Bu sınıftan biri isabet ettirdiğinde çalan özel vuruş sesleri (örn. Kaslı için "hard hit").
## Boşsa normal vuruş sesleri çalar.
@export var class_hit_sounds: Array[AudioStream] = []
## Normal vuruş ses gücüne eklenen ekstra güç (dB).
@export_range(-12.0, 24.0, 0.5) var class_hit_volume_boost_db: float = 0.0
## Her vuruşta ses seviyesinin rastgele değişme miktarı (dB) — her vuruş farklı gelsin.
@export_range(0.0, 12.0, 0.25) var class_hit_gain_variation_db: float = 4.0
## Her vuruşta pitch'in rastgele değişme miktarı.
@export_range(0.0, 0.4, 0.01) var class_hit_pitch_variation: float = 0.08


func can_block() -> bool:
	return class_type == UnitClassType.LARGE


func get_max_level() -> int:
	return MAX_CLASS_LEVEL


func get_level_data(class_level: int) -> ClassLevelData:
	if levels.is_empty():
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
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null:
		return clampf(lvl.dodge_chance, 0.0, 0.95)
	return clampf(dodge_chance, 0.0, 0.95)


func get_effective_instant_death_chance(class_level: int = 1) -> float:
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null and lvl.instant_death_chance > 0.0:
		return clampf(lvl.instant_death_chance, 0.0, 1.0)
	return clampf(instant_death_chance, 0.0, 1.0)


func get_effective_recruit_chance_bonus(class_level: int = 1) -> float:
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null and lvl.recruit_chance_bonus > 0.0:
		return clampf(lvl.recruit_chance_bonus, 0.0, 1.0)
	return clampf(recruit_chance_bonus, 0.0, 1.0)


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


func get_block_clip_for_level(class_level: int = 1) -> SpriteAnimationClip:
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null and lvl.block_animation != null and lvl.block_animation.is_valid_clip():
		return lvl.block_animation
	if block_animation != null and block_animation.is_valid_clip():
		return block_animation
	return null


func get_instant_death_clip_for_level(class_level: int = 1) -> SpriteAnimationClip:
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null and lvl.instant_death_animation != null and lvl.instant_death_animation.is_valid_clip():
		return lvl.instant_death_animation
	return null


func get_recruit_clip_for_level(class_level: int = 1) -> SpriteAnimationClip:
	var lvl: ClassLevelData = get_level_data(class_level)
	if lvl != null and lvl.recruit_animation != null and lvl.recruit_animation.is_valid_clip():
		return lvl.recruit_animation
	if recruit_animation != null and recruit_animation.is_valid_clip():
		return recruit_animation
	return null


func pick_random_body_index(body_count: int) -> int:
	var max_idx: int = maxi(0, body_count - 1)
	var valid_indices: Array[int] = []

	for idx: int in frame_indices:
		if idx >= 0 and idx <= max_idx and not valid_indices.has(idx):
			valid_indices.append(idx)

	if not valid_indices.is_empty():
		return valid_indices[randi() % valid_indices.size()]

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
	var sheet: Texture2D = load(TREE_SHEET_PATH) as Texture2D
	# Small (Normal): TREECHaseprite V1.png üst blok (satır 1..5), idle + 2 attack (2'şer frame).
	var hp_curve: Array[float] = [3.0, 3.0, 3.0, 3.5, 4.0]
	var dmg_curve: Array[float] = [0.65, 0.72, 0.80, 0.90, 1.00]
	var cd_curve: Array[float] = [0.50, 0.44, 0.38, 0.32, 0.26]
	var spd_curve: Array[float] = [5.0, 5.25, 5.5, 5.75, 6.0]
	var dodge_curve: Array[float] = [0.10, 0.18, 0.26, 0.34, 0.42]
	var row_y: Array[int] = [96, 144, 192, 240, 320]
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
		if sheet != null:
			var y: int = row_y[i]
			data.idle_animation = SpriteAnimationClip.create_region_clip(sheet, Vector2i(336, y), cell, 1, 12.0, true, true)
			var atk1: SpriteAnimationClip = SpriteAnimationClip.create_region_clip(sheet, Vector2i(384, y), cell, 2, 14.0, false, true)
			var atk2: SpriteAnimationClip = SpriteAnimationClip.create_region_clip(sheet, Vector2i(480, y), cell, 2, 14.0, false, true)
			data.attack_animations = [atk1, atk2]
			data.recruit_animation = SpriteAnimationClip.create_region_clip(sheet, Vector2i(576, y), cell, 1, 10.0, false, true)
		result.append(data)
	return result


static func build_default_medium_levels() -> Array[ClassLevelData]:
	var result: Array[ClassLevelData] = []
	var sheet: Texture2D = load(TREE_SHEET_PATH) as Texture2D
	# Medium (Kaslı): sağ alt blok (M), idle + 1 attack (4 frame) + instant death (sonra eklenecek).
	var hp_curve: Array[float] = [4.0, 4.0, 5.0, 5.0, 6.0]
	var dmg_curve: Array[float] = [1.25, 1.50, 1.80, 2.15, 2.50]
	var cd_curve: Array[float] = [1.15, 1.12, 1.08, 1.04, 1.00]
	var spd_curve: Array[float] = [4.2, 4.25, 4.3, 4.35, 4.4]
	var instadeath_curve: Array[float] = [0.15, 0.22, 0.30, 0.38, 0.48]
	var dodge_curve: Array[float] = [0.05, 0.06, 0.07, 0.08, 0.10]
	var row_y: Array[int] = [416, 464, 512, 560, 608]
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
		data.instant_death_chance = instadeath_curve[i]
		if sheet != null:
			var y: int = row_y[i]
			var atk_y: int = row_y[mini(i, 1)] # Lv.3..5 saldırı çizilene kadar Lv.2 saldırısı fallback
			data.idle_animation = SpriteAnimationClip.create_region_clip(sheet, Vector2i(704, y), cell, 1, 12.0, true, true)
			var atk1: SpriteAnimationClip = SpriteAnimationClip.create_region_clip(sheet, Vector2i(754, atk_y), cell, 4, 14.0, false, true)
			data.attack_animations = [atk1]
		result.append(data)
	return result


static func build_default_large_levels() -> Array[ClassLevelData]:
	var result: Array[ClassLevelData] = []
	var sheet: Texture2D = load(TREE_SHEET_PATH) as Texture2D
	# Large (Şişman/Tank): sol alt blok (B), idle + 1 attack (3 frame) + block.
	var hp_curve: Array[float] = [5.0, 6.0, 7.0, 8.0, 9.0]
	var dmg_curve: Array[float] = [1.0, 1.15, 1.30, 1.45, 1.65]
	var cd_curve: Array[float] = [1.35, 1.35, 1.35, 1.35, 1.35]
	var spd_curve: Array[float] = [3.2, 3.15, 3.1, 3.05, 3.0]
	var block_curve: Array[float] = [0.35, 0.45, 0.55, 0.65, 0.75]
	var dodge_curve: Array[float] = [0.03, 0.04, 0.05, 0.06, 0.07]
	var row_y: Array[int] = [416, 464, 512, 560, 608]
	var cell := Vector2i(48, 48)

	for i: int in range(MAX_CLASS_LEVEL):
		var data := ClassLevelData.new()
		data.level = i + 1
		data.max_hp = hp_curve[i]
		data.damage = dmg_curve[i]
		data.attack_cooldown = cd_curve[i]
		data.move_speed = spd_curve[i]
		data.dodge_chance = dodge_curve[i]
		data.auto_block_chance = block_curve[i]
		if sheet != null:
			var y: int = row_y[i]
			data.idle_animation = SpriteAnimationClip.create_region_clip(sheet, Vector2i(48, y), cell, 1, 12.0, true, true)
			var atk1: SpriteAnimationClip = SpriteAnimationClip.create_region_clip(sheet, Vector2i(96, y), cell, 3, 12.0, false, true)
			data.attack_animations = [atk1]
			data.block_animation = SpriteAnimationClip.create_region_clip(sheet, Vector2i(240, y), cell, 1, 12.0, true, true)
		result.append(data)
	return result


static func build_default_king_levels() -> Array[ClassLevelData]:
	var result: Array[ClassLevelData] = []
	var sheet: Texture2D = load(TREE_SHEET_PATH) as Texture2D
	# King (Kral): alt orta blok (K), idle + 2 attack (2'şer frame) + 100% recruit.
	var hp_curve: Array[float] = [3.0, 3.0, 4.0, 4.0, 5.0]
	var dmg_curve: Array[float] = [0.85, 0.95, 1.05, 1.15, 1.25]
	var cd_curve: Array[float] = [1.25, 1.22, 1.20, 1.18, 1.15]
	var spd_curve: Array[float] = [3.6, 3.6, 3.65, 3.7, 3.75]
	var recruit_curve: Array[float] = [0.75, 0.85, 0.92, 0.96, 1.00]
	var dodge_curve: Array[float] = [0.05, 0.06, 0.07, 0.08, 0.10]
	var row_y: Array[int] = [416, 464, 512, 560, 608]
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
		data.recruit_chance_bonus = recruit_curve[i]
		if sheet != null:
			var y: int = row_y[i]
			data.idle_animation = SpriteAnimationClip.create_region_clip(sheet, Vector2i(336, y), cell, 1, 12.0, true, true)
			var atk1: SpriteAnimationClip = SpriteAnimationClip.create_region_clip(sheet, Vector2i(384, y), cell, 2, 14.0, false, true)
			var atk2: SpriteAnimationClip = SpriteAnimationClip.create_region_clip(sheet, Vector2i(480, y), cell, 2, 14.0, false, true)
			data.attack_animations = [atk1, atk2]
			data.recruit_animation = SpriteAnimationClip.create_region_clip(sheet, Vector2i(576, y), cell, 1, 10.0, false, true)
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
			profile.move_speed = 5.0
			profile.damage = 0.65
			profile.attack_cooldown = 0.50
			profile.attack_range = 1.75
			profile.detection_range = 8.0
			profile.dodge_chance = 0.10
			profile.auto_block_chance = 0.0
			profile.instant_death_chance = 0.0
			profile.recruit_chance_bonus = 0.0
			profile.knockback_resistance = 0.0
			profile.knockback_dealt_multiplier = 0.80
			profile.flee_hp_ratio = 0.35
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
			profile.max_hp = 4.0
			profile.move_speed = 4.2
			profile.damage = 1.25
			profile.attack_cooldown = 1.15
			profile.attack_range = 1.95
			profile.detection_range = 7.5
			profile.dodge_chance = 0.05
			profile.auto_block_chance = 0.0
			profile.instant_death_chance = 0.15
			profile.recruit_chance_bonus = 0.0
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
			profile.max_hp = 5.0
			profile.move_speed = 3.2
			profile.damage = 1.0
			profile.attack_cooldown = 1.35
			profile.attack_range = 1.95
			profile.detection_range = 7.0
			profile.dodge_chance = 0.03
			profile.auto_block_chance = 0.35
			profile.instant_death_chance = 0.0
			profile.recruit_chance_bonus = 0.0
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
		UnitClassType.KING:
			profile.display_name = "King"
			profile.max_hp = 3.0
			profile.move_speed = 3.6
			profile.damage = 0.85
			profile.attack_cooldown = 1.25
			profile.attack_range = 2.05
			profile.detection_range = 8.2
			profile.dodge_chance = 0.05
			profile.auto_block_chance = 0.0
			profile.instant_death_chance = 0.0
			profile.recruit_chance_bonus = 0.75
			profile.knockback_resistance = 0.15
			profile.knockback_dealt_multiplier = 1.05
			profile.flee_hp_ratio = 0.20
			profile.power_weight = 1.20
			profile.walk_bounce_frequency = 2.35
			profile.walk_hop_height = 0.19
			profile.dust_amount = 6
			profile.dust_scale_multiplier = 1.0
			profile.dust_lifetime = 0.28
			profile.dust_velocity = 1.35
			profile.dust_emission_radius = 0.22
			profile.dust_heavy_ring = false
			profile.levels = build_default_king_levels()

	return profile


func get_upgrade_cards() -> Array[UpgradeCardData]:
	var valid: Array[UpgradeCardData] = []
	for card: UpgradeCardData in upgrade_cards:
		if card != null:
			valid.append(card)
	return valid
