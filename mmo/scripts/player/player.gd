class_name Player
extends CharacterBody3D
# Player controller (third-person, first-person and Shift Lock all use this one body).
# Simulation only: input intent in, physics state out.
# Visuals live in PlayerAvatar, the camera lives in CameraRig.
# This script has no input or render code, so later the same logic can run on a server.

signal jumped
signal landed
signal defeated				# health reached zero: basic death / defeat state
signal revived					# restored to full health (for future respawn / healing)

@export_group("Movement")
@export var walk_speed := 2.2		# m/s, matches the walk clip speed
@export var run_speed := 6.5		# m/s, matches the run clip speed
@export var run_anim_fraction := 0.8	# show the run clip only near full run speed
@export var acceleration := 26.0		# ground: reach the wish speed fast (m/s per s)
@export var deceleration := 32.0		# ground: stop fast when the stick is released
@export var turn_speed := 12.0			# ground: body turns toward the move direction fast
@export var air_walk_speed := 1.6		# m/s, top air speed with RUN off (lower than walk_speed)
@export var air_run_speed := 4.0		# m/s, top air speed with RUN on (lower than run_speed)
@export var air_acceleration := 6.0		# air: slow steering toward the wish velocity
@export var air_deceleration := 7.0		# air: momentum drops when the stick is released (still softer than ground)
@export var air_turn_speed := 4.0		# air: body turns toward a new direction slowly

@export_group("Temporary testing helper")
# FAST travel helper for crossing the huge island during tests. While the mobile FAST
# button (or the X key) is held, top speed is multiplied by fast_speed_multiplier.
# Not a gameplay ability: set fast_test_enabled = false to disable it.
@export var fast_test_enabled := true
@export var fast_speed_multiplier := 8.0

@export_group("Vertical")
@export var jump_height := 1.5		# meters
@export var gravity := 22.0
@export var jump_buffer_time := 0.12
@export var fall_limit := -25.0

@export_group("Health")
@export var max_health := 100.0		# maximum health (see CombatHealth, shared with enemies)

# Set by Game (or left null in tests).
var input: PlayerInput
var camera_rig: CameraRig
var health: CombatHealth			# health component (child node "Health", created on ready)
var combat: PlayerCombat			# M1 combat component (child node "Combat")
var is_defeated := false			# true after health reached zero

# Intent (camera-relative). x = strafe right, y = forward. Length 0 or 1.
var move_intent := Vector2.ZERO
var run_intent := false

# Output state (read by avatar and camera).
var facing_yaw := 0.0
var horizontal_speed := 0.0
var state: StringName = &"idle"		# idle | walk | run | air

var _jump_buffer := 0.0
var _fast_active := false

func _ready() -> void:
	if camera_rig == null:
		camera_rig = get_node_or_null("CameraRig") as CameraRig
	combat = get_node_or_null("Combat") as PlayerCombat
	if combat != null:
		combat.player = self
	health = get_node_or_null("Health") as CombatHealth
	if health == null:
		health = CombatHealth.new()
		health.name = "Health"
		add_child(health)
	health.configure(max_health)
	health.died.connect(_on_health_died)

# Put the player at a world position and clear motion (spawn, respawn).
func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_jump_buffer = 0.0
	horizontal_speed = 0.0
	state = &"idle"

# Ask for a jump. It fires on the next physics step if the player is on the floor,
# and stays queued for a short time so a slightly early press still works on landing.
func queue_jump() -> void:
	_jump_buffer = jump_buffer_time

# Common combatant entry point (same as enemies and future PvP targets): any attack
# with a "damage" value hurts the player through its CombatHealth component.
func receive_hit(attack: Dictionary, attacker: Node = null, _hit_pos := Vector3.ZERO) -> float:
	if is_defeated or health == null:
		return 0.0
	return health.apply_damage(float(attack.get("damage", 0.0)), attacker, attack)

func _on_health_died(_hit: Dictionary = {}) -> void:
	if is_defeated:
		return
	is_defeated = true
	velocity = Vector3.ZERO
	horizontal_speed = 0.0
	state = &"idle"
	if combat != null:
		combat.combo.cancel()
	defeated.emit()

# Make the player alive and full again (for a future respawn or healing; not used yet).
func revive() -> void:
	if health != null:
		health.restore()
	is_defeated = false
	revived.emit()

func _physics_process(delta: float) -> void:
	if is_defeated:
		# Defeat state: no input, no movement, no jumping or attacking. Gravity still
		# applies so the body rests on the floor.
		move_intent = Vector2.ZERO
		run_intent = false
		if input != null:
			input.consume_jump()
		velocity.x = 0.0
		velocity.z = 0.0
		if is_on_floor():
			velocity.y = 0.0
		else:
			velocity.y -= gravity * delta
		move_and_slide()
		horizontal_speed = 0.0
		state = &"idle"
		return
	if input != null:
		move_intent = input.move_vector()
		run_intent = input.run_wanted()
		if input.consume_jump():
			queue_jump()
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)

	var on_floor := is_on_floor()
	var yaw := camera_rig.yaw if camera_rig != null else 0.0
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var wish := right * move_intent.x + forward * move_intent.y
	var wish_len := minf(wish.length(), 1.0)
	var moving := wish_len > 0.001
	if moving:
		wish = wish / wish_len
	# Speed is fixed: RUN on = full run speed, RUN off = walk speed.
	# A small stick tilt near the center still walks, so a phone stick gives no speed advantage.
	# In the air the top speed is lower (air_walk_speed / air_run_speed), so holding a
	# direction in the air never gives full ground speed. Ground speeds are unchanged.
	var want_run := run_intent and moving
	var normal_speed := run_speed if want_run else walk_speed
	if not on_floor:
		normal_speed = air_run_speed if want_run else air_walk_speed
	# Temporary FAST helper: multiplies the top speed only while it is held.
	# Normal walk (2.2), run (6.5), air speeds, jumping and gravity are unchanged.
	var fast := false
	if input != null and fast_test_enabled:
		fast = input.fast_wanted() and moving
	var max_speed := normal_speed
	if fast:
		max_speed *= fast_speed_multiplier
	var was_fast := _fast_active
	_fast_active = fast

	# Horizontal motion: accelerate toward the wish velocity, or slow down when idle.
	# Ground and air use separate rates. In the air the rate is low, so the player can
	# steer and adjust the direction, but cannot reverse at once. The air slow-down without
	# input is higher than before, so loose momentum is reduced after the stick is released.
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var rate := acceleration if on_floor else air_acceleration
	if not moving:
		rate = deceleration if on_floor else air_deceleration
	horiz = horiz.move_toward(wish * max_speed, rate * delta)
	# Letting go of FAST on the ground restores the normal top speed at once.
	if was_fast and not fast and on_floor:
		horiz = horiz.limit_length(normal_speed)
	velocity.x = horiz.x
	velocity.z = horiz.z

	# Vertical motion: jump from the floor, gravity in the air.
	if on_floor:
		if _jump_buffer > 0.0:
			_jump_buffer = 0.0
			velocity.y = sqrt(2.0 * gravity * jump_height)
			jumped.emit()
		else:
			velocity.y = minf(velocity.y, 0.0)
	else:
		velocity.y -= gravity * delta

	# Turn the body. In first-person and Shift Lock the character always faces the camera's
	# horizontal direction (camera forward = yaw + PI in facing_yaw terms), also when idle
	# or strafing. In normal third-person it turns toward the move direction (slower in the air).
	if camera_rig != null and camera_rig.locks_facing():
		var cf := turn_speed if on_floor else air_turn_speed
		facing_yaw = lerp_angle(facing_yaw, yaw + PI, clampf(cf * delta, 0.0, 1.0))
	elif moving:
		var ts := turn_speed if on_floor else air_turn_speed
		facing_yaw = lerp_angle(facing_yaw, atan2(wish.x, wish.z), clampf(ts * delta, 0.0, 1.0))

	var was_on_floor := on_floor
	move_and_slide()

	horizontal_speed = Vector2(velocity.x, velocity.z).length()
	if not is_on_floor():
		state = &"air"
	elif horizontal_speed >= lerpf(walk_speed, run_speed, run_anim_fraction):
		# Run clip only near full run speed. While turning hard the speed drops a bit,
		# and the walk clip looks better with the slower step.
		state = &"run"
	elif horizontal_speed > 0.25:
		state = &"walk"
	else:
		state = &"idle"
	if is_on_floor() and not was_on_floor:
		landed.emit()
