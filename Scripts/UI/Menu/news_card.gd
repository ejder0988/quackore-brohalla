class_name NewsCard
extends PanelContainer

## Ana menünün sağ altındaki "Son Gelişmeler" kartı.
## StatsManager.recent_events içinden bir olayı gösterir; olay yoksa sahnede yazılı
## varsayılan metinleri (fallback_*) kullanır. Belirli aralıklarla üzerinden parıltı geçer.

const TYPE_NAMES: Dictionary = {
	"upgrade": "GÜÇLENDİRME",
	"record": "REKOR",
	"run": "SON KOŞU",
	"tip": "İPUCU",
}

@export_group("Varsayılan (olay yokken)")
@export var fallback_type: String = "tip"
@export var fallback_title: String = "Ordunu Kur"
@export_multiline var fallback_desc: String = "Düşmanları yen, safına kat ve altın kazan."
@export var fallback_color: Color = Color(1.0, 0.82, 0.29, 1.0)

@export_group("Parıltı")
@export_range(1.0, 30.0, 0.5, "suffix:sn") var shine_interval: float = 6.0
@export_range(0.2, 3.0, 0.05, "suffix:sn") var shine_duration: float = 0.9
## Kartlar arasında parıltı gecikmesi (sahnede her karta farklı verilebilir).
@export_range(0.0, 10.0, 0.1, "suffix:sn") var shine_offset: float = 0.0

@onready var _stripe: ColorRect = %Stripe
@onready var _type_label: Label = %TypeLabel
@onready var _time_label: Label = %TimeLabel
@onready var _title: Label = %Title
@onready var _desc: Label = %Desc
@onready var _shine: Control = %Shine

var _shine_timer: float = 0.0


func _ready() -> void:
	_shine_timer = shine_offset + 1.2
	_shine.visible = false
	show_fallback()


func _process(delta: float) -> void:
	_shine_timer -= delta
	if _shine_timer <= 0.0:
		_shine_timer = shine_interval
		_play_shine()


func show_event(ev: Dictionary) -> void:
	var col: Color = Color.from_string(String(ev.get("color", "")), fallback_color)
	var type: String = String(ev.get("type", "tip"))
	_apply(type, String(ev.get("title", "")), String(ev.get("desc", "")), col, float(ev.get("time", 0.0)))


func show_fallback() -> void:
	_apply(fallback_type, fallback_title, fallback_desc, fallback_color, 0.0)


## Kartı sağdan kayarak getirir.
func play_intro(delay: float) -> void:
	modulate.a = 0.0
	var start_x: float = position.x
	position.x = start_x + 60.0
	var tw: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.35).set_delay(delay)
	tw.tween_property(self, "position:x", start_x, 0.45).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _apply(type: String, title: String, desc: String, col: Color, unix_time: float) -> void:
	if not is_node_ready():
		return
	_stripe.color = col
	_type_label.text = String(TYPE_NAMES.get(type, type.to_upper()))
	_type_label.add_theme_color_override("font_color", col)
	_title.text = title
	_desc.text = desc
	_time_label.text = _format_ago(unix_time)
	_time_label.visible = unix_time > 0.0


func _play_shine() -> void:
	_shine.visible = true
	var w: float = size.x
	_shine.position.x = -_shine.size.x - 20.0
	var tw: Tween = create_tween().set_ignore_time_scale(true)
	tw.tween_property(_shine, "position:x", w + 20.0, shine_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void: _shine.visible = false)


static func _format_ago(unix_time: float) -> String:
	if unix_time <= 0.0:
		return ""
	var diff: int = int(Time.get_unix_time_from_system() - unix_time)
	if diff < 60:
		return "ŞİMDİ"
	if diff < 3600:
		return "%d DK ÖNCE" % (diff / 60)
	if diff < 86400:
		return "%d SA ÖNCE" % (diff / 3600)
	return "%d GÜN ÖNCE" % (diff / 86400)
