class_name GameUI
extends CanvasLayer
# All 2D interface: HUD, tester buttons, touch controls and the three screens.

signal start_pressed
signal vroid_pressed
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
var btn_vroid: Button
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
	# ----- title -----
	var t := _center_card(Color(0.05, 0.07, 0.15, 0.92))
	title_screen = t[0]
	var tv: VBoxContainer = t[1]
	_screen_label(tv, "Another World", 52)
	_screen_label(tv, "Step 1 — Make your character in VRoid Studio", 26)
	_screen_label(tv, "VRoid Studio is a free app for making anime characters.\nMake your character there. Then come back and press Continue.\nNext you spawn in the city. Then your new life starts.", 20)
	btn_vroid = _big_btn("Open VRoid Studio")
	tv.add_child(btn_vroid)
	btn_vroid.pressed.connect(func(): vroid_pressed.emit())
	var start_btn := _big_btn("Continue — Go to the city")
	tv.add_child(start_btn)
	start_btn.pressed.connect(func(): start_pressed.emit())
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
