class_name AchievementCatalog
extends RefCounted

## Başarım ve istatistik tanımları (veri). StatsManager ve ana menü bu tabloyu okur.
## Yeni başarım eklemek için ACHIEVEMENTS dizisine bir satır eklemek yeterli.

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
	ARMY_DAMAGE_PCT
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

## id, kategori, başlık, açıklama, stat, hedef, ödül tipi, ödül değeri.
## Ödüller kalıcıdır; açıldığı anda canlı oyuncuya da uygulanır.
const ACHIEVEMENTS: Array[Dictionary] = [
	# --- Hareket ---
	{"id": "walk_1", "cat": "Hareket", "title": "İlk Adımlar", "desc": "Toplam 1 km yürü.", "stat": "distance_m", "target": 1000.0, "reward": RewardType.SPEED_PCT, "value": 2.0},
	{"id": "walk_10", "cat": "Hareket", "title": "Gezgin", "desc": "Toplam 10 km yürü.", "stat": "distance_m", "target": 10000.0, "reward": RewardType.SPEED_PCT, "value": 3.0},
	{"id": "walk_42", "cat": "Hareket", "title": "Maratoncu", "desc": "Toplam 42 km yürü.", "stat": "distance_m", "target": 42000.0, "reward": RewardType.SPEED_PCT, "value": 5.0},
	{"id": "biomes_4", "cat": "Hareket", "title": "Dünya Turu", "desc": "4 farklı biyomu keşfet.", "stat": "biomes_visited", "target": 4.0, "reward": RewardType.SPEED_PCT, "value": 4.0},

	# --- Hasar ---
	{"id": "dmg_100", "cat": "Hasar", "title": "İlk Kan", "desc": "Toplam 100 hasar ver.", "stat": "damage_dealt", "target": 100.0, "reward": RewardType.DAMAGE_PCT, "value": 3.0},
	{"id": "dmg_1k", "cat": "Hasar", "title": "Yıkıcı", "desc": "Toplam 1.000 hasar ver.", "stat": "damage_dealt", "target": 1000.0, "reward": RewardType.DAMAGE_PCT, "value": 5.0},
	{"id": "dmg_10k", "cat": "Hasar", "title": "Kasap", "desc": "Toplam 10.000 hasar ver.", "stat": "damage_dealt", "target": 10000.0, "reward": RewardType.DAMAGE_PCT, "value": 8.0},
	{"id": "dmg_run", "cat": "Hasar", "title": "Tek Kişilik Ordu", "desc": "Tek koşuda 500 hasar ver.", "stat": "best_damage_run", "target": 500.0, "reward": RewardType.ATTACK_SPEED_PCT, "value": 4.0},
	{"id": "army_dmg_2k", "cat": "Hasar", "title": "Ordu Gücü", "desc": "Ordun toplam 2.500 hasar versin.", "stat": "army_damage_dealt", "target": 2500.0, "reward": RewardType.ARMY_DAMAGE_PCT, "value": 5.0},
	{"id": "army_dmg_25k", "cat": "Hasar", "title": "Savaş Makinesi", "desc": "Ordun toplam 25.000 hasar versin.", "stat": "army_damage_dealt", "target": 25000.0, "reward": RewardType.ARMY_DAMAGE_PCT, "value": 10.0},
	{"id": "crit_250", "cat": "Hasar", "title": "Kritik Usta", "desc": "250 kritik vuruş yap.", "stat": "crits", "target": 250.0, "reward": RewardType.CRIT_PCT, "value": 3.0},
	{"id": "instakill_25", "cat": "Hasar", "title": "Tek Darbe", "desc": "25 düşmanı tek vuruşta öldür.", "stat": "instant_kills", "target": 25.0, "reward": RewardType.DAMAGE_PCT, "value": 4.0},

	# --- Öldürme ---
	{"id": "kill_50", "cat": "Öldürme", "title": "Avcı", "desc": "Kendi elinle 50 düşman öldür.", "stat": "kills_personal", "target": 50.0, "reward": RewardType.CRIT_PCT, "value": 2.0},
	{"id": "kill_500", "cat": "Öldürme", "title": "Katliam", "desc": "Kendi elinle 500 düşman öldür.", "stat": "kills_personal", "target": 500.0, "reward": RewardType.CRIT_PCT, "value": 4.0},
	{"id": "kill_2500", "cat": "Öldürme", "title": "Efsane Savaşçı", "desc": "Kendi elinle 2.500 düşman öldür.", "stat": "kills_personal", "target": 2500.0, "reward": RewardType.MAX_HP_FLAT, "value": 1.0},
	{"id": "kill_run_50", "cat": "Öldürme", "title": "Kan Fırtınası", "desc": "Tek koşuda ordunla 50 düşman öldür.", "stat": "best_kills_run", "target": 50.0, "reward": RewardType.ARMY_DAMAGE_PCT, "value": 5.0},
	{"id": "kill_small_300", "cat": "Öldürme", "title": "Sinek Ezici", "desc": "300 Sıska (Small) düşman öldür.", "stat": "kills_small", "target": 300.0, "reward": RewardType.ATTACK_SPEED_PCT, "value": 4.0},
	{"id": "kill_medium_150", "cat": "Öldürme", "title": "Denk Rakip", "desc": "150 Kaslı (Medium) düşman öldür.", "stat": "kills_medium", "target": 150.0, "reward": RewardType.DAMAGE_PCT, "value": 3.0},
	{"id": "kill_large_100", "cat": "Öldürme", "title": "Dev Avcısı", "desc": "100 Şişman (Large) düşman öldür.", "stat": "kills_large", "target": 100.0, "reward": RewardType.KNOCKBACK_RES_PCT, "value": 10.0},
	{"id": "kill_king_25", "cat": "Öldürme", "title": "Kral Katili", "desc": "25 Kral düşman öldür.", "stat": "kills_king", "target": 25.0, "reward": RewardType.ATTACK_SPEED_PCT, "value": 5.0},
	{"id": "leaders_10", "cat": "Öldürme", "title": "Taht Avcısı", "desc": "10 rakip lideri öldür.", "stat": "enemy_leaders_killed", "target": 10.0, "reward": RewardType.REGEN_LEVEL, "value": 1.0},
	{"id": "factions_20", "cat": "Öldürme", "title": "Fatih", "desc": "20 rakip ordunun çöküşüne tanık ol.", "stat": "factions_eliminated", "target": 20.0, "reward": RewardType.MAX_HP_FLAT, "value": 0.5},

	# --- Savunma ---
	{"id": "dodge_100", "cat": "Savunma", "title": "Gölge", "desc": "100 saldırıdan kaçın.", "stat": "dodges", "target": 100.0, "reward": RewardType.DODGE_PCT, "value": 3.0},
	{"id": "dodge_1000", "cat": "Savunma", "title": "Hayalet", "desc": "1.000 saldırıdan kaçın.", "stat": "dodges", "target": 1000.0, "reward": RewardType.DODGE_PCT, "value": 5.0},
	{"id": "block_100", "cat": "Savunma", "title": "Kalkan Duvarı", "desc": "100 saldırıyı blokla.", "stat": "blocks", "target": 100.0, "reward": RewardType.BLOCK_PCT, "value": 3.0},
	{"id": "block_1000", "cat": "Savunma", "title": "Yıkılmaz Kale", "desc": "1.000 saldırıyı blokla.", "stat": "blocks", "target": 1000.0, "reward": RewardType.BLOCK_PCT, "value": 5.0},
	{"id": "taken_200", "cat": "Savunma", "title": "Dayanıklı", "desc": "Toplam 200 hasar al.", "stat": "damage_taken", "target": 200.0, "reward": RewardType.MAX_HP_FLAT, "value": 0.5},
	{"id": "taken_2000", "cat": "Savunma", "title": "Yaralı Gazi", "desc": "Toplam 2.000 hasar al.", "stat": "damage_taken", "target": 2000.0, "reward": RewardType.MAX_HP_FLAT, "value": 1.0},
	{"id": "heal_250", "cat": "Savunma", "title": "Kendi Doktorun", "desc": "Toplam 250 can iyileş.", "stat": "healing_received", "target": 250.0, "reward": RewardType.REGEN_LEVEL, "value": 1.0},

	# --- Ordu ---
	{"id": "recruit_25", "cat": "Ordu", "title": "Lider Doğuyor", "desc": "25 askeri safına kat.", "stat": "recruits", "target": 25.0, "reward": RewardType.RECRUIT_PCT, "value": 3.0},
	{"id": "recruit_250", "cat": "Ordu", "title": "Karizmatik", "desc": "250 askeri safına kat.", "stat": "recruits", "target": 250.0, "reward": RewardType.RECRUIT_PCT, "value": 5.0},
	{"id": "army_10", "cat": "Ordu", "title": "Büyük Ordu", "desc": "Aynı anda 10 askerden oluşan bir ordun olsun.", "stat": "max_army_size", "target": 10.0, "reward": RewardType.ARMY_HP_PCT, "value": 10.0},
	{"id": "army_25", "cat": "Ordu", "title": "İmparatorluk", "desc": "Aynı anda 25 askerden oluşan bir ordun olsun.", "stat": "max_army_size", "target": 25.0, "reward": RewardType.ARMY_HP_PCT, "value": 15.0},
	{"id": "recruit_run_30", "cat": "Ordu", "title": "Toplama Kampı", "desc": "Tek koşuda 30 askeri safına kat.", "stat": "best_recruits_run", "target": 30.0, "reward": RewardType.RECRUIT_PCT, "value": 3.0},
	{"id": "transfer_10", "cat": "Ordu", "title": "Bayrak Devri", "desc": "Liderliği 10 kez bir askerine devret.", "stat": "leader_transfers", "target": 10.0, "reward": RewardType.ARMY_HP_PCT, "value": 5.0},

	# --- Gelişim ---
	{"id": "round_5", "cat": "Gelişim", "title": "Hayatta Kalan", "desc": "5. ele ulaş.", "stat": "best_round", "target": 5.0, "reward": RewardType.MAX_HP_FLAT, "value": 0.5},
	{"id": "round_10", "cat": "Gelişim", "title": "Usta Hayatta Kalan", "desc": "10. ele ulaş.", "stat": "best_round", "target": 10.0, "reward": RewardType.MAX_HP_FLAT, "value": 1.0},
	{"id": "evolve_1", "cat": "Gelişim", "title": "Evrim", "desc": "İlk sınıf evrimini gerçekleştir.", "stat": "evolutions", "target": 1.0, "reward": RewardType.DAMAGE_PCT, "value": 3.0},
	{"id": "class_lv5", "cat": "Gelişim", "title": "Zirve", "desc": "Bir sınıfı 5. seviyeye çıkar.", "stat": "max_class_level", "target": 5.0, "reward": RewardType.ATTACK_SPEED_PCT, "value": 5.0},
	{"id": "cards_50", "cat": "Gelişim", "title": "Kart Koleksiyoncusu", "desc": "Toplam 50 kart seç.", "stat": "cards_picked", "target": 50.0, "reward": RewardType.RANGE_PCT, "value": 3.0},
	{"id": "ability_200", "cat": "Gelişim", "title": "Yetenek Ustası", "desc": "Sınıf yeteneğini 200 kez kullan.", "stat": "abilities_used", "target": 200.0, "reward": RewardType.ATTACK_SPEED_PCT, "value": 4.0},
	{"id": "runs_10", "cat": "Gelişim", "title": "Azimli", "desc": "10 koşu başlat.", "stat": "runs_started", "target": 10.0, "reward": RewardType.MAX_HP_FLAT, "value": 0.5},
	{"id": "time_1h", "cat": "Gelişim", "title": "Bağlılık", "desc": "Toplam 1 saat oyna.", "stat": "play_time_s", "target": 3600.0, "reward": RewardType.REGEN_LEVEL, "value": 1.0},

	# --- Keşif ---
	{"id": "apple_50", "cat": "Keşif", "title": "Bahçıvan", "desc": "50 elma topla.", "stat": "apples_collected", "target": 50.0, "reward": RewardType.REGEN_LEVEL, "value": 1.0},
	{"id": "props_100", "cat": "Keşif", "title": "Yıkım Ekibi", "desc": "100 obje kır.", "stat": "props_broken", "target": 100.0, "reward": RewardType.RANGE_PCT, "value": 5.0},
	{"id": "sense_50", "cat": "Keşif", "title": "Altıncı His", "desc": "Düşman sezgisini 50 kez tetikle.", "stat": "sense_used", "target": 50.0, "reward": RewardType.DODGE_PCT, "value": 2.0},
]

const CATEGORY_COLORS: Dictionary = {
	"Hareket": Color(0.45, 0.88, 0.36, 1.0),
	"Hasar": Color(1.0, 0.42, 0.32, 1.0),
	"Öldürme": Color(0.92, 0.25, 0.30, 1.0),
	"Savunma": Color(0.40, 0.70, 1.0, 1.0),
	"Ordu": Color(0.0, 0.90, 1.0, 1.0),
	"Gelişim": Color(1.0, 0.84, 0.30, 1.0),
	"Keşif": Color(0.75, 0.55, 1.0, 1.0),
}


static func get_category_color(cat: String) -> Color:
	return CATEGORY_COLORS.get(cat, Color(0.8, 0.82, 0.86, 1.0)) as Color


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
