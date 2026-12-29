class_name Villager
extends CharacterBody3D
# One village person. It walks the village paths (VillageNav), opens and closes house
# doors when it goes in or out, stands at its work spot, and talks to the player.
# The look, name tag and talk bubble come from VillagerVisual.
# NPCs are on collision layer 0: the player, rays and the path graph do not see them, so
# a villager can never block the player or break the path graph. Their mask is 1, so they
# still collide with walls, doors and props.

signal talked(villager: Villager, line: String)

const WALK_SPEED := 1.55		# m/s, slower than the player walk speed
const ARRIVE_DIST := 0.28		# metres to a path point that count as reached
const DOOR_NEAR := 1.55			# open a door when this close to the middle of the leaf
const DOOR_LEAVE := 2.0			# close our door again when this far from the doorway
const DOOR_WAIT := 0.62			# seconds to wait for the leaf to turn (open_time 0.5 + margin)
const STUCK_TIME := 1.4			# seconds without real progress before a new route
const TALK_PAUSE := 2.6			# seconds to stand still after a reply
# Obstacle avoidance. The villager body is a capsule of radius 0.3; the steering
# probes use the same body capsule as the path graph (VillageNav.BODY_RADIUS), so
# a gap that is too narrow for the body is never chosen.
const LOOK_AHEAD := 0.8			# first clearance probe straight ahead (metres)
const STEER_NEAR := 0.6			# probe distances when trying another direction
const STEER_FAR := 1.05
const STEER_ANGLES: Array[float] = [28.0, 56.0, 85.0]	# turn angles tried (degrees)
const AGENT_RADIUS := 0.38		# player and villager circles for soft avoidance
const AVOID_PAD := 0.06			# extra gap kept around people
const BLOCK_REROUTE := 0.7		# seconds fully blocked before trying another route
const LAST_STEP := 0.3			# metres of the last-resort small position correction
# Client performance: people far from the player keep walking their route and opening
# doors, but skip the expensive obstacle shape queries and character animation per
# frame. When the player comes near again they steer and animate as before.
const FAR_DIST := 80.0				# metres from the player

var display_name := "Villager"
var role := "villager"
var lines: PackedStringArray = PackedStringArray()
var home_marker := ""			# home spot inside a house, e.g. "house_2_inside"
var work_marker := "plaza"		# work spot marker name
var stay_at_work := 28.0		# seconds at the work spot before going home
var stay_at_home := 14.0		# seconds at home before going to work
var look_scale := 1.0
var nav: VillageNav
var doors: Array[VillageDoor] = []
var player: Node3D
var others: Array[Villager] = []	# all villagers (VillageLife fills this), self is skipped
var visual: VillagerVisual

var destination := ""			# marker of the place we walk to or stay at
var last_line := ""				# the last line we said to the player
var is_walking := false

var _route := PackedVector3Array()
var _route_i := 0
var _wait_t := 0.0
var _talk_t := 0.0
var _door_wait := 0.0
var _opened_door: VillageDoor = null	# door we opened and must close again
var _exit_door: VillageDoor = null		# door of the house we are leaving
var _prev_pos := Vector3.ZERO
var _stuck_t := 0.0
var _stuck_count := 0
var _line_i := 0
var _yaw := 0.0
var _steer_side := 1.0			# +1 turn left, -1 turn right while avoiding
var _steer_hold := 0.0			# keep the picked side for a moment (no left/right jitter)
var _blocked_t := 0.0			# seconds with no free direction at all
var _blocked_reroutes := 0		# route changes since the last waypoint

# Called before the node enters the tree.
func setup(p_name: String, p_role: String, p_lines: Array, p_home: String, p_work: String,
		p_stay_work: float, p_stay_home: float, p_scale: float, p_nav: VillageNav,
		p_doors: Array[VillageDoor], p_player: Node3D) -> void:
	display_name = p_name
	role = p_role
	lines = PackedStringArray(p_lines)
	home_marker = p_home
	work_marker = p_work
	stay_at_work = p_stay_work
	stay_at_home = p_stay_home
	look_scale = p_scale
	nav = p_nav
	doors = p_doors
	player = p_player

func _ready() -> void:
	# Layer 0: nobody sees villagers in physics (the player walks through them, rays and
	# the path graph ignore them). Mask 1: villagers still collide with walls, doors and props.
	collision_layer = 0
	collision_mask = 1
	add_to_group("interactable")
	add_to_group("npcs")
	var cs := CollisionShape3D.new()
	cs.name = "Body"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	visual = VillagerVisual.new()
	visual.name = "Visual"
	add_child(visual)
	visual.setup(display_name, {"female": false, "skin": 1, "eye_color": 1, "outfit": 0,
		"hair": 0, "hair_color": 0, "scale": look_scale})
	_prev_pos = global_position

# ---------- interaction (same API as VillageDoor, so Game finds us the same way) ----------

func center_global() -> Vector3:
	return global_position + Vector3(0.0, 1.05, 0.0)

func can_interact(_who: Node = null) -> bool:
	return true

func interact_hint() -> String:
	return "talk to " + display_name

func interact(who: Node = null) -> bool:
	talk(who)
	return true

func talk(who: Node = null) -> void:
	var line := "Hello there."
	if not lines.is_empty():
		line = lines[_line_i % lines.size()]
		_line_i += 1
	last_line = line
	_talk_t = TALK_PAUSE
	if visual != null:
		visual.say(line, 4.0)
	if who is Node3D:
		player = who as Node3D
	talked.emit(self, line)

func is_talking() -> bool:
	return visual != null and visual.bubble_text != ""

# ---------- daily loop ----------

# Start at a work spot and wait there for `wait_seconds` before the first walk.
func begin_at(marker: String, wait_seconds: float) -> void:
	destination = marker
	_route = PackedVector3Array()
	_route_i = 0
	_wait_t = wait_seconds
	_clear_avoidance()

# Walk to a named marker. An empty route (no path) just rests in place.
func start_trip(marker: String) -> void:
	if nav == null:
		return
	destination = marker
	_wait_t = 0.0
	_talk_t = 0.0
	_door_wait = 0.0
	_exit_door = _house_door_here()
	_route = nav.route(global_position, nav.named_point(marker))
	_route_i = 0
	_clear_avoidance()

func _go_next() -> void:
	if destination == home_marker:
		start_trip(work_marker)
	else:
		start_trip(home_marker)

func _arrive() -> void:
	is_walking = false
	_wait_t = stay_at_home if destination == home_marker else stay_at_work

func _destination_is_house() -> bool:
	return destination.begins_with("house_") and destination.ends_with("_inside")

# The door of the house we are going into, or null.
func _destination_door() -> VillageDoor:
	if not _destination_is_house():
		return null
	var id := destination.trim_suffix("_inside")
	for d in doors:
		if d == null or d.get_parent() == null:
			continue
		if String(d.get_parent().name) == "House_" + id:
			return d
	return null

# The door of the house whose inside we stand in, or null when we are outside.
# Works for the village houses and for the city buildings (both have width and depth).
func _house_door_here() -> VillageDoor:
	for d in doors:
		if d == null or d.get_parent() == null:
			continue
		var house := d.get_parent() as Node3D
		if house == null or not ("width" in house) or not ("depth" in house):
			continue
		var local := house.to_local(global_position)
		if absf(local.x) < float(house.get("width")) * 0.5 - 0.15 and absf(local.z) < float(house.get("depth")) * 0.5 - 0.15:
			return d
	return null

func _door_near() -> VillageDoor:
	for d in doors:
		if d == null:
			continue
		var c := d.doorway_global()
		if Vector2(c.x - global_position.x, c.z - global_position.z).length() < DOOR_NEAR:
			return d
	return null

func _physics_process(delta: float) -> void:
	if nav == null or visual == null:
		return
	# Close the door we opened once we are clear of the doorway again.
	if _opened_door != null:
		var dc := _opened_door.doorway_global()
		if Vector2(dc.x - global_position.x, dc.z - global_position.z).length() > DOOR_LEAVE:
			if _opened_door.is_open:
				_opened_door.close_door()
			_opened_door = null
	# Forget the old exit door once we are outside that house again.
	if _exit_door != null and _house_door_here() != _exit_door:
		_exit_door = null
	# Stand and look at the player while talking.
	if _talk_t > 0.0:
		_talk_t -= delta
		if not _player_is_far():
			_face_target(player, delta)
			_stand(delta)
		return
	# Rest at the current place.
	if _wait_t > 0.0:
		_wait_t -= delta
		if not _player_is_far():
			_face_target(player if _player_near(3.6) else null, delta)
			_stand(delta)
		if _wait_t <= 0.0:
			_go_next()
		return
	# Wait for a door leaf to swing open.
	if _door_wait > 0.0:
		_door_wait -= delta
		_stand(delta)
		return
	# Follow the route.
	if _route_i >= _route.size():
		_arrive()
		return
	_walk_route(delta)

func _walk_route(delta: float) -> void:
	var next := _route[_route_i]
	var to := next - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < ARRIVE_DIST:
		_route_i += 1
		_blocked_reroutes = 0
		if _route_i >= _route.size():
			_arrive()
		return
	var want := to / dist
	# Open the house door before we walk through it, then wait for the leaf.
	var want_door := _destination_door()
	if want_door == null:
		want_door = _exit_door
	if want_door != null and _door_near() == want_door and not want_door.is_open:
		want_door.open_door()
		_opened_door = want_door
		_door_wait = DOOR_WAIT
		_clear_avoidance()
		_face_target(next, delta)
		_stand(delta)
		return
	# Steer around walls, props, the player and other villagers. Far from the player
	# (LOD) walk straight to the next path point without shape queries.
	var far := _player_is_far()
	var dir := want if far else _steer(want, delta)
	if dir == Vector3.ZERO:
		# No free direction right now. Wait, then try another route. Only after
		# several failed routes use the small step as a last resort.
		_blocked_t += delta
		_face_target(next, delta)
		_stand(delta)
		if _blocked_t >= BLOCK_REROUTE:
			_blocked_t = 0.0
			_blocked_reroutes += 1
			if _blocked_reroutes >= 3:
				_blocked_reroutes = 0
				_small_step()		# last resort, at most LAST_STEP metres
			_repath()
		return
	_blocked_t = 0.0
	is_walking = true
	velocity.x = dir.x * WALK_SPEED
	velocity.z = dir.z * WALK_SPEED
	_gravity(delta)
	_turn(dir, delta)
	move_and_slide()
	if not far:
		visual.play(delta, "walk", WALK_SPEED)
	_check_stuck(delta)

# ---------- obstacle avoidance ----------

# Direction to walk this frame. `want` points to the next path point. When the way
# ahead is free the villager goes straight. Otherwise the villager tries directions
# turned left and right from `want` and takes the first one where the whole body fits
# for the next metre. Returns Vector3.ZERO when no direction is free.
func _steer(want: Vector3, delta: float) -> Vector3:
	_steer_hold = maxf(_steer_hold - delta, 0.0)
	if _way_clear(want):
		_steer_hold = 0.0
		return want
	if _steer_hold <= 0.0:
		_steer_side = _pick_side(want)
		_steer_hold = 0.75
	for pass_i in 2:
		var side := _steer_side if pass_i == 0 else -_steer_side
		for ang in STEER_ANGLES:
			var dir := want.rotated(Vector3.UP, deg_to_rad(ang * side))
			dir.y = 0.0
			dir = dir.normalized()
			if _way_clear(dir):
				return dir
	return Vector3.ZERO

# True when the body can move `dist` metres along `dir` without touching walls or props
# and without coming too close to the player or another villager.
func _way_clear(dir: Vector3) -> bool:
	for d in [LOOK_AHEAD, LOOK_AHEAD * 0.5]:
		if not _spot_free(global_position + dir * d):
			return false
	return true

func _spot_free(at: Vector3) -> bool:
	if nav != null and nav.spot_blocked(at):
		return false
	if _agent_blocking(at):
		return false
	for o in others:
		if o == self or not is_instance_valid(o) or not o.visible:
			continue
		if _circle_hits(o.global_position, at, AGENT_RADIUS):
			return false
	return true

# The player is checked by position (not by physics), so the villager can walk around
# the player even when the player stands still in the middle of the path.
func _agent_blocking(at: Vector3) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	return _circle_hits(player.global_position, at, AGENT_RADIUS)

func _circle_hits(other_pos: Vector3, at: Vector3, other_radius: float) -> bool:
	if absf(other_pos.y - at.y) > 1.6:
		return false
	var need := VillageNav.BODY_RADIUS + other_radius + AVOID_PAD
	return Vector2(other_pos.x - at.x, other_pos.z - at.z).length() < need

# Pick the side to try first: turn away from the nearest person in the way. With no
# person near, each villager keeps a stable own side, so two villagers that meet on a
# path turn away from each other.
func _pick_side(want: Vector3) -> float:
	var nearest := 2.2		# only people this close change the side
	var side := 0.0
	if player != null and is_instance_valid(player):
		var s := _side_of(player.global_position, want)
		var d := _flat_dist(player.global_position)
		if d < nearest and s != 0.0:
			nearest = d
			side = s
	for o in others:
		if o == self or not is_instance_valid(o):
			continue
		var s2 := _side_of(o.global_position, want)
		var d2 := _flat_dist(o.global_position)
		if d2 < nearest and s2 != 0.0:
			nearest = d2
			side = s2
	if side != 0.0:
		return side
	return 1.0 if (get_instance_id() & 1) == 0 else -1.0

# +1 turn left, -1 turn right to get away from `other` (relative to `want`).
func _side_of(other_pos: Vector3, want: Vector3) -> float:
	var dx := other_pos.x - global_position.x
	var dz := other_pos.z - global_position.z
	var cross := want.x * dz - want.z * dx	# > 0: other is on the right
	if absf(cross) < 0.02:
		return 0.0
	return 1.0 if cross > 0.0 else -1.0

func _flat_dist(other_pos: Vector3) -> float:
	return Vector2(other_pos.x - global_position.x, other_pos.z - global_position.z).length()

# True when this person is far from the player and runs in cheap far-LOD mode.
func _player_is_far() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	return _flat_dist(player.global_position) > FAR_DIST

func _clear_avoidance() -> void:
	_steer_hold = 0.0
	_blocked_t = 0.0
	_blocked_reroutes = 0

func _stand(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_gravity(delta)
	move_and_slide()
	is_walking = false
	visual.play(delta, "idle", 0.0)

func _gravity(delta: float) -> void:
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 20.0 * delta

func _turn(dir: Vector3, delta: float) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	_yaw = lerp_angle(_yaw, atan2(flat.x, flat.z), clampf(9.0 * delta, 0.0, 1.0))
	visual.rotation.y = _yaw

func _face_target(target: Variant, delta: float) -> void:
	if target == null:
		return
	var p := Vector3.ZERO
	if target is Node3D:
		if not is_instance_valid(target):
			return
		p = (target as Node3D).global_position
	elif target is Vector3:
		p = target
	else:
		return
	_turn(p - global_position, delta)

func _player_near(radius: float) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	return Vector2(player.global_position.x - global_position.x,
		player.global_position.z - global_position.z).length() < radius

func _check_stuck(delta: float) -> void:
	var moved := Vector2(global_position.x - _prev_pos.x, global_position.z - _prev_pos.z).length()
	_prev_pos = global_position
	if moved < WALK_SPEED * delta * 0.25:
		_stuck_t += delta
	else:
		_stuck_t = 0.0
		_stuck_count = 0
		return
	if _stuck_t < STUCK_TIME:
		return
	_stuck_t = 0.0
	_stuck_count += 1
	if _stuck_count >= 3:
		# Last resort: a small step toward the next path point, never a jump.
		_stuck_count = 0
		_small_step()
	_repath()

# Small position correction (last resort only). It moves at most LAST_STEP metres toward
# the next path point and never into a wall or prop. Normal walking never teleports.
func _small_step() -> void:
	if _route_i >= _route.size():
		return
	var to := _route[_route_i] - global_position
	to.y = 0.0
	var d := to.length()
	if d < 0.01:
		return
	var target := global_position + to / d * minf(d, LAST_STEP)
	if nav != null and nav.spot_blocked(target):
		return
	target.y = global_position.y + 0.05
	global_position = target
	_prev_pos = global_position

func _repath() -> void:
	if nav == null:
		return
	_route = nav.route(global_position, nav.named_point(destination))
	_route_i = 0
	_blocked_t = 0.0
	_steer_hold = 0.0
