class_name UnitClassRegistry
extends Resource

@export var skinny_profile: UnitClassProfile = null
@export var muscular_profile: UnitClassProfile = null
@export var fat_profile: UnitClassProfile = null
@export var normal_profile: UnitClassProfile = null

@export_group("Spawn Olasılık Ağırlıkları")
@export var skinny_weight: float = 0.40
@export var muscular_weight: float = 0.35
@export var fat_weight: float = 0.25


func get_profile(class_type: UnitClassProfile.UnitClassType) -> UnitClassProfile:
	match class_type:
		UnitClassProfile.UnitClassType.SKINNY:
			if skinny_profile != null:
				return skinny_profile
			return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.SKINNY)
		UnitClassProfile.UnitClassType.MUSCULAR:
			if muscular_profile != null:
				return muscular_profile
			return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.MUSCULAR)
		UnitClassProfile.UnitClassType.FAT:
			if fat_profile != null:
				return fat_profile
			return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.FAT)
		UnitClassProfile.UnitClassType.NORMAL:
			if normal_profile != null:
				return normal_profile
			return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.NORMAL)
	return UnitClassProfile.create_default(UnitClassProfile.UnitClassType.MUSCULAR)


func pick_random_profile() -> UnitClassProfile:
	var w_skinny: float = maxf(0.0, skinny_weight)
	var w_muscular: float = maxf(0.0, muscular_weight)
	var w_fat: float = maxf(0.0, fat_weight)
	var total: float = w_skinny + w_muscular + w_fat

	if total <= 0.0001:
		return get_profile(UnitClassProfile.UnitClassType.MUSCULAR)

	var roll: float = randf() * total
	if roll < w_skinny:
		return get_profile(UnitClassProfile.UnitClassType.SKINNY)
	if roll < w_skinny + w_muscular:
		return get_profile(UnitClassProfile.UnitClassType.MUSCULAR)
	return get_profile(UnitClassProfile.UnitClassType.FAT)


func get_all_profiles() -> Array[UnitClassProfile]:
	return [
		get_profile(UnitClassProfile.UnitClassType.SKINNY),
		get_profile(UnitClassProfile.UnitClassType.MUSCULAR),
		get_profile(UnitClassProfile.UnitClassType.FAT)
	]


static func create_default() -> UnitClassRegistry:
	var registry := UnitClassRegistry.new()
	registry.skinny_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.SKINNY)
	registry.muscular_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.MUSCULAR)
	registry.fat_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.FAT)
	registry.normal_profile = UnitClassProfile.create_default(UnitClassProfile.UnitClassType.NORMAL)
	return registry
