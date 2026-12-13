class_name CardCatalog
extends Resource

## Kart seçim ekranlarının kullandığı tüm kartlar.
## - Genel kartlar: her kartın tier (1..5) alanı hangi sırada olduğunu belirler.
##   Her kart için önce sıra torbadan çekilir (ProgressionManager.general_tier_weights / tier_bag_size / tier_min_gap),
##   sonra o sıradan rastgele bir kart seçilir.
## - Özel kartlar: sınıfa özgü (renkli outline). Süre dolduğunda hedef tamamlandıysa 2 genel + 1 özel kart gelir.

@export_group("Genel Kartlar (Sıra 1-5)")
@export var general_cards: Array[UpgradeCardData] = []

@export_group("Özel Kartlar (Sınıfa Özgü)")
@export var small_special_cards: Array[UpgradeCardData] = []
@export var medium_special_cards: Array[UpgradeCardData] = []
@export var large_special_cards: Array[UpgradeCardData] = []
@export var king_special_cards: Array[UpgradeCardData] = []


func has_general_cards() -> bool:
	for c: UpgradeCardData in general_cards:
		if c != null:
			return true
	return false


func get_general_cards_in_tier(p_tier: int) -> Array[UpgradeCardData]:
	var out: Array[UpgradeCardData] = []
	for c: UpgradeCardData in general_cards:
		if c != null and c.tier == p_tier:
			out.append(c)
	return out


func get_special_cards(class_type: UnitClassProfile.UnitClassType) -> Array[UpgradeCardData]:
	var src: Array[UpgradeCardData] = []
	match class_type:
		UnitClassProfile.UnitClassType.SMALL:
			src = small_special_cards
		UnitClassProfile.UnitClassType.MEDIUM:
			src = medium_special_cards
		UnitClassProfile.UnitClassType.LARGE:
			src = large_special_cards
		UnitClassProfile.UnitClassType.KING:
			src = king_special_cards
	var out: Array[UpgradeCardData] = []
	for c: UpgradeCardData in src:
		if c != null:
			out.append(c)
	return out
