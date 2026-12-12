class_name UnitClassRegistry
extends Resource

@export var small_profile: UnitClassProfile = null
@export var medium_profile: UnitClassProfile = null
@export var large_profile: UnitClassProfile = null
@export var king_profile: UnitClassProfile = null

@export_group("Spawn Olasılık Ağırlıkları")
@export var small_weight: float = 0.40
@export var medium_weight: float = 0.30
@export var large_weight: float = 0.20
@export var king_weight: float = 0.10


func get_profile(class_type: UnitClassProfile.UnitClassType) -> UnitClassProfile:
	match class_type:
		UnitClassProfile.UnitClassType.SMALL:
			if small_profile != null:
				return small_profile
			return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.SMALL)
		UnitClassProfile.UnitClassType.MEDIUM:
			if medium_profile != null:
				return medium_profile
			return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.MEDIUM)
		UnitClassProfile.UnitClassType.LARGE:
			if large_profile != null:
				return large_profile
			return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.LARGE)
		UnitClassProfile.UnitClassType.KING:
			if king_profile != null:
				return king_profile
			return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.KING)
	return get_profile(UnitClassProfile.UnitClassType.SMALL)


func pick_random_profile() -> UnitClassProfile:
	var w_small: float = maxf(0.0, small_weight)
	var w_medium: float = maxf(0.0, medium_weight)
	var w_large: float = maxf(0.0, large_weight)
	var w_king: float = maxf(0.0, king_weight)
	var total: float = w_small + w_medium + w_large + w_king

	if total <= 0.0001:
		return get_profile(UnitClassProfile.UnitClassType.SMALL)

	var roll: float = randf() * total
	if roll < w_small:
		return get_profile(UnitClassProfile.UnitClassType.SMALL)
	if roll < w_small + w_medium:
		return get_profile(UnitClassProfile.UnitClassType.MEDIUM)
	if roll < w_small + w_medium + w_large:
		return get_profile(UnitClassProfile.UnitClassType.LARGE)
	return get_profile(UnitClassProfile.UnitClassType.KING)


## Small 5. seviyeye ulaştıktan sonra sunulan 3 gelişmiş sınıf kartı: Medium, Large, King.
func get_evolved_profiles() -> Array[UnitClassProfile]:
	return [
		get_profile(UnitClassProfile.UnitClassType.MEDIUM),
		get_profile(UnitClassProfile.UnitClassType.LARGE),
		get_profile(UnitClassProfile.UnitClassType.KING)
	]


func get_all_profiles() -> Array[UnitClassProfile]:
	return [
		get_profile(UnitClassProfile.UnitClassType.SMALL),
		get_profile(UnitClassProfile.UnitClassType.MEDIUM),
		get_profile(UnitClassProfile.UnitClassType.LARGE),
		get_profile(UnitClassProfile.UnitClassType.KING)
	]


static func create_default() -> UnitClassRegistry:
	var registry := UnitClassRegistry.new()
	registry.small_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.SMALL)
	registry.medium_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.MEDIUM)
	registry.large_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.LARGE)
	registry.king_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.KING)
	return registry
