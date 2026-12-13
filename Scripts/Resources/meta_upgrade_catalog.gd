class_name MetaUpgradeCatalog
extends Resource

## Güçlendirmeler dükkanındaki tüm kalıcı yükseltmelerin listesi
## (Resources/MetaUpgrades/meta_upgrade_catalog.tres — StatsManager otomatik yükler).

@export var upgrades: Array[MetaUpgradeData] = []


func find(upgrade_id: String) -> MetaUpgradeData:
	for u: MetaUpgradeData in upgrades:
		if u != null and u.id == upgrade_id:
			return u
	return null
