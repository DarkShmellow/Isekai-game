class_name BlueSlime
extends CharacterBody3D
# First dungeon enemy: a blue, slightly transparent slime (temporary placeholder look).
# Behaviour: sees the player inside DETECT_RANGE and in clear line of sight -> jumps
# toward the player -> lands -> waits 2-3 s -> jumps again. It never walks or chases:
# it only moves during a jump and waits on the ground between jumps.
# Jump length: a fixed JUMP_DISTANCE while the player is far; shorter when the player
# is closer than that; a short hop straight onto the player (contact damage) when the
# player is very close. A wall in the jump line is not jumped into, and after two
# jumps that barely moved it holds its turn until the player moves. So it cannot hop
# forever toward an unreachable spot.
# Combat: CombatHealth child, hurtbox Area3D on physics layer 2 (see CombatAttack),
# receive_hit() applies damage, stun (third M1 hit) and a small controlled knockback.

signal defeated(slime: BlueSlime)
signal hurt(amount: float, attack: Dictionary)

enum State { IDLE, WAIT, JUMP, STUN, DEAD }

const MAX_HEALTH := 60.0
const DETECT_RANGE := 11.0			# metres, player must be this close to notice them
const DETECT_HEIGHT := 3.0
const JUMP_DISTANCE := 4.0			# normal fixed jump length in metres
const CLOSE_RANGE := 2.0			# very close: short hop onto the player's hitbox
const GRAVITY := 18.0
const APEX_NORMAL := 1.9			# jump arc height for a full jump
const APEX_CLOSE := 0.85			# lower hop arc for close jumps
const CONTACT_RADIUS := 1.25		# landing within this distance hits the player
const CONTACT_HEIGHT := 2.2		# includes landing on top of the player's body (1.8 m tall)
const CONTACT_DAMAGE := 10.0
const BLOCK_RETRY := 0.4			# wait before retrying a blocked jump
const STUN_KNOCKBACK_TIME := 0.12	# knockback lasts this long, so it stays short
const DEATH_TIME := 0.25			# defeated slime is removed after this
const HURTBOX_RADIUS := 0.55
const HURTBOX_LAYER := 2
const BODY_LAYER := 4				# enemies: not on the world layer, so they do not push the player
const BODY_MASK := 1				# collides with dungeon floor, walls and pillars only
const SLIME_COLOR := Color(0.20, 0.50, 0.98, 0.72)
const EYE_COLOR := Color(0.06, 0.08, 0.18)
const BAR_HEIGHT := 1.55

var slime_index := 0
var active := true				# false = inactive encounter enemy: no processing, no bar
var player: Player
var health: CombatHealth
var health_bar: EnemyHealthBar
var visual: Node3D
var hurtbox: Area3D
var state: State = State.IDLE
var wait_time := 2.5				# seconds on the ground between jumps (2.0 .. 3.0)
var wait_left := 0.0
var stun_left := 0.0
var jumps_started := 0
var jumps_landed := 0
var last_jump_distance := 0.0
var last_land_blocked := false
var stuck_skips := 0

var _air_t := 0.0
var _was_airborne := false
var _jump_from := Vector3.ZERO
var _jump_len := 0.0
var _knock := Vector3.ZERO
var _knock_speed := 0.0
var _squash_t := 0.0
var _wobble_t := 0.0
var _death_t := 0.0
var _stuck_jumps := 0
var _stuck_player_pos := Vector3.ZERO

func _ready() -> void:
	collision_layer = BODY_LAYER
	collision_mask = BODY_MASK
	add_to_group("enemies")
	health = CombatHealth.new()
	health.name = "Health"
	health.max_health = MAX_HEALTH
	add_child(health)
	health.configure(MAX_HEALTH)
	health.died.connect(_on_health_died)
	_build_body_shape()
	_build_visual()
	_build_hurtbox()
	health_bar = EnemyHealthBar.new()
	health_bar.name = "HealthBar"
	health_bar.position = Vector3(0.0, BAR_HEIGHT, 0.0)
	add_child(health_bar)
	health_bar.bind(health)

# Spawn index sets the small wait difference (2.0, 2.5, 3.0 s) so the three slimes
# do not all jump at the same moment, while all stay inside the 2-3 s rule.
func set_index(i: int) -> void:
	slime_index = i
	wait_time = 2.0 + 0.5 * float(i)

# Encounter activation (Dungeon Run Update 001): a slime in a section whose encounter
# has not started yet is inactive: no _physics_process, no _process and no bar, so it
# costs nothing while the player is elsewhere. set_active(true) wakes it up.
func set_active(on: bool) -> void:
	if state == State.DEAD:
		on = false
	active = on
	set_physics_process(on)
	set_process(on)
	if on:
		velocity = Vector3.ZERO
		state = State.IDLE
		wait_left = 0.0
		_stuck_jumps = 0
	if health_bar != null:
		health_bar.visible = on and health != null and not health.is_dead

func rest_position() -> Vector3:
	return global_position + Vector3(0.0, 0.5, 0.0)

# ---------- body, placeholder look ----------

func _build_body_shape() -> void:
	var cs := CollisionShape3D.new()
	cs.name = "BodyShape"
	var sh := SphereShape3D.new()
	sh.radius = 0.5
	cs.shape = sh
	cs.position = Vector3(0.0, 0.5, 0.0)
	add_child(cs)

func _build_visual() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var body_mesh := SphereMesh.new()
	body_mesh.radius = 0.55
	body_mesh.height = 0.95			# slightly flattened round slime
	body_mesh.radial_segments = 24
	body_mesh.rings = 12
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = body_mesh
	body.position = Vector3(0.0, 0.48, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = SLIME_COLOR
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.12
	m.metallic_specular = 0.55
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	m.emission_enabled = true
	m.emission = Color(0.10, 0.28, 0.65)
	m.emission_energy_multiplier = 0.25
	body.material_override = m
	visual.add_child(body)
	# two small dark eyes on the front (+Z)
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.075
	eye_mesh.height = 0.15
	eye_mesh.radial_segments = 10
	eye_mesh.rings = 5
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = EYE_COLOR
	eye_mat.roughness = 0.3
	for sx in [-0.19, 0.19]:
		var eye := MeshInstance3D.new()
		eye.mesh = eye_mesh
		eye.position = Vector3(float(sx), 0.58, 0.44)
		eye.material_override = eye_mat
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.add_child(eye)

func _build_hurtbox() -> void:
	hurtbox = Area3D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 1 << (HURTBOX_LAYER - 1)
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	hurtbox.monitorable = true
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = HURTBOX_RADIUS
	cs.shape = sh
	cs.position = Vector3(0.0, 0.5, 0.0)
	hurtbox.add_child(cs)
	add_child(hurtbox)

# ---------- behaviour ----------

func _physics_process(delta: float) -> void:
	if not active and state != State.DEAD:
		return
	if state == State.DEAD:
		_death_t -= delta
		if _death_t <= 0.0:
			queue_free()
		return
	_wobble_t += delta
	var on_floor := is_on_floor()
	if not on_floor:
		velocity.y -= GRAVITY * delta
	else:
		if velocity.y < 0.0:
			velocity.y = 0.0
		# Stop any leftover slide on the ground (never during a jump or a knockback).
		if state != State.JUMP and state != State.STUN:
			velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
	_air_t += delta
	match state:
		State.IDLE:
			if _sees_player():
				if not _try_jump():
					state = State.WAIT
					wait_left = BLOCK_RETRY
		State.WAIT:
			if not _sees_player():
				state = State.IDLE
				wait_left = 0.0
			else:
				wait_left -= delta
				if wait_left <= 0.0:
					if not _try_jump():
						wait_left = BLOCK_RETRY
		State.JUMP:
			if not on_floor:
				_was_airborne = true
			elif _was_airborne:
				_land()
		State.STUN:
			# The slime loses its normal behaviour: no jumping, only the short knockback
			# decaying to zero. It recovers to WAIT once the stun time is over.
			if _knock.length() > 0.05:
				velocity.x = _knock.x
				velocity.z = _knock.z
				_knock = _knock.move_toward(Vector3.ZERO, _knock_speed / STUN_KNOCKBACK_TIME * delta)
			else:
				_knock = Vector3.ZERO
				velocity.x = 0.0
				velocity.z = 0.0
			stun_left = maxf(stun_left - delta, 0.0)
			if stun_left <= 0.0 and on_floor:
				state = State.WAIT
				wait_left = wait_time
				_was_airborne = false
	move_and_slide()

func _has_target() -> bool:
	return player != null and is_instance_valid(player) and not player.is_defeated

# Player inside detection range AND in clear line of sight (a wall blocks detection).
func _sees_player() -> bool:
	if not _has_target():
		return false
	var d := player.global_position - global_position
	if Vector2(d.x, d.z).length() > DETECT_RANGE or absf(d.y) > DETECT_HEIGHT:
		return false
	return _clear_line(global_position + Vector3(0.0, 0.65, 0.0), player.global_position + Vector3(0.0, 1.0, 0.0))

func _clear_line(from: Vector3, to: Vector3) -> bool:
	var world := get_world_3d()
	if world == null:
		return true
	var space := world.direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	# Build the exclude list first and assign it once: changing q.exclude in place
	# through the property does not write back.
	var excl: Array[RID] = [get_rid()]
	if player != null and is_instance_valid(player):
		excl.append(player.get_rid())
	q.exclude = excl
	return space.intersect_ray(q).is_empty()

# Start one jump toward the player. Returns false when there is no clear jump path.
func _try_jump() -> bool:
	last_land_blocked = false
	if not _has_target():
		return false
	var target := player.global_position
	var d := target - global_position
	d.y = 0.0
	var dist := d.length()
	var dir := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	if dist > 0.01:
		dir = d / dist
	# Stuck guard: two jumps that barely moved -> hold the turn until the player moves.
	if _stuck_jumps >= 2 and target.distance_to(_stuck_player_pos) < 1.5:
		stuck_skips += 1
		return false
	# Fixed jump length when far, shorter when the player is closer, a short hop directly
	# onto the player when very close.
	var jump_len := minf(dist, JUMP_DISTANCE)
	var landing := global_position + dir * jump_len
	if not _clear_line(global_position + Vector3(0.0, 0.65, 0.0), landing + Vector3(0.0, 0.65, 0.0)):
		last_land_blocked = true
		return false
	var apex := APEX_NORMAL
	if dist < CLOSE_RANGE:
		apex = lerpf(APEX_CLOSE * 0.62, APEX_CLOSE, clampf(dist / CLOSE_RANGE, 0.0, 1.0))
	elif dist < JUMP_DISTANCE:
		apex = lerpf(APEX_CLOSE, APEX_NORMAL, (dist - CLOSE_RANGE) / (JUMP_DISTANCE - CLOSE_RANGE))
	var air_time := 2.0 * sqrt(2.0 * apex / GRAVITY)
	var vy := sqrt(2.0 * GRAVITY * apex)
	var vh := jump_len / maxf(air_time, 0.05)
	velocity = dir * vh + Vector3(0.0, vy, 0.0)
	rotation.y = atan2(dir.x, dir.z)
	_jump_from = global_position
	_jump_len = jump_len
	_air_t = 0.0
	_was_airborne = false
	_knock = Vector3.ZERO
	last_jump_distance = jump_len
	jumps_started += 1
	state = State.JUMP
	return true

func _land() -> void:
	state = State.WAIT
	wait_left = wait_time
	_was_airborne = false
	velocity.x = 0.0
	velocity.z = 0.0
	_squash_t = 0.22
	jumps_landed += 1
	# Stuck guard: a real jump that barely moved (blocked by geometry).
	var moved := Vector2(global_position.x - _jump_from.x, global_position.z - _jump_from.z).length()
	if _jump_len > 0.8 and moved < minf(0.6, _jump_len * 0.4):
		_stuck_jumps += 1
		_stuck_player_pos = player.global_position if _has_target() else global_position
	else:
		_stuck_jumps = 0
	# Contact attack: the slime lands on the player's hitbox and hurts the player once.
	if _has_target():
		var dv := player.global_position - global_position
		if Vector2(dv.x, dv.z).length() <= CONTACT_RADIUS and absf(dv.y) <= CONTACT_HEIGHT:
			player.receive_hit({"id": "slime_contact", "damage": CONTACT_DAMAGE, "stun": 0.0, "knockback": 0.0}, self, player.global_position)

# ---------- combatant entry point ----------

func receive_hit(attack: Dictionary, attacker: Node = null, _hit_pos := Vector3.ZERO) -> float:
	if state == State.DEAD or health == null or health.is_dead:
		return 0.0
	var dealt := health.apply_damage(float(attack.get("damage", 0.0)), attacker, attack)
	if dealt <= 0.0 or state == State.DEAD:
		return dealt
	hurt.emit(dealt, attack)
	var stun := float(attack.get("stun", 0.0))
	if stun > 0.0:
		apply_stun(stun)
	var kb := float(attack.get("knockback", 0.0))
	if kb > 0.0 and attacker != null and is_instance_valid(attacker) and attacker is Node3D:
		# Small controlled push: speed decays over STUN_KNOCKBACK_TIME, so the enemy
		# moves only about half the knockback value and is never launched away.
		var d: Vector3 = global_position - (attacker as Node3D).global_position
		d.y = 0.0
		if d.length() > 0.001:
			_knock_speed = kb * 0.5 / STUN_KNOCKBACK_TIME
			_knock = d.normalized() * _knock_speed
	return dealt

# Stun: the slime loses its normal behaviour (no jump, no detection cycle) for `seconds`.
func apply_stun(seconds: float) -> void:
	if state == State.DEAD or seconds <= 0.0:
		return
	stun_left = maxf(stun_left, seconds)
	velocity.x = 0.0
	velocity.z = 0.0
	if state == State.JUMP:
		velocity.y = minf(velocity.y, 0.0)
	_knock = Vector3.ZERO
	state = State.STUN
	_stuck_jumps = 0

func _on_health_died(_hit: Dictionary) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_death_t = DEATH_TIME
	velocity = Vector3.ZERO
	_knock = Vector3.ZERO
	if health_bar != null:
		health_bar.hide_bar()
	set_process(false)
	if visual != null:
		visual.visible = false
	if hurtbox != null:
		hurtbox.set_deferred("monitorable", false)
		hurtbox.set_deferred("collision_layer", 0)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	defeated.emit(self)

# ---------- placeholder squash / stretch ----------

func _process(delta: float) -> void:
	if not active or visual == null or state == State.DEAD:
		return
	_squash_t = maxf(_squash_t - delta, 0.0)
	var target := Vector3(1.0, 1.0 + sin(_wobble_t * 3.0 + float(slime_index) * 1.7) * 0.035, 1.0)
	if state == State.JUMP:
		target = Vector3(0.90, 1.14, 0.90)
	elif _squash_t > 0.0:
		target = Vector3(1.18, 0.72, 1.18)
	elif state == State.STUN:
		target = Vector3(1.06, 0.92 + sin(_wobble_t * 26.0) * 0.04, 1.06)
	visual.scale = visual.scale.lerp(target, clampf(delta * 16.0, 0.0, 1.0))
