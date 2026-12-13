class_name MainMenu
extends Control

## Ana Menü: Oyna, Başarımlar, İstatistikler, Ayarlar, Çıkış.
## Başarım ve istatistik verilerini StatsManager'dan, tanımları AchievementCatalog'dan okur.

const TITLE_FONT: Font = preload("res://Fonts/ka1.ttf")

enum Page { HOME, ACHIEVEMENTS, STATS }

@export_group("Görünüm")
@export var title_text: String = "THE BOND"
@export var subtitle_text: String = "Ordunu kur, adayı fethet."
@export var bg_top_color: Color = Color(0.09, 0.12, 0.16, 1.0)
@export var bg_bottom_color: Color = Color(0.04, 0.05, 0.07, 1.0)
@export var accent_color: Color = Color(1.0, 0.84, 0.30, 1.0)
@export_range(1, 5) var achievement_columns: int = 3

const TEXT_MAIN := Color(0.95, 0.96, 0.98, 0.96)
const TEXT_DIM := Color(0.70, 0.73, 0.79, 0.85)
const TEXT_GOOD := Color(0.55, 1.0, 0.60, 0.95)

var _page: Page = Page.HOME
var _ach_filter: String = ""
var _content: VBoxContainer = null
var _summary_label: Label = null
var _nav_buttons: Dictionary = {}
var _reset_armed: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var tree: SceneTree = get_tree()
	tree.paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(SquadManager):
		SquadManager.set_match_state(SquadManager.MatchState.INTRO)
	if is_instance_valid(ProgressionManager) and ProgressionManager.has_method("set_gameplay_ui_visible"):
		ProgressionManager.set_gameplay_ui_visible(false)
	if is_instance_valid(StatsManager):
		StatsManager.stats_reset.connect(_refresh_page)
	_build_layout()
	_show_page(Page.HOME)


# --- Yerleşim --------------------------------------------------------------------

func _build_layout() -> void:
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var grad := Gradient.new()
	grad.set_color(0, bg_top_color)
	grad.set_color(1, bg_bottom_color)
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0.5, 0.0)
	grad_tex.fill_to = Vector2(0.5, 1.0)
	bg.texture = grad_tex
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 48)
	margin.add_child(row)

	# Sol sütun: başlık + navigasyon
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(380.0, 0.0)
	left.add_theme_constant_override("separation", 14)
	row.add_child(left)

	var title := Label.new()
	title.text = title_text
	title.add_theme_font_override("font", TITLE_FONT)
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", accent_color)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 5)
	left.add_child(title)

	var subtitle := Label.new()
	subtitle.text = subtitle_text
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", TEXT_DIM)
	left.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 36.0)
	left.add_child(spacer)

	var play_btn := _make_nav_button("OYNA", true)
	play_btn.pressed.connect(_on_play_pressed)
	left.add_child(play_btn)
	play_btn.grab_focus.call_deferred()

	for entry: Array in [["Ana Sayfa", Page.HOME], ["Başarımlar", Page.ACHIEVEMENTS], ["İstatistikler", Page.STATS]]:
		var b := _make_nav_button(String(entry[0]), false)
		var target_page: Page = entry[1] as Page
		b.pressed.connect(func() -> void: _show_page(target_page))
		_nav_buttons[target_page] = b
		left.add_child(b)

	var settings_btn := _make_nav_button("Ayarlar", false)
	settings_btn.pressed.connect(func() -> void:
		if is_instance_valid(AudioManager):
			AudioManager.open_settings_menu()
	)
	left.add_child(settings_btn)

	var quit_btn := _make_nav_button("Çıkış", false)
	quit_btn.pressed.connect(func() -> void:
		if is_instance_valid(StatsManager):
			StatsManager.save_profile()
		get_tree().quit()
	)
	left.add_child(quit_btn)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(fill)

	_summary_label = Label.new()
	_summary_label.add_theme_font_size_override("font_size", 15)
	_summary_label.add_theme_color_override("font_color", TEXT_DIM)
	left.add_child(_summary_label)

	# Sağ: içerik paneli
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.13, 0.14, 0.17, 0.82), Color(1, 1, 1, 0.14), 18, 28))
	row.add_child(panel)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 16)
	panel.add_child(_content)


func _show_page(page: Page) -> void:
	_page = page
	_reset_armed = false
	for p: Variant in _nav_buttons.keys():
		var b: Button = _nav_buttons[p] as Button
		b.add_theme_color_override("font_color", accent_color if int(p) == int(page) else TEXT_MAIN)
	_refresh_page()


func _refresh_page() -> void:
	for c: Node in _content.get_children():
		c.queue_free()
	_update_summary()
	match _page:
		Page.HOME: _build_home()
		Page.ACHIEVEMENTS: _build_achievements()
		Page.STATS: _build_stats()


func _update_summary() -> void:
	if not is_instance_valid(StatsManager):
		_summary_label.text = ""
		return
	_summary_label.text = "Başarımlar: %d / %d\nToplam mesafe: %s\nEn yüksek el: %s" % [
		StatsManager.get_unlocked_count(),
		AchievementCatalog.ACHIEVEMENTS.size(),
		AchievementCatalog.format_stat("distance_m", StatsManager.get_stat("distance_m")),
		AchievementCatalog.format_stat("best_round", StatsManager.get_stat("best_round")),
	]


# --- Ana Sayfa -----------------------------------------------------------------

func _build_home() -> void:
	_content.add_child(_make_header("Kalıcı Bonusların", "Açtığın her başarım, her koşuda seni güçlendirir."))

	var totals: Dictionary = StatsManager.get_reward_totals() if is_instance_valid(StatsManager) else {}
	var bonus_flow := HFlowContainer.new()
	bonus_flow.add_theme_constant_override("h_separation", 10)
	bonus_flow.add_theme_constant_override("v_separation", 10)
	_content.add_child(bonus_flow)
	if totals.is_empty():
		bonus_flow.add_child(_make_label("Henüz bonus yok. İlk başarımını açmak için oyna!", 16, TEXT_DIM))
	else:
		var keys: Array = totals.keys()
		keys.sort()
		for r: Variant in keys:
			var chip := PanelContainer.new()
			chip.add_theme_stylebox_override("panel", _panel_style(Color(0.20, 0.30, 0.22, 0.65), Color(0.55, 1.0, 0.6, 0.35), 10, 10))
			chip.add_child(_make_label(AchievementCatalog.format_reward(int(r), float(totals[r])), 16, TEXT_GOOD))
			bonus_flow.add_child(chip)

	_content.add_child(_make_header("Sıradaki Hedefler", "Açılmaya en yakın başarımlar."))
	var next_list: Array[Dictionary] = []
	for ach: Dictionary in AchievementCatalog.ACHIEVEMENTS:
		if is_instance_valid(StatsManager) and StatsManager.is_unlocked(String(ach["id"])):
			continue
		next_list.append(ach)
	next_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _progress_of(a) > _progress_of(b)
	)
	var grid := GridContainer.new()
	grid.columns = achievement_columns
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	_content.add_child(grid)
	for i: int in mini(achievement_columns * 2, next_list.size()):
		grid.add_child(_make_achievement_card(next_list[i]))
	if next_list.is_empty():
		_content.add_child(_make_label("Tüm başarımları açtın. Efsanesin!", 18, accent_color))


# --- Başarımlar ----------------------------------------------------------------

func _build_achievements() -> void:
	var unlocked_count: int = StatsManager.get_unlocked_count() if is_instance_valid(StatsManager) else 0
	_content.add_child(_make_header("Başarımlar", "%d / %d açıldı — ödüller kalıcıdır ve anında uygulanır." % [unlocked_count, AchievementCatalog.ACHIEVEMENTS.size()]))

	var filter_row := HFlowContainer.new()
	filter_row.add_theme_constant_override("h_separation", 8)
	filter_row.add_theme_constant_override("v_separation", 8)
	_content.add_child(filter_row)
	var cats: Array[String] = [""]
	for c: Variant in AchievementCatalog.CATEGORY_COLORS.keys():
		cats.append(String(c))
	for cat: String in cats:
		var b := _make_small_button("Tümü" if cat.is_empty() else cat)
		var col: Color = accent_color if cat.is_empty() else AchievementCatalog.get_category_color(cat)
		if cat == _ach_filter:
			b.add_theme_color_override("font_color", col)
			var st: StyleBoxFlat = (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
			st.border_color = col
			b.add_theme_stylebox_override("normal", st)
		b.pressed.connect(func() -> void:
			_ach_filter = cat
			_refresh_page()
		)
		filter_row.add_child(b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = achievement_columns
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)

	var list: Array[Dictionary] = []
	for ach: Dictionary in AchievementCatalog.ACHIEVEMENTS:
		if _ach_filter.is_empty() or String(ach["cat"]) == _ach_filter:
			list.append(ach)
	for ach: Dictionary in list:
		grid.add_child(_make_achievement_card(ach))


func _progress_of(ach: Dictionary) -> float:
	return StatsManager.get_achievement_progress(ach) if is_instance_valid(StatsManager) else 0.0


func _make_achievement_card(ach: Dictionary) -> Control:
	var is_open: bool = is_instance_valid(StatsManager) and StatsManager.is_unlocked(String(ach["id"]))
	var cat: String = String(ach["cat"])
	var cat_col: Color = AchievementCatalog.get_category_color(cat)
	var stat_key: String = String(ach["stat"])
	var target: float = float(ach["target"])
	var current: float = StatsManager.get_stat(stat_key) if is_instance_valid(StatsManager) else 0.0

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(280.0, 0.0)
	var style := _panel_style(
		Color(0.20, 0.21, 0.25, 0.92) if is_open else Color(0.15, 0.16, 0.19, 0.80),
		cat_col if is_open else Color(1, 1, 1, 0.10),
		12, 14
	)
	style.border_width_left = 5
	style.border_color = cat_col if is_open else cat_col.darkened(0.55)
	card.add_theme_stylebox_override("panel", style)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)

	var top := HBoxContainer.new()
	v.add_child(top)
	var cat_lbl := _make_label(cat.to_upper(), 11, cat_col if is_open else cat_col.darkened(0.3))
	cat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(cat_lbl)
	top.add_child(_make_label("AÇILDI" if is_open else "%%%d" % int(floor(clampf(current / maxf(target, 0.0001), 0.0, 1.0) * 100.0)), 11, TEXT_GOOD if is_open else TEXT_DIM))

	v.add_child(_make_label(String(ach["title"]), 19, TEXT_MAIN if is_open else Color(0.82, 0.84, 0.88, 0.85)))
	var desc := _make_label(String(ach["desc"]), 13, TEXT_DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)

	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 8.0)
	bar.max_value = 1.0
	bar.value = 1.0 if is_open else clampf(current / maxf(target, 0.0001), 0.0, 1.0)
	var bar_bg := _panel_style(Color(0.0, 0.0, 0.0, 0.35), Color(0, 0, 0, 0), 4, 0)
	var bar_fill := _panel_style(cat_col if is_open else cat_col.darkened(0.25), Color(0, 0, 0, 0), 4, 0)
	bar.add_theme_stylebox_override("background", bar_bg)
	bar.add_theme_stylebox_override("fill", bar_fill)
	v.add_child(bar)

	var shown_current: float = minf(current, target)
	v.add_child(_make_label("%s / %s" % [
		AchievementCatalog.format_stat(stat_key, shown_current),
		AchievementCatalog.format_stat(stat_key, target)
	], 12, TEXT_DIM))

	v.add_child(_make_label("Ödül: %s" % AchievementCatalog.format_reward(int(ach["reward"]), float(ach["value"])), 14, TEXT_GOOD if is_open else Color(0.62, 0.66, 0.62, 0.85)))
	return card


# --- İstatistikler -------------------------------------------------------------

func _build_stats() -> void:
	_content.add_child(_make_header("İstatistikler", "Tüm koşularındaki toplam değerler."))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	scroll.add_child(grid)

	for section: Dictionary in AchievementCatalog.STAT_SECTIONS:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel", _panel_style(Color(0.17, 0.18, 0.21, 0.85), Color(1, 1, 1, 0.08), 12, 16))
		grid.add_child(panel)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		panel.add_child(v)
		v.add_child(_make_label(String(section["title"]).to_upper(), 14, accent_color))

		for key: Variant in (section["keys"] as Array):
			var k: String = String(key)
			var r := HBoxContainer.new()
			v.add_child(r)
			var name_lbl := _make_label(AchievementCatalog.get_stat_name(k), 15, TEXT_DIM)
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r.add_child(name_lbl)
			var val: float = StatsManager.get_stat(k) if is_instance_valid(StatsManager) else 0.0
			r.add_child(_make_label(AchievementCatalog.format_stat(k, val), 15, TEXT_MAIN))

	var reset_row := HBoxContainer.new()
	reset_row.alignment = BoxContainer.ALIGNMENT_END
	_content.add_child(reset_row)
	var reset_btn := _make_small_button("İlerlemeyi Sıfırla")
	reset_btn.tooltip_text = "Tüm istatistikleri ve başarımları siler."
	reset_btn.pressed.connect(func() -> void:
		if not _reset_armed:
			_reset_armed = true
			reset_btn.text = "Emin misin? Tekrar bas"
			reset_btn.add_theme_color_override("font_color", Color(1.0, 0.45, 0.40, 1.0))
			return
		_reset_armed = false
		if is_instance_valid(StatsManager):
			StatsManager.reset_all_stats()
	)
	reset_row.add_child(reset_btn)


# --- Butonlar ------------------------------------------------------------------

func _on_play_pressed() -> void:
	if is_instance_valid(GameManager):
		GameManager.restart_game()


# --- Yardımcılar ---------------------------------------------------------------

func _make_header(title: String, sub: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(_make_label(title, 28, TEXT_MAIN))
	v.add_child(_make_label(sub, 14, TEXT_DIM))
	return v


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _panel_style(bg: Color, border: Color, radius: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1 if border.a > 0.0 else 0)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


func _make_nav_button(text: String, primary: bool) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0.0, 64.0 if primary else 50.0)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 26 if primary else 19)
	btn.add_theme_color_override("font_color", Color(0.08, 0.08, 0.10, 1.0) if primary else TEXT_MAIN)
	btn.add_theme_color_override("font_hover_color", Color(0.05, 0.05, 0.06, 1.0) if primary else Color(1, 1, 1, 1))

	var normal := _panel_style(accent_color if primary else Color(0.22, 0.23, 0.27, 0.70), Color(1, 1, 1, 0.22), 12, 18)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = accent_color.lightened(0.15) if primary else Color(0.30, 0.32, 0.37, 0.88)
	hover.border_color = Color(1, 1, 1, 0.6)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = accent_color.darkened(0.2) if primary else Color(0.16, 0.17, 0.20, 0.92)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	return btn


func _make_small_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0.0, 34.0)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", TEXT_MAIN)
	var normal := _panel_style(Color(0.22, 0.23, 0.27, 0.70), Color(1, 1, 1, 0.18), 8, 12)
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.30, 0.32, 0.37, 0.88)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", normal)
	return btn
