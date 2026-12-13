class_name RoundTimerUI
extends CanvasLayer

## Üst-ortadaki el süresi animasyonu. "Sprite" düğümü editörden konumlandırılır/boyutlandırılır;
## dokusu dikey dizilmiş bir sprite sheet'ten alınan AtlasTexture olmalıdır. AtlasTexture'ın region
## boyutu tek bir karenin boyutudur, kare sayısı sheet yüksekliği / kare yüksekliği ile bulunur.
## Süreyle senkron, adım adım ilerler: her adımda frames_per_step kare hızlıca oynar, sonra bekler.

## Bitiş animasyonu tamamen bitti: kareler oynadı, yukarı süzülme tamamlandı (kartlar bu anda açılır).
signal finish_frames_done

@export_group("Kare Animasyonu")
## Her ilerlemede art arda oynatılacak kare sayısı (ilerle-dur-ilerle ritmi).
@export_range(1, 12) var frames_per_step: int = 3
## Bir adım içindeki karelerin oynatma hızı (kare/sn).
@export_range(4.0, 60.0, 1.0, "suffix:fps") var step_fps: float = 18.0
## Sprite'ların birbirine değdiği "çarpışma" karesi, sondan kaçıncı kare (5 = sondan 5.).
## Süre bittiği an (ve el sonu sesinin patlaması) tam bu kareye denk gelir; kalan kareler bitişte oynar.
@export_range(1, 20) var impact_frame_from_end: int = 5

@export_group("Bitiş (Yukarı Süzülme)")
## Süre bitince animasyonun yukarı kayacağı mesafe (piksel).
@export var rise_distance: float = 140.0
@export_range(0.1, 5.0, 0.05, "suffix:sn") var rise_duration: float = 1.4
## Yukarı çıkarken yavaşça saydamlaşsın mı?
@export var fade_while_rising: bool = true

@export_group("Parlama")
## Evrim hazırken (parlama) animasyonun nabız rengi.
@export var glow_color: Color = Color(1.0, 0.88, 0.30, 1.0)

@onready var _sprite: TextureRect = get_node_or_null("Sprite") as TextureRect

var _atlas: AtlasTexture = null
var _frame_size: Vector2 = Vector2(512.0, 64.0)
var _frame_count: int = 0
var _shown_frame: int = 0
var _target_frame: int = 0
var _frame_accum: float = 0.0
var _finish_requested: bool = false
var _rising: bool = false
var _waiting_reset: bool = false
var _rise_tween: Tween = null
var _base_offset_top: float = 0.0
var _base_offset_bottom: float = 0.0
var _is_glowing: bool = false
var _glow_time: float = 0.0
## > 0 ise çarpışma karesinin ekranda olacağı gerçek zaman (Time.get_ticks_usec). Son adım buna kilitlenir.
var _impact_deadline_usec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	if _sprite == null:
		push_warning("RoundTimerUI: 'Sprite' adlı TextureRect bulunamadı.")
		set_process(false)
		return
	_base_offset_top = _sprite.offset_top
	_base_offset_bottom = _sprite.offset_bottom
	_atlas = _sprite.texture as AtlasTexture
	if _atlas == null or _atlas.atlas == null:
		push_warning("RoundTimerUI: Sprite dokusu bir AtlasTexture (sprite sheet) olmalı.")
		set_process(false)
		return
	# Sahnedeki kaynağı değiştirmemek için çalışma anında kopyala.
	_atlas = _atlas.duplicate() as AtlasTexture
	_sprite.texture = _atlas
	_frame_size = _atlas.region.size
	if _frame_size.x <= 0.0 or _frame_size.y <= 0.0:
		_frame_size = Vector2(float(_atlas.atlas.get_width()), float(_atlas.atlas.get_height()))
	_frame_count = maxi(1, floori(float(_atlas.atlas.get_height()) / _frame_size.y))
	_apply_frame()


## Süre ilerlemesi (0..1) ve parlama durumu. ProgressionManager her kare çağırır.
func update_progress(progress: float, is_glowing: bool) -> void:
	var p: float = clampf(progress, 0.0, 1.0)
	# Işınlandıktan sonra yeni el başlayana kadar (süre sıfırlanana dek) ilk karede bekle.
	if _waiting_reset and p < 0.999:
		_waiting_reset = false
	if not _waiting_reset:
		_target_frame = _compute_target(p)
	if _is_glowing != is_glowing:
		_is_glowing = is_glowing
		if not _is_glowing:
			_glow_time = 0.0
			if _sprite != null:
				_sprite.self_modulate = Color.WHITE


## El sonu sesinin patlama anı (gerçek zaman, usec). 0 = senkron yok.
func set_impact_deadline(deadline_usec: int) -> void:
	_impact_deadline_usec = maxi(0, deadline_usec)


## Süre bitti: kalan kareleri bitir, sonra yukarı süzül ve başa ışınlan (döngü yok).
## true dönerse bitiş kareleri oynayacak ve sonunda finish_frames_done yayılacak; false ise beklemeye gerek yok.
func play_finish() -> bool:
	if _sprite == null or _frame_count <= 0 or _rising or not visible:
		return false
	_finish_requested = true
	return true


func _process(delta: float) -> void:
	_tick_frames(delta)
	if _is_glowing and _sprite != null:
		_glow_time += delta * 5.0
		var pulse: float = 0.5 + 0.5 * sin(_glow_time)
		var boost: float = 1.05 + pulse * 0.45
		var w: float = 0.55 + pulse * 0.35
		_sprite.self_modulate = Color(
			lerpf(1.0, glow_color.r * boost, w),
			lerpf(1.0, glow_color.g * boost, w),
			lerpf(1.0, glow_color.b * boost, w),
			1.0
		)


func _impact_frame() -> int:
	return clampi(_frame_count - impact_frame_from_end, 0, maxi(0, _frame_count - 1))


## İlerlemeyi adım-hizalı hedef kareye çevirir. Adımlar çarpışma karesinden geriye doğru dizilir,
## böylece son adım tam süre bittiğinde (progress = 1) çarpışma karesine ulaşır.
func _compute_target(progress: float) -> int:
	var impact: int = _impact_frame()
	if impact <= 0:
		return 0
	var step: int = maxi(1, frames_per_step)
	var step_count: int = ceili(float(impact) / float(step))
	var step_idx: int = clampi(floori(progress * float(step_count) + 0.0001), 0, step_count)
	return maxi(0, impact - (step_count - step_idx) * step)


## Ses senkronu varken son adımın kareleri gerçek zamana kilitlenir: çarpışma karesi tam deadline'da görünür,
## öncesindeki kareler step_fps aralıklarıyla geriye doğru yerleşir. Senkron yoksa -1.
func _deadline_target() -> int:
	if _impact_deadline_usec <= 0:
		return -1
	var time_left: float = float(_impact_deadline_usec - Time.get_ticks_usec()) / 1000000.0
	var impact: int = _impact_frame()
	if time_left <= 0.0:
		return impact
	var frames_before: int = ceili(time_left * maxf(1.0, step_fps) - 0.0001)
	if frames_before > maxi(1, frames_per_step):
		return -1
	return maxi(0, impact - frames_before)


func _tick_frames(delta: float) -> void:
	if _sprite == null or _frame_count <= 0 or _rising:
		return
	var interval: float = 1.0 / maxf(1.0, step_fps)
	var target: int = _frame_count - 1 if _finish_requested else _target_frame
	var locked: int = -1 if _finish_requested else _deadline_target()
	if locked >= 0 and locked >= target:
		# Son adım: kareleri doğrudan gerçek zamandan al (kare hızı / hitstop kaymaz).
		target = locked
		if target > _shown_frame:
			_shown_frame = target
			_frame_accum = interval
			_apply_frame()

	if target < _shown_frame:
		# Yeni el başladı / süre geri sarıldı: anında başa dön.
		_shown_frame = target
		_frame_accum = interval
		_apply_frame()
	elif target > _shown_frame:
		_frame_accum += delta
		var changed: bool = false
		while _frame_accum >= interval and _shown_frame < target:
			_frame_accum -= interval
			_shown_frame += 1
			changed = true
		if changed:
			_apply_frame()
	else:
		# Adım tamamlandı; bir sonraki adımın ilk karesi beklemeden oynasın.
		_frame_accum = interval

	if _finish_requested and _shown_frame >= _frame_count - 1:
		_start_rise()


func _apply_frame() -> void:
	if _atlas == null:
		return
	_atlas.region = Rect2(Vector2(0.0, float(_shown_frame) * _frame_size.y), _frame_size)


func _start_rise() -> void:
	_finish_requested = false
	_rising = true
	if _rise_tween != null and _rise_tween.is_valid():
		_rise_tween.kill()
	_rise_tween = create_tween().set_parallel(true)
	_rise_tween.tween_property(_sprite, "offset_top", _base_offset_top - rise_distance, rise_duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_rise_tween.tween_property(_sprite, "offset_bottom", _base_offset_bottom - rise_distance, rise_duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if fade_while_rising:
		_rise_tween.tween_property(_sprite, "modulate:a", 0.0, rise_duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_rise_tween.chain().tween_callback(_teleport_back)


func _teleport_back() -> void:
	_rising = false
	_waiting_reset = true
	_shown_frame = 0
	_target_frame = 0
	_frame_accum = 1.0 / maxf(1.0, step_fps)
	_apply_frame()
	if _sprite != null:
		_sprite.offset_top = _base_offset_top
		_sprite.offset_bottom = _base_offset_bottom
		_sprite.modulate.a = 1.0
	finish_frames_done.emit()
