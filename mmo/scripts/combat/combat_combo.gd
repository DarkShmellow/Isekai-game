class_name CombatCombo
extends RefCounted
# Timing state machine for the three-hit M1 basic attack chain. No nodes, no visuals:
# it only says WHEN an attack starts, WHEN its hit lands and WHEN the combo resets.
# Anyone (player, future PvP client, server or a test) can drive it with press() and
# tick(delta).
#
# Rules:
#   - State IDLE: press() starts hit 1.
#   - State ATTACK: press() within INPUT_WINDOW after the hit moment buffers the next
#     hit; it starts at the hit's chain_time (fast follow-up, cannot skip a hit).
#     Hit 3 cannot be followed up.
#   - No press in the window: the combo resets to IDLE, the next press starts at hit 1.
#   - After hit 3: RECOVERY for RECOVERY_TIME; press() is ignored (locked out).
#   - After recovery: IDLE again, the next press starts at hit 1.

signal attack_started(index: int, def: Dictionary)
signal attack_hit(index: int, def: Dictionary)
signal recovery_started(duration: float)
signal recovery_finished()
signal combo_finished()

enum State { IDLE, ATTACK, RECOVERY }

var state: State = State.IDLE
var index := 0					# current hit (1..3) while attacking, 0 otherwise
var time := 0.0					# seconds spent in the current hit or recovery
var buffered := false			# a follow-up press was accepted and waits for chain_time
var recovery_duration := 0.0
var input_window := CombatAttack.INPUT_WINDOW
var recovery_time := CombatAttack.RECOVERY_TIME
var _hit_pending := false

func is_idle() -> bool:
	return state == State.IDLE

func is_attacking() -> bool:
	return state == State.ATTACK

func is_recovering() -> bool:
	return state == State.RECOVERY

func current_def() -> Dictionary:
	if state == State.ATTACK and index > 0:
		return CombatAttack.attack_for(index)
	return {}

# True while the follow-up M1 input window of the current hit is still open.
func in_window() -> bool:
	if state != State.ATTACK or index >= CombatAttack.count():
		return false
	var def := CombatAttack.attack_for(index)
	return time <= float(def["hit_time"]) + input_window

# Seconds left in the follow-up window (0 when it is closed).
func window_left() -> float:
	if state != State.ATTACK:
		return 0.0
	var def := CombatAttack.attack_for(index)
	return maxf(float(def["hit_time"]) + input_window - time, 0.0)

# True while the current hit's attack animation is still playing (for the avatar).
func anim_active() -> bool:
	if state != State.ATTACK:
		return false
	return time <= float(CombatAttack.attack_for(index)["end_time"])

# Progress 0..1 through the current hit's attack animation.
func anim_phase() -> float:
	if state != State.ATTACK:
		return 0.0
	return clampf(time / maxf(float(CombatAttack.attack_for(index)["end_time"]), 0.001), 0.0, 1.0)

# One M1 press. Returns true when the press belongs to the combo.
func press() -> bool:
	match state:
		State.IDLE:
			_start(1)
			return true
		State.ATTACK:
			if index >= CombatAttack.count():
				return false			# hit 3 cannot be chained: recovery follows
			if not in_window():
				return false
			buffered = true
			if time >= float(CombatAttack.attack_for(index)["chain_time"]):
				_start(index + 1)
			return true
		_:
			return false				# RECOVERY: the player is locked out

func tick(delta: float) -> void:
	if state == State.IDLE:
		return
	time += delta
	if state == State.RECOVERY:
		if time >= recovery_duration:
			state = State.IDLE
			index = 0
			time = 0.0
			buffered = false
			recovery_finished.emit()
			combo_finished.emit()
		return
	var def := CombatAttack.attack_for(index)
	if _hit_pending and time >= float(def["hit_time"]):
		_hit_pending = false
		attack_hit.emit(index, def)
	if index >= CombatAttack.count():
		if time >= float(def["chain_time"]):
			state = State.RECOVERY
			time = 0.0
			buffered = false
			recovery_duration = recovery_time
			recovery_started.emit(recovery_duration)
		return
	if buffered and time >= float(def["chain_time"]):
		_start(index + 1)
		return
	if time > float(def["hit_time"]) + input_window:
		# No follow-up press in time: the combo is over. The next press starts at hit 1.
		state = State.IDLE
		index = 0
		time = 0.0
		buffered = false
		combo_finished.emit()

# Stop any attack or recovery at once (defeat, dimension change, test reset).
func cancel() -> void:
	if state == State.IDLE:
		return
	state = State.IDLE
	index = 0
	time = 0.0
	buffered = false
	_hit_pending = false
	combo_finished.emit()

func _start(i: int) -> void:
	index = i
	state = State.ATTACK
	time = 0.0
	buffered = false
	_hit_pending = true
	attack_started.emit(index, CombatAttack.attack_for(index))
