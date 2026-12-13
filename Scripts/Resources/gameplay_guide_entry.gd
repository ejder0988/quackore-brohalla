class_name GameplayGuideEntry
extends Resource

## Ayarlar penceresindeki "OYNANIŞ" sekmesinde gösterilen tek bir bilgi satırı.
## Kartlarda anlatılmayan mekanikler (asker kazanma, lider devri, sıralar vb.) burada açıklanır.

## Aynı bölümdeki satırlar tek bir başlık altında toplanır (boşsa başlık çıkmaz).
@export var section: String = ""
## Satırın başlığı.
@export var title: String = ""
## Açıklama metni. BBCode desteklenir: [b]kalın[/b], [color=#ffd24a]renkli[/color], [i]italik[/i].
@export_multiline var body: String = ""
## Opsiyonel küçük ikon (solda gösterilir).
@export var icon: Texture2D = null
## Başlık rengi. Alfa 0 ise temanın varsayılan rengi kullanılır.
@export var accent_color: Color = Color(0.0, 0.0, 0.0, 0.0)


static func create(p_section: String, p_title: String, p_body: String, p_accent: Color = Color(0.0, 0.0, 0.0, 0.0), p_icon: Texture2D = null) -> GameplayGuideEntry:
	var e := GameplayGuideEntry.new()
	e.section = p_section
	e.title = p_title
	e.body = p_body
	e.accent_color = p_accent
	e.icon = p_icon
	return e
