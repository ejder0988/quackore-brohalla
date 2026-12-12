class_name CardRecipeRule
extends Resource

## Bir kartın hangi kombinasyonla ve hangi yüzdelik ağırlıkla çıkacağını belirler.
## Örnekler:
## - "1 Küçük Buff" (weight_pct = 30, small_buff_count = 1)
## - "2 Orta Buff + 1 Küçük Nerf" (weight_pct = 20, medium_buff_count = 2, small_nerf_count = 1)

@export var recipe_name: String = "1 Küçük Buff"
## Bu kart kombinasyonunun çıkma ağırlığı / yüzdeliği (tüm tariflerin toplamına göre oranlanır).
@export_range(0.0, 100.0, 0.5, "suffix:%") var weight_pct: float = 25.0

@export_group("Buff Sayıları")
@export_range(0, 4) var small_buff_count: int = 1
@export_range(0, 4) var medium_buff_count: int = 0
@export_range(0, 4) var large_buff_count: int = 0

@export_group("Nerf Sayıları")
@export_range(0, 4) var small_nerf_count: int = 0
@export_range(0, 4) var medium_nerf_count: int = 0
@export_range(0, 4) var large_nerf_count: int = 0


static func create(
	p_name: String,
	p_weight_pct: float,
	p_s_buff: int = 0,
	p_m_buff: int = 0,
	p_l_buff: int = 0,
	p_s_nerf: int = 0,
	p_m_nerf: int = 0,
	p_l_nerf: int = 0
) -> CardRecipeRule:
	var r := CardRecipeRule.new()
	r.recipe_name = p_name
	r.weight_pct = p_weight_pct
	r.small_buff_count = p_s_buff
	r.medium_buff_count = p_m_buff
	r.large_buff_count = p_l_buff
	r.small_nerf_count = p_s_nerf
	r.medium_nerf_count = p_m_nerf
	r.large_nerf_count = p_l_nerf
	return r
