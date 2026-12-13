class_name AchievementCatalog
extends RefCounted

## İstatistik ve ödül (güçlendirme) tanımları (veri). StatsManager ve ana menü bu tabloyu okur.

enum RewardType {
	DAMAGE_PCT,
	MAX_HP_FLAT,
	SPEED_PCT,
	ATTACK_SPEED_PCT,
	CRIT_PCT,
	DODGE_PCT,
	BLOCK_PCT,
	REGEN_LEVEL,
	RECRUIT_PCT,
	KNOCKBACK_RES_PCT,
	RANGE_PCT,
	ARMY_HP_PCT,
	ARMY_DAMAGE_PCT,
	## Yeni türler sona eklenir (kayıtlı .tres'lerdeki sayılar kaymasın).
	MAX_HP_PCT,
	COOLDOWN_DOWN_PCT,
	INSTANT_DEATH_PCT,
	ENEMY_SLOW_PCT
}

## Değer biçimleri (UI'da gösterim için).
enum StatFormat { INT, DECIMAL, DISTANCE, TIME }

## İstatistik anahtarı -> {name, fmt}. "best_*" anahtarları en yüksek değeri tutar (toplanmaz).
const STATS: Dictionary = {
	"play_time_s": {"name": "Toplam Oyun Süresi", "fmt": StatFormat.TIME},
	"runs_started": {"name": "Başlatılan Koşu", "fmt": StatFormat.INT},
	"deaths": {"name": "Ölüm (Oyun Sonu)", "fmt": StatFormat.INT},
	"rounds_completed": {"name": "Tamamlanan El", "fmt": StatFormat.INT},
	"best_round": {"name": "Ulaşılan En Yüksek El", "fmt": StatFormat.INT},
	"biomes_visited": {"name": "Keşfedilen Biyom", "fmt": StatFormat.INT},

	"distance_m": {"name": "Yürünen Mesafe", "fmt": StatFormat.DISTANCE},

	"damage_dealt": {"name": "Verilen Hasar (Sen)", "fmt": StatFormat.DECIMAL},
	"army_damage_dealt": {"name": "Verilen Hasar (Ordun)", "fmt": StatFormat.DECIMAL},
	"damage_taken": {"name": "Alınan Hasar", "fmt": StatFormat.DECIMAL},
	"healing_received": {"name": "İyileşme", "fmt": StatFormat.DECIMAL},
	"hits_landed": {"name": "İsabetli Vuruş", "fmt": StatFormat.INT},
	"crits": {"name": "Kritik Vuruş", "fmt": StatFormat.INT},
	"instant_kills": {"name": "Tek Vuruşta Öldürme", "fmt": StatFormat.INT},
	"dodges": {"name": "Kaçınılan Saldırı", "fmt": StatFormat.INT},
	"blocks": {"name": "Bloklanan Saldırı", "fmt": StatFormat.INT},

	"kills_personal": {"name": "Öldürme (Sen)", "fmt": StatFormat.INT},
	"kills_total": {"name": "Öldürme (Ordu Dahil)", "fmt": StatFormat.INT},
	"kills_small": {"name": "Öldürülen Sıska (Small)", "fmt": StatFormat.INT},
	"kills_medium": {"name": "Öldürülen Kaslı (Medium)", "fmt": StatFormat.INT},
	"kills_large": {"name": "Öldürülen Şişman (Large)", "fmt": StatFormat.INT},
	"kills_king": {"name": "Öldürülen Kral (King)", "fmt": StatFormat.INT},
	"enemy_leaders_killed": {"name": "Öldürülen Rakip Lider", "fmt": StatFormat.INT},
	"factions_eliminated": {"name": "Çöken Rakip Ordu", "fmt": StatFormat.INT},

	"recruits": {"name": "Safına Katılan Asker", "fmt": StatFormat.INT},
	"max_army_size": {"name": "En Büyük Ordu", "fmt": StatFormat.INT},
	"leader_transfers": {"name": "Liderlik Devri", "fmt": StatFormat.INT},
	"gold_earned": {"name": "Kazanılan Altın", "fmt": StatFormat.INT},

	"evolutions": {"name": "Sınıf Evrimi", "fmt": StatFormat.INT},
	"max_class_level": {"name": "En Yüksek Sınıf Seviyesi", "fmt": StatFormat.INT},
	"cards_picked": {"name": "Seçilen Kart", "fmt": StatFormat.INT},
	"abilities_used": {"name": "Yetenek Kullanımı", "fmt": StatFormat.INT},
	"sense_used": {"name": "Sezgi Kullanımı", "fmt": StatFormat.INT},

	"apples_collected": {"name": "Toplanan Elma", "fmt": StatFormat.INT},
	"props_broken": {"name": "Kırılan Obje", "fmt": StatFormat.INT},

	"best_kills_run": {"name": "Bir Koşuda En Çok Öldürme", "fmt": StatFormat.INT},
	"best_recruits_run": {"name": "Bir Koşuda En Çok Katılım", "fmt": StatFormat.INT},
	"best_damage_run": {"name": "Bir Koşuda En Çok Hasar", "fmt": StatFormat.DECIMAL},
}

## İstatistik ekranındaki bölümler (sıralı).
const STAT_SECTIONS: Array[Dictionary] = [
	{"title": "Genel", "keys": ["play_time_s", "runs_started", "deaths", "rounds_completed", "best_round", "biomes_visited", "distance_m"]},
	{"title": "Savaş", "keys": ["damage_dealt", "army_damage_dealt", "damage_taken", "healing_received", "hits_landed", "crits", "instant_kills", "dodges", "blocks"]},
	{"title": "Öldürmeler", "keys": ["kills_personal", "kills_total", "kills_small", "kills_medium", "kills_large", "kills_king", "enemy_leaders_killed", "factions_eliminated"]},
	{"title": "Ordu ve Gelişim", "keys": ["recruits", "max_army_size", "leader_transfers", "gold_earned", "evolutions", "max_class_level", "cards_picked", "abilities_used", "sense_used"]},
	{"title": "Keşif", "keys": ["apples_collected", "props_broken"]},
	{"title": "Rekorlar", "keys": ["best_kills_run", "best_recruits_run", "best_damage_run"]},
]

## Koşu içi değerden türetilen rekorlar: koşu stat'ı -> lifetime "best_*" anahtarı.
const RUN_RECORDS: Dictionary = {
	"kills_total": "best_kills_run",
	"recruits": "best_recruits_run",
	"damage_dealt": "best_damage_run",
}


static func get_stat_name(key: String) -> String:
	var def: Dictionary = STATS.get(key, {}) as Dictionary
	return String(def.get("name", key))


static func is_max_stat(key: String) -> bool:
	return key.begins_with("best_") or key.begins_with("max_") or key == "biomes_visited"


static func format_stat(key: String, value: float) -> String:
	var def: Dictionary = STATS.get(key, {}) as Dictionary
	var fmt: int = int(def.get("fmt", StatFormat.INT))
	match fmt:
		StatFormat.DISTANCE:
			if value >= 1000.0:
				return "%.2f km" % (value / 1000.0)
			return "%d m" % int(value)
		StatFormat.TIME:
			var total: int = int(value)
			var h: int = total / 3600
			var m: int = (total % 3600) / 60
			var s: int = total % 60
			if h > 0:
				return "%d sa %02d dk" % [h, m]
			return "%d dk %02d sn" % [m, s]
		StatFormat.DECIMAL:
			return _group_thousands(int(round(value)))
		_:
			return _group_thousands(int(value))


static func format_reward(reward: int, value: float) -> String:
	match reward:
		RewardType.DAMAGE_PCT: return "+%%%s Hasar" % _num(value)
		RewardType.MAX_HP_FLAT: return "+%s Kalp" % _num(value)
		RewardType.SPEED_PCT: return "+%%%s Hareket Hızı" % _num(value)
		RewardType.ATTACK_SPEED_PCT: return "+%%%s Saldırı Hızı" % _num(value)
		RewardType.CRIT_PCT: return "+%%%s Kritik Şansı" % _num(value)
		RewardType.DODGE_PCT: return "+%%%s Kaçınma" % _num(value)
		RewardType.BLOCK_PCT: return "+%%%s Blok Şansı" % _num(value)
		RewardType.REGEN_LEVEL: return "+%s Yenilenme Seviyesi" % _num(value)
		RewardType.RECRUIT_PCT: return "+%%%s Katılma Şansı" % _num(value)
		RewardType.KNOCKBACK_RES_PCT: return "+%%%s Geri İtme Direnci" % _num(value)
		RewardType.RANGE_PCT: return "+%%%s Saldırı Menzili" % _num(value)
		RewardType.ARMY_HP_PCT: return "+%%%s Ordu Canı" % _num(value)
		RewardType.ARMY_DAMAGE_PCT: return "+%%%s Ordu Hasarı" % _num(value)
		RewardType.MAX_HP_PCT: return "+%%%s Maksimum Can" % _num(value)
		RewardType.COOLDOWN_DOWN_PCT: return "-%%%s Bekleme Süresi" % _num(value)
		RewardType.INSTANT_DEATH_PCT: return "+%%%s Tek Vuruşta Öldürme" % _num(value)
		RewardType.ENEMY_SLOW_PCT: return "+%%%s Düşman Yavaşlatma" % _num(value)
	return ""


static func _num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return "%.1f" % v


static func _group_thousands(v: int) -> String:
	var neg: bool = v < 0
	var s: String = str(absi(v))
	var out: String = ""
	var count: int = 0
	for i: int in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "." + out
	return ("-" if neg else "") + out
