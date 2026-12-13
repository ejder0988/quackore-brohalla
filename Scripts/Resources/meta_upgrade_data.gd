class_name MetaUpgradeData
extends Resource

## Ana menüdeki Güçlendirmeler dükkanında altınla satın alınan kalıcı yükseltme.
## Her seviye `value_per_level` kadar ödül verir; ödül ortak ödül sistemi
## (AchievementCatalog.RewardType -> ProgressionManager) uygulanır.

@export_group("Kimlik")
## Kayıt anahtarı. Değiştirirsen eski kayıttaki seviye kaybolur.
@export var id: String = ""
@export var title: String = "Yükseltme"
@export_multiline var description: String = ""
## Dükkanda gösterilen logo. Boşsa ödül türüne karşılık gelen kart ikonu kullanılır.
@export var icon: Texture2D = null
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


## Elle ikon atanmadıysa, kartlarda aynı etkiyi gösteren ikonu döndürür.
func get_effective_icon() -> Texture2D:
	if icon != null:
		return icon
	var path: String = CardEffectEntry.ICON_DAMAGE_PATH
	match reward_type:
		AchievementCatalog.RewardType.MAX_HP_FLAT, AchievementCatalog.RewardType.ARMY_HP_PCT, AchievementCatalog.RewardType.MAX_HP_PCT:
			path = CardEffectEntry.ICON_HP_PATH
		AchievementCatalog.RewardType.COOLDOWN_DOWN_PCT:
			path = CardEffectEntry.ICON_COOLDOWN_DOWN_PATH
		AchievementCatalog.RewardType.INSTANT_DEATH_PCT:
			path = CardEffectEntry.ICON_INSTANT_DEATH_PATH
		AchievementCatalog.RewardType.ENEMY_SLOW_PCT:
			path = CardEffectEntry.ICON_SLOW_PATH
		AchievementCatalog.RewardType.SPEED_PCT:
			path = CardEffectEntry.ICON_SPEED_PATH
		AchievementCatalog.RewardType.ATTACK_SPEED_PCT:
			path = CardEffectEntry.ICON_COOLDOWN_DOWN_PATH
		AchievementCatalog.RewardType.CRIT_PCT:
			path = CardEffectEntry.ICON_INSTANT_DEATH_PATH
		AchievementCatalog.RewardType.DODGE_PCT:
			path = CardEffectEntry.ICON_DODGE_PATH
		AchievementCatalog.RewardType.BLOCK_PCT, AchievementCatalog.RewardType.KNOCKBACK_RES_PCT:
			path = CardEffectEntry.ICON_SHIELD_PATH
		AchievementCatalog.RewardType.REGEN_LEVEL:
			path = CardEffectEntry.ICON_HEAL_PATH
		AchievementCatalog.RewardType.RECRUIT_PCT:
			path = CardEffectEntry.ICON_RECRUIT_PATH
	return load(path) as Texture2D
