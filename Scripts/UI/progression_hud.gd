class_name ProgressionHUD
extends CanvasLayer

var _label: Label = null
var _panel: PanelContainer = null
var _banner_panel: PanelContainer = null
var _banner_label: Label = null
var _banner_tween: Tween = null
var _hover_inspector: UnitHoverInspectorUI = null

# Ekran dışından girip üst-ortada birbirine değen sağ & sol süre sprite'ları
var _approach_root: Control = null
var _left_sprite: TextureRect = null
var _right_sprite: TextureRect = null

var _left_tex: Texture2D = null
var _right_tex: Texture2D = null
var _left_glow_tex: Texture2D = null
var _right_glow_tex: Texture2D = null
var _default_left_tex: Texture2D = null
var _default_right_tex: Texture2D = null

var _sprite_size: Vector2 = Vector2(96.0, 96.0)
var _top_margin: float = 16.0
var _meeting_overlap_px: float = 0.0
var _flip_right_h: bool = false
var _glow_color: Color = Color(1.0, 0.88, 0.30, 1.0)

var _progress: float = 0.0
var _last_layout_progress: float = -1.0
var _last_layout_vp_w: float = -1.0
var _is_glowing: bool = false
var _glow_time: float = 0.0
var _flash_tween: Tween = null


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_default_placeholder_textures()
	_build_ui()
	_apply_sprite_textures()
	_update_approach_positions(true)
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	set_process(false)


func _on_viewport_resized() -> void:
	_update_approach_positions(true)


func _process(delta: float) -> void:
	if not is_instance_valid(_left_sprite) or not is_instance_valid(_right_sprite):
		set_process(false)
		return

	if _is_glowing:
		_glow_time += delta * 5.0
		var pulse: float = 0.5 + 0.5 * sin(_glow_time)
		var boost: float = 1.05 + pulse * 0.45
		var glow_mod := Color(
			lerpf(1.0, _glow_color.r * boost, 0.55 + pulse * 0.35),
			lerpf(1.0, _glow_color.g * boost, 0.55 + pulse * 0.35),
			lerpf(1.0, _glow_color.b * boost, 0.55 + pulse * 0.35),
			1.0
		)
		_left_sprite.self_modulate = Color.WHITE if _left_glow_tex != null else glow_mod
		_right_sprite.self_modulate = Color.WHITE if _right_glow_tex != null else glow_mod
	else:
		_glow_time = 0.0
		_left_sprite.self_modulate = Color.WHITE
		_right_sprite.self_modulate = Color.WHITE
		set_process(false)


func configure_approach_sprites(
	left_tex: Texture2D,
	right_tex: Texture2D,
	left_glow_tex: Texture2D,
	right_glow_tex: Texture2D,
	sprite_size: Vector2,
	top_margin: float,
	meeting_overlap_px: float,
	flip_right_h: bool,
	glow_color: Color
) -> void:
	_left_tex = left_tex
	_right_tex = right_tex
	_left_glow_tex = left_glow_tex
	_right_glow_tex = right_glow_tex
	_sprite_size = Vector2(maxf(24.0, sprite_size.x), maxf(24.0, sprite_size.y))
	_top_margin = top_margin
	_meeting_overlap_px = meeting_overlap_px
	_flip_right_h = flip_right_h
	_glow_color = glow_color

	_apply_sprite_textures()
	_update_approach_positions(true)


func update_round_timer(
	progress: float,
	_remaining_seconds: float,
	_total_seconds: float,
	_kills: int,
	_required: int,
	is_glowing: bool
) -> void:
	_progress = clampf(progress, 0.0, 1.0)
	var glow_changed: bool = (_is_glowing != is_glowing)
	_is_glowing = is_glowing
	if glow_changed:
		_apply_sprite_textures()
		if _is_glowing:
			set_process(true)
		else:
			_glow_time = 0.0
			if is_instance_valid(_left_sprite):
				_left_sprite.self_modulate = Color.WHITE
			if is_instance_valid(_right_sprite):
				_right_sprite.self_modulate = Color.WHITE
			set_process(false)
	_update_approach_positions(false)


func play_meeting_flash() -> void:
	if not is_instance_valid(_left_sprite) or not is_instance_valid(_right_sprite):
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	_left_sprite.pivot_offset = _sprite_size * 0.5
	_right_sprite.pivot_offset = _sprite_size * 0.5
	_flash_tween = create_tween().set_parallel(true)
	_flash_tween.tween_property(_left_sprite, "scale", Vector2(1.16, 1.16), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_property(_right_sprite, "scale", Vector2(1.16, 1.16), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.chain().set_parallel(true)
	_flash_tween.tween_property(_left_sprite, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_property(_right_sprite, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func update_display(
	level: int,
	recruits: int,
	required: int,
	class_name_text: String,
	room_name: String = "",
	mutation_count: int = 0,
	biome_name: String = ""
) -> void:
	if _label == null:
		return
	var parts: Array[String] = []
	if not biome_name.is_empty():
		parts.append(biome_name)
	parts.append("El %d" % level)
	parts.append("%d / %d" % [recruits, required])
	parts.append(class_name_text)
	if not room_name.is_empty():
		parts.append(room_name)
	if mutation_count > 0:
		parts.append("Kart %d" % mutation_count)
	_label.text = "   •   ".join(parts)


func show_banner(text: String, accent: Color = Color(0.75, 0.78, 0.84, 1.0), duration: float = 2.6) -> void:
	if not is_instance_valid(_banner_panel) or not is_instance_valid(_banner_label):
		return
	_banner_label.text = text
	var style: StyleBoxFlat = _banner_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		style.border_color = Color(accent.r, accent.g, accent.b, 0.55)

	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()

	_banner_panel.visible = true
	_banner_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_panel, "modulate:a", 1.0, 0.28) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(maxf(0.8, duration))
	_banner_tween.tween_property(_banner_panel, "modulate:a", 0.0, 0.45) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_banner_tween.tween_callback(func() -> void:
		if is_instance_valid(_banner_panel):
			_banner_panel.visible = false
	)


func set_hud_visible(should_show: bool) -> void:
	visible = should_show


func _apply_sprite_textures() -> void:
	if not is_instance_valid(_left_sprite) or not is_instance_valid(_right_sprite):
		return

	var use_left: Texture2D = _left_glow_tex if (_is_glowing and _left_glow_tex != null) else _left_tex
	var use_right: Texture2D = _right_glow_tex if (_is_glowing and _right_glow_tex != null) else _right_tex

	if use_left == null:
		use_left = _default_left_tex
	var auto_mirror_right: bool = false
	if use_right == null:
		if _left_tex != null:
			use_right = use_left
			auto_mirror_right = true
		else:
			use_right = _default_right_tex

	_left_sprite.texture = use_left
	_right_sprite.texture = use_right
	_right_sprite.flip_h = _flip_right_h or auto_mirror_right

	_left_sprite.size = _sprite_size
	_right_sprite.size = _sprite_size
	_left_sprite.custom_minimum_size = _sprite_size
	_right_sprite.custom_minimum_size = _sprite_size
	_left_sprite.pivot_offset = _sprite_size * 0.5
	_right_sprite.pivot_offset = _sprite_size * 0.5


func _update_approach_positions(force: bool = false) -> void:
	if not is_instance_valid(_left_sprite) or not is_instance_valid(_right_sprite):
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	var vp_w: float = maxf(1.0, vp_size.x)
	if not force and absf(_progress - _last_layout_progress) < 0.0005 and absf(vp_w - _last_layout_vp_w) < 0.5:
		return
	_last_layout_progress = _progress
	_last_layout_vp_w = vp_w
	var center_x: float = vp_w * 0.5
	var w: float = _sprite_size.x
	var half_overlap: float = _meeting_overlap_px * 0.5

	# progress = 0.0 -> tamamen ekran dışından başlar (-w ve vp_w)
	# progress = 1.0 -> tam ekranın üst-ortasında birbirine değerler
	var left_start_x: float = -w
	var left_end_x: float = center_x - w + half_overlap
	var right_start_x: float = vp_w
	var right_end_x: float = center_x - half_overlap

	_left_sprite.position = Vector2(lerpf(left_start_x, left_end_x, _progress), _top_margin)
	_right_sprite.position = Vector2(lerpf(right_start_x, right_end_x, _progress), _top_margin)


func _build_ui() -> void:
	# 1. Ekranın üstünde sağdan ve soldan birbirine yaklaşan 2 sprite katmanı
	_approach_root = Control.new()
	_approach_root.name = "ApproachSpritesRoot"
	_approach_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_approach_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_approach_root.clip_contents = false
	add_child(_approach_root)

	_left_sprite = TextureRect.new()
	_left_sprite.name = "LeftApproachSprite"
	_left_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_left_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_left_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_left_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_approach_root.add_child(_left_sprite)

	_right_sprite = TextureRect.new()
	_right_sprite.name = "RightApproachSprite"
	_right_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_right_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_right_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_right_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_approach_root.add_child(_right_sprite)

	# 2. Sol-üst minimal yarı şeffaf gri bilgi etiketi
	var margin := MarginContainer.new()
	margin.name = "HUDMargin"
	margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.17, 0.20, 0.56)
	style.border_color = Color(1.0, 1.0, 1.0, 0.16)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	_panel.add_theme_stylebox_override("panel", style)
	margin.add_child(_panel)

	_label = Label.new()
	_label.text = "El 1   •   0 / 1   •   Small Lv.1"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", Color(0.92, 0.93, 0.96, 0.92))
	_panel.add_child(_label)

	# 3. Üst-orta sade bildirim şeridi (biyom geçişleri vb.)
	var banner_holder := MarginContainer.new()
	banner_holder.name = "BannerHolder"
	banner_holder.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_holder.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner_holder.add_theme_constant_override("margin_top", 126)
	banner_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner_holder)

	_banner_panel = PanelContainer.new()
	_banner_panel.visible = false
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var banner_style := StyleBoxFlat.new()
	banner_style.bg_color = Color(0.15, 0.16, 0.19, 0.68)
	banner_style.border_color = Color(1.0, 1.0, 1.0, 0.22)
	banner_style.set_border_width_all(1)
	banner_style.set_corner_radius_all(12)
	banner_style.content_margin_left = 24.0
	banner_style.content_margin_right = 24.0
	banner_style.content_margin_top = 10.0
	banner_style.content_margin_bottom = 10.0
	_banner_panel.add_theme_stylebox_override("panel", banner_style)
	banner_holder.add_child(_banner_panel)

	# 4. Sağ-üst: Fare ile karakterlerin üzerine gelindiğinde açılan yazısız (ikonlu) profil paneli
	_hover_inspector = UnitHoverInspectorUI.new()
	add_child(_hover_inspector)

	_banner_label = Label.new()
	_banner_label.text = ""
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_label.add_theme_font_size_override("font_size", 20)
	_banner_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.96))
	_banner_panel.add_child(_banner_label)


func _build_default_placeholder_textures() -> void:
	# Kullanıcı kendi sprite'larını atayana kadar temiz, modern şeffaf-gri ok/kapsül yer tutucu üret.
	var w: int = 48
	var h: int = 48
	var img_l := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img_l.fill(Color(0.0, 0.0, 0.0, 0.0))

	var cy: float = float(h) * 0.5
	for y: int in range(h):
		var dy: float = absf(float(y) + 0.5 - cy)
		for x: int in range(w):
			# Sağa bakan keskin şık ok/kanat şekli (sol sprite)
			var half_thick: float = lerpf(8.0, 1.5, clampf(float(x) / float(w - 1), 0.0, 1.0))
			if x >= 4 and x <= w - 2 and dy <= half_thick:
				var edge_dist: float = half_thick - dy
				var is_border: bool = edge_dist < 1.3 or x == 4 or x >= w - 3
				var col: Color = Color(0.92, 0.94, 0.98, 0.92) if is_border else Color(0.55, 0.58, 0.64, 0.72)
				img_l.set_pixel(x, y, col)

	_default_left_tex = ImageTexture.create_from_image(img_l)

	var img_r: Image = img_l.duplicate() as Image
	img_r.flip_x()
	_default_right_tex = ImageTexture.create_from_image(img_r)
