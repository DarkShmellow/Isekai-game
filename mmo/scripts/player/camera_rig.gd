class_name CameraRig
extends Node3D
# Player camera with three modes:
#   THIRD      normal third-person orbit camera (SpringArm3D pulls the camera in near walls).
#   FIRST      first-person camera at the character's eye level; the avatar is hidden, so
#              the camera can never clip through the character's head.
#   SHIFT_LOCK third-person camera behind the character; the character always faces the
#              camera direction and moves relative to it (like mobile Shift Lock).
# Works for mouse and touch look in every mode. Mode changes blend smoothly.
# The rig's yaw is also the movement reference for Player, so movement follows the camera.

enum Mode { THIRD, FIRST, SHIFT_LOCK }

@export_group("Look")
@export var look_sensitivity := 0.003	# radians per pixel of mouse or finger drag
@export var min_pitch := -1.05			# looking down (radians)
@export var max_pitch := 0.35			# looking up (radians)

@export_group("Zoom")
@export var distance := 5.5
@export var min_distance := 2.0
@export var max_distance := 11.0
@export var zoom_step := 0.7

@export_group("First person")
@export var eye_height := 1.62			# camera height above the feet
@export var pivot_height := 1.5			# third-person pivot height (CameraRig node height)
@export var mode_blend_speed := 5.0		# mode change speed (1 = slow, higher = faster)

var input: PlayerInput
var yaw := 0.0
var pitch := -0.32
var mode: Mode = Mode.THIRD

var _spring: SpringArm3D
var _camera: Camera3D
var _avatar: Node3D
var _blend := 0.0		# 0 = third person, 1 = first person (follows mode smoothly)

func _ready() -> void:
	_spring = SpringArm3D.new()
	_spring.name = "SpringArm"
	_spring.spring_length = distance
	_spring.margin = 0.2
	_spring.collision_mask = 1
	var probe := SphereShape3D.new()
	probe.radius = 0.25
	_spring.shape = probe
	add_child(_spring)

	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = 70.0
	_camera.near = 0.1
	_camera.far = 400.0
	_camera.current = true
	_spring.add_child(_camera)

	var body := get_parent() as CollisionObject3D
	if body != null:
		_spring.add_excluded_object(body.get_rid())
	var parent := get_parent()
	if parent != null:
		_avatar = parent.get_node_or_null("Avatar") as Node3D
	position.y = pivot_height
	rotation = Vector3(pitch, yaw, 0.0)

func get_camera() -> Camera3D:
	return _camera

# ---------- modes ----------

func set_mode(new_mode: Mode) -> void:
	mode = new_mode

# First-person on / off (third-person when off).
func toggle_first_person() -> void:
	set_mode(Mode.THIRD if mode == Mode.FIRST else Mode.FIRST)

# Shift Lock on / off (normal third-person when off). From first-person it switches to
# Shift Lock directly, so the two modes never fight over the character's facing.
func toggle_shift_lock() -> void:
	set_mode(Mode.THIRD if mode == Mode.SHIFT_LOCK else Mode.SHIFT_LOCK)

func is_first_person() -> bool:
	return mode == Mode.FIRST

func is_shift_lock() -> bool:
	return mode == Mode.SHIFT_LOCK

# True in FIRST and SHIFT_LOCK: the character faces the camera's horizontal direction.
func locks_facing() -> bool:
	return mode == Mode.FIRST or mode == Mode.SHIFT_LOCK

# True when the camera looks through the character's own eyes (avatar hidden).
func hides_avatar() -> bool:
	return _blend >= 0.5

func _process(delta: float) -> void:
	if input != null:
		var look := input.consume_look()
		if look != Vector2.ZERO:
			yaw = wrapf(yaw - look.x * look_sensitivity, -PI, PI)
			pitch = clampf(pitch - look.y * look_sensitivity, min_pitch, max_pitch)
		var zoom := input.consume_zoom()
		if zoom != 0.0 and mode != Mode.FIRST:
			distance = clampf(distance - zoom * zoom_step, min_distance, max_distance)
	rotation = Vector3(pitch, yaw, 0.0)

	# Smooth mode blend: 0 = third-person arm, 1 = first-person eye camera.
	var target := 1.0 if mode == Mode.FIRST else 0.0
	_blend = move_toward(_blend, target, mode_blend_speed * delta)
	# The arm shortens to the pivot in first person. Its collision probe still runs, so
	# nothing changes for the third-person modes; in first person the camera sits at the
	# eye point (no arm, no spring offset).
	_spring.spring_length = lerpf(distance, 0.0, _blend)
	position.y = lerpf(pivot_height, eye_height, _blend)
	# Hide the avatar before the camera reaches the head, so the head can never block the view.
	if _avatar != null:
		_avatar.visible = _blend < 0.5
