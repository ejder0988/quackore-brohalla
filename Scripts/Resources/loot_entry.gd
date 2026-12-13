class_name LootEntry
extends Resource

## Kırılabilir objelerin (varil, çömlek, sandık) ganimet tablosundaki tek satır.
## Yeni bir ganimet türü eklemek için PickupItem.PickupType'a değer ekleyip
## PickupItem._apply_effect / _build_default_texture içinde davranışını tanımlamak yeterli.

@export var pickup_type: PickupItem.PickupType = PickupItem.PickupType.APPLE
## Tablodan seçilme ağırlığı (diğer satırlara oranla).
@export_range(0.0, 100.0, 0.1) var weight: float = 1.0
## Bu satır seçildiğinde gerçekten düşme olasılığı.
@export_range(0.0, 1.0, 0.01) var drop_chance: float = 1.0
@export_range(1, 10) var min_count: int = 1
@export_range(1, 10) var max_count: int = 1
## Etki miktarı (elma için iyileştirilen can). 0 ise türün varsayılanı kullanılır.
@export var amount_override: float = 0.0


static func make(
	p_type: PickupItem.PickupType,
	p_weight: float = 1.0,
	p_chance: float = 1.0,
	p_min: int = 1,
	p_max: int = 1
) -> LootEntry:
	var e := LootEntry.new()
	e.pickup_type = p_type
	e.weight = p_weight
	e.drop_chance = p_chance
	e.min_count = p_min
	e.max_count = maxi(p_min, p_max)
	return e
