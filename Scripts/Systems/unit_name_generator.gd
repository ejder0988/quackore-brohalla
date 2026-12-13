class_name UnitNameGenerator
extends RefCounted

## Birimlere rastgele "Ad Soyad" verir (kill feed, ordu listesi ve hover paneli için).
## Oyuncunun ismi ayrı tutulur (Player.player_display_name); ileride isim değiştirme ekranı oraya yazabilir.

const DEFAULT_PLAYER_NAME: String = "First Soul"

const names: Array[String] = [
	"Turgut Alp Hoyrazlı", "Asilkan Kabasakal", "Nurettin Çiçekli", "Deniz Toprak",
	"Egemen Ayvaz", "Ahmet Ata", "Kerem Koçak", "Ali Topal",
	"Havoc", "PURP1LE", "Batuhan Ayhan", "Kerem Soybay",
	"Ege Özdemir", "Deren Demirkan", "Belt bezcioğlu", "Mustafa tufan",
	"Batuhan Meriç", "Mehmet enes", "Bengi Mutlu", "Ege Kesbiç",
	"Arif Fırat Kayıs", "Hasna Yıldız", "Bora Mert Kalkan", "Kemal Efe Demir",
	"Çağıl Cömert", "Furkan Süleyman Bozkurt", "Nina arzed", "Oğuz Doğmuş",
	"Taha Yüksel", "Hamdi Yavuz", "Ege Şentuna", "Kerem Birdal",
	"Aras Yılmaz", "Erşan Kuneri", "Egemen Efe Elikara", "Maksım Maınagashev",
	"Oleg Naumov", "Aiexandra Onufriyeva", "Lızaveta Shmykava", "Bozhan Bozanoğlu",
	"H. Efe Akbulut", "Kaan Bozkurt", "Recep Eren", "Loonalone",
	"Saeed Aburahma", "Finlay Matthews", "Kadir Karbuz", "Arda Başkurt",
	"Yiğit alpaslan", "Nazlı Nerih Kozan", "Biray Ezgi Atayeter", "Kenan Keskin",
	"Cemal Gündoğdu", "Celal Arda Yıldırım", "Teoman Ayyıldız", "Erşah Solmaz",
	"Alp Çetin", "Mert Şen", "Ali Yakar", "Emirhan Kırker",
	"Furkan Kağan Yükseler", "Emre özaydın", "Ogün Foan", "Arteka",
	"Barış Gök"
]


static func random_name() -> String:
	var name: String = names[randi() % names.size()]
	return name


## Herhangi bir birimin (Player / Unit) gösterilecek adını döndürür.
static func get_display_name(node: Node) -> String:
	if not is_instance_valid(node):
		return "?"
	if node.has_method("get_display_name"):
		return String(node.call("get_display_name"))
	return String(node.name)
