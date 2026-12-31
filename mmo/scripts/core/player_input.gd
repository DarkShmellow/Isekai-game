class_name PlayerInput
extends Node
# Turns keyboard, mouse and on-screen touch controls into one intent stream for the
# player (move, run, jump, camera mode buttons) and the camera (look, zoom).
# Nothing here changes the game state directly.

const STICK_DEADZONE := 0.15	# stick tilt under this value is ignored

const ATTACK_ACTION := "attack"	# M1 basic attack (mouse button 1 on PC, ATTACK button on touch)

var touch: TouchControls
var blocked := false				# true while the settings menu is open: no game input
var editor_blocked := false			# true while Developer Mode / World Editor is open: no game input

var _look := Vector2.ZERO			# look delta in pixels, used once by the camera
var _zoom := 0.0
var _jump_latch := false
var _attack_latch := false			# M1 pressed
var _interact_latch := false
var _view_latch := false		# switch third-person / first-person (V key or 3P/1P button)
var _lock_latch := false		# Shift Lock on / off (C key or LOCK button)

# Make sure the "attack" input action exists: left mouse button (M1) on PC. The touch
# ATTACK button sends the same latch directly. Tests can use InputEventAction "attack".
func _ready() -> void:
	if not InputMap.has_action(ATTACK_ACTION):
		InputMap.add_action(ATTACK_ACTION)
	if not InputMap.action_has_event(ATTACK_ACTION, _mouse_left_event()):
		InputMap.action_add_event(ATTACK_ACTION, _mouse_left_event())

func _mouse_left_event() -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	return ev

func bind_touch(controls: TouchControls) -> void:
	touch = controls
	controls.visible = true
	controls.look.connect(_on_touch_look)
	controls.jump.connect(_on_touch_jump)
	controls.attack.connect(_on_touch_attack)
	controls.interact.connect(_on_touch_interact)
	controls.view_toggled.connect(_on_touch_view)
	controls.lock_toggled.connect(_on_touch_lock)

func _on_touch_look(d: Vector2) -> void:
	add_look(d)

func _on_touch_jump() -> void:
	_jump_latch = true

func _on_touch_attack() -> void:
	_attack_latch = true

func _on_touch_interact() -> void:
	_interact_latch = true

func _on_touch_view() -> void:
	_view_latch = true

func _on_touch_lock() -> void:
	_lock_latch = true

# Forget any pending look, zoom, jump or use (for example when a menu opens).
func reset_pending() -> void:
	_look = Vector2.ZERO
	_zoom = 0.0
	_jump_latch = false
	_attack_latch = false
	_interact_latch = false
	_view_latch = false
	_lock_latch = false

# Add a look delta in pixels (mouse movement or finger drag).
func add_look(d: Vector2) -> void:
	_look += d

func _unhandled_input(event: InputEvent) -> void:
	if blocked:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			add_look((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom += 1.0
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom -= 1.0
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			# M1 attack: only while the mouse is captured by the game (the click that
			# captures a free mouse must not attack).
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				_attack_latch = true
	elif event.is_action_pressed("jump"):
		_jump_latch = true
	elif InputMap.has_action(ATTACK_ACTION) and event.is_action_pressed(ATTACK_ACTION):
		# Action events (for example from tests or another bound key): a mouse button
		# still needs the captured mouse, as above.
		if not (event is InputEventMouseButton) or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_attack_latch = true
	elif InputMap.has_action("interact") and event.is_action_pressed("interact"):
		_interact_latch = true
	elif event is InputEventKey and event.pressed and not event.echo:
		# Direct key check, so the door key also works on an older APK base + patch,
		# where the new "interact" action may not be in the project input map yet.
		var key := event as InputEventKey
		if key.physical_keycode == KEY_E or key.physical_keycode == KEY_F or key.keycode == KEY_E or key.keycode == KEY_F:
			_interact_latch = true
		elif key.physical_keycode == KEY_V or key.keycode == KEY_V:
			_view_latch = true
		elif key.physical_keycode == KEY_C or key.keycode == KEY_C:
			_lock_latch = true

# Move direction in camera space: x = strafe right, y = forward. Length 0..1.
# The touch stick gives a direction only: even a small tilt near the center walks at
# the full walk speed, so a phone stick gives no extra speed control.
func move_vector() -> Vector2:
	if editor_blocked:
		return Vector2.ZERO
	if touch != null and touch.visible and touch.move.length() > STICK_DEADZONE:
		return touch.move.normalized()
	var v := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_back", "move_forward"))
	if v.length() > 1.0:
		v = v.normalized()
	return v

func run_wanted() -> bool:
	if editor_blocked:
		return false
	if touch != null and touch.visible and touch.run_toggled:
		return true
	return Input.is_action_pressed("run")

# Temporary testing helper: true while the mobile FAST button is held (or the X key on PC).
# Nothing else reads this, so it is easy to remove later.
func fast_wanted() -> bool:
	if editor_blocked:
		return false
	if touch != null and touch.visible and touch.fast_held:
		return true
	return Input.is_key_pressed(KEY_X)

func consume_jump() -> bool:
	var j := _jump_latch and not editor_blocked
	_jump_latch = false
	return j

func consume_attack() -> bool:
	var a := _attack_latch and not editor_blocked
	_attack_latch = false
	return a

func consume_interact() -> bool:
	var i := _interact_latch and not editor_blocked
	_interact_latch = false
	return i

func consume_view() -> bool:
	var v := _view_latch
	_view_latch = false
	return v

func consume_lock() -> bool:
	var l := _lock_latch
	_lock_latch = false
	return l

func consume_look() -> Vector2:
	var l := _look
	_look = Vector2.ZERO
	return l

func consume_zoom() -> float:
	var z := _zoom
	_zoom = 0.0
	return z
