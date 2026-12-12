extends CanvasLayer

## F3 tuşuyla açılıp kapanan hafif Canlı Performans ve Görsel Efekt Teşhis Paneli.
## Kapalıyken _process devre dışıdır (0 CPU/UI maliyeti).

const UPDATE_INTERVAL_SEC: float = 0.25

var _panel: PanelContainer = null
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


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_panel.visible = false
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


func _toggle_overlay() -> void:
	if _panel == null:
		return
	var show_panel: bool = not _panel.visible
	_panel.visible = show_panel
	set_process(show_panel)
	if show_panel:
		_resolve_scene_targets()
		_sync_toggle_states()
		_update_accum = 0.0
		_refresh_metrics()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "PerfOverlayPanel"
	_panel.position = Vector2(14.0, 14.0)
	_panel.custom_minimum_size = Vector2(310.0, 0.0)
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
	add_child(_panel)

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

	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	_lighting_rig = _find_node_by_type(scene_root, LightingAtmosphere) as LightingAtmosphere
	if _lighting_rig != null and _lighting_rig.world_environment != null:
		_world_env = _lighting_rig.world_environment
	else:
		_world_env = _find_node_by_type(scene_root, WorldEnvironment) as WorldEnvironment
	_sky_backdrop = _find_node_by_type(scene_root, SkyBackdropController) as SkyBackdropController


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
		RenderingServer.global_shader_parameter_set(&"global_cloud_shadow_opacity", 0.32 if enabled else 0.0)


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
		RenderingServer.global_shader_parameter_set(&"global_wind_speed", target_speed)
		RenderingServer.global_shader_parameter_set(&"global_wind_strength", target_strength)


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


func _on_biome_button_pressed(biome_id: int) -> void:
	if is_instance_valid(GameManager):
		GameManager.transition_to_biome(biome_id as GameManager.BiomeType)
