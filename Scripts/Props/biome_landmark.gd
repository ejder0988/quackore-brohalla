@tool
class_name BiomeLandmarkProp
extends Node3D

## Biyomlara özel stilize düşük poligonlu / voxel çevre yapıları (ağaç, palmiye, kaktüs,
## antik kalıntı sütunu, dikilitaş, kumtaşı mesa kayası).
## Paylaşımlı mesh/materyal önbelleği ve isteğe bağlı rüzgar salınımı ile yüksek performanslıdır.

enum LandmarkType {
	RAINFOREST_TREE,
	RAINFOREST_RUIN_PILLAR,
	DESERT_PALM,
	DESERT_SAGUARO,
	DESERT_OBELISK,
	DESERT_MESA_ROCK,
	GRASSLAND_OAK_TREE,
	GRASSLAND_BOULDER,
	GRASSLAND_STANDING_STONE,
	SNOW_PINE_TREE,
	SNOW_ICE_SPIRE,
	SNOW_RUNE_PILLAR
}

const WIND_SHADER_OPAQUE: Shader = preload("res://Shaders/wind_sway_opaque.gdshader")

static var _mesh_cache: Dictionary = {}
static var _solid_material: StandardMaterial3D = null
static var _foliage_wind_material: ShaderMaterial = null

## Kapatıldığında veya bu sahnenin içine kendi özel 3D modelinizi (MeshInstance3D vb.)
## eklediğinizde prosedürel blok mesh üretilmez; çarpışma ve ot dışlama korunur.
@export var use_procedural_mesh: bool = true:
	set(value):
		use_procedural_mesh = value
		if is_node_ready():
			_rebuild_visual()

@export var landmark_type: LandmarkType = LandmarkType.RAINFOREST_TREE:
	set(value):
		landmark_type = value
		if is_node_ready():
			_rebuild_visual()

@export_range(0.4, 2.5, 0.05) var visual_scale: float = 1.0:
	set(value):
		visual_scale = value
		if is_node_ready():
			_rebuild_visual()

@export var cast_shadows: bool = true:
	set(value):
		cast_shadows = value
		if is_node_ready():
			_rebuild_visual()

@export var add_collision: bool = false:
	set(value):
		add_collision = value
		if is_node_ready():
			_rebuild_visual()

@export_range(0.2, 2.5, 0.05) var collision_radius: float = 0.45

var _root_holder: Node3D = null


func _ready() -> void:
	add_to_group("scatter_exclusion")
	if not has_meta("exclusion_radius"):
		set_meta("exclusion_radius", 1.35 * visual_scale)
	_rebuild_visual()


func _rebuild_visual() -> void:
	if _root_holder != null and is_instance_valid(_root_holder):
		_root_holder.queue_free()
		_root_holder = null

	_ensure_materials()
	set_meta("exclusion_radius", 1.35 * visual_scale)

	_root_holder = Node3D.new()
	_root_holder.name = "LandmarkVisual"
	_root_holder.scale = Vector3.ONE * visual_scale
	add_child(_root_holder)

	var shadow_setting: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	var build_procedural: bool = use_procedural_mesh and not _has_custom_visual_children()
	if build_procedural:
		var solid_mesh: ArrayMesh = _get_or_build_mesh(landmark_type, false)
		if solid_mesh != null and solid_mesh.get_surface_count() > 0:
			var solid_mi := MeshInstance3D.new()
			solid_mi.name = "SolidMesh"
			solid_mi.layers = 4
			solid_mi.cast_shadow = shadow_setting
			solid_mi.mesh = solid_mesh
			solid_mi.material_override = _solid_material
			_root_holder.add_child(solid_mi)

		var sway_mesh: ArrayMesh = _get_or_build_mesh(landmark_type, true)
		if sway_mesh != null and sway_mesh.get_surface_count() > 0:
			var sway_mi := MeshInstance3D.new()
			sway_mi.name = "FoliageMesh"
			sway_mi.layers = 4
			sway_mi.cast_shadow = shadow_setting
			sway_mi.mesh = sway_mesh
			sway_mi.material_override = _foliage_wind_material
			_root_holder.add_child(sway_mi)

	if add_collision and not Engine.is_editor_hint():
		var body := StaticBody3D.new()
		body.name = "LandmarkCollider"
		body.collision_layer = 1
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = collision_radius
		cyl.height = 2.6
		col.shape = cyl
		col.position = Vector3(0.0, 1.3, 0.0)
		body.add_child(col)
		_root_holder.add_child(body)


func _has_custom_visual_children() -> bool:
	for child: Node in get_children():
		if child == _root_holder or child.name == "LandmarkVisual":
			continue
		if child is CollisionShape3D or child is StaticBody3D:
			continue
		if child is Node3D:
			return true
	return false


static func _ensure_materials() -> void:
	if _solid_material == null:
		_solid_material = StandardMaterial3D.new()
		_solid_material.vertex_color_use_as_albedo = true
		_solid_material.roughness = 0.90
		_solid_material.metallic = 0.0

	if _foliage_wind_material == null:
		_foliage_wind_material = ShaderMaterial.new()
		_foliage_wind_material.shader = WIND_SHADER_OPAQUE
		_foliage_wind_material.set_shader_parameter(&"use_global_wind", true)
		_foliage_wind_material.set_shader_parameter(&"wind_strength", 0.55)
		_foliage_wind_material.set_shader_parameter(&"use_uv_mask", true)
		_foliage_wind_material.set_shader_parameter(&"invert_uv_y", false)
		_foliage_wind_material.set_shader_parameter(&"sway_bend_power", 1.5)
		_foliage_wind_material.set_shader_parameter(&"roughness", 0.86)
		_foliage_wind_material.set_shader_parameter(&"specular", 0.14)


static func _get_or_build_mesh(kind: LandmarkType, foliage_part: bool) -> ArrayMesh:
	var key: String = "%d_%d" % [int(kind), int(foliage_part)]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_verts: bool = false

	match kind:
		LandmarkType.RAINFOREST_TREE:
			if not foliage_part:
				has_verts = _build_rainforest_tree_trunk(st)
			else:
				has_verts = _build_rainforest_tree_canopy(st)
		LandmarkType.RAINFOREST_RUIN_PILLAR:
			if not foliage_part:
				has_verts = _build_rainforest_ruin_pillar(st)
			else:
				has_verts = _build_rainforest_ruin_vines(st)
		LandmarkType.DESERT_PALM:
			if not foliage_part:
				has_verts = _build_desert_palm_trunk(st)
			else:
				has_verts = _build_desert_palm_fronds(st)
		LandmarkType.DESERT_SAGUARO:
			if not foliage_part:
				has_verts = _build_desert_saguaro(st)
		LandmarkType.DESERT_OBELISK:
			if not foliage_part:
				has_verts = _build_desert_obelisk(st)
		LandmarkType.DESERT_MESA_ROCK:
			if not foliage_part:
				has_verts = _build_desert_mesa_rock(st)
		LandmarkType.GRASSLAND_OAK_TREE:
			if not foliage_part:
				has_verts = _build_grassland_oak_trunk(st)
			else:
				has_verts = _build_grassland_oak_canopy(st)
		LandmarkType.GRASSLAND_BOULDER:
			if not foliage_part:
				has_verts = _build_grassland_boulder(st)
		LandmarkType.GRASSLAND_STANDING_STONE:
			if not foliage_part:
				has_verts = _build_grassland_standing_stone(st)
		LandmarkType.SNOW_PINE_TREE:
			if not foliage_part:
				has_verts = _build_snow_pine_trunk(st)
			else:
				has_verts = _build_snow_pine_canopy(st)
		LandmarkType.SNOW_ICE_SPIRE:
			if not foliage_part:
				has_verts = _build_snow_ice_spire(st)
		LandmarkType.SNOW_RUNE_PILLAR:
			if not foliage_part:
				has_verts = _build_snow_rune_pillar(st)

	var result: ArrayMesh = st.commit() if has_verts else null
	_mesh_cache[key] = result
	return result


static func _build_rainforest_tree_trunk(st: SurfaceTool) -> bool:
	var bark_t := Color("#6B472B")
	var bark_s := Color("#52341E")
	var bark_b := Color("#3B2314")
	var moss_t := Color("#3CA34B")
	var moss_s := Color("#267A3C")
	var moss_b := Color("#1B582F")

	# Destek kökler (buttress roots)
	_add_box(st, Vector3(0.0, 0.35, 0.0), Vector3(0.95, 0.70, 0.95), bark_t, bark_s, bark_b)
	_add_box(st, Vector3(0.45, 0.22, 0.10), Vector3(0.55, 0.44, 0.38), bark_t, bark_s, bark_b)
	_add_box(st, Vector3(-0.42, 0.22, -0.18), Vector3(0.50, 0.44, 0.38), bark_t, bark_s, bark_b)
	_add_box(st, Vector3(-0.08, 0.20, 0.46), Vector3(0.36, 0.40, 0.52), bark_t, bark_s, bark_b)
	# Kök üstü yosun yama
	_add_box(st, Vector3(0.38, 0.48, 0.12), Vector3(0.42, 0.14, 0.32), moss_t, moss_s, moss_b)

	# Hafif kıvrımlı uzun gövde
	_add_box(st, Vector3(0.02, 1.35, -0.02), Vector3(0.62, 1.45, 0.62), bark_t, bark_s, bark_b)
	_add_box(st, Vector3(0.10, 2.55, 0.05), Vector3(0.50, 1.25, 0.50), bark_t, bark_s, bark_b)
	_add_box(st, Vector3(0.18, 3.55, 0.10), Vector3(0.42, 1.05, 0.42), bark_t, bark_s, bark_b)
	# Yan dallar
	_add_box(st, Vector3(0.75, 3.55, 0.12), Vector3(0.85, 0.26, 0.26), bark_t, bark_s, bark_b)
	_add_box(st, Vector3(-0.52, 3.35, -0.18), Vector3(0.78, 0.24, 0.24), bark_t, bark_s, bark_b)
	return true


static func _build_rainforest_tree_canopy(st: SurfaceTool) -> bool:
	var deep_t := Color("#1E7E46")
	var deep_s := Color("#146036")
	var deep_b := Color("#0E4429")
	var mid_t := Color("#38A84C")
	var mid_s := Color("#24853F")
	var mid_b := Color("#175E32")
	var hi_t := Color("#66D454")
	var hi_s := Color("#42B246")
	var hi_b := Color("#28823A")

	# Geniş alt şemsiye kanopi (UV.y 0.55..0.20 -> hafif rüzgar salınımı)
	_add_box(st, Vector3(0.20, 4.18, 0.10), Vector3(3.15, 0.85, 2.95), deep_t, deep_s, deep_b, 0.35, 0.65)
	_add_box(st, Vector3(1.15, 3.88, 0.35), Vector3(1.45, 0.65, 1.45), mid_t, mid_s, mid_b, 0.30, 0.60)
	_add_box(st, Vector3(-0.95, 3.78, -0.35), Vector3(1.55, 0.65, 1.38), deep_t, deep_s, deep_b, 0.30, 0.60)
	# Üst katman parlak yaprak tacı
	_add_box(st, Vector3(0.15, 4.88, 0.08), Vector3(2.25, 0.72, 2.10), mid_t, mid_s, mid_b, 0.15, 0.45)
	_add_box(st, Vector3(0.05, 5.42, 0.04), Vector3(1.30, 0.48, 1.25), hi_t, hi_s, hi_b, 0.05, 0.28)
	# Kanopiden sarkan kısa sarmaşıklar
	_add_box(st, Vector3(1.25, 3.15, 0.75), Vector3(0.14, 0.95, 0.14), hi_s, mid_s, deep_b, 0.10, 0.75)
	_add_box(st, Vector3(-1.10, 3.05, 0.45), Vector3(0.14, 1.05, 0.14), hi_s, mid_s, deep_b, 0.05, 0.75)
	_add_box(st, Vector3(0.35, 3.22, -1.10), Vector3(0.14, 0.88, 0.14), mid_t, deep_s, deep_b, 0.12, 0.75)
	return true


static func _build_rainforest_ruin_pillar(st: SurfaceTool) -> bool:
	var stone_t := Color("#74877C")
	var stone_s := Color("#566A61")
	var stone_b := Color("#3D4F48")
	var moss_t := Color("#46B24E")
	var moss_s := Color("#2B863E")
	var moss_b := Color("#1D6032")

	# Antik yosunlu taş kaide ve kırık sütun
	_add_box(st, Vector3(0.0, 0.22, 0.0), Vector3(1.12, 0.44, 1.12), stone_t, stone_s, stone_b)
	_add_box(st, Vector3(0.0, 1.08, 0.0), Vector3(0.78, 1.32, 0.78), stone_t, stone_s, stone_b)
	_add_box(st, Vector3(0.06, 1.98, -0.04), Vector3(0.68, 0.56, 0.68), stone_t, stone_s, stone_b)
	_add_box(st, Vector3(-0.14, 2.38, 0.08), Vector3(0.40, 0.34, 0.44), stone_t, stone_s, stone_b)
	# Yosun örtüsü
	_add_box(st, Vector3(-0.14, 2.58, 0.08), Vector3(0.42, 0.12, 0.46), moss_t, moss_s, moss_b)
	_add_box(st, Vector3(0.28, 0.48, 0.26), Vector3(0.44, 0.14, 0.44), moss_t, moss_s, moss_b)
	return true


static func _build_rainforest_ruin_vines(st: SurfaceTool) -> bool:
	var v_t := Color("#4DC452")
	var v_s := Color("#2F9640")
	var v_b := Color("#1E6932")
	_add_box(st, Vector3(0.42, 1.38, 0.18), Vector3(0.12, 1.10, 0.12), v_t, v_s, v_b, 0.75, 0.20)
	_add_box(st, Vector3(-0.40, 1.15, -0.22), Vector3(0.12, 0.90, 0.12), v_t, v_s, v_b, 0.80, 0.25)
	return true


static func _build_desert_palm_trunk(st: SurfaceTool) -> bool:
	var bark_t := Color("#A87E4C")
	var bark_s := Color("#8A6238")
	var bark_b := Color("#664628")
	var ring_s := Color("#74502D")

	# Zarifçe eğilen 5 segmentli palmiye gövdesi
	var segs: Array[Dictionary] = [
		{"pos": Vector3(0.00, 0.42, 0.00), "size": Vector3(0.56, 0.84, 0.56)},
		{"pos": Vector3(0.10, 1.18, 0.04), "size": Vector3(0.46, 0.80, 0.46)},
		{"pos": Vector3(0.24, 1.92, 0.08), "size": Vector3(0.40, 0.78, 0.40)},
		{"pos": Vector3(0.42, 2.64, 0.12), "size": Vector3(0.35, 0.76, 0.35)},
		{"pos": Vector3(0.62, 3.30, 0.14), "size": Vector3(0.32, 0.68, 0.32)},
	]
	for i: int in range(segs.size()):
		var s: Dictionary = segs[i]
		var side_col: Color = bark_s if (i % 2 == 0) else ring_s
		_add_box(st, s["pos"] as Vector3, s["size"] as Vector3, bark_t, side_col, bark_b)

	# Hindistan cevizi / hurma salkımı
	var nut_t := Color("#6E4826")
	var nut_s := Color("#54351C")
	_add_box(st, Vector3(0.54, 3.55, 0.30), Vector3(0.20, 0.20, 0.20), nut_t, nut_s, nut_s)
	_add_box(st, Vector3(0.76, 3.52, 0.02), Vector3(0.20, 0.20, 0.20), nut_t, nut_s, nut_s)
	return true


static func _build_desert_palm_fronds(st: SurfaceTool) -> bool:
	var crown := Vector3(0.66, 3.74, 0.14)
	var f_t := Color("#78B84E")
	var f_s := Color("#58923A")
	var f_b := Color("#3F6E2B")
	var tip_t := Color("#9CC95E")
	var tip_s := Color("#76A644")

	# Tepe göbeği
	_add_box(st, crown, Vector3(0.62, 0.36, 0.62), f_t, f_s, f_b, 0.65, 0.80)

	# 6 yöne açılan palmiye yaprakları (kök sabit, uç rüzgarla sallanır)
	for i: int in range(6):
		var ang: float = (TAU / 6.0) * float(i) + 0.25
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var p_mid: Vector3 = crown + dir * 0.82 + Vector3(0.0, 0.14, 0.0)
		var p_tip: Vector3 = crown + dir * 1.56 + Vector3(0.0, -0.22, 0.0)
		var w_mid := Vector3(0.86 if absf(dir.x) > absf(dir.z) else 0.42, 0.20, 0.42 if absf(dir.x) > absf(dir.z) else 0.86)
		var w_tip := Vector3(0.76 if absf(dir.x) > absf(dir.z) else 0.32, 0.16, 0.32 if absf(dir.x) > absf(dir.z) else 0.76)
		_add_box(st, p_mid, w_mid, f_t, f_s, f_b, 0.35, 0.55)
		_add_box(st, p_tip, w_tip, tip_t, tip_s, f_b, 0.05, 0.25)

	return true


static func _build_desert_saguaro(st: SurfaceTool) -> bool:
	var c_t := Color("#5DA04E")
	var c_s := Color("#447D3B")
	var c_b := Color("#305C2B")
	var fl_t := Color("#FFE26A")
	var fl_s := Color("#F0A838")

	# Ana saguaro gövdesi + 2 klasik kaktüs kolu + üst çöl çiçeği
	_add_box(st, Vector3(0.0, 1.15, 0.0), Vector3(0.46, 2.30, 0.46), c_t, c_s, c_b)
	_add_box(st, Vector3(0.44, 1.18, 0.0), Vector3(0.46, 0.34, 0.34), c_t, c_s, c_b)
	_add_box(st, Vector3(0.56, 1.72, 0.0), Vector3(0.34, 0.82, 0.34), c_t, c_s, c_b)
	_add_box(st, Vector3(-0.42, 0.92, 0.04), Vector3(0.42, 0.32, 0.32), c_t, c_s, c_b)
	_add_box(st, Vector3(-0.52, 1.38, 0.04), Vector3(0.32, 0.68, 0.32), c_t, c_s, c_b)
	# Küçük tepe çiçeği
	_add_box(st, Vector3(0.0, 2.38, 0.0), Vector3(0.22, 0.16, 0.22), fl_t, fl_s, c_s)
	return true


static func _build_desert_obelisk(st: SurfaceTool) -> bool:
	var sand_t := Color("#ECC584")
	var sand_s := Color("#D19E5E")
	var sand_b := Color("#A87742")
	var gold_t := Color("#F7C948")
	var gold_s := Color("#CF9628")

	# Antik çöl dikilitaşı / harabe sütun
	_add_box(st, Vector3(0.0, 0.24, 0.0), Vector3(1.24, 0.48, 1.24), sand_t, sand_s, sand_b)
	_add_box(st, Vector3(0.0, 0.96, 0.0), Vector3(0.86, 1.02, 0.86), sand_t, sand_s, sand_b)
	_add_box(st, Vector3(0.0, 1.56, 0.0), Vector3(0.78, 0.20, 0.78), gold_t, gold_s, sand_b)
	_add_box(st, Vector3(0.0, 2.28, 0.0), Vector3(0.66, 1.24, 0.66), sand_t, sand_s, sand_b)
	_add_box(st, Vector3(0.0, 3.08, 0.0), Vector3(0.46, 0.38, 0.46), sand_t, sand_s, sand_b)
	_add_box(st, Vector3(0.0, 3.40, 0.0), Vector3(0.24, 0.28, 0.24), gold_t, gold_s, sand_s)
	return true


static func _build_desert_mesa_rock(st: SurfaceTool) -> bool:
	var top_c := Color("#E8B772")
	var mid_t := Color("#D68F50")
	var mid_s := Color("#B86E3B")
	var bot_s := Color("#8F4E2B")
	var bot_b := Color("#693720")

	# Katmanlı kırmızımsı kumtaşı çöl kayalığı (mesa outcrop)
	_add_box(st, Vector3(0.0, 0.48, 0.0), Vector3(1.85, 0.96, 1.55), mid_t, bot_s, bot_b)
	_add_box(st, Vector3(0.18, 1.22, -0.08), Vector3(1.32, 0.62, 1.18), top_c, mid_s, bot_s)
	_add_box(st, Vector3(-0.55, 0.34, 0.56), Vector3(0.82, 0.68, 0.72), mid_t, mid_s, bot_b)
	_add_box(st, Vector3(0.24, 1.66, -0.10), Vector3(0.84, 0.30, 0.74), top_c, top_c, mid_s)
	return true


static func _build_grassland_oak_trunk(st: SurfaceTool) -> bool:
	var bark_t := Color("#7D4E2B")
	var bark_s := Color("#633B1F")
	var bark_b := Color("#472915")
	_add_box(st, Vector3(0.0, 0.24, 0.0), Vector3(0.76, 0.48, 0.76), bark_t, bark_s, bark_b)
	_add_box(st, Vector3(0.0, 1.20, 0.0), Vector3(0.48, 1.56, 0.48), bark_t, bark_s, bark_b)
	_add_box(st, Vector3(0.42, 1.92, 0.08), Vector3(0.56, 0.24, 0.24), bark_t, bark_s, bark_b)
	return true


static func _build_grassland_oak_canopy(st: SurfaceTool) -> bool:
	var lo_t := Color("#52B842")
	var lo_s := Color("#399235")
	var lo_b := Color("#27682A")
	var hi_t := Color("#8CE65B")
	var hi_s := Color("#5CC746")
	var hi_b := Color("#3D9637")
	_add_box(st, Vector3(0.05, 2.38, 0.02), Vector3(2.20, 0.92, 2.08), lo_t, lo_s, lo_b, 0.35, 0.68)
	_add_box(st, Vector3(-0.04, 3.16, -0.02), Vector3(1.52, 0.76, 1.48), hi_t, hi_s, hi_b, 0.14, 0.44)
	_add_box(st, Vector3(0.02, 3.72, 0.0), Vector3(0.78, 0.42, 0.78), hi_t, hi_s, hi_b, 0.04, 0.24)
	return true


static func _build_grassland_boulder(st: SurfaceTool) -> bool:
	var st_t := Color("#969DA8")
	var st_s := Color("#747B88")
	var st_b := Color("#545B68")
	var ms_t := Color("#7CE054")
	var ms_s := Color("#42AD48")
	var ms_b := Color("#2E7836")
	_add_box(st, Vector3(0.0, 0.42, 0.0), Vector3(1.22, 0.84, 1.06), st_t, st_s, st_b)
	_add_box(st, Vector3(-0.52, 0.26, 0.44), Vector3(0.68, 0.52, 0.62), st_t, st_s, st_b)
	_add_box(st, Vector3(0.06, 0.90, -0.04), Vector3(0.74, 0.18, 0.64), ms_t, ms_s, ms_b)
	return true


static func _build_grassland_standing_stone(st: SurfaceTool) -> bool:
	var st_t := Color("#9BA2AE")
	var st_s := Color("#78808E")
	var st_b := Color("#545B6A")
	var ms_t := Color("#76DC52")
	var ms_s := Color("#42A846")
	var ms_b := Color("#2D7434")
	_add_box(st, Vector3(0.0, 0.18, 0.0), Vector3(0.96, 0.36, 0.96), st_t, st_s, st_b)
	_add_box(st, Vector3(0.0, 1.08, 0.0), Vector3(0.64, 1.48, 0.54), st_t, st_s, st_b)
	_add_box(st, Vector3(0.04, 1.94, 0.0), Vector3(0.42, 0.32, 0.38), st_t, st_s, st_b)
	_add_box(st, Vector3(0.04, 2.14, 0.0), Vector3(0.44, 0.10, 0.40), ms_t, ms_s, ms_b)
	return true


static func _build_snow_pine_trunk(st: SurfaceTool) -> bool:
	var bark_t := Color("#6E4F38")
	var bark_s := Color("#543A28")
	var bark_b := Color("#3B271C")
	_add_box(st, Vector3(0.0, 0.26, 0.0), Vector3(0.68, 0.52, 0.68), bark_t, bark_s, bark_b)
	_add_box(st, Vector3(0.0, 1.02, 0.0), Vector3(0.42, 1.18, 0.42), bark_t, bark_s, bark_b)
	return true


static func _build_snow_pine_canopy(st: SurfaceTool) -> bool:
	var pine_t := Color("#24604E")
	var pine_s := Color("#18483C")
	var pine_b := Color("#10322B")
	var snow_t := Color("#F4F9FF")
	var snow_s := Color("#D4E6F6")
	# 4 katlı kar kaplı çam ağacı (UV.y kök->tepe yumuşak rüzgar salınımı)
	_add_box(st, Vector3(0.0, 1.62, 0.0), Vector3(2.45, 0.62, 2.40), pine_t, pine_s, pine_b, 0.50, 0.78)
	_add_box(st, Vector3(0.0, 1.98, 0.0), Vector3(2.25, 0.20, 2.20), snow_t, snow_s, pine_s, 0.45, 0.62)
	_add_box(st, Vector3(0.0, 2.42, 0.0), Vector3(1.82, 0.62, 1.78), pine_t, pine_s, pine_b, 0.32, 0.56)
	_add_box(st, Vector3(0.0, 2.78, 0.0), Vector3(1.66, 0.20, 1.62), snow_t, snow_s, pine_s, 0.26, 0.44)
	_add_box(st, Vector3(0.0, 3.20, 0.0), Vector3(1.22, 0.58, 1.18), pine_t, pine_s, pine_b, 0.16, 0.36)
	_add_box(st, Vector3(0.0, 3.54, 0.0), Vector3(1.08, 0.20, 1.04), snow_t, snow_s, pine_s, 0.10, 0.24)
	_add_box(st, Vector3(0.0, 3.94, 0.0), Vector3(0.56, 0.54, 0.56), snow_t, snow_s, pine_t, 0.02, 0.16)
	return true


static func _build_snow_ice_spire(st: SurfaceTool) -> bool:
	var ice_hi := Color("#D8F5FF")
	var ice_mid := Color("#7EC8EE")
	var ice_deep := Color("#4284B5")
	var rock_t := Color("#6E8299")
	var rock_s := Color("#4B5F78")
	var rock_b := Color("#324259")
	_add_box(st, Vector3(0.0, 0.32, 0.0), Vector3(1.52, 0.64, 1.38), rock_t, rock_s, rock_b)
	_add_box(st, Vector3(0.08, 1.15, -0.04), Vector3(0.82, 1.36, 0.78), ice_hi, ice_mid, ice_deep)
	_add_box(st, Vector3(0.10, 2.08, -0.04), Vector3(0.46, 0.68, 0.44), ice_hi, ice_hi, ice_mid)
	_add_box(st, Vector3(-0.46, 0.88, 0.32), Vector3(0.44, 0.92, 0.42), ice_hi, ice_mid, ice_deep)
	return true


static func _build_snow_rune_pillar(st: SurfaceTool) -> bool:
	var stone_t := Color("#8A9EB3")
	var stone_s := Color("#62768E")
	var stone_b := Color("#415269")
	var rune_c := Color("#68E4FF")
	var rune_s := Color("#32B4E0")
	var snow_t := Color("#F2F8FF")
	var snow_s := Color("#CFE2F4")
	_add_box(st, Vector3(0.0, 0.24, 0.0), Vector3(1.16, 0.48, 1.16), stone_t, stone_s, stone_b)
	_add_box(st, Vector3(0.0, 1.06, 0.0), Vector3(0.80, 1.18, 0.80), stone_t, stone_s, stone_b)
	_add_box(st, Vector3(0.0, 1.72, 0.0), Vector3(0.84, 0.18, 0.84), rune_c, rune_s, stone_b)
	_add_box(st, Vector3(0.0, 2.28, 0.0), Vector3(0.68, 0.96, 0.68), stone_t, stone_s, stone_b)
	_add_box(st, Vector3(0.0, 2.86, 0.0), Vector3(0.74, 0.22, 0.74), snow_t, snow_s, stone_s)
	return true


static func _add_box(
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

	var side_x := Color(col_side.r * 0.93, col_side.g * 0.93, col_side.b * 0.93, 1.0)
	var side_z := Color(col_side.r * 1.03, col_side.g * 1.03, col_side.b * 1.03, 1.0)

	_add_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col_top, uv_y_top, uv_y_top)
	_add_quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, col_bottom, uv_y_bottom, uv_y_bottom)
	_add_quad(st, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.RIGHT, side_x, uv_y_top, uv_y_bottom)
	_add_quad(st, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3.LEFT, side_x, uv_y_top, uv_y_bottom)
	_add_quad(st, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.BACK, side_z, uv_y_top, uv_y_bottom)
	_add_quad(st, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3.FORWARD, side_z, uv_y_top, uv_y_bottom)


static func _add_quad(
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
