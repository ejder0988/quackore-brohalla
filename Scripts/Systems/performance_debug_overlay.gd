extends CanvasLayer

## F3 tuşuyla açılıp kapanan hafif Canlı Performans ve Görsel Efekt Teşhis Paneli.
## Kapalıyken _process devre dışıdır (0 CPU/UI maliyeti).

const UPDATE_INTERVAL_SEC: float = 0.25

var _root_hbox: HBoxContainer = null
var _panel: PanelContainer = null
var _char_debug_panel: PanelContainer = null
var _char_status_label: Label = null
var _test_debug_panel: PanelContainer = null
var _test_status_label: Label = null
var _chk_god_mode: CheckButton = null
var _class_buttons: Dictionary = {}
var _level_buttons: Array[Button] = []
var _btn_level_down: Button = null
var _btn_level_up: Button = null
var _fps_label: Label = null
var _metrics_label: Label = null
var _toggles_box: VBoxContainer = null

var _chk_ssao: CheckButton = null
var _chk_dof: CheckButton = null
var _chk_glow: CheckButton = null
var _chk_shadows: CheckButton = null
var _chk_clouds: CheckButton = null
var _btn_cloud_mode: Button = null
var _btn_preset_cycle: Button = null
var _chk_particles: CheckButton = null
var _chk_wind: CheckButton = null
var _chk_fog: CheckButton = null
var _chk_decals: CheckButton = null
var _chk_props: CheckButton = null
var _chk_sky_backdrop: CheckButton = null
var _chk_underside: CheckButton = null

var _update_accum: float = 0.0
var _syncing_ui: bool = false
var _saved_wind_strength: float = 0.14
var _saved_wind_speed: float = 1.6
var _decals_visible: bool = true
var _props_visible: bool = true

var _lighting_rig: LightingAtmosphere = null
var _world_env: WorldEnvironment = null
var _sky_backdrop: SkyBackdropController = null
var _island_underside: IslandUndersideController = null

var is_normal = false

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root_hbox.visible = false
	set_process(false)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_F3:
			_toggle_overlay()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_update_accum += delta
	if _update_accum < UPDATE_INTERVAL_SEC:
		return
	_update_accum = 0.0
	_refresh_metrics()
	_refresh_test_debug_ui()


func _toggle_overlay() -> void:
	if _root_hbox == null:
		return
	var show_panel: bool = not _root_hbox.visible
	_root_hbox.visible = show_panel
	set_process(show_panel)
	if show_panel:
		_resolve_scene_targets()
		_sync_toggle_states()
		_refresh_char_debug_ui()
		_update_accum = 0.0
		_refresh_test_debug_ui()
		_refresh_metrics()


func _build_ui() -> void:
	_root_hbox = HBoxContainer.new()
	_root_hbox.name = "DebugOverlayHBox"
	_root_hbox.position = Vector2(14.0, 14.0)
	_root_hbox.add_theme_constant_override("separation", 10)
	_root_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_hbox)

	_panel = PanelContainer.new()
	_panel.name = "PerfOverlayPanel"
	_panel.custom_minimum_size = Vector2(310.0, 0.0)
	_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.11, 0.86)
	style.border_color = Color(0.28, 0.36, 0.48, 0.90)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", style)
	_root_hbox.add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 4)
	_panel.add_child(root_vbox)

	var header := Label.new()
	header.text = "PERFORMANS & EFEKT PANELİ [F3]"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(0.68, 0.86, 1.0, 1.0))
	root_vbox.add_child(header)

	_fps_label = Label.new()
	_fps_label.text = "FPS: --"
	_fps_label.add_theme_font_size_override("font_size", 18)
	root_vbox.add_child(_fps_label)

	_metrics_label = Label.new()
	_metrics_label.text = "Ölçülüyor..."
	_metrics_label.add_theme_font_size_override("font_size", 12)
	_metrics_label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95, 1.0))
	root_vbox.add_child(_metrics_label)

	var sep := HSeparator.new()
	root_vbox.add_child(sep)

	var sub_title := Label.new()
	sub_title.text = "Anlık Efekt Anahtarları:"
	sub_title.add_theme_font_size_override("font_size", 12)
	sub_title.add_theme_color_override("font_color", Color(0.68, 0.86, 1.0, 1.0))
	root_vbox.add_child(sub_title)

	_toggles_box = VBoxContainer.new()
	_toggles_box.add_theme_constant_override("separation", 1)
	root_vbox.add_child(_toggles_box)

	_chk_ssao = _add_toggle("SSAO (Ortam Gölgeleme)", _on_ssao_toggled)
	_chk_dof = _add_toggle("DoF (Alan Derinliği)", _on_dof_toggled)
	_chk_glow = _add_toggle("Glow (Parlama)", _on_glow_toggled)
	_chk_shadows = _add_toggle("Güneş Gölgeleri (Shadow Map)", _on_shadows_toggled)
	_chk_clouds = _add_toggle("Bulut Gölgeleri", _on_clouds_toggled)

	_btn_cloud_mode = Button.new()
	_btn_cloud_mode.text = "Bulut Modu: Zemin Shader (Hızlı)"
	_btn_cloud_mode.focus_mode = Control.FOCUS_NONE
	_btn_cloud_mode.add_theme_font_size_override("font_size", 11)
	_btn_cloud_mode.pressed.connect(_on_cloud_mode_pressed)
	_toggles_box.add_child(_btn_cloud_mode)

	_btn_preset_cycle = Button.new()
	_btn_preset_cycle.text = "Atmosfer: -- (Sonraki)"
	_btn_preset_cycle.focus_mode = Control.FOCUS_NONE
	_btn_preset_cycle.add_theme_font_size_override("font_size", 11)
	_btn_preset_cycle.pressed.connect(_on_preset_cycle_pressed)
	_toggles_box.add_child(_btn_preset_cycle)

	_chk_particles = _add_toggle("Parçacıklar (Ortam + Toz/VFX)", _on_particles_toggled)
	_chk_wind = _add_toggle("Rüzgar (Global Wind)", _on_wind_toggled)
	_chk_fog = _add_toggle("Atmosferik Sis (Fog)", _on_fog_toggled)
	_chk_decals = _add_toggle("Zemin Decal'leri", _on_decals_toggled)
	_chk_props = _add_toggle("Çimen & Çiçek (MultiMesh)", _on_props_toggled)
	_chk_sky_backdrop = _add_toggle("Dış Çevre (Bulut Denizi + Kayalar)", _on_sky_backdrop_toggled)
	_chk_underside = _add_toggle("Ada Altı Hacmi (IslandUnderside)", _on_underside_toggled)

	var biome_sep := HSeparator.new()
	root_vbox.add_child(biome_sep)

	var biome_title := Label.new()
	biome_title.text = "Biyom Geçişi:"
	biome_title.add_theme_font_size_override("font_size", 12)
	biome_title.add_theme_color_override("font_color", Color(0.68, 0.86, 1.0, 1.0))
	root_vbox.add_child(biome_title)

	var biome_grid := GridContainer.new()
	biome_grid.columns = 2
	biome_grid.add_theme_constant_override("h_separation", 4)
	biome_grid.add_theme_constant_override("v_separation", 4)
	root_vbox.add_child(biome_grid)

	var biome_buttons: Array[Dictionary] = [
		{"label": "Yeşil Çayır", "id": 0},
		{"label": "Yağmur Ormanı", "id": 1},
		{"label": "Kavurucu Çöl", "id": 2},
		{"label": "Karlı Zirveler", "id": 3},
	]
	for item: Dictionary in biome_buttons:
		var btn := Button.new()
		btn.text = String(item["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(_on_biome_button_pressed.bind(int(item["id"])))
		biome_grid.add_child(btn)

	_build_char_debug_panel(style)
	_build_test_debug_panel(style)


func _build_char_debug_panel(base_style: StyleBoxFlat) -> void:
	_char_debug_panel = PanelContainer.new()
	_char_debug_panel.name = "CharEvolutionDebugPanel"
	_char_debug_panel.custom_minimum_size = Vector2(285.0, 0.0)
	_char_debug_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_char_debug_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_char_debug_panel.add_theme_stylebox_override("panel", base_style.duplicate())
	_root_hbox.add_child(_char_debug_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_char_debug_panel.add_child(vbox)

	var title := Label.new()
	title.text = "KARAKTER GELİŞİM DEBUG"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.45, 0.96, 0.72, 1.0))
	vbox.add_child(title)

	_char_status_label = Label.new()
	_char_status_label.text = "Sınıf: --"
	_char_status_label.add_theme_font_size_override("font_size", 12)
	_char_status_label.add_theme_color_override("font_color", Color(0.90, 0.94, 0.98, 1.0))
	vbox.add_child(_char_status_label)

	var sep1 := HSeparator.new()
	vbox.add_child(sep1)

	var cls_title := Label.new()
	cls_title.text = "Sınıf Seç (Anlık):"
	cls_title.add_theme_font_size_override("font_size", 12)
	cls_title.add_theme_color_override("font_color", Color(0.68, 0.86, 1.0, 1.0))
	vbox.add_child(cls_title)

	var cls_grid := GridContainer.new()
	cls_grid.columns = 2
	cls_grid.add_theme_constant_override("h_separation", 4)
	cls_grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(cls_grid)

	var class_entries: Array[Dictionary] = [
		{"label": "Small", "type": UnitClassProfile.UnitClassType.SMALL},
		{"label": "Medium", "type": UnitClassProfile.UnitClassType.MEDIUM},
		{"label": "Large", "type": UnitClassProfile.UnitClassType.LARGE},
		{"label": "King", "type": UnitClassProfile.UnitClassType.KING},
	]
	_class_buttons.clear()
	for entry: Dictionary in class_entries:
		var ctype: UnitClassProfile.UnitClassType = entry["type"] as UnitClassProfile.UnitClassType
		var btn := Button.new()
		btn.text = String(entry["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(_on_debug_class_pressed.bind(ctype))
		cls_grid.add_child(btn)
		_class_buttons[ctype] = btn

	var lvl_title := Label.new()
	lvl_title.text = "Sınıf Seviyesi (Max 5):"
	lvl_title.add_theme_font_size_override("font_size", 12)
	lvl_title.add_theme_color_override("font_color", Color(0.68, 0.86, 1.0, 1.0))
	vbox.add_child(lvl_title)

	var lvl_row := HBoxContainer.new()
	lvl_row.add_theme_constant_override("separation", 3)
	vbox.add_child(lvl_row)

	_btn_level_down = Button.new()
	_btn_level_down.text = "-"
	_btn_level_down.focus_mode = Control.FOCUS_NONE
	_btn_level_down.custom_minimum_size = Vector2(28.0, 0.0)
	_btn_level_down.pressed.connect(_on_debug_level_step.bind(-1))
	lvl_row.add_child(_btn_level_down)

	_level_buttons.clear()
	for lv: int in range(1, UnitClassProfile.MAX_CLASS_LEVEL + 1):
		var lbtn := Button.new()
		lbtn.text = "%d" % lv
		lbtn.focus_mode = Control.FOCUS_NONE
		lbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbtn.add_theme_font_size_override("font_size", 12)
		lbtn.pressed.connect(_on_debug_level_pressed.bind(lv))
		lvl_row.add_child(lbtn)
		_level_buttons.append(lbtn)

	_btn_level_up = Button.new()
	_btn_level_up.text = "+"
	_btn_level_up.focus_mode = Control.FOCUS_NONE
	_btn_level_up.custom_minimum_size = Vector2(28.0, 0.0)
	_btn_level_up.pressed.connect(_on_debug_level_step.bind(1))
	lvl_row.add_child(_btn_level_up)

	var sep2 := HSeparator.new()
	vbox.add_child(sep2)

	var test_title := Label.new()
	test_title.text = "Animasyon Önizleme:"
	test_title.add_theme_font_size_override("font_size", 12)
	test_title.add_theme_color_override("font_color", Color(0.68, 0.86, 1.0, 1.0))
	vbox.add_child(test_title)

	var test_row := HBoxContainer.new()
	test_row.add_theme_constant_override("separation", 4)
	vbox.add_child(test_row)

	var btn_test_atk := Button.new()
	btn_test_atk.text = "Saldırı Test"
	btn_test_atk.focus_mode = Control.FOCUS_NONE
	btn_test_atk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_test_atk.add_theme_font_size_override("font_size", 11)
	btn_test_atk.pressed.connect(_on_debug_test_attack_pressed)
	test_row.add_child(btn_test_atk)

	var btn_test_dodge := Button.new()
	btn_test_dodge.text = "Dodge Test"
	btn_test_dodge.focus_mode = Control.FOCUS_NONE
	btn_test_dodge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_test_dodge.add_theme_font_size_override("font_size", 11)
	btn_test_dodge.pressed.connect(_on_debug_test_dodge_pressed)
	test_row.add_child(btn_test_dodge)


func _add_toggle(title: String, callback: Callable) -> CheckButton:
	var chk := CheckButton.new()
	chk.text = title
	chk.focus_mode = Control.FOCUS_NONE
	chk.add_theme_font_size_override("font_size", 12)
	chk.toggled.connect(callback)
	_toggles_box.add_child(chk)
	return chk


func _resolve_scene_targets() -> void:
	_lighting_rig = null
	_world_env = null
	_sky_backdrop = null
	_island_underside = null

	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	_lighting_rig = _find_node_by_type(scene_root, LightingAtmosphere) as LightingAtmosphere
	if _lighting_rig != null and _lighting_rig.world_environment != null:
		_world_env = _lighting_rig.world_environment
	else:
		_world_env = _find_node_by_type(scene_root, WorldEnvironment) as WorldEnvironment
	_sky_backdrop = _find_node_by_type(scene_root, SkyBackdropController) as SkyBackdropController
	_island_underside = _find_node_by_type(scene_root, IslandUndersideController) as IslandUndersideController


func _find_node_by_type(root: Node, target_type: Variant) -> Node:
	if is_instance_of(root, target_type):
		return root
	for child: Node in root.get_children():
		var found: Node = _find_node_by_type(child, target_type)
		if found != null:
			return found
	return null


func _collect_nodes_by_type(root: Node, target_type: Variant, out: Array[Node]) -> void:
	if is_instance_of(root, target_type):
		out.append(root)
	for child: Node in root.get_children():
		_collect_nodes_by_type(child, target_type, out)


func _sync_toggle_states() -> void:
	_syncing_ui = true

	var env: Environment = _world_env.environment if _world_env != null else null
	var attrs: CameraAttributesPractical = (
		_world_env.camera_attributes as CameraAttributesPractical
		if _world_env != null and _world_env.camera_attributes is CameraAttributesPractical
		else null
	)

	if _lighting_rig != null:
		_chk_ssao.button_pressed = _lighting_rig.ssao_enabled
		_chk_dof.button_pressed = _lighting_rig.dof_enabled
		_chk_glow.button_pressed = _lighting_rig.glow_enabled
		_chk_shadows.button_pressed = _lighting_rig.shadows_enabled
		_chk_clouds.button_pressed = _lighting_rig.cloud_shadows_enabled
		_chk_particles.button_pressed = _lighting_rig.ambient_particles_enabled and StepDustComponent.particles_globally_enabled
		_chk_fog.button_pressed = _lighting_rig.fog_enabled
		if _lighting_rig.wind_strength > 0.001:
			_saved_wind_strength = _lighting_rig.wind_strength
		if _lighting_rig.wind_speed > 0.001:
			_saved_wind_speed = _lighting_rig.wind_speed
		_chk_wind.button_pressed = _lighting_rig.wind_strength > 0.001
		_update_cloud_mode_button()
		_update_preset_button()
	else:
		_chk_ssao.button_pressed = env.ssao_enabled if env != null else false
		_chk_dof.button_pressed = (attrs.dof_blur_far_enabled or attrs.dof_blur_near_enabled) if attrs != null else false
		_chk_glow.button_pressed = env.glow_enabled if env != null else false
		_chk_shadows.button_pressed = true
		_chk_clouds.button_pressed = float(RenderingServer.global_shader_parameter_get(&"global_cloud_shadow_opacity")) > 0.001
		_chk_particles.button_pressed = StepDustComponent.particles_globally_enabled
		_chk_fog.button_pressed = env.fog_enabled if env != null else false
		var cur_wind_str: float = float(RenderingServer.global_shader_parameter_get(&"global_wind_strength"))
		if cur_wind_str > 0.001:
			_saved_wind_strength = cur_wind_str
		var cur_wind_spd: float = float(RenderingServer.global_shader_parameter_get(&"global_wind_speed"))
		if cur_wind_spd > 0.001:
			_saved_wind_speed = cur_wind_spd
		_chk_wind.button_pressed = cur_wind_str > 0.001
		_btn_cloud_mode.disabled = true
		_btn_preset_cycle.disabled = true

	_chk_decals.button_pressed = _decals_visible
	_chk_props.button_pressed = _props_visible

	if _sky_backdrop != null:
		_chk_sky_backdrop.disabled = false
		_chk_sky_backdrop.button_pressed = _sky_backdrop.is_sky_backdrop_visible()
		_chk_underside.disabled = false
		_chk_underside.button_pressed = _sky_backdrop.is_underside_visible()
	elif _island_underside != null:
		_chk_sky_backdrop.disabled = true
		_chk_sky_backdrop.button_pressed = false
		_chk_underside.disabled = false
		_chk_underside.button_pressed = _island_underside.underside_enabled
	else:
		_chk_sky_backdrop.disabled = true
		_chk_sky_backdrop.button_pressed = false
		_chk_underside.disabled = true
		_chk_underside.button_pressed = false

	_syncing_ui = false


func _refresh_metrics() -> void:
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var frame_ms: float = 1000.0 / maxf(1.0, fps)
	var proc_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0

	var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var render_objs: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var vram_mb: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var obj_count: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var node_count: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var phys_active: int = int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	var phys_pairs: int = int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS))

	_fps_label.text = "FPS: %d  (%.2f ms)" % [int(round(fps)), frame_ms]
	if fps >= 55.0:
		_fps_label.add_theme_color_override("font_color", Color(0.42, 0.96, 0.52, 1.0))
	elif fps >= 30.0:
		_fps_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.30, 1.0))
	else:
		_fps_label.add_theme_color_override("font_color", Color(0.98, 0.36, 0.32, 1.0))

	_metrics_label.text = (
		"CPU Process: %.2f ms  |  Physics: %.2f ms\n"
		+ "Draw Calls: %d  |  Render Obje: %d\n"
		+ "Üçgen/Primitif: %d  |  VRAM: %.1f MB\n"
		+ "Düğüm: %d  |  Toplam Obje: %d\n"
		+ "Fizik 3D -> Aktif: %d  |  Çift: %d"
	) % [
		proc_ms, phys_ms,
		draw_calls, render_objs,
		primitives, vram_mb,
		node_count, obj_count,
		phys_active, phys_pairs
	]
	_refresh_char_debug_ui()


func _update_cloud_mode_button() -> void:
	if _lighting_rig == null:
		_btn_cloud_mode.disabled = true
		return
	_btn_cloud_mode.disabled = false
	if _lighting_rig.cloud_shadows_use_ground_shader:
		_btn_cloud_mode.text = "Bulut Modu: Zemin Shader (Hızlı)"
	else:
		_btn_cloud_mode.text = "Bulut Modu: Tam Ekran Depth (Ağır)"


func _update_preset_button() -> void:
	if _btn_preset_cycle == null:
		return
	if _lighting_rig == null:
		_btn_preset_cycle.disabled = true
		_btn_preset_cycle.text = "Atmosfer: Yok"
		return
	_btn_preset_cycle.disabled = false
	_btn_preset_cycle.text = "Atmosfer: %s (Değiştir)" % _lighting_rig.get_preset_display_name()


func _on_preset_cycle_pressed() -> void:
	if not is_instance_valid(_lighting_rig):
		return
	_lighting_rig.cycle_next_preset()
	_sync_toggle_states()


func _on_ssao_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	if is_instance_valid(_lighting_rig):
		_lighting_rig.ssao_enabled = enabled
	elif is_instance_valid(_world_env) and _world_env.environment != null:
		_world_env.environment.ssao_enabled = enabled


func _on_dof_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	if is_instance_valid(_lighting_rig):
		_lighting_rig.dof_enabled = enabled
	elif is_instance_valid(_world_env) and _world_env.camera_attributes is CameraAttributesPractical:
		var attrs: CameraAttributesPractical = _world_env.camera_attributes as CameraAttributesPractical
		attrs.dof_blur_far_enabled = enabled
		attrs.dof_blur_near_enabled = enabled


func _on_glow_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	if is_instance_valid(_lighting_rig):
		_lighting_rig.glow_enabled = enabled
	elif is_instance_valid(_world_env) and _world_env.environment != null:
		_world_env.environment.glow_enabled = enabled


func _on_shadows_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	if is_instance_valid(_lighting_rig):
		_lighting_rig.shadows_enabled = enabled


func _on_clouds_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	if is_instance_valid(_lighting_rig):
		_lighting_rig.cloud_shadows_enabled = enabled
	else:
		_safe_set_global_param(&"global_cloud_shadow_opacity", 0.32 if enabled else 0.0, RenderingServer.GLOBAL_VAR_TYPE_FLOAT)


func _on_cloud_mode_pressed() -> void:
	if not is_instance_valid(_lighting_rig):
		return
	_lighting_rig.cloud_shadows_use_ground_shader = not _lighting_rig.cloud_shadows_use_ground_shader
	_update_cloud_mode_button()


func _on_particles_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	StepDustComponent.particles_globally_enabled = enabled
	CombatEffects.particles_globally_enabled = enabled
	if not enabled:
		StepDustComponent.stop_all_pooled_emitters()
		CombatEffects.stop_all_pooled_particles()
	if is_instance_valid(_lighting_rig):
		if enabled and _lighting_rig.ambient_particle_amount <= 0:
			_lighting_rig.ambient_particle_amount = 32
		_lighting_rig.ambient_particles_enabled = enabled


func _on_wind_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	var target_strength: float = _saved_wind_strength if enabled else 0.0
	var target_speed: float = _saved_wind_speed if enabled else 0.0
	if is_instance_valid(_lighting_rig):
		if enabled and _lighting_rig.wind_direction.length_squared() < 0.0001:
			_lighting_rig.wind_direction = Vector2(1.0, 0.45)
		_lighting_rig.wind_speed = target_speed
		_lighting_rig.wind_strength = target_strength
	else:
		_safe_set_global_param(&"global_wind_speed", target_speed, RenderingServer.GLOBAL_VAR_TYPE_FLOAT)
		_safe_set_global_param(&"global_wind_strength", target_strength, RenderingServer.GLOBAL_VAR_TYPE_FLOAT)


func _on_fog_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	if is_instance_valid(_lighting_rig):
		_lighting_rig.fog_enabled = enabled
	elif is_instance_valid(_world_env) and _world_env.environment != null:
		_world_env.environment.fog_enabled = enabled


func _on_decals_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	_decals_visible = enabled
	CombatEffects.set_blood_decals_visible(enabled)
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var decals: Array[Node] = []
	_collect_nodes_by_type(scene_root, Decal, decals)
	for n: Node in decals:
		if n is Node3D:
			(n as Node3D).visible = enabled


func _on_props_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	_props_visible = enabled
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var props: Array[Node] = []
	_collect_nodes_by_type(scene_root, PropScatterer, props)
	for n: Node in props:
		if n is Node3D:
			(n as Node3D).visible = enabled


func _on_sky_backdrop_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	if is_instance_valid(_sky_backdrop):
		_sky_backdrop.set_sky_backdrop_visible(enabled)


func _on_underside_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	if is_instance_valid(_sky_backdrop):
		_sky_backdrop.set_underside_visible(enabled)
	elif is_instance_valid(_island_underside):
		_island_underside.underside_enabled = enabled


func _on_biome_button_pressed(biome_id: int) -> void:
	if is_instance_valid(GameManager):
		GameManager.transition_to_biome(biome_id as GameManager.BiomeType)


func _on_debug_class_pressed(class_type: UnitClassProfile.UnitClassType) -> void:
	if not is_instance_valid(ProgressionManager):
		return
	var target_level: int = 1
	if ProgressionManager.selected_class_type == class_type:
		target_level = ProgressionManager.get_active_player_class_level()
	ProgressionManager.set_player_class_and_level(class_type, target_level)
	_refresh_char_debug_ui()


func _on_debug_level_pressed(level: int) -> void:
	if not is_instance_valid(ProgressionManager):
		return
	var cur_type: UnitClassProfile.UnitClassType = ProgressionManager.selected_class_type
	ProgressionManager.set_player_class_and_level(cur_type, level)
	_refresh_char_debug_ui()


func _on_debug_level_step(delta_lv: int) -> void:
	if not is_instance_valid(ProgressionManager):
		return
	var cur_type: UnitClassProfile.UnitClassType = ProgressionManager.selected_class_type
	var next_lv: int = clampi(ProgressionManager.get_active_player_class_level() + delta_lv, 1, UnitClassProfile.MAX_CLASS_LEVEL)
	ProgressionManager.set_player_class_and_level(cur_type, next_lv)
	_refresh_char_debug_ui()


func _on_debug_test_attack_pressed() -> void:
	if not is_instance_valid(SquadManager):
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if not is_instance_valid(player_node):
		return
	var vis: BodyVisualComponent = player_node.get_node_or_null("BodyVisualComponent") as BodyVisualComponent
	var combat: MeleeCombatComponent = player_node.get_node_or_null("MeleeCombatComponent") as MeleeCombatComponent
	if vis == null:
		return
	vis.advance_punch_animation()
	vis.set_pose(BodyVisualComponent.Pose.PUNCH)
	vis.restart_pose_animation()
	var dur: float = maxf(0.20, vis.get_pose_animation_length(BodyVisualComponent.Pose.PUNCH))
	if combat != null:
		combat._pose_timer = dur
	var local_dir: Vector3 = (player_node.global_transform.basis.inverse() * vis.facing_dir).normalized()
	vis.play_punch_lunge(local_dir, 0.34, 0.06, maxf(0.08, dur - 0.06))


func _on_debug_test_dodge_pressed() -> void:
	if not is_instance_valid(SquadManager):
		return
	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if not is_instance_valid(player_node):
		return
	var combat: MeleeCombatComponent = player_node.get_node_or_null("MeleeCombatComponent") as MeleeCombatComponent
	var vis: BodyVisualComponent = player_node.get_node_or_null("BodyVisualComponent") as BodyVisualComponent
	if combat != null:
		var incoming_dir: Vector3 = -vis.facing_dir if vis != null else Vector3.LEFT
		combat.trigger_ultra_instinct_dodge(incoming_dir, null)


func _refresh_char_debug_ui() -> void:
	if _char_status_label == null or not is_instance_valid(ProgressionManager):
		return
	var cur_type: UnitClassProfile.UnitClassType = ProgressionManager.selected_class_type
	var cur_level: int = ProgressionManager.get_active_player_class_level()

	for key: Variant in _class_buttons.keys():
		var btn: Button = _class_buttons[key] as Button
		if btn != null:
			var is_sel: bool = (key as UnitClassProfile.UnitClassType) == cur_type
			btn.disabled = is_sel

	if _btn_level_down != null:
		_btn_level_down.disabled = cur_level <= 1
	if _btn_level_up != null:
		_btn_level_up.disabled = cur_level >= UnitClassProfile.MAX_CLASS_LEVEL
	for i: int in range(_level_buttons.size()):
		var lv: int = i + 1
		var lbtn: Button = _level_buttons[i]
		if lbtn != null:
			lbtn.disabled = lv == cur_level

	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID) if is_instance_valid(SquadManager) else null
	var profile: UnitClassProfile = ProgressionManager.get_active_player_class_profile()
	var cls_name: String = profile.display_name if profile != null else "Normal"
	var level_str: String = "" if is_normal else " Lv.%d/5" % cur_level

	if is_instance_valid(player_node) and player_node is Player:
		var p: Player = player_node as Player
		var hp_cur: float = p.health_component.current_hp if is_instance_valid(p.health_component) else 0.0
		var hp_max: float = p.health_component.max_hp if is_instance_valid(p.health_component) else 0.0
		var dmg: float = p.stats.get_effective_damage() if p.stats != null else 0.0
		var cd: float = p.stats.get_effective_attack_cooldown() if p.stats != null else 0.0
		var spd: float = p.speed * (p.stats.move_speed_multiplier if p.stats != null else 1.0)
		var dodge_pct: int = int(round((p.melee_combat_component.dodge_chance if is_instance_valid(p.melee_combat_component) else 0.0) * 100.0))
		var block_pct: int = int(round((p.melee_combat_component.auto_block_chance if is_instance_valid(p.melee_combat_component) else 0.0) * 100.0))
		var atk_count: int = p.body_visual.punch_animations.size() if is_instance_valid(p.body_visual) else 0
		_char_status_label.text = (
			"Aktif: %s%s\n"
			+ "Can: %.1f / %.1f  |  Hız: %.1f\n"
			+ "Hasar: %.2f  |  Saldırı CD: %.2fs\n"
			+ "Kaçınma: %%%d  |  Blok: %%%d\n"
			+ "Saldırı Animasyonu Sayısı: %d"
		) % [cls_name, level_str, hp_cur, hp_max, spd, dmg, cd, dodge_pct, block_pct, atk_count]
	else:
		_char_status_label.text = "Aktif: %s%s\n(Oyuncu sahnede bekleniyor)" % [cls_name, level_str]


func _safe_set_global_param(
	param_name: StringName,
	value: Variant,
	param_type: RenderingServer.GlobalShaderParameterType
) -> void:
	if Engine.is_editor_hint() and not RenderingServer.global_shader_parameter_get_list().has(String(param_name)):
		RenderingServer.global_shader_parameter_add(param_name, param_type, value)
	RenderingServer.global_shader_parameter_set(param_name, value)


# --- TEST DEBUG paneli (ordu / oyuncu / stat / dünya hileleri) -------------------

func _build_test_debug_panel(base_style: StyleBoxFlat) -> void:
	_test_debug_panel = PanelContainer.new()
	_test_debug_panel.name = "TestDebugPanel"
	_test_debug_panel.custom_minimum_size = Vector2(300.0, 0.0)
	_test_debug_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_test_debug_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_test_debug_panel.add_theme_stylebox_override("panel", base_style.duplicate())
	_root_hbox.add_child(_test_debug_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	_test_debug_panel.add_child(vbox)

	var title := Label.new()
	title.text = "TEST DEBUG"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(1.0, 0.78, 0.25, 1.0))
	vbox.add_child(title)

	_test_status_label = Label.new()
	_test_status_label.add_theme_font_size_override("font_size", 11)
	_test_status_label.add_theme_color_override("font_color", Color(0.90, 0.94, 0.98, 1.0))
	vbox.add_child(_test_status_label)

	# Ordu
	_add_section_title(vbox, "Ordu (Safına Asker Ekle):")
	var army_grid: GridContainer = _add_button_grid(vbox, 2)
	_add_grid_button(army_grid, "+1 Asker", _on_debug_add_recruits.bind(1, -1))
	_add_grid_button(army_grid, "+5 Asker", _on_debug_add_recruits.bind(5, -1))
	_add_grid_button(army_grid, "+1 Small", _on_debug_add_recruits.bind(1, int(UnitClassProfile.UnitClassType.SMALL)))
	_add_grid_button(army_grid, "+1 Medium", _on_debug_add_recruits.bind(1, int(UnitClassProfile.UnitClassType.MEDIUM)))
	_add_grid_button(army_grid, "+1 Large", _on_debug_add_recruits.bind(1, int(UnitClassProfile.UnitClassType.LARGE)))
	_add_grid_button(army_grid, "+1 King", _on_debug_add_recruits.bind(1, int(UnitClassProfile.UnitClassType.KING)))
	_add_grid_button(army_grid, "Orduyu İyileştir", _on_debug_heal_army)
	_add_grid_button(army_grid, "Orduyu Öldür", _on_debug_kill_army)

	# Oyuncu
	_add_section_title(vbox, "Oyuncu:")
	_chk_god_mode = CheckButton.new()
	_chk_god_mode.text = "Ölümsüzlük (God Mode)"
	_chk_god_mode.focus_mode = Control.FOCUS_NONE
	_chk_god_mode.add_theme_font_size_override("font_size", 11)
	_chk_god_mode.toggled.connect(_on_debug_god_mode_toggled)
	vbox.add_child(_chk_god_mode)
	var player_grid: GridContainer = _add_button_grid(vbox, 3)
	_add_grid_button(player_grid, "Can Doldur", _on_debug_player_heal_full)
	_add_grid_button(player_grid, "-1 Can", _on_debug_player_damage.bind(1.0))
	_add_grid_button(player_grid, "+1 Max Kalp", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_MAX_HP_FLAT, 1.0))
	_add_grid_button(player_grid, "Regen +1", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_REGEN_LEVEL, 1.0))
	_add_grid_button(player_grid, "Regen -1", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_REGEN_LEVEL, -1.0))
	_add_grid_button(player_grid, "Bonus Sıfırla", _on_debug_reset_bonuses)

	# Stat kartları
	_add_section_title(vbox, "Stat Kartları (Anında):")
	var stat_grid: GridContainer = _add_button_grid(vbox, 3)
	_add_grid_button(stat_grid, "Hasar +20%", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_DAMAGE_PCT, 20.0))
	_add_grid_button(stat_grid, "Hız +15%", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_MOVE_SPEED_PCT, 15.0))
	_add_grid_button(stat_grid, "CD -15%", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_COOLDOWN_DOWN_PCT, 15.0))
	_add_grid_button(stat_grid, "CD +15%", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_COOLDOWN_UP_PCT, 15.0))
	_add_grid_button(stat_grid, "Dodge +10%", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_DODGE_CHANCE_PCT, 10.0))
	_add_grid_button(stat_grid, "Recruit +10%", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_RECRUIT_CHANCE_PCT, 10.0))
	_add_grid_button(stat_grid, "Blok +10%", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_BLOCK_CHANCE_PCT, 10.0))
	_add_grid_button(stat_grid, "İnfaz +10%", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_INSTANT_DEATH_CHANCE_PCT, 10.0))
	_add_grid_button(stat_grid, "Kral +10%", _on_debug_effect.bind(CardEffectEntry.EffectType.PLAYER_KING_RECRUIT_PCT, 10.0))

	# Dünya / raund
	_add_section_title(vbox, "Dünya / Raund:")
	var world_grid: GridContainer = _add_button_grid(vbox, 2)
	_add_grid_button(world_grid, "Yakına 3 Nötr", _on_debug_spawn_neutrals.bind(3))
	_add_grid_button(world_grid, "Yakındakileri Öldür", _on_debug_kill_nearby_enemies.bind(9.0))
	_add_grid_button(world_grid, "Tüm Nötrleri Öldür", _on_debug_kill_all_neutrals)
	_add_grid_button(world_grid, "Rakip Lideri Öldür", _on_debug_kill_rival_leader)
	_add_grid_button(world_grid, "Evrim Hazır", _on_debug_evolution_ready)
	_add_grid_button(world_grid, "Raundu Bitir", _on_debug_finish_round)


func _add_section_title(parent: Control, text: String) -> void:
	var sep := HSeparator.new()
	parent.add_child(sep)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.68, 0.86, 1.0, 1.0))
	parent.add_child(l)


func _add_button_grid(parent: Control, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	parent.add_child(grid)
	return grid


func _add_grid_button(grid: GridContainer, text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 11)
	btn.pressed.connect(callback)
	grid.add_child(btn)
	return btn


func _refresh_test_debug_ui() -> void:
	if _test_status_label == null or not is_instance_valid(SquadManager):
		return
	var squad: int = SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID).size()
	var regen_lv: int = int(ProgressionManager.get("player_regen_level")) if is_instance_valid(ProgressionManager) else 0
	var regen_ps: float = ProgressionManager.get_player_regen_per_second() if is_instance_valid(ProgressionManager) else 0.0
	var recruit_pct: int = int(round(ProgressionManager.get_recruit_chance_for_faction(SquadManager.PLAYER_FACTION_ID) * 100.0)) if is_instance_valid(ProgressionManager) else 0
	var p: Player = _debug_get_player()
	var god: bool = p != null and is_instance_valid(p.health_component) and p.health_component.god_mode
	var mode_str: String = "-" if p == null else ("PIVOT" if p.is_pivot_mode() else "Bireysel")
	_test_status_label.text = (
		"Ordu: %d asker  |  Mod: %s\n"
		+ "Regen Lv: %d (%.2f kalp/sn)  |  Recruit: %%%d\n"
		+ "Ölümsüz: %s"
	) % [squad, mode_str, regen_lv, regen_ps, recruit_pct, "AÇIK" if god else "kapalı"]
	if _chk_god_mode != null and _chk_god_mode.button_pressed != god:
		_chk_god_mode.set_pressed_no_signal(god)


func _debug_get_player() -> Player:
	if not is_instance_valid(SquadManager):
		return null
	var leader: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	return leader as Player if leader is Player else null


func _debug_get_spawner() -> EnemySpawner:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return null
	return _find_node_by_type(scene_root, EnemySpawner) as EnemySpawner


## Bir birimi debug amaçlı anında öldürür (normal ölüm akışı: recruit zarı, kill feed vb. çalışır).
func _debug_kill_unit(unit: Node3D, killer: Node3D, killer_faction_id: int) -> void:
	var h: HealthComponent = SquadManager.get_unit_health(unit)
	if h == null or h.is_dead:
		return
	h.god_mode = false
	h.set("_invulnerable_timer", 0.0)
	h.take_damage(h.current_hp + 999.0, killer, killer_faction_id)


func _on_debug_add_recruits(count: int, class_type_int: int) -> void:
	var p: Player = _debug_get_player()
	var spawner: EnemySpawner = _debug_get_spawner()
	if p == null or spawner == null:
		push_warning("Debug: oyuncu veya EnemySpawner bulunamadı.")
		return
	var types: Array[UnitClassProfile.UnitClassType] = [
		UnitClassProfile.UnitClassType.SMALL,
		UnitClassProfile.UnitClassType.MEDIUM,
		UnitClassProfile.UnitClassType.LARGE,
	]
	for i: int in range(count):
		var ctype: UnitClassProfile.UnitClassType = types[randi() % types.size()]
		if class_type_int >= 0:
			ctype = class_type_int as UnitClassProfile.UnitClassType
		var unit: Unit = spawner.debug_spawn_unit_near(p.global_position, ctype)
		if unit == null:
			continue
		# Gerçek recruit akışı: kill feed'e "by Player" + el ikonu düşer, sonra safa katılır.
		unit.health_component.last_attacker = p
		SquadManager.notify_enemy_killed(unit, SquadManager.NEUTRAL_FACTION_ID, SquadManager.PLAYER_FACTION_ID, true)
		SquadManager.convert_unit(unit, SquadManager.PLAYER_FACTION_ID)
		unit.health_component.reset_health()


func _on_debug_heal_army() -> void:
	for m: Node3D in SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID):
		var h: HealthComponent = SquadManager.get_unit_health(m)
		if h != null and not h.is_dead:
			h.heal(h.max_hp)


func _on_debug_kill_army() -> void:
	for m: Node3D in SquadManager.get_faction_members(SquadManager.PLAYER_FACTION_ID).duplicate():
		if m is Player:
			continue
		_debug_kill_unit(m, null, SquadManager.NEUTRAL_FACTION_ID)


func _on_debug_god_mode_toggled(enabled: bool) -> void:
	var p: Player = _debug_get_player()
	if p != null and is_instance_valid(p.health_component):
		p.health_component.god_mode = enabled


func _on_debug_player_heal_full() -> void:
	var p: Player = _debug_get_player()
	if p != null and is_instance_valid(p.health_component):
		p.health_component.heal(p.health_component.max_hp)


func _on_debug_player_damage(amount: float) -> void:
	var p: Player = _debug_get_player()
	if p == null or not is_instance_valid(p.health_component):
		return
	var h: HealthComponent = p.health_component
	var was_god: bool = h.god_mode
	h.god_mode = false
	h.set("_invulnerable_timer", 0.0)
	h.take_damage(amount, null, SquadManager.NEUTRAL_FACTION_ID)
	h.god_mode = was_god


func _on_debug_effect(effect_type: CardEffectEntry.EffectType, value: float) -> void:
	if is_instance_valid(ProgressionManager):
		ProgressionManager.debug_apply_effect(effect_type, value)
	_refresh_test_debug_ui()


func _on_debug_reset_bonuses() -> void:
	if is_instance_valid(ProgressionManager):
		ProgressionManager.debug_reset_player_bonuses()
	_refresh_test_debug_ui()


func _on_debug_spawn_neutrals(count: int) -> void:
	var p: Player = _debug_get_player()
	var spawner: EnemySpawner = _debug_get_spawner()
	if p == null or spawner == null:
		return
	var types: Array[UnitClassProfile.UnitClassType] = [
		UnitClassProfile.UnitClassType.SMALL,
		UnitClassProfile.UnitClassType.MEDIUM,
		UnitClassProfile.UnitClassType.LARGE,
	]
	for i: int in range(count):
		spawner.debug_spawn_unit_near(p.global_position, types[randi() % types.size()], 3.0, 5.5)


func _on_debug_kill_nearby_enemies(radius: float) -> void:
	var p: Player = _debug_get_player()
	if p == null:
		return
	var r_sq: float = radius * radius
	var victims: Array[Node3D] = []
	for fid: int in _debug_all_enemy_faction_ids():
		for m: Node3D in SquadManager.get_faction_members(fid):
			if is_instance_valid(m) and m.global_position.distance_squared_to(p.global_position) <= r_sq:
				victims.append(m)
		var leader: Node3D = SquadManager.get_faction_leader(fid)
		if is_instance_valid(leader) and leader.global_position.distance_squared_to(p.global_position) <= r_sq:
			victims.append(leader)
	for v: Node3D in victims:
		_debug_kill_unit(v, p, SquadManager.PLAYER_FACTION_ID)


func _on_debug_kill_all_neutrals() -> void:
	var p: Player = _debug_get_player()
	for m: Node3D in SquadManager.get_faction_members(SquadManager.NEUTRAL_FACTION_ID).duplicate():
		_debug_kill_unit(m, p, SquadManager.PLAYER_FACTION_ID)


func _on_debug_kill_rival_leader() -> void:
	var p: Player = _debug_get_player()
	for fid: int in SquadManager.get_active_rival_factions():
		var leader: Node3D = SquadManager.get_faction_leader(fid)
		if is_instance_valid(leader):
			_debug_kill_unit(leader, p, SquadManager.PLAYER_FACTION_ID)
			return


func _debug_all_enemy_faction_ids() -> Array[int]:
	var ids: Array[int] = [SquadManager.NEUTRAL_FACTION_ID]
	for fid: int in SquadManager.get_active_rival_factions():
		ids.append(fid)
	return ids


func _on_debug_evolution_ready() -> void:
	if is_instance_valid(ProgressionManager):
		ProgressionManager.debug_set_evolution_ready()


func _on_debug_finish_round() -> void:
	if is_instance_valid(ProgressionManager):
		ProgressionManager.debug_finish_round()
