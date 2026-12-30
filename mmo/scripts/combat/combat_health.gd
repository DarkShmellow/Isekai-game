class_name CombatHealth
extends Node
# Health component for any combatant: the player, an enemy, or a future PvP target.
# State and rules only: no visuals, no input, no movement. The owner node listens to
# the signals and shows them. Damage is clamped to 0..max_health, so health never
# goes below zero, and a dead combatant cannot take more damage until restore().
# `last_attacker` and `last_hit` keep the last hit data for future server checks.

signal changed(current: float, maximum: float)
signal damaged(amount: float, attacker: Node, hit: Dictionary)
signal healed(amount: float)
signal died(hit: Dictionary)

@export var max_health := 100.0
var current := 100.0
var is_dead := false
var last_attacker: Node = null
var last_hit: Dictionary = {}

func _ready() -> void:
	if max_health <= 0.0:
		max_health = 100.0
	if current <= 0.0:
		current = max_health
	current = clampf(current, 0.0, max_health)

# Set the maximum health and fill it. Safe before or after add_child.
func configure(new_max: float) -> void:
	max_health = maxf(new_max, 1.0)
	current = max_health
	is_dead = false
	last_attacker = null
	last_hit = {}
	changed.emit(current, max_health)

# Share of health left, 0..1 (for bars and scaling).
func frac() -> float:
	return clampf(current / maxf(max_health, 0.001), 0.0, 1.0)

# Apply damage. Returns the health actually lost (0 when dead or no damage).
func apply_damage(amount: float, attacker: Node = null, hit: Dictionary = {}) -> float:
	if is_dead or amount <= 0.0:
		return 0.0
	var before := current
	current = maxf(current - amount, 0.0)
	var dealt := before - current
	last_attacker = attacker
	last_hit = hit
	damaged.emit(dealt, attacker, hit)
	changed.emit(current, max_health)
	if current <= 0.0:
		is_dead = true
		died.emit(hit)
	return dealt

# Heal up to the maximum. Returns the health actually gained.
func heal(amount: float) -> float:
	if is_dead or amount <= 0.0:
		return 0.0
	var before := current
	current = minf(current + amount, max_health)
	var got := current - before
	if got > 0.0:
		healed.emit(got)
		changed.emit(current, max_health)
	return got

# Back to full health and alive again (respawn, revive or a test reset).
func restore() -> void:
	configure(max_health)
