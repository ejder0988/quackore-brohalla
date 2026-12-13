class_name HitFeedbackController
extends Node

## Oyuncu yumruk/blok/hasar etkileşimleri için merkezi Hit Stop (mikro donma) ve
## yönlü Screen Shake yöneticisi. Uzaktaki bot savaşlarını tamamen yok sayar.
## Gerçek zamanlı Time.get_ticks_msec() ile tek kaynaklı zamanlama kullanarak
## Engine.time_scale'in asla 1.0 altında takılı kalmamasını garanti eder.

static var instance: HitFeedbackController = null

@export var enabled: bool = true

@export_group("Hit Stop (Mikro Donma)")
@export var hit_stop_enabled: bool = true
@export_range(0.01, 0.5, 0.01) var normal_hit_time_scale: float = 0.08
@export_range(0.0, 0.25, 0.005, "suffix:sn") var normal_hit_stop_duration: float = 0.055

@export_range(0.01, 0.5, 0.01) var kill_hit_time_scale: float = 0.04
@export_range(0.0, 0.30, 0.005, "suffix:sn") var kill_hit_stop_duration: float = 0.10

@export_range(0.01, 0.5, 0.01) var block_hit_time_scale: float = 0.06
@export_range(0.0, 0.25, 0.005, "suffix:sn") var block_hit_stop_duration: float = 0.065

@export_subgroup("Oyuncu Savunma / Ağır Darbe (Opsiyonel)")
@export_range(0.0, 0.20, 0.005, "suffix:sn") var player_defend_block_hit_stop_duration: float = 0.042
@export var enable_heavy_damage_hit_stop: bool = true
@export_range(0.05, 0.75, 0.01) var heavy_damage_hp_ratio: float = 0.18
@export_range(0.05, 0.6, 0.01) var player_damaged_time_scale: float = 0.20
@export_range(0.0, 0.15, 0.005, "suffix:sn") var player_damaged_hit_stop_duration: float = 0.034
@export_range(0.05, 0.30, 0.01, "suffix:sn") var max_continuous_hit_stop_duration: float = 0.16

@export_group("Screen Shake (Yönlü Kamera Sarsıntısı)")
@export var screen_shake_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var normal_hit_shake_intensity: float = 0.17
@export_range(0.01, 0.5, 0.01, "suffix:sn") var normal_hit_shake_duration: float = 0.14

@export_range(0.0, 1.0, 0.01) var kill_hit_shake_intensity: float = 0.31
@export_range(0.01, 0.5, 0.01, "suffix:sn") var kill_hit_shake_duration: float = 0.23

@export_range(0.0, 1.0, 0.01) var block_shake_intensity: float = 0.21
@export_range(0.01, 0.5, 0.01, "suffix:sn") var block_shake_duration: float = 0.16

@export_range(0.0, 1.0, 0.01) var player_defend_block_shake_intensity: float = 0.16
@export_range(0.01, 0.5, 0.01, "suffix:sn") var player_defend_block_shake_duration: float = 0.13

@export_range(0.0, 1.0, 0.01) var player_damaged_shake_intensity: float = 0.13
@export_range(0.01, 0.5, 0.01, "suffix:sn") var player_damaged_shake_duration: float = 0.12

@export_subgroup("Ultra Instinct Dodge")
@export_range(0.05, 0.8, 0.01) var dodge_time_scale: float = 0.22
@export_range(0.0, 0.12, 0.005, "suffix:sn") var dodge_hit_stop_duration: float = 0.038
@export_range(0.0, 0.5, 0.01) var dodge_shake_intensity: float = 0.13
@export_range(0.01, 0.3, 0.01, "suffix:sn") var dodge_shake_duration: float = 0.10

@export_group("Zoom Punch (Sadece Oyuncu)")
@export var zoom_punch_enabled: bool = true
## Normal oyuncu vuruşu (0 = kapalı; sık vuruşlarda göz yormasın diye varsayılan kapalı).
@export_range(0.0, 1.0, 0.01) var normal_hit_zoom_punch: float = 0.0
## Kritik / anında öldürme gibi ağır vuruşlar.
@export_range(0.0, 1.0, 0.01) var heavy_hit_zoom_punch: float = 0.32
## Bitirici (öldürücü) darbe.
@export_range(0.0, 1.0, 0.01) var kill_hit_zoom_punch: float = 0.45
## Oyuncunun yumruğu bloka çarptığında (blok kırma / clash).
@export_range(0.0, 1.0, 0.01) var block_clash_zoom_punch: float = 0.28
## Oyuncu ağır hasar aldığında (heavy_damage_hp_ratio eşiği).
@export_range(0.0, 1.0, 0.01) var player_heavy_damage_zoom_punch: float = 0.22

var _hit_stop_active: bool = false
var _hit_stop_start_msec: int = 0
var _hit_stop_end_msec: int = 0
var _hit_stop_time_scale: float = 1.0
var _cached_camera_rig: CameraRig = null


func _enter_tree() -> void:
	instance = self


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	set_process(false)
	if is_instance_valid(SquadManager):
		if not SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.connect(_on_match_state_changed)


func _exit_tree() -> void:
	force_reset()
	if is_instance_valid(SquadManager):
		if SquadManager.match_state_changed.is_connected(_on_match_state_changed):
			SquadManager.match_state_changed.disconnect(_on_match_state_changed)
	if instance == self:
		instance = null


func _process(_delta: float) -> void:
	if not _hit_stop_active:
		set_process(false)
		return

	if not is_instance_valid(SquadManager) or not SquadManager.is_gameplay_active():
		force_reset()
		return

	if Time.get_ticks_msec() >= _hit_stop_end_msec:
		_clear_hit_stop()


func _on_match_state_changed(new_state: SquadManager.MatchState) -> void:
	if new_state != SquadManager.MatchState.PLAYING:
		force_reset()


static func trigger_player_hit(is_kill: bool, punch_dir: Vector3 = Vector3.ZERO, is_heavy: bool = false) -> void:
	if is_instance_valid(instance):
		instance.play_player_hit(is_kill, punch_dir, is_heavy)


static func trigger_player_block_clash(player_was_attacker: bool, punch_dir: Vector3 = Vector3.ZERO) -> void:
	if is_instance_valid(instance):
		instance.play_player_block_clash(player_was_attacker, punch_dir)


static func trigger_player_damaged(damage_amount: float, max_hp: float, hit_dir: Vector3 = Vector3.ZERO) -> void:
	if is_instance_valid(instance):
		instance.play_player_damaged(damage_amount, max_hp, hit_dir)


static func trigger_player_dodge(dash_dir: Vector3 = Vector3.ZERO) -> void:
	if is_instance_valid(instance):
		instance.play_player_dodge(dash_dir)


static func reset_all() -> void:
	if is_instance_valid(instance):
		instance.force_reset()
	else:
		Engine.time_scale = 1.0


func play_player_hit(is_kill: bool, punch_dir: Vector3 = Vector3.ZERO, is_heavy: bool = false) -> void:
	if not enabled or not _is_gameplay_running():
		return

	if is_kill:
		trigger_hit_stop(kill_hit_time_scale, kill_hit_stop_duration)
		trigger_screen_shake(kill_hit_shake_intensity, kill_hit_shake_duration, punch_dir)
		trigger_zoom_punch(kill_hit_zoom_punch)
	else:
		trigger_hit_stop(normal_hit_time_scale, normal_hit_stop_duration)
		trigger_screen_shake(normal_hit_shake_intensity, normal_hit_shake_duration, punch_dir)
		trigger_zoom_punch(heavy_hit_zoom_punch if is_heavy else normal_hit_zoom_punch)


func play_player_block_clash(player_was_attacker: bool, punch_dir: Vector3 = Vector3.ZERO) -> void:
	if not enabled or not _is_gameplay_running():
		return

	if player_was_attacker:
		trigger_hit_stop(block_hit_time_scale, block_hit_stop_duration)
		trigger_screen_shake(block_shake_intensity, block_shake_duration, punch_dir)
		trigger_zoom_punch(block_clash_zoom_punch)
	else:
		if player_defend_block_hit_stop_duration > 0.001:
			trigger_hit_stop(block_hit_time_scale, player_defend_block_hit_stop_duration)
		trigger_screen_shake(player_defend_block_shake_intensity, player_defend_block_shake_duration, punch_dir)


func play_player_damaged(damage_amount: float, max_hp: float, hit_dir: Vector3 = Vector3.ZERO) -> void:
	if not enabled or not _is_gameplay_running():
		return

	trigger_screen_shake(player_damaged_shake_intensity, player_damaged_shake_duration, hit_dir)

	var ratio: float = damage_amount / maxf(1.0, max_hp)
	if ratio >= heavy_damage_hp_ratio:
		if enable_heavy_damage_hit_stop and player_damaged_hit_stop_duration > 0.001:
			trigger_hit_stop(player_damaged_time_scale, player_damaged_hit_stop_duration)
		trigger_zoom_punch(player_heavy_damage_zoom_punch)


func play_player_dodge(dash_dir: Vector3 = Vector3.ZERO) -> void:
	if not enabled or not _is_gameplay_running():
		return
	if dodge_hit_stop_duration > 0.001:
		trigger_hit_stop(dodge_time_scale, dodge_hit_stop_duration)
	trigger_screen_shake(dodge_shake_intensity, dodge_shake_duration, dash_dir)


func trigger_hit_stop(target_time_scale: float, duration_sec: float) -> void:
	if not enabled or not hit_stop_enabled or not _is_gameplay_running():
		return
	if duration_sec <= 0.001:
		return

	var now_msec: int = Time.get_ticks_msec()
	var dur_msec: int = int(round(duration_sec * 1000.0))
	var requested_end: int = now_msec + dur_msec
	var clamped_scale: float = clampf(target_time_scale, 0.01, 1.0)

	if _hit_stop_active:
		var hard_cap_end: int = _hit_stop_start_msec + int(round(maxf(0.05, max_continuous_hit_stop_duration) * 1000.0))
		_hit_stop_end_msec = mini(hard_cap_end, maxi(_hit_stop_end_msec, requested_end))
		_hit_stop_time_scale = minf(_hit_stop_time_scale, clamped_scale)
	else:
		_hit_stop_active = true
		_hit_stop_start_msec = now_msec
		_hit_stop_end_msec = requested_end
		_hit_stop_time_scale = clamped_scale

	Engine.time_scale = _hit_stop_time_scale
	set_process(true)


func trigger_screen_shake(intensity: float, duration: float, punch_dir: Vector3 = Vector3.ZERO) -> void:
	if not enabled or not screen_shake_enabled or not _is_gameplay_running():
		return
	var rig: CameraRig = _resolve_player_camera_rig()
	if rig != null:
		rig.add_screen_shake(intensity, duration, punch_dir)


func trigger_zoom_punch(amount: float) -> void:
	if not enabled or not zoom_punch_enabled or amount <= 0.001 or not _is_gameplay_running():
		return
	var rig: CameraRig = _resolve_player_camera_rig()
	if rig != null:
		rig.add_zoom_punch(amount)


func force_reset() -> void:
	_clear_hit_stop()
	var rig: CameraRig = _resolve_player_camera_rig()
	if rig != null:
		rig.reset_screen_shake()
		rig.reset_zoom_punch()


func _clear_hit_stop() -> void:
	_hit_stop_active = false
	_hit_stop_start_msec = 0
	_hit_stop_end_msec = 0
	_hit_stop_time_scale = 1.0
	Engine.time_scale = 1.0
	set_process(false)


func _is_gameplay_running() -> bool:
	return is_instance_valid(SquadManager) and SquadManager.is_gameplay_active()


func _resolve_player_camera_rig() -> CameraRig:
	if is_instance_valid(_cached_camera_rig):
		return _cached_camera_rig

	if not is_instance_valid(SquadManager):
		return null

	var player_node: Node3D = SquadManager.get_faction_leader(SquadManager.PLAYER_FACTION_ID)
	if not is_instance_valid(player_node):
		return null

	var pivot: Node = player_node.get_node_or_null("CameraPivotY")
	if pivot is CameraRig:
		_cached_camera_rig = pivot as CameraRig
		return _cached_camera_rig

	return null
