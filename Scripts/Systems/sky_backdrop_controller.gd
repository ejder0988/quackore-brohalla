@tool
class_name SkyBackdropController
extends Node3D

## Dış Çevre ve Gökyüzü Derinliği (Floating Island Backdrop) Kontrolcüsü.
## Tek bir modüler düğüm altında Bulut Denizi, 3D Düşük Poligonlu Bulutlar,
## Paralaks Yüzen Adacıklar ve Ana Ada Alt Hacmini (IslandUnderside) yönetir.
## Tüm öğeler sıfır fizik/collision, cast_shadow = Off ve düşük draw call ile çalışır.

enum BiomeTheme {
	GRASSLAND,   ## Varsayılan yeşil ada (game.tscn)
	RAINFOREST,  ## Yağmur ormanı: nemli zümrüt yosun, yoğun sarmaşıklar, tropikal kanopi adacıkları
	DESERT,      ## Çöl: altın kumul üstü, kızıl/hardal kumtaşı katmanlı ada altı, palmiye/kaktüs/mesa adacıkları
	SNOW,        ## Karlı zirveler: karlı çam adacıkları, buzul kayaları, sarkan buz sarkıtları
}

const CLOUD_SEA_SHADER: Shader = preload("res://Shaders/cloud_sea.gdshader")
const BACKDROP_FLOAT_SHADER: Shader = preload("res://Shaders/backdrop_float.gdshader")
const WIND_SWAY_OPAQUE_SHADER: Shader = preload("res://Shaders/wind_sway_opaque.gdshader")

@export_tool_button("Arka Planı Yenile (Rebuild)") var btn_rebuild: Callable = rebuild_all

@export_group("Genel ve Referans")
@export var grid_map_path: NodePath
@export var biome_theme: BiomeTheme = BiomeTheme.GRASSLAND:
	set(value):
		biome_theme = value
		if is_node_ready():
			rebuild_all()
@export var backdrop_enabled: bool = true:
	set(value):
		backdrop_enabled = value
		if is_node_ready():
			_sync_visibility_and_process()

## Açıkken Bulut Denizi renkleri LightingAtmosphere profilinin gökyüzü ve güneş tonlarıyla otomatik uyumlanır.
@export var sync_cloud_colors_with_lighting: bool = true:
	set(value):
		sync_cloud_colors_with_lighting = value
		if is_node_ready():
			_sync_colors_from_lighting()

@export_group("1. Bulut Denizi (Sea of Clouds)")
@export var cloud_sea_enabled: bool = true:
	set(value):
		cloud_sea_enabled = value
		if is_node_ready():
			_sync_visibility_and_process()

@export_range(-32.0, -4.0, 0.5, "suffix:m") var cloud_sea_height: float = -14.5:
	set(value):
		cloud_sea_height = value
		if is_node_ready():
			_apply_cloud_sea_transform_and_params()
			_apply_clouds_3d_height()

@export_range(120.0, 500.0, 10.0, "suffix:m") var cloud_sea_size: float = 280.0:
	set(value):
		cloud_sea_size = value
		if is_node_ready():
			_apply_cloud_sea_transform_and_params()

@export_range(0.0, 0.08, 0.001) var cloud_speed: float = 0.013:
	set(value):
		cloud_speed = value
		if is_node_ready():
			_apply_cloud_sea_transform_and_params()

@export_range(0.1, 1.4, 0.02) var cloud_density: float = 0.78:
	set(value):
		cloud_density = value
		if is_node_ready():
			_apply_cloud_sea_transform_and_params()

@export var cloud_highlight_color: Color = Color("#FFFDF7"):
	set(value):
		cloud_highlight_color = value
		if is_node_ready():
			_apply_cloud_sea_transform_and_params()

@export var cloud_mid_color: Color = Color("#EDF4FC"):
	set(value):
		cloud_mid_color = value
		if is_node_ready():
			_apply_cloud_sea_transform_and_params()

@export var cloud_shadow_color: Color = Color("#BCD5EC"):
	set(value):
		cloud_shadow_color = value
		if is_node_ready():
			_apply_cloud_sea_transform_and_params()

@export_group("2. 3D Düşük Poligonlu Bulutlar (Paralaks)")
@export var clouds_3d_enabled: bool = true:
	set(value):
		clouds_3d_enabled = value
		if is_node_ready():
			_sync_visibility_and_process()

@export_range(0, 32, 1) var clouds_3d_count: int = 14:
	set(value):
		clouds_3d_count = value
		if is_node_ready():
			_rebuild_clouds_3d()

@export_range(1.0, 14.0, 0.25, "suffix:m") var clouds_3d_height_offset: float = 4.8:
	set(value):
		clouds_3d_height_offset = value
		if is_node_ready():
			_apply_clouds_3d_height()

@export_range(0.0, 3.0, 0.05, "suffix:m/s") var clouds_3d_drift_speed: float = 0.48:
	set(value):
		clouds_3d_drift_speed = value
		if is_node_ready():
			_sync_visibility_and_process()

@export var clouds_3d_drift_direction: Vector2 = Vector2(1.0, 0.42)
@export var clouds_3d_seed: int = 707:
	set(value):
		clouds_3d_seed = value
		if is_node_ready():
			_rebuild_clouds_3d()

@export_group("3. Arka Plan Yüzen Adacıklar ve Kayalar")
@export var floating_islets_enabled: bool = true:
	set(value):
		floating_islets_enabled = value
		if is_node_ready():
			_sync_visibility_and_process()

@export_range(0, 24, 1) var islet_count: int = 10:
	set(value):
		islet_count = value
		if is_node_ready():
			_rebuild_floating_islets()

@export_range(4.0, 30.0, 0.5, "suffix:m") var islet_min_radius_margin: float = 8.0:
	set(value):
		islet_min_radius_margin = value
		if is_node_ready():
			_rebuild_floating_islets()

@export_range(10.0, 60.0, 0.5, "suffix:m") var islet_max_radius_margin: float = 25.0:
	set(value):
		islet_max_radius_margin = value
		if is_node_ready():
			_rebuild_floating_islets()

@export_range(-14.0, 6.0, 0.5, "suffix:m") var islet_min_height: float = -6.5:
	set(value):
		islet_min_height = value
		if is_node_ready():
			_rebuild_floating_islets()

@export_range(-4.0, 12.0, 0.5, "suffix:m") var islet_max_height: float = 4.0:
	set(value):
		islet_max_height = value
		if is_node_ready():
			_rebuild_floating_islets()

@export_range(0.0, 3.0, 0.05) var islet_bob_speed: float = 0.72:
	set(value):
		islet_bob_speed = value
		if is_node_ready():
			_apply_islet_shader_params()

@export_range(0.0, 2.0, 0.02, "suffix:m") var islet_bob_amplitude: float = 0.42:
	set(value):
		islet_bob_amplitude = value
		if is_node_ready():
			_apply_islet_shader_params()

@export var islet_seed: int = 2026:
	set(value):
		islet_seed = value
		if is_node_ready():
			_rebuild_floating_islets()

@export_group("4. Ana Ada Alt Hacmi (IslandUnderside)")
@export var underside_enabled: bool = true:
	set(value):
		underside_enabled = value
		if is_node_ready():
			_sync_visibility_and_process()

@export_range(3, 14, 1) var underside_max_depth: int = 8:
	set(value):
		underside_max_depth = value
		if is_node_ready():
			_rebuild_island_underside()

@export var underside_hanging_vines: bool = true:
	set(value):
		underside_hanging_vines = value
		if is_node_ready():
			_rebuild_island_underside()

@export var underside_seed: int = 1337:
	set(value):
		underside_seed = value
		if is_node_ready():
			_rebuild_island_underside()

@onready var _cloud_sea: MeshInstance3D = get_node_or_null("CloudSea")
@onready var _cloud_clusters: MultiMeshInstance3D = get_node_or_null("CloudClusters")
@onready var _floating_islets_root: Node3D = get_node_or_null("FloatingIslets")
@onready var _islets_tree: MultiMeshInstance3D = get_node_or_null("FloatingIslets/IsletsTree")
@onready var _islets_boulder: MultiMeshInstance3D = get_node_or_null("FloatingIslets/IsletsBoulder")
@onready var _islets_spire: MultiMeshInstance3D = get_node_or_null("FloatingIslets/IsletsSpire")
@onready var _islets_shards: MultiMeshInstance3D = get_node_or_null("FloatingIslets/IsletsShards")
@onready var _underside_root: Node3D = get_node_or_null("IslandUnderside")
@onready var _underside_blocks: MultiMeshInstance3D = get_node_or_null("IslandUnderside/UndersideBlocks")
@onready var _hanging_vines: MultiMeshInstance3D = get_node_or_null("IslandUnderside/HangingVines")
@onready var _edge_crumbs: MultiMeshInstance3D = get_node_or_null("IslandUnderside/EdgeCrumbs")

var _island_center: Vector3 = Vector3.ZERO
var _island_radius: float = 16.0
var _cloud_sea_material: ShaderMaterial = null
var _islet_float_material: ShaderMaterial = null
var _crumb_float_material: ShaderMaterial = null
var _cloud_3d_material: StandardMaterial3D = null
var _underside_material: StandardMaterial3D = null
var _vine_material: ShaderMaterial = null

var _cloud_3d_states: Array[Dictionary] = []
var _cloud_drift_wrap_extent: float = 78.0
var _lighting_rig: LightingAtmosphere = null


func _ready() -> void:
	_ensure_shared_materials()
	_connect_lighting_rig()
	rebuild_all()
	_sync_colors_from_lighting()


func _process(delta: float) -> void:
	if _cloud_clusters == null or not _cloud_clusters.visible or _cloud_clusters.multimesh == null:
		return
	if _cloud_3d_states.is_empty() or clouds_3d_drift_speed <= 0.0001:
		return

	var raw_dir: Vector2 = clouds_3d_drift_direction
	var dir_2d: Vector2 = raw_dir.normalized() if raw_dir.length_squared() > 0.0001 else Vector2(1.0, 0.0)
	var step_dist: float = clouds_3d_drift_speed * delta
	var perp_2d := Vector2(-dir_2d.y, dir_2d.x)
	var mm: MultiMesh = _cloud_clusters.multimesh
	var count: int = mini(mm.instance_count, _cloud_3d_states.size())
	var wrap_ext: float = _cloud_drift_wrap_extent

	for i: int in range(count):
		var st: Dictionary = _cloud_3d_states[i]
		var along: float = float(st["along"]) + step_dist * float(st["speed_mult"])
		if along > wrap_ext:
			along -= wrap_ext * 2.0
		st["along"] = along

		var lateral: float = float(st["lateral"])
		var pos_xz: Vector2 = dir_2d * along + perp_2d * lateral
		var y_off: float = float(st["y_off"])

		# Dış kenarlarda ani belirme/kaybolma yerine yumuşak ölçek sönümlemesi
		var edge_ratio: float = absf(along) / maxf(1.0, wrap_ext)
		var fade_scale: float = 1.0 - smoothstep(0.74, 1.0, edge_ratio)
		var base_scale: Vector3 = st["scale"] as Vector3
		var basis: Basis = (st["rot_basis"] as Basis).scaled(base_scale * maxf(0.01, fade_scale))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(pos_xz.x, y_off, pos_xz.y)))


## F3 Debug Paneli için Bulut Denizi + 3D Bulutlar + Yüzen Kayalar katmanını tek tuşla aç/kapat.
func set_sky_backdrop_visible(enabled: bool) -> void:
	backdrop_enabled = enabled


func is_sky_backdrop_visible() -> bool:
	return backdrop_enabled


## F3 Debug Paneli için Ana Ada Alt Hacmi (IslandUnderside) katmanını aç/kapat.
func set_underside_visible(enabled: bool) -> void:
	underside_enabled = enabled


func is_underside_visible() -> bool:
	return underside_enabled


func rebuild_all() -> void:
	if not is_inside_tree():
		return
	_ensure_shared_materials()
	_compute_island_footprint()
	_apply_cloud_sea_transform_and_params()
	_rebuild_clouds_3d()
	_rebuild_floating_islets()
	_rebuild_island_underside()
	_sync_visibility_and_process()


func _sync_visibility_and_process() -> void:
	if _cloud_sea != null:
		_cloud_sea.visible = backdrop_enabled and cloud_sea_enabled
	if _cloud_clusters != null:
		_cloud_clusters.visible = backdrop_enabled and clouds_3d_enabled and clouds_3d_count > 0
	if _floating_islets_root != null:
		_floating_islets_root.visible = backdrop_enabled and floating_islets_enabled and islet_count > 0
	if _underside_root != null:
		_underside_root.visible = underside_enabled

	var needs_drift: bool = (
		backdrop_enabled
		and clouds_3d_enabled
		and clouds_3d_count > 0
		and clouds_3d_drift_speed > 0.0001
		and not _cloud_3d_states.is_empty()
		and not Engine.is_editor_hint()
	)
	set_process(needs_drift)


func _resolve_grid_map() -> GridMap:
	if not grid_map_path.is_empty():
		var target: Node = get_node_or_null(grid_map_path)
		if target is GridMap:
			return target as GridMap
	var parent_node: Node = get_parent()
	if parent_node != null:
		for child: Node in parent_node.get_children():
			if child is GridMap:
				return child as GridMap
	return null


func _connect_lighting_rig() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for child: Node in parent_node.get_children():
		if child is LightingAtmosphere:
			_lighting_rig = child as LightingAtmosphere
			if not _lighting_rig.atmosphere_updated.is_connected(_sync_colors_from_lighting):
				_lighting_rig.atmosphere_updated.connect(_sync_colors_from_lighting)
			break


func _sync_colors_from_lighting() -> void:
	if not sync_cloud_colors_with_lighting:
		_apply_cloud_sea_transform_and_params()
		if _cloud_3d_material != null:
			_cloud_3d_material.albedo_color = Color.WHITE
		if _islet_float_material != null:
			_islet_float_material.set_shader_parameter(&"atmospheric_tint", Color(0.84, 0.91, 0.97, 1.0))
		return
	if not is_instance_valid(_lighting_rig):
		return
	_ensure_shared_materials()
	var horizon: Color = _lighting_rig.sky_horizon_color
	var ground_bot: Color = _lighting_rig.ground_bottom_color
	var sun_col: Color = _lighting_rig.sun_color

	var hi_col: Color = horizon.lerp(sun_col, 0.25).lerp(Color.WHITE, 0.28)
	var mid_col: Color = horizon.lerp(ground_bot, 0.28).lerp(Color.WHITE, 0.14)
	var sh_col: Color = ground_bot.lerp(_lighting_rig.fog_color, 0.35)

	if _cloud_sea_material != null:
		_cloud_sea_material.set_shader_parameter(&"cloud_highlight_color", hi_col)
		_cloud_sea_material.set_shader_parameter(&"cloud_mid_color", mid_col)
		_cloud_sea_material.set_shader_parameter(&"cloud_shadow_color", sh_col)
	if _cloud_3d_material != null:
		_cloud_3d_material.albedo_color = hi_col.lerp(Color.WHITE, 0.35)
	if _islet_float_material != null:
		_islet_float_material.set_shader_parameter(&"atmospheric_tint", _lighting_rig.fog_color)


func _compute_island_footprint() -> void:
	var grid_map: GridMap = _resolve_grid_map()
	if grid_map == null or grid_map.mesh_library == null:
		_island_center = Vector3.ZERO
		_island_radius = 16.0
		return

	var valid_ids: Dictionary = _get_valid_meshlib_ids(grid_map.mesh_library)
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	var found_any: bool = false

	for cell: Vector3i in grid_map.get_used_cells():
		if not valid_ids.has(grid_map.get_cell_item(cell)):
			continue
		var wp: Vector3 = grid_map.to_global(grid_map.map_to_local(cell))
		min_x = minf(min_x, wp.x)
		max_x = maxf(max_x, wp.x)
		min_z = minf(min_z, wp.z)
		max_z = maxf(max_z, wp.z)
		found_any = true

	if not found_any:
		_island_center = Vector3.ZERO
		_island_radius = 16.0
		return

	_island_center = Vector3((min_x + max_x) * 0.5, 0.0, (min_z + max_z) * 0.5)
	var half_x: float = (max_x - min_x) * 0.5 + grid_map.cell_size.x * 0.5
	var half_z: float = (max_z - min_z) * 0.5 + grid_map.cell_size.z * 0.5
	_island_radius = maxf(8.0, sqrt(half_x * half_x + half_z * half_z) * 0.88)


func _get_valid_meshlib_ids(mesh_lib: MeshLibrary) -> Dictionary:
	var valid: Dictionary = {}
	for id: int in mesh_lib.get_item_list():
		if mesh_lib.get_item_mesh(id) != null:
			valid[id] = true
	return valid


func _ensure_shared_materials() -> void:
	# 1. Bulut Denizi materyali (2 adet hafif 128x128 seamless gürültü dokusu)
	if _cloud_sea_material == null:
		if _cloud_sea != null and _cloud_sea.material_override is ShaderMaterial:
			_cloud_sea_material = _cloud_sea.material_override as ShaderMaterial
		else:
			_cloud_sea_material = ShaderMaterial.new()
			_cloud_sea_material.shader = CLOUD_SEA_SHADER
			_cloud_sea_material.set_shader_parameter(&"cloud_noise_a", _make_seamless_noise_tex(101, 0.022, 3))
			_cloud_sea_material.set_shader_parameter(&"cloud_noise_b", _make_seamless_noise_tex(307, 0.036, 2))

	# 2. Yüzen Adacıklar GPU sinüs süzülme materyali
	if _islet_float_material == null:
		_islet_float_material = ShaderMaterial.new()
		_islet_float_material.shader = BACKDROP_FLOAT_SHADER
		_islet_float_material.set_shader_parameter(&"roughness", 0.88)
		_islet_float_material.set_shader_parameter(&"specular", 0.14)
		_islet_float_material.set_shader_parameter(&"atmospheric_tint", Color(0.84, 0.91, 0.97, 1.0))
		_islet_float_material.set_shader_parameter(&"atmospheric_tint_strength", 0.11)

	# 3. Ada altı kopan kaya parçacıkları için daha sakin süzülme materyali
	if _crumb_float_material == null:
		_crumb_float_material = ShaderMaterial.new()
		_crumb_float_material.shader = BACKDROP_FLOAT_SHADER
		_crumb_float_material.set_shader_parameter(&"bob_speed", 0.85)
		_crumb_float_material.set_shader_parameter(&"bob_amplitude", 0.14)
		_crumb_float_material.set_shader_parameter(&"sway_tilt", 0.02)
		_crumb_float_material.set_shader_parameter(&"roughness", 0.92)
		_crumb_float_material.set_shader_parameter(&"specular", 0.10)
		_crumb_float_material.set_shader_parameter(&"atmospheric_tint_strength", 0.03)

	# 4. 3D Düşük Poligonlu Bulut materyali (mat, yumuşak wrap-diffuse)
	if _cloud_3d_material == null:
		_cloud_3d_material = StandardMaterial3D.new()
		_cloud_3d_material.vertex_color_use_as_albedo = true
		_cloud_3d_material.roughness = 0.96
		_cloud_3d_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_cloud_3d_material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		_cloud_3d_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL

	# 5. Ana Ada Alt Hacmi blok materyali
	if _underside_material == null:
		_underside_material = StandardMaterial3D.new()
		_underside_material.vertex_color_use_as_albedo = true
		_underside_material.roughness = 0.92
		_underside_material.metallic = 0.0
		_underside_material.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX

	# 6. Sarkan sarmaşıklar için mevcut global rüzgar shader'ı (üst kök sabit, alt uç sallanır)
	if _vine_material == null:
		_vine_material = ShaderMaterial.new()
		_vine_material.shader = WIND_SWAY_OPAQUE_SHADER
		_vine_material.set_shader_parameter(&"use_global_wind", true)
		_vine_material.set_shader_parameter(&"wind_strength", 0.65)
		_vine_material.set_shader_parameter(&"use_uv_mask", true)
		_vine_material.set_shader_parameter(&"invert_uv_y", true)
		_vine_material.set_shader_parameter(&"sway_bend_power", 1.5)
		_vine_material.set_shader_parameter(&"roughness", 0.88)
		_vine_material.set_shader_parameter(&"specular", 0.10)


func _make_seamless_noise_tex(noise_seed: int, freq: float, octaves: int) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = noise_seed
	noise.frequency = freq
	noise.fractal_octaves = octaves
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.5

	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.seamless_blend_skirt = 0.25
	tex.noise = noise
	return tex


# ==============================================================================
# 1. BULUT DENİZİ (SEA OF CLOUDS)
# ==============================================================================
func _apply_cloud_sea_transform_and_params() -> void:
	if _cloud_sea == null:
		return
	_ensure_shared_materials()

	_cloud_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_sea.layers = 1
	_cloud_sea.extra_cull_margin = 64.0

	var plane: PlaneMesh = _cloud_sea.mesh as PlaneMesh
	if plane == null:
		plane = PlaneMesh.new()
		plane.subdivide_width = 1
		plane.subdivide_depth = 1
		_cloud_sea.mesh = plane
	plane.size = Vector2(cloud_sea_size, cloud_sea_size)

	_cloud_sea.global_position = Vector3(_island_center.x, cloud_sea_height, _island_center.z)
	_cloud_sea.material_override = _cloud_sea_material

	_cloud_sea_material.set_shader_parameter(&"cloud_speed", cloud_speed)
	_cloud_sea_material.set_shader_parameter(&"cloud_density", cloud_density)
	_cloud_sea_material.set_shader_parameter(&"cloud_highlight_color", cloud_highlight_color)
	_cloud_sea_material.set_shader_parameter(&"cloud_mid_color", cloud_mid_color)
	_cloud_sea_material.set_shader_parameter(&"cloud_shadow_color", cloud_shadow_color)


# ==============================================================================
# 2. 3D DÜŞÜK POLİGONLU BULUTLAR (PARALAKS)
# ==============================================================================
func _apply_clouds_3d_height() -> void:
	if _cloud_clusters == null:
		return
	_cloud_clusters.global_position = Vector3(
		_island_center.x,
		cloud_sea_height + clouds_3d_height_offset,
		_island_center.z
	)


func _rebuild_clouds_3d() -> void:
	if _cloud_clusters == null:
		return
	_ensure_shared_materials()
	_apply_clouds_3d_height()

	_cloud_clusters.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_clusters.layers = 1
	_cloud_clusters.extra_cull_margin = 48.0
	_cloud_clusters.material_override = _cloud_3d_material

	_cloud_3d_states.clear()
	if clouds_3d_count <= 0:
		_cloud_clusters.multimesh = null
		_sync_visibility_and_process()
		return

	var cloud_mesh: ArrayMesh = _build_lowpoly_cloud_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cloud_mesh
	mm.instance_count = clouds_3d_count

	var rng := RandomNumberGenerator.new()
	rng.seed = clouds_3d_seed

	var raw_dir: Vector2 = clouds_3d_drift_direction
	var dir_2d: Vector2 = raw_dir.normalized() if raw_dir.length_squared() > 0.0001 else Vector2(1.0, 0.0)
	var perp_2d := Vector2(-dir_2d.y, dir_2d.x)

	_cloud_drift_wrap_extent = maxf(68.0, _island_radius + 54.0)
	var lateral_span: float = _cloud_drift_wrap_extent * 0.85

	for i: int in range(clouds_3d_count):
		# Katmanlı dağılım: 360 derece kamera dönüşünde her yönde dengeli 3D bulut derinliği
		var t_norm: float = (float(i) + rng.randf_range(0.12, 0.88)) / float(clouds_3d_count)
		var along: float = lerpf(-_cloud_drift_wrap_extent * 0.88, _cloud_drift_wrap_extent * 0.88, t_norm)
		var lateral: float = rng.randf_range(-lateral_span, lateral_span)

		# Ana adanın tam göbeğinin hemen altında toplanmayı önle
		var xz_pos: Vector2 = dir_2d * along + perp_2d * lateral
		if xz_pos.length() < _island_radius * 0.95:
			var push_sign: float = 1.0 if lateral >= 0.0 else -1.0
			lateral = push_sign * rng.randf_range(_island_radius * 1.05, lateral_span)
			xz_pos = dir_2d * along + perp_2d * lateral

		var y_off: float = rng.randf_range(-2.2, 2.8)
		var sx: float = rng.randf_range(2.6, 5.4)
		var sy: float = rng.randf_range(1.4, 2.5)
		var sz: float = rng.randf_range(2.0, 4.2)
		var base_scale := Vector3(sx, sy, sz)
		var rot_basis: Basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		var speed_mult: float = rng.randf_range(0.72, 1.32)

		_cloud_3d_states.append({
			"along": along,
			"lateral": lateral,
			"y_off": y_off,
			"scale": base_scale,
			"rot_basis": rot_basis,
			"speed_mult": speed_mult
		})

		var edge_ratio: float = absf(along) / maxf(1.0, _cloud_drift_wrap_extent)
		var fade_scale: float = 1.0 - smoothstep(0.74, 1.0, edge_ratio)
		mm.set_instance_transform(i, Transform3D(rot_basis.scaled(base_scale * maxf(0.01, fade_scale)), Vector3(xz_pos.x, y_off, xz_pos.y)))
		var tint_v: float = rng.randf_range(0.95, 1.03)
		mm.set_instance_color(i, Color(tint_v, tint_v, minf(1.04, tint_v + 0.01), 1.0))

	_cloud_clusters.multimesh = mm
	_sync_visibility_and_process()


# ==============================================================================
# 3. ARKA PLAN YÜZEN ADACIKLAR VE KAYALAR (PARALAKS)
# ==============================================================================
func _apply_islet_shader_params() -> void:
	_ensure_shared_materials()
	if _islet_float_material != null:
		_islet_float_material.set_shader_parameter(&"bob_speed", islet_bob_speed)
		_islet_float_material.set_shader_parameter(&"bob_amplitude", islet_bob_amplitude)


func _rebuild_floating_islets() -> void:
	if _floating_islets_root == null:
		return
	_ensure_shared_materials()
	_apply_islet_shader_params()

	_floating_islets_root.global_position = Vector3(_island_center.x, 0.0, _island_center.z)

	var targets: Array[MultiMeshInstance3D] = [_islets_tree, _islets_boulder, _islets_spire, _islets_shards]
	for mmi: MultiMeshInstance3D in targets:
		if mmi != null:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.layers = 1
			mmi.extra_cull_margin = 12.0
			mmi.material_override = _islet_float_material

	if islet_count <= 0:
		for mmi: MultiMeshInstance3D in targets:
			if mmi != null:
				mmi.multimesh = null
		_sync_visibility_and_process()
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = islet_seed

	var tree_xforms: Array[Transform3D] = []
	var tree_custom: Array[Color] = []
	var boulder_xforms: Array[Transform3D] = []
	var boulder_custom: Array[Color] = []
	var spire_xforms: Array[Transform3D] = []
	var spire_custom: Array[Color] = []
	var shard_xforms: Array[Transform3D] = []
	var shard_custom: Array[Color] = []

	var min_r: float = _island_radius + maxf(4.0, islet_min_radius_margin)
	var max_r: float = maxf(min_r + 3.0, _island_radius + islet_max_radius_margin)
	var lo_y: float = minf(islet_min_height, islet_max_height)
	var hi_y: float = maxf(islet_min_height, islet_max_height)

	# 360 derece çevreyi eşit dilimlere bölerek her açıda dengeli silüet oluştur
	var sector_step: float = TAU / float(islet_count)
	var base_angle_offset: float = rng.randf_range(0.0, TAU)

	for i: int in range(islet_count):
		var angle: float = base_angle_offset + float(i) * sector_step + rng.randf_range(-sector_step * 0.28, sector_step * 0.28)
		# Yakın/orta/uzak katmanları dönüşümlü yerleştirerek güçlü paralaks derinliği ver
		var ring_band: float = fposmod(float(i) * 0.6180339 + rng.randf_range(-0.12, 0.12), 1.0)
		var dist: float = lerpf(min_r, max_r, ring_band)
		var pos_y: float = lerpf(lo_y, hi_y, fposmod(float(i) * 0.381966 + rng.randf_range(0.0, 0.25), 1.0))

		var local_pos := Vector3(cos(angle) * dist, pos_y, sin(angle) * dist)
		var yaw: float = rng.randf_range(0.0, TAU)
		var tilt_x: float = deg_to_rad(rng.randf_range(-4.0, 4.0))
		var tilt_z: float = deg_to_rad(rng.randf_range(-4.0, 4.0))

		# Uzaktaki adacıklar hafifçe daha heybetli görünerek ufku doldurur
		var scale_base: float = lerpf(0.82, 1.38, ring_band) * rng.randf_range(0.88, 1.15)
		var scale_vec := Vector3(scale_base, scale_base * rng.randf_range(0.92, 1.14), scale_base)
		var basis: Basis = Basis.from_euler(Vector3(tilt_x, yaw, tilt_z)).scaled(scale_vec)
		var xform := Transform3D(basis, local_pos)

		var phase_norm: float = rng.randf()
		var amp_mult: float = rng.randf_range(0.70, 1.35)
		var spd_mult: float = rng.randf_range(0.75, 1.25)
		var cdata := Color(phase_norm, amp_mult, spd_mult, 0.0)

		var variant: int = i % 3
		if variant == 0:
			tree_xforms.append(xform)
			tree_custom.append(cdata)
		elif variant == 1:
			boulder_xforms.append(xform)
			boulder_custom.append(cdata)
		else:
			spire_xforms.append(xform)
			spire_custom.append(cdata)

		# Her büyük adacığın yakınına 1-2 minik uydusu/kaya parçası ekle
		var companion_count: int = 2 if (i % 2 == 0) else 1
		for _c: int in range(companion_count):
			var c_ang: float = rng.randf_range(0.0, TAU)
			var c_rad: float = rng.randf_range(2.2, 4.4) * scale_base
			var c_pos := local_pos + Vector3(
				cos(c_ang) * c_rad,
				rng.randf_range(-2.6, 0.4) * scale_base,
				sin(c_ang) * c_rad
			)
			var c_scale: float = rng.randf_range(0.45, 0.95) * scale_base
			var c_basis: Basis = Basis.from_euler(Vector3(
				rng.randf_range(-0.25, 0.25),
				rng.randf_range(0.0, TAU),
				rng.randf_range(-0.25, 0.25)
			)).scaled(Vector3(c_scale, c_scale * rng.randf_range(0.8, 1.3), c_scale))
			shard_xforms.append(Transform3D(c_basis, c_pos))
			shard_custom.append(Color(
				fposmod(phase_norm + rng.randf_range(0.08, 0.35), 1.0),
				amp_mult * rng.randf_range(1.0, 1.45),
				spd_mult * rng.randf_range(0.95, 1.35),
				0.0
			))

	_assign_custom_multimesh(_islets_tree, _build_tree_islet_mesh(), tree_xforms, tree_custom)
	_assign_custom_multimesh(_islets_boulder, _build_boulder_islet_mesh(), boulder_xforms, boulder_custom)
	_assign_custom_multimesh(_islets_spire, _build_spire_islet_mesh(), spire_xforms, spire_custom)
	_assign_custom_multimesh(_islets_shards, _build_shard_mesh(), shard_xforms, shard_custom)
	_sync_visibility_and_process()


func _assign_custom_multimesh(
	target: MultiMeshInstance3D,
	mesh_res: Mesh,
	xforms: Array[Transform3D],
	custom_data: Array[Color]
) -> void:
	if target == null:
		return
	if xforms.is_empty():
		target.multimesh = null
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh_res
	mm.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_custom_data(i, custom_data[i])
	target.multimesh = mm


# ==============================================================================
# 4. ANA ADA ALT HACMİ (ISLAND UNDERSIDE)
# ==============================================================================
func _rebuild_island_underside() -> void:
	if _underside_root == null:
		return
	_ensure_shared_materials()

	if _underside_blocks != null:
		_underside_blocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_underside_blocks.layers = 1
		_underside_blocks.material_override = _underside_material
	if _hanging_vines != null:
		_hanging_vines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hanging_vines.layers = 4
		_hanging_vines.material_override = _vine_material
	if _edge_crumbs != null:
		_edge_crumbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_edge_crumbs.layers = 1
		_edge_crumbs.extra_cull_margin = 4.0
		_edge_crumbs.material_override = _crumb_float_material

	var grid_map: GridMap = _resolve_grid_map()
	var col_min_y: Dictionary = {} # Vector2i -> int
	var cell_size := Vector3.ONE

	if grid_map != null and grid_map.mesh_library != null:
		cell_size = grid_map.cell_size
		var valid_ids: Dictionary = _get_valid_meshlib_ids(grid_map.mesh_library)
		for cell: Vector3i in grid_map.get_used_cells():
			if not valid_ids.has(grid_map.get_cell_item(cell)):
				continue
			var key := Vector2i(cell.x, cell.z)
			if not col_min_y.has(key) or cell.y < int(col_min_y[key]):
				col_min_y[key] = cell.y
	else:
		# Alt sahne tek başına açıldığında önizleme için küçük dairesel taban
		for gx: int in range(-4, 5):
			for gz: int in range(-4, 5):
				if gx * gx + gz * gz <= 18:
					col_min_y[Vector2i(gx, gz)] = -1

	if col_min_y.is_empty():
		if _underside_blocks != null:
			_underside_blocks.multimesh = null
		if _hanging_vines != null:
			_hanging_vines.multimesh = null
		if _edge_crumbs != null:
			_edge_crumbs.multimesh = null
		return

	# 1. Kenar uzaklık haritasını (BFS) hesapla -> içeri doğru kademeli ters piramit / sarkıt
	var edge_dist: Dictionary = {}
	var queue: Array[Vector2i] = []
	var edge_columns: Array[Vector2i] = []
	var cardinal_dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
	]

	for col: Vector2i in col_min_y.keys():
		var is_edge: bool = false
		for d: Vector2i in cardinal_dirs:
			if not col_min_y.has(col + d):
				is_edge = true
				break
		if is_edge:
			edge_dist[col] = 0
			queue.append(col)
			edge_columns.append(col)

	var head: int = 0
	var max_dist: int = 1
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var cur_d: int = int(edge_dist[cur])
		for d: Vector2i in cardinal_dirs:
			var nxt: Vector2i = cur + d
			if col_min_y.has(nxt) and not edge_dist.has(nxt):
				var nd: int = cur_d + 1
				edge_dist[nxt] = nd
				if nd > max_dist:
					max_dist = nd
				queue.append(nxt)

	# 2. Her sütun için organik sarkıt derinliği belirle (deterministic noise)
	var col_depth: Dictionary = {}
	var occupied_voxels: Dictionary = {} # Vector3i -> true (içi dolu küplerin gizli yüzlerini ayıklamak için)
	var max_depth_f: float = float(maxi(2, underside_max_depth))

	for col: Vector2i in col_min_y.keys():
		var dist_i: int = int(edge_dist.get(col, 0))
		var dist_t: float = clampf(float(dist_i) / float(max_dist), 0.0, 1.0)
		var n_macro: float = _hash_wave_2d(float(col.x), float(col.y), underside_seed)
		var n_spire: float = _hash_wave_2d(float(col.x) * 1.9 + 13.7, float(col.y) * 1.9 - 7.3, underside_seed + 91)

		var depth_layers: int = 1
		if dist_i == 0:
			# Ada kenarı: 1-2 blokluk pürüzlü taş/toprak kabuğu
			depth_layers = 2 if n_macro > 0.56 else 1
		else:
			var taper: float = pow(dist_t, 0.82)
			var spire_boost: float = pow(maxf(0.0, n_spire - 0.35) / 0.65, 1.6) * 2.6 * dist_t
			var raw_depth: float = 1.0 + taper * (max_depth_f - 1.0) * lerpf(0.62, 1.18, n_macro) + spire_boost
			depth_layers = clampi(int(round(raw_depth)), 1, underside_max_depth + 2)

		col_depth[col] = depth_layers
		var base_y: int = int(col_min_y[col])
		for step_y: int in range(1, depth_layers + 1):
			occupied_voxels[Vector3i(col.x, base_y - step_y, col.y)] = true

	# 3. Sadece dışarıdan GÖRÜNÜR (açıkta kalan) alt yüzey bloklarını MultiMesh'e ekle (Hollow Shell Optimizasyonu)
	var block_xforms: Array[Transform3D] = []
	var block_colors: Array[Color] = []

	var color_soil_top := Color("#5A3416")
	var color_soil_mid := Color("#3F2722")
	var color_stone_deep := Color("#2B1E38")
	var color_stone_tip := Color("#3B2D4E")
	var color_stone_accent := Color("#4B3F5E")
	if biome_theme == BiomeTheme.RAINFOREST:
		color_soil_top = Color("#3D2716")
		color_soil_mid = Color("#2C3422")
		color_stone_deep = Color("#1D2E2B")
		color_stone_tip = Color("#2A443E")
		color_stone_accent = Color("#3C6252")
	elif biome_theme == BiomeTheme.DESERT:
		color_soil_top = Color("#C99652")
		color_soil_mid = Color("#A8683C")
		color_stone_deep = Color("#7C4428")
		color_stone_tip = Color("#5E301E")
		color_stone_accent = Color("#BD7B44")
	elif biome_theme == BiomeTheme.SNOW:
		color_soil_top = Color("#C6D9EA")
		color_soil_mid = Color("#6D829B")
		color_stone_deep = Color("#34465E")
		color_stone_tip = Color("#26354A")
		color_stone_accent = Color("#6BA8CF")

	var rng := RandomNumberGenerator.new()
	rng.seed = underside_seed + 404

	for v_key: Vector3i in occupied_voxels.keys():
		var exposed: bool = (
			not occupied_voxels.has(Vector3i(v_key.x + 1, v_key.y, v_key.z))
			or not occupied_voxels.has(Vector3i(v_key.x - 1, v_key.y, v_key.z))
			or not occupied_voxels.has(Vector3i(v_key.x, v_key.y, v_key.z + 1))
			or not occupied_voxels.has(Vector3i(v_key.x, v_key.y, v_key.z - 1))
			or not occupied_voxels.has(Vector3i(v_key.x, v_key.y - 1, v_key.z))
		)
		if not exposed:
			continue

		var world_pos: Vector3
		if grid_map != null:
			world_pos = grid_map.to_global(grid_map.map_to_local(v_key))
		else:
			world_pos = Vector3(float(v_key.x) + 0.5, float(v_key.y) + 0.5, float(v_key.z) + 0.5)

		var local_pos: Vector3 = _underside_root.to_local(world_pos)
		block_xforms.append(Transform3D(Basis.IDENTITY.scaled(cell_size), local_pos))

		var col_key := Vector2i(v_key.x, v_key.z)
		var base_y: int = int(col_min_y[col_key])
		var below_idx: int = base_y - v_key.y # 1 = ilk alt katman, büyüdükçe derinleşir
		var depth_t: float = clampf(float(below_idx - 1) / maxf(1.0, max_depth_f - 1.0), 0.0, 1.0)
		var jitter: float = _hash_2d_scalar(v_key.x * 31 + v_key.y * 17, v_key.z * 23, underside_seed)

		var c: Color
		if below_idx == 1:
			c = color_soil_top.lerp(color_soil_mid, jitter * 0.85)
		elif below_idx == 2:
			c = color_soil_mid.lerp(color_stone_deep, 0.45 + jitter * 0.45)
		else:
			c = color_stone_deep.lerp(color_stone_tip, depth_t * 0.75 + jitter * 0.25)
			if jitter > 0.80:
				c = c.lerp(color_stone_accent, 0.45)
		block_colors.append(c)

	if _underside_blocks != null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _build_shaded_unit_cube_mesh()
		mm.instance_count = block_xforms.size()
		for i: int in range(block_xforms.size()):
			mm.set_instance_transform(i, block_xforms[i])
			mm.set_instance_color(i, block_colors[i])
		_underside_blocks.multimesh = mm

	# 4. Ada kenarlarından sarkan stilize sarmaşıklar ve kopan küçük kaya parçacıkları
	_rebuild_underside_edge_details(grid_map, cell_size, col_min_y, col_depth, edge_columns, rng)


func _rebuild_underside_edge_details(
	grid_map: GridMap,
	cell_size: Vector3,
	col_min_y: Dictionary,
	col_depth: Dictionary,
	edge_columns: Array[Vector2i],
	rng: RandomNumberGenerator
) -> void:
	if edge_columns.is_empty():
		if _hanging_vines != null:
			_hanging_vines.multimesh = null
		if _edge_crumbs != null:
			_edge_crumbs.multimesh = null
		return

	# Kenar kolonlarını merkeze göre açısal olarak sıralayıp 3 doğal küme noktası seç
	var edge_entries: Array[Dictionary] = []
	for col: Vector2i in edge_columns:
		var base_y: int = int(col_min_y[col])
		var wp: Vector3 = (
			grid_map.to_global(grid_map.map_to_local(Vector3i(col.x, base_y, col.y)))
			if grid_map != null
			else Vector3(float(col.x) + 0.5, float(base_y) + 0.5, float(col.y) + 0.5)
		)
		var rel := Vector2(wp.x - _island_center.x, wp.z - _island_center.z)
		edge_entries.append({
			"col": col,
			"world_pos": wp,
			"angle": atan2(rel.y, rel.x),
			"outward": rel.normalized() if rel.length_squared() > 0.001 else Vector2(1.0, 0.0)
		})

	edge_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["angle"]) < float(b["angle"]))

	# A) Sarkan Sarmaşıklar / Kar biyomunda buz sarkıtları (çölde kapalı)
	if _hanging_vines != null:
		if not underside_hanging_vines or biome_theme == BiomeTheme.DESERT:
			_hanging_vines.multimesh = null
		else:
			var vine_xforms: Array[Transform3D] = []
			var vine_colors: Array[Color] = []
			var is_rainforest: bool = biome_theme == BiomeTheme.RAINFOREST
			var is_snow: bool = biome_theme == BiomeTheme.SNOW
			var cluster_count: int = 6 if is_rainforest else (5 if is_snow else 3)
			var total_edges: int = edge_entries.size()
			var start_idx: int = rng.randi_range(0, maxi(0, total_edges - 1))

			for c_idx: int in range(cluster_count):
				var anchor_idx: int = (start_idx + int(round(float(c_idx) * float(total_edges) / float(cluster_count)))) % total_edges
				var vines_in_cluster: int = rng.randi_range(4, 5) if is_rainforest else rng.randi_range(3, 4)
				for v_i: int in range(vines_in_cluster):
					var pick_idx: int = posmod(anchor_idx + (v_i - 1) * 2, total_edges)
					var entry: Dictionary = edge_entries[pick_idx]
					var wp: Vector3 = entry["world_pos"] as Vector3
					var out_dir: Vector2 = entry["outward"] as Vector2
					# Bloğun hemen alt-dış kenarına sabitle
					var attach_world := Vector3(
						wp.x + out_dir.x * (cell_size.x * 0.48),
						wp.y - cell_size.y * 0.32,
						wp.z + out_dir.y * (cell_size.z * 0.48)
					)
					var local_p: Vector3 = _underside_root.to_local(attach_world)
					var len_scale: float = (
						rng.randf_range(1.05, 1.95)
						if is_rainforest
						else (rng.randf_range(0.55, 1.15) if is_snow else rng.randf_range(0.75, 1.45))
					)
					var thick_scale: float = rng.randf_range(0.95, 1.35) if is_rainforest else rng.randf_range(0.85, 1.20)
					var basis: Basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(thick_scale, len_scale, thick_scale))
					vine_xforms.append(Transform3D(basis, local_p))
					if is_rainforest:
						vine_colors.append(Color(0.14, 0.50, 0.26, 1.0).lerp(Color(0.38, 0.78, 0.32, 1.0), rng.randf()))
					elif is_snow:
						vine_colors.append(Color(0.72, 0.90, 1.0, 1.0).lerp(Color(0.92, 0.97, 1.0, 1.0), rng.randf()))
					else:
						vine_colors.append(Color(0.32, 0.66, 0.28, 1.0).lerp(Color(0.55, 0.84, 0.34, 1.0), rng.randf()))

			var v_mm := MultiMesh.new()
			v_mm.transform_format = MultiMesh.TRANSFORM_3D
			v_mm.use_colors = true
			v_mm.mesh = _build_hanging_vine_mesh()
			v_mm.instance_count = vine_xforms.size()
			for i: int in range(vine_xforms.size()):
				v_mm.set_instance_transform(i, vine_xforms[i])
				v_mm.set_instance_color(i, vine_colors[i])
			_hanging_vines.multimesh = v_mm

	# B) Ada kenarı ve altından kopup havada süzülen minik kaya parçacıkları
	if _edge_crumbs != null:
		var crumb_xforms: Array[Transform3D] = []
		var crumb_custom: Array[Color] = []
		var crumb_count: int = mini(16, edge_entries.size())
		var step: int = maxi(1, edge_entries.size() / maxi(1, crumb_count))

		for i: int in range(crumb_count):
			var idx: int = (i * step + rng.randi_range(0, step - 1)) % edge_entries.size()
			var entry: Dictionary = edge_entries[idx]
			var col: Vector2i = entry["col"] as Vector2i
			var wp: Vector3 = entry["world_pos"] as Vector3
			var out_dir: Vector2 = entry["outward"] as Vector2
			var col_d: int = int(col_depth.get(col, 1))

			var crumb_world := Vector3(
				wp.x + out_dir.x * rng.randf_range(0.65, 2.2),
				wp.y - float(col_d) * cell_size.y - rng.randf_range(0.7, 2.8),
				wp.z + out_dir.y * rng.randf_range(0.65, 2.2)
			)
			var local_p: Vector3 = _underside_root.to_local(crumb_world)
			var sc: float = rng.randf_range(0.28, 0.62)
			var basis: Basis = Basis.from_euler(Vector3(
				rng.randf_range(-0.35, 0.35),
				rng.randf_range(0.0, TAU),
				rng.randf_range(-0.35, 0.35)
			)).scaled(Vector3(sc, sc * rng.randf_range(0.8, 1.35), sc))
			crumb_xforms.append(Transform3D(basis, local_p))
			crumb_custom.append(Color(rng.randf(), rng.randf_range(0.65, 1.35), rng.randf_range(0.75, 1.25), 0.0))

		_assign_custom_multimesh(_edge_crumbs, _build_shard_mesh(), crumb_xforms, crumb_custom)


# ==============================================================================
# PROSEDÜREL MESH ÜRETİCİLERİ (VOXEL / DÜŞÜK POLİGON)
# ==============================================================================
func _build_shaded_unit_cube_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_voxel_box(
		st,
		Vector3.ZERO,
		Vector3.ONE,
		Color(1.06, 1.05, 1.04, 1.0),
		Color(0.92, 0.91, 0.94, 1.0),
		Color(0.72, 0.70, 0.78, 1.0)
	)
	return st.commit()


func _build_tree_islet_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grass_top := Color("#8CE65C")
	var grass_side := Color("#46B249")
	var grass_bot := Color("#367D3B")
	var dirt_top := Color("#6E3E16")
	var dirt_side := Color("#593014")
	var dirt_bot := Color("#3D2118")
	var rock_top := Color("#3B2B4B")
	var rock_side := Color("#2C2039")
	var rock_bot := Color("#1E1529")

	if biome_theme == BiomeTheme.RAINFOREST:
		grass_top = Color("#3FA64C")
		grass_side = Color("#247A3C")
		grass_bot = Color("#1A5930")
		dirt_top = Color("#4A2F1B")
		dirt_side = Color("#382315")
		dirt_bot = Color("#261812")
		rock_top = Color("#29423B")
		rock_side = Color("#1F332E")
		rock_bot = Color("#152421")
	elif biome_theme == BiomeTheme.DESERT:
		grass_top = Color("#ECC276")
		grass_side = Color("#D6A054")
		grass_bot = Color("#B57E3E")
		dirt_top = Color("#B87640")
		dirt_side = Color("#9A5B32")
		dirt_bot = Color("#7A4326")
		rock_top = Color("#8C4D2D")
		rock_side = Color("#6E3922")
		rock_bot = Color("#502819")
	elif biome_theme == BiomeTheme.SNOW:
		grass_top = Color("#F2F8FF")
		grass_side = Color("#CFE2F4")
		grass_bot = Color("#A2BBD4")
		dirt_top = Color("#6B7F98")
		dirt_side = Color("#52657D")
		dirt_bot = Color("#3A4B63")
		rock_top = Color("#3C506B")
		rock_side = Color("#2C3D54")
		rock_bot = Color("#1F2B3D")

	# 1. Üst tabaka (düzensiz 3x3 + çıkıntı voxel adacık)
	var top_cells: Array[Vector2i] = [
		Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
		Vector2i(-1, 0),  Vector2i(0, 0),  Vector2i(1, 0), Vector2i(2, 0),
		Vector2i(-1, 1),  Vector2i(0, 1),  Vector2i(1, 1),
		Vector2i(0, 2)
	]
	for p: Vector2i in top_cells:
		var h_var: float = 0.08 if (p.x == 0 and p.y == 0) else 0.0
		_add_voxel_box(st, Vector3(p.x * 0.95, 0.25 + h_var, p.y * 0.95), Vector3(0.96, 0.52, 0.96), grass_top, grass_side, grass_bot)
		_add_voxel_box(st, Vector3(p.x * 0.95, -0.32, p.y * 0.95), Vector3(0.94, 0.68, 0.94), dirt_top, dirt_side, dirt_bot)

	# 2. Aşağı daralan kaya gövdesi
	var mid_cells: Array[Vector2i] = [
		Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)
	]
	for p: Vector2i in mid_cells:
		_add_voxel_box(st, Vector3(p.x * 0.88, -1.12, p.y * 0.88), Vector3(0.92, 0.96, 0.92), rock_top, rock_side, rock_bot)

	_add_voxel_box(st, Vector3(0.05, -2.05, 0.1), Vector3(1.35, 1.05, 1.25), rock_top, rock_side, rock_bot)
	_add_voxel_box(st, Vector3(-0.08, -2.95, 0.05), Vector3(0.82, 0.95, 0.82), rock_top, rock_side, rock_bot)
	_add_voxel_box(st, Vector3(0.0, -3.72, 0.0), Vector3(0.45, 0.72, 0.45), rock_top, rock_side, rock_bot)

	# 3. Biyoma özel üst ağaç / palmiye silüeti
	if biome_theme == BiomeTheme.RAINFOREST:
		# Geniş şemsiye kanopili tropikal yağmur ormanı ağacı
		var trunk_top := Color("#634126")
		var trunk_side := Color("#4D301C")
		var trunk_bot := Color("#362013")
		_add_voxel_box(st, Vector3(-0.15, 0.72, -0.10), Vector3(0.68, 0.52, 0.68), trunk_top, trunk_side, trunk_bot)
		_add_voxel_box(st, Vector3(-0.14, 1.65, -0.08), Vector3(0.46, 1.85, 0.46), trunk_top, trunk_side, trunk_bot)
		var c_lo_t := Color("#1E7A44")
		var c_lo_s := Color("#145C36")
		var c_lo_b := Color("#0E4229")
		_add_voxel_box(st, Vector3(-0.10, 2.75, -0.05), Vector3(2.45, 0.68, 2.30), c_lo_t, c_lo_s, c_lo_b)
		var c_hi_t := Color("#4CC450")
		var c_hi_s := Color("#2D9A43")
		var c_hi_b := Color("#1D6E37")
		_add_voxel_box(st, Vector3(-0.18, 3.35, -0.08), Vector3(1.65, 0.58, 1.55), c_hi_t, c_hi_s, c_hi_b)
		_add_voxel_box(st, Vector3(0.55, 2.22, 0.45), Vector3(0.16, 0.65, 0.16), c_hi_s, c_lo_s, c_lo_b)
		_add_voxel_box(st, Vector3(-0.85, 2.15, -0.40), Vector3(0.16, 0.75, 0.16), c_hi_s, c_lo_s, c_lo_b)
	elif biome_theme == BiomeTheme.DESERT:
		# Eğik gövdeli çöl palmiyesi + yan kaktüs
		var p_t := Color("#9E7444")
		var p_s := Color("#7F5A34")
		var p_b := Color("#5E4125")
		_add_voxel_box(st, Vector3(-0.15, 0.90, -0.05), Vector3(0.38, 0.85, 0.38), p_t, p_s, p_b)
		_add_voxel_box(st, Vector3(-0.02, 1.62, 0.04), Vector3(0.32, 0.82, 0.32), p_t, p_s, p_b)
		_add_voxel_box(st, Vector3(0.14, 2.30, 0.12), Vector3(0.28, 0.78, 0.28), p_t, p_s, p_b)
		var f_t := Color("#6BA848")
		var f_s := Color("#4D8236")
		var f_b := Color("#365E28")
		_add_voxel_box(st, Vector3(0.18, 2.82, 0.14), Vector3(0.62, 0.32, 0.62), f_t, f_s, f_b)
		_add_voxel_box(st, Vector3(0.95, 2.66, 0.14), Vector3(1.05, 0.20, 0.38), f_t, f_s, f_b)
		_add_voxel_box(st, Vector3(-0.58, 2.66, 0.14), Vector3(1.05, 0.20, 0.38), f_t, f_s, f_b)
		_add_voxel_box(st, Vector3(0.18, 2.66, 0.92), Vector3(0.38, 0.20, 1.05), f_t, f_s, f_b)
		_add_voxel_box(st, Vector3(0.18, 2.66, -0.62), Vector3(0.38, 0.20, 1.05), f_t, f_s, f_b)
		# Küçük yan saguaro kaktüs
		var c_t := Color("#58964A")
		var c_s := Color("#41753A")
		var c_b := Color("#2F572B")
		_add_voxel_box(st, Vector3(-0.82, 1.02, 0.55), Vector3(0.28, 1.08, 0.28), c_t, c_s, c_b)
		_add_voxel_box(st, Vector3(-1.05, 1.12, 0.55), Vector3(0.22, 0.42, 0.22), c_t, c_s, c_b)
	elif biome_theme == BiomeTheme.SNOW:
		# Kar kaplı çam ağacı (3 katlı ladin)
		var t_t := Color("#6E4F38")
		var t_s := Color("#543A28")
		var t_b := Color("#3B271C")
		_add_voxel_box(st, Vector3(-0.10, 1.02, -0.05), Vector3(0.40, 1.18, 0.40), t_t, t_s, t_b)
		var p_t := Color("#265F4C")
		var p_s := Color("#1B493C")
		var p_b := Color("#12342C")
		var sn_t := Color("#F4F9FF")
		var sn_s := Color("#D2E4F5")
		_add_voxel_box(st, Vector3(-0.10, 1.72, -0.05), Vector3(1.88, 0.58, 1.82), sn_t, p_s, p_b)
		_add_voxel_box(st, Vector3(-0.10, 2.38, -0.05), Vector3(1.38, 0.58, 1.32), sn_t, p_t, p_b)
		_add_voxel_box(st, Vector3(-0.10, 2.98, -0.05), Vector3(0.86, 0.54, 0.86), sn_t, sn_s, p_s)
		_add_voxel_box(st, Vector3(-0.10, 3.44, -0.05), Vector3(0.42, 0.40, 0.42), sn_t, sn_s, p_t)
	else:
		# Stilize voxel ağaç (gövde + 2 katlı yaprak tacı)
		var trunk_top := Color("#7D4E2B")
		var trunk_side := Color("#633B1F")
		var trunk_bot := Color("#472915")
		_add_voxel_box(st, Vector3(-0.15, 1.15, -0.10), Vector3(0.42, 1.45, 0.42), trunk_top, trunk_side, trunk_bot)

		var leaf_lo_top := Color("#52B842")
		var leaf_lo_side := Color("#399235")
		var leaf_lo_bot := Color("#27682A")
		_add_voxel_box(st, Vector3(-0.15, 2.08, -0.10), Vector3(1.68, 0.78, 1.62), leaf_lo_top, leaf_lo_side, leaf_lo_bot)

		var leaf_hi_top := Color("#8CE65B")
		var leaf_hi_side := Color("#5CC746")
		var leaf_hi_bot := Color("#3D9637")
		_add_voxel_box(st, Vector3(-0.10, 2.75, -0.05), Vector3(1.12, 0.68, 1.12), leaf_hi_top, leaf_hi_side, leaf_hi_bot)
		_add_voxel_box(st, Vector3(-0.12, 3.22, -0.08), Vector3(0.56, 0.36, 0.56), leaf_hi_top, leaf_hi_side, leaf_hi_bot)

	return st.commit()


func _build_boulder_islet_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grass_top := Color("#88E058")
	var grass_side := Color("#42AD48")
	var grass_bot := Color("#327839")
	var dirt_top := Color("#6C3D15")
	var dirt_side := Color("#542D14")
	var dirt_bot := Color("#3A2018")
	var rock_top := Color("#3D2E4E")
	var rock_side := Color("#2D213B")
	var rock_bot := Color("#1E152A")
	var b_top := Color("#969DA8")
	var b_side := Color("#747B88")
	var b_bot := Color("#545B68")

	if biome_theme == BiomeTheme.RAINFOREST:
		grass_top = Color("#3A9E49")
		grass_side = Color("#21733A")
		grass_bot = Color("#16522C")
		dirt_top = Color("#482E1B")
		dirt_side = Color("#352215")
		dirt_bot = Color("#241711")
		rock_top = Color("#284039")
		rock_side = Color("#1E312C")
		rock_bot = Color("#14221F")
		b_top = Color("#63786C")
		b_side = Color("#495E54")
		b_bot = Color("#33443D")
	elif biome_theme == BiomeTheme.DESERT:
		grass_top = Color("#E8BC70")
		grass_side = Color("#CF984E")
		grass_bot = Color("#AE773A")
		dirt_top = Color("#B5733E")
		dirt_side = Color("#965830")
		dirt_bot = Color("#743F24")
		rock_top = Color("#8A4B2B")
		rock_side = Color("#6B3720")
		rock_bot = Color("#4E2617")
		b_top = Color("#D99456")
		b_side = Color("#B86E3C")
		b_bot = Color("#8E4F2B")
	elif biome_theme == BiomeTheme.SNOW:
		grass_top = Color("#F0F7FF")
		grass_side = Color("#C9DFF2")
		grass_bot = Color("#9AB6D0")
		dirt_top = Color("#657A93")
		dirt_side = Color("#4E617A")
		dirt_bot = Color("#384860")
		rock_top = Color("#3A4E69")
		rock_side = Color("#2A3B52")
		rock_bot = Color("#1D2A3B")
		b_top = Color("#8CC8EE")
		b_side = Color("#5CA0CE")
		b_bot = Color("#3C739C")

	# 1. Üst zemin ve toprak tabanı
	var top_cells: Array[Vector2i] = [
		Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0),
		Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
		Vector2i(0, -1)
	]
	for p: Vector2i in top_cells:
		_add_voxel_box(st, Vector3(p.x * 0.92, 0.20, p.y * 0.92), Vector3(0.94, 0.48, 0.94), grass_top, grass_side, grass_bot)
		_add_voxel_box(st, Vector3(p.x * 0.92, -0.34, p.y * 0.92), Vector3(0.90, 0.66, 0.90), dirt_top, dirt_side, dirt_bot)

	# 2. Ters konik kaya altı
	_add_voxel_box(st, Vector3(0.0, -1.12, 0.25), Vector3(1.85, 0.95, 1.75), rock_top, rock_side, rock_bot)
	_add_voxel_box(st, Vector3(-0.15, -2.02, 0.30), Vector3(1.18, 0.95, 1.10), rock_top, rock_side, rock_bot)
	_add_voxel_box(st, Vector3(0.05, -2.80, 0.22), Vector3(0.62, 0.78, 0.60), rock_top, rock_side, rock_bot)

	# 3. Üstte biyoma özel kaya / mesa detayı
	if biome_theme == BiomeTheme.DESERT:
		_add_voxel_box(st, Vector3(0.24, 0.88, 0.20), Vector3(1.10, 0.92, 0.96), b_top, b_side, b_bot)
		_add_voxel_box(st, Vector3(0.20, 1.46, 0.18), Vector3(0.76, 0.36, 0.68), grass_top, b_top, b_side)
		_add_voxel_box(st, Vector3(-0.46, 0.64, 0.52), Vector3(0.56, 0.46, 0.52), b_top, b_side, b_bot)
	else:
		_add_voxel_box(st, Vector3(0.28, 0.80, 0.22), Vector3(0.86, 0.76, 0.78), b_top, b_side, b_bot)
		_add_voxel_box(st, Vector3(-0.36, 0.62, 0.52), Vector3(0.52, 0.44, 0.50), b_top, b_side, b_bot)
		_add_voxel_box(st, Vector3(0.28, 1.24, 0.22), Vector3(0.50, 0.16, 0.46), grass_top, grass_side, grass_bot)

	return st.commit()


func _build_spire_islet_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grass_top := Color("#8CE65C")
	var grass_side := Color("#46B249")
	var grass_bot := Color("#367D3B")
	var rock_hi := Color("#4B3B5E")
	var rock_top := Color("#3B2C4C")
	var rock_side := Color("#2B1F38")
	var rock_bot := Color("#1C1426")

	if biome_theme == BiomeTheme.RAINFOREST:
		grass_top = Color("#3FA64C")
		grass_side = Color("#247A3C")
		grass_bot = Color("#1A5930")
		rock_hi = Color("#37594D")
		rock_top = Color("#29443B")
		rock_side = Color("#1D322C")
		rock_bot = Color("#142420")
	elif biome_theme == BiomeTheme.DESERT:
		grass_top = Color("#ECC276")
		grass_side = Color("#D6A054")
		grass_bot = Color("#B57E3E")
		rock_hi = Color("#C98249")
		rock_top = Color("#A86136")
		rock_side = Color("#824426")
		rock_bot = Color("#5C2E1B")
	elif biome_theme == BiomeTheme.SNOW:
		grass_top = Color("#F2F8FF")
		grass_side = Color("#CDE0F2")
		grass_bot = Color("#9EBAD4")
		rock_hi = Color("#6EAED8")
		rock_top = Color("#466482")
		rock_side = Color("#314761")
		rock_bot = Color("#213247")

	# Uzun, keskin silüetli yüzen kaya dikiti
	_add_voxel_box(st, Vector3(0.0, 0.42, 0.0), Vector3(1.55, 0.38, 1.45), grass_top, grass_side, grass_bot)
	if biome_theme == BiomeTheme.DESERT:
		# Üstte kırık kumtaşı dikilitaş ucu
		_add_voxel_box(st, Vector3(0.0, 1.15, 0.0), Vector3(0.56, 1.12, 0.56), grass_top, rock_hi, rock_top)
		_add_voxel_box(st, Vector3(0.0, 1.86, 0.0), Vector3(0.32, 0.34, 0.32), grass_top, grass_side, rock_hi)
	elif biome_theme == BiomeTheme.SNOW:
		# Üstte buzul kristali ucu
		_add_voxel_box(st, Vector3(0.0, 1.18, 0.0), Vector3(0.58, 1.18, 0.58), Color("#B8EBFF"), rock_hi, rock_top)
		_add_voxel_box(st, Vector3(0.0, 1.94, 0.0), Vector3(0.30, 0.42, 0.30), Color("#E6F9FF"), Color("#9CE0FF"), rock_hi)
	_add_voxel_box(st, Vector3(0.0, -0.22, 0.0), Vector3(1.62, 0.96, 1.54), rock_hi, rock_top, rock_bot)
	_add_voxel_box(st, Vector3(0.18, -1.12, -0.10), Vector3(1.32, 0.98, 1.26), rock_top, rock_side, rock_bot)
	_add_voxel_box(st, Vector3(-0.10, -2.08, 0.08), Vector3(0.95, 1.05, 0.92), rock_top, rock_side, rock_bot)
	_add_voxel_box(st, Vector3(0.04, -3.05, 0.0), Vector3(0.58, 1.02, 0.56), rock_top, rock_side, rock_bot)
	_add_voxel_box(st, Vector3(0.0, -3.86, 0.0), Vector3(0.30, 0.72, 0.30), rock_top, rock_side, rock_bot)

	return st.commit()


func _build_shard_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rock_top := Color("#463759")
	var rock_side := Color("#30233E")
	var rock_bot := Color("#1E1529")
	if biome_theme == BiomeTheme.RAINFOREST:
		rock_top = Color("#314E45")
		rock_side = Color("#223832")
		rock_bot = Color("#162622")
	elif biome_theme == BiomeTheme.DESERT:
		rock_top = Color("#BA7540")
		rock_side = Color("#92522D")
		rock_bot = Color("#6A381F")
	elif biome_theme == BiomeTheme.SNOW:
		rock_top = Color("#7495B5")
		rock_side = Color("#4C6682")
		rock_bot = Color("#31445A")
	_add_voxel_box(st, Vector3.ZERO, Vector3(0.72, 0.68, 0.66), rock_top, rock_side, rock_bot)
	_add_voxel_box(st, Vector3(0.14, -0.46, -0.06), Vector3(0.42, 0.44, 0.40), rock_top, rock_side, rock_bot)
	return st.commit()


func _build_hanging_vine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Üst kök UV.y = 0.0 (sabit), alt uç UV.y = 1.0 (wind_sway_opaque invert_uv_y = true ile sallanır)
	var segments: Array[Dictionary] = [
		{"pos": Vector3(0.00, -0.25, 0.00), "size": Vector3(0.16, 0.50, 0.16), "uv0": 0.00, "uv1": 0.22, "c": Color(0.74, 0.84, 0.72, 1.0)},
		{"pos": Vector3(0.04, -0.76, 0.02), "size": Vector3(0.14, 0.54, 0.14), "uv0": 0.22, "uv1": 0.46, "c": Color(0.84, 0.92, 0.80, 1.0)},
		{"pos": Vector3(-0.02, -1.28, -0.02), "size": Vector3(0.13, 0.54, 0.13), "uv0": 0.46, "uv1": 0.72, "c": Color(0.92, 0.98, 0.86, 1.0)},
		{"pos": Vector3(0.03, -1.78, 0.02), "size": Vector3(0.10, 0.48, 0.10), "uv0": 0.72, "uv1": 1.00, "c": Color(1.02, 1.05, 0.94, 1.0)},
		# Küçük yan yaprak çıkıntıları
		{"pos": Vector3(0.14, -0.68, 0.02), "size": Vector3(0.14, 0.14, 0.10), "uv0": 0.35, "uv1": 0.45, "c": Color(0.96, 1.02, 0.88, 1.0)},
		{"pos": Vector3(-0.13, -1.22, -0.02), "size": Vector3(0.14, 0.14, 0.10), "uv0": 0.60, "uv1": 0.72, "c": Color(1.00, 1.04, 0.90, 1.0)}
	]

	for seg: Dictionary in segments:
		var c: Color = seg["c"] as Color
		_add_voxel_box(
			st,
			seg["pos"] as Vector3,
			seg["size"] as Vector3,
			c,
			_scale_rgb(c, 0.92),
			_scale_rgb(c, 0.78),
			float(seg["uv0"]),
			float(seg["uv1"])
		)

	return st.commit()


func _build_lowpoly_cloud_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 5 adet düşük poligonlu yumuşak elipsoid küreden oluşan stilize bulut kümesi (~160 üçgen)
	var puffs: Array[Dictionary] = [
		{"center": Vector3(0.00, 0.12, 0.00),  "radii": Vector3(1.05, 0.68, 0.88)},
		{"center": Vector3(-0.88, -0.04, 0.12), "radii": Vector3(0.76, 0.50, 0.70)},
		{"center": Vector3(0.86, -0.02, -0.08), "radii": Vector3(0.80, 0.54, 0.72)},
		{"center": Vector3(-0.32, 0.24, -0.48), "radii": Vector3(0.68, 0.50, 0.60)},
		{"center": Vector3(0.36, 0.04, 0.52),   "radii": Vector3(0.64, 0.44, 0.58)}
	]

	var top_col := Color("#FFFDF8")
	var bot_col := Color("#D6E7F7")

	for puff: Dictionary in puffs:
		_add_lowpoly_puff(st, puff["center"] as Vector3, puff["radii"] as Vector3, top_col, bot_col)

	return st.commit()


func _add_lowpoly_puff(
	st: SurfaceTool,
	center: Vector3,
	radii: Vector3,
	top_color: Color,
	bottom_color: Color
) -> void:
	# 1 kez bölünmüş oktahedron = 32 üçgen (çok hafif, yumuşak stilize küre)
	var oct_verts: Array[Vector3] = [
		Vector3(0.0, 1.0, 0.0),
		Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -1.0),
		Vector3(0.0, -1.0, 0.0)
	]
	var oct_faces: Array[Vector3i] = [
		Vector3i(0, 1, 2), Vector3i(0, 2, 3), Vector3i(0, 3, 4), Vector3i(0, 4, 1),
		Vector3i(5, 2, 1), Vector3i(5, 3, 2), Vector3i(5, 4, 3), Vector3i(5, 1, 4)
	]

	for f: Vector3i in oct_faces:
		var a: Vector3 = oct_verts[f.x]
		var b: Vector3 = oct_verts[f.y]
		var c: Vector3 = oct_verts[f.z]
		var ab: Vector3 = (a + b).normalized()
		var bc: Vector3 = (b + c).normalized()
		var ca: Vector3 = (c + a).normalized()

		var sub_tris: Array[Array] = [
			[a, ab, ca],
			[ab, b, bc],
			[ca, bc, c],
			[ab, bc, ca]
		]
		for tri: Array in sub_tris:
			var u0: Vector3 = tri[0] as Vector3
			var u1: Vector3 = tri[1] as Vector3
			var u2: Vector3 = tri[2] as Vector3
			var p0: Vector3 = _deform_cloud_point(u0, center, radii)
			var p1: Vector3 = _deform_cloud_point(u1, center, radii)
			var p2: Vector3 = _deform_cloud_point(u2, center, radii)

			var outward_ref: Vector3 = ((u0 + u1 + u2) / 3.0).normalized()
			var c0: Color = bottom_color.lerp(top_color, clampf(u0.y * 0.5 + 0.52, 0.0, 1.0))
			var c1: Color = bottom_color.lerp(top_color, clampf(u1.y * 0.5 + 0.52, 0.0, 1.0))
			var c2: Color = bottom_color.lerp(top_color, clampf(u2.y * 0.5 + 0.52, 0.0, 1.0))
			_add_oriented_tri(st, p0, p1, p2, u0, u1, u2, outward_ref, c0, c1, c2)


func _deform_cloud_point(unit_pt: Vector3, center: Vector3, radii: Vector3) -> Vector3:
	# Bulutların alt yüzeyini hafifçe düzleştirerek çizgi film / diorama bulut silüeti ver
	var y_flat: float = unit_pt.y * (0.55 if unit_pt.y < 0.0 else 1.0)
	return center + Vector3(unit_pt.x * radii.x, y_flat * radii.y, unit_pt.z * radii.z)


func _add_oriented_tri(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3,
	n0: Vector3, n1: Vector3, n2: Vector3,
	outward_ref: Vector3,
	c0: Color, c1: Color, c2: Color
) -> void:
	# Godot CW front-face kuralı: (p2 - p0).cross(p1 - p0) dışa dönük normalle aynı yönde olmalı
	if (p2 - p0).cross(p1 - p0).dot(outward_ref) >= 0.0:
		st.set_normal(n0); st.set_color(c0); st.add_vertex(p0)
		st.set_normal(n1); st.set_color(c1); st.add_vertex(p1)
		st.set_normal(n2); st.set_color(c2); st.add_vertex(p2)
	else:
		st.set_normal(n0); st.set_color(c0); st.add_vertex(p0)
		st.set_normal(n2); st.set_color(c2); st.add_vertex(p2)
		st.set_normal(n1); st.set_color(c1); st.add_vertex(p1)


func _add_voxel_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	col_top: Color,
	col_side: Color,
	col_bottom: Color,
	uv_y_top: float = 0.0,
	uv_y_bottom: float = 1.0
) -> void:
	var h: Vector3 = size * 0.5
	var x0: float = center.x - h.x
	var x1: float = center.x + h.x
	var y0: float = center.y - h.y
	var y1: float = center.y + h.y
	var z0: float = center.z - h.z
	var z1: float = center.z + h.z

	var side_x: Color = _scale_rgb(col_side, 0.94)
	var side_z: Color = _scale_rgb(col_side, 1.02)

	# +Y (Üst)
	_add_oriented_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col_top, uv_y_top, uv_y_top)
	# -Y (Alt)
	_add_oriented_quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, col_bottom, uv_y_bottom, uv_y_bottom)
	# +X (Sağ)
	_add_oriented_quad(st, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.RIGHT, side_x, uv_y_top, uv_y_bottom)
	# -X (Sol)
	_add_oriented_quad(st, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3.LEFT, side_x, uv_y_top, uv_y_bottom)
	# +Z (Ön)
	_add_oriented_quad(st, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.BACK, side_z, uv_y_top, uv_y_bottom)
	# -Z (Arka)
	_add_oriented_quad(st, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3.FORWARD, side_z, uv_y_top, uv_y_bottom)


func _add_oriented_quad(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	normal: Vector3,
	color: Color,
	uv_top: float,
	uv_bot: float
) -> void:
	var u0 := Vector2(0.0, uv_top)
	var u1 := Vector2(1.0, uv_top)
	var u2 := Vector2(1.0, uv_bot)
	var u3 := Vector2(0.0, uv_bot)

	# Godot CW front-face garantisi: (p2 - p0).cross(p1 - p0) dışa bakan normalle aynı yönde olmalı
	if (p2 - p0).cross(p1 - p0).dot(normal) >= 0.0:
		st.set_normal(normal); st.set_color(color)
		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u1); st.add_vertex(p1)
		st.set_uv(u2); st.add_vertex(p2)

		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u2); st.add_vertex(p2)
		st.set_uv(u3); st.add_vertex(p3)
	else:
		st.set_normal(normal); st.set_color(color)
		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u2); st.add_vertex(p2)
		st.set_uv(u1); st.add_vertex(p1)

		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u3); st.add_vertex(p3)
		st.set_uv(u2); st.add_vertex(p2)


func _hash_wave_2d(x: float, z: float, seed_val: int) -> float:
	var s: float = float(seed_val % 997) * 0.173
	var v1: float = sin(x * 0.34 + s) * cos(z * 0.31 - s * 0.7)
	var v2: float = sin((x * 0.67 - z * 0.59) + s * 1.3) * 0.55
	var v3: float = cos((x * 0.21 + z * 0.73) - s * 0.4) * 0.35
	return clampf((v1 + v2 + v3) * 0.32 + 0.5, 0.0, 1.0)


func _scale_rgb(c: Color, factor: float) -> Color:
	return Color(c.r * factor, c.g * factor, c.b * factor, 1.0)


func _hash_2d_scalar(ix: int, iz: int, seed_val: int) -> float:
	var h: int = (ix * 374761393 + iz * 668265263 + seed_val * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 127412617) & 0x7FFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0
