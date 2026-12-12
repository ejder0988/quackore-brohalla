@tool
class_name IslandUndersideTheme
extends Resource

## Ada Altı Hacmi (IslandUnderside) için biyom/stil renk ve detay profili.
## Yeni bir biyom oluştururken kod değiştirmeden Inspector'dan özelleştirilebilir.

@export_group("Katman Renkleri (Üstten Derine)")
@export var color_soil_top: Color = Color("#5A3416")
@export var color_soil_mid: Color = Color("#3F2722")
@export var color_stone_deep: Color = Color("#2B1E38")
@export var color_stone_tip: Color = Color("#3B2D4E")
@export var color_stone_accent: Color = Color("#4B3F5E")

@export_group("Kopan Kaya Parçacıkları (EdgeCrumbs)")
@export var crumb_top: Color = Color("#463759")
@export var crumb_side: Color = Color("#30233E")
@export var crumb_bottom: Color = Color("#1E1529")
@export_range(0, 48, 1) var max_edge_crumbs: int = 16

@export_group("Sarkan Sarmaşık / Buz Sarkıtları (HangingVines)")
@export var allow_hanging_vines: bool = true
@export_range(0, 16, 1) var vine_cluster_count: int = 3
@export_range(1, 8, 1) var vines_per_cluster_min: int = 3
@export_range(1, 10, 1) var vines_per_cluster_max: int = 4
@export_range(0.2, 3.0, 0.05) var vine_length_min: float = 0.75
@export_range(0.2, 3.5, 0.05) var vine_length_max: float = 1.45
@export_range(0.4, 2.5, 0.05) var vine_thickness_min: float = 0.85
@export_range(0.4, 2.5, 0.05) var vine_thickness_max: float = 1.20
@export var vine_color_a: Color = Color(0.32, 0.66, 0.28, 1.0)
@export var vine_color_b: Color = Color(0.55, 0.84, 0.34, 1.0)


static func create_preset(preset_id: int) -> IslandUndersideTheme:
	var theme := IslandUndersideTheme.new()
	match preset_id:
		1: # RAINFOREST
			theme.color_soil_top = Color("#3D2716")
			theme.color_soil_mid = Color("#2C3422")
			theme.color_stone_deep = Color("#1D2E2B")
			theme.color_stone_tip = Color("#2A443E")
			theme.color_stone_accent = Color("#3C6252")
			theme.crumb_top = Color("#314E45")
			theme.crumb_side = Color("#223832")
			theme.crumb_bottom = Color("#162622")
			theme.allow_hanging_vines = true
			theme.vine_cluster_count = 6
			theme.vines_per_cluster_min = 4
			theme.vines_per_cluster_max = 5
			theme.vine_length_min = 1.05
			theme.vine_length_max = 1.95
			theme.vine_thickness_min = 0.95
			theme.vine_thickness_max = 1.35
			theme.vine_color_a = Color(0.14, 0.50, 0.26, 1.0)
			theme.vine_color_b = Color(0.38, 0.78, 0.32, 1.0)
		2: # DESERT
			theme.color_soil_top = Color("#C99652")
			theme.color_soil_mid = Color("#A8683C")
			theme.color_stone_deep = Color("#7C4428")
			theme.color_stone_tip = Color("#5E301E")
			theme.color_stone_accent = Color("#BD7B44")
			theme.crumb_top = Color("#BA7540")
			theme.crumb_side = Color("#92522D")
			theme.crumb_bottom = Color("#6A381F")
			theme.allow_hanging_vines = false
			theme.vine_cluster_count = 0
		3: # SNOW
			theme.color_soil_top = Color("#C6D9EA")
			theme.color_soil_mid = Color("#6D829B")
			theme.color_stone_deep = Color("#34465E")
			theme.color_stone_tip = Color("#26354A")
			theme.color_stone_accent = Color("#6BA8CF")
			theme.crumb_top = Color("#7495B5")
			theme.crumb_side = Color("#4C6682")
			theme.crumb_bottom = Color("#31445A")
			theme.allow_hanging_vines = true
			theme.vine_cluster_count = 5
			theme.vines_per_cluster_min = 3
			theme.vines_per_cluster_max = 4
			theme.vine_length_min = 0.55
			theme.vine_length_max = 1.15
			theme.vine_thickness_min = 0.85
			theme.vine_thickness_max = 1.20
			theme.vine_color_a = Color(0.72, 0.90, 1.0, 1.0)
			theme.vine_color_b = Color(0.92, 0.97, 1.0, 1.0)
		_: # 0: GRASSLAND (varsayılan)
			pass
	return theme
