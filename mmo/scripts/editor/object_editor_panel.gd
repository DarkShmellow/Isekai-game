class_name EditorObjectPanel
extends Control
# Dedicated object editing interface for Developer Mode (Editor Upgrade, update 18).
# One reusable panel edits the configuration of ANY buildable object: palette templates
# (opened with the EDIT button next to a palette item) and placed/selected objects.
# Sections: GENERAL, TRANSFORM, COLOR & MATERIAL, SHAPE, COLLISION, BUILDING / DOOR.
# Numeric LineEdit fields give exact values (tapping one opens the phone keyboard),
# controls depend on the object type, a 2D preview shows the result and every change
# is sent immediately (value_changed) so placed objects update in the live world.

signal applied(cfg: Dictionary)
signal cancelled()
signal value_changed(cfg: Dictionary)
signal reset_requested()
signal duplicate_requested()
signal delete_requested()

const ROW_H := 40.0
const HEADER_H := 26.0
const PAD := 12.0
const FOOTER_H := 54.0
const PREVIEW_H := 96.0

var active := false
var mode := "template"		# "template" = palette object template, "object" = placed object
var def_id := ""
var config: Dictionary = {}
var title_text := "EDIT OBJECT"
var status_text := ""
var scroll := 0.0
var max_scroll := 0.0

var _rows: Array = []
var _buttons: Array = []		# [{id, rect, label, on}]
var _hover := ""
var _drag_from := -1.0
var _drag_scroll0 := 0.0
var _pointer := -1
var _edit: LineEdit
var _edit_key := ""
var _edit_sub := -1
var _edit_row_id := ""
var _sb_panel: StyleBoxFlat
var _sb_btn: StyleBoxFlat
var _sb_btn_on: StyleBoxFlat
var _sb_field: StyleBoxFlat
var _sb_header: StyleBoxFlat

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_init_styles()
	_edit = LineEdit.new()
	_edit.name = "EditField"
	_edit.visible = false
	_edit.add_theme_font_size_override("font_size", 18)
	_edit.text_submitted.connect(_on_edit_submitted)
	_edit.focus_exited.connect(_on_edit_focus_lost)
	add_child(_edit)

func _init_styles() -> void:
	if _sb_panel != null:
		return
	_sb_panel = StyleBoxFlat.new()
	_sb_panel.bg_color = Color(0.10, 0.09, 0.085, 0.985)
	_sb_panel.border_color = Color(0.93, 0.78, 0.45, 0.95)
	_sb_panel.set_border_width_all(3)
	_sb_panel.set_corner_radius_all(14)
	_sb_btn = StyleBoxFlat.new()
	_sb_btn.bg_color = Color(1, 1, 1, 0.13)
	_sb_btn.border_color = Color(1, 1, 1, 0.45)
	_sb_btn.set_border_width_all(2)
	_sb_btn.set_corner_radius_all(9)
	_sb_btn_on = StyleBoxFlat.new()
	_sb_btn_on.bg_color = Color(0.95, 0.78, 0.36, 0.9)
	_sb_btn_on.border_color = Color(1, 0.96, 0.8, 0.95)
	_sb_btn_on.set_border_width_all(2)
	_sb_btn_on.set_corner_radius_all(9)
	_sb_field = StyleBoxFlat.new()
	_sb_field.bg_color = Color(0.18, 0.17, 0.16, 0.95)
	_sb_field.border_color = Color(1, 1, 1, 0.28)
	_sb_field.set_border_width_all(1)
	_sb_field.set_corner_radius_all(7)
	_sb_header = StyleBoxFlat.new()
	_sb_header.bg_color = Color(0.93, 0.78, 0.45, 0.16)
	_sb_header.set_corner_radius_all(6)

# ------------------------------------------------------------------ open ----

func open_template(id: String, template_title: String, cfg: Dictionary) -> void:
	_open("template", id, template_title, cfg)

func open_object(id: String, obj_title: String, cfg: Dictionary) -> void:
	_open("object", id, obj_title, cfg)

func _open(m: String, id: String, t: String, cfg: Dictionary) -> void:
	_init_styles()
	mode = m
	def_id = id
	title_text = t
	config = EditorProps.copy_config(cfg)
	status_text = ""
	scroll = 0.0
	active = true
	visible = true
	_hide_edit()
	_build_rows()
	_layout()
	queue_redraw()

func close() -> void:
	active = false
	visible = false
	_hide_edit()
	_buttons.clear()
	_rows.clear()
	queue_redraw()

func panel_rect() -> Rect2:
	var w := clampf(size.x - 32.0, 300.0, 640.0)
	var h := clampf(size.y - 20.0, 300.0, 760.0)
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)

func content_rect() -> Rect2:
	var p := panel_rect()
	var top := p.position.y + 52.0 + PREVIEW_H + 8.0
	var bottom := p.end.y - FOOTER_H - 6.0
	return Rect2(p.position.x + 10.0, top, p.size.x - 20.0, maxf(60.0, bottom - top))

# ----------------------------------------------------------- row building ----

func _cfg_get(key: String):
	if key.find(".") >= 0:
		var parts := key.split(".")
		var cur = config
		for p in parts:
			if cur is Dictionary and (cur as Dictionary).has(p):
				cur = (cur as Dictionary)[p]
			else:
				return null
		return cur
	return config.get(key)

func _cfg_set(key: String, value) -> void:
	if key.find(".") >= 0:
		var parts := key.split(".")
		var cur: Dictionary = config
		for i in parts.size() - 1:
			if not cur.has(parts[i]) or not (cur[parts[i]] is Dictionary):
				cur[parts[i]] = {}
			cur = cur[parts[i]]
		cur[parts[parts.size() - 1]] = value
	else:
		config[key] = value

func _kind() -> String:
	return str(config.get("kind", "object"))

func _build_rows() -> void:
	_rows.clear()
	_rows.append({"type": "header", "text": "GENERAL"})
	_rows.append({"type": "field", "id": "name", "label": "Name", "kind": "text", "key": "name"})
	_rows.append({"type": "field", "id": "visible", "label": "Visible", "kind": "toggle", "key": "visible"})
	_rows.append({"type": "field", "id": "collision", "label": "Collision", "kind": "toggle", "key": "collision"})
	_rows.append({"type": "header", "text": "TRANSFORM"})
	_rows.append({"type": "field", "id": "position", "label": "Position", "kind": "vec3", "key": "position", "step": 0.25})
	_rows.append({"type": "field", "id": "rotation", "label": "Rotation", "kind": "vec3", "key": "rotation", "step": 15.0})
	_rows.append({"type": "field", "id": "scale", "label": "Scale", "kind": "vec3", "key": "scale", "step": 0.1})
	var k := _kind()
	if k == "shape":
		_rows.append({"type": "header", "text": "SHAPE"})
		_rows.append({"type": "field", "id": "shape", "label": "Shape", "kind": "cycle", "key": "shape", "options": EditorProps.SHAPES, "labels": EditorProps.SHAPE_LABELS})
		_rows.append({"type": "field", "id": "size", "label": "Size X Y Z (m)", "kind": "vec3", "key": "size", "step": 0.1})
	_rows.append({"type": "header", "text": "COLOR & MATERIAL"})
	if k != "shape":
		_rows.append({"type": "field", "id": "use_color", "label": "Custom color", "kind": "toggle", "key": "use_color"})
	_rows.append({"type": "field", "id": "color", "label": "Color", "kind": "swatches", "key": "color"})
	_rows.append({"type": "field", "id": "rgb", "label": "RGB 0..1", "kind": "vec3", "key": "color", "step": 0.05, "min": 0.0, "max": 1.0})
	_rows.append({"type": "field", "id": "opacity", "label": "Opacity", "kind": "num", "key": "opacity", "step": 0.1, "min": 0.0, "max": 1.0})
	_rows.append({"type": "field", "id": "material", "label": "Material", "kind": "cycle", "key": "material", "options": EditorProps.MATERIALS})
	_rows.append({"type": "field", "id": "texture", "label": "Texture", "kind": "cycle", "key": "texture", "options": EditorProps.TEXTURE_NAMES})
	if k == "shape":
		_rows.append({"type": "header", "text": "COLLISION"})
		_rows.append({"type": "field", "id": "collision_size", "label": "Collision X Y Z", "kind": "vec3", "key": "collision_size", "step": 0.1})
	elif k == "building":
		_rows.append({"type": "header", "text": "BUILDING"})
		_rows.append({"type": "field", "id": "b_width", "label": "Width (m)", "kind": "num", "key": "building.width", "step": 1.0, "min": 4.0, "max": 24.0})
		_rows.append({"type": "field", "id": "b_depth", "label": "Depth (m)", "kind": "num", "key": "building.depth", "step": 0.5, "min": 4.0, "max": 20.0})
		_rows.append({"type": "field", "id": "b_floors", "label": "Floors", "kind": "num", "key": "building.floors", "step": 1.0, "min": 1.0, "max": 3.0})
		_rows.append({"type": "field", "id": "b_style", "label": "Style", "kind": "cycle", "key": "building.style", "options": ["0", "1", "2", "3", "4", "5"], "labels": {"0": "House", "1": "Estate", "2": "Shop", "3": "Inn", "4": "Workshop", "5": "Guardhouse"}})
		_rows.append({"type": "field", "id": "b_wall", "label": "Wall color", "kind": "cycle", "key": "building.wall", "options": ["0", "1", "2", "3", "4"]})
		_rows.append({"type": "field", "id": "b_roof", "label": "Roof color", "kind": "cycle", "key": "building.roof", "options": ["0", "1", "2", "3", "4"]})
		_rows.append({"type": "field", "id": "b_chimney", "label": "Chimney", "kind": "toggle", "key": "building.chimney"})
		_rows.append({"type": "field", "id": "b_interior", "label": "Interior", "kind": "toggle", "key": "building.interior"})
	elif k == "door":
		_rows.append({"type": "header", "text": "DOOR"})
		_rows.append({"type": "field", "id": "d_w", "label": "Width (m)", "kind": "num", "key": "leaf_width", "step": 0.1, "min": 0.4, "max": 4.0})
		_rows.append({"type": "field", "id": "d_h", "label": "Height (m)", "kind": "num", "key": "leaf_height", "step": 0.1, "min": 1.0, "max": 5.0})
		_rows.append({"type": "field", "id": "d_angle", "label": "Open angle", "kind": "num", "key": "open_angle", "step": 15.0, "min": 20.0, "max": 160.0})
		_rows.append({"type": "field", "id": "d_time", "label": "Open time (s)", "kind": "num", "key": "open_time", "step": 0.1, "min": 0.1, "max": 3.0})
		_rows.append({"type": "note", "text": "Open direction follows the player side."})

func _row_height(row: Dictionary) -> float:
	match str(row.get("type", "")):
		"header":
			return HEADER_H
		"note":
			return 24.0
	return ROW_H

# Work out pixel rects for rows (with scroll) and the fixed buttons.
func _layout() -> void:
	_buttons.clear()
	var p := panel_rect()
	var c := content_rect()
	# fixed buttons: close, footer, scroll
	_buttons.append({"id": "close", "rect": Rect2(p.end.x - 50.0, p.position.y + 8.0, 42.0, 38.0), "label": "X", "on": false})
	var foot_y := p.end.y - FOOTER_H + 4.0
	var acts: Array = ["apply", "cancel", "reset"]
	if mode == "object" and (def_id != "" or true):
		acts.append_array(["duplicate", "delete"])
	var gap := 6.0
	var bw := (p.size.x - PAD * 2.0 - gap * float(acts.size() - 1)) / float(acts.size())
	for i in acts.size():
		var aid := str(acts[i])
		var lab: String = str({"apply": "APPLY", "cancel": "CANCEL", "reset": "RESET", "duplicate": "DUPLICATE", "delete": "DELETE"}.get(aid, aid))
		_buttons.append({"id": aid, "rect": Rect2(p.position.x + PAD + float(i) * (bw + gap), foot_y, bw, 44.0), "label": lab, "on": aid == "apply"})
	# row rects
	var total := 0.0
	for row in _rows:
		total += _row_height(row) + 4.0
	max_scroll = maxf(0.0, total - c.size.y)
	scroll = clampf(scroll, 0.0, max_scroll)
	var y := c.position.y - scroll
	for row in _rows:
		var h := _row_height(row)
		row["rect"] = Rect2(c.position.x, y, c.size.x, h)
		y += h + 4.0
	# scroll buttons
	if max_scroll > 0.0:
		_buttons.append({"id": "scroll_down", "rect": Rect2(p.end.x - 46.0, c.end.y - 40.0, 38.0, 36.0), "label": "v", "on": false})
		_buttons.append({"id": "scroll_up", "rect": Rect2(p.end.x - 46.0, c.position.y + 2.0, 38.0, 36.0), "label": "^", "on": false})

func footer_or_close_rect(id: String) -> Rect2:
	_layout()
	for b in _buttons:
		if str(b["id"]) == id:
			return b["rect"] as Rect2
	return Rect2()

func row_rect(id: String) -> Rect2:
	_layout()
	for row in _rows:
		if str(row.get("id", "")) == id:
			return row["rect"] as Rect2
	return Rect2()

func field_sub_rect(id: String, sub: int) -> Rect2:
	_layout()
	for row in _rows:
		if str(row.get("id", "")) == id:
			var r: Rect2 = row["rect"]
			if str(row.get("kind", "")) == "vec3":
				var w := (r.size.x - 100.0 - 12.0) / 3.0
				return Rect2(r.position.x + 100.0 + float(sub) * (w + 6.0), r.position.y, w, r.size.y)
			return r
	return Rect2()

# ---------------------------------------------------------- input handling ----

func _input(event: InputEvent) -> void:
	if not active or not visible or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _in_edit(t.position):
			return
		if t.pressed:
			_press(t.index, t.position)
		else:
			_release(t.index)
		_consume()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and _in_edit(mb.position):
				return
			if mb.pressed:
				_press(100000, mb.position)
			else:
				_release(100000)
			_consume()
	elif event is InputEventMouseMotion:
		if _drag_from >= 0.0:
			scroll = clampf(_drag_scroll0 - ((event as InputEventMouseMotion).position.y - _drag_from), 0.0, max_scroll)
			_layout()
			queue_redraw()
			_consume()
		else:
			_update_hover((event as InputEventMouseMotion).position)
	elif event is InputEventScreenDrag:
		if _drag_from >= 0.0:
			scroll = clampf(_drag_scroll0 - ((event as InputEventScreenDrag).position.y - _drag_from), 0.0, max_scroll)
			_layout()
			queue_redraw()
			_consume()

# The panel is modal: its taps must not reach the World Editor below it (even when a
# button closes the panel during the same event).
func _consume() -> void:
	if is_inside_tree() and get_viewport() != null:
		get_viewport().set_input_as_handled()

func _release(index: int) -> void:
	if index == _pointer:
		_pointer = -1
		_drag_from = -1.0

func _in_edit(pos: Vector2) -> bool:
	return _edit != null and _edit.visible and _edit.get_global_rect().has_point(pos)

func _press(index: int, pos: Vector2) -> void:
	if _in_edit(pos):
		return
	_pointer = index
	if not panel_rect().has_point(pos):
		return
	# footer / fixed buttons first
	for b in _buttons:
		if (b["rect"] as Rect2).has_point(pos):
			_on_button(str(b["id"]))
			return
	var c := content_rect()
	if not c.has_point(pos):
		return
	for row in _rows:
		var r: Rect2 = row.get("rect", Rect2())
		if not r.has_point(pos):
			continue
		# make sure the row is fully visible inside the content area
		if r.position.y < c.position.y - 1.0 or r.end.y > c.end.y + 1.0:
			return
		_tap_row(row, pos)
		return
	_drag_from = pos.y
	_drag_scroll0 = scroll

func _tap_row(row: Dictionary, pos: Vector2) -> void:
	var kind := str(row.get("kind", ""))
	var rid := str(row.get("id", ""))
	if kind == "cycle":
		var r: Rect2 = row["rect"]
		if pos.x < r.position.x + 100.0 + 46.0:
			_cycle(rid, str(row["key"]), row, -1)
		else:
			_cycle(rid, str(row["key"]), row, 1)
	elif kind == "toggle":
		var r2: Rect2 = row["rect"]
		if pos.x >= r2.position.x + 100.0:
			_toggle(rid, str(row["key"]))
	elif kind == "swatches":
		var r3: Rect2 = row["rect"]
		var n := EditorProps.SWATCHES.size()
		var area_x := r3.position.x + 100.0
		var w := (r3.size.x - 100.0 - 4.0 * float(n - 1)) / float(n)
		var idx := int(floor((pos.x - area_x) / maxf(1.0, w + 4.0)))
		if idx >= 0 and idx < n:
			_cfg_set("color", EditorProps.color_arr(EditorProps.SWATCHES[idx]))
			if _kind() != "shape":
				_cfg_set("use_color", true)
			_commit_change()
	elif kind == "vec3":
		var sub_r := field_sub_rect(rid, 0)
		for i in 3:
			var sr := Rect2(sub_r.position.x + float(i) * (sub_r.size.x + 6.0), sub_r.position.y, sub_r.size.x, sub_r.size.y)
			if sr.has_point(pos):
				_begin_edit(row, i)
				return
	elif kind == "num" or kind == "text":
		_begin_edit(row, -1)

func _begin_edit(row: Dictionary, sub: int) -> void:
	var key := str(row["key"])
	var rid := str(row["id"])
	_edit_key = key
	_edit_sub = sub
	_edit_row_id = rid
	var r: Rect2 = row["rect"]
	if str(row["kind"]) == "vec3":
		var sr := field_sub_rect(rid, sub)
		_edit.position = sr.position + Vector2(4.0, 2.0)
		_edit.size = Vector2(sr.size.x - 8.0, sr.size.y - 4.0)
		var val = _cfg_get(key)
		var arr: Array = val if val is Array else [0.0, 0.0, 0.0]
		_edit.text = _fmt(float(arr[sub]))
	else:
		_edit.position = Vector2(r.position.x + 104.0, r.position.y + 2.0)
		_edit.size = Vector2(r.size.x - 108.0, r.size.y - 4.0)
		if str(row["kind"]) == "text":
			_edit.text = str(_cfg_get(key))
		else:
			_edit.text = _fmt(float(_cfg_get(key)))
	_edit.visible = true
	_edit.grab_focus()
	_edit.select_all()

func _hide_edit() -> void:
	_edit_key = ""
	_edit_sub = -1
	_edit_row_id = ""
	if _edit != null:
		_edit.visible = false
		_edit.release_focus()

func _on_edit_submitted(_t: String) -> void:
	if _edit_key != "":
		_commit_edit()

func _on_edit_focus_lost() -> void:
	if _edit_key != "" and _edit != null and _edit.visible:
		_commit_edit()

func _commit_edit() -> void:
	var key := _edit_key
	if key == "":
		return
	var sub := _edit_sub
	var txt := _edit.text.strip_edges()
	var row_kind := ""
	for row in _rows:
		if str(row.get("id", "")) == _edit_row_id:
			row_kind = str(row.get("kind", ""))
			break
	_hide_edit()
	if row_kind == "text":
		var nm := txt.validate_node_name()
		if nm != "":
			_cfg_set(key, nm)
		_commit_change()
		return
	if not txt.is_valid_float():
		status_text = "Not a number: " + txt
		queue_redraw()
		return
	var v := float(txt)
	var row_min: float = -1e9
	var row_max: float = 1e9
	for row in _rows:
		if str(row.get("id", "")) == _edit_row_id:
			row_min = float(row.get("min", row_min))
			row_max = float(row.get("max", row_max))
	v = clampf(v, row_min, row_max)
	if sub >= 0:
		var val = _cfg_get(key)
		var arr: Array = (val as Array).duplicate() if val is Array else [0.0, 0.0, 0.0]
		while arr.size() < 3:
			arr.append(0.0)
		arr[sub] = snappedf(v, 0.0001)
		if key == "scale" or key == "size" or key == "collision_size":
			arr[sub] = clampf(v, 0.05, 100.0)
		_cfg_set(key, arr)
	else:
		if key == "opacity":
			_cfg_set("opacity", clampf(v, 0.0, 1.0))
		elif key.ends_with("floors") or key == "building.style" or key == "building.wall" or key == "building.roof":
			_cfg_set(key, int(round(v)))
		else:
			_cfg_set(key, snappedf(v, 0.0001))
			if key == "building.width":
				_cfg_set(key, clampf(v, 4.0, 24.0))
			elif key == "building.depth":
				_cfg_set(key, clampf(v, 4.0, 20.0))
	_commit_change()

func _fmt(v: float) -> String:
	if absf(v - round(v)) < 0.0005:
		return str(int(round(v)))
	return "%.2f" % v

func _cycle(rid: String, key: String, row: Dictionary, dir: int) -> void:
	var opts: Array = row.get("options", [])
	if opts.is_empty():
		return
	var cur = str(_cfg_get(key))
	var idx := 0
	for i in opts.size():
		if str(opts[i]) == cur:
			idx = i
			break
	idx = posmod(idx + dir, opts.size())
	var pick = opts[idx]
	if pick is String and str(pick).is_valid_int() and key.begins_with("building."):
		_cfg_set(key, int(str(pick)))
	else:
		_cfg_set(key, str(pick))
	_commit_change()

func _toggle(rid: String, key: String) -> void:
	_cfg_set(key, not bool(_cfg_get(key)))
	_commit_change()

# Called by tests and other code to set a numeric/text field directly.
func set_field_text(id: String, sub: int, text: String) -> bool:
	for row in _rows:
		if str(row.get("id", "")) == id:
			_edit_key = str(row["key"])
			_edit_sub = sub
			_edit_row_id = id
			_edit.text = text
			_commit_edit()
			return true
	return false

func _commit_change() -> void:
	status_text = ""
	_layout()
	queue_redraw()
	value_changed.emit(EditorProps.copy_config(config))

func _on_button(id: String) -> void:
	match id:
		"close", "cancel":
			close()
			cancelled.emit()
		"apply":
			var c := EditorProps.copy_config(config)
			close()
			applied.emit(c)
		"reset":
			reset_requested.emit()
		"duplicate":
			duplicate_requested.emit()
		"delete":
			close()
			delete_requested.emit()
		"scroll_down":
			scroll = clampf(scroll + ROW_H * 1.5, 0.0, max_scroll)
			_layout()
			queue_redraw()
		"scroll_up":
			scroll = clampf(scroll - ROW_H * 1.5, 0.0, max_scroll)
			_layout()
			queue_redraw()

func _update_hover(_pos: Vector2) -> void:
	pass

# --------------------------------------------------------------- drawing ----

func _fit(font: Font, text: String, max_w: float, base: int, min_size := 10) -> int:
	var fs := base
	while fs > min_size and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 1
	return fs

func _draw() -> void:
	if not active:
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return
	_layout()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45), true)
	var p := panel_rect()
	draw_style_box(_sb_panel, p)
	# header
	var title := ("EDIT PALETTE OBJECT: " + title_text) if mode == "template" else ("EDIT OBJECT: " + title_text)
	draw_string(font, Vector2(p.position.x + PAD, p.position.y + 34.0), title, HORIZONTAL_ALIGNMENT_LEFT, p.size.x - 80.0, 21, Color(1.0, 0.90, 0.62))
	_draw_preview(font, Rect2(p.position.x + PAD, p.position.y + 52.0, p.size.x - PAD * 2.0, PREVIEW_H))
	var c := content_rect()
	draw_rect(c, Color(0, 0, 0, 0.25), true)
	for row in _rows:
		var r: Rect2 = row.get("rect", Rect2())
		if r.position.y < c.position.y - 1.0 or r.end.y > c.end.y + 1.0:
			continue
		_draw_row(font, row, r)
	if status_text != "":
		draw_string(font, Vector2(p.position.x + PAD, p.end.y - FOOTER_H - 8.0), status_text, HORIZONTAL_ALIGNMENT_LEFT, p.size.x - PAD * 2.0, 14, Color(1.0, 0.55, 0.45))
	for b in _buttons:
		var r2: Rect2 = b["rect"]
		var on := bool(b["on"])
		draw_style_box(_sb_btn_on if on else _sb_btn, r2)
		var txt := str(b["label"])
		var fs := _fit(font, txt, r2.size.x - 8.0, 16, 9)
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var col := Color(0.12, 0.09, 0.05) if on else Color(1, 1, 1, 0.95)
		draw_string(font, Vector2(r2.position.x + (r2.size.x - ts.x) * 0.5, r2.position.y + r2.size.y * 0.5 + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	# scroll bar hint
	if max_scroll > 0.0:
		var bar_h := maxf(24.0, c.size.y * (c.size.y / (c.size.y + max_scroll)))
		var bar_y := c.position.y + (c.size.y - bar_h) * (scroll / max_scroll)
		draw_rect(Rect2(p.end.x - 8.0, c.position.y, 4.0, c.size.y), Color(1, 1, 1, 0.12), true)
		draw_rect(Rect2(p.end.x - 8.0, bar_y, 4.0, bar_h), Color(0.93, 0.78, 0.45, 0.8), true)

func _draw_preview(font: Font, r: Rect2) -> void:
	draw_rect(r, Color(0.05, 0.05, 0.06, 0.85), true)
	draw_rect(r, Color(1, 1, 1, 0.18), false, 1.5)
	var col := EditorProps.to_color(config.get("color", []))
	var op := clampf(float(config.get("opacity", 1.0)), 0.0, 1.0)
	if _kind() != "shape" and not bool(config.get("use_color", false)):
		col = Color(0.72, 0.72, 0.72)
		op = 0.55 if op >= 0.999 else op
	var fill := Color(col.r, col.g, col.b, clampf(op, 0.15, 1.0))
	var center := r.position + r.size * 0.5
	var k := _kind()
	if k == "shape":
		var sz := EditorProps.shape_size(config)
		var max_span := maxf(sz.x, maxf(sz.y, sz.z))
		var scale_px := 66.0 / maxf(0.05, max_span)
		var w_px := clampf(sz.x * scale_px, 8.0, 180.0)
		var h_px := clampf(sz.y * scale_px, 8.0, 76.0)
		var box := Rect2(center.x - w_px * 0.5, center.y - h_px * 0.5, w_px, h_px)
		match str(config.get("shape", "cube")):
			"sphere":
				var rad := minf(w_px, h_px) * 0.5
				draw_circle(center, rad, fill)
				draw_arc(center, rad, 0.0, TAU, 32, Color(1, 1, 1, 0.6), 2.0)
			"cone":
				draw_colored_polygon(PackedVector2Array([Vector2(center.x, box.position.y), Vector2(box.end.x, box.end.y), Vector2(box.position.x, box.end.y)]), fill)
			"prism":
				draw_colored_polygon(PackedVector2Array([Vector2(center.x, box.position.y), Vector2(box.end.x, box.end.y), Vector2(box.position.x, box.end.y)]), fill)
			"cylinder", "capsule":
				draw_rect(box, fill, true)
				draw_circle(Vector2(center.x, box.position.y + h_px * 0.14), w_px * 0.5, fill.lightened(0.15))
				draw_rect(Rect2(box.position.x, center.y, w_px, h_px * 0.36), fill, true)
				draw_rect(box, Color(1, 1, 1, 0.6), false, 2.0)
			_:
				draw_rect(box, fill, true)
				draw_rect(box, Color(1, 1, 1, 0.6), false, 2.0)
		draw_string(font, Vector2(r.position.x + 8.0, r.end.y - 6.0), "%s  %.1f x %.1f x %.1f m" % [EditorProps.SHAPE_LABELS.get(str(config.get("shape", "cube")), "Cube"), sz.x, sz.y, sz.z], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 13, Color(0.9, 0.88, 0.8))
	elif k == "building":
		var bw := float(_cfg_get("building.width")) if _cfg_get("building.width") != null else 8.0
		var bd := float(_cfg_get("building.depth")) if _cfg_get("building.depth") != null else 6.5
		var mx := maxf(bw, bd)
		var pw := clampf(bw / mx * 120.0, 20.0, 160.0)
		var ph := clampf(bd / mx * 60.0, 14.0, 70.0)
		var box2 := Rect2(center.x - pw * 0.5, center.y - ph * 0.5, pw, ph)
		draw_rect(box2, fill, true)
		draw_rect(box2, Color(1, 1, 1, 0.6), false, 2.0)
		var roof := Rect2(box2.position.x - 8.0, box2.position.y - 14.0, pw + 16.0, 16.0)
		draw_colored_polygon(PackedVector2Array([Vector2(roof.position.x, roof.end.y), Vector2(center.x, roof.position.y), Vector2(roof.end.x, roof.end.y)]), Color(0.62, 0.35, 0.26, clampf(op, 0.2, 1.0)))
		draw_string(font, Vector2(r.position.x + 8.0, r.end.y - 6.0), "Building %.1f x %.1f m, %d floor(s), style %d" % [bw, bd, int(_cfg_get("building.floors")) if _cfg_get("building.floors") != null else 1, int(_cfg_get("building.style")) if _cfg_get("building.style") != null else 0], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 13, Color(0.9, 0.88, 0.8))
	elif k == "door":
		var dw := float(config.get("leaf_width", 1.4))
		var dh := float(config.get("leaf_height", 2.1))
		var dpw := clampf(dw * 48.0, 22.0, 130.0)
		var dph := clampf(dh * 28.0, 24.0, 76.0)
		var box3 := Rect2(center.x - dpw * 0.5, center.y - dph * 0.5, dpw, dph)
		draw_rect(box3, fill, true)
		draw_rect(box3, Color(0.2, 0.14, 0.08, 0.9), false, 3.0)
		draw_circle(Vector2(box3.end.x - 10.0, center.y), 4.0, Color(0.85, 0.75, 0.5))
		draw_arc(Vector2(box3.position.x, box3.end.y), dpw, -deg_to_rad(float(config.get("open_angle", 100.0))), 0.0, 18, Color(0.95, 0.8, 0.4, 0.7), 2.0)
		draw_string(font, Vector2(r.position.x + 8.0, r.end.y - 6.0), "Door %.2f x %.2f m, opens %.0f deg in %.2f s" % [dw, dh, absf(float(config.get("open_angle", 100.0))), float(config.get("open_time", 0.5))], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 13, Color(0.9, 0.88, 0.8))
	else:
		var box4 := Rect2(center.x - 46.0, center.y - 28.0, 92.0, 56.0)
		draw_rect(box4, fill, true)
		draw_rect(box4, Color(1, 1, 1, 0.55), false, 2.0)
		draw_string(font, Vector2(r.position.x + 8.0, r.end.y - 6.0), "%s: %s  (%s)" % [k.capitalize(), str(config.get("name", "")), str(config.get("material", "original"))], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 13, Color(0.9, 0.88, 0.8))

func _draw_row(font: Font, row: Dictionary, r: Rect2) -> void:
	var kind := str(row.get("type", ""))
	if kind == "header":
		draw_style_box(_sb_header, Rect2(r.position.x, r.position.y + 2.0, r.size.x, r.size.y - 2.0))
		draw_string(font, Vector2(r.position.x + 8.0, r.position.y + r.size.y * 0.5 + 5.0), str(row.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 15, Color(0.98, 0.84, 0.52))
		return
	if kind == "note":
		draw_string(font, Vector2(r.position.x + 4.0, r.position.y + 17.0), str(row.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8.0, 13, Color(0.75, 0.85, 0.72))
		return
	var label := str(row.get("label", ""))
	draw_string(font, Vector2(r.position.x + 4.0, r.position.y + r.size.y * 0.5 + 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, 96.0, 14, Color(1, 1, 1, 0.85))
	var fk := str(row.get("kind", ""))
	var key := str(row["key"])
	match fk:
		"text", "num":
			var box := Rect2(r.position.x + 100.0, r.position.y + 3.0, r.size.x - 100.0, r.size.y - 6.0)
			draw_style_box(_sb_field, box)
			var txt := str(_cfg_get(key)) if fk == "text" else _fmt(float(_cfg_get(key)))
			draw_string(font, Vector2(box.position.x + 8.0, box.position.y + box.size.y * 0.5 + 5.0), txt, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 16.0, 16, Color(1, 1, 1, 0.95))
		"vec3":
			var val = _cfg_get(key)
			var arr: Array = val if val is Array else [0.0, 0.0, 0.0]
			for i in 3:
				var w := (r.size.x - 100.0 - 12.0) / 3.0
				var bx := Rect2(r.position.x + 100.0 + float(i) * (w + 6.0), r.position.y + 3.0, w, r.size.y - 6.0)
				draw_style_box(_sb_field, bx)
				var ax: String = str(["X", "Y", "Z"][i])
				draw_string(font, Vector2(bx.position.x + 6.0, bx.position.y + bx.size.y * 0.5 + 5.0), ax, HORIZONTAL_ALIGNMENT_LEFT, 16.0, 13, Color(0.95, 0.82, 0.52))
				var vt := _fmt(float(arr[i])) if i < arr.size() else "0"
				draw_string(font, Vector2(bx.position.x + 22.0, bx.position.y + bx.size.y * 0.5 + 5.0), vt, HORIZONTAL_ALIGNMENT_LEFT, bx.size.x - 26.0, 15, Color(1, 1, 1, 0.95))
		"toggle":
			var on := bool(_cfg_get(key))
			var tb := Rect2(r.end.x - 90.0, r.position.y + 5.0, 90.0, r.size.y - 10.0)
			draw_style_box(_sb_btn_on if on else _sb_btn, tb)
			draw_string(font, Vector2(tb.position.x, tb.position.y + tb.size.y * 0.5 + 5.0), "ON" if on else "OFF", HORIZONTAL_ALIGNMENT_CENTER, tb.size.x, 15, Color(0.12, 0.09, 0.05) if on else Color(1, 1, 1, 0.9))
		"cycle":
			var cur := str(_cfg_get(key))
			var opts: Array = row.get("options", [])
			var labels: Dictionary = row.get("labels", {}) if row.get("labels", {}) is Dictionary else {}
			var shown := str(labels.get(cur, cur.capitalize() if not cur.is_valid_int() else cur))
			var lb := Rect2(r.position.x + 100.0, r.position.y + 3.0, 46.0, r.size.y - 6.0)
			var rb := Rect2(r.end.x - 46.0, r.position.y + 3.0, 46.0, r.size.y - 6.0)
			var mb := Rect2(lb.end.x + 4.0, r.position.y + 3.0, maxf(40.0, rb.position.x - lb.end.x - 8.0), r.size.y - 6.0)
			draw_style_box(_sb_btn, lb)
			draw_style_box(_sb_btn, rb)
			draw_style_box(_sb_field, mb)
			draw_string(font, Vector2(lb.position.x, lb.position.y + lb.size.y * 0.5 + 5.0), "<", HORIZONTAL_ALIGNMENT_CENTER, lb.size.x, 17, Color(1, 1, 1, 0.95))
			draw_string(font, Vector2(rb.position.x, rb.position.y + rb.size.y * 0.5 + 5.0), ">", HORIZONTAL_ALIGNMENT_CENTER, rb.size.x, 17, Color(1, 1, 1, 0.95))
			var fs := _fit(font, shown, mb.size.x - 12.0, 15, 10)
			draw_string(font, Vector2(mb.position.x, mb.position.y + mb.size.y * 0.5 + 5.0), shown, HORIZONTAL_ALIGNMENT_CENTER, mb.size.x, fs, Color(1, 1, 1, 0.95))
			if opts.is_empty():
				draw_string(font, Vector2(mb.position.x, mb.position.y + mb.size.y * 0.5 + 5.0), "edge", HORIZONTAL_ALIGNMENT_CENTER, mb.size.x, 12, Color(1, 0.6, 0.5))
		"swatches":
			var cur_col := EditorProps.to_color(_cfg_get(key))
			var n := EditorProps.SWATCHES.size()
			var area_w := r.size.x - 100.0
			var w2 := (area_w - 4.0 * float(n - 1)) / float(n)
			for i in n:
				var sc := EditorProps.SWATCHES[i]
				var sr2 := Rect2(r.position.x + 100.0 + float(i) * (w2 + 4.0), r.position.y + 7.0, w2, r.size.y - 14.0)
				draw_rect(sr2, Color(sc.r, sc.g, sc.b, 1.0), true)
				var sel := sc.is_equal_approx(cur_col)
				draw_rect(sr2, Color(1.0, 0.92, 0.55, 1.0) if sel else Color(0, 0, 0, 0.5), false, 3.0 if sel else 1.5)
