class_name SoundLibrary
extends Resource

## Oyundaki genel ses efektlerinin tek merkezden düzenlendiği kütüphane.
## (Resources/Audio/sound_library.tres — AudioManager otomatik yükler.)
## Her diziye istediğin kadar ses ekle; her çalmada rastgele seçilir (art arda aynısı gelmez).
## Boş bırakılan dizilerde o ses çalmaz (veya belirtilen yedek ses kullanılır).

@export_group("Yürüme - Oyuncu")
## Oyuncunun adım sesleri.
@export var player_footstep_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var player_footstep_volume_db: float = -10.0
@export_range(0.0, 0.4, 0.01) var player_footstep_pitch_variation: float = 0.10
## Ses seviyesinin her adımda rastgele değişme miktarı (dB).
@export_range(0.0, 12.0, 0.25) var player_footstep_gain_variation_db: float = 2.0

@export_group("Yürüme - Düşmanlar / Birimler")
## Düşman ve asker (Unit) adım sesleri.
@export var unit_footstep_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var unit_footstep_volume_db: float = -16.0
@export_range(0.0, 0.4, 0.01) var unit_footstep_pitch_variation: float = 0.12
@export_range(0.0, 12.0, 0.25) var unit_footstep_gain_variation_db: float = 2.5
## Oyuncuya bu mesafeden uzak birimlerin adım sesi hiç çalınmaz (performans + kalabalık gürültüsü).
@export_range(2.0, 40.0, 0.5, "suffix:m") var unit_footstep_max_distance: float = 14.0
## Tüm birimler için iki adım sesi arasındaki minimum süre (kalabalıkta ses yığılmasını önler).
@export_range(0.0, 0.5, 0.01, "suffix:sn") var unit_footstep_global_min_interval: float = 0.06

@export_group("Iska (Dodge'lanan Yumruk)")
## Yumruk dodge'landığında saldıranın yerinde çalan "whoosh" sesi.
@export var miss_whoosh_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var miss_whoosh_volume_db: float = 0.0
@export_range(0.0, 0.4, 0.01) var miss_whoosh_pitch_variation: float = 0.08

@export_group("Blok")
## Bir vuruş bloklandığında çalan ses (karakterin kendi block_sounds dizisi boşsa bu kullanılır).
@export var block_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var block_volume_db: float = 2.0
@export_range(0.0, 0.4, 0.01) var block_pitch_variation: float = 0.07

@export_group("Kırılabilir Objeler (Sandık / Varil)")
## Objeye vurulup kırılmadığında çalar. Boşsa prosedürel tahta çatlama sesi kullanılır.
@export var prop_hit_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var prop_hit_volume_db: float = -3.0
## Obje kırıldığında çalar. Boşsa prosedürel tahta kırılma sesi kullanılır.
@export var prop_break_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var prop_break_volume_db: float = 0.0
@export_range(0.0, 0.4, 0.01) var prop_pitch_variation: float = 0.10

@export_group("Çalılar")
## Bir karakter çalının içinden geçerken çalan hışırtı sesi.
@export var bush_rustle_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var bush_rustle_volume_db: float = -8.0
@export_range(0.0, 0.4, 0.01) var bush_rustle_pitch_variation: float = 0.12
## Açıksa sadece oyuncunun kendisi çalıya girince ses çıkar (düşmanlar sessiz geçer).
@export var bush_rustle_player_only: bool = false
## Oyuncuya bu mesafeden uzak çalıların sesi çalınmaz.
@export_range(2.0, 40.0, 0.5, "suffix:m") var bush_rustle_max_distance: float = 14.0

@export_group("Süre Bitti")
## Tur süresi dolduğunda çalan ses.
@export var round_end_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var round_end_volume_db: float = 0.0

@export_group("Kart Seçimi")
## Sınıf veya upgrade kartı seçildiğinde çalan ses.
@export var card_select_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var card_select_volume_db: float = 0.0
@export_range(0.0, 0.4, 0.01) var card_select_pitch_variation: float = 0.04
## Kart ekrana dönerek gelirken (savrulma). Boşsa kodla üretilen ses kullanılır.
@export var card_deal_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var card_deal_volume_db: float = -4.0
## Kart yerine sertçe çarptığında. Boşsa kodla üretilen ses kullanılır.
@export var card_land_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var card_land_volume_db: float = 0.0
## Mouse kartın üzerine geldiğinde. Boşsa kodla üretilen ses kullanılır.
@export var card_hover_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var card_hover_volume_db: float = -8.0

@export_group("Organ / Parçalanma")
## Düşman parçalanıp organları saçıldığında çalan ses.
@export var gore_burst_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var gore_burst_volume_db: float = 0.0
@export_range(0.0, 0.4, 0.01) var gore_burst_pitch_variation: float = 0.10

@export_group("Kan Sıçraması")
## Kan sıçradığında (her isabetli vuruşta) çalan ses.
@export var blood_splash_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var blood_splash_volume_db: float = 3.0
## Öldürücü vuruşta kan sesine eklenen ekstra güç (dB).
@export_range(0.0, 18.0, 0.5) var blood_splash_lethal_boost_db: float = 4.0
@export_range(0.0, 0.4, 0.01) var blood_splash_pitch_variation: float = 0.12
## İki kan sesi arasındaki minimum süre (aynı anda çok vuruşta ses yığılmasını önler).
@export_range(0.0, 0.5, 0.01, "suffix:sn") var blood_splash_min_interval: float = 0.05

@export_group("Deathcam - Öldürücü Darbe")
## Oyuncu tamamen öldüğünde (Game Over) katilin yumruk sesi. Boşsa katilin kendi vuruş sesi kullanılır.
@export var killing_blow_sounds: Array[AudioStream] = []
## Öldürücü darbe sesine eklenen güç (dB). Ölümü hissettirmek için yüksek tut.
@export_range(0.0, 30.0, 0.5) var killing_blow_volume_boost_db: float = 16.0
@export_range(0.5, 1.5, 0.01) var killing_blow_pitch: float = 0.9
## Açıksa aynı ses bir de kalın (düşük pitch) katman olarak üstüne çalınır — daha ağır hissettirir.
@export var killing_blow_low_layer: bool = true
@export_range(0.4, 1.0, 0.01) var killing_blow_low_layer_pitch: float = 0.65

@export_group("Altın / Coin (Sağ Üst Popup)")
## Adam kazanınca sağ üstteki altın el animasyonu parladığında çalar. Boşsa eski prosedürel çan sesi çalar.
@export var coin_gain_sounds: Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.5) var coin_gain_volume_db: float = 3.0
## Oyuncu safına adam katıldığında çalan katılma sesinin seviyesi (dB). Coin sesini bastırmasın diye kısık.
@export_range(-40.0, 12.0, 0.5) var recruit_player_volume_db: float = -5.0
## Coin sesi çaldığı an, hâlâ çalan katılma sesi bu kadar kısılır (ducking) — iki ses birbirine karışmaz.
@export_range(0.0, 30.0, 0.5) var coin_duck_recruit_db: float = 9.0
## Kısma geçişinin süresi.
@export_range(0.0, 0.5, 0.01, "suffix:sn") var coin_duck_fade_sec: float = 0.06
@export_range(0.0, 0.4, 0.01) var coin_gain_pitch_variation: float = 0.04
## Art arda kazanılan her altında (combo) pitch bu kadar yükselir.
@export_range(0.0, 0.2, 0.005) var coin_combo_pitch_step: float = 0.04
## Combo pitch artışının üst sınırı.
@export_range(1.0, 2.0, 0.01) var coin_combo_pitch_max: float = 1.35
