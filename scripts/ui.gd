class_name GameUI
extends CanvasLayer
# All 2D interface: HUD, tester buttons, touch controls and the three screens.

signal start_pressed
signal look_changed
signal rebirth_pressed
signal wake_pressed
signal debug_pressed
signal view_pressed
signal age_pressed
signal fly_pressed
signal freeze_pressed
signal skip_pressed
signal rewind_pressed
signal cry_pressed
signal sneak_pressed
signal crawl_pressed
signal use_pressed
signal jump_down
signal jump_up

# Character maker choices
const SKINS := [0xf7d6b8, 0xf2c9a0, 0xe0ac7e, 0xc68a5e, 0x8d5a3b]
const HAIRS := [0x1a1a1a, 0x2b1d1a, 0x5a3a22, 0xb07a3a, 0xe8c56a, 0xc94a4a, 0x5a7ac9, 0xb85ac9, 0xe8e8f0]
const EYES := [0x2a2a2a, 0x3a5a8a, 0x4a7a4a, 0x7a5a3a, 0x8a3a3a, 0x6a3a8a]
const SHIRTS := [0xc94a4a, 0x4a6fa5, 0x3f7a5a, 0xd9a05a, 0xe8e8f0, 0x6a4a8a, 0x3a3a44]
const PANTS := [0x2b3a66, 0x3a3a4a, 0x5a4636, 0x4a5a6a, 0x6a4a5a]
const STYLES := ["short", "long", "bob", "ponytail", "twin", "bun", "spiky"]
const STYLE_NAMES := ["Short", "Long", "Bob", "Ponytail", "Twin tails", "Bun", "Spiky"]
const EYE_STYLES := ["round", "sharp", "soft"]
const EYE_STYLE_NAMES := ["Big round", "Sharp", "Soft"]
const OUTFITS := ["pants", "skirt", "shorts"]
const OUTFIT_NAMES := ["Pants", "Skirt", "Shorts"]
const HEIGHT_NAMES := ["Small", "Normal", "Tall"]
const HEIGHT_SCALE := [0.92, 1.0, 1.08]

var look := {"female": false, "style": 0, "eyes": 0, "skin": 1, "hair": 1, "eye": 0, "shirt": 1, "outfit": 0, "pants": 0, "height": 1}
var _maker_rows: Array = []

var touch_active := false
var root: Control
var hud_info: Label
var hint_label: Label
var click_note: Label
var cry_label: Label
var stick: Stick
var touch_root: Control
var btn_debug: Button
var btn_view: Button
var btn_age: Button
var btn_fly: Button
var btn_freeze: Button
var btn_skip: Button
var btn_rewind: Button
var btn_cry: Button
var btn_sneak: Button
var btn_crawl: Button
var btn_jump: Button
var btn_use: Button
var title_screen: Control
var death_screen: Control
var death_text: Label
var btn_rebirth: Button
var rebirth_screen: Control
var rebirth_text: Label
var btn_wake: Button

func _init() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var is_mobile := DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	touch_active = is_mobile

	_build_hud()
	_build_top_buttons()
	_build_touch()
	_build_screens()

func _style(bg: Color, radius := 28, border := Color(1, 1, 1, 0.5)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(2)
	s.border_color = border
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s

func _mk_btn(text: String, min_size := Vector2(0, 44), font := 18) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _style(Color(0.06, 0.08, 0.14, 0.72), 14))
	b.add_theme_stylebox_override("hover", _style(Color(0.12, 0.16, 0.26, 0.85), 14))
	b.add_theme_stylebox_override("pressed", _style(Color(0.20, 0.30, 0.45, 0.9), 14))
	b.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), 14, Color(0, 0, 0, 0)))
	return b

func _text_label(text: String, font := 20, outline := 6) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", outline)
	return l

func _build_hud() -> void:
	hud_info = _text_label("", 22, 7)
	hud_info.position = Vector2(48, 26)
	root.add_child(hud_info)
	hint_label = _text_label("", 18, 6)
	hint_label.position = Vector2(48, 96)
	root.add_child(hint_label)

	cry_label = _text_label("Waaah!", 26, 8)
	cry_label.visible = false
	root.add_child(cry_label)

	click_note = _text_label("Click the screen to look around with the mouse", 18, 6)
	click_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	click_note.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	click_note.offset_left = -320
	click_note.offset_right = 320
	click_note.offset_top = -150
	click_note.offset_bottom = -118
	click_note.visible = false
	root.add_child(click_note)

func _build_top_buttons() -> void:
	var flow := HFlowContainer.new()
	flow.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	flow.offset_left = -800
	flow.offset_right = -56
	flow.offset_top = 30
	flow.offset_bottom = 150
	flow.alignment = FlowContainer.ALIGNMENT_END
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	root.add_child(flow)

	btn_debug = _mk_btn("Debug", Vector2(0, 44))
	btn_view = _mk_btn("View: 3rd", Vector2(0, 44))
	btn_age = _mk_btn("Age ×10", Vector2(0, 44))
	btn_fly = _mk_btn("Fly", Vector2(0, 44))
	btn_freeze = _mk_btn("Freeze", Vector2(0, 44))
	btn_skip = _mk_btn("+3h", Vector2(0, 44))
	btn_rewind = _mk_btn("-1y", Vector2(0, 44))
	btn_cry = _mk_btn("Cry", Vector2(0, 44))
	for b in [btn_debug, btn_view, btn_age, btn_fly, btn_freeze, btn_skip, btn_rewind, btn_cry]:
		flow.add_child(b)
	btn_debug.pressed.connect(func(): debug_pressed.emit())
	btn_view.pressed.connect(func(): view_pressed.emit())
	btn_age.pressed.connect(func(): age_pressed.emit())
	btn_fly.pressed.connect(func(): fly_pressed.emit())
	btn_freeze.pressed.connect(func(): freeze_pressed.emit())
	btn_skip.pressed.connect(func(): skip_pressed.emit())
	btn_rewind.pressed.connect(func(): rewind_pressed.emit())
	btn_cry.pressed.connect(func(): cry_pressed.emit())
	btn_cry.visible = false

func _build_touch() -> void:
	touch_root = Control.new()
	touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(touch_root)

	stick = Stick.new()
	stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stick.offset_left = 36
	stick.offset_top = -324
	stick.offset_right = 296
	stick.offset_bottom = -64
	touch_root.add_child(stick)

	var btn_bg := Color(0.06, 0.08, 0.14, 0.55)
	var btn_green := Color(0.18, 0.48, 0.28, 0.62)
	btn_use = _mk_btn("E", Vector2(156, 156), 40)
	btn_use.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_use.offset_left = -220
	btn_use.offset_top = -220
	btn_use.offset_right = -64
	btn_use.offset_bottom = -64
	btn_use.add_theme_stylebox_override("normal", _style(btn_green, 78))
	btn_use.add_theme_stylebox_override("hover", _style(btn_green, 78))
	btn_use.add_theme_stylebox_override("pressed", _style(Color(0.25, 0.62, 0.36, 0.8), 78))
	touch_root.add_child(btn_use)

	btn_jump = _mk_btn("Jump", Vector2(120, 100), 22)
	btn_jump.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_jump.offset_left = -352
	btn_jump.offset_top = -172
	btn_jump.offset_right = -232
	btn_jump.offset_bottom = -72
	btn_jump.add_theme_stylebox_override("normal", _style(btn_bg, 50))
	btn_jump.add_theme_stylebox_override("hover", _style(btn_bg, 50))
	touch_root.add_child(btn_jump)

	btn_sneak = _mk_btn("Sneak", Vector2(140, 76), 22)
	btn_sneak.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_sneak.offset_left = -352
	btn_sneak.offset_top = -272
	btn_sneak.offset_right = -212
	btn_sneak.offset_bottom = -196
	touch_root.add_child(btn_sneak)

	btn_crawl = _mk_btn("Crawl", Vector2(160, 76), 22)
	btn_crawl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_crawl.offset_left = -224
	btn_crawl.offset_top = -308
	btn_crawl.offset_right = -64
	btn_crawl.offset_bottom = -232
	touch_root.add_child(btn_crawl)

	btn_use.button_down.connect(func(): use_pressed.emit())
	btn_jump.button_down.connect(func(): jump_down.emit())
	btn_jump.button_up.connect(func(): jump_up.emit())
	btn_sneak.pressed.connect(func(): sneak_pressed.emit())
	btn_crawl.pressed.connect(func(): crawl_pressed.emit())
	for b in [btn_sneak, btn_crawl]:
		b.toggle_mode = false
	touch_root.visible = false

func _center_card(bg: Color) -> Array:
	var screen := ColorRect.new()
	screen.color = bg
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(cc)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(bg.lightened(0.06), 24, Color(1, 1, 1, 0.25)))
	cc.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)
	root.add_child(screen)
	return [screen, vb]

func _screen_label(vb: VBoxContainer, text: String, font: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(l)
	return l

func _big_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(240, 66)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 28)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _style(Color(0.16, 0.42, 0.62, 0.95), 18, Color(1, 1, 1, 0.6)))
	b.add_theme_stylebox_override("hover", _style(Color(0.20, 0.50, 0.72, 1.0), 18))
	b.add_theme_stylebox_override("pressed", _style(Color(0.10, 0.30, 0.48, 1.0), 18))
	b.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), 18, Color(0, 0, 0, 0)))
	return b

func _build_screens() -> void:
	# ----- title: character maker (the 3D preview shows on the left) -----
	var ts := Control.new()
	ts.set_anchors_preset(Control.PRESET_FULL_RECT)
	ts.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(ts)
	title_screen = ts
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_theme_constant_override("margin_left", 20)
	mc.add_theme_constant_override("margin_right", 20)
	mc.add_theme_constant_override("margin_top", 16)
	mc.add_theme_constant_override("margin_bottom", 16)
	ts.add_child(mc)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(hb)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(spacer)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.06, 0.08, 0.16, 0.92), 24, Color(1, 1, 1, 0.3)))
	panel.custom_minimum_size = Vector2(540, 0)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(panel)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	panel.add_child(tv)
	_screen_label(tv, "Another World", 34)
	_screen_label(tv, "Make your character", 20)
	_maker_row(tv, "Body", "female", "text")
	_maker_row(tv, "Hair style", "style", "text")
	_maker_row(tv, "Hair color", "hair", "color")
	_maker_row(tv, "Eye shape", "eyes", "text")
	_maker_row(tv, "Eye color", "eye", "color")
	_maker_row(tv, "Skin", "skin", "color")
	_maker_row(tv, "Top", "shirt", "color")
	_maker_row(tv, "Outfit", "outfit", "text")
	_maker_row(tv, "Bottom", "pants", "color")
	_maker_row(tv, "Height", "height", "text")
	var start_btn := _big_btn("Continue — Go to the city")
	start_btn.custom_minimum_size = Vector2(240, 56)
	start_btn.add_theme_font_size_override("font_size", 26)
	tv.add_child(start_btn)
	start_btn.pressed.connect(func(): start_pressed.emit())
	_screen_label(tv, "Next you spawn in the city. Then your new life starts.", 15)
	_refresh_maker()
	title_screen.visible = false

	# ----- death / cutscene card -----
	var d := _center_card(Color(0.02, 0.02, 0.05, 0.78))
	death_screen = d[0]
	var dv: VBoxContainer = d[1]
	_screen_label(dv, "You died.", 46)
	death_text = _screen_label(dv, "", 22)
	death_text.custom_minimum_size = Vector2(620, 0)
	btn_rebirth = _big_btn("Open your eyes")
	dv.add_child(btn_rebirth)
	btn_rebirth.pressed.connect(func(): rebirth_pressed.emit())
	btn_rebirth.visible = false
	death_screen.visible = false

	# ----- rebirth -----
	var r := _center_card(Color(0.07, 0.09, 0.17, 0.94))
	rebirth_screen = r[0]
	var rv: VBoxContainer = r[1]
	_screen_label(rv, "Rebirth", 44)
	rebirth_text = _screen_label(rv, "", 22)
	rebirth_text.custom_minimum_size = Vector2(640, 0)
	btn_wake = _big_btn("Wake up")
	rv.add_child(btn_wake)
	btn_wake.pressed.connect(func(): wake_pressed.emit())
	rebirth_screen.visible = false

func _maker_row(vb: VBoxContainer, title: String, key: String, kind: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var name_l := Label.new()
	name_l.text = title
	name_l.custom_minimum_size = Vector2(130, 0)
	name_l.add_theme_font_size_override("font_size", 18)
	name_l.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(name_l)
	var prev := _mk_btn("<", Vector2(46, 34), 19)
	row.add_child(prev)
	var mid := CenterContainer.new()
	mid.custom_minimum_size = Vector2(190, 34)
	row.add_child(mid)
	var next := _mk_btn(">", Vector2(46, 34), 19)
	row.add_child(next)
	vb.add_child(row)
	var entry := {"key": key, "kind": kind, "frame": null, "label": null}
	if kind == "color":
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(60, 28)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid.add_child(sw)
		entry["frame"] = sw
	else:
		var val := Label.new()
		val.add_theme_font_size_override("font_size", 18)
		val.add_theme_color_override("font_color", Color.WHITE)
		mid.add_child(val)
		entry["label"] = val
	_maker_rows.append(entry)
	prev.pressed.connect(func(): _step_look(key, -1))
	next.pressed.connect(func(): _step_look(key, 1))

func _step_look(key: String, d: int) -> void:
	match key:
		"female":
			look["female"] = not look["female"]
		"style":
			look["style"] = posmod(int(look["style"]) + d, STYLES.size())
		"eyes":
			look["eyes"] = posmod(int(look["eyes"]) + d, EYE_STYLES.size())
		"outfit":
			look["outfit"] = posmod(int(look["outfit"]) + d, OUTFITS.size())
		"skin":
			look["skin"] = posmod(int(look["skin"]) + d, SKINS.size())
		"hair":
			look["hair"] = posmod(int(look["hair"]) + d, HAIRS.size())
		"eye":
			look["eye"] = posmod(int(look["eye"]) + d, EYES.size())
		"shirt":
			look["shirt"] = posmod(int(look["shirt"]) + d, SHIRTS.size())
		"pants":
			look["pants"] = posmod(int(look["pants"]) + d, PANTS.size())
		"height":
			look["height"] = posmod(int(look["height"]) + d, HEIGHT_NAMES.size())
	_refresh_maker()
	look_changed.emit()

func _refresh_maker() -> void:
	for e in _maker_rows:
		var key: String = e["key"]
		if e["kind"] == "color":
			var sw: ColorRect = e["frame"]
			match key:
				"skin": sw.color = W.col(SKINS[int(look["skin"])])
				"hair": sw.color = W.col(HAIRS[int(look["hair"])])
				"eye": sw.color = W.col(EYES[int(look["eye"])])
				"shirt": sw.color = W.col(SHIRTS[int(look["shirt"])])
				"pants": sw.color = W.col(PANTS[int(look["pants"])])
		else:
			var l: Label = e["label"]
			match key:
				"female": l.text = "Girl" if look["female"] else "Boy"
				"style": l.text = STYLE_NAMES[int(look["style"])]
				"eyes": l.text = EYE_STYLE_NAMES[int(look["eyes"])]
				"outfit": l.text = OUTFIT_NAMES[int(look["outfit"])]
				"height": l.text = HEIGHT_NAMES[int(look["height"])]

# ---------------- API for main ----------------

func set_touch_visible(v: bool) -> void:
	touch_root.visible = v and touch_active

func set_click_note(v: bool) -> void:
	click_note.visible = v and not touch_active

func set_toggle_state(sneak_on: bool, crawl_on: bool) -> void:
	btn_sneak.modulate = Color(0.6, 0.9, 1.0) if sneak_on else Color.WHITE
	btn_crawl.modulate = Color(0.6, 0.9, 1.0) if crawl_on else Color.WHITE

func set_debug_on(on: bool) -> void:
	btn_debug.modulate = Color(1.0, 0.85, 0.4) if on else Color.WHITE

func set_age_on(on: bool) -> void:
	btn_age.modulate = Color(1.0, 0.85, 0.4) if on else Color.WHITE

func set_fly_on(on: bool) -> void:
	btn_fly.modulate = Color(1.0, 0.85, 0.4) if on else Color.WHITE

func set_freeze_on(on: bool) -> void:
	btn_freeze.modulate = Color(1.0, 0.85, 0.4) if on else Color.WHITE

func set_view_text(tp: bool) -> void:
	btn_view.text = "View: 1st" if tp else "View: 3rd"
