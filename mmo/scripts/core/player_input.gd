class_name PlayerInput
extends Node
# Turns keyboard, mouse and on-screen touch controls into one intent stream for the
# player (move, run, jump) and the camera (look, zoom).
# Nothing here changes the game state directly.

const STICK_DEADZONE := 0.15	# stick tilt under this value is ignored

var touch: TouchControls

var _look := Vector2.ZERO			# look delta in pixels, used once by the camera
var _zoom := 0.0
var _jump_latch := false

func bind_touch(controls: TouchControls) -> void:
	touch = controls
	controls.visible = true
	controls.look.connect(_on_touch_look)
	controls.jump.connect(_on_touch_jump)

func _on_touch_look(d: Vector2) -> void:
	add_look(d)

func _on_touch_jump() -> void:
	_jump_latch = true

# Add a look delta in pixels (mouse movement or finger drag).
func add_look(d: Vector2) -> void:
	_look += d

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			add_look((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom += 1.0
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom -= 1.0
	elif event.is_action_pressed("jump"):
		_jump_latch = true

# Move direction in camera space: x = strafe right, y = forward. Length 0..1.
# The touch stick gives a direction only: even a small tilt near the center walks at
# the full walk speed, so a phone stick gives no extra speed control.
func move_vector() -> Vector2:
	if touch != null and touch.visible and touch.move.length() > STICK_DEADZONE:
		return touch.move.normalized()
	var v := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_back", "move_forward"))
	if v.length() > 1.0:
		v = v.normalized()
	return v

func run_wanted() -> bool:
	if touch != null and touch.visible and touch.run_toggled:
		return true
	return Input.is_action_pressed("run")

func consume_jump() -> bool:
	var j := _jump_latch
	_jump_latch = false
	return j

func consume_look() -> Vector2:
	var l := _look
	_look = Vector2.ZERO
	return l

func consume_zoom() -> float:
	var z := _zoom
	_zoom = 0.0
	return z
