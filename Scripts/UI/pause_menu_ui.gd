class_name PauseMenuUI
extends CanvasLayer

## Oyun içi duraklatma (ESC). Ayrı bir ayarlar paneli yerine ana menüdeki ayarlar penceresini
## (Scenes/UI/Menu/settings_window.tscn) açar ve doğrudan "OYNANIŞ" sekmesiyle başlar.
## Açıkken: sahne ağacı durur, tur süresi ilerlemez; normalde duraklatmayı yok sayan
## (PROCESS_MODE_ALWAYS) kart ekranı, popup'lar vb. FREEZE_GROUP üzerinden geçici olarak dondurulur.

const SETTINGS_SCENE: PackedScene = preload("res://Scenes/UI/Menu/settings_window.tscn")
## Bu gruptaki düğümler duraklatma menüsü açıkken dondurulur (kart animasyonları, popup'lar...).
const FREEZE_GROUP: StringName = &"freeze_on_pause"

var _window: SettingsWindow = null
var _is_open: bool = false
## Dondurulan düğüm -> önceki process_mode
var _frozen: Dictionary = {}


func _ready() -> void:
	layer = 115
	process_mode = Node.PROCESS_MODE_ALWAYS
	_window = SETTINGS_SCENE.instantiate() as SettingsWindow
	add_child(_window)
	_window.closed.connect(_on_window_closed)
	_window.resume_requested.connect(close_menu)
	_window.restart_requested.connect(_on_restart_pressed)
	_window.main_menu_requested.connect(_on_main_menu_pressed)


func is_open() -> bool:
	return _is_open


func toggle_menu() -> void:
	if _is_open:
		close_menu()
	else:
		open_menu()


## Yalnızca oyun sahnelerinde açılır (giriş logosu ve ana menü kendi ESC davranışını yönetir).
func can_open() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null or tree.current_scene == null:
		return false
	if tree.current_scene is IntroLogo:
		return false
	if is_instance_valid(GameManager) and GameManager.is_in_main_menu():
		return false
	return true


func open_menu() -> void:
	if _is_open or not can_open():
		return
	_is_open = true
	get_tree().paused = true
	_freeze_always_nodes()
	_window.set_pause_mode(true)
	_window.open_tab(SettingsWindow.GUIDE_TAB)
	_window.open()


func close_menu() -> void:
	if not _is_open:
		return
	_is_open = false
	if _window.is_open:
		_window.close()
	_unfreeze_always_nodes()
	get_tree().paused = false


func _on_window_closed() -> void:
	# ESC / X / arka plana tıklama pencereyi kapattı -> oyuna dön.
	if _is_open:
		close_menu()


func _on_restart_pressed() -> void:
	close_menu()
	if is_instance_valid(GameManager):
		GameManager.restart_game()


func _on_main_menu_pressed() -> void:
	close_menu()
	if is_instance_valid(GameManager):
		GameManager.go_to_main_menu()


# --- Dondurma -------------------------------------------------------------------------

## ALWAYS modunda çalışan düğümleri PAUSABLE'a çevirir; ağaç durduğu için
## _process'leri, girişleri ve onlara bağlı Tween'ler durur.
func _freeze_always_nodes() -> void:
	_frozen.clear()
	for n: Node in get_tree().get_nodes_in_group(FREEZE_GROUP):
		if not is_instance_valid(n) or n.process_mode == Node.PROCESS_MODE_PAUSABLE:
			continue
		_frozen[n] = n.process_mode
		n.process_mode = Node.PROCESS_MODE_PAUSABLE


func _unfreeze_always_nodes() -> void:
	for n: Variant in _frozen.keys():
		if is_instance_valid(n):
			(n as Node).process_mode = _frozen[n]
	_frozen.clear()
