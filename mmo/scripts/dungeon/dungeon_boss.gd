class_name DungeonBoss
extends CharacterBody3D
# Final boss of the dungeon run (Dungeon Run Update 001): the Slime King.
# Its own class, own constants and own state machine, separate from BlueSlime:
#   - Much more health (MAX_HEALTH 300, an ordinary slime has 60).
#   - Larger crimson body with a crown of spikes and glowing eyes (temporary look).
#   - Basic attack: walks toward the player; inside ATTACK_RANGE it stops, winds up
#     (telegraph), then slams the ground and hurts the player inside SLAM_RADIUS.
#   - Uses the shared combat foundation: CombatHealth, hurtbox Area3D on physics
#     layer 2, receive_hit(attack, attacker, hit_pos) for player M1 hits (stun and a
#     small push work, scaled down because it is heavy), EnemyHealthBar above it.
#   - Dormant until the boss encounter starts (set_active(true)); dormant = no
#     processing and no collision, so it costs nothing before the player arrives.
# Boss mechanics for later updates (phases, more attacks, multiple boss types) can be
# added here or in a subclass without touching ordinary enemies.

signal defeated(boss: DungeonBoss)
signal hurt(amount: float, attack: Dictionary)
signal slam_landed(hit_player: bool)

enum State { DORMANT, IDLE, WINDUP, SLAM, RECOVER, STUN, DEAD }

const MAX_HEALTH := 300.0
const BODY_RADIUS := 1.5
const HURTBOX_RADIUS := 1.35
const BODY_LAYER := 4
const BODY_MASK := 1
const HURTBOX_LAYER := 2
const GRAVITY := 18.0
const MOVE_SPEED := 1.7
const ATTACK_RANGE := 4.2			# stops and winds up inside this distance
const SLAM_RADIUS := 3.4			# players inside this are hit by the slam
const SLAM_HEIGHT := 3.0
const SLAM_DAMAGE := 18.0
const WINDUP_TIME := 0.7			# clear telegraph before the slam
const RECOVER_TIME := 1.3
const STUN_KNOCKBACK_TIME := 0.12
const DEATH_TIME := 0.5
const BAR_HEIGHT := 3.4
const BODY_COLOR := Color(0.62, 0.10, 0.20, 0.86)
const CROWN_COLOR := Color(0.96, 0.78, 0.24)
const EYE_COLOR := Color(1.0, 0.86, 0.35)

var player: Player
var health: CombatHealth
var health_bar: EnemyHealthBar
var visual: Node3D
var shape_node: CollisionShape3D
var hurtbox: Area3D
var state: State = State.DORMANT
var active := false
var attack_started := 0
var attacks_landed := 0
var last_slam_hit := false
var _windup_left := 0.0
var _recover_left := 0.0
var _stun_left := 0.0
var _death_t := 0.0
var _knock := Vector3.ZERO
var _knock_speed := 0.0
var _pulse_t := 0.0

func _ready() -> void:
	collision_layer = BODY_LAYER
	collision_mask = BODY_MASK
	add_to_group("enemies")
	add_to_group("boss")
	health = CombatHealth.new()
	health.name = "Health"
	health.max_health = MAX_HEALTH
	add_child(health)
	health.configure(MAX_HEALTH)
	health.died.connect(_on_health_died)
	_build_body()
	_build_visual()
	_build_hurtbox()
	health_bar = EnemyHealthBar.new()
	health_bar.name = "HealthBar"
	health_bar.position = Vector3(0.0, BAR_HEIGHT, 0.0)
	health_bar.scale = Vector3(2.2, 2.2, 2.2)
	add_child(health_bar)
	health_bar.bind(health)
	# Dormant at spawn: no processing, no collision, hidden bar.
	set_active(false)

func _build_body() -> void:
	shape_node = CollisionShape3D.new()
	shape_node.name = "BodyShape"
	var sh := SphereShape3D.new()
	sh.radius = BODY_RADIUS * 0.72
	shape_node.shape = sh
	shape_node.position = Vector3(0.0, BODY_RADIUS * 0.72, 0.0)
	add_child(shape_node)

func _build_visual() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var body_mesh := SphereMesh.new()
	body_mesh.radius = BODY_RADIUS
	body_mesh.height = 2.5
	body_mesh.radial_segments = 28
	body_mesh.rings = 14
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = body_mesh
	body.position = Vector3(0.0, 1.28, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = BODY_COLOR
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.18
	m.metallic_specular = 0.5
	m.rim_enabled = true
	m.rim = 0.4
	m.rim_tint = 0.7
	m.emission_enabled = true
	m.emission = Color(0.45, 0.05, 0.10)
	m.emission_energy_multiplier = 0.45
	body.material_override = m
	visual.add_child(body)
	# Crown of spikes on the top: the clear sign that this is the boss.
	var spike_mesh := CylinderMesh.new()
	spike_mesh.top_radius = 0.0
	spike_mesh.bottom_radius = 0.24
	spike_mesh.height = 0.85
	spike_mesh.radial_segments = 8
	spike_mesh.rings = 1
	var crown_mat := StandardMaterial3D.new()
	crown_mat.albedo_color = CROWN_COLOR
	crown_mat.metallic = 0.6
	crown_mat.roughness = 0.3
	crown_mat.emission_enabled = true
	crown_mat.emission = CROWN_COLOR
	crown_mat.emission_energy_multiplier = 0.7
	for i in 6:
		var a := TAU * float(i) / 6.0
		var spike := MeshInstance3D.new()
		spike.mesh = spike_mesh
		spike.material_override = crown_mat
		spike.position = Vector3(cos(a) * 0.72, 2.78, sin(a) * 0.72)
		visual.add_child(spike)
	var top_spike := MeshInstance3D.new()
	top_spike.mesh = spike_mesh
	top_spike.material_override = crown_mat
	top_spike.position = Vector3(0.0, 3.0, 0.0)
	top_spike.scale = Vector3(1.2, 1.25, 1.2)
	visual.add_child(top_spike)
	# Two big glowing eyes on the front (+Z).
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.19
	eye_mesh.height = 0.34
	eye_mesh.radial_segments = 12
	eye_mesh.rings = 6
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = EYE_COLOR
	eye_mat.emission_enabled = true
	eye_mat.emission = EYE_COLOR
	eye_mat.emission_energy_multiplier = 1.6
	for sx in [-0.48, 0.48]:
		var eye := MeshInstance3D.new()
		eye.mesh = eye_mesh
		eye.position = Vector3(float(sx), 1.75, 1.32)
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
	cs.position = Vector3(0.0, 1.3, 0.0)
	hurtbox.add_child(cs)
	add_child(hurtbox)
	hurtbox.set_deferred("monitorable", false)

func rest_position() -> Vector3:
	return global_position + Vector3(0.0, 1.2, 0.0)

# Start the boss encounter: the boss wakes up and starts its attack loop.
func set_active(on: bool) -> void:
	active = on
	set_physics_process(on)
	set_process(on)
	if on:
		if state == State.DORMANT:
			state = State.IDLE
		if hurtbox != null:
			hurtbox.set_deferred("monitorable", true)
		if shape_node != null:
			shape_node.set_deferred("disabled", false)
		visible = true
		if visual != null:
			visual.visible = true
		if health_bar != null:
			health_bar.visible = health != null and not health.is_dead
	else:
		if hurtbox != null:
			hurtbox.set_deferred("monitorable", false)
		if shape_node != null:
			shape_node.set_deferred("disabled", true)
		if health_bar != null:
			health_bar.visible = false

func is_defeated() -> bool:
	return state == State.DEAD or (health != null and health.is_dead)

func _has_target() -> bool:
	return player != null and is_instance_valid(player) and not player.is_defeated

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		_death_t -= delta
		return
	if not active:
		return
	_pulse_t += delta
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0
	match state:
		State.IDLE:
			velocity.x = 0.0
			velocity.z = 0.0
			if _has_target():
				_step_toward_player(delta)
		State.WINDUP:
			velocity.x = 0.0
			velocity.z = 0.0
			_windup_left -= delta
			if _windup_left <= 0.0:
				_slam()
		State.SLAM:
			state = State.RECOVER
			_recover_left = RECOVER_TIME
		State.RECOVER:
			_recover_left -= delta
			if _has_target():
				_step_toward_player(delta)
			else:
				velocity.x = 0.0
				velocity.z = 0.0
			if _recover_left <= 0.0:
				state = State.IDLE
		State.STUN:
			if _knock.length() > 0.05:
				velocity.x = _knock.x
				velocity.z = _knock.z
				_knock = _knock.move_toward(Vector3.ZERO, _knock_speed / STUN_KNOCKBACK_TIME * delta)
			else:
				_knock = Vector3.ZERO
				velocity.x = 0.0
				velocity.z = 0.0
			_stun_left = maxf(_stun_left - delta, 0.0)
			if _stun_left <= 0.0 and is_on_floor():
				state = State.IDLE
		_:
			velocity.x = 0.0
			velocity.z = 0.0
	move_and_slide()

func _step_toward_player(delta: float) -> void:
	if not _has_target():
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var d: Vector3 = player.global_position - global_position
	d.y = 0.0
	var dist := d.length()
	if dist <= ATTACK_RANGE:
		velocity.x = 0.0
		velocity.z = 0.0
		if state == State.IDLE:
			_begin_windup()
		return
	var dir := d / dist
	velocity.x = dir.x * MOVE_SPEED
	velocity.z = dir.z * MOVE_SPEED
	rotation.y = atan2(dir.x, dir.z)

func _begin_windup() -> void:
	state = State.WINDUP
	_windup_left = WINDUP_TIME
	attack_started += 1

# The slam lands at the boss position after the windup. A player inside SLAM_RADIUS is
# hurt once through the shared player receive_hit() entry point.
func _slam() -> void:
	state = State.SLAM
	last_slam_hit = false
	if _has_target():
		var dv: Vector3 = player.global_position - global_position
		if Vector2(dv.x, dv.z).length() <= SLAM_RADIUS + 0.4 and absf(dv.y) <= SLAM_HEIGHT:
			var dealt := float(player.receive_hit({"id": "boss_slam", "damage": SLAM_DAMAGE, "stun": 0.0, "knockback": 0.0}, self, player.global_position))
			last_slam_hit = dealt > 0.0
			if last_slam_hit:
				attacks_landed += 1
	slam_landed.emit(last_slam_hit)

# ---------- combatant entry point (same as slime and player) ----------

func receive_hit(attack: Dictionary, attacker: Node = null, _hit_pos := Vector3.ZERO) -> float:
	if state == State.DEAD or health == null or health.is_dead:
		return 0.0
	var dealt := health.apply_damage(float(attack.get("damage", 0.0)), attacker, attack)
	if dealt <= 0.0 or state == State.DEAD:
		return dealt
	hurt.emit(dealt, attack)
	var stun := float(attack.get("stun", 0.0))
	if stun > 0.0 and state != State.WINDUP:
		apply_stun(stun * 0.75)
	var kb := float(attack.get("knockback", 0.0))
	if kb > 0.0 and attacker != null and is_instance_valid(attacker) and attacker is Node3D:
		# Heavy boss: only a small part of the push moves it.
		var d: Vector3 = global_position - (attacker as Node3D).global_position
		d.y = 0.0
		if d.length() > 0.001:
			_knock_speed = kb * 0.25 * 0.5 / STUN_KNOCKBACK_TIME
			_knock = d.normalized() * _knock_speed
	return dealt

func apply_stun(seconds: float) -> void:
	if state == State.DEAD or seconds <= 0.0:
		return
	_stun_left = maxf(_stun_left, seconds)
	velocity.x = 0.0
	velocity.z = 0.0
	_knock = Vector3.ZERO
	state = State.STUN

func _on_health_died(_hit: Dictionary) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	active = false
	_death_t = DEATH_TIME
	velocity = Vector3.ZERO
	_knock = Vector3.ZERO
	set_physics_process(false)
	set_process(false)
	if health_bar != null:
		health_bar.hide_bar()
	if visual != null:
		visual.visible = false
	if hurtbox != null:
		hurtbox.set_deferred("monitorable", false)
		hurtbox.set_deferred("collision_layer", 0)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	defeated.emit(self)

# ---------- placeholder pulse (warning swell before the slam) ----------

func _process(delta: float) -> void:
	if visual == null or state == State.DEAD:
		return
	var target := Vector3(1.0, 1.0 + sin(_pulse_t * 2.4) * 0.025, 1.0)
	if state == State.WINDUP:
		target = Vector3(1.10, 0.86, 1.10)
	elif state == State.RECOVER:
		target = Vector3(0.92, 1.08, 0.92)
	elif state == State.STUN:
		target = Vector3(1.03, 0.94 + sin(_pulse_t * 24.0) * 0.03, 1.03)
	visual.scale = visual.scale.lerp(target, clampf(delta * 12.0, 0.0, 1.0))
