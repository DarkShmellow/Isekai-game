class_name CameraRig
extends Node3D
# Third-person orbit camera. A pivot with yaw and pitch, and a SpringArm3D that pulls the
# camera in when a wall, tree or the ground is in the way. Works for mouse and touch look.

@export_group("Look")
@export var look_sensitivity := 0.003	# radians per pixel of mouse or finger drag
@export var min_pitch := -1.05			# looking down (radians)
@export var max_pitch := 0.35			# looking up (radians)

@export_group("Zoom")
@export var distance := 5.5
@export var min_distance := 2.0
@export var max_distance := 11.0
@export var zoom_step := 0.7

var input: PlayerInput
var yaw := 0.0
var pitch := -0.32

var _spring: SpringArm3D
var _camera: Camera3D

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
	rotation = Vector3(pitch, yaw, 0.0)

func get_camera() -> Camera3D:
	return _camera

func _process(_delta: float) -> void:
	if input != null:
		var look := input.consume_look()
		if look != Vector2.ZERO:
			yaw = wrapf(yaw - look.x * look_sensitivity, -PI, PI)
			pitch = clampf(pitch - look.y * look_sensitivity, min_pitch, max_pitch)
		var zoom := input.consume_zoom()
		if zoom != 0.0:
			distance = clampf(distance - zoom * zoom_step, min_distance, max_distance)
			_spring.spring_length = distance
	rotation = Vector3(pitch, yaw, 0.0)
