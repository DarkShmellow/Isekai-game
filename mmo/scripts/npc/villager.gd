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
func _house_door_here() -> VillageDoor:
	for d in doors:
		if d == null or d.get_parent() == null:
			continue
		var house := d.get_parent() as VillageHouse
		if house == null:
			continue
		var local := house.to_local(global_position)
		if absf(local.x) < house.width * 0.5 - 0.15 and absf(local.z) < house.depth * 0.5 - 0.15:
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
		_face_target(player, delta)
		_stand(delta)
		return
	# Rest at the current place.
	if _wait_t > 0.0:
		_wait_t -= delta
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
		if _route_i >= _route.size():
			_arrive()
		return
	var dir := to / dist
	# Open the house door before we walk through it, then wait for the leaf.
	var want_door := _destination_door()
	if want_door == null:
		want_door = _exit_door
	if want_door != null and _door_near() == want_door and not want_door.is_open:
		want_door.open_door()
		_opened_door = want_door
		_door_wait = DOOR_WAIT
		_face_target(next, delta)
		_stand(delta)
		return
	is_walking = true
	velocity.x = dir.x * WALK_SPEED
	velocity.z = dir.z * WALK_SPEED
	_gravity(delta)
	_turn(dir, delta)
	move_and_slide()
	visual.play(delta, "walk", WALK_SPEED)
	_check_stuck(delta)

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
	if _stuck_t < STUCK_TIME:
		return
	_stuck_t = 0.0
	_stuck_count += 1
	if _stuck_count >= 3:
		# Last resort: step to the next path point so a villager never freezes for good.
		_stuck_count = 0
		global_position = _route[_route_i] + Vector3(0.0, 0.1, 0.0)
		_prev_pos = global_position
	_repath()

func _repath() -> void:
	if nav == null:
		return
	_route = nav.route(global_position, nav.named_point(destination))
	_route_i = 0
