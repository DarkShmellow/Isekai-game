class_name Stick
extends Control
# On-screen movement stick (bottom-left). Drag inside the circle to move.

var value := Vector2.ZERO
var _active := false
var _radius := 95.0
var _touch_id := -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

# True when this finger started on the stick. The camera look must ignore it.
func owns_touch(index: int) -> bool:
	return _touch_id == index

func _release() -> void:
	_active = false
	_touch_id = -1
	value = Vector2.ZERO
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not visible or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _touch_id < 0 and get_global_rect().has_point(st.position):
			_touch_id = st.index
			_active = true
			_update(st.position)
			get_viewport().set_input_as_handled()
		elif not st.pressed and st.index == _touch_id:
			_release()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _touch_id:
			_update(sd.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and _touch_id < 0 and get_global_rect().has_point(mb.position):
				_active = true
				_update(mb.position)
				get_viewport().set_input_as_handled()
			elif not mb.pressed and _active and _touch_id < 0:
				_release()
	elif event is InputEventMouseMotion and _active and _touch_id < 0:
		_update((event as InputEventMouseMotion).position)

func _update(p: Vector2) -> void:
	var c := get_global_rect().get_center()
	var v := p - c
	var max_r := minf(size.x, size.y) * 0.36
	_radius = max_r
	if v.length() > max_r:
		v = v.normalized() * max_r
	value = v / max_r
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.42
	draw_circle(c, r, Color(1, 1, 1, 0.14))
	draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.55), 4.0, true)
	var knob := c + value * (r * 0.85)
	draw_circle(knob, r * 0.38, Color(0.85, 0.88, 0.92, 0.9))
	draw_arc(knob, r * 0.38, 0.0, TAU, 32, Color(1, 1, 1, 0.9), 3.0, true)
