class_name GameUI
extends CanvasLayer
# All 2D interface: HUD, tester buttons, touch controls, login, menu, settings, maker and story cards.

signal login_submitted(user, pw, create)
signal play_pressed
signal settings_pressed
signal logout_pressed
signal settings_back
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
signal game_settings_pressed
signal zoom_in_pressed
signal zoom_out_pressed
signal sens_changed(value)
signal show_buttons_changed(on)
signal fullscreen_changed(on)

# Character maker choices (Mazat parts in Assets/mazat)
const HAIR_NAMES := [
	["Long layers", "Classic bob", "Twin tails", "Hime cut", "Sleek ponytail", "Double buns"],
	["Spiked crop", "Soft shag", "Neat side part", "Ivy side part", "Tousled shag", "Spiky mullet"],
]
const OUTFIT_NAMES := [
	["Festival robe", "Tee and pants", "Dress"],
	["Black tee", "Red shirt", "Hoodie"],
]
const HAIR_COLOR_NAMES := ["Black", "Dark brown", "Light brown", "Blond", "Cool red", "Pink", "Light blue", "White"]
const HAIR_COLORS := [0x1a1a1a, 0x4a3020, 0x8a5a32, 0xf0d070, 0xc03a4a, 0xf08ab8, 0x8ac8f0, 0xf4f4f8]
const EYE_COLOR_NAMES := ["Amber", "Blue", "Green", "Brown", "Purple", "Red"]
const EYE_COLORS := [0xd08a30, 0x3a6fd8, 0x3f8f4f, 0x6b4a2e, 0x7a4ab8, 0xb03a4a]
const SKIN_NAMES := ["Very light", "Light", "Tan", "Deep tan", "Dark"]
const SKIN_COLORS := [0xf8e2d2, 0xf5d2bc, 0xf9c7a9, 0xe9b79f, 0xb67058]
const HEIGHT_NAMES := ["Small", "Normal", "Tall"]
const HEIGHT_SCALE := [0.94, 1.0, 1.06]

var look := {"female": false, "hair": 0, "hair_color": 0, "eye_color": 1, "skin": 1, "outfit": 0, "height": 1}
var _maker_rows: Array = []

var touch_active := false
var root: Control
var hud_info: Label
var hint_label: Label
var click_note: Label
var cry_label: Label
var stick: Stick
var touch_root: Control
var top_flow: HFlowContainer
var btn_game_settings: Button
var btn_zoom_in: Button
var btn_zoom_out: Button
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
var login_screen: Control
var login_user: LineEdit
var login_pass: LineEdit
var login_msg: Label
var menu_screen: Control
var menu_welcome: Label
var settings_screen: Control
var sens_slider: HSlider
var sens_value: Label
var chk_buttons: CheckButton
var chk_fullscreen: CheckButton
var maker_screen: Control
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
	flow.offset_left = -940
	flow.offset_right = -196
	flow.offset_top = 30
	flow.offset_bottom = 150
	flow.alignment = FlowContainer.ALIGNMENT_END
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	root.add_child(flow)
	top_flow = flow

	# Settings button shown while playing in the city or the village
	btn_game_settings = _mk_btn("Settings", Vector2(130, 44))
	btn_game_settings.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_game_settings.offset_left = -188
	btn_game_settings.offset_top = 30
	btn_game_settings.offset_right = -56
	btn_game_settings.offset_bottom = 74
	btn_game_settings.visible = false
	btn_game_settings.pressed.connect(func(): game_settings_pressed.emit())
	root.add_child(btn_game_settings)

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

	# camera zoom buttons (third person), above the move stick
	btn_zoom_out = _mk_btn("Zoom -", Vector2(120, 76), 20)
	btn_zoom_out.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	btn_zoom_out.offset_left = 36
	btn_zoom_out.offset_top = -420
	btn_zoom_out.offset_right = 156
	btn_zoom_out.offset_bottom = -344
	touch_root.add_child(btn_zoom_out)
	btn_zoom_in = _mk_btn("Zoom +", Vector2(120, 76), 20)
	btn_zoom_in.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	btn_zoom_in.offset_left = 164
	btn_zoom_in.offset_top = -420
	btn_zoom_in.offset_right = 284
	btn_zoom_in.offset_bottom = -344
	touch_root.add_child(btn_zoom_in)
	btn_zoom_out.pressed.connect(func(): zoom_out_pressed.emit())
	btn_zoom_in.pressed.connect(func(): zoom_in_pressed.emit())

	btn_use.button_down.connect(func(): use_pressed.emit())
	btn_jump.button_down.connect(func(): jump_down.emit())
	btn_jump.button_up.connect(func(): jump_up.emit())
	btn_sneak.pressed.connect(func(): sneak_pressed.emit())
	btn_crawl.pressed.connect(func(): crawl_pressed.emit())
	for b in [btn_sneak, btn_crawl]:
		b.toggle_mode = false
	touch_root.visible = false

func _center_card(bg: Color, dim := 0.0) -> Array:
	var screen := ColorRect.new()
	screen.color = bg
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(cc)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(bg.lightened(0.06) if dim == 0.0 else Color(0.06, 0.08, 0.16, 0.94), 24, Color(1, 1, 1, 0.25)))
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

func _mk_input(placeholder: String, secret: bool) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.secret = secret
	e.focus_mode = Control.FOCUS_ALL
	e.custom_minimum_size = Vector2(360, 56)
	e.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	e.add_theme_font_size_override("font_size", 24)
	e.add_theme_color_override("font_color", Color.WHITE)
	e.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.45))
	e.add_theme_stylebox_override("normal", _style(Color(0.02, 0.03, 0.07, 0.75), 14))
	e.add_theme_stylebox_override("focus", _style(Color(0.04, 0.06, 0.12, 0.85), 14, Color(0.6, 0.85, 1.0, 0.9)))
	return e

func _build_screens() -> void:
	_build_login()
	_build_menu()
	_build_settings()
	_build_maker()
	_build_story()

# ----- login: username and password only (no email) -----
func _build_login() -> void:
	var d := _center_card(Color(0.03, 0.05, 0.10, 0.30), 1.0)
	login_screen = d[0]
	var v: VBoxContainer = d[1]
	_screen_label(v, "Another World", 44)
	_screen_label(v, "Log in or make an account", 20)
	login_user = _mk_input("Username", false)
	login_user.max_length = 16
	v.add_child(login_user)
	login_pass = _mk_input("Password", true)
	login_pass.max_length = 32
	v.add_child(login_pass)
	login_msg = _screen_label(v, "", 18)
	login_msg.custom_minimum_size = Vector2(420, 26)
	login_msg.add_theme_color_override("font_color", Color(1.0, 0.82, 0.55))
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	v.add_child(hb)
	var b_login := _big_btn("Log in")
	b_login.custom_minimum_size = Vector2(190, 60)
	hb.add_child(b_login)
	var b_new := _big_btn("Create account")
	b_new.custom_minimum_size = Vector2(230, 60)
	hb.add_child(b_new)
	_screen_label(v, "Accounts are saved on this device only. No email needed.", 15)
	b_login.pressed.connect(func(): login_submitted.emit(login_user.text.strip_edges(), login_pass.text, false))
	b_new.pressed.connect(func(): login_submitted.emit(login_user.text.strip_edges(), login_pass.text, true))
	login_pass.text_submitted.connect(func(): login_submitted.emit(login_user.text.strip_edges(), login_pass.text, false))
	login_screen.visible = false

# ----- main menu: Play + Settings -----
func _build_menu() -> void:
	var d := _center_card(Color(0.03, 0.05, 0.10, 0.30), 1.0)
	menu_screen = d[0]
	var v: VBoxContainer = d[1]
	_screen_label(v, "Another World", 46)
	menu_welcome = _screen_label(v, "", 22)
	menu_welcome.custom_minimum_size = Vector2(360, 30)
	var b_play := _big_btn("Play")
	b_play.custom_minimum_size = Vector2(260, 70)
	v.add_child(b_play)
	var b_set := _big_btn("Settings")
	b_set.custom_minimum_size = Vector2(260, 60)
	b_set.add_theme_font_size_override("font_size", 24)
	b_set.add_theme_stylebox_override("normal", _style(Color(0.10, 0.14, 0.24, 0.9), 18, Color(1, 1, 1, 0.45)))
	v.add_child(b_set)
	var b_out := _mk_btn("Log out", Vector2(150, 44), 18)
	b_out.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b_out)
	b_play.pressed.connect(func(): play_pressed.emit())
	b_set.pressed.connect(func(): settings_pressed.emit())
	b_out.pressed.connect(func(): logout_pressed.emit())
	menu_screen.visible = false

# ----- settings -----
func _build_settings() -> void:
	var d := _center_card(Color(0.03, 0.05, 0.10, 0.30), 1.0)
	settings_screen = d[0]
	var v: VBoxContainer = d[1]
	_screen_label(v, "Settings", 40)
	var row1 := HBoxContainer.new()
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	row1.add_theme_constant_override("separation", 14)
	v.add_child(row1)
	var l1 := _text_label("Look speed", 20, 0)
	l1.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	row1.add_child(l1)
	sens_slider = HSlider.new()
	sens_slider.min_value = 0.4
	sens_slider.max_value = 2.0
	sens_slider.step = 0.1
	sens_slider.value = 1.0
	sens_slider.custom_minimum_size = Vector2(230, 44)
	sens_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row1.add_child(sens_slider)
	sens_value = _text_label("1.0", 20, 0)
	sens_value.custom_minimum_size = Vector2(56, 0)
	sens_value.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	row1.add_child(sens_value)
	sens_slider.value_changed.connect(func(val: float):
		sens_value.text = "%.1f" % val
		sens_changed.emit(val))

	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 14)
	v.add_child(row2)
	var l2 := _text_label("Show tester buttons", 20, 0)
	l2.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	row2.add_child(l2)
	chk_buttons = CheckButton.new()
	chk_buttons.focus_mode = Control.FOCUS_NONE
	chk_buttons.button_pressed = true
	row2.add_child(chk_buttons)
	chk_buttons.toggled.connect(func(on: bool): show_buttons_changed.emit(on))

	var row3 := HBoxContainer.new()
	row3.alignment = BoxContainer.ALIGNMENT_CENTER
	row3.add_theme_constant_override("separation", 14)
	v.add_child(row3)
	var l3 := _text_label("Full screen", 20, 0)
	l3.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	row3.add_child(l3)
	chk_fullscreen = CheckButton.new()
	chk_fullscreen.focus_mode = Control.FOCUS_NONE
	row3.add_child(chk_fullscreen)
	chk_fullscreen.toggled.connect(func(on: bool): fullscreen_changed.emit(on))

	var b_back := _big_btn("Back")
	b_back.custom_minimum_size = Vector2(220, 56)
	v.add_child(b_back)
	b_back.pressed.connect(func(): settings_back.emit())
	settings_screen.visible = false

# ----- character maker (Mazat model shows on the left) -----
func _build_maker() -> void:
	var ts := Control.new()
	ts.set_anchors_preset(Control.PRESET_FULL_RECT)
	ts.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(ts)
	maker_screen = ts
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
	_screen_label(tv, "Make your character", 32)
	_maker_row(tv, "Body", "female", "text")
	_maker_row(tv, "Hairstyle", "hair", "text")
	_maker_row(tv, "Hair color", "hair_color", "color")
	_maker_row(tv, "Eye color", "eye_color", "color")
	_maker_row(tv, "Skin", "skin", "color")
	_maker_row(tv, "Outfit", "outfit", "text")
	_maker_row(tv, "Height", "height", "text")
	var start_btn := _big_btn("Go to the city")
	start_btn.custom_minimum_size = Vector2(240, 56)
	start_btn.add_theme_font_size_override("font_size", 26)
	tv.add_child(start_btn)
	start_btn.pressed.connect(func(): start_pressed.emit())
	_screen_label(tv, "All clothes are open for now.", 15)
	_refresh_maker()
	maker_screen.visible = false

# ----- death / rebirth cards -----
func _build_story() -> void:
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
	name_l.add_theme_font_size_override("font_size", 19)
	name_l.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(name_l)
	var prev := _mk_btn("<", Vector2(52, 40), 22)
	row.add_child(prev)
	var mid := CenterContainer.new()
	mid.custom_minimum_size = Vector2(190, 40)
	row.add_child(mid)
	var next := _mk_btn(">", Vector2(52, 40), 22)
	row.add_child(next)
	vb.add_child(row)
	var entry := {"key": key, "kind": kind, "frame": null, "label": null}
	if kind == "color":
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(44, 28)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid.add_child(sw)
		entry["frame"] = sw
	var val := Label.new()
	val.add_theme_font_size_override("font_size", 19)
	val.add_theme_color_override("font_color", Color.WHITE)
	mid.add_child(val)
	entry["label"] = val
	_maker_rows.append(entry)
	prev.pressed.connect(func(): _step_look(key, -1))
	next.pressed.connect(func(): _step_look(key, 1))

func _count(key: String) -> int:
	match key:
		"hair": return HAIR_NAMES[0].size()
		"hair_color": return HAIR_COLOR_NAMES.size()
		"eye_color": return EYE_COLOR_NAMES.size()
		"skin": return SKIN_NAMES.size()
		"outfit": return OUTFIT_NAMES[0].size()
		"height": return HEIGHT_NAMES.size()
	return 2

func _step_look(key: String, d: int) -> void:
	if key == "female":
		look["female"] = not look["female"]
	else:
		look[key] = posmod(int(look[key]) + d, _count(key))
	_refresh_maker()
	look_changed.emit()

# Put a saved look into the maker. Unknown keys keep their old value.
func set_look(d: Dictionary) -> void:
	for k in d.keys():
		if not look.has(k):
			continue
		if k == "female":
			look[k] = bool(d[k])
		else:
			look[k] = clampi(int(d[k]), 0, _count(k) - 1)
	_refresh_maker()

func _refresh_maker() -> void:
	var fi := 0 if look["female"] else 1
	for e in _maker_rows:
		var key: String = e["key"]
		if e["kind"] == "color":
			var sw: ColorRect = e["frame"]
			match key:
				"skin": sw.color = W.col(SKIN_COLORS[int(look["skin"])])
				"hair_color": sw.color = W.col(HAIR_COLORS[int(look["hair_color"])])
				"eye_color": sw.color = W.col(EYE_COLORS[int(look["eye_color"])])
		var l: Label = e["label"]
		match key:
			"female": l.text = "Girl" if look["female"] else "Boy"
			"hair": l.text = HAIR_NAMES[fi][int(look["hair"])]
			"hair_color": l.text = HAIR_COLOR_NAMES[int(look["hair_color"])]
			"eye_color": l.text = EYE_COLOR_NAMES[int(look["eye_color"])]
			"skin": l.text = SKIN_NAMES[int(look["skin"])]
			"outfit": l.text = OUTFIT_NAMES[fi][int(look["outfit"])]
			"height": l.text = HEIGHT_NAMES[int(look["height"])]

# ---------------- API for main ----------------

func set_login_msg(text: String) -> void:
	login_msg.text = text

func set_welcome(text: String) -> void:
	menu_welcome.text = text

func set_settings_view(d: Dictionary) -> void:
	sens_slider.set_value_no_signal(float(d["sensitivity"]))
	sens_value.text = "%.1f" % float(d["sensitivity"])
	chk_buttons.set_pressed_no_signal(bool(d["show_buttons"]))
	chk_fullscreen.set_pressed_no_signal(bool(d["fullscreen"]))

func hide_all_screens() -> void:
	login_screen.visible = false
	menu_screen.visible = false
	settings_screen.visible = false
	maker_screen.visible = false
	death_screen.visible = false
	rebirth_screen.visible = false
	btn_rebirth.visible = false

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

func set_game_settings_visible(v: bool) -> void:
	btn_game_settings.visible = v
