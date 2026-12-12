class_name UnitClassRegistry
extends Resource

@export var small_profile: UnitClassProfile = null
@export var medium_profile: UnitClassProfile = null
@export var large_profile: UnitClassProfile = null
@export var normal_profile: UnitClassProfile = null

@export_group("Spawn Olasılık Ağırlıkları")
@export var small_weight: float = 0.40
@export var medium_weight: float = 0.35
@export var large_weight: float = 0.25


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
		UnitClassProfile.UnitClassType.NORMAL:
			if normal_profile != null:
				return normal_profile
			return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.NORMAL)
	return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.MEDIUM)


func pick_random_profile() -> UnitClassProfile:
	var w_small: float = maxf(0.0, small_weight)
	var w_medium: float = maxf(0.0, medium_weight)
	var w_large: float = maxf(0.0, large_weight)
	var total: float = w_small + w_medium + w_large

	if total <= 0.0001:
		return get_profile(UnitClassProfile.UnitClassType.MEDIUM)

	var roll: float = randf() * total
	if roll < w_small:
		return get_profile(UnitClassProfile.UnitClassType.SMALL)
	if roll < w_small + w_medium:
		return get_profile(UnitClassProfile.UnitClassType.MEDIUM)
	return get_profile(UnitClassProfile.UnitClassType.LARGE)


func get_all_profiles() -> Array[UnitClassProfile]:
	return [
		get_profile(UnitClassProfile.UnitClassType.SMALL),
		get_profile(UnitClassProfile.UnitClassType.MEDIUM),
		get_profile(UnitClassProfile.UnitClassType.LARGE)
	]


static func create_default() -> UnitClassRegistry:
	var registry := UnitClassRegistry.new()
	registry.small_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.SMALL)
	registry.medium_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.MEDIUM)
	registry.large_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.LARGE)
	registry.normal_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.NORMAL)
	return registry
