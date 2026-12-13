class_name UnitBuild
extends RefCounted

## Bir askerin kendi seçtiği kartlardan kazandığı kalıcı bonuslar.
## Ana karakter yok: her asker kendi build'ini taşır; Q ile kontrol değişince build bedenle birlikte geçer.
## Ordu geneli / harita geneli etkiler (ARMY_*, SLOWDOWN_EVERYTHING, asker doğurma, iyileştirme) burada tutulmaz.

var hp_mult: float = 1.0
var bonus_max_hp: float = 0.0
var damage_mult: float = 1.0
var speed_mult: float = 1.0
var attack_speed_mult: float = 1.0
var cooldown_mult: float = 1.0
var range_mult: float = 1.0
var dodge_bonus: float = 0.0
var block_bonus: float = 0.0
var instant_death_bonus: float = 0.0
var one_shot_risk: float = 0.0
var knockback_res_bonus: float = 0.0
var crit_chance: float = 0.0
var recruit_bonus: float = 0.0
var regen_level: int = 0
## Bu askerin toplam öldürme/dövme sayısı.
var kill_count: int = 0
## Bu bar boyunca yaptığı öldürme/dövme (kills_per_unit_level'da durur, stoklanmaz; bar sonunda sıfırlanır).
## Eşiğe ulaştıysa bar dolunca bir kez seviye atlar (Small son seviyede ise sınıf seçimi).
var round_kills: int = 0
## Bu askerin seçtiği kart sayısı.
var card_count: int = 0


## Kart etkisini bu askere uygular. Asker başına olmayan (ordu / genel) etkilerde false döner.
## `out_flags` sözlüğüne "hp" anahtarı yazılırsa çağıran kazanılan max canı doldurur.
func apply_effect(effect_type: CardEffectEntry.EffectType, value: float, max_regen_level: int, out_flags: Dictionary) -> bool:
	var pct: float = value / 100.0
	var abs_pct: float = absf(value) / 100.0
	match effect_type:
		CardEffectEntry.EffectType.PLAYER_MAX_HP_PCT:
			hp_mult = maxf(0.25, hp_mult * (1.0 + pct))
			if pct > 0.0:
				out_flags["hp"] = true
		CardEffectEntry.EffectType.PLAYER_MAX_HP_FLAT:
			bonus_max_hp += value
			if value > 0.0:
				out_flags["hp"] = true
		CardEffectEntry.EffectType.PLAYER_REGEN_LEVEL:
			regen_level = clampi(regen_level + int(round(value)), 0, max_regen_level)
		CardEffectEntry.EffectType.PLAYER_DAMAGE_PCT:
			damage_mult = maxf(0.15, damage_mult * (1.0 + pct))
		CardEffectEntry.EffectType.PLAYER_MOVE_SPEED_PCT:
			speed_mult = maxf(0.25, speed_mult * (1.0 + pct))
		CardEffectEntry.EffectType.PLAYER_SLOWDOWN_WALK_PCT:
			speed_mult = maxf(0.25, speed_mult * (1.0 - abs_pct))
		CardEffectEntry.EffectType.PLAYER_ATTACK_SPEED_PCT:
			attack_speed_mult = maxf(0.20, attack_speed_mult * (1.0 + pct))
		CardEffectEntry.EffectType.PLAYER_COOLDOWN_UP_PCT:
			cooldown_mult = clampf(cooldown_mult * (1.0 + abs_pct), 0.25, 3.0)
		CardEffectEntry.EffectType.PLAYER_COOLDOWN_DOWN_PCT:
			cooldown_mult = clampf(cooldown_mult * (1.0 - abs_pct), 0.25, 3.0)
		CardEffectEntry.EffectType.PLAYER_RANGE_PCT:
			range_mult = maxf(0.30, range_mult * (1.0 + pct))
		CardEffectEntry.EffectType.PLAYER_DODGE_CHANCE_PCT:
			dodge_bonus = clampf(dodge_bonus + pct, -0.50, 0.85)
		CardEffectEntry.EffectType.PLAYER_BLOCK_CHANCE_PCT:
			block_bonus = clampf(block_bonus + pct, -0.50, 0.90)
		CardEffectEntry.EffectType.PLAYER_INSTANT_DEATH_CHANCE_PCT:
			instant_death_bonus = clampf(instant_death_bonus + abs_pct, 0.0, 1.0)
		CardEffectEntry.EffectType.PLAYER_ONE_SHOT_RISK_PCT:
			one_shot_risk = clampf(one_shot_risk + abs_pct, 0.0, 0.95)
		CardEffectEntry.EffectType.PLAYER_KNOCKBACK_RES_PCT:
			knockback_res_bonus = clampf(knockback_res_bonus + pct, -0.50, 0.90)
		CardEffectEntry.EffectType.PLAYER_CRIT_CHANCE_PCT:
			crit_chance = clampf(crit_chance + pct, 0.0, 0.95)
		CardEffectEntry.EffectType.PLAYER_KING_RECRUIT_PCT:
			recruit_bonus = clampf(recruit_bonus + abs_pct, 0.0, 1.0)
		CardEffectEntry.EffectType.PLAYER_RECRUIT_CHANCE_PCT:
			recruit_bonus = clampf(recruit_bonus + pct, -0.50, 1.0)
		_:
			return false
	return true


## Build çarpanlarını mevcut stat çarpanlarının üzerine ekler (çarpımsal).
func apply_to_stats(stats: UnitStats) -> void:
	if stats == null:
		return
	stats.max_hp_multiplier = maxf(0.15, stats.max_hp_multiplier * hp_mult)
	stats.flat_max_hp_bonus += bonus_max_hp
	stats.damage_multiplier = maxf(0.15, stats.damage_multiplier * damage_mult)
	stats.move_speed_multiplier = maxf(0.25, stats.move_speed_multiplier * speed_mult)
	stats.attack_speed_multiplier = maxf(0.20, stats.attack_speed_multiplier * attack_speed_mult)
	stats.attack_cooldown_multiplier = clampf(stats.attack_cooldown_multiplier * cooldown_mult, 0.25, 3.0)
	stats.range_multiplier = maxf(0.30, stats.range_multiplier * range_mult)
