class_name MetaUpgradeData
extends Resource

## Ana menüdeki Güçlendirmeler dükkanında altınla satın alınan kalıcı yükseltme.
## Her seviye `value_per_level` kadar ödül verir; ödül başarımlarla aynı sistemden
## (AchievementCatalog.RewardType -> ProgressionManager) uygulanır.

@export_group("Kimlik")
## Kayıt anahtarı. Değiştirirsen eski kayıttaki seviye kaybolur.
@export var id: String = ""
@export var title: String = "Yükseltme"
@export_multiline var description: String = ""
## Kartın vurgu rengi.
@export var accent_color: Color = Color(1.0, 0.82, 0.24, 1.0)

@export_group("Ödül")
@export var reward_type: AchievementCatalog.RewardType = AchievementCatalog.RewardType.DAMAGE_PCT
## Seviye başına eklenen değer (yüzde ödüllerde 5 = %5).
@export var value_per_level: float = 2.0
@export_range(1, 50, 1) var max_level: int = 5

@export_group("Fiyat")
## İlk seviyenin fiyatı (altın).
@export_range(1, 10000, 1) var base_cost: int = 10
## Her seviyede fiyat bu oranla çarpılır.
@export_range(1.0, 4.0, 0.05) var cost_growth: float = 1.6


func get_cost_for_level(current_level: int) -> int:
	return maxi(1, int(round(float(base_cost) * pow(cost_growth, float(current_level)))))


func get_total_value(level: int) -> float:
	return value_per_level * float(clampi(level, 0, max_level))
