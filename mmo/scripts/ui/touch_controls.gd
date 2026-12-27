class_name TouchControls
extends Control
# On-screen controls for phones, drawn in code (no textures):
#   left stick  = move     drag elsewhere = turn the camera
#   JUMP button = jump     RUN button = toggle walk / run     USE button = door / use
# Every finger (touch index) is tracked on its own, so several fingers work together.

signal look(delta: Vector2)
signal jump
signal interact

const MOUSE_ID := 100000	# mouse acts as one extra finger, for testing touch mode on a PC

var move := Vector2.ZERO	# stick output, length 0..1
var run_toggled := false
var interact_active := false	# true when a door or other usable thing is in reach
var blocked := false			# true while the settings menu is open

var _stick_touch := -1
var _look_touch := -1
var _jump_touch := -1
var _run_touch := -1
var _interact_touch := -1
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

func interact_center() -> Vector2:
	var r := button_radius()
	return jump_center() + Vector2(0.0, -r * 2.8)

# The settings menu is open: let go of every finger and ignore input until it closes.
func set_blocked(want: bool) -> void:
	if blocked == want:
		return
	blocked = want
	if blocked:
		_stick_touch = -1
		_look_touch = -1
		_jump_touch = -1
		_run_touch = -1
		_interact_touch = -1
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
	if _stick_touch == index or _look_touch == index or _jump_touch == index or _run_touch == index or _interact_touch == index:
		return
	if _stick_touch < 0 and pos.distance_to(stick_home()) <= stick_radius() * 1.5:
		# the stick stays with the first finger that grabbed it
		_stick_touch = index
		_update_stick(pos)
	elif pos.distance_to(jump_center()) <= button_radius() * 1.25:
		_jump_touch = index
		jump.emit()
		queue_redraw()
	elif pos.distance_to(run_center()) <= button_radius() * 1.25:
		_run_touch = index
		run_toggled = not run_toggled
		queue_redraw()
	elif pos.distance_to(interact_center()) <= button_radius() * 1.25:
		_interact_touch = index
		interact.emit()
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
	elif index == _run_touch:
		_run_touch = -1
		queue_redraw()
	elif index == _interact_touch:
		_interact_touch = -1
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

func _draw_label(font: Font, text: String, center: Vector2, font_size: int, alpha: float = 1.0) -> void:
	if font == null:
		return
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pos := Vector2(center.x - text_size.x * 0.5, center.y + font_size * 0.36)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.92 * alpha))
