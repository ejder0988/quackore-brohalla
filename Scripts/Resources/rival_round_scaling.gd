class_name RivalRoundScaling
extends Resource

## Belirli bir el (süre) için rakip bot liderlerinin ve askerlerinin güç + katılma olasılığı tablosu.
## ProgressionManager Inspector'ındaki rival_round_table dizisinden her el için ayrı ayrı düzenlenebilir.

@export_range(0.0, 100.0, 1.0, "suffix:%") var rival_recruit_pct: float = 62.0

@export_group("Rakip Lider Çarpanları")
@export var leader_hp_mult: float = 1.35
@export var leader_damage_mult: float = 1.28
@export var leader_speed_mult: float = 1.05
@export_range(0.0, 0.8, 0.01) var leader_block_bonus: float = 0.10

@export_group("Rakip Asker Çarpanları")
@export var follower_hp_mult: float = 1.08
@export var follower_damage_mult: float = 1.08
@export var follower_speed_mult: float = 1.02


static func create(
	p_recruit_pct: float,
	p_l_hp: float,
	p_l_dmg: float,
	p_l_spd: float,
	p_l_blk: float,
	p_f_hp: float,
	p_f_dmg: float,
	p_f_spd: float
) -> RivalRoundScaling:
	var r := RivalRoundScaling.new()
	r.rival_recruit_pct = p_recruit_pct
	r.leader_hp_mult = p_l_hp
	r.leader_damage_mult = p_l_dmg
	r.leader_speed_mult = p_l_spd
	r.leader_block_bonus = p_l_blk
	r.follower_hp_mult = p_f_hp
	r.follower_damage_mult = p_f_dmg
	r.follower_speed_mult = p_f_spd
	return r
