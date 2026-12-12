class_name UnitStats
extends Resource

@export_group("Base Combat Stats")
@export var max_hp: float = 100.0
@export var damage: float = 20.0
@export var attack_cooldown: float = 0.8
@export var attack_range: float = 1.8
@export var detection_range: float = 7.0
@export var move_speed: float = 4.2

@export_group("Upgrade Multipliers")
@export var max_hp_multiplier: float = 1.0
@export var flat_max_hp_bonus: float = 0.0
@export var damage_multiplier: float = 1.0
@export var attack_speed_multiplier: float = 1.0
@export var attack_cooldown_multiplier: float = 1.0
@export var move_speed_multiplier: float = 1.0
@export var range_multiplier: float = 1.0


func get_effective_max_hp() -> float:
	return maxf(1.0, max_hp * max_hp_multiplier + flat_max_hp_bonus)


func get_effective_damage() -> float:
	return maxf(0.0, damage * damage_multiplier)


func get_effective_attack_cooldown() -> float:
	return maxf(0.06, (attack_cooldown * maxf(0.15, attack_cooldown_multiplier)) / maxf(0.05, attack_speed_multiplier))


func get_effective_attack_range() -> float:
	return maxf(0.25, attack_range * range_multiplier)


func get_effective_detection_range() -> float:
	return maxf(0.5, detection_range * range_multiplier)


func get_effective_move_speed() -> float:
	return maxf(0.0, move_speed * move_speed_multiplier)


func duplicate_for_runtime() -> UnitStats:
	return duplicate(true) as UnitStats
