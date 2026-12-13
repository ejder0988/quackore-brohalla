class_name UpgradeCardData
extends Resource

## Hem sınıf geliştirme kartları (Small / Medium / Large) hem de el sonu genel kartlar için
## Inspector'dan tamamen düzenlenebilir kart kaynağı.
## Bir kartta 2 buff, 1 buff + 1 nerf veya birden fazla etki bir arada bulunabilir.

@export var id: String = "custom_card"
@export var title: String = "Yeni Kart"
@export var tag: String = "GELİŞTİRME"
@export_multiline var description: String = ""
@export var accent_color: Color = Color(0.32, 0.88, 0.72, 1.0)
@export var icon: Texture2D = null
## Doluysa kart seçim ekranında kartın kendisi olarak düz şekilde bu resim gösterilir (Sprites/Cards.png).
@export var card_art: Texture2D = null
## Genel kartlar için sıra (1 = en sık, 5 = en nadir). 0 = sırasız (özel kartlar).
@export_range(0, 5) var tier: int = 0
## 0 = sınırsız kez seçilebilir; > 0 = en fazla bu kadar kez seçilebilir.
@export_range(0, 99) var max_stacks: int = 0
@export var effects: Array[CardEffectEntry] = []


static func create(
	p_id: String,
	p_title: String,
	p_tag: String,
	p_description: String,
	p_accent: Color,
	p_effects: Array[CardEffectEntry],
	p_max_stacks: int = 0,
	p_icon: Texture2D = null
) -> UpgradeCardData:
	var card := UpgradeCardData.new()
	card.id = p_id
	card.title = p_title
	card.tag = p_tag
	card.description = p_description
	card.accent_color = p_accent
	card.max_stacks = p_max_stacks
	card.icon = p_icon
	card.effects = p_effects
	return card
