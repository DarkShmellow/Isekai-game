class_name SettingsMenu
extends Control
# Settings button (top-left corner) and the settings panel.
# Panel: Graphics quality (Low / Medium / High), Render scale (50..100 %),
# Render distance (50..600 m), Distant Tree LOD (ON / OFF), plus two separate export
# buttons: Export Building (one reusable building template) and Export Entire World
# (the complete island world). Each opens its own export page with a destination
# choice, a big export button and a clear result message. The export itself is done by
# WorldExporter; it saves a zip on the device only (never uploads to GitHub).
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
# ---- World export page (Export Building / Export Entire World) ----
var page := "settings"				# "settings" | "export"
var export_kind := "world"			# "world" | "building"
var export_dest := "auto"			# destination id from WorldExporter.destination_options()
var export_dir_override := ""		# test / advanced hook: write into this folder instead
var exporting := false
var export_message := ""
var export_result: Dictionary = {}	# last WorldExporter result (for the UI and tests)
var export_status_lines: PackedStringArray = PackedStringArray()
var player: Node3D					# optional: used to find the nearest building (Export Building)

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
	page = "settings"
	if not is_open:
		export_message = ""
		export_status_lines = PackedStringArray()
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
	var h := clampf(size.y - 40.0, 620.0, 720.0)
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

# Export Building button (left) and Export Entire World button (right), side by side
# between the Distant Tree LOD row and Close.
func export_building_rect() -> Rect2:
	var p := panel_rect()
	var gap := 10.0
	var bw := (p.size.x - 36.0 - gap) * 0.5
	return Rect2(p.position.x + 18.0, p.end.y - 132.0, bw, 50.0)

func export_world_rect() -> Rect2:
	var p := panel_rect()
	var gap := 10.0
	var bw := (p.size.x - 36.0 - gap) * 0.5
	return Rect2(p.position.x + 18.0 + bw + gap, p.end.y - 132.0, bw, 50.0)

# ---- export page layout ----
func export_dest_options() -> Array:
	return WorldExporter.destination_options()

func export_dest_rect(index: int) -> Rect2:
	var p := panel_rect()
	return Rect2(p.position.x + 18.0, p.position.y + 104.0 + float(index) * 70.0, p.size.x - 36.0, 62.0)

func export_action_rect() -> Rect2:
	var p := panel_rect()
	var n := export_dest_options().size()
	return Rect2(p.position.x + 18.0, p.position.y + 104.0 + float(n) * 70.0 + 12.0, p.size.x - 36.0, 64.0)

func export_status_rect() -> Rect2:
	var a := export_action_rect()
	var c := close_button_rect()
	return Rect2(a.position.x, a.end.y + 12.0, a.size.x, maxf(40.0, c.position.y - a.end.y - 20.0))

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
	if close_x_rect().has_point(pos):
		set_open(false)
		return
	if page == "export":
		# On the export page the bottom button is Back (returns to the settings page).
		if close_button_rect().has_point(pos):
			page = "settings"
			export_result = {}
			export_message = ""
			export_status_lines = PackedStringArray()
			_hover_button = ""
			queue_redraw()
			return
		_export_pointer_down(pos)
		return
	if close_button_rect().has_point(pos):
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
	if export_building_rect().has_point(pos):
		_open_export("building")
		return
	if export_world_rect().has_point(pos):
		_open_export("world")
		return

func _export_pointer_down(pos: Vector2) -> void:
	if exporting:
		return
	var opts := export_dest_options()
	for i in opts.size():
		if export_dest_rect(i).has_point(pos):
			export_dest = str((opts[i] as Dictionary)["id"])
			export_status_lines = PackedStringArray()
			export_message = ""
			queue_redraw()
			return
	if export_action_rect().has_point(pos):
		_start_export()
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
		elif page == "export":
			var opts := export_dest_options()
			if export_action_rect().has_point(pos):
				h = "export_go"
			else:
				for i in opts.size():
					if export_dest_rect(i).has_point(pos):
						h = "dest%d" % i
		elif lod_toggle_rect().has_point(pos):
			h = "lod"
		elif export_building_rect().has_point(pos):
			h = "exp_building"
		elif export_world_rect().has_point(pos):
			h = "exp_world"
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
	if page == "export":
		_draw_export_page(font, p, left)
		return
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
	# Export section: two separate buttons (Export Building / Export Entire World).
	var div_y := p.end.y - 154.0
	draw_line(Vector2(left, div_y), Vector2(p.end.x - 18.0, div_y), Color(1, 1, 1, 0.2), 1.0)
	_draw_left(font, "WORLD EXPORT", Vector2(left, div_y + 24.0), 17, Color(0.95, 0.82, 0.52))
	var eb := export_building_rect()
	var ew := export_world_rect()
	draw_style_box(_sb_btn_on if _hover_button == "exp_building" else _sb_btn, eb)
	_draw_center(font, "Export Building", eb, 18, Color(0.12, 0.09, 0.05) if _hover_button == "exp_building" else Color(1, 1, 1, 0.94))
	draw_style_box(_sb_btn_on if _hover_button == "exp_world" else _sb_btn, ew)
	_draw_center(font, "Export Entire World", ew, 18, Color(0.12, 0.09, 0.05) if _hover_button == "exp_world" else Color(1, 1, 1, 0.94))
	# Close button at the bottom.
	var cb := close_button_rect()
	draw_style_box(_sb_btn_on if _hover_button == "close_btn" else _sb_btn, cb)
	_draw_center(font, "Close", cb, 22, Color(1, 1, 1, 0.96))

# ---------- export page (Export Building / Export Entire World) ----------

func _open_export(kind: String) -> void:
	export_kind = kind
	page = "export"
	export_dest = "auto"
	export_result = {}
	export_message = ""
	export_status_lines = PackedStringArray()
	_pointer = -1
	_drag = ""
	_hover_button = ""
	queue_redraw()

func _start_export() -> void:
	if exporting:
		return
	exporting = true
	export_result = {}
	export_message = ""
	export_status_lines = PackedStringArray(["Exporting... please wait."])
	queue_redraw()
	# Let the frame draw the "Exporting..." text before the work starts.
	var tree := get_tree()
	if tree != null:
		await tree.process_frame
		await tree.process_frame
	var opts: Dictionary = {}
	if export_dir_override != "":
		opts["custom_dir"] = export_dir_override
	var res: Dictionary = {}
	var w: World = world as World if world is World else null
	if export_kind == "world":
		res = WorldExporter.export_entire_world(w, export_dest, opts)
	else:
		var pos := Vector3.ZERO
		if player != null and is_instance_valid(player):
			pos = player.global_position
		elif camera != null:
			pos = camera.global_position
		var b: Node3D = WorldExporter.nearest_building(w, pos)
		if b == null:
			res = {"ok": false, "kind": "building", "error": "Export FAILED: no building was found near the player."}
		else:
			res = WorldExporter.export_building(w, b, export_dest, opts)
	export_result = res
	exporting = false
	export_status_lines = _result_lines(res)
	export_message = "\n".join(export_status_lines)
	queue_redraw()

static func _mb(n: int) -> String:
	return "%.2f MB" % (float(n) / 1048576.0)

func _result_lines(res: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	if not bool(res.get("ok", false)):
		lines.append("EXPORT FAILED")
		lines.append(str(res.get("error", "Unknown error.")))
		return lines
	var kind := str(res.get("kind", "world"))
	if kind == "world":
		lines.append("EXPORT COMPLETE - Entire world saved")
		var c: Dictionary = res.get("counts", {})
		lines.append("Trees: %d   Rocks: %d   Buildings: %d   Props: %d" % [int(c.get("trees", 0)), int(c.get("rocks", 0)), int(c.get("city_buildings", 0)) + int(c.get("village_buildings", 0)), int(c.get("city_instanced_props", 0)) + int(c.get("village_props", 0))])
		lines.append("Furniture: %d   NPCs: %d   Templates: %d" % [int(c.get("furniture", 0)), int(c.get("npcs", 0)), int(c.get("templates", 0))])
	else:
		lines.append("EXPORT COMPLETE - Building template saved")
		var c2: Dictionary = res.get("counts", {})
		lines.append("Building: %s (%s)" % [str(c2.get("template_id", "")), str(c2.get("kind", ""))])
	lines.append("File: %s  (%s, %d files)" % [str(res.get("zip_name", "")), _mb(int(res.get("zip_size", 0))), int(res.get("file_count", 0))])
	lines.append("Saved to: %s" % str(res.get("display_path", "")))
	lines.append("Kept in app folder: %s" % str(res.get("private_zip", "")))
	for w in res.get("warnings", []):
		lines.append("Note: " + str(w))
	lines.append("Saved on this device only. Nothing was uploaded to GitHub. Upload the zip yourself.")
	lines.append("Your live world was not changed.")
	return lines

func _draw_export_page(font: Font, p: Rect2, left: float) -> void:
	var title := "Export Entire World" if export_kind == "world" else "Export Building"
	_draw_left(font, title, Vector2(left, p.position.y + 46.0), 27, Color(1.0, 0.94, 0.78))
	var cx := close_x_rect()
	draw_style_box(_sb_btn_on if _hover_button == "close" else _sb_btn, cx)
	_draw_center(font, "X", cx, 24, Color(1, 1, 1, 0.96))
	var sub := "Saves the complete island world (terrain, plants, rocks, buildings, furniture, NPCs) as a zip."
	if export_kind == "building":
		sub = "Saves the nearest building to the player as one reusable template scene and data."
	_draw_left(font, sub, Vector2(left, p.position.y + 76.0), 13, Color(1, 1, 1, 0.68))
	var opts := export_dest_options()
	var sel := -1
	for i in opts.size():
		var o: Dictionary = opts[i]
		var on := str(o["id"]) == export_dest
		if on:
			sel = i
		var r := export_dest_rect(i)
		var hov := _hover_button == "dest%d" % i
		draw_style_box(_sb_btn_on if on or hov else _sb_btn, r)
		var c1 := Color(0.12, 0.09, 0.05) if on else Color(1, 1, 1, 0.95)
		var c2 := Color(0.16, 0.12, 0.07, 0.9) if on else Color(1, 1, 1, 0.66)
		_draw_left(font, ("(*) " if on else "") + str(o["name"]), Vector2(r.position.x + 12.0, r.position.y + 24.0), 17, c1)
		var disp := str(o.get("display", o.get("dir", "")))
		if export_dir_override != "":
			disp = export_dir_override
		_draw_left(font, _shorten(font, disp, r.size.x - 24.0, 12), Vector2(r.position.x + 12.0, r.position.y + 42.0), 12, c2)
		_draw_left(font, _shorten(font, str(o.get("note", "")), r.size.x - 24.0, 11), Vector2(r.position.x + 12.0, r.position.y + 56.0), 11, c2)
	# If nothing was chosen yet, show which folder is used automatically.
	if sel < 0:
		_draw_left(font, "Destination: automatic (first writable folder). Tap a folder above to choose it.", Vector2(left, export_dest_rect(opts.size() - 1).end.y + 14.0), 11, Color(1, 1, 1, 0.6))
	var ar := export_action_rect()
	var ah := _hover_button == "export_go"
	draw_style_box(_sb_btn_on if ah and not exporting else _sb_btn, ar)
	var atxt := "Exporting..." if exporting else ("EXPORT ENTIRE WORLD" if export_kind == "world" else "EXPORT BUILDING")
	_draw_center(font, atxt, ar, 21, Color(0.12, 0.09, 0.05) if ah and not exporting else Color(1, 1, 1, 0.95))
	# Result / status text (wrapped).
	var sr := export_status_rect()
	var y := sr.position.y + 16.0
	for raw in export_status_lines:
		for ln in _wrap_text(font, str(raw), sr.size.x, 13):
			if y > sr.end.y:
				break
			var is_head := str(raw).begins_with("EXPORT COMPLETE") or str(raw).begins_with("EXPORT FAILED")
			var colr := Color(0.72, 1.0, 0.72) if str(raw).begins_with("EXPORT COMPLETE") else (Color(1.0, 0.62, 0.55) if str(raw).begins_with("EXPORT FAILED") else Color(1, 1, 1, 0.86))
			_draw_left(font, ln, Vector2(sr.position.x, y), 15 if is_head else 13, colr if is_head else colr)
			y += 19.0 if is_head else 17.0
	var cb := close_button_rect()
	draw_style_box(_sb_btn_on if _hover_button == "close_btn" else _sb_btn, cb)
	_draw_center(font, "Back", cb, 22, Color(1, 1, 1, 0.96))

func _shorten(font: Font, text: String, max_w: float, font_size: int) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_w:
		return text
	var t := text
	while t.length() > 4 and font.get_string_size(t + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_w:
		t = t.substr(0, t.length() - 2)
	return t + "..."

func _wrap_text(font: Font, text: String, max_w: float, font_size: int) -> PackedStringArray:
	var out := PackedStringArray()
	for para in text.split("\n"):
		if para == "":
			out.append("")
			continue
		var line := ""
		for word in para.split(" "):
			var test := word if line == "" else line + " " + word
			if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_w or line == "":
				line = test
			else:
				out.append(line)
				line = str(word)
		if line != "":
			out.append(line)
	return out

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
