class_name CardStatRollEntry
extends Resource

## Kart üreticisinde bir stat'ın Küçük / Orta / Büyük Buff ve Nerf değerlerini tanımlar.
## Inspector üzerinden her stat'ın tüm değerlerini, ağırlığını ve ikonunu doğrudan değiştirebilirsin.

@export var effect_type: CardEffectEntry.EffectType = CardEffectEntry.EffectType.GENERAL_DAMAGE_PCT
## Boş bırakılırsa Smalls.png içindeki geçici ikon otomatik kullanılır.
@export var icon: Texture2D = null
## Bu stat'ın kartlara gelme olasılık ağırlığı.
@export_range(0.0, 100.0, 0.5) var roll_weight: float = 10.0

@export_group("Buff Olarak Çıkabilir")
@export var allow_as_buff: bool = true
@export var small_buff: float = 8.0
@export var medium_buff: float = 15.0
@export var large_buff: float = 25.0

@export_group("Nerf Olarak Çıkabilir")
@export var allow_as_nerf: bool = true
## Çoğu stat için negatif değer girilir (örn: -6, -12, -20).
## Tek Yeme Riski (PLAYER_ONE_SHOT_RISK_PCT) için pozitif girilir (örn: 3, 5, 10 -> %3, %5, %10).
@export var small_nerf: float = -6.0
@export var medium_nerf: float = -12.0
@export var large_nerf: float = -20.0


func get_buff_value(tier: int) -> float:
	match tier:
		0:
			return small_buff
		1:
			return medium_buff
		_:
			return large_buff


func get_nerf_value(tier: int) -> float:
	match tier:
		0:
			return small_nerf
		1:
			return medium_nerf
		_:
			return large_nerf


static func create(
	p_type: CardEffectEntry.EffectType,
	p_weight: float,
	p_allow_buff: bool,
	p_s_buff: float,
	p_m_buff: float,
	p_l_buff: float,
	p_allow_nerf: bool,
	p_s_nerf: float,
	p_m_nerf: float,
	p_l_nerf: float,
	p_icon: Texture2D = null
) -> CardStatRollEntry:
	var e := CardStatRollEntry.new()
	e.effect_type = p_type
	e.roll_weight = p_weight
	e.allow_as_buff = p_allow_buff
	e.small_buff = p_s_buff
	e.medium_buff = p_m_buff
	e.large_buff = p_l_buff
	e.allow_as_nerf = p_allow_nerf
	e.small_nerf = p_s_nerf
	e.medium_nerf = p_m_nerf
	e.large_nerf = p_l_nerf
	e.icon = p_icon
	return e
