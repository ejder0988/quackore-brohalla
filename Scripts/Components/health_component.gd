class_name HealthComponent
extends Node

signal damaged(amount: float, current_hp: float, max_hp: float)
signal health_changed(current_hp: float, max_hp: float)
signal died(victim: Node3D, killer: Node3D, killer_faction_id: int)

@export var max_hp: float = 100.0
@export var faction_id: int = 0

var current_hp: float = 100.0
var is_dead: bool = false
var last_attacker: Node3D = null
## Debug: açıkken hiç hasar almaz (F3 panelindeki Ölümsüzlük).
var god_mode: bool = false

var _invulnerable_timer: float = 0.0
var _regen_accum: float = 0.0
var _regen_tick: float = 0.0

## Saniyede yenilenen can (kalp). 0 = yenilenme yok. Oyuncuda ProgressionManager regen seviyesinden gelir.
var regen_per_second: float = 0.0:
	set(value):
		regen_per_second = maxf(0.0, value)
		if regen_per_second > 0.0:
			set_physics_process(true)


func _ready() -> void:
	max_hp = maxf(0.1, max_hp)
	current_hp = max_hp
	is_dead = false
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if _invulnerable_timer > 0.0:
		_invulnerable_timer = maxf(0.0, _invulnerable_timer - delta)
	if regen_per_second > 0.0:
		_tick_regen(delta)
	elif _invulnerable_timer <= 0.0:
		set_physics_process(false)


## Her karede sinyal yaymamak için birikip 0.25 sn'de bir iyileştirir.
func _tick_regen(delta: float) -> void:
	if is_dead or current_hp >= max_hp:
		_regen_accum = 0.0
		_regen_tick = 0.0
		return
	_regen_accum += regen_per_second * delta
	_regen_tick += delta
	if _regen_tick >= 0.25:
		_regen_tick = 0.0
		heal(_regen_accum)
		_regen_accum = 0.0


func initialize(p_max_hp: float, p_faction_id: int) -> void:
	max_hp = maxf(0.1, p_max_hp)
	faction_id = p_faction_id
	current_hp = max_hp
	is_dead = false
	last_attacker = null
	health_changed.emit(current_hp, max_hp)


func set_faction_id(new_faction_id: int) -> void:
	faction_id = new_faction_id


func set_invulnerable(duration: float) -> void:
	_invulnerable_timer = maxf(_invulnerable_timer, duration)
	if _invulnerable_timer > 0.0:
		set_physics_process(true)


func is_invulnerable() -> bool:
	return _invulnerable_timer > 0.0


func take_damage(amount: float, attacker: Node3D, attacker_faction_id: int) -> void:
	if is_dead or amount <= 0.0 or _invulnerable_timer > 0.0 or god_mode:
		return
	if not SquadManager.is_hostile(attacker_faction_id, faction_id):
		return

	last_attacker = attacker
	var hp_before: float = current_hp
	current_hp = maxf(0.0, current_hp - amount)
	StatsManager.record_damage(self, hp_before - current_hp, attacker, attacker_faction_id)
	damaged.emit(amount, current_hp, max_hp)
	health_changed.emit(current_hp, max_hp)

	if current_hp <= 0.0:
		is_dead = true
		var victim: Node3D = get_parent() as Node3D
		died.emit(victim, attacker, attacker_faction_id)


func heal(amount: float) -> float:
	if is_dead or amount <= 0.0:
		return 0.0
	var before: float = current_hp
	current_hp = minf(max_hp, current_hp + amount)
	var healed: float = current_hp - before
	if healed > 0.0001:
		health_changed.emit(current_hp, max_hp)
		StatsManager.record_heal(self, healed)
	return healed


func set_max_hp(new_max_hp: float, fill_gained_capacity: bool = false) -> void:
	var clamped_max: float = maxf(0.1, new_max_hp)
	var delta_max: float = clamped_max - max_hp
	max_hp = clamped_max
	if fill_gained_capacity and delta_max > 0.0:
		current_hp = minf(max_hp, current_hp + delta_max)
	else:
		current_hp = minf(max_hp, current_hp)
	if not is_dead and current_hp <= 0.0:
		current_hp = minf(0.1, max_hp)
	health_changed.emit(current_hp, max_hp)


func increase_max_hp(delta_amount: float, fill_gained_capacity: bool = true) -> void:
	set_max_hp(max_hp + delta_amount, fill_gained_capacity)


func reset_health(custom_hp: float = -1.0) -> void:
	is_dead = false
	if custom_hp > 0.0:
		current_hp = clampf(custom_hp, 1.0, max_hp)
	else:
		current_hp = max_hp
	last_attacker = null
	health_changed.emit(current_hp, max_hp)


func get_health_ratio() -> float:
	return clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
