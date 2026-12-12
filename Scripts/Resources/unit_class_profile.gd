class_name UnitClassProfile
extends Resource

enum UnitClassType {
	SKINNY,
	MUSCULAR,
	FAT,
	NORMAL
}

@export var class_type: UnitClassType = UnitClassType.MUSCULAR
@export var display_name: String = "Kaslı"

@export_group("Vücut Kare İndeksleri (Sırasız)")
@export var frame_indices: Array[int] = []

@export_group("Poz Animasyonları (Opsiyonel)")
## Atanan pozlar tek kare yerine kare kare animasyon olarak oynatılır.
@export var idle_animation: SpriteAnimationClip = null
@export var punch_animation: SpriteAnimationClip = null
@export var block_animation: SpriteAnimationClip = null

@export_group("Savaş ve Hareket İstatistikleri")
@export var max_hp: float = 105.0
@export var move_speed: float = 3.9
@export var damage: float = 18.0
@export var attack_cooldown: float = 1.25
@export var attack_range: float = 1.9
@export var detection_range: float = 7.5
## Yalnızca ŞİŞMAN (FAT) sınıfı blok yapabilir; diğer sınıflarda bu değer yok sayılır.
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
	return class_type == UnitClassType.FAT


## Sınıf kuralı uygulanmış (şişman değilse 0) otomatik blok şansı.
func get_effective_auto_block_chance() -> float:
	return auto_block_chance if can_block() else 0.0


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


func create_unit_stats() -> UnitStats:
	var runtime_stats := UnitStats.new()
	runtime_stats.max_hp = max_hp
	runtime_stats.damage = damage
	runtime_stats.attack_cooldown = attack_cooldown
	runtime_stats.attack_range = attack_range
	runtime_stats.detection_range = detection_range
	runtime_stats.move_speed = move_speed
	return runtime_stats


static func create_default(p_type: UnitClassType) -> UnitClassProfile:
	var profile := UnitClassProfile.new()
	profile.class_type = p_type
	var default_punch_clip: SpriteAnimationClip = load("res://Resources/Animations/normal_man_hit_clip.tres") as SpriteAnimationClip
	if default_punch_clip != null:
		profile.punch_animation = default_punch_clip

	match p_type:
		UnitClassType.SKINNY:
			profile.display_name = "Zayıf"
			profile.max_hp = 65.0
			profile.move_speed = 5.0
			profile.damage = 10.0
			profile.attack_cooldown = 1.05
			profile.attack_range = 1.75
			profile.detection_range = 8.0
			profile.auto_block_chance = 0.0
			profile.knockback_resistance = 0.0
			profile.knockback_dealt_multiplier = 0.85
			profile.flee_hp_ratio = 0.45
			profile.power_weight = 0.85
			profile.walk_bounce_frequency = 3.2
			profile.walk_hop_height = 0.22
			profile.dust_amount = 4
			profile.dust_scale_multiplier = 0.75
			profile.dust_lifetime = 0.22
			profile.dust_velocity = 1.0
			profile.dust_emission_radius = 0.18
			profile.dust_heavy_ring = false
		UnitClassType.MUSCULAR:
			profile.display_name = "Kaslı"
			profile.max_hp = 105.0
			profile.move_speed = 3.9
			profile.damage = 18.0
			profile.attack_cooldown = 1.25
			profile.attack_range = 1.9
			profile.detection_range = 7.5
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
		UnitClassType.FAT:
			profile.display_name = "Şişman"
			profile.max_hp = 175.0
			profile.move_speed = 2.9
			profile.damage = 13.0
			profile.attack_cooldown = 1.45
			profile.attack_range = 1.95
			profile.detection_range = 7.0
			profile.auto_block_chance = 0.40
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
		UnitClassType.NORMAL:
			profile.display_name = "Normal"
			profile.max_hp = 120.0
			profile.move_speed = 4.6
			profile.damage = 16.0
			profile.attack_cooldown = 0.85
			profile.attack_range = 1.95
			profile.detection_range = 7.5
			profile.auto_block_chance = 0.0
			profile.knockback_resistance = 0.15
			profile.knockback_dealt_multiplier = 1.0
			profile.flee_hp_ratio = 0.15
			profile.power_weight = 1.1
			profile.walk_bounce_frequency = 2.6
			profile.walk_hop_height = 0.20
			profile.dust_amount = 6
			profile.dust_scale_multiplier = 1.0
			profile.dust_lifetime = 0.30
			profile.dust_velocity = 1.4
			profile.dust_emission_radius = 0.24
			profile.dust_heavy_ring = false

	return profile
