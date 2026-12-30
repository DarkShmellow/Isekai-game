class_name TouchControls
extends Control
# On-screen controls for phones, drawn in code (no textures):
#   left stick  = move     drag elsewhere = turn the camera
#   JUMP button = jump     RUN button = toggle walk / run     USE button = door / use
#   top-right 3P/1P button = switch third-person / first-person camera
#   top-right LOCK button  = Shift Lock camera on / off (amber when on)
#   FAST button (above USE) = hold to travel fast across the big island (testing helper)
# Every finger (touch index) is tracked on its own, so several fingers work together.

signal look(delta: Vector2)
signal jump
signal attack
signal interact
signal view_toggled
signal lock_toggled

const MOUSE_ID := 100000	# mouse acts as one extra finger, for testing touch mode on a PC

var move := Vector2.ZERO	# stick output, length 0..1
var run_toggled := false
var interact_active := false	# true when a door or other usable thing is in reach
var blocked := false			# true while the settings menu is open
var view_on := false			# first-person camera is on (shown on the 3P/1P button)
var lock_on := false			# Shift Lock is on (amber button + text)
var fast_held := false			# temporary FAST testing button is held down

var _stick_touch := -1
var _look_touch := -1
var _jump_touch := -1
var _attack_touch := -1
var _run_touch := -1
var _interact_touch := -1
var _view_touch := -1
var _lock_touch := -1
var _fast_touch := -1
var _look_last := Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func stick_radius() -> float:
	return clampf(minf(size.x, size.y) * 0.20, 60.0, 150.0)

func stick_home() -> Vector2:
	var r := stick_radius()
	return Vector2(24.0 + r * 1.25, size.y - 24.0 - r * 1.25)

func button_radius() -> float:
	return clampf(minf(size.x, size.y) * 0.085, 34.0, 70.0)

func jump_center() -> Vector2:
	var r := button_radius()
	return Vector2(size.x - 24.0 - r * 1.25, size.y - 24.0 - r * 1.25)

func run_center() -> Vector2:
	var r := button_radius()
	return jump_center() + Vector2(-r * 2.7, -r * 0.55)

# M1 basic attack button: above RUN, clear of the other action buttons on phone screens.
func attack_center() -> Vector2:
	var r := button_radius()
	return run_center() + Vector2(0.0, -r * 2.7)

func interact_center() -> Vector2:
	var r := button_radius()
	return jump_center() + Vector2(0.0, -r * 2.8)

# Camera buttons in the top-right corner (away from the joystick and the action buttons).
func view_center() -> Vector2:
	var r := button_radius()
	return Vector2(size.x - 24.0 - r, 24.0 + r)

func lock_center() -> Vector2:
	var r := button_radius()
	return view_center() + Vector2(-r * 2.6, 0.0)

# Temporary FAST testing button: above USE, clear of every other control.
func fast_center() -> Vector2:
	var r := button_radius()
	return interact_center() + Vector2(0.0, -r * 2.8)

# Called by Game: shows the current camera mode on the buttons and the mode text.
func set_camera_state(first_person: bool, shift_lock: bool) -> void:
	if view_on == first_person and lock_on == shift_lock:
		return
	view_on = first_person
	lock_on = shift_lock
	queue_redraw()

# The settings menu is open: let go of every finger and ignore input until it closes.
func set_blocked(want: bool) -> void:
	if blocked == want:
		return
	blocked = want
	if blocked:
		_stick_touch = -1
		_look_touch = -1
		_jump_touch = -1
		_attack_touch = -1
		_run_touch = -1
		_interact_touch = -1
		_view_touch = -1
		_lock_touch = -1
		_fast_touch = -1
		fast_held = false
		move = Vector2.ZERO
		queue_redraw()

func _input(event: InputEvent) -> void:
	if blocked or not visible or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_press(t.index, t.position)
		else:
			_release(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_drag(d.index, d.position, d.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press(MOUSE_ID, mb.position)
			else:
				_release(MOUSE_ID)
	elif event is InputEventMouseMotion and _look_touch == MOUSE_ID:
		var mm := event as InputEventMouseMotion
		_drag(MOUSE_ID, mm.position, mm.relative)

func _press(index: int, pos: Vector2) -> void:
	if _stick_touch == index or _look_touch == index or _jump_touch == index or _attack_touch == index or _run_touch == index \
			or _interact_touch == index or _view_touch == index or _lock_touch == index or _fast_touch == index:
		return
	if _stick_touch < 0 and pos.distance_to(stick_home()) <= stick_radius() * 1.5:
		# the stick stays with the first finger that grabbed it
		_stick_touch = index
		_update_stick(pos)
	elif pos.distance_to(jump_center()) <= button_radius() * 1.25:
		_jump_touch = index
		jump.emit()
		queue_redraw()
	elif pos.distance_to(attack_center()) <= button_radius() * 1.25:
		_attack_touch = index
		attack.emit()
		queue_redraw()
	elif pos.distance_to(run_center()) <= button_radius() * 1.25:
		_run_touch = index
		run_toggled = not run_toggled
		queue_redraw()
	elif pos.distance_to(interact_center()) <= button_radius() * 1.25:
		_interact_touch = index
		interact.emit()
		queue_redraw()
	elif pos.distance_to(fast_center()) <= button_radius() * 1.25:
		_fast_touch = index
		fast_held = true
		queue_redraw()
	elif pos.distance_to(view_center()) <= button_radius() * 1.25:
		_view_touch = index
		view_toggled.emit()
		queue_redraw()
	elif pos.distance_to(lock_center()) <= button_radius() * 1.25:
		_lock_touch = index
		lock_toggled.emit()
		queue_redraw()
	else:
		_look_touch = index
		_look_last = pos
	if get_viewport() != null:
		get_viewport().set_input_as_handled()

func _drag(index: int, pos: Vector2, relative: Vector2) -> void:
	if index == _stick_touch:
		_update_stick(pos)
	elif index == _look_touch:
		var d := pos - _look_last
		_look_last = pos
		if d != Vector2.ZERO:
			look.emit(d)
		# If no movement was reported by position, fall back to the event's relative value.
		if d == Vector2.ZERO and relative != Vector2.ZERO:
			look.emit(relative)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()

func _release(index: int) -> void:
	if index == _stick_touch:
		_stick_touch = -1
		move = Vector2.ZERO
		queue_redraw()
	elif index == _look_touch:
		_look_touch = -1
	elif index == _jump_touch:
		_jump_touch = -1
		queue_redraw()
	elif index == _attack_touch:
		_attack_touch = -1
		queue_redraw()
	elif index == _run_touch:
		_run_touch = -1
		queue_redraw()
	elif index == _interact_touch:
		_interact_touch = -1
		queue_redraw()
	elif index == _view_touch:
		_view_touch = -1
		queue_redraw()
	elif index == _lock_touch:
		_lock_touch = -1
		queue_redraw()
	elif index == _fast_touch:
		_fast_touch = -1
		fast_held = false
		queue_redraw()
	if get_viewport() != null:
		get_viewport().set_input_as_handled()

func _update_stick(pos: Vector2) -> void:
	var r := stick_radius()
	var v := (pos - stick_home()) / r
	if v.length() > 1.0:
		v = v.normalized()
	# Screen y grows down. Intent y is forward (up on the screen), so flip y here.
	move = Vector2(v.x, -v.y)
	queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	# stick
	var r := stick_radius()
	var home := stick_home()
	var dim := 0.45 if blocked else 1.0
	draw_circle(home, r, Color(1, 1, 1, 0.12 * dim))
	draw_arc(home, r, 0.0, TAU, 48, Color(1, 1, 1, 0.5 * dim), 3.0, true)
	var knob := home + Vector2(move.x, -move.y) * (r * 0.55)
	draw_circle(knob, r * 0.38, Color(0.90, 0.93, 0.97, 0.85 * dim))
	draw_arc(knob, r * 0.38, 0.0, TAU, 32, Color(1, 1, 1, 0.9 * dim), 2.0, true)
	# jump button
	var br := button_radius()
	var jc := jump_center()
	draw_circle(jc, br, Color(1, 1, 1, (0.18 if _jump_touch < 0 else 0.38) * dim))
	draw_arc(jc, br, 0.0, TAU, 40, Color(1, 1, 1, 0.65 * dim), 3.0, true)
	_draw_label(font, "JUMP", jc, 20, dim)
	# ATTACK button (M1 basic attack), above RUN
	var ac := attack_center()
	var attack_col := Color(0.95, 0.42, 0.32, 0.55) if _attack_touch >= 0 else Color(1, 1, 1, 0.18)
	attack_col.a *= dim
	draw_circle(ac, br, attack_col)
	draw_arc(ac, br, 0.0, TAU, 40, Color(1, 1, 1, 0.65 * dim), 3.0, true)
	_draw_label(font, "ATTACK", ac, 17, dim)
	# run button
	var rc := run_center()
	var run_col := Color(0.35, 0.85, 0.45, 0.55) if run_toggled else Color(1, 1, 1, 0.18)
	run_col.a *= dim
	draw_circle(rc, br, run_col)
	draw_arc(rc, br, 0.0, TAU, 40, Color(1, 1, 1, 0.65 * dim), 3.0, true)
	_draw_label(font, "RUN", rc, 20, dim)
	# USE button (above JUMP). Bright when a door is near, dim otherwise.
	var uc := interact_center()
	var use_a := 0.18
	if _interact_touch >= 0:
		use_a = 0.42
	elif interact_active:
		use_a = 0.34
	var use_col := Color(0.95, 0.80, 0.35, 0.60) if interact_active else Color(1, 1, 1, use_a)
	use_col.a *= dim
	draw_circle(uc, br, use_col)
	draw_arc(uc, br, 0.0, TAU, 40, Color(1, 1, 1, (0.65 if interact_active else 0.4) * dim), 3.0, true)
	_draw_label(font, "USE", uc, 20, dim)
	# temporary FAST testing button (above USE): green while held
	var fc := fast_center()
	var fast_col := Color(0.35, 0.85, 0.45, 0.62) if fast_held else Color(1, 1, 1, (0.32 if _fast_touch >= 0 else 0.18))
	fast_col.a *= dim
	draw_circle(fc, br, fast_col)
	draw_arc(fc, br, 0.0, TAU, 40, Color(1, 1, 1, 0.65 * dim), 3.0, true)
	_draw_label(font, "FAST", fc, 18, dim)
	# camera view button (top-right): blue and "1P" in first person, dim "3P" in third person
	var vc := view_center()
	var view_col := Color(0.30, 0.60, 0.95, 0.62) if view_on else Color(1, 1, 1, (0.30 if _view_touch >= 0 else 0.18))
	view_col.a *= dim
	draw_circle(vc, br, view_col)
	draw_arc(vc, br, 0.0, TAU, 40, Color(1, 1, 1, (0.85 if view_on else 0.65) * dim), 3.0, true)
	_draw_label(font, "1P" if view_on else "3P", vc, 20, dim)
	# Shift Lock button: amber when on
	var lc := lock_center()
	var lock_col := Color(0.95, 0.78, 0.36, 0.70) if lock_on else Color(1, 1, 1, (0.30 if _lock_touch >= 0 else 0.18))
	lock_col.a *= dim
	draw_circle(lc, br, lock_col)
	draw_arc(lc, br, 0.0, TAU, 40, Color(1, 0.92, 0.70, 0.9 * dim) if lock_on else Color(1, 1, 1, 0.65 * dim), 3.0, true)
	_draw_label(font, "LOCK", lc, 18, dim)
	# clear mode text near the top centre
	if font != null and (lock_on or view_on) and not blocked:
		var mode_text := "SHIFT LOCK ON" if lock_on else "FIRST PERSON"
		var mode_col := Color(1.0, 0.82, 0.40, 0.96) if lock_on else Color(0.66, 0.84, 1.0, 0.96)
		draw_string_outline(font, Vector2(size.x * 0.5, 84.0), mode_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 20, 4, Color(0, 0, 0, 0.75))
		draw_string(font, Vector2(size.x * 0.5, 84.0), mode_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 20, mode_col)

func _draw_label(font: Font, text: String, center: Vector2, font_size: int, alpha: float = 1.0) -> void:
	if font == null:
		return
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pos := Vector2(center.x - text_size.x * 0.5, center.y + font_size * 0.36)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.92 * alpha))
