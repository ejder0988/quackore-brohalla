class_name GameplayGuide
extends Resource

## "OYNANIŞ" sekmesinin içeriği. Varsayılan örnek: Resources/UI/gameplay_guide.tres
## - Editörde: .tres'i açıp `entries` listesine satır ekle / sil / sırala.
## - Kodda: `guide.add_entry("BÖLÜM", "Başlık", "Açıklama")` ve ardından
##   `SettingsWindow.set_gameplay_guide(guide)` ile pencereyi tazele.

## Sekmede yukarıdan aşağıya bu sırayla gösterilir.
@export var entries: Array[GameplayGuideEntry] = []


func add_entry(section: String, title: String, body: String, accent: Color = Color(0.0, 0.0, 0.0, 0.0), icon: Texture2D = null) -> GameplayGuideEntry:
	var e: GameplayGuideEntry = GameplayGuideEntry.create(section, title, body, accent, icon)
	entries.append(e)
	emit_changed()
	return e


func clear_entries() -> void:
	entries.clear()
	emit_changed()
