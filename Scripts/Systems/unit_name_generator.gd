class_name UnitNameGenerator
extends RefCounted

## Birimlere rastgele "Ad Soyad" verir (kill feed, ordu listesi ve hover paneli için).
## Oyuncunun ismi ayrı tutulur (Player.player_display_name); ileride isim değiştirme ekranı oraya yazabilir.

const DEFAULT_PLAYER_NAME: String = "Player"

const FIRST_NAMES: Array[String] = [
	"Ali", "Aras", "Fatih", "Mehmet", "Ahmet", "Mustafa", "Emre", "Burak", "Kerem", "Cem",
	"Murat", "Hakan", "Serkan", "Okan", "Tolga", "Volkan", "Kaan", "Baris", "Onur", "Deniz",
	"Yusuf", "Ibrahim", "Halil", "Selim", "Kemal", "Orhan", "Tarik", "Ufuk", "Levent", "Sinan",
	"Erdem", "Berk", "Arda", "Efe", "Mert", "Eren", "Batu", "Alp", "Tuna", "Koray",
	"Ayse", "Zeynep", "Elif", "Merve", "Selin", "Ece", "Derya", "Esra", "Gizem", "Irmak",
]

const LAST_NAMES: Array[String] = [
	"Yilmaz", "Topal", "Al", "Kaya", "Demir", "Sahin", "Celik", "Yildiz", "Aydin", "Ozturk",
	"Arslan", "Dogan", "Kilic", "Aslan", "Cetin", "Kara", "Koc", "Kurt", "Ozdemir", "Simsek",
	"Polat", "Erdogan", "Tekin", "Bulut", "Korkmaz", "Gunes", "Aksoy", "Tas", "Bozkurt", "Unal",
	"Keskin", "Toprak", "Duman", "Sari", "Ates", "Yavuz", "Turan", "Karaca", "Bal", "Tunc",
]


static func random_name() -> String:
	var first: String = FIRST_NAMES[randi() % FIRST_NAMES.size()]
	var last: String = LAST_NAMES[randi() % LAST_NAMES.size()]
	return "%s %s" % [first, last]


## Herhangi bir birimin (Player / Unit) gösterilecek adını döndürür.
static func get_display_name(node: Node) -> String:
	if not is_instance_valid(node):
		return "?"
	if node.has_method("get_display_name"):
		return String(node.call("get_display_name"))
	return String(node.name)
