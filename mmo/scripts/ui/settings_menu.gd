class_name SettingsMenu
extends Control
# Settings button (top-left corner) and the settings panel.
# Panel: Graphics quality (Low / Medium / High), Render scale (50..100 %),
# Render distance (50..600 m) and Distant Tree LOD (ON / OFF), plus Close.
# Drawn in code, like TouchControls. Touch and mouse are both handled by hand, because
# project.godot does not turn touches into mouse clicks. Changes apply at once and are
# saved with GameSettings in user://settings.cfg, so they stay after a restart.
# While the panel is open it takes all input (open_changed tells Game to block the
# touch controls), so the joystick and buttons are never used behind the menu.

signal open_changed(is_open: bool)

const MOUSE_ID := 100000		# mouse acts as one extra finger (same idea as TouchControls)
const BTN_RECT := Rect2(12.0, 10.0, 128.0, 48.0)	# settings button, top-left corner

var world: Dimension
var camera: Camera3D
var window: Window
var save_path := GameSettings.SAVE_PATH
var settings: Dictionary = {}
var is_open := false
var built := false

var _pointer := -1				# active finger / mouse while dragging a slider
var _drag := ""					# "" | "scale" | "distance"
var _last_handled := false
var _hover_button := ""			# mouse hover on a button (desktop highlight)
var _sb_panel: StyleBoxFlat
var _sb_btn: StyleBoxFlat
var _sb_btn_on: StyleBoxFlat
var _sb_track: StyleBoxFlat

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_styles()

func _build_styles() -> void:
	if _sb_panel != null:
		return
	_sb_panel = StyleBoxFlat.new()
	_sb_panel.bg_color = Color(0.13, 0.11, 0.09, 0.94)
	_sb_panel.border_color = Color(0.93, 0.78, 0.45, 0.9)
	_sb_panel.set_border_width_all(3)
	_sb_panel.set_corner_radius_all(16)
	_sb_btn = StyleBoxFlat.new()
	_sb_btn.bg_color = Color(1, 1, 1, 0.14)
	_sb_btn.border_color = Color(1, 1, 1, 0.55)
	_sb_btn.set_border_width_all(2)
	_sb_btn.set_corner_radius_all(12)
	_sb_btn_on = StyleBoxFlat.new()
	_sb_btn_on.bg_color = Color(0.95, 0.78, 0.36, 0.85)
	_sb_btn_on.border_color = Color(1, 0.95, 0.75, 0.95)
	_sb_btn_on.set_border_width_all(2)
	_sb_btn_on.set_corner_radius_all(12)
	_sb_track = StyleBoxFlat.new()
	_sb_track.bg_color = Color(1, 1, 1, 0.20)
	_sb_track.set_corner_radius_all(7)

# A dimension transition happened: point the same menu (and the same saved settings)
# at the new dimension and camera, and apply the settings there.
func bind_dimension(p_dimension: Dimension, p_camera: Camera3D, p_window: Window) -> void:
	world = p_dimension
	camera = p_camera
	window = p_window
	if built and window != null:
		GameSettings.apply(settings, window, world, camera)
		queue_redraw()

# Connect the menu to the game. Loads the saved settings and applies them now.
func setup(p_world: Dimension, p_camera: Camera3D, p_window: Window, p_save_path: String = GameSettings.SAVE_PATH) -> void:
	world = p_world
	camera = p_camera
	window = p_window
	save_path = p_save_path
	_build_styles()
	settings = GameSettings.load_settings(save_path)
	GameSettings.apply(settings, window, world, camera)
	built = true
	queue_redraw()

func close() -> void:
	set_open(false)

func set_open(open: bool) -> void:
	if not built or open == is_open:
		return
	is_open = open
	_pointer = -1
	_drag = ""
	_hover_button = ""
	if not is_open:
		GameSettings.save_settings(settings, save_path)
	if window != null and not _touch_device():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_open else Input.MOUSE_MODE_CAPTURED
	queue_redraw()
	open_changed.emit(is_open)

func _touch_device() -> bool:
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")

# ---------- change settings ----------

func set_quality(index: int) -> void:
	var s := settings.duplicate()
	s["quality"] = index
	settings = GameSettings.sanitize(s)
	_apply_and_save()

func set_render_scale(value: float) -> void:
	var s := settings.duplicate()
	s["render_scale"] = value
	settings = GameSettings.sanitize(s)
	_apply_and_save()

func set_render_distance(value: float) -> void:
	var s := settings.duplicate()
	s["render_distance"] = value
	settings = GameSettings.sanitize(s)
	_apply_and_save()

# Distant Tree LOD: true = far trees use the cheap far LOD (normal), false = trees keep
# their full-detail model at any distance. Affects trees only.
func set_distant_tree_lod(enabled: bool) -> void:
	var s := settings.duplicate()
	s["distant_tree_lod"] = enabled
	settings = GameSettings.sanitize(s)
	_apply_and_save()

func _apply_and_save() -> void:
	GameSettings.apply(settings, window, world, camera)
	GameSettings.save_settings(settings, save_path)
	queue_redraw()

# ---------- layout (canvas pixels, worked out from the control size) ----------

func panel_rect() -> Rect2:
	var w := clampf(size.x - 40.0, 340.0, 600.0)
	var h := clampf(size.y - 40.0, 420.0, 560.0)
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)

func close_x_rect() -> Rect2:
	var p := panel_rect()
	return Rect2(p.end.x - 66.0, p.position.y + 10.0, 56.0, 56.0)

func quality_rect(index: int) -> Rect2:
	var p := panel_rect()
	var pad := 18.0
	var gap := 10.0
	var bw := (p.size.x - pad * 2.0 - gap * 2.0) / 3.0
	return Rect2(p.position.x + pad + index * (bw + gap), p.position.y + 116.0, bw, 54.0)

func scale_track_rect() -> Rect2:
	var p := panel_rect()
	return Rect2(p.position.x + 34.0, p.position.y + 242.0, p.size.x - 68.0, 14.0)

func distance_track_rect() -> Rect2:
	var p := panel_rect()
	return Rect2(p.position.x + 34.0, p.position.y + 326.0, p.size.x - 68.0, 14.0)

# Distant Tree LOD toggle button (right side of its row).
func lod_toggle_rect() -> Rect2:
	var p := panel_rect()
	return Rect2(p.end.x - 18.0 - 132.0, p.position.y + 398.0, 132.0, 52.0)

func close_button_rect() -> Rect2:
	var p := panel_rect()
	return Rect2(p.position.x + 18.0, p.end.y - 70.0, p.size.x - 36.0, 54.0)

# ---------- input: touch and mouse handled the same way ----------

func _input(event: InputEvent) -> void:
	if not built or not visible or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_pointer_down(t.index, t.position)
		else:
			_pointer_up(t.index, t.position)
		if _last_handled:
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _pointer and _drag != "":
			_pointer_move(d.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pointer_down(MOUSE_ID, mb.position)
			else:
				_pointer_up(MOUSE_ID, mb.position)
			if _last_handled:
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pointer == MOUSE_ID and _drag != "":
			_pointer_move(mm.position)
			get_viewport().set_input_as_handled()
		elif not is_open:
			_update_hover("", mm.position)

func _pointer_down(index: int, pos: Vector2) -> void:
	if _pointer >= 0:
		_last_handled = is_open
		return
	if not is_open:
		# Closed: only the settings button takes the touch. Everything else goes to the game.
		if BTN_RECT.has_point(pos):
			_last_handled = true
			set_open(true)
		else:
			_last_handled = false
			_update_hover("", pos)
		return
	# Open: the panel takes every touch, so the joystick and camera never react behind it.
	_last_handled = true
	if close_x_rect().has_point(pos) or close_button_rect().has_point(pos):
		set_open(false)
		return
	for i in 3:
		if quality_rect(i).has_point(pos):
			set_quality(i)
			return
	if _on_slider(scale_track_rect(), pos):
		_pointer = index
		_drag = "scale"
		_set_scale_from_x(pos.x)
		return
	if _on_slider(distance_track_rect(), pos):
		_pointer = index
		_drag = "distance"
		_set_distance_from_x(pos.x)
		return
	if lod_toggle_rect().has_point(pos):
		set_distant_tree_lod(not bool(settings.get("distant_tree_lod", true)))
		return

func _pointer_move(pos: Vector2) -> void:
	if _drag == "scale":
		_set_scale_from_x(pos.x)
	elif _drag == "distance":
		_set_distance_from_x(pos.x)

func _pointer_up(index: int, pos: Vector2) -> void:
	_last_handled = is_open
	if index != _pointer:
		return
	_pointer = -1
	if _drag != "":
		_drag = ""
		GameSettings.save_settings(settings, save_path)	# save once when the drag ends
	if not is_open:
		_update_hover("", pos)

func _on_slider(track: Rect2, pos: Vector2) -> bool:
	# Generous touch band around the thin track (phone fingers are not small).
	return pos.x >= track.position.x - 20.0 and pos.x <= track.end.x + 20.0 \
		and pos.y >= track.position.y - 34.0 and pos.y <= track.end.y + 34.0

func _set_scale_from_x(x: float) -> void:
	var track := scale_track_rect()
	var f := clampf((x - track.position.x) / track.size.x, 0.0, 1.0)
	var v := lerpf(GameSettings.RENDER_SCALE_MIN, GameSettings.RENDER_SCALE_MAX, f)
	settings["render_scale"] = v
	settings = GameSettings.sanitize(settings)
	GameSettings.apply(settings, window, world, camera)	# live preview, save on release
	queue_redraw()

func _set_distance_from_x(x: float) -> void:
	var track := distance_track_rect()
	var f := clampf((x - track.position.x) / track.size.x, 0.0, 1.0)
	var v := lerpf(GameSettings.RENDER_DISTANCE_MIN, GameSettings.RENDER_DISTANCE_MAX, f)
	settings["render_distance"] = v
	settings = GameSettings.sanitize(settings)
	GameSettings.apply(settings, window, world, camera)
	queue_redraw()

func _update_hover(_old: String, pos: Vector2) -> void:
	var h := ""
	if is_open:
		if close_x_rect().has_point(pos):
			h = "close"
		elif close_button_rect().has_point(pos):
			h = "close_btn"
		elif lod_toggle_rect().has_point(pos):
			h = "lod"
		else:
			for i in 3:
				if quality_rect(i).has_point(pos):
					h = "q%d" % i
	elif BTN_RECT.has_point(pos):
		h = "open"
	if h != _hover_button:
		_hover_button = h
		queue_redraw()

# ---------- drawing ----------

func _draw() -> void:
	var font := ThemeDB.fallback_font
	if font == null:
		return
	# Settings button in the top-left corner (always shown).
	var btn_on := _hover_button == "open" or is_open
	draw_style_box(_sb_btn_on if btn_on else _sb_btn, BTN_RECT)
	_draw_center(font, "SETTINGS", BTN_RECT, 17, Color(1, 1, 1, 0.96))
	if not is_open:
		return
	# Dim the game behind the panel.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45), true)
	var p := panel_rect()
	draw_style_box(_sb_panel, p)
	var left := p.position.x + 18.0
	# Title and X close button.
	_draw_left(font, "Settings", Vector2(left, p.position.y + 44.0), 28, Color(1.0, 0.94, 0.78))
	var cx := close_x_rect()
	draw_style_box(_sb_btn_on if _hover_button == "close" else _sb_btn, cx)
	_draw_center(font, "X", cx, 24, Color(1, 1, 1, 0.96))
	# Graphics quality.
	_draw_left(font, "Graphics quality", Vector2(left, p.position.y + 100.0), 21, Color(1, 1, 1, 0.9))
	var qi := int(settings.get("quality", 2))
	for i in 3:
		var r := quality_rect(i)
		var on := i == qi
		draw_style_box(_sb_btn_on if on else _sb_btn, r)
		_draw_center(font, GameSettings.QUALITY_NAMES[i], r, 21,
			Color(0.12, 0.09, 0.05) if on else Color(1, 1, 1, 0.92))
	# Render scale.
	var scale_pct := int(round(float(settings.get("render_scale", 1.0)) * 100.0))
	_draw_left(font, "Render scale", Vector2(left, p.position.y + 218.0), 21, Color(1, 1, 1, 0.9))
	_draw_right(font, "%d%%" % scale_pct, Vector2(p.end.x - 18.0, p.position.y + 218.0), 21, Color(1.0, 0.94, 0.78))
	_draw_slider(scale_track_rect(), float(settings.get("render_scale", 1.0)),
		GameSettings.RENDER_SCALE_MIN, GameSettings.RENDER_SCALE_MAX)
	# Render distance.
	var dist := int(round(float(settings.get("render_distance", 180.0))))
	_draw_left(font, "Render distance", Vector2(left, p.position.y + 302.0), 21, Color(1, 1, 1, 0.9))
	_draw_right(font, "%d m" % dist, Vector2(p.end.x - 18.0, p.position.y + 302.0), 21, Color(1.0, 0.94, 0.78))
	_draw_slider(distance_track_rect(), float(settings.get("render_distance", 180.0)),
		GameSettings.RENDER_DISTANCE_MIN, GameSettings.RENDER_DISTANCE_MAX)
	# Distant Tree LOD: trees only (ON = far trees use the far LOD, OFF = full model at any distance).
	var tree_lod_on := bool(settings.get("distant_tree_lod", true))
	_draw_left(font, "Distant Tree LOD", Vector2(left, p.position.y + 376.0), 21, Color(1, 1, 1, 0.9))
	_draw_left(font, "ON: far trees simplified   OFF: full model", Vector2(left, p.position.y + 404.0), 14, Color(1, 1, 1, 0.62))
	var lod_r := lod_toggle_rect()
	var lod_hover := _hover_button == "lod"
	draw_style_box(_sb_btn_on if tree_lod_on or lod_hover else _sb_btn, lod_r)
	_draw_center(font, "ON" if tree_lod_on else "OFF", lod_r, 23,
		Color(0.12, 0.09, 0.05) if tree_lod_on else Color(1, 1, 1, 0.94))
	# Close button at the bottom.
	var cb := close_button_rect()
	draw_style_box(_sb_btn_on if _hover_button == "close_btn" else _sb_btn, cb)
	_draw_center(font, "Close", cb, 22, Color(1, 1, 1, 0.96))

func _draw_slider(track: Rect2, value: float, vmin: float, vmax: float) -> void:
	draw_style_box(_sb_track, track)
	var f := clampf((value - vmin) / (vmax - vmin), 0.0, 1.0)
	var fill := Rect2(track.position, Vector2(track.size.x * f, track.size.y))
	if f > 0.0:
		draw_rect(fill, Color(0.95, 0.78, 0.36, 0.9), true)
	var knob := Vector2(track.position.x + track.size.x * f, track.position.y + track.size.y * 0.5)
	draw_circle(knob, 19.0, Color(0.96, 0.94, 0.88, 0.97))
	draw_arc(knob, 19.0, 0.0, TAU, 32, Color(0.35, 0.25, 0.15, 0.9), 3.0, true)

func _draw_center(font: Font, text: String, rect: Rect2, font_size: int, color: Color) -> void:
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pos := Vector2(rect.position.x + (rect.size.x - ts.x) * 0.5,
		rect.position.y + rect.size.y * 0.5 + font_size * 0.36)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw_left(font: Font, text: String, baseline_left: Vector2, font_size: int, color: Color) -> void:
	draw_string(font, baseline_left, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw_right(font: Font, text: String, baseline_right: Vector2, font_size: int, color: Color) -> void:
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2(baseline_right.x - ts.x, baseline_right.y), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
