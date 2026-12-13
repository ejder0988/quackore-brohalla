@tool
class_name LightingAtmosphere
extends Node3D

## 2.5D İzometrik Oyunlar için Modüler Işıklandırma, Atmosfer ve Derinlik Kontrolcüsü.
## Inspector üzerinden yapılan tüm değişiklikler hem Editör'de hem çalışma zamanında anlık uygulanır.

signal atmosphere_updated()
signal preset_changed(new_preset: AtmospherePreset)

enum AtmospherePreset {
	CUSTOM,             ## Manuel ince ayar
	WARM_DAYLIGHT,      ## Sıcak güneş, serin gökyüzü gölgeleri (varsayılan)
	GOLDEN_HOUR,        ## Alçak altın güneş, derin mavi gölgeler
	CRISP_MORNING,      ## Ferah sabah ışığı ve hafif sis
	TWILIGHT_MOOD,      ## Serin ay ışığı ve sıcak ufuk kontrastı
	SUNRISE_BLUSH,      ## Pembe-şeftali şafak ve pastel lavanta gökyüzü
	HIGH_NOON_TROPICAL, ## Canlı turkuaz gökyüzü ve parlak yaz öğlesi
	OVERCAST_MIST,      ## Yumuşak kapalı hava ve yoğun bulut sisi
	AUTUMN_AMBER,       ## Sıcak kehribar ikindi ışığı ve yumuşak sis
	CRIMSON_SUNSET,     ## Dramatik kızıl-turuncu gün batımı ve mor gölgeler
	MYSTIC_AURORA,      ## Mistik turkuaz-gece atmosferi ve parlayan sporlar
	RAINFOREST_CANOPY,  ## Nemli tropikal yağmur ormanı, zümrüt sis ve yaprak gölgeleri
	DESERT_SCORCH,      ## Kavurucu çöl güneşi, sıcak kum sisi ve keskin gölgeler
	ALPINE_SNOW,        ## Ferah kış güneşi, buzul mavisi gölgeler ve kar sisi
}

enum SunCycleMode {
	ARC_LOOP,  ## Sabah -> Öğle -> Akşam -> tekrar Sabah
	PING_PONG, ## Sabah -> Öğle -> Akşam -> Öğle -> Sabah (kesintisiz gidiş-geliş)
}

@export_tool_button("Rastgele Profil Dene") var btn_random_preset: Callable = _on_random_preset_button

@export_group("Hazır Profil")
## Seçildiğinde tüm ışık ve atmosfer parametrelerini ilgili stile göre günceller.
@export var preset: AtmospherePreset = AtmospherePreset.WARM_DAYLIGHT:
	set(value):
		preset = value
		if is_node_ready() and not _suppress_updates and not _in_bulk_apply and value != AtmospherePreset.CUSTOM:
			apply_preset(value)

## Açıkken oyun başlangıcında tüm hazır profiller arasından rastgele biri seçilir.
## Kapalıyken aşağıdaki varsayılan (default) profil ile başlar.
@export var randomize_preset_on_ready: bool = false

## randomize_preset_on_ready kapalıyken başlangıçta kullanılacak varsayılan profil.
@export var default_preset: AtmospherePreset = AtmospherePreset.WARM_DAYLIGHT

@export_group("1. Güneş Işığı (DirectionalLight3D)")
@export var sun_color: Color = Color("#FFF0D6"):
	set(value):
		sun_color = value
		if is_node_ready():
			_apply_sun_light()

@export_range(0.0, 4.0, 0.05) var sun_energy: float = 0.55:
	set(value):
		sun_energy = value
		if is_node_ready():
			_apply_sun_light()

@export_range(0.0, 3.0, 0.05) var sun_indirect_energy: float = 1.0:
	set(value):
		sun_indirect_energy = value
		if is_node_ready():
			_apply_sun_light()

@export_range(0.0, 5.0, 0.05) var sun_angular_distance: float = 0.5:
	set(value):
		sun_angular_distance = value
		if is_node_ready():
			_apply_sun_light()

## Sabit dikey açı (X). Dinamik güneş (8. grup) kapalıyken kullanılır.
@export_range(-85.0, -10.0, 0.5, "degrees") var sun_pitch_degrees: float = -62.0:
	set(value):
		sun_pitch_degrees = value
		if is_node_ready():
			_apply_sun_light()
			_apply_cloud_shadows()

## Sabit yatay açı (Y). Dinamik güneş (8. grup) kapalıyken kullanılır.
@export_range(-180.0, 180.0, 0.5, "degrees") var sun_yaw_degrees: float = 72.0:
	set(value):
		sun_yaw_degrees = value
		if is_node_ready():
			_apply_sun_light()
			_apply_fill_light()
			_apply_cloud_shadows()

@export_subgroup("Gölge Optimizasyonu")
@export var shadows_enabled: bool = true:
	set(value):
		shadows_enabled = value
		if is_node_ready():
			_apply_sun_light()

## Ortografik kamerada SHADOW_ORTHOGONAL kademe çizgisi olmadan tam çözünürlüklü gölge verir.
@export var shadow_mode: DirectionalLight3D.ShadowMode = DirectionalLight3D.SHADOW_ORTHOGONAL:
	set(value):
		shadow_mode = value
		if is_node_ready():
			_apply_sun_light()

@export_range(10.0, 150.0, 1.0, "suffix:m") var shadow_max_distance: float = 26.0:
	set(value):
		shadow_max_distance = value
		if is_node_ready():
			_apply_sun_light()

@export_range(0.1, 1.0, 0.05) var shadow_fade_start: float = 0.85:
	set(value):
		shadow_fade_start = value
		if is_node_ready():
			_apply_sun_light()

@export_range(0.0, 5.0, 0.05) var shadow_blur: float = 1.2:
	set(value):
		shadow_blur = value
		if is_node_ready():
			_apply_sun_light()

@export_range(0.0, 0.5, 0.005) var shadow_bias: float = 0.04:
	set(value):
		shadow_bias = value
		if is_node_ready():
			_apply_sun_light()

@export_range(0.0, 5.0, 0.05) var shadow_normal_bias: float = 1.5:
	set(value):
		shadow_normal_bias = value
		if is_node_ready():
			_apply_sun_light()

@export_range(0.0, 1.0, 0.02) var shadow_opacity: float = 0.92:
	set(value):
		shadow_opacity = value
		if is_node_ready():
			_apply_sun_light()

@export_range(5.0, 60.0, 1.0) var shadow_pancake_size: float = 20.0:
	set(value):
		shadow_pancake_size = value
		if is_node_ready():
			_apply_sun_light()

@export_group("2. Soğuk Dolgu Işığı (Sıcak-Soğuk Kontrast)")
## Güneşin karşı açısından gelen gölgesiz serin ışık, gölgede kalan yan yüzeylere hacim katar.
@export var fill_light_enabled: bool = true:
	set(value):
		fill_light_enabled = value
		if is_node_ready():
			_apply_fill_light()

@export var fill_light_color: Color = Color("#9EC5FF"):
	set(value):
		fill_light_color = value
		if is_node_ready():
			_apply_fill_light()

@export_range(0.0, 2.0, 0.02) var fill_light_energy: float = 0.12:
	set(value):
		fill_light_energy = value
		if is_node_ready():
			_apply_fill_light()

@export_range(-85.0, 0.0, 0.5, "degrees") var fill_pitch_degrees: float = -30.0:
	set(value):
		fill_pitch_degrees = value
		if is_node_ready():
			_apply_fill_light()

@export_range(-180.0, 180.0, 1.0, "degrees") var fill_yaw_offset_degrees: float = 180.0:
	set(value):
		fill_yaw_offset_degrees = value
		if is_node_ready():
			_apply_fill_light()

@export_group("3. Gökyüzü ve Ortam Işığı")
@export var sky_top_color: Color = Color("#5A9AD4"):
	set(value):
		sky_top_color = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export var sky_horizon_color: Color = Color("#FAF1E0"):
	set(value):
		sky_horizon_color = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export_range(0.02, 1.0, 0.01) var sky_curve: float = 0.28:
	set(value):
		sky_curve = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export var ground_bottom_color: Color = Color("#A8D0EC"):
	set(value):
		ground_bottom_color = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export var ground_horizon_color: Color = Color("#FAF1E0"):
	set(value):
		ground_horizon_color = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export_range(0.02, 1.0, 0.01) var ground_curve: float = 0.26:
	set(value):
		ground_curve = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export var ambient_light_source: Environment.AmbientSource = Environment.AMBIENT_SOURCE_SKY:
	set(value):
		ambient_light_source = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export var ambient_color: Color = Color("#2A3550"):
	set(value):
		ambient_color = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export_range(0.0, 1.0, 0.05) var ambient_sky_contribution: float = 0.35:
	set(value):
		ambient_sky_contribution = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export_range(0.0, 3.0, 0.05) var ambient_energy: float = 0.65:
	set(value):
		ambient_energy = value
		if is_node_ready():
			_apply_sky_and_ambient()

@export_group("4. Tonlama, SSAO ve Parlama")
@export var tonemap_mode: Environment.ToneMapper = Environment.TONE_MAPPER_ACES:
	set(value):
		tonemap_mode = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.2, 3.0, 0.02) var tonemap_exposure: float = 1.0:
	set(value):
		tonemap_exposure = value
		if is_node_ready():
			_apply_post_process()

@export_range(1.0, 2.0, 0.02) var tonemap_agx_contrast: float = 1.25:
	set(value):
		tonemap_agx_contrast = value
		if is_node_ready():
			_apply_post_process()

@export_subgroup("SSAO ve SSIL")
@export var ssao_enabled: bool = true:
	set(value):
		ssao_enabled = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.1, 4.0, 0.05) var ssao_radius: float = 0.75:
	set(value):
		ssao_radius = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.0, 6.0, 0.05) var ssao_intensity: float = 1.4:
	set(value):
		ssao_intensity = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.5, 5.0, 0.05) var ssao_power: float = 1.6:
	set(value):
		ssao_power = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.0, 5.0, 0.05) var ssao_detail: float = 0.0:
	set(value):
		ssao_detail = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.0, 1.0, 0.02) var ssao_light_affect: float = 0.12:
	set(value):
		ssao_light_affect = value
		if is_node_ready():
			_apply_post_process()

@export var ssil_enabled: bool = false:
	set(value):
		ssil_enabled = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.5, 10.0, 0.25) var ssil_radius: float = 3.0:
	set(value):
		ssil_radius = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.0, 3.0, 0.05) var ssil_intensity: float = 0.6:
	set(value):
		ssil_intensity = value
		if is_node_ready():
			_apply_post_process()

@export_subgroup("Parlama (Glow) ve Renk")
@export var glow_enabled: bool = true:
	set(value):
		glow_enabled = value
		if is_node_ready():
			_apply_post_process()

@export var glow_blend_mode: Environment.GlowBlendMode = Environment.GLOW_BLEND_MODE_SOFTLIGHT:
	set(value):
		glow_blend_mode = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.0, 2.0, 0.05) var glow_intensity: float = 0.4:
	set(value):
		glow_intensity = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.0, 2.0, 0.05) var glow_strength: float = 0.85:
	set(value):
		glow_strength = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.0, 0.5, 0.01) var glow_bloom: float = 0.06:
	set(value):
		glow_bloom = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.5, 3.0, 0.05) var glow_hdr_threshold: float = 1.0:
	set(value):
		glow_hdr_threshold = value
		if is_node_ready():
			_apply_post_process()

@export var color_adjustment_enabled: bool = true:
	set(value):
		color_adjustment_enabled = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.5, 1.5, 0.01) var color_brightness: float = 1.0:
	set(value):
		color_brightness = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.5, 1.5, 0.01) var color_contrast: float = 1.05:
	set(value):
		color_contrast = value
		if is_node_ready():
			_apply_post_process()

@export_range(0.0, 2.0, 0.01) var color_saturation: float = 1.1:
	set(value):
		color_saturation = value
		if is_node_ready():
			_apply_post_process()

@export_group("5. Atmosferik Sis (Derinlik)")
@export var fog_enabled: bool = true:
	set(value):
		fog_enabled = value
		if is_node_ready():
			_apply_fog()

@export var fog_color: Color = Color("#DFECF5"):
	set(value):
		fog_color = value
		if is_node_ready():
			_apply_fog()

@export_range(0.0, 1.0, 0.01) var fog_density: float = 0.58:
	set(value):
		fog_density = value
		if is_node_ready():
			_apply_fog()

@export_range(0.0, 1.0, 0.02) var fog_aerial_perspective: float = 0.65:
	set(value):
		fog_aerial_perspective = value
		if is_node_ready():
			_apply_fog()

@export_range(0.0, 1.0, 0.02) var fog_sun_scatter: float = 0.28:
	set(value):
		fog_sun_scatter = value
		if is_node_ready():
			_apply_fog()

@export_range(0.0, 120.0, 0.5, "suffix:m") var fog_depth_begin: float = 34.0:
	set(value):
		fog_depth_begin = value
		if is_node_ready():
			_apply_fog()

@export_range(5.0, 220.0, 1.0, "suffix:m") var fog_depth_end: float = 118.0:
	set(value):
		fog_depth_end = value
		if is_node_ready():
			_apply_fog()

@export_range(0.2, 4.0, 0.05) var fog_depth_curve: float = 1.25:
	set(value):
		fog_depth_curve = value
		if is_node_ready():
			_apply_fog()

@export_range(0.0, 1.0, 0.05) var fog_sky_affect: float = 0.12:
	set(value):
		fog_sky_affect = value
		if is_node_ready():
			_apply_fog()

@export_range(-40.0, 30.0, 0.5, "suffix:m") var fog_height: float = -11.0:
	set(value):
		fog_height = value
		if is_node_ready():
			_apply_fog()

@export_range(0.0, 1.0, 0.005) var fog_height_density: float = 0.045:
	set(value):
		fog_height_density = value
		if is_node_ready():
			_apply_fog()

## Duman görünümü: preset sis rengini mat, hafif gri-beyaz bir tona çeker (0 = preset rengi).
@export_range(0.0, 1.0, 0.01) var fog_smoke_tint: float = 0.55:
	set(value):
		fog_smoke_tint = value
		if is_node_ready():
			_apply_fog()

## Dumanın tonu (parlamaması için saf beyaz değil, hafif gri).
@export var fog_smoke_color: Color = Color("#D9DDE0"):
	set(value):
		fog_smoke_color = value
		if is_node_ready():
			_apply_fog()

## Sis ışık enerjisi (1 altı = mat, parlamayan duman).
@export_range(0.3, 1.5, 0.05) var fog_smoke_energy: float = 0.8:
	set(value):
		fog_smoke_energy = value
		if is_node_ready():
			_apply_fog()

## Güneş saçılımı çarpanı (düşük = sisin güneş yönünde parlaması azalır).
@export_range(0.0, 1.0, 0.05) var fog_smoke_scatter_scale: float = 0.25:
	set(value):
		fog_smoke_scatter_scale = value
		if is_node_ready():
			_apply_fog()

## Derinlik sisi yoğunluk çarpanı.
@export_range(0.5, 3.0, 0.05) var fog_smoke_density_boost: float = 1.3:
	set(value):
		fog_smoke_density_boost = value
		if is_node_ready():
			_apply_fog()

## Yerde süzülen yükseklik sisi çarpanı (duman katmanı hissi).
@export_range(0.5, 5.0, 0.1) var fog_smoke_height_boost: float = 2.5:
	set(value):
		fog_smoke_height_boost = value
		if is_node_ready():
			_apply_fog()

## Sis eğrisi çarpanı (<1 = sis yakında da yumuşakça birikir, duvar gibi değil).
@export_range(0.3, 1.5, 0.05) var fog_smoke_curve_scale: float = 0.7:
	set(value):
		fog_smoke_curve_scale = value
		if is_node_ready():
			_apply_fog()

@export_group("6. Kamera Derinliği (Tilt-Shift DoF)")
## Ortografik kamerada oyuncunun bulunduğu odak bandını net tutar, uzak/yakın kenarları hafif yumuşatır.
@export var dof_enabled: bool = true:
	set(value):
		dof_enabled = value
		if is_node_ready():
			_apply_camera_attributes()

## Camera3D ile oyuncu arasındaki mesafe (player.tscn'de Z = 15.0).
@export_range(1.0, 60.0, 0.25, "suffix:m") var dof_focus_distance: float = 15.0:
	set(value):
		dof_focus_distance = value
		if is_node_ready():
			_apply_camera_attributes()

## Odak mesafesinin ön ve arkasında %100 net kalacak yarım mesafe (ekran ortası net, sadece üst/alt uçlar yumuşar).
@export_range(0.5, 20.0, 0.25, "suffix:m") var dof_sharp_band_half: float = 4.2:
	set(value):
		dof_sharp_band_half = value
		if is_node_ready():
			_apply_camera_attributes()

@export_range(0.5, 30.0, 0.5, "suffix:m") var dof_far_transition: float = 5.5:
	set(value):
		dof_far_transition = value
		if is_node_ready():
			_apply_camera_attributes()

@export_range(0.5, 30.0, 0.5, "suffix:m") var dof_near_transition: float = 5.0:
	set(value):
		dof_near_transition = value
		if is_node_ready():
			_apply_camera_attributes()

## Minyatür/diorama yumuşaklığı (izometrik maket hissi için 0.05 - 0.12 arası önerilir).
@export_range(0.0, 0.25, 0.005) var dof_blur_amount: float = 0.075:
	set(value):
		dof_blur_amount = value
		if is_node_ready():
			_apply_camera_attributes()

@export_range(0.2, 3.0, 0.05) var camera_exposure_multiplier: float = 1.0:
	set(value):
		camera_exposure_multiplier = value
		if is_node_ready():
			_apply_camera_attributes()

@export_group("7. Kayan Bulut Gölgeleri (Cloud Shadows)")
## Harita üzerinde rüzgar yönünde yavaşça kayan yumuşak bulut gölgelerini açar/kapatır.
@export var cloud_shadows_enabled: bool = true:
	set(value):
		cloud_shadows_enabled = value
		if is_node_ready():
			_apply_cloud_shadows()

## Açıkken bulut gölgeleri tam ekran Depth Copy yerine doğrudan zemin shader'ında hesaplanır (çok daha hızlı).
@export var cloud_shadows_use_ground_shader: bool = true:
	set(value):
		cloud_shadows_use_ground_shader = value
		if is_node_ready():
			_apply_cloud_shadows()

## Bulut gölgesi renk tonu (soğuk mavi-gri ton sıcak güneşle kontrast verir).
@export var cloud_shadow_tint: Color = Color("#9EB3D6"):
	set(value):
		cloud_shadow_tint = value
		if is_node_ready():
			_apply_cloud_shadows()

## Zemini karartma yoğunluğu (hafif ve doğal görünüm için 0.20 - 0.45 önerilir).
@export_range(0.0, 0.85, 0.01) var cloud_shadow_opacity: float = 0.32:
	set(value):
		cloud_shadow_opacity = value
		if is_node_ready():
			_apply_cloud_shadows()

@export_range(0.005, 0.15, 0.001) var cloud_scale: float = 0.028:
	set(value):
		cloud_scale = value
		if is_node_ready():
			_apply_cloud_shadows()

## Yüksek değer = daha seyrek bulutlar, düşük değer = daha geniş gölge alanları.
@export_range(0.1, 0.9, 0.01) var cloud_coverage: float = 0.52:
	set(value):
		cloud_coverage = value
		if is_node_ready():
			_apply_cloud_shadows()

@export_range(0.02, 0.4, 0.01) var cloud_softness: float = 0.18:
	set(value):
		cloud_softness = value
		if is_node_ready():
			_apply_cloud_shadows()

@export var cloud_wind_direction: Vector2 = Vector2(1.0, 0.45):
	set(value):
		cloud_wind_direction = value
		if is_node_ready():
			_apply_cloud_shadows()

@export_range(0.0, 0.2, 0.002) var cloud_wind_speed: float = 0.018:
	set(value):
		cloud_wind_speed = value
		if is_node_ready():
			_apply_cloud_shadows()

## Dikey duvar/yamaç yüzeylerine uygulanacak gölge oranı (0 = sadece zemin).
@export_range(0.0, 1.0, 0.02) var cloud_wall_shadow_factor: float = 0.25:
	set(value):
		cloud_wall_shadow_factor = value
		if is_node_ready():
			_apply_cloud_shadows()

@export_range(5.0, 120.0, 1.0, "suffix:m") var cloud_fade_start: float = 28.0:
	set(value):
		cloud_fade_start = value
		if is_node_ready():
			_apply_cloud_shadows()

@export_range(10.0, 180.0, 1.0, "suffix:m") var cloud_fade_end: float = 54.0:
	set(value):
		cloud_fade_end = value
		if is_node_ready():
			_apply_cloud_shadows()

@export_group("8. Zaman Bazlı Güneş Hareketi (Dinamik Güneş)")
## Açıkken güneşin pitch (yükseklik) ve yaw (yön) açısı zamana bağlı olarak gökyüzünde kayar.
@export var dynamic_sun_enabled: bool = true:
	set(value):
		dynamic_sun_enabled = value
		if is_node_ready():
			_apply_sun_light()
			_apply_fill_light()
			_apply_cloud_shadows()
			_sync_process_state()

## Editör görünümünde de güneşin canlı akmasını görmek için açabilirsin (sahne dosyasını bozmaz).
@export var preview_in_editor: bool = false:
	set(value):
		preview_in_editor = value
		if is_node_ready():
			if not value:
				_runtime_time_of_day = time_of_day
				_apply_dynamic_sun_frame()
			_sync_process_state()

@export var sun_cycle_mode: SunCycleMode = SunCycleMode.ARC_LOOP:
	set(value):
		sun_cycle_mode = value

## Güneşin sabahtan akşama bir tam geçiş süresi (saniye). Test için 20-40 sn, oyun için 180-600 sn idealdir.
@export_range(10.0, 3600.0, 5.0, "suffix:sn") var day_cycle_duration_seconds: float = 180.0

## Başlangıç gün saati (0.0 = sabah, 0.5 = öğle zirvesi, 1.0 = akşamüstü). Sürükleyerek canlı test edebilirsin.
@export_range(0.0, 1.0, 0.005) var time_of_day: float = 0.42:
	set(value):
		time_of_day = clampf(value, 0.0, 1.0)
		_runtime_time_of_day = time_of_day
		if is_node_ready():
			_apply_sun_light()
			_apply_fill_light()
			_apply_cloud_shadows()

## Sabah/akşam en alçak güneş yüksekliği (uzun gölgeler).
@export_range(-80.0, -5.0, 0.5, "degrees") var sun_min_pitch_degrees: float = -26.0:
	set(value):
		sun_min_pitch_degrees = value
		if is_node_ready():
			_apply_sun_light()
			_apply_cloud_shadows()

## Öğle vakti en yüksek tepe açısı (kısa gölgeler).
@export_range(-85.0, -15.0, 0.5, "degrees") var sun_max_pitch_degrees: float = -66.0:
	set(value):
		sun_max_pitch_degrees = value
		if is_node_ready():
			_apply_sun_light()
			_apply_cloud_shadows()

## Sabah güneşinin başlangıç yatay (Y) açısı.
@export_range(-180.0, 180.0, 0.5, "degrees") var sun_start_yaw_degrees: float = -35.0:
	set(value):
		sun_start_yaw_degrees = value
		if is_node_ready():
			_apply_sun_light()
			_apply_fill_light()
			_apply_cloud_shadows()

## Akşam güneşinin bitiş yatay (Y) açısı.
@export_range(-180.0, 180.0, 0.5, "degrees") var sun_end_yaw_degrees: float = 125.0:
	set(value):
		sun_end_yaw_degrees = value
		if is_node_ready():
			_apply_sun_light()
			_apply_fill_light()
			_apply_cloud_shadows()

## Güneş ufka yaklaştıkça rengini hafifçe altın/turuncuya kaydırır ve enerjisini yumuşatır.
@export var sync_sun_color_with_time: bool = true:
	set(value):
		sync_sun_color_with_time = value
		if is_node_ready():
			_apply_sun_light()

@export var horizon_sun_color: Color = Color("#FFCA8A"):
	set(value):
		horizon_sun_color = value
		if is_node_ready():
			_apply_sun_light()

@export_range(0.2, 1.0, 0.02) var horizon_energy_factor: float = 0.72:
	set(value):
		horizon_energy_factor = value
		if is_node_ready():
			_apply_sun_light()

@export_group("9. Rüzgar ve Bitki Sallanması (Global Wind)")
## Sahnedeki tüm wind_sway ve su shader'ları bu yön/hız/güç değerleriyle senkronize çalışır.
@export var wind_direction: Vector2 = Vector2(1.0, 0.45):
	set(value):
		wind_direction = value
		if is_node_ready():
			_apply_global_wind()

@export_range(0.0, 8.0, 0.05) var wind_speed: float = 1.6:
	set(value):
		wind_speed = value
		if is_node_ready():
			_apply_global_wind()

@export_range(0.0, 1.0, 0.01) var wind_strength: float = 0.14:
	set(value):
		wind_strength = value
		if is_node_ready():
			_apply_global_wind()

## Açıkken kayan bulut gölgeleri de global rüzgar yönünü takip eder.
@export var sync_cloud_wind_with_global: bool = true:
	set(value):
		sync_cloud_wind_with_global = value
		if is_node_ready():
			_apply_cloud_shadows()

@export_group("10. Ortam Parçacıkları (Ambient Particles)")
@export var ambient_particles_enabled: bool = true:
	set(value):
		ambient_particles_enabled = value
		if is_node_ready():
			_apply_ambient_particles()

## Performans dostu aralık: 24 - 48 arası (0 = kapalı).
@export_range(0, 200, 1) var ambient_particle_amount: int = 32:
	set(value):
		ambient_particle_amount = value
		if is_node_ready():
			_apply_ambient_particles()

@export var ambient_particle_color: Color = Color(1.0, 0.96, 0.84, 0.85):
	set(value):
		ambient_particle_color = value
		if is_node_ready():
			_apply_ambient_particles()

@export_range(0.03, 0.4, 0.01) var ambient_particle_size: float = 0.11:
	set(value):
		ambient_particle_size = value
		if is_node_ready():
			_apply_ambient_particles()

@export_range(0.0, 3.0, 0.05) var ambient_particle_speed: float = 0.55:
	set(value):
		ambient_particle_speed = value
		if is_node_ready():
			_apply_ambient_particles()

@export var ambient_area_extents: Vector3 = Vector3(14.0, 3.5, 14.0):
	set(value):
		ambient_area_extents = value
		if is_node_ready():
			_apply_ambient_particles()

@export_range(-5.0, 15.0, 0.25, "suffix:m") var ambient_height_offset: float = 2.6:
	set(value):
		ambient_height_offset = value
		if is_node_ready():
			_apply_ambient_particles()

## Çalışma zamanında parçacık hacmini aktif izometrik kameranın odak noktasına taşır.
@export var ambient_follow_camera: bool = true:
	set(value):
		ambient_follow_camera = value
		if is_node_ready():
			_sync_process_state()

var _suppress_updates: bool = false
## Pivot kamera geri itildiğinde DoF odağına eklenen çalışma zamanı kayması (kaydedilmez).
var _dof_focus_runtime_offset: float = 0.0
var _in_bulk_apply: bool = false
var _runtime_time_of_day: float = 0.42
var _ping_pong_direction: float = 1.0
var _sun_update_accum: float = 0.0
var _particle_follow_accum: float = 0.0

@onready var sun_light: DirectionalLight3D = get_node_or_null("SunLight")
@onready var fill_light: DirectionalLight3D = get_node_or_null("CoolFillLight")
@onready var world_environment: WorldEnvironment = get_node_or_null("WorldEnvironment")
@onready var cloud_shadows: MeshInstance3D = get_node_or_null("CloudShadows")
@onready var ambient_particles: GPUParticles3D = get_node_or_null("AmbientParticles")


func _ready() -> void:
	_runtime_time_of_day = time_of_day
	_ping_pong_direction = 1.0

	if not Engine.is_editor_hint():
		if randomize_preset_on_ready:
			apply_random_preset()
			return
		elif default_preset != AtmospherePreset.CUSTOM:
			apply_preset(default_preset)
			return
		elif preset != AtmospherePreset.CUSTOM:
			apply_preset(preset)
			return

	_in_bulk_apply = true
	_apply_all()
	_in_bulk_apply = false
	_sync_process_state()


func _sync_process_state() -> void:
	var needs_sun: bool = dynamic_sun_enabled and day_cycle_duration_seconds > 0.0 and (not Engine.is_editor_hint() or preview_in_editor)
	var needs_follow: bool = (
		not Engine.is_editor_hint()
		and ambient_follow_camera
		and ambient_particles_enabled
		and ambient_particle_amount > 0
		and ambient_particles != null
	)
	set_process(needs_sun or needs_follow)


func _process(delta: float) -> void:
	if not Engine.is_editor_hint() and ambient_follow_camera and ambient_particles != null and ambient_particles.visible:
		_particle_follow_accum += delta
		if _particle_follow_accum >= 0.12:
			_particle_follow_accum = 0.0
			_update_ambient_particles_follow()

	if not dynamic_sun_enabled or day_cycle_duration_seconds <= 0.0:
		return
	if Engine.is_editor_hint() and not preview_in_editor:
		return
	var step := delta / day_cycle_duration_seconds
	if sun_cycle_mode == SunCycleMode.PING_PONG:
		_runtime_time_of_day += step * _ping_pong_direction
		if _runtime_time_of_day >= 1.0:
			_runtime_time_of_day = 1.0 - (_runtime_time_of_day - 1.0)
			_ping_pong_direction = -1.0
		elif _runtime_time_of_day <= 0.0:
			_runtime_time_of_day = -_runtime_time_of_day
			_ping_pong_direction = 1.0
		_runtime_time_of_day = clampf(_runtime_time_of_day, 0.0, 1.0)
	else:
		_runtime_time_of_day = fposmod(_runtime_time_of_day + step, 1.0)

	# Güneş dönüşünü saniyede 4 kez güncelle (180 sn döngüde ~0.08° adım): gökyüzü radiance ve gölge yükünü azaltır.
	_sun_update_accum += delta
	if _sun_update_accum >= 0.25:
		_sun_update_accum = 0.0
		_apply_dynamic_sun_frame()


## Çalışma zamanında mevcut gün saatini (0.0 - 1.0) döndürür.
func get_current_time_of_day() -> float:
	return _runtime_time_of_day


## CUSTOM hariç kullanılabilir tüm hazır profillerin listesini döndürür.
func get_available_presets() -> Array[AtmospherePreset]:
	return [
		AtmospherePreset.WARM_DAYLIGHT,
		AtmospherePreset.GOLDEN_HOUR,
		AtmospherePreset.CRISP_MORNING,
		AtmospherePreset.TWILIGHT_MOOD,
		AtmospherePreset.SUNRISE_BLUSH,
		AtmospherePreset.HIGH_NOON_TROPICAL,
		AtmospherePreset.OVERCAST_MIST,
		AtmospherePreset.AUTUMN_AMBER,
		AtmospherePreset.CRIMSON_SUNSET,
		AtmospherePreset.MYSTIC_AURORA,
		AtmospherePreset.RAINFOREST_CANOPY,
		AtmospherePreset.DESERT_SCORCH,
		AtmospherePreset.ALPINE_SNOW,
	]


## Hazır profil için okunabilir Türkçe ad döndürür.
func get_preset_display_name(target_preset: AtmospherePreset = preset) -> String:
	match target_preset:
		AtmospherePreset.WARM_DAYLIGHT:
			return "Sıcak Gündüz"
		AtmospherePreset.GOLDEN_HOUR:
			return "Altın Saat"
		AtmospherePreset.CRISP_MORNING:
			return "Ferah Sabah"
		AtmospherePreset.TWILIGHT_MOOD:
			return "Alacakaranlık"
		AtmospherePreset.SUNRISE_BLUSH:
			return "Şafak Pembesi"
		AtmospherePreset.HIGH_NOON_TROPICAL:
			return "Tropik Öğle"
		AtmospherePreset.OVERCAST_MIST:
			return "Bulutlu & Sisli"
		AtmospherePreset.AUTUMN_AMBER:
			return "Sonbahar Kehribarı"
		AtmospherePreset.CRIMSON_SUNSET:
			return "Kızıl Gün Batımı"
		AtmospherePreset.MYSTIC_AURORA:
			return "Mistik Aurora"
		AtmospherePreset.RAINFOREST_CANOPY:
			return "Yağmur Ormanı"
		AtmospherePreset.DESERT_SCORCH:
			return "Kavurucu Çöl"
		AtmospherePreset.ALPINE_SNOW:
			return "Karlı Zirveler"
		_:
			return "Özel (Custom)"


## Editördeki "Rastgele Profil Dene" düğmesi için mevcut profilden farklı bir profil seçer.
func _on_random_preset_button() -> void:
	apply_random_preset(true)


## Kullanılabilir hazır profiller arasından rastgele birini seçip uygular.
func apply_random_preset(exclude_current: bool = false) -> AtmospherePreset:
	var pool: Array[AtmospherePreset] = get_available_presets()
	if exclude_current and pool.size() > 1:
		pool.erase(preset)
	var chosen: AtmospherePreset = pool[randi_range(0, pool.size() - 1)]
	apply_preset(chosen)
	return chosen


## Sıradaki hazır profile geçer (F3 debug paneli için kullanışlı).
func cycle_next_preset() -> AtmospherePreset:
	var pool: Array[AtmospherePreset] = get_available_presets()
	var idx: int = pool.find(preset)
	var next_preset: AtmospherePreset = pool[(idx + 1) % pool.size()]
	apply_preset(next_preset)
	return next_preset


func apply_preset(target_preset: AtmospherePreset) -> void:
	if target_preset == AtmospherePreset.CUSTOM:
		return
	_suppress_updates = true
	preset = target_preset
	# Ortak temiz taban değerler (önceki profilden kalan değerleri sıfırlar)
	fill_light_enabled = true
	ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	tonemap_mode = Environment.TONE_MAPPER_ACES
	tonemap_exposure = 1.0
	glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	glow_hdr_threshold = 1.0
	color_brightness = 1.0
	color_contrast = 1.05
	color_saturation = 1.10
	fog_aerial_perspective = 0.65
	fog_sky_affect = 0.12
	fog_depth_begin = 34.0
	fog_depth_end = 118.0
	fog_depth_curve = 1.25
	fog_height = -11.0
	fog_height_density = 0.045
	cloud_scale = 0.028
	cloud_coverage = 0.52
	cloud_softness = 0.18
	cloud_wind_speed = 0.018
	wind_speed = 1.6
	wind_strength = 0.14
	ambient_particle_amount = 32
	ambient_particle_size = 0.11
	ambient_particle_speed = 0.55

	match target_preset:
		AtmospherePreset.WARM_DAYLIGHT:
			sun_color = Color("#FFF0D6")
			sun_energy = 0.55
			sun_pitch_degrees = -62.0
			sun_yaw_degrees = 72.0
			fill_light_color = Color("#9EC5FF")
			fill_light_energy = 0.12
			sky_top_color = Color("#5A9AD4")
			sky_horizon_color = Color("#FAF1E0")
			sky_curve = 0.28
			ground_bottom_color = Color("#A8D0EC")
			ground_horizon_color = Color("#FAF1E0")
			ground_curve = 0.26
			ambient_color = Color("#2A3550")
			ambient_sky_contribution = 0.35
			ambient_energy = 0.65
			fog_color = Color("#DFECF5")
			fog_density = 0.58
			fog_aerial_perspective = 0.65
			fog_sun_scatter = 0.28
			color_contrast = 1.05
			color_saturation = 1.10
			cloud_shadow_tint = Color("#9EB3D6")
			cloud_shadow_opacity = 0.32
			ambient_particle_color = Color(1.0, 0.96, 0.84, 0.85)
			dynamic_sun_enabled = true
			time_of_day = 0.42
		AtmospherePreset.GOLDEN_HOUR:
			sun_color = Color("#FFD499")
			sun_energy = 0.60
			sun_pitch_degrees = -34.0
			sun_yaw_degrees = -25.0
			fill_light_color = Color("#7FA6F0")
			fill_light_energy = 0.16
			sky_top_color = Color("#446EA8")
			sky_horizon_color = Color("#F5D3AD")
			sky_curve = 0.30
			ground_bottom_color = Color("#9EB2D1")
			ground_horizon_color = Color("#F5D3AD")
			ground_curve = 0.28
			ambient_color = Color("#5E7BB8")
			ambient_sky_contribution = 0.55
			ambient_energy = 0.52
			fog_color = Color("#DFC5AE")
			fog_density = 0.54
			fog_aerial_perspective = 0.68
			fog_sun_scatter = 0.45
			color_contrast = 1.06
			color_saturation = 1.12
			cloud_shadow_tint = Color("#8D87B8")
			cloud_shadow_opacity = 0.36
			ambient_particle_color = Color(1.25, 0.92, 0.58, 0.88)
			dynamic_sun_enabled = true
			time_of_day = 0.88
		AtmospherePreset.CRISP_MORNING:
			sun_color = Color("#FFF6E5")
			sun_energy = 0.52
			sun_pitch_degrees = -58.0
			sun_yaw_degrees = 10.0
			fill_light_color = Color("#A8DCFF")
			fill_light_energy = 0.14
			sky_top_color = Color("#6AA8DE")
			sky_horizon_color = Color("#F2F7FA")
			sky_curve = 0.28
			ground_bottom_color = Color("#B8DAEE")
			ground_horizon_color = Color("#F2F7FA")
			ground_curve = 0.26
			ambient_color = Color("#85B0D9")
			ambient_sky_contribution = 0.70
			ambient_energy = 0.58
			fog_color = Color("#D4E7F2")
			fog_density = 0.55
			fog_aerial_perspective = 0.65
			fog_sun_scatter = 0.20
			color_contrast = 1.03
			color_saturation = 1.05
			cloud_shadow_tint = Color("#A5C2DB")
			cloud_shadow_opacity = 0.28
			ambient_particle_color = Color(0.95, 0.98, 1.0, 0.78)
			dynamic_sun_enabled = true
			time_of_day = 0.22
		AtmospherePreset.TWILIGHT_MOOD:
			sun_color = Color("#B5D2FF")
			sun_energy = 0.42
			sun_pitch_degrees = -48.0
			sun_yaw_degrees = -20.0
			fill_light_color = Color("#F5B882")
			fill_light_energy = 0.12
			sky_top_color = Color("#233459")
			sky_horizon_color = Color("#6678A1")
			sky_curve = 0.30
			ground_bottom_color = Color("#38476B")
			ground_horizon_color = Color("#6678A1")
			ground_curve = 0.28
			ambient_color = Color("#465D91")
			ambient_sky_contribution = 0.55
			ambient_energy = 0.50
			tonemap_exposure = 0.96
			fog_color = Color("#4E6085")
			fog_density = 0.58
			fog_aerial_perspective = 0.60
			fog_sun_scatter = 0.15
			color_contrast = 1.06
			color_saturation = 1.04
			cloud_shadow_tint = Color("#6D7CA6")
			cloud_shadow_opacity = 0.22
			ambient_particle_color = Color(1.35, 1.45, 0.75, 0.92)
			dynamic_sun_enabled = false
		AtmospherePreset.SUNRISE_BLUSH:
			sun_color = Color("#FFE0CC")
			sun_energy = 0.54
			sun_pitch_degrees = -30.0
			sun_yaw_degrees = -42.0
			fill_light_color = Color("#C2B8FF")
			fill_light_energy = 0.16
			sky_top_color = Color("#5C78B8")
			sky_horizon_color = Color("#F9C8BE")
			sky_curve = 0.30
			ground_bottom_color = Color("#C2B6D6")
			ground_horizon_color = Color("#F9C8BE")
			ground_curve = 0.28
			ambient_color = Color("#7A6E9E")
			ambient_sky_contribution = 0.60
			ambient_energy = 0.58
			fog_color = Color("#EBD0CE")
			fog_density = 0.56
			fog_aerial_perspective = 0.68
			fog_sun_scatter = 0.38
			color_contrast = 1.04
			color_saturation = 1.12
			cloud_shadow_tint = Color("#A89AC7")
			cloud_shadow_opacity = 0.28
			ambient_particle_color = Color(1.15, 0.90, 0.88, 0.84)
			dynamic_sun_enabled = true
			time_of_day = 0.12
		AtmospherePreset.HIGH_NOON_TROPICAL:
			sun_color = Color("#FFFBF0")
			sun_energy = 0.64
			sun_pitch_degrees = -72.0
			sun_yaw_degrees = 48.0
			fill_light_color = Color("#8CE6FF")
			fill_light_energy = 0.14
			sky_top_color = Color("#2F9CE0")
			sky_horizon_color = Color("#E6F7FF")
			sky_curve = 0.26
			ground_bottom_color = Color("#8FD4F0")
			ground_horizon_color = Color("#E6F7FF")
			ground_curve = 0.24
			ambient_color = Color("#4888B8")
			ambient_sky_contribution = 0.62
			ambient_energy = 0.66
			fog_color = Color("#CFEFF9")
			fog_density = 0.48
			fog_aerial_perspective = 0.70
			fog_sun_scatter = 0.22
			color_contrast = 1.06
			color_saturation = 1.16
			cloud_shadow_tint = Color("#88B8D8")
			cloud_shadow_opacity = 0.34
			ambient_particle_color = Color(1.0, 1.0, 0.92, 0.82)
			dynamic_sun_enabled = true
			time_of_day = 0.50
		AtmospherePreset.OVERCAST_MIST:
			sun_color = Color("#E6EEF5")
			sun_energy = 0.44
			sun_pitch_degrees = -52.0
			sun_yaw_degrees = 25.0
			fill_light_color = Color("#B5C9DB")
			fill_light_energy = 0.20
			sky_top_color = Color("#8299B0")
			sky_horizon_color = Color("#DCE5ED")
			sky_curve = 0.32
			ground_bottom_color = Color("#B2C3D1")
			ground_horizon_color = Color("#DCE5ED")
			ground_curve = 0.30
			ambient_color = Color("#7A8FA3")
			ambient_sky_contribution = 0.72
			ambient_energy = 0.64
			fog_color = Color("#CFDCE6")
			fog_density = 0.68
			fog_aerial_perspective = 0.60
			fog_sun_scatter = 0.12
			fog_height_density = 0.065
			color_contrast = 1.01
			color_saturation = 0.92
			cloud_shadow_tint = Color("#90A0B0")
			cloud_shadow_opacity = 0.42
			ambient_particle_color = Color(0.92, 0.96, 1.0, 0.74)
			dynamic_sun_enabled = false
		AtmospherePreset.AUTUMN_AMBER:
			sun_color = Color("#FFCB80")
			sun_energy = 0.58
			sun_pitch_degrees = -38.0
			sun_yaw_degrees = 105.0
			fill_light_color = Color("#98BBE0")
			fill_light_energy = 0.14
			sky_top_color = Color("#567E9E")
			sky_horizon_color = Color("#F5D8B3")
			sky_curve = 0.30
			ground_bottom_color = Color("#B8B4A8")
			ground_horizon_color = Color("#F5D8B3")
			ground_curve = 0.28
			ambient_color = Color("#6B645C")
			ambient_sky_contribution = 0.52
			ambient_energy = 0.56
			fog_color = Color("#E3CEB4")
			fog_density = 0.56
			fog_aerial_perspective = 0.64
			fog_sun_scatter = 0.36
			color_contrast = 1.07
			color_saturation = 1.14
			cloud_shadow_tint = Color("#968D9E")
			cloud_shadow_opacity = 0.34
			ambient_particle_color = Color(1.22, 0.88, 0.48, 0.88)
			dynamic_sun_enabled = true
			time_of_day = 0.76
		AtmospherePreset.CRIMSON_SUNSET:
			sun_color = Color("#FFA575")
			sun_energy = 0.60
			sun_pitch_degrees = -24.0
			sun_yaw_degrees = 128.0
			fill_light_color = Color("#8E82D6")
			fill_light_energy = 0.18
			sky_top_color = Color("#3D3466")
			sky_horizon_color = Color("#F29B79")
			sky_curve = 0.32
			ground_bottom_color = Color("#7E5C7D")
			ground_horizon_color = Color("#F29B79")
			ground_curve = 0.28
			ambient_color = Color("#5C4870")
			ambient_sky_contribution = 0.54
			ambient_energy = 0.52
			tonemap_exposure = 0.98
			fog_color = Color("#CC887A")
			fog_density = 0.58
			fog_aerial_perspective = 0.65
			fog_sun_scatter = 0.52
			color_contrast = 1.08
			color_saturation = 1.16
			cloud_shadow_tint = Color("#7A6894")
			cloud_shadow_opacity = 0.34
			ambient_particle_color = Color(1.38, 0.82, 0.50, 0.90)
			dynamic_sun_enabled = false
		AtmospherePreset.MYSTIC_AURORA:
			sun_color = Color("#B8F0E8")
			sun_energy = 0.44
			sun_pitch_degrees = -46.0
			sun_yaw_degrees = -60.0
			fill_light_color = Color("#A48EF5")
			fill_light_energy = 0.16
			sky_top_color = Color("#1A2E47")
			sky_horizon_color = Color("#5BB5AD")
			sky_curve = 0.30
			ground_bottom_color = Color("#294A5E")
			ground_horizon_color = Color("#5BB5AD")
			ground_curve = 0.28
			ambient_color = Color("#366675")
			ambient_sky_contribution = 0.58
			ambient_energy = 0.52
			tonemap_exposure = 0.98
			fog_color = Color("#3D7578")
			fog_density = 0.60
			fog_aerial_perspective = 0.62
			fog_sun_scatter = 0.18
			color_contrast = 1.06
			color_saturation = 1.12
			cloud_shadow_tint = Color("#57788A")
			cloud_shadow_opacity = 0.26
			ambient_particle_color = Color(0.72, 1.45, 1.28, 0.92)
			dynamic_sun_enabled = false
		AtmospherePreset.RAINFOREST_CANOPY:
			sun_color = Color("#E8F7D4")
			sun_energy = 0.50
			sun_pitch_degrees = -66.0
			sun_yaw_degrees = 58.0
			fill_light_color = Color("#5EC2AD")
			fill_light_energy = 0.18
			sky_top_color = Color("#2C6E78")
			sky_horizon_color = Color("#B8E0CE")
			sky_curve = 0.30
			ground_bottom_color = Color("#3A736A")
			ground_horizon_color = Color("#B8E0CE")
			ground_curve = 0.28
			ambient_color = Color("#234A42")
			ambient_sky_contribution = 0.45
			ambient_energy = 0.64
			tonemap_exposure = 0.98
			fog_color = Color("#94C8BA")
			fog_density = 0.66
			fog_aerial_perspective = 0.62
			fog_sun_scatter = 0.24
			fog_depth_begin = 26.0
			fog_depth_end = 98.0
			fog_height = -7.0
			fog_height_density = 0.085
			color_contrast = 1.06
			color_saturation = 1.18
			cloud_shadow_tint = Color("#567F76")
			cloud_shadow_opacity = 0.42
			cloud_scale = 0.036
			cloud_coverage = 0.46
			cloud_softness = 0.20
			cloud_wind_speed = 0.015
			wind_speed = 1.45
			wind_strength = 0.16
			ambient_particle_amount = 48
			ambient_particle_size = 0.12
			ambient_particle_speed = 0.42
			ambient_particle_color = Color(0.86, 1.38, 0.72, 0.92)
			dynamic_sun_enabled = true
			time_of_day = 0.46
		AtmospherePreset.DESERT_SCORCH:
			sun_color = Color("#FFE6B0")
			sun_energy = 0.70
			sun_pitch_degrees = -56.0
			sun_yaw_degrees = 64.0
			fill_light_color = Color("#88BCE8")
			fill_light_energy = 0.14
			sky_top_color = Color("#3A7EC2")
			sky_horizon_color = Color("#FCE2B6")
			sky_curve = 0.26
			ground_bottom_color = Color("#E0B276")
			ground_horizon_color = Color("#FCE2B6")
			ground_curve = 0.25
			ambient_color = Color("#7A5A3A")
			ambient_sky_contribution = 0.44
			ambient_energy = 0.62
			tonemap_exposure = 1.03
			fog_color = Color("#F0D0A2")
			fog_density = 0.56
			fog_aerial_perspective = 0.62
			fog_sun_scatter = 0.46
			fog_depth_begin = 30.0
			fog_depth_end = 112.0
			fog_height = -9.0
			fog_height_density = 0.055
			color_contrast = 1.08
			color_saturation = 1.12
			cloud_shadow_tint = Color("#B89268")
			cloud_shadow_opacity = 0.22
			cloud_scale = 0.022
			cloud_coverage = 0.62
			cloud_softness = 0.16
			cloud_wind_speed = 0.024
			wind_speed = 2.35
			wind_strength = 0.20
			ambient_particle_amount = 44
			ambient_particle_size = 0.09
			ambient_particle_speed = 1.10
			ambient_particle_color = Color(1.0, 0.87, 0.62, 0.78)
			dynamic_sun_enabled = true
			time_of_day = 0.54
		AtmospherePreset.ALPINE_SNOW:
			sun_color = Color("#F0F7FF")
			sun_energy = 0.60
			sun_pitch_degrees = -48.0
			sun_yaw_degrees = 42.0
			fill_light_color = Color("#8AC2FF")
			fill_light_energy = 0.20
			sky_top_color = Color("#4B84C4")
			sky_horizon_color = Color("#E8F3FC")
			sky_curve = 0.28
			ground_bottom_color = Color("#9FC0DC")
			ground_horizon_color = Color("#E8F3FC")
			ground_curve = 0.26
			ambient_color = Color("#4E6F96")
			ambient_sky_contribution = 0.62
			ambient_energy = 0.64
			tonemap_exposure = 0.96
			fog_color = Color("#D8E8F6")
			fog_density = 0.60
			fog_aerial_perspective = 0.66
			fog_sun_scatter = 0.24
			fog_depth_begin = 28.0
			fog_depth_end = 104.0
			fog_height = -8.0
			fog_height_density = 0.065
			color_contrast = 1.04
			color_saturation = 1.04
			cloud_shadow_tint = Color("#88A7CC")
			cloud_shadow_opacity = 0.28
			cloud_scale = 0.026
			cloud_coverage = 0.54
			cloud_softness = 0.20
			cloud_wind_speed = 0.016
			wind_speed = 1.75
			wind_strength = 0.14
			ambient_particle_amount = 42
			ambient_particle_size = 0.10
			ambient_particle_speed = 0.62
			ambient_particle_color = Color(0.95, 0.98, 1.0, 0.88)
			dynamic_sun_enabled = true
			time_of_day = 0.34

	_runtime_time_of_day = time_of_day
	_suppress_updates = false
	_in_bulk_apply = true
	_apply_all()
	_in_bulk_apply = false
	notify_property_list_changed()
	preset_changed.emit(preset)


func _mark_custom_if_manual() -> void:
	if not _in_bulk_apply and preset != AtmospherePreset.CUSTOM:
		_suppress_updates = true
		preset = AtmospherePreset.CUSTOM
		_suppress_updates = false


func _apply_all() -> void:
	_apply_sun_light()
	_apply_fill_light()
	_apply_sky_and_ambient()
	_apply_post_process()
	_apply_fog()
	_apply_camera_attributes()
	_apply_global_wind()
	_apply_cloud_shadows()
	_apply_ambient_particles()
	_sync_process_state()
	atmosphere_updated.emit()


func _compute_active_sun_pitch() -> float:
	if not dynamic_sun_enabled:
		return sun_pitch_degrees
	var elevation := sin(clampf(_runtime_time_of_day, 0.0, 1.0) * PI)
	return lerpf(sun_min_pitch_degrees, sun_max_pitch_degrees, elevation)


func _compute_active_sun_yaw() -> float:
	if not dynamic_sun_enabled:
		return sun_yaw_degrees
	return lerpf(sun_start_yaw_degrees, sun_end_yaw_degrees, clampf(_runtime_time_of_day, 0.0, 1.0))


func _compute_active_sun_color() -> Color:
	if not dynamic_sun_enabled or not sync_sun_color_with_time:
		return sun_color
	var elevation := sin(clampf(_runtime_time_of_day, 0.0, 1.0) * PI)
	var warmth := pow(1.0 - elevation, 1.6)
	return sun_color.lerp(horizon_sun_color, warmth)


func _compute_active_sun_energy() -> float:
	if not dynamic_sun_enabled or not sync_sun_color_with_time:
		return sun_energy
	var elevation := sin(clampf(_runtime_time_of_day, 0.0, 1.0) * PI)
	return sun_energy * lerpf(horizon_energy_factor, 1.0, elevation)


func _apply_dynamic_sun_frame() -> void:
	var active_pitch := _compute_active_sun_pitch()
	var active_yaw := _compute_active_sun_yaw()
	if sun_light != null:
		sun_light.rotation_degrees = Vector3(active_pitch, active_yaw, 0.0)
		sun_light.light_color = _compute_active_sun_color()
		sun_light.light_energy = _compute_active_sun_energy()
	if fill_light != null:
		fill_light.rotation_degrees = Vector3(fill_pitch_degrees, wrapf(active_yaw + fill_yaw_offset_degrees, -180.0, 180.0), 0.0)
	if sun_light != null:
		var sun_dir := -sun_light.transform.basis.z.normalized()
		if cloud_shadows_use_ground_shader:
			_sync_global_cloud_wind_sun(sun_dir)
		elif cloud_shadows != null:
			var mat := cloud_shadows.get_surface_override_material(0) as ShaderMaterial
			if mat != null:
				mat.set_shader_parameter("sun_direction", sun_dir)


func _apply_sun_light() -> void:
	if _suppress_updates:
		return
	_mark_custom_if_manual()
	if sun_light == null:
		return
	sun_light.light_color = _compute_active_sun_color()
	sun_light.light_energy = _compute_active_sun_energy()
	sun_light.light_indirect_energy = sun_indirect_energy
	sun_light.light_angular_distance = sun_angular_distance
	sun_light.rotation_degrees = Vector3(_compute_active_sun_pitch(), _compute_active_sun_yaw(), 0.0)

	sun_light.shadow_enabled = shadows_enabled
	sun_light.directional_shadow_mode = shadow_mode
	sun_light.directional_shadow_max_distance = shadow_max_distance + _dof_focus_runtime_offset
	sun_light.directional_shadow_fade_start = shadow_fade_start
	sun_light.shadow_blur = shadow_blur
	sun_light.shadow_bias = shadow_bias
	sun_light.shadow_normal_bias = shadow_normal_bias
	sun_light.shadow_opacity = shadow_opacity
	sun_light.directional_shadow_pancake_size = shadow_pancake_size


func _apply_fill_light() -> void:
	if _suppress_updates:
		return
	_mark_custom_if_manual()
	if fill_light == null:
		return
	fill_light.visible = fill_light_enabled
	fill_light.light_color = fill_light_color
	fill_light.light_energy = fill_light_energy
	fill_light.shadow_enabled = false
	fill_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	fill_light.rotation_degrees = Vector3(fill_pitch_degrees, wrapf(_compute_active_sun_yaw() + fill_yaw_offset_degrees, -180.0, 180.0), 0.0)


func _get_environment() -> Environment:
	if world_environment == null:
		return null
	return world_environment.environment


func _apply_sky_and_ambient() -> void:
	if _suppress_updates:
		return
	_mark_custom_if_manual()
	var env := _get_environment()
	if env == null:
		return
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = ambient_light_source
	env.ambient_light_color = ambient_color
	env.ambient_light_sky_contribution = ambient_sky_contribution
	env.ambient_light_energy = ambient_energy

	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
		sky_mat.sky_top_color = sky_top_color
		sky_mat.sky_horizon_color = sky_horizon_color
		sky_mat.sky_curve = sky_curve
		sky_mat.ground_bottom_color = ground_bottom_color
		sky_mat.ground_horizon_color = ground_horizon_color
		sky_mat.ground_curve = ground_curve


func _apply_post_process() -> void:
	if _suppress_updates:
		return
	_mark_custom_if_manual()
	var env := _get_environment()
	if env == null:
		return
	env.tonemap_mode = tonemap_mode
	env.tonemap_exposure = tonemap_exposure
	env.tonemap_agx_contrast = tonemap_agx_contrast

	env.ssao_enabled = ssao_enabled
	env.ssao_radius = ssao_radius
	env.ssao_intensity = ssao_intensity
	env.ssao_power = ssao_power
	env.ssao_detail = ssao_detail
	env.ssao_horizon = 0.08
	env.ssao_sharpness = 0.98
	env.ssao_light_affect = ssao_light_affect

	env.ssil_enabled = ssil_enabled
	env.ssil_radius = ssil_radius
	env.ssil_intensity = ssil_intensity

	env.glow_enabled = glow_enabled
	env.glow_normalized = true
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 1.0)
	env.set_glow_level(2, 0.5)
	env.set_glow_level(3, 0.0)
	env.set_glow_level(4, 0.0)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)
	env.glow_intensity = glow_intensity
	env.glow_strength = glow_strength
	env.glow_bloom = glow_bloom
	env.glow_blend_mode = glow_blend_mode
	env.glow_hdr_threshold = glow_hdr_threshold

	env.adjustment_enabled = color_adjustment_enabled
	env.adjustment_brightness = color_brightness
	env.adjustment_contrast = color_contrast
	env.adjustment_saturation = color_saturation


func _apply_fog() -> void:
	if _suppress_updates:
		return
	_mark_custom_if_manual()
	var env := _get_environment()
	if env == null:
		return
	env.fog_enabled = fog_enabled
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = fog_color.lerp(fog_smoke_color, fog_smoke_tint)
	env.fog_light_energy = fog_smoke_energy
	env.fog_sun_scatter = fog_sun_scatter * fog_smoke_scatter_scale
	env.fog_density = clampf(fog_density * fog_smoke_density_boost, 0.0, 1.0)
	# Aerial perspective sisi gökyüzü rengine boyayıp parlatır; duman tonu arttıkça azalt.
	env.fog_aerial_perspective = fog_aerial_perspective * (1.0 - fog_smoke_tint * 0.7)
	env.fog_sky_affect = fog_sky_affect
	env.fog_depth_begin = fog_depth_begin
	env.fog_depth_end = maxf(fog_depth_end, fog_depth_begin + 1.0)
	env.fog_depth_curve = fog_depth_curve * fog_smoke_curve_scale
	env.fog_height = fog_height
	env.fog_height_density = fog_height_density * fog_smoke_height_boost


func sync_focus_to_camera(camera: Camera3D, target: Node3D = null) -> void:
	if camera == null:
		return
	if target != null:
		var cam_forward := -camera.global_transform.basis.z.normalized()
		var depth := (target.global_position - camera.global_position).dot(cam_forward)
		dof_focus_distance = maxf(1.0, depth)
	else:
		dof_focus_distance = maxf(1.0, absf(camera.position.z))


func _apply_camera_attributes() -> void:
	if _suppress_updates:
		return
	_mark_custom_if_manual()
	if world_environment == null:
		return
	if not (world_environment.camera_attributes is CameraAttributesPractical):
		return
	var attrs := world_environment.camera_attributes as CameraAttributesPractical
	attrs.exposure_multiplier = camera_exposure_multiplier
	attrs.dof_blur_far_enabled = dof_enabled
	attrs.dof_blur_far_transition = dof_far_transition
	attrs.dof_blur_near_enabled = dof_enabled
	attrs.dof_blur_near_transition = dof_near_transition
	attrs.dof_blur_amount = dof_blur_amount
	_apply_dof_distances(attrs)


## Odak mesafesi + çalışma zamanı kayması (ör. pivot kamera geri çekilmesi).
func get_effective_dof_focus_distance() -> float:
	return maxf(1.0, dof_focus_distance + _dof_focus_runtime_offset)


## Kamera kendi ekseninde geri itildiğinde (pivot uzaklaştırma) DoF odağını ve gölge mesafesini
## aynı miktarda kaydırır. Preset'i CUSTOM'a çevirmez; sadece çalışma zamanı içindir.
func set_dof_focus_runtime_offset(offset: float) -> void:
	if is_equal_approx(offset, _dof_focus_runtime_offset):
		return
	_dof_focus_runtime_offset = offset
	if sun_light != null:
		sun_light.directional_shadow_max_distance = shadow_max_distance + offset
	if world_environment != null and world_environment.camera_attributes is CameraAttributesPractical:
		_apply_dof_distances(world_environment.camera_attributes as CameraAttributesPractical)


func _apply_dof_distances(attrs: CameraAttributesPractical) -> void:
	var focus: float = get_effective_dof_focus_distance()
	attrs.dof_blur_far_distance = focus + dof_sharp_band_half
	attrs.dof_blur_near_distance = maxf(0.5, focus - dof_sharp_band_half)


func _apply_cloud_shadows() -> void:
	if _suppress_updates:
		return
	_mark_custom_if_manual()

	var effective_cloud_dir: Vector2 = _get_normalized_wind_dir() if sync_cloud_wind_with_global else cloud_wind_direction
	var sun_dir: Vector3 = -sun_light.transform.basis.z.normalized() if sun_light != null else Vector3(0.166, -0.766, -0.621)

	# 1. Zemin shader'ı modu (varsayılan): tam ekran Depth Copy ve ek draw call maliyetini sıfırlar.
	var lo: float = clampf(cloud_coverage - cloud_softness, 0.0, 0.99)
	var hi: float = clampf(cloud_coverage + cloud_softness, lo + 0.01, 1.0)
	var ground_opacity: float = cloud_shadow_opacity if (cloud_shadows_enabled and cloud_shadows_use_ground_shader) else 0.0
	_set_global_shader_param(&"global_cloud_shadow_opacity", ground_opacity, RenderingServer.GLOBAL_VAR_TYPE_FLOAT)
	_set_global_shader_param(&"global_cloud_shadow_tint", cloud_shadow_tint, RenderingServer.GLOBAL_VAR_TYPE_COLOR)
	_set_global_shader_param(&"global_cloud_params", Vector4(cloud_scale, lo, hi, cloud_wall_shadow_factor), RenderingServer.GLOBAL_VAR_TYPE_VEC4)
	_sync_global_cloud_wind_sun(sun_dir)

	if cloud_shadows == null:
		return

	# Tam ekran post-process quad yalnızca açıkça zemin dışı mod seçilirse görünür olur.
	var use_fullscreen: bool = cloud_shadows_enabled and not cloud_shadows_use_ground_shader
	cloud_shadows.visible = use_fullscreen
	if not use_fullscreen:
		return

	var mat := cloud_shadows.get_surface_override_material(0) as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("shadow_tint", cloud_shadow_tint)
	mat.set_shader_parameter("shadow_opacity", cloud_shadow_opacity)
	mat.set_shader_parameter("cloud_scale", cloud_scale)
	mat.set_shader_parameter("cloud_coverage", cloud_coverage)
	mat.set_shader_parameter("cloud_softness", cloud_softness)
	mat.set_shader_parameter("wind_direction", effective_cloud_dir)
	mat.set_shader_parameter("wind_speed", cloud_wind_speed)
	mat.set_shader_parameter("wall_shadow_factor", cloud_wall_shadow_factor)
	mat.set_shader_parameter("fade_distance_start", cloud_fade_start)
	mat.set_shader_parameter("fade_distance_end", maxf(cloud_fade_end, cloud_fade_start + 1.0))
	mat.set_shader_parameter("sun_direction", sun_dir)


func _sync_global_cloud_wind_sun(sun_dir: Vector3) -> void:
	var raw_dir: Vector2 = _get_normalized_wind_dir() if sync_cloud_wind_with_global else cloud_wind_direction
	var dir_norm: Vector2 = raw_dir.normalized() if raw_dir.length_squared() > 0.0001 else Vector2(1.0, 0.0)
	var sun_y: float = minf(sun_dir.y, -0.25)
	_set_global_shader_param(
		&"global_cloud_wind_sun",
		Vector4(dir_norm.x * cloud_wind_speed, dir_norm.y * cloud_wind_speed, sun_dir.x / sun_y, sun_dir.z / sun_y),
		RenderingServer.GLOBAL_VAR_TYPE_VEC4
	)


func _get_normalized_wind_dir() -> Vector2:
	if wind_direction.length_squared() > 0.0001:
		return wind_direction.normalized()
	return Vector2(1.0, 0.0)


func _apply_global_wind() -> void:
	if _suppress_updates:
		return
	var dir_norm: Vector2 = _get_normalized_wind_dir()
	_set_global_shader_param(&"global_wind_direction", dir_norm, RenderingServer.GLOBAL_VAR_TYPE_VEC2)
	_set_global_shader_param(&"global_wind_speed", wind_speed, RenderingServer.GLOBAL_VAR_TYPE_FLOAT)
	_set_global_shader_param(&"global_wind_strength", wind_strength, RenderingServer.GLOBAL_VAR_TYPE_FLOAT)
	if sync_cloud_wind_with_global:
		_apply_cloud_shadows()
	_apply_ambient_particles()


static var _ensured_global_params: Dictionary = {}

func _set_global_shader_param(
	param_name: StringName,
	value: Variant,
	param_type: RenderingServer.GlobalShaderParameterType
) -> void:
	if Engine.is_editor_hint() and not _ensured_global_params.has(param_name):
		if not RenderingServer.global_shader_parameter_get_list().has(String(param_name)):
			RenderingServer.global_shader_parameter_add(param_name, param_type, value)
		_ensured_global_params[param_name] = true
	RenderingServer.global_shader_parameter_set(param_name, value)


func _apply_ambient_particles() -> void:
	if _suppress_updates:
		return
	if ambient_particles == null:
		return

	var should_emit: bool = ambient_particles_enabled and ambient_particle_amount > 0
	ambient_particles.visible = should_emit
	ambient_particles.emitting = should_emit
	_sync_process_state()
	if ambient_particle_amount > 0 and ambient_particles.amount != ambient_particle_amount:
		ambient_particles.amount = ambient_particle_amount

	var safe_extents := Vector3(
		maxf(1.0, ambient_area_extents.x),
		maxf(0.5, ambient_area_extents.y),
		maxf(1.0, ambient_area_extents.z)
	)
	var aabb_half := safe_extents + Vector3(8.0, 4.0, 8.0)
	ambient_particles.visibility_aabb = AABB(-aabb_half, aabb_half * 2.0)

	if Engine.is_editor_hint() or not ambient_follow_camera:
		ambient_particles.position = Vector3(0.0, ambient_height_offset, 0.0)

	var proc_mat := ambient_particles.process_material as ParticleProcessMaterial
	if proc_mat != null:
		var dir_norm: Vector2 = _get_normalized_wind_dir()
		var wind_factor: float = clampf(0.4 + wind_strength * 3.5, 0.25, 2.5)
		var speed_base: float = ambient_particle_speed * wind_factor
		proc_mat.emission_box_extents = safe_extents
		proc_mat.direction = Vector3(dir_norm.x, -0.16, dir_norm.y).normalized()
		proc_mat.initial_velocity_min = speed_base * 0.65
		proc_mat.initial_velocity_max = speed_base * 1.35
		proc_mat.gravity = Vector3(dir_norm.x * 0.28 * wind_factor, -0.05, dir_norm.y * 0.28 * wind_factor)
		proc_mat.turbulence_noise_strength = clampf(0.32 + wind_strength * 1.4, 0.15, 1.2)

	var quad := ambient_particles.draw_pass_1 as QuadMesh
	if quad != null:
		quad.size = Vector2(ambient_particle_size, ambient_particle_size)
		var quad_mat := quad.material as StandardMaterial3D
		if quad_mat != null:
			quad_mat.albedo_color = ambient_particle_color


func _update_ambient_particles_follow() -> void:
	if Engine.is_editor_hint() or not ambient_follow_camera or ambient_particles == null:
		return
	if not ambient_particles.visible:
		return
	var viewport: Viewport = get_viewport()
	var cam: Camera3D = viewport.get_camera_3d() if viewport != null else null
	if cam == null:
		return
	var cam_forward: Vector3 = -cam.global_transform.basis.z
	var focus_pos: Vector3 = cam.global_position + cam_forward * get_effective_dof_focus_distance()
	ambient_particles.global_position = Vector3(focus_pos.x, ambient_height_offset, focus_pos.z)
