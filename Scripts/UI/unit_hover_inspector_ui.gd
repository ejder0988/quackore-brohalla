class_name UnitHoverInspectorUI
extends Control

## Fare ile bir karakterin (Unit / Player) üzerine gelindiğinde ekranın sağ üstünde
## yalnızca profil görseli, ikonlar ve sayılarla (yazısız) can, hasar ve skill bilgilerini gösterir.

const ICON_HEART_PATH: String = "res://Resources/Icons/icon_heart.tres"
const ICON_DAMAGE_PATH: String = "res://Resources/Icons/icon_damage.tres"
const ICON_DODGE_PATH: String = "res://Resources/Icons/icon_dodge.tres"
const ICON_SHIELD_PATH: String = "res://Resources/Icons/icon_shield.tres"
const ICON_INSTANT_DEATH_PATH: String = "res://Resources/Icons/icon_instant_death.tres"
const ICON_KING_RECRUIT_PATH: String = "res://Resources/Icons/icon_king_recruit.tres"

var _icon_heart: Texture2D = null
var _icon_damage: Texture2D = null
var _icon_dodge: Texture2D = null
var _icon_shield: Texture2D = null
var _icon_instant_death: Texture2D = null
var _icon_king_recruit: Texture2D = null

var _panel: PanelContainer = null
var _panel_style: StyleBoxFlat = null
var _portrait_frame: PanelContainer = null
var _portrait_style: StyleBoxFlat = null
var _portrait_rect: TextureRect = null

var _hp_label: Label = null
var _dmg_label: Label = null
var _skills_row: HBoxContainer = null

const HOVER_PICK_INTERVAL_SEC: float = 0.06

var _hovered_target: Node3D = null
var _last_skill_signature: String = ""
var _last_hp_text: String = ""
var _last_dmg_text: String = ""
var _last_faction_id: int = -999
var _portrait_atlas: AtlasTexture = null
var _pick_accum: float = 0.0
var _last_mouse_pos: Vector2 = Vector2(-9999.0, -9999.0)
var _fade_tween: Tween = null


func _ready() -> void:
	name = "UnitHoverInspectorUI"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_icons()
	_build_ui()


func _load_icons() -> void:
	_icon_heart = load(ICON_HEART_PATH) as Texture2D
	_icon_damage = load(ICON_DAMAGE_PATH) as Texture2D
	_icon_dodge = load(ICON_DODGE_PATH) as Texture2D
	_icon_shield = load(ICON_SHIELD_PATH) as Texture2D
	_icon_instant_death = load(ICON_INSTANT_DEATH_PATH) as Texture2D
	_icon_king_recruit = load(ICON_KING_RECRUIT_PATH) as Texture2D


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "InspectorMargin"
	margin.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.14, 0.15, 0.18, 0.78)
	_panel_style.border_color = Color(1.0, 1.0, 1.0, 0.24)
	_panel_style.set_border_width_all(2)
	_panel_style.set_corner_radius_all(12)
	_panel_style.content_margin_left = 10.0
	_panel_style.content_margin_right = 12.0
	_panel_style.content_margin_top = 10.0
	_panel_style.content_margin_bottom = 10.0
	_panel.add_theme_stylebox_override("panel", _panel_style)
	margin.add_child(_panel)

	var root_hbox := HBoxContainer.new()
	root_hbox.add_theme_constant_override("separation", 12)
	root_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	root_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(root_hbox)

	# Sol: Karakter profil portresi
	_portrait_frame = PanelContainer.new()
	_portrait_frame.custom_minimum_size = Vector2(64.0, 64.0)
	_portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_style = StyleBoxFlat.new()
	_portrait_style.bg_color = Color(0.08, 0.09, 0.11, 0.72)
	_portrait_style.border_color = Color(1.0, 1.0, 1.0, 0.35)
	_portrait_style.set_border_width_all(2)
	_portrait_style.set_corner_radius_all(10)
	_portrait_style.content_margin_left = 4.0
	_portrait_style.content_margin_right = 4.0
	_portrait_style.content_margin_top = 4.0
	_portrait_style.content_margin_bottom = 4.0
	_portrait_frame.add_theme_stylebox_override("panel", _portrait_style)
	root_hbox.add_child(_portrait_frame)

	_portrait_rect = TextureRect.new()
	_portrait_rect.custom_minimum_size = Vector2(54.0, 54.0)
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.add_child(_portrait_rect)

	# Sağ: Can/Hasar satırı + Skill ikonları satırı (yazısız)
	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 8)
	right_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	right_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_hbox.add_child(right_vbox)

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 12)
	stats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_vbox.add_child(stats_row)

	_hp_label = _add_stat_chip(stats_row, _icon_heart, Color(1.0, 0.56, 0.60, 1.0))
	_dmg_label = _add_stat_chip(stats_row, _icon_damage, Color(1.0, 0.84, 0.48, 1.0))

	_skills_row = HBoxContainer.new()
	_skills_row.add_theme_constant_override("separation", 8)
	_skills_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_vbox.add_child(_skills_row)


func _add_stat_chip(parent: HBoxContainer, icon_tex: Texture2D, num_color: Color) -> Label:
	var chip := HBoxContainer.new()
	chip.add_theme_constant_override("separation", 5)
	chip.alignment = BoxContainer.ALIGNMENT_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(chip)

	var icon_rect := TextureRect.new()
	icon_rect.texture = icon_tex
	icon_rect.custom_minimum_size = Vector2(22.0, 22.0)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(icon_rect)

	var lbl := Label.new()
	lbl.text = "0"
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", num_color)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	chip.add_child(lbl)
	return lbl


func _process(delta: float) -> void:
	var parent_layer: CanvasLayer = get_parent() as CanvasLayer
	if not visible or (parent_layer != null and not parent_layer.visible) or get_tree().paused:
		_set_hovered_target(null)
		return

	_pick_accum += delta
	if _pick_accum < HOVER_PICK_INTERVAL_SEC:
		return
	_pick_accum = 0.0

	var picked: Node3D = _pick_character_under_mouse()
	_set_hovered_target(picked)

	if is_instance_valid(_hovered_target):
		_refresh_target_data(_hovered_target)


func _pick_character_under_mouse() -> Node3D:
	var vp: Viewport = get_viewport()
	if vp == null:
		return null
	var cam: Camera3D = vp.get_camera_3d()
	if not is_instance_valid(cam):
		return null

	var mouse_pos: Vector2 = vp.get_mouse_position()
	var mouse_moved: bool = mouse_pos.distance_squared_to(_last_mouse_pos) > 1.0
	_last_mouse_pos = mouse_pos

	# 1. Ekran uzayında tüm aktif karakterlerin sprite merkezlerine göre en yakın hedefi seç
	# (İzometrik 2.5D sprite'lar kapsül collider'ın üstüne taştığı için en güvenilir yöntem)
	if is_instance_valid(SquadManager) and SquadManager.has_method("get_all_combatants_cached"):
		var combatants: Array[Node3D] = SquadManager.get_all_combatants_cached()
		var best_node: Node3D = null
		var best_dist_sq: float = 54.0 * 54.0
		for node: Node3D in combatants:
			if not _is_inspectable_character(node):
				continue
			var world_center: Vector3 = node.global_position + Vector3(0.0, 0.55, 0.0)
			if cam.is_position_behind(world_center):
				continue
			var screen_pos: Vector2 = cam.unproject_position(world_center)
			var dist_sq: float = mouse_pos.distance_squared_to(screen_pos)
			if dist_sq < best_dist_sq:
				best_dist_sq = dist_sq
				best_node = node
		if best_node != null:
			return best_node

	# Fare kıpırdamadıysa ve ekran-uzayı taraması hedef bulamadıysa gereksiz 3D fizik raycast'i atla
	if not mouse_moved and not is_instance_valid(_hovered_target):
		return null

	# 2. Yedek: fizik raycast (layer 2)
	var world: World3D = cam.get_world_3d()
	if world == null or world.direct_space_state == null:
		return null
	var ray_origin: Vector3 = cam.project_ray_origin(mouse_pos)
	var ray_dir: Vector3 = cam.project_ray_normal(mouse_pos)
	var ray_end: Vector3 = ray_origin + ray_dir * 220.0
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end, 2)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null

	var collider: Object = hit.get("collider")
	if not (collider is Node3D):
		return null
	var hit_node: Node3D = collider as Node3D
	if not _is_inspectable_character(hit_node):
		return null
	return hit_node


func _is_inspectable_character(node: Node3D) -> bool:
	if not is_instance_valid(node):
		return false
	if not (node is Unit or node is Player):
		return false
	var hc: HealthComponent = SquadManager.get_unit_health(node) if is_instance_valid(SquadManager) else (node.get_node_or_null("HealthComponent") as HealthComponent)
	if hc == null or hc.is_dead:
		return false
	return true


func _set_hovered_target(target: Node3D) -> void:
	if target == _hovered_target:
		return
	_hovered_target = target
	_last_skill_signature = ""
	_last_hp_text = ""
	_last_dmg_text = ""
	_last_faction_id = -999

	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()

	if is_instance_valid(_hovered_target):
		_refresh_target_data(_hovered_target)
		_panel.visible = true
		_fade_tween = create_tween()
		_fade_tween.tween_property(_panel, "modulate:a", 1.0, 0.12) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		if not _panel.visible:
			return
		_fade_tween = create_tween()
		_fade_tween.tween_property(_panel, "modulate:a", 0.0, 0.10) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_fade_tween.tween_callback(func() -> void:
			if not is_instance_valid(_hovered_target) and is_instance_valid(_panel):
				_panel.visible = false
		)


func _refresh_target_data(target: Node3D) -> void:
	var hc: HealthComponent = target.get_node_or_null("HealthComponent") as HealthComponent
	var combat: MeleeCombatComponent = target.get_node_or_null("MeleeCombatComponent") as MeleeCombatComponent
	var visual: BodyVisualComponent = target.get_node_or_null("BodyVisualComponent") as BodyVisualComponent

	if hc == null or hc.is_dead:
		_set_hovered_target(null)
		return

	# Faction rengi ile çerçeve vurgusu
	var faction_id: int = int(target.get("faction_id")) if target.get("faction_id") != null else 0
	if faction_id != _last_faction_id:
		_last_faction_id = faction_id
		var accent: Color = SquadManager.get_faction_color(faction_id) if is_instance_valid(SquadManager) else Color.WHITE
		if _panel_style != null:
			_panel_style.border_color = Color(accent.r, accent.g, accent.b, 0.65)
		if _portrait_style != null:
			_portrait_style.border_color = Color(accent.r, accent.g, accent.b, 0.85)

	# Portre görseli
	_update_portrait(target, visual)

	# Can ve Hasar (yalnızca sayı)
	var hp_text: String = "%s/%s" % [_format_num(hc.current_hp), _format_num(hc.max_hp)]
	if hp_text != _last_hp_text:
		_last_hp_text = hp_text
		_hp_label.text = hp_text

	var stats: UnitStats = target.get("stats") as UnitStats
	var dmg: float = stats.get_effective_damage() if stats != null else 0.0
	var dmg_text: String = _format_num(dmg)
	if dmg_text != _last_dmg_text:
		_last_dmg_text = dmg_text
		_dmg_label.text = dmg_text

	# Skiller (yalnızca ikon + yüzde)
	var dodge_ch: float = combat.dodge_chance if combat != null else 0.0
	var block_ch: float = combat.auto_block_chance if combat != null else 0.0
	var inst_ch: float = combat.instant_death_chance if combat != null else 0.0
	var recruit_bonus: float = 0.0
	var profile: UnitClassProfile = target.get("class_profile") as UnitClassProfile
	var cls_level: int = int(target.get("class_level")) if target.get("class_level") != null else 1
	if profile != null:
		recruit_bonus = profile.get_effective_recruit_chance_bonus(cls_level)

	var sig: String = "%d|%d|%d|%d" % [
		int(round(dodge_ch * 100.0)),
		int(round(block_ch * 100.0)),
		int(round(inst_ch * 100.0)),
		int(round(recruit_bonus * 100.0))
	]
	if sig != _last_skill_signature:
		_last_skill_signature = sig
		_rebuild_skill_icons(dodge_ch, block_ch, inst_ch, recruit_bonus)


func _update_portrait(target: Node3D, visual: BodyVisualComponent) -> void:
	var profile: UnitClassProfile = target.get("class_profile") as UnitClassProfile
	if profile != null and profile.preview_icon != null:
		_portrait_rect.texture = profile.preview_icon
		_portrait_rect.self_modulate = Color.WHITE
		return

	var spr: Sprite3D = visual.get_sprite() if visual != null else (target.get_node_or_null("Sprite3D") as Sprite3D)
	if spr == null or spr.texture == null:
		_portrait_rect.texture = null
		return

	if _portrait_atlas == null:
		_portrait_atlas = AtlasTexture.new()
	_portrait_atlas.atlas = spr.texture
	if spr.region_enabled and spr.region_rect.size.x > 0.0 and spr.region_rect.size.y > 0.0:
		_portrait_atlas.region = spr.region_rect
	else:
		var tex_size: Vector2 = spr.texture.get_size()
		var cols: int = maxi(1, spr.hframes)
		var rows: int = maxi(1, spr.vframes)
		var fw: float = tex_size.x / float(cols)
		var fh: float = tex_size.y / float(rows)
		var fx: int = spr.frame % cols
		var fy: int = spr.frame / cols
		_portrait_atlas.region = Rect2(float(fx) * fw, float(fy) * fh, fw, fh)

	_portrait_rect.texture = _portrait_atlas
	_portrait_rect.self_modulate = visual.get_base_tint() if visual != null else Color.WHITE


func _rebuild_skill_icons(dodge_ch: float, block_ch: float, inst_ch: float, recruit_bonus: float) -> void:
	for child: Node in _skills_row.get_children():
		child.queue_free()

	var count: int = 0
	if dodge_ch > 0.001:
		_add_skill_badge(_icon_dodge, "%d%%" % int(round(dodge_ch * 100.0)))
		count += 1
	if block_ch > 0.001:
		_add_skill_badge(_icon_shield, "%d%%" % int(round(block_ch * 100.0)))
		count += 1
	if inst_ch > 0.001:
		_add_skill_badge(_icon_instant_death, "%d%%" % int(round(inst_ch * 100.0)))
		count += 1
	if recruit_bonus > 0.001:
		_add_skill_badge(_icon_king_recruit, "+%d%%" % int(round(recruit_bonus * 100.0)))
		count += 1

	_skills_row.visible = (count > 0)


func _add_skill_badge(icon_tex: Texture2D, value_text: String) -> void:
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.12, 0.72)
	style.border_color = Color(1.0, 1.0, 1.0, 0.16)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 5.0
	style.content_margin_right = 6.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	badge.add_theme_stylebox_override("panel", style)
	_skills_row.add_child(badge)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 4)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(hbox)

	var icon_rect := TextureRect.new()
	icon_rect.texture = icon_tex
	icon_rect.custom_minimum_size = Vector2(20.0, 20.0)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(icon_rect)

	var lbl := Label.new()
	lbl.text = value_text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.95))
	hbox.add_child(lbl)


func _format_num(val: float) -> String:
	var rounded: float = snappedf(val, 0.1)
	if is_equal_approx(rounded, round(rounded)):
		return str(int(round(rounded)))
	return "%.1f" % rounded
