class_name DeveloperHud
extends Control
# Always-visible Developer Mode button on the normal gameplay screen (top-left, under
# the health bar). It is shown only for the authorized developer account
# (DeveloperMode.is_authorized). Tapping the button turns Developer Mode on and opens
# the World Editor in the live world; tapping it again closes the editor and returns
# to normal gameplay. Drawn in code and handled by hand for touch and mouse, like
# SettingsMenu and TouchControls.
# While the settings menu is open the button is blocked (same rule as the game input).

const MOUSE_ID := 100000
const BTN_RECT := Rect2(16.0, 112.0, 240.0, 52.0)

var editor: WorldEditor
var settings_menu: SettingsMenu
var built := false
var authorized := false
var available := false			# true on the island (the editable world)
var blocked := false
var _hover := false
var _sb_btn: StyleBoxFlat
var _sb_on: StyleBoxFlat

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_styles()

func _build_styles() -> void:
	if _sb_btn != null:
		return
	_sb_btn = StyleBoxFlat.new()
	_sb_btn.bg_color = Color(0.16, 0.34, 0.22, 0.90)
	_sb_btn.border_color = Color(0.62, 0.95, 0.62, 0.95)
	_sb_btn.set_border_width_all(3)
	_sb_btn.set_corner_radius_all(14)
	_sb_on = StyleBoxFlat.new()
	_sb_on.bg_color = Color(0.95, 0.78, 0.36, 0.92)
	_sb_on.border_color = Color(1, 0.95, 0.75, 0.98)
	_sb_on.set_border_width_all(3)
	_sb_on.set_corner_radius_all(14)

# Connect the button to the editor and the settings menu. Reads the authorization now.
func setup(p_editor: WorldEditor, p_settings: SettingsMenu) -> void:
	editor = p_editor
	settings_menu = p_settings
	_build_styles()
	built = true
	refresh_authorization()

# Re-check the developer authorization (also used by tests after changing the account).
func refresh_authorization() -> bool:
	authorized = DeveloperMode.is_authorized()
	visible = authorized and available
	queue_redraw()
	return authorized

func set_available(want: bool) -> void:
	available = want
	visible = authorized and available
	queue_redraw()

func set_blocked(want: bool) -> void:
	if blocked == want:
		return
	blocked = want
	_hover = false
	queue_redraw()

func button_rect() -> Rect2:
	return BTN_RECT

func toggle() -> void:
	if editor == null:
		return
	if editor.active:
		editor.exit_editor()
	else:
		editor.enter_editor()

func _input(event: InputEvent) -> void:
	if not built or not visible or not is_visible_in_tree() or blocked:
		return
	if editor == null or not authorized:
		return
	var pos := Vector2.ZERO
	var press := false
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if not t.pressed:
			return
		pos = t.position
		press = true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		pos = mb.position
		press = true
	elif event is InputEventMouseMotion:
		# Only used when the editor overlay is NOT active: then the button is the only
		# thing that takes input here, so hover is cheap.
		var mm := event as InputEventMouseMotion
		var h := BTN_RECT.has_point(mm.position)
		if h != _hover:
			_hover = h
			queue_redraw()
		return
	if not press:
		return
	if not BTN_RECT.has_point(pos):
		return
	toggle()
	if get_viewport() != null:
		get_viewport().set_input_as_handled()

func _draw() -> void:
	if not authorized or not available:
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var active := editor != null and editor.active
	var on := active or _hover
	var r := BTN_RECT
	draw_style_box(_sb_on if on else _sb_btn, r)
	var col := Color(0.12, 0.09, 0.05) if on else Color(1, 1, 1, 0.96)
	var txt := "EXIT DEV MODE" if active else "DEVELOPER MODE"
	if blocked:
		col.a *= 0.55
	var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
	draw_string(font, Vector2(r.position.x + (r.size.x - ts.x) * 0.5, r.position.y + r.size.y * 0.5 + 18 * 0.36),
		txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
	if active:
		# Small bright dot: Developer Mode is on.
		draw_circle(Vector2(r.position.x + 18.0, r.position.y + r.size.y * 0.5), 6.0, Color(0.10, 0.22, 0.10))
