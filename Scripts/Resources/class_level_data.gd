class_name ClassLevelData
extends Resource

## Bir sınıfın belirli bir seviyesine (1..5) ait görsel animasyonları ve savaş istatistiklerini tutar.
## Medium, Large ve King sınıfları kendi seviyelerine ait animasyonları hazır olduğunda bu alanlara
## doğrudan Inspector üzerinden sürükleyip bırakabilir.

@export_range(1, 5) var level: int = 1

@export_group("Animasyonlar (Opsiyonel)")
## Tek kare veya çok kareli duruş (idle) klibi.
@export var idle_animation: SpriteAnimationClip = null
## Bu seviyede sırayla oynatılacak saldırı animasyonları (Small için her seviyede 2 klip).
@export var attack_animations: Array[SpriteAnimationClip] = []
## Blok yapıldığında oynatılacak klip (Large sınıfı için).
@export var block_animation: SpriteAnimationClip = null
## Düşman öldürülüp safına katıldığında oynatılacak klip (King sınıfı için).
@export var recruit_animation: SpriteAnimationClip = null
## Tek atan darbe (Instant Death) tetiklendiğinde oynatılacak klip (Medium / Muscular sınıfı için).
@export var instant_death_animation: SpriteAnimationClip = null

@export_group("Seviye İstatistikleri")
@export var max_hp: float = 3.0
@export var damage: float = 1.0
@export var attack_cooldown: float = 0.85
@export var move_speed: float = 4.5
@export_range(0.0, 0.95, 0.01) var dodge_chance: float = 0.0
@export_range(0.0, 1.0, 0.01) var auto_block_chance: float = 0.0
## Medium sınıfı için vuruşta anında öldürme (Instant Death) olasılığı.
@export_range(0.0, 1.0, 0.01) var instant_death_chance: float = 0.0
## King sınıfı için öldürülen düşmanı safına katma (Recruit) olasılık bonusu.
@export_range(0.0, 1.0, 0.01) var recruit_chance_bonus: float = 0.0
