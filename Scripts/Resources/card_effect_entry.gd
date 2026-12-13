class_name CardEffectEntry
extends Resource

## Tek bir kart üzerindeki bir Buff veya Nerf etkisini tanımlar.
## Godot Inspector üzerinden değer, ikon ve metin tamamen düzenlenebilir.

enum EffectType {
	PLAYER_MAX_HP_PCT,              ## 0: Lider Maksimum Canı (% değişim)
	PLAYER_DAMAGE_PCT,              ## 1: Lider Hasarı (% değişim)
	PLAYER_MOVE_SPEED_PCT,          ## 2: Lider Hareket Hızı (% değişim)
	PLAYER_ATTACK_SPEED_PCT,        ## 3: Lider Saldırı Hızı (% değişim)
	PLAYER_RANGE_PCT,               ## 4: Lider Saldırı/Algılama Menzili (% değişim)
	PLAYER_DODGE_CHANCE_PCT,        ## 5: Genel - Dodge (+% eklemeli)
	PLAYER_BLOCK_CHANCE_PCT,        ## 6: Build (Large) - Block (+% eklemeli)
	PLAYER_ONE_SHOT_RISK_PCT,       ## 7: Genel - Broke Bone (NERF! % ihtimalle tek yeme)
	PLAYER_KNOCKBACK_RES_PCT,       ## 8: Lider Geri İtme Direnci (+% eklemeli)
	PLAYER_CRIT_CHANCE_PCT,         ## 9: Lider Kritik Vuruş Şansı (+% eklemeli)
	ARMY_MAX_HP_PCT,                ## 10: Ordu Maksimum Canı (% değişim)
	ARMY_DAMAGE_PCT,                ## 11: Ordu Hasarı (% değişim)
	ARMY_MOVE_SPEED_PCT,            ## 12: Ordu Hareket Hızı (% değişim)
	GENERAL_DAMAGE_PCT,             ## 13: Genel Hasar (% değişim)
	HEAL_ALLY_UNITS_COUNT,          ## 14: En Yaralı N Adamı Tam İyileştir
	HEAL_ALL_UNITS_PCT,             ## 15: Lider ve Tüm Orduyu % İyileştir
	HEAL_PLAYER_PCT,                ## 16: Sadece Lideri % İyileştir
	PLAYER_RECRUIT_CHANCE_PCT,      ## 17: Genel - Recruit (+% eklemeli)
	PLAYER_INSTANT_DEATH_CHANCE_PCT,## 18: Build (Medium) - Instant Death (vuruşta anında öldürme +%)
	PLAYER_KING_RECRUIT_PCT,        ## 19: Build (King) - 100% Recruit (taç ikonu, safına katma +%)
	PLAYER_COOLDOWN_UP_PCT,         ## 20: Genel - Cooldown Up (NERF! Saldırı bekleme süresi artar)
	PLAYER_COOLDOWN_DOWN_PCT,       ## 21: Genel - Cooldown Down (BUFF! Saldırı bekleme süresi azalır)
	SLOWDOWN_EVERYTHING_PCT,        ## 22: Genel - Slowdown Everything (BUFF! Tüm düşmanları yavaşlatır)
	PLAYER_SLOWDOWN_WALK_PCT,       ## 23: Genel - Slowdown Walk (NERF! Oyuncu yürüme hızını yavaşlatır)
	PLAYER_MAX_HP_FLAT,             ## 24: Sağlık - Max Kalp Artışı (+N kalp, şapkalı kalp)
	PLAYER_HEAL_FLAT,               ## 25: Sağlık - Kalp İyileştirme (+N kalp, max canı geçemez)
	PLAYER_REGEN_LEVEL,             ## 26: Sağlık - Regeneration seviyesi (+N seviye, saniyede can yenilenir)
	SPAWN_ALLY_UNITS,               ## 27: Ordu - Anında N asker kazandırır (oyuncunun mevcut sınıfında, beyaz adam)
	SPAWN_RANDOM_CLASS_ALLIES       ## 28: Ordu - Anında N sürpriz asker (sınıfı rastgele, siyah ? siluet)
}

const ICON_ONESHOT_PATH: String = "res://Resources/Icons/icon_oneshot.tres"
const ICON_SPEED_PATH: String = "res://Resources/Icons/icon_speed.tres"
const ICON_DODGE_PATH: String = "res://Resources/Icons/icon_dodge.tres"
const ICON_SLOW_PATH: String = "res://Resources/Icons/icon_slow.tres"
const ICON_HP_PATH: String = "res://Resources/Icons/icon_hp.tres"
const ICON_SHIELD_PATH: String = "res://Resources/Icons/icon_shield.tres"
const ICON_COOLDOWN_DOWN_PATH: String = "res://Resources/Icons/icon_cooldown.tres"
const ICON_COOLDOWN_UP_PATH: String = "res://Resources/Icons/icon_cooldown_up.tres"
const ICON_HEAL_PATH: String = "res://Resources/Icons/icon_heal.tres"
const ICON_DAMAGE_PATH: String = "res://Resources/Icons/icon_damage.tres"
const ICON_RECRUIT_PATH: String = "res://Resources/Icons/icon_recruit.tres"
const ICON_INSTANT_DEATH_PATH: String = "res://Resources/Icons/icon_instant_death.tres"
const ICON_KING_RECRUIT_PATH: String = "res://Resources/Icons/icon_king_recruit.tres"

@export var effect_type: EffectType = EffectType.PLAYER_DODGE_CHANCE_PCT
## Yüzdelik etkiler için değer (örn: 10 -> +%10, 15 -> -%15).
## Kalp etkileri (PLAYER_MAX_HP_FLAT, PLAYER_HEAL_FLAT) için kalp sayısı (örn: 1 -> +1).
@export var value: float = 10.0
## True ise kartta kırmızı (NERF), false ise yeşil (BUFF) renkte gösterilir.
@export var is_nerf: bool = false
## Bu etkinin kartta gösterilecek ikonu. Boş bırakılırsa Icon 1.png'deki varsayılan ikon otomatik gelir.
@export var icon: Texture2D = null
## Boş bırakılırsa sadece kısa değer (örn: +%10, -%15, +1) yazılır.
@export var custom_label: String = ""
## 0 ise sabit değer kullanılır. value değerinden büyükse kart alındığında value..random_max_value arası rastgele değer çekilir (sürpriz kartlar).
@export var random_max_value: float = 0.0


func get_value_text() -> String:
	if not custom_label.strip_edges().is_empty():
		return custom_label.strip_edges()

	var abs_val: float = absf(value)
	if has_random_range():
		return "?"
	var val_str: String = "%d" % int(round(abs_val)) if is_equal_approx(abs_val, round(abs_val)) else "%.1f" % abs_val
	var sign_str: String = "+" if value >= 0.0 else "-"

	match effect_type:
		EffectType.PLAYER_ONE_SHOT_RISK_PCT:
			return "%%%s" % val_str
		EffectType.PLAYER_COOLDOWN_UP_PCT:
			return "+%%%s" % val_str
		EffectType.PLAYER_COOLDOWN_DOWN_PCT:
			return "-%%%s" % val_str
		EffectType.SLOWDOWN_EVERYTHING_PCT, EffectType.PLAYER_SLOWDOWN_WALK_PCT:
			return "-%%%s" % val_str
		EffectType.PLAYER_KING_RECRUIT_PCT:
			if abs_val >= 100.0:
				return "%100"
			return "+%%%s" % val_str
		EffectType.PLAYER_MAX_HP_FLAT, EffectType.PLAYER_HEAL_FLAT, EffectType.PLAYER_REGEN_LEVEL:
			return "%s%s" % [sign_str, val_str]
		EffectType.HEAL_ALLY_UNITS_COUNT:
			return "+%d" % maxi(1, int(round(abs_val)))
		EffectType.SPAWN_ALLY_UNITS, EffectType.SPAWN_RANDOM_CLASS_ALLIES:
			return "+%d" % maxi(1, int(round(abs_val)))
		_:
			return "%s%%%s" % [sign_str, val_str]


func has_random_range() -> bool:
	return random_max_value > value


## Kart alındığında uygulanacak değer (rastgele aralık varsa o aralıktan çekilir).
func roll_value() -> float:
	if has_random_range():
		return randf_range(value, random_max_value)
	return value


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
		EffectType.PLAYER_SLOWDOWN_WALK_PCT, EffectType.SLOWDOWN_EVERYTHING_PCT:
			return ICON_SLOW_PATH
		EffectType.PLAYER_COOLDOWN_UP_PCT:
			return ICON_COOLDOWN_UP_PATH
		EffectType.PLAYER_COOLDOWN_DOWN_PCT:
			return ICON_COOLDOWN_DOWN_PATH
		EffectType.PLAYER_ATTACK_SPEED_PCT:
			return ICON_COOLDOWN_UP_PATH if p_value < 0.0 else ICON_COOLDOWN_DOWN_PATH
		EffectType.PLAYER_MAX_HP_PCT, EffectType.ARMY_MAX_HP_PCT, EffectType.PLAYER_MAX_HP_FLAT:
			return ICON_HP_PATH
		EffectType.PLAYER_BLOCK_CHANCE_PCT, EffectType.PLAYER_KNOCKBACK_RES_PCT:
			return ICON_SHIELD_PATH
		EffectType.PLAYER_INSTANT_DEATH_CHANCE_PCT, EffectType.PLAYER_CRIT_CHANCE_PCT:
			return ICON_INSTANT_DEATH_PATH
		EffectType.PLAYER_KING_RECRUIT_PCT:
			return ICON_KING_RECRUIT_PATH
		EffectType.PLAYER_RECRUIT_CHANCE_PCT, EffectType.SPAWN_ALLY_UNITS, EffectType.SPAWN_RANDOM_CLASS_ALLIES:
			return ICON_RECRUIT_PATH
		EffectType.HEAL_ALLY_UNITS_COUNT, EffectType.HEAL_ALL_UNITS_PCT, EffectType.HEAL_PLAYER_PCT, EffectType.PLAYER_HEAL_FLAT, EffectType.PLAYER_REGEN_LEVEL:
			return ICON_HEAL_PATH
		EffectType.PLAYER_DAMAGE_PCT, EffectType.ARMY_DAMAGE_PCT, EffectType.GENERAL_DAMAGE_PCT, EffectType.PLAYER_RANGE_PCT:
			return ICON_DAMAGE_PATH
	return ICON_DAMAGE_PATH


func is_negative_effect() -> bool:
	if is_nerf:
		return true
	match effect_type:
		EffectType.PLAYER_ONE_SHOT_RISK_PCT, EffectType.PLAYER_COOLDOWN_UP_PCT, EffectType.PLAYER_SLOWDOWN_WALK_PCT:
			return true
		EffectType.PLAYER_COOLDOWN_DOWN_PCT, EffectType.SLOWDOWN_EVERYTHING_PCT:
			return false
		_:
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
	var auto_nerf: bool = (
		p_type == EffectType.PLAYER_ONE_SHOT_RISK_PCT
		or p_type == EffectType.PLAYER_COOLDOWN_UP_PCT
		or p_type == EffectType.PLAYER_SLOWDOWN_WALK_PCT
	)
	var auto_buff: bool = (
		p_type == EffectType.PLAYER_COOLDOWN_DOWN_PCT
		or p_type == EffectType.SLOWDOWN_EVERYTHING_PCT
	)
	entry.is_nerf = p_is_nerf or auto_nerf or (not auto_buff and p_value < 0.0)
	entry.custom_label = p_custom_label
	entry.icon = p_icon
	return entry
