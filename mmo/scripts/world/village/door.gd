class_name VillageDoor
extends AnimatableBody3D
# Reusable hinged door for houses and later buildings.
# The node origin is the HINGE (bottom corner of the door opening). The leaf extends
# along local +X and rotates about local Y. A positive open angle swings the leaf
# toward local -Z (into a house whose front is +Z).
# Closed = leaf blocks the doorway (collision follows the leaf). Open = leaf is
# turned away and the doorway is free.
# Any node may call interact(who) (the player now, an NPC later). Signals and
# open()/close()/toggle() are there for future NPC door use.

signal state_changed(is_open: bool)

@export var leaf_width := 1.36
@export var leaf_height := 2.18
@export var leaf_thickness := 0.08
@export var closed_angle_deg := 0.0	# leaf rotation when closed (180 for a door on the -Z wall)
@export var open_angle_deg := 100.0
@export var open_time := 0.5
@export var wood_color := Color(0.46, 0.32, 0.20)
@export var wood_dark := Color(0.33, 0.22, 0.14)
@export var iron_color := Color(0.20, 0.21, 0.23)

var is_open := false
var _tween: Tween
var _angle := 0.0		# continuous leaf angle in radians (not wrapped), so the tween never takes a long way round

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("doors")
	_build_leaf()
	_angle = deg_to_rad(closed_angle_deg)
	rotation.y = wrapf(_angle, -PI, PI)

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
func interact(_who: Node = null) -> bool:
	toggle()
	return is_open

func open_door() -> void:
	_set_open(true)

func close_door() -> void:
	_set_open(false)

func toggle() -> void:
	_set_open(not is_open)

func _set_open(want_open: bool) -> void:
	if want_open == is_open:
		return
	is_open = want_open
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var target := deg_to_rad(closed_angle_deg + open_angle_deg) if is_open else deg_to_rad(closed_angle_deg)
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
	rotation.y = wrapf(a, -PI, PI)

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
