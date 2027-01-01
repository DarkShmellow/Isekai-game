class_name VillageDoor
extends AnimatableBody3D
# Reusable hinged door for houses and later buildings.
# The node origin is the HINGE (bottom corner of the door opening). The leaf extends
# along local +X and rotates about local Y. At the closed angle the door plane runs
# along the closed leaf; local -Z (turned with closed_angle_deg) points INSIDE the
# building. closed_angle_deg = 0 for a door on the +Z front wall, 180 for a back wall.
#
# Opening direction (Door Fix Update 001):
#   - interact(who) with a player / NPC node: the door swings AWAY from whoever is
#     interacting. Standing outside -> the leaf swings inward. Standing inside -> the
#     leaf swings outward. The side is measured in the door's parent space, so it works
#     for any house rotation and any spawned building.
#   - open_door() / close_door() / interact(null) (for example an NPC path script):
#     the old fixed direction from the sign of open_angle_deg is used.
# The leaf always rotates around the node origin (the hinge), never its centre, and the
# angle is tweened smoothly (sine ease in/out). Because the leaf turns away from the
# caller it never turns through the player. Collision follows the leaf in physics.
#
# Any node may call interact(who) (the player now, an NPC later). Signals and
# open()/close()/toggle() are there for future NPC door use.

signal state_changed(is_open: bool)

@export var leaf_width := 1.36
@export var leaf_height := 2.18
@export var leaf_thickness := 0.08
@export var closed_angle_deg := 0.0	# leaf rotation when closed (180 for a door on the -Z wall)
@export var open_angle_deg := 100.0	# swing amount in degrees; the sign is the default direction
@export var open_time := 0.5
@export var wood_color := Color(0.46, 0.32, 0.20)
@export var wood_dark := Color(0.33, 0.22, 0.14)
@export var iron_color := Color(0.20, 0.21, 0.23)

var is_open := false
var base_yaw := 0.0	# extra yaw (radians) for a free-standing door rotated by the editor
var _tween: Tween
var _angle := 0.0		# continuous leaf angle in radians (not wrapped), so the tween never takes a long way round
var _open_sign := 1.0	# +1 / -1: which way the current open swing turns

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("doors")
	_build_leaf()
	_angle = deg_to_rad(closed_angle_deg)
	_open_sign = _default_sign()
	rotation.y = wrapf(base_yaw + _angle, -PI, PI)

# Rotate a free-standing door (editor rotation). The hinge stays in place.
func set_base_yaw(yaw: float) -> void:
	base_yaw = yaw
	rotation.y = wrapf(base_yaw + _angle, -PI, PI)

# Total yaw (parent space) of the closed door leaf.
func closed_yaw() -> float:
	return base_yaw + deg_to_rad(closed_angle_deg)

# World point at the middle of the door leaf (for interaction range checks).
func center_global() -> Vector3:
	return to_global(Vector3(leaf_width * 0.5, 1.0, 0.0))

# World point in the middle of the doorway opening. It never moves when the leaf turns,
# so NPCs can measure "am I clear of the doorway yet" with it.
func doorway_global() -> Vector3:
	var parent := get_parent() as Node3D
	if parent == null:
		return global_position + Vector3(0.0, 1.0, 0.0)
	return parent.to_global(position + Vector3(leaf_width * 0.5, 1.0, 0.0))

func can_interact(_who: Node = null) -> bool:
	return true

# Short text for the on-screen hint when the player is in reach.
func interact_hint() -> String:
	return "close door" if is_open else "open door"

# Open or close on request. Returns the new open state.
# who = the player / NPC node: the door swings away from that node's position.
func interact(who: Node = null) -> bool:
	toggle(who)
	return is_open

func open_door(who: Node = null) -> void:
	_set_open(true, who)

func close_door() -> void:
	_set_open(false, null)

func toggle(who: Node = null) -> void:
	_set_open(not is_open, who)

# Default swing sign when no caller position is given (the sign of open_angle_deg,
# +1 if the value is zero).
func _default_sign() -> float:
	if open_angle_deg < 0.0:
		return -1.0
	return 1.0

# Which side of the closed door plane a point (in the door parent's local space, with
# the hinge at the door origin) is on. Positive = inside, negative = outside.
func _inside_side(parent_local_offset: Vector3) -> float:
	var a0 := closed_yaw()
	# local -Z of the door at its closed angle, in parent axes
	var n_in := Vector3(-sin(a0), 0.0, -cos(a0))
	return parent_local_offset.dot(n_in)

# Side of the leaf tip on the closed plane at leaf angle a (relative to closed angle).
func _tip_side(a: float) -> float:
	var a0 := closed_yaw()
	var n_in := Vector3(-sin(a0), 0.0, -cos(a0))
	var tip := Vector3(cos(a0 + a), 0.0, -sin(a0 + a)) * leaf_width
	return tip.dot(n_in)

# Swing sign (+1 / -1) that turns the leaf to the side opposite to `who`.
# Falls back to the default direction when there is no usable caller position or the
# caller is exactly in the door plane.
func swing_sign_for(who: Node) -> float:
	if who == null or not is_instance_valid(who) or not (who is Node3D):
		return _default_sign()
	var parent := get_parent() as Node3D
	var who3 := who as Node3D
	if parent == null or not parent.is_inside_tree() or not who3.is_inside_tree():
		return _default_sign()
	var offset := parent.global_transform.affine_inverse() * who3.global_position - position
	var pos_side := _inside_side(Vector3(offset.x, 0.0, offset.z))
	if absf(pos_side) < 0.001:
		return _default_sign()
	var mag := absf(deg_to_rad(open_angle_deg))
	var plus_side := _tip_side(mag)
	var minus_side := _tip_side(-mag)
	# Want the leaf tip on the opposite side of the closed plane from the caller.
	var plus_good := plus_side * pos_side < 0.0
	var minus_good := minus_side * pos_side < 0.0
	if plus_good and not minus_good:
		return 1.0
	if minus_good and not plus_good:
		return -1.0
	if plus_good:
		return 1.0
	return -1.0

func _set_open(want_open: bool, who: Node = null) -> void:
	if want_open == is_open:
		return
	is_open = want_open
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var target := deg_to_rad(closed_angle_deg)
	if is_open:
		_open_sign = swing_sign_for(who)
		target += _open_sign * absf(deg_to_rad(open_angle_deg))
	# Turn a plain float angle and copy it to rotation.y. Tweening rotation.y directly
	# breaks when the target passes 180 degrees (for example a door on the -Z wall that
	# opens to 280 degrees): the Euler value wraps to the negative side and the leaf
	# spins the long way round (a full 360 degrees). The float keeps going the short way.
	_tween = create_tween()
	_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_set_angle, _angle, target, open_time)
	state_changed.emit(is_open)

func _set_angle(a: float) -> void:
	_angle = a
	rotation.y = wrapf(base_yaw + a, -PI, PI)

func _build_leaf() -> void:
	var w := leaf_width
	var h := leaf_height
	var t := leaf_thickness
	# solid core plank panel (with the collider of the same size)
	VillageUtil.box(self, Vector3(w, h, t), Vector3(w * 0.5, h * 0.5, 0.0), wood_color, true)
	# horizontal battens (visual, both sides)
	for by in [0.42, h - 0.42]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(w - 0.1, 0.13, 0.04), Vector3(w * 0.5, by, sz * (t * 0.5 + 0.035)), wood_dark)
	# iron strap hinges at the hinge edge (visual)
	for hy in [0.5, h - 0.5]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(0.42, 0.07, 0.03), Vector3(0.21, hy, sz * (t * 0.5 + 0.065)), iron_color)
	# ring handle on the latch side, both faces (visual)
	for sz in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.07, 0.16, 0.04), Vector3(w - 0.17, 1.04, sz * (t * 0.5 + 0.03)), iron_color)
		VillageUtil.cyl(self, 0.075, 0.035, Vector3(w - 0.17, 0.98, sz * (t * 0.5 + 0.055)), iron_color, false, Vector3(90.0, 0.0, 0.0), 0.075, 0.0, 10)
