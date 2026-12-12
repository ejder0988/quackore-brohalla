class_name CardEffectEntry
extends Resource

## Tek bir kart üzerindeki bir Buff veya Nerf etkisini tanımlar.
## Godot Inspector üzerinden değer, ikon ve metin tamamen düzenlenebilir.

enum EffectType {
	PLAYER_MAX_HP_PCT,        ## Lider Maksimum Canı (% değişim, örn: +20 veya -15)
	PLAYER_DAMAGE_PCT,        ## Lider Hasarı (% değişim)
	PLAYER_MOVE_SPEED_PCT,    ## Lider Hareket Hızı (% değişim)
	PLAYER_ATTACK_SPEED_PCT,  ## Lider Saldırı Hızı (% değişim)
	PLAYER_RANGE_PCT,         ## Lider Saldırı/Algılama Menzili (% değişim)
	PLAYER_DODGE_CHANCE_PCT,  ## Lider Kaçınma / Dodge Şansı (+% eklemeli, örn: 20 = +%20)
	PLAYER_BLOCK_CHANCE_PCT,  ## Lider Blok Şansı (+% eklemeli, Large sınıfı için)
	PLAYER_ONE_SHOT_RISK_PCT, ## Lider Tek Yeme Riski (NERF! örn: 5 = %5 ihtimalle tek yeme)
	PLAYER_KNOCKBACK_RES_PCT, ## Lider Geri İtme Direnci (+% eklemeli)
	PLAYER_CRIT_CHANCE_PCT,   ## Lider Kritik Vuruş Şansı (+% eklemeli, 2x hasar)
	ARMY_MAX_HP_PCT,          ## Ordu Maksimum Canı (% değişim)
	ARMY_DAMAGE_PCT,          ## Ordu Hasarı (% değişim)
	ARMY_MOVE_SPEED_PCT,      ## Ordu Hareket Hızı (% değişim)
	GENERAL_DAMAGE_PCT,       ## Genel Hasar (Hem Lider hem Ordu % değişim)
	HEAL_ALLY_UNITS_COUNT,    ## En Yaralı N Adamı Tam İyileştir (örn: 3 = +3)
	HEAL_ALL_UNITS_PCT,       ## Lider ve Tüm Orduyu % İyileştir (örn: 50 = +%50)
	HEAL_PLAYER_PCT           ## Sadece Lideri % İyileştir (örn: 100 = +%100)
}

const ICON_ONESHOT_PATH: String = "res://Resources/Icons/icon_oneshot.tres"
const ICON_SPEED_PATH: String = "res://Resources/Icons/icon_speed.tres"
const ICON_DODGE_PATH: String = "res://Resources/Icons/icon_dodge.tres"
const ICON_SLOW_PATH: String = "res://Resources/Icons/icon_slow.tres"
const ICON_HP_PATH: String = "res://Resources/Icons/icon_hp.tres"
const ICON_SHIELD_PATH: String = "res://Resources/Icons/icon_shield.tres"
const ICON_COOLDOWN_PATH: String = "res://Resources/Icons/icon_cooldown.tres"
const ICON_HEAL_PATH: String = "res://Resources/Icons/icon_heal.tres"
const ICON_DAMAGE_PATH: String = "res://Resources/Icons/icon_damage.tres"

@export var effect_type: EffectType = EffectType.GENERAL_DAMAGE_PCT
## Yüzdelik etkiler için değer (örn: 20 -> +%20, -15 -> -%15, 5 -> %5).
## HEAL_ALLY_UNITS_COUNT için iyileştirilecek asker sayısı (örn: 3 -> +3).
@export var value: float = 10.0
## True ise kartta kırmızı (NERF), false ise yeşil (BUFF) renkte gösterilir.
@export var is_nerf: bool = false
## Bu etkinin kartta gösterilecek ikonu. Boş bırakılırsa Smalls.png içindeki geçici ikon otomatik gelir.
## Kendi detaylı ikonlarını buraya sürükleyerek istediğin gibi değiştirebilirsin.
@export var icon: Texture2D = null
## Boş bırakılırsa sadece kısa değer (örn: +%20, -%15, %5, +3) yazılır. İstersen özel değer metni girebilirsin.
@export var custom_label: String = ""


## Kartlarda açıklama olmadan sadece kısa değer metnini döndürür (%5, +10, -15 vb.).
func get_value_text() -> String:
	if not custom_label.strip_edges().is_empty():
		return custom_label.strip_edges()

	var abs_val: float = absf(value)
	var val_str: String = "%d" % int(round(abs_val)) if is_equal_approx(abs_val, round(abs_val)) else "%.1f" % abs_val
	var sign_str: String = "+" if value >= 0.0 else "-"

	match effect_type:
		EffectType.PLAYER_ONE_SHOT_RISK_PCT:
			return "%%%s" % val_str
		EffectType.HEAL_ALLY_UNITS_COUNT:
			return "+%d" % maxi(1, int(round(abs_val)))
		_:
			return "%s%%%s" % [sign_str, val_str]


func get_display_text() -> String:
	return get_value_text()


func get_effective_icon() -> Texture2D:
	if icon != null:
		return icon
	return load(get_default_icon_path(effect_type, value)) as Texture2D


static func get_default_icon_path(p_type: EffectType, p_value: float = 1.0) -> String:
	match p_type:
		EffectType.PLAYER_ONE_SHOT_RISK_PCT:
			return ICON_ONESHOT_PATH
		EffectType.PLAYER_DODGE_CHANCE_PCT:
			return ICON_DODGE_PATH
		EffectType.PLAYER_MOVE_SPEED_PCT, EffectType.ARMY_MOVE_SPEED_PCT:
			return ICON_SLOW_PATH if p_value < 0.0 else ICON_SPEED_PATH
		EffectType.PLAYER_ATTACK_SPEED_PCT:
			return ICON_COOLDOWN_PATH
		EffectType.PLAYER_MAX_HP_PCT, EffectType.ARMY_MAX_HP_PCT:
			return ICON_HP_PATH
		EffectType.PLAYER_BLOCK_CHANCE_PCT, EffectType.PLAYER_KNOCKBACK_RES_PCT:
			return ICON_SHIELD_PATH
		EffectType.HEAL_ALLY_UNITS_COUNT, EffectType.HEAL_ALL_UNITS_PCT, EffectType.HEAL_PLAYER_PCT:
			return ICON_HEAL_PATH
		EffectType.PLAYER_DAMAGE_PCT, EffectType.ARMY_DAMAGE_PCT, EffectType.GENERAL_DAMAGE_PCT, EffectType.PLAYER_RANGE_PCT:
			return ICON_DAMAGE_PATH
		EffectType.PLAYER_CRIT_CHANCE_PCT:
			return ICON_ONESHOT_PATH
	return ICON_DAMAGE_PATH


func is_negative_effect() -> bool:
	if is_nerf:
		return true
	if effect_type == EffectType.PLAYER_ONE_SHOT_RISK_PCT:
		return value > 0.0
	return value < 0.0


static func create(
	p_type: EffectType,
	p_value: float,
	p_is_nerf: bool = false,
	p_custom_label: String = "",
	p_icon: Texture2D = null
) -> CardEffectEntry:
	var entry := CardEffectEntry.new()
	entry.effect_type = p_type
	entry.value = p_value
	entry.is_nerf = p_is_nerf or (p_type == EffectType.PLAYER_ONE_SHOT_RISK_PCT and p_value > 0.0) or (p_value < 0.0)
	entry.custom_label = p_custom_label
	entry.icon = p_icon
	return entry
