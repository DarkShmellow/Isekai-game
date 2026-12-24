extends Node3D
# Another World - main game flow. Builds the world in code and runs the state machine.

enum S { LOGIN, MENU, SETTINGS, MAKER, CITY, CUTSCENE, REBIRTH, VILLAGE }

const DAY_LENGTH := 300.0  # seconds for one full day at normal speed
const YEAR_SECONDS := 25.0

var state: int = S.LOGIN
var camera: Camera3D
var shape_root: Node3D
var sun: DirectionalLight3D
var env: Environment

var city: City
var village: Village
var house: House
var showcase: Showcase
var rng: RandomNumberGenerator
var people: Array = []
var father: Npc.Person
var mother: Npc.Person
var player: Player
var ui: GameUI
var preview: MazatCharacter
var user := ""
var settings := {"sensitivity": 1.0, "show_buttons": true, "fullscreen": false}

# game state
var day := 1
var day_time := 8.5
var age_mult := 1
var freeze := false
var debug_on := false
var game_time := 0.0
var _settings_return := -1  # state to go back to after the in-game settings card
var player_female := false

# cutscene state
var hit_done := false
var hit_t := 0.0
var hit_x := 0.0
var death_lines := 0

# baby / mom state
var mom_state := "carry"
var hold_end := 14.0
var crying := false
var put_down_at_bed := false
var cry_text_t := 0.0
var mom_path: Array = []
var mom_path_i := 0
var mom_goal_key := ""

# touch jump button
var _touch_jump := false

# debug view
var _debug_root: Node3D
var _debug_labels: Array = []
var _debug_mesh: ImmediateMesh
var _debug_mi: MeshInstance3D
var _debug_timer := 0.0

func _ready() -> void:
	# ----- lighting and sky -----
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = W.col(0x8fc7ef)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.66
	# Filmic tonemapping keeps bright walls and skin from clipping to white (Linear is the default).
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 28, 0)
	sun.light_energy = 1.65
	sun.shadow_enabled = false
	add_child(sun)

	camera = Camera3D.new()
	camera.fov = 60.0
	camera.near = 0.08
	camera.far = 500.0
	camera.current = true
	add_child(camera)

	# ----- world -----
	city = City.new()
	add_child(city.group)
	village = Village.new()
	add_child(village.group)
	village.group.visible = false
	house = village.house

	rng = W.rng(20261220)
	var built := Npc.build_people(village, rng)
	people = built["people"]
	father = built["father"]
	mother = built["mother"]

	# the pack showcase: it sits north of the village, outside it
	showcase = Showcase.new()
	add_child(showcase.group)
	showcase.group.visible = false

	var student_rig := Human.new({"hair": 0x2b1d1a, "shirt": 0xf2f2f2, "pants": 0x2b3a66, "scale": 0.95})
	add_child(student_rig.root)
	player = Player.new(student_rig)
	player.rig.root.visible = false  # hidden in the menus and the maker; shown by the game loop
	player.pos = Vector3(-18, 0, -6.2)
	player.yaw = PI / 2.0
	player.cam_yaw = -PI / 2.0
	player.cam_pitch = 0.2

	_build_debug_view()

	# ----- interface -----
	ui = GameUI.new()
	add_child(ui)
	ui.login_submitted.connect(_on_login)
	ui.play_pressed.connect(_show_maker)
	ui.settings_pressed.connect(_show_settings)
	ui.logout_pressed.connect(_on_logout)
	ui.settings_back.connect(_on_settings_back)
	ui.game_settings_pressed.connect(_open_game_settings)
	ui.zoom_in_pressed.connect(func(): _zoom_by(-0.15))
	ui.zoom_out_pressed.connect(func(): _zoom_by(0.15))
	ui.sens_changed.connect(_on_sens_changed)
	ui.show_buttons_changed.connect(_on_show_buttons)
	ui.fullscreen_changed.connect(_on_fullscreen)
	ui.start_pressed.connect(_start_city)
	ui.look_changed.connect(_on_look_changed)
	ui.rebirth_pressed.connect(_on_rebirth)
	ui.wake_pressed.connect(_enter_village)
	ui.debug_pressed.connect(_toggle_debug)
	ui.view_pressed.connect(_toggle_view)
	ui.age_pressed.connect(_toggle_age)
	ui.fly_pressed.connect(_toggle_fly)
	ui.freeze_pressed.connect(_toggle_freeze)
	ui.skip_pressed.connect(_skip_time)
	ui.rewind_pressed.connect(_rewind_year)
	ui.cry_pressed.connect(_cry)
	ui.sneak_pressed.connect(_toggle_sneak)
	ui.crawl_pressed.connect(_toggle_crawl)
	ui.use_pressed.connect(_interact)
	ui.jump_down.connect(func(): _touch_jump = true)
	ui.jump_up.connect(func(): _touch_jump = false)

	settings = Profile.load_settings()
	ui.set_settings_view(settings)
	_apply_settings()
	_show_login()

func _build_debug_view() -> void:
	_debug_root = Node3D.new()
	add_child(_debug_root)
	_debug_mesh = ImmediateMesh.new()
	_debug_mi = MeshInstance3D.new()
	_debug_mi.mesh = _debug_mesh
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.vertex_color_use_as_albedo = true
	dm.no_depth_test = true
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_debug_mi.material_override = dm
	_debug_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debug_root.add_child(_debug_mi)
	for i in range(people.size() + 1):
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.pixel_size = 0.0034
		l.font_size = 34
		l.outline_size = 12
		l.modulate = Color(1, 1, 1)
		l.outline_modulate = Color(0, 0, 0, 0.9)
		l.visible = false
		_debug_root.add_child(l)
		_debug_labels.append(l)
	_debug_root.visible = false

# ---------------- input ----------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).physical_keycode:
			KEY_E:
				_interact()
			KEY_V:
				if state == S.VILLAGE or state == S.CITY:
					_toggle_view()
			KEY_C:
				_toggle_sneak()
			KEY_X:
				_toggle_crawl()
			KEY_B:
				if state == S.VILLAGE:
					_toggle_debug()
			KEY_ESCAPE:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if ui.stick.owns_touch(sd.index):
			return
		_look(sd.relative.x, sd.relative.y, 0.006)
	elif event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mm := event as InputEventMouseMotion
			_look(mm.relative.x, mm.relative.y, 0.0026)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not ui.touch_active:
			if (state == S.CITY or state == S.VILLAGE) and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			if state == S.CITY or state == S.VILLAGE:
				_zoom_by(-0.15)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if state == S.CITY or state == S.VILLAGE:
				_zoom_by(0.15)

func _keys() -> Dictionary:
	var w := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var s := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var a := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var d := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var shift := Input.is_physical_key_pressed(KEY_SHIFT)
	if ui.touch_active and ui.stick.value.length() > 0.15:
		var v := ui.stick.value
		w = v.y < -0.35
		s = v.y > 0.35
		a = v.x < -0.35
		d = v.x > 0.35
		if v.length() > 0.93:
			shift = true
	return {
		"w": w, "a": a, "s": s, "d": d,
		"shift": shift,
		"space": Input.is_physical_key_pressed(KEY_SPACE) or _touch_jump,
	}

func _look(dx: float, dy: float, k: float) -> void:
	if state != S.CITY and state != S.VILLAGE:
		return
	var k2 := k * float(settings["sensitivity"])
	player.cam_yaw -= dx * k2
	player.cam_pitch += dy * k2 * 0.85
	player.cam_pitch = clampf(player.cam_pitch, -0.4, 1.15)

func _zoom_by(d: float) -> void:
	player.cam_zoom = clampf(player.cam_zoom + d, 0.45, 2.6)

func _can_act() -> bool:
	return state == S.VILLAGE or state == S.CITY

func _toggle_sneak() -> void:
	if not _can_act() or player.held:
		return
	if state == S.VILLAGE and player.age < 3.0:
		return
	player.sneak = not player.sneak
	if player.sneak:
		player.crawl = false
		if player.fly:
			player.fly = false
			ui.set_fly_on(false)

func _toggle_crawl() -> void:
	if not _can_act() or player.held or player.stage() == "baby":
		return
	player.crawl = not player.crawl
	if player.crawl:
		player.sneak = false
		if player.fly:
			player.fly = false
			ui.set_fly_on(false)

func _toggle_view() -> void:
	player.first_person = not player.first_person
	ui.set_view_text(player.first_person)

func _toggle_debug() -> void:
	debug_on = not debug_on
	ui.set_debug_on(debug_on)

func _toggle_age() -> void:
	age_mult = 10 if age_mult == 1 else 1
	ui.set_age_on(age_mult == 10)

func _toggle_fly() -> void:
	player.fly = not player.fly
	ui.set_fly_on(player.fly)
	if player.fly:
		player.vy = 0.0
		player.sneak = false
		player.crawl = false

func _toggle_freeze() -> void:
	freeze = not freeze
	ui.set_freeze_on(freeze)

func _skip_time() -> void:
	if state == S.VILLAGE:
		day_time += 3.0
		if day_time >= 24.0:
			day_time -= 24.0
			day += 1

func _rewind_year() -> void:
	if state == S.VILLAGE:
		player.age = maxf(0.0, player.age - 1.0)

# ---------------- screens ----------------

func _hide_screens() -> void:
	ui.hide_all_screens()

func _hide_hud() -> void:
	ui.hud_info.visible = false
	ui.hint_label.visible = false
	ui.click_note.visible = false
	ui.cry_label.visible = false

# City street behind the login, menu and settings cards.
func _show_backdrop_city() -> void:
	city.group.visible = true
	village.group.visible = false
	showcase.group.visible = false
	camera.position = Vector3(-24.5, 3.2, -7.4)
	camera.look_at(Vector3(-2.0, 1.5, 0.5), Vector3.UP)

func _free_preview() -> void:
	if preview != null:
		if preview.get_parent() != null:
			preview.get_parent().remove_child(preview)
		preview.queue_free()
		preview = null

# ---------------- login, menu and settings ----------------

func _show_login() -> void:
	state = S.LOGIN
	ui.hide_all_screens()
	_hide_hud()
	_free_preview()
	ui.login_screen.visible = true
	ui.login_user.text = ""
	ui.login_pass.text = ""
	ui.set_login_msg("")
	_show_backdrop_city()

func _on_login(user_name: String, pw: String, create: bool) -> void:
	var err := ""
	if create:
		err = Profile.create_account(user_name, pw)
	else:
		err = Profile.login(user_name, pw)
	if err != "":
		ui.set_login_msg(err)
		return
	user = user_name
	ui.set_login_msg("")
	ui.login_pass.text = ""
	_show_menu()

func _on_logout() -> void:
	user = ""
	_show_login()

func _show_menu() -> void:
	state = S.MENU
	ui.hide_all_screens()
	_hide_hud()
	_free_preview()
	ui.set_welcome("Hello, %s!" % user)
	ui.menu_screen.visible = true
	_show_backdrop_city()

func _show_settings() -> void:
	_settings_return = -1
	state = S.SETTINGS
	ui.hide_all_screens()
	ui.set_settings_view(settings)
	ui.settings_screen.visible = true
	_show_backdrop_city()

# Open the settings card over the running game and come back to it after Back.
func _open_game_settings() -> void:
	if state != S.CITY and state != S.VILLAGE:
		return
	_settings_return = state
	state = S.SETTINGS
	ui.set_settings_view(settings)
	ui.settings_screen.visible = true

func _on_settings_back() -> void:
	if _settings_return >= 0:
		state = _settings_return
		_settings_return = -1
		ui.hide_all_screens()
	else:
		_show_menu()

func _apply_settings() -> void:
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if bool(settings["fullscreen"]) else DisplayServer.WINDOW_MODE_WINDOWED)

func _on_sens_changed(v: float) -> void:
	settings["sensitivity"] = v
	Profile.save_settings(settings)

func _on_show_buttons(on: bool) -> void:
	settings["show_buttons"] = on
	_apply_settings()
	Profile.save_settings(settings)

func _on_fullscreen(on: bool) -> void:
	settings["fullscreen"] = on
	_apply_settings()
	Profile.save_settings(settings)

# Character maker: the player picks the look before the city.
func _show_maker() -> void:
	state = S.MAKER
	ui.hide_all_screens()
	_hide_hud()
	city.group.visible = false
	village.group.visible = false
	showcase.group.visible = false
	var saved: Dictionary = Profile.load_look(user)
	if not saved.is_empty():
		ui.set_look(saved)
	ui.maker_screen.visible = true
	_rebuild_preview()
	camera.position = Vector3(1.07, 1.0, 2.6)
	camera.look_at(Vector3(1.07, 0.9, 0.0), Vector3.UP)

func _player_look() -> Dictionary:
	var l: Dictionary = ui.look
	return {
		"female": bool(l["female"]),
		"hair": int(l["hair"]),
		"hair_color": int(l["hair_color"]),
		"eye_color": int(l["eye_color"]),
		"skin": int(l["skin"]),
		"outfit": int(l["outfit"]),
	}

func _height_mult() -> float:
	return GameUI.HEIGHT_SCALE[int(ui.look["height"])]

func _rebuild_preview() -> void:
	_free_preview()
	var opts := _player_look()
	opts["scale"] = _height_mult()
	preview = MazatCharacter.new(opts)
	add_child(preview)
	preview.position = Vector3.ZERO

func _on_look_changed() -> void:
	_rebuild_preview()

func _start_city() -> void:
	state = S.CITY
	_hide_screens()
	_hide_hud()
	_hide_preview_for_game()
	_swap_player_rig(_player_look())
	player.height_mult = _height_mult()
	player_female = ui.look["female"]
	ui.hud_info.visible = true
	ui.hint_label.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	city.group.visible = true
	village.group.visible = false
	showcase.group.visible = false
	city.reset_truck()
	player.village = false
	player.age = 0.0
	player.held = false
	player.fly = false
	player.sneak = false
	player.crawl = false
	player.first_person = false
	player.control_enabled = true
	player.vy = 0.0
	player.pos = Vector3(-18, 0, -6.2)
	player.yaw = PI / 2.0
	player.cam_yaw = -PI / 2.0
	player.cam_pitch = 0.2
	day_time = 9.0
	ui.set_view_text(false)

func _start_cutscene() -> void:
	state = S.CUTSCENE
	player.control_enabled = false
	hit_done = false
	hit_t = 0.0
	death_lines = 0
	hit_x = player.pos.x - 0.6
	city.start_truck(player.pos.x - 24.0)
	ui.death_screen.visible = false
	ui.death_text.text = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _hide_preview_for_game() -> void:
	_free_preview()
	Profile.save_look(user, ui.look.duplicate())

func _swap_player_rig(opts: Dictionary) -> void:
	var old_root: Node = player.rig.root
	if old_root.get_parent() != null:
		old_root.get_parent().remove_child(old_root)
	old_root.queue_free()
	var rig := MazatCharacter.new(opts)
	add_child(rig)
	player.set_rig(rig)

func _on_rebirth() -> void:
	ui.death_screen.visible = false
	ui.rebirth_screen.visible = true
	state = S.REBIRTH
	player_female = ui.look["female"]
	var farm: bool = father.job == "farmer"
	var kind := "girl" if player_female else "boy"
	var fam := "farmer's" if farm else "villager's"
	ui.rebirth_text.text = "You open your eyes in Elden Village.\nYou are a newborn %s in a %s family.\nFather: %s (%s). Mother: %s.\n(City and prince lives come later.)" % [kind, fam, father.name, father.job, mother.name]

func _enter_village() -> void:
	state = S.VILLAGE
	_hide_screens()
	ui.set_click_note(true)
	city.group.visible = false
	village.group.visible = true
	showcase.group.visible = true

	var rig := MazatCharacter.new(_player_look())
	add_child(rig)
	player.set_rig(rig)
	player.height_mult = _height_mult()

	player.village = true
	player.age = 0.0
	player.held = true
	player.fly = false
	player.sneak = false
	player.crawl = false
	player.control_enabled = true
	player.first_person = false
	player.vy = 0.0
	ui.set_view_text(false)

	day = 1
	day_time = 8.0
	age_mult = 1
	freeze = false
	debug_on = false
	player_female = ui.look["female"]
	ui.set_debug_on(false)
	ui.set_age_on(false)
	ui.set_fly_on(false)
	ui.set_freeze_on(false)

	mom_state = "carry"
	hold_end = 14.0
	put_down_at_bed = false
	crying = false
	cry_text_t = 0.0
	mom_path = []
	mom_path_i = 0
	mom_goal_key = ""
	mother.busy = true
	mother.in_interior = false
	mother.rig.root.visible = true
	mother.pos = house.mom_start
	mother.facing = 0.0
	player.pos = Vector3(mother.pos.x, 1.0, mother.pos.z + 0.3)
	player.yaw = 0.3
	player.cam_yaw = 0.0
	player.cam_pitch = 0.2
	house.set_door(false)

# ---------------- door, mother and child ----------------

func _interact() -> void:
	if not _can_act():
		return
	if state != S.VILLAGE or player.held:
		return
	# E opens and closes the house door when the player stands near it
	var dx := player.pos.x - house.door_pos.x
	var dz := player.pos.z - house.door_pos.z
	if sqrt(dx * dx + dz * dz) < 1.9:
		house.toggle_door()

func _cry() -> void:
	if state != S.VILLAGE or player.held:
		return
	mom_state = "toCry"
	mom_goal_key = ""
	crying = true
	cry_text_t = 1.6
	put_down_at_bed = false

# Build a walk route for the mother. Routes go through the door when she goes inside or outside.
func _set_mom_goal(key: String, tx: float, tz: float) -> void:
	if mom_goal_key == key:
		return
	mom_goal_key = key
	var pts: Array = []
	var from_in: bool = house.is_inside(mother.pos)
	var to_in: bool = house.is_inside(Vector3(tx, 0, tz))
	if from_in and not to_in:
		pts.append(Vector3(0, 0, house.inside_door.z))
		pts.append(Vector3(0, 0, house.outside_door.z))
	elif not from_in and to_in:
		pts.append(Vector3(0, 0, house.outside_door.z))
		pts.append(Vector3(0, 0, house.inside_door.z))
	pts.append(Vector3(tx, 0, tz))
	mom_path = pts
	mom_path_i = 0

func _advance_mom(dt: float, speed: float) -> Dictionary:
	var budget := speed * dt
	var moving := false
	while budget > 1e-5 and mom_path_i < mom_path.size():
		var w: Vector3 = mom_path[mom_path_i]
		var dx: float = w.x - mother.pos.x
		var dz: float = w.z - mother.pos.z
		var d := sqrt(dx * dx + dz * dz)
		if d < 0.05:
			mom_path_i += 1
			continue
		mother.facing = atan2(dx, dz)
		moving = true
		if d <= budget:
			mother.pos.x = w.x
			mother.pos.z = w.z
			budget -= d
			mom_path_i += 1
		else:
			mother.pos.x += (dx / d) * budget
			mother.pos.z += (dz / d) * budget
			budget = 0.0
	# she opens the door herself when she walks through it
	if moving and not house.door_open:
		var ddx: float = mother.pos.x - house.door_pos.x
		var ddz: float = mother.pos.z - house.door_pos.z
		if sqrt(ddx * ddx + ddz * ddz) < 1.2:
			house.set_door(true)
	return {"moving": moving, "arrived": mom_path_i >= mom_path.size()}

func _near(tx: float, tz: float, r: float) -> bool:
	var dx := player.pos.x - tx
	var dz := player.pos.z - tz
	return sqrt(dx * dx + dz * dz) < r

func _hold_player() -> void:
	var fx := sin(mother.facing)
	var fz := cos(mother.facing)
	player.pos = Vector3(mother.pos.x + fx * 0.32, 1.0, mother.pos.z + fz * 0.32)
	player.yaw = mother.facing + 0.3

func _update_mom(dt: float) -> void:
	var mrig = mother.rig
	var moving := false
	var player_in: bool = house.is_inside(player.pos)
	var age_ok: bool = player.age >= 1.0 and player.age < 3.0

	match mom_state:
		"carry":
			_hold_player()
			hold_end -= dt
			if hold_end <= 0.0:
				player.held = false
				player.vy = 0.0
				var fx := sin(mother.facing)
				var fz := cos(mother.facing)
				if put_down_at_bed:
					player.pos = house.bed_side
					player.pos.y = 0.0
					player.yaw = -PI / 2.0
					put_down_at_bed = false
				else:
					player.pos = Vector3(mother.pos.x + fx * 1.05, 0.0, mother.pos.z + fz * 1.05)
					player.yaw = 0.0
				mom_state = "home"
				mom_goal_key = ""
				crying = false
				cry_text_t = 0.0
		"chase":
			if player.held or not age_ok or player_in:
				mom_state = "home"
				mom_goal_key = ""
			else:
				_set_mom_goal("chase", player.pos.x, player.pos.z)
				if mom_path.size() > 0:
					mom_path[mom_path.size() - 1] = Vector3(player.pos.x, 0, player.pos.z)
				var res := _advance_mom(dt, 3.4)
				moving = res["moving"]
				if _near(mother.pos.x, mother.pos.z, 1.0):
					# caught: pick the child up and carry them back to bed
					player.held = true
					player.fly = false
					player.sneak = false
					player.crawl = false
					player.vy = 0.0
					mom_state = "carryHome"
					mom_goal_key = ""
					crying = false
					cry_text_t = 0.0
		"carryHome":
			_hold_player()
			_set_mom_goal("bed", house.bed_approach.x, house.bed_approach.z)
			var res2 := _advance_mom(dt, 3.0)
			moving = res2["moving"]
			if res2["arrived"]:
				player.held = false
				player.pos = house.bed_side
				player.pos.y = 0.0
				player.yaw = -PI / 2.0
				mom_state = "home"
				mom_goal_key = ""
		"toCry":
			if player.held:
				mom_state = "carry"
			else:
				_set_mom_goal("cry", player.pos.x, player.pos.z)
				if mom_path.size() > 0:
					mom_path[mom_path.size() - 1] = Vector3(player.pos.x, 0, player.pos.z)
				var res3 := _advance_mom(dt, 3.4)
				moving = res3["moving"]
				if _near(mother.pos.x, mother.pos.z, 0.95):
					player.held = true
					player.vy = 0.0
					hold_end = 5.0
					put_down_at_bed = false
					mom_state = "carry"
					mom_goal_key = ""
					crying = false
					cry_text_t = 0.0
		_:
			# 'home': she stays in the house. If the child is small and goes outside, she goes after them.
			if not player.held and age_ok and not player_in:
				mom_state = "chase"
				mom_goal_key = ""
			else:
				# she walks to her own spot in the house. If she is outside, the route goes back through the door.
				var mother_in: bool = house.is_inside(mother.pos)
				var far_home := mom_goal_key != "home" and Vector2(mother.pos.x - house.mom_home.x, mother.pos.z - house.mom_home.z).length() > 0.2
				if not mother_in or far_home:
					_set_mom_goal("home", house.mom_home.x, house.mom_home.z)
				if mom_goal_key == "home" and mom_path_i < mom_path.size():
					var res4 := _advance_mom(dt, 2.4)
					moving = res4["moving"]
				if not moving and player_in and not player.held:
					mother.facing = atan2(player.pos.x - mother.pos.x, player.pos.z - mother.pos.z)

	mrig.root.position = mother.pos
	mrig.root.rotation.y = mother.facing
	mrig.mode = "carry" if (mom_state == "carry" or mom_state == "carryHome") else ("walk" if moving else "idle")
	mrig.animate(dt, 3.2 if moving else 0.0)

# ---------------- per-frame updates ----------------

func _process(delta: float) -> void:
	var dt := clampf(delta, 0.001, 0.05)
	game_time += dt

	match state:
		S.CITY:
			_update_city(dt)
		S.CUTSCENE:
			_update_cutscene(dt)
		S.VILLAGE:
			_update_village(dt)
		S.REBIRTH:
			player.update_camera(camera)
		S.MAKER:
			if preview != null:
				preview.rotation.y = game_time * 0.6
				preview.mode = "idle"
				preview.animate(dt, 0.0)
		_:
			pass

	ui.set_touch_visible((state == S.CITY or state == S.VILLAGE) and player.control_enabled)
	ui.top_flow.visible = bool(settings["show_buttons"]) and state >= S.CITY
	ui.set_game_settings_visible(state == S.CITY or state == S.VILLAGE)
	_update_lighting()
	_update_hud()
	_update_cry_text(dt)
	_update_debug(dt)

func _update_city(dt: float) -> void:
	player.update(dt, _keys(), city.boxes, [], Callable())
	player.update_camera(camera)
	if player.pos.z > -3.45:
		_start_cutscene()

func _update_cutscene(dt: float) -> void:
	if not hit_done:
		var front := city.update_truck(dt, 24.0)
		if front >= hit_x:
			hit_done = true
			hit_t = 0.0
	else:
		hit_t += dt
		if hit_t < 1.1:
			city.update_truck(dt, 4.0)
			var k := hit_t / 1.1
			player.pos.x += dt * 12.0 * (1.0 - k)
			player.pos.y = sin(k * PI) * 0.85
			player.yaw += dt * 5.0
			player.rig.mode = "idle"
			player.rig.animate(dt, 0.0)
			player.rig.root.position = player.pos
			player.rig.root.rotation.y = player.yaw
		if hit_t > 0.55:
			ui.death_screen.visible = true
		if hit_t > 0.7 and death_lines == 0:
			death_lines = 1
			ui.death_text.text = "A truck hit you on your way to your first day of school."
		if hit_t > 2.0 and death_lines == 1:
			death_lines = 2
			ui.death_text.text = "A truck hit you on your way to your first day of school.\nYour life in Japan ends here."
		if hit_t > 3.4 and death_lines == 2:
			death_lines = 3
			ui.death_text.text = "A truck hit you on your way to your first day of school.\nYour life in Japan ends here.\n\nBut wait... something is pulling you somewhere else..."
			ui.btn_rebirth.visible = true
	player.update_camera(camera)
	if hit_done and hit_t < 0.45:
		camera.position.x += sin(hit_t * 85.0) * 0.09
		camera.position.y += cos(hit_t * 70.0) * 0.07

func _update_village(dt: float) -> void:
	if not freeze:
		day_time += dt * (24.0 / DAY_LENGTH)
		if day_time >= 24.0:
			day_time -= 24.0
			day += 1
		var rate := (1.0 / YEAR_SECONDS) * age_mult * (1.1 if player.held and player.age < 10.0 else 1.0)
		if player.age >= 19.0:
			rate *= 0.02
		player.age += dt * rate
	village.update(dt, game_time)

	var cols: Array = house.colliders()
	cols.append_array(showcase.boxes)
	var circs: Array = village.circles
	circs.append_array(showcase.circles)
	player.update(dt, _keys(), cols, circs, showcase.terrain_height)

	_update_mom(dt)
	Npc.update_people(people, village, day_time, dt, freeze)

	if player.held:
		player.rig.root.position = player.pos
		player.rig.root.rotation.y = player.yaw
	var inside: bool = house.is_inside(player.pos)
	house.update(dt, inside)
	showcase.update(player.pos)
	player.update_camera(camera)

	ui.btn_cry.visible = player.age < 4.5 and not player.held

func _update_lighting() -> void:
	if state == S.SETTINGS and _settings_return >= 0:
		return
	if state == S.CITY or state == S.CUTSCENE or state == S.LOGIN or state == S.MENU or state == S.SETTINGS or state == S.MAKER:
		env.ambient_light_energy = 0.66
		sun.light_energy = 1.65
		env.background_color = W.col(0x8fc7ef)
		return
	if state == S.REBIRTH:
		return
	var hour := day_time
	var day_f := clampf((hour - 6.0) / 1.6, 0.0, 1.0) * clampf((20.0 - hour) / 1.6, 0.0, 1.0)
	env.ambient_light_energy = 0.14 + 0.46 * day_f
	sun.light_energy = 0.05 + 1.55 * day_f
	env.background_color = W.col(0x0c1228).lerp(W.col(0x87c8f0), day_f)

func _update_hud() -> void:
	if state == S.CITY:
		ui.set_toggle_state(player.sneak, player.crawl)
		ui.hud_info.text = "Sakura City, Japan\nFirst day of school"
		ui.hint_label.text = "Stick to walk · Drag to look · Cross the street" if ui.touch_active else "WASD walk · Shift run · C sneak · X crawl · Cross the street"
		ui.set_click_note(true)
		ui.btn_cry.visible = false
		return
	if state != S.VILLAGE:
		ui.btn_cry.visible = false
		if state == S.CUTSCENE or state == S.REBIRTH:
			ui.click_note.visible = false
		return

	var yrs := int(floor(player.age))
	var mos := int(floor((player.age - float(yrs)) * 12.0))
	var hh := int(floor(day_time))
	var mm := int(floor((day_time - float(hh)) * 60.0))
	ui.set_toggle_state(player.sneak and not player.held, player.crawl and not player.held)
	var loc := "Your home" if house.is_inside(player.pos) else "Elden Village"
	var sh_name: String = showcase.place_name(player.pos)
	if sh_name != "":
		loc = sh_name
	var st := player.stage()
	var stage_txt := "in mother's arms" if player.held else ("baby" if st == "baby" else ("crawling" if st == "crawl" else ("child" if st == "kid" else "adult")))
	ui.hud_info.text = "%s — Day %d, %02d:%02d\nAge: %dy %dm (%s)" % [loc, day, hh, mm, yrs, mos, stage_txt]

	var t := ui.touch_active
	var hint := ""
	if player.held:
		hint = "You are in your mother's arms. Drag the screen to look around." if t else "You are in your mother's arms. Move the mouse to look around."
	elif st == "baby":
		hint = "You are a baby. You cannot crawl yet. (Use Age ×10 to grow faster.)"
	elif Vector2(player.pos.x - house.door_pos.x, player.pos.z - house.door_pos.z).length() < 1.9:
		var d := "close" if house.door_open else "open"
		hint = ("Tap E to %s the door" if t else "Press E to %s the door") % d
	elif player.crawling():
		hint = "Stick to crawl · Crawl button to stand up · E at the door" if t else "WASD to crawl · X to stand up · E at the door"
	elif player.sneak:
		hint = "Sneaking: slow steps · Sneak button to stop" if t else "Sneaking: Crouch C to stop · Shift does not run while sneaking"
	else:
		hint = "Stick move · Drag look · Jump, Sneak, Crawl, E" if t else "WASD move · Shift sprint · Space jump · C sneak · X crawl · V view · E door"
	ui.hint_label.text = hint
	ui.set_click_note(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)

func _update_cry_text(dt: float) -> void:
	if cry_text_t > 0.0:
		cry_text_t -= dt
		ui.cry_label.text = "Waaah!"
		var h := 1.8 * player.scale()
		var world := Vector3(player.pos.x, player.pos.y + h + 0.6, player.pos.z)
		var sp := camera.unproject_position(world)
		ui.cry_label.position = sp - Vector2(40, 20)
		ui.cry_label.visible = not camera.is_position_behind(world)
	else:
		ui.cry_label.visible = false

# ---------------- debug view (family lines and labels) ----------------

func _job_label(job: String) -> String:
	if job == "homemaker":
		return "no job"
	if job == "child":
		return "kid"
	return job

func _person_text(p) -> String:
	var lines: Array = ["%s (%d) — %s" % [p.name, p.age, _job_label(p.job)]]
	if p.id == father.id and p.gender == "m":
		lines[0] += " ♂"
	elif p.id == mother.id:
		lines[0] += " ♀"
	if p.spouse >= 0:
		lines.append("married to %s" % people[p.spouse].name)
	elif p.age >= 18:
		lines.append("not married")
	if p.children.size() > 0:
		var names: Array = []
		for cid in p.children:
			names.append("%s (%d)" % [people[cid].name, people[cid].age])
		lines.append("children: " + ", ".join(names))
	return "\n".join(lines)

func _update_debug(dt: float) -> void:
	var enabled: bool = debug_on and state == S.VILLAGE
	_debug_root.visible = enabled
	if not enabled:
		return
	_debug_timer -= dt
	var update_text := _debug_timer <= 0.0
	if update_text:
		_debug_timer = 0.3
		_rebuild_debug_lines()

	for i in range(people.size()):
		var p = people[i]
		var l: Label3D = _debug_labels[i]
		if p.in_interior:
			l.visible = false
			continue
		if update_text:
			l.text = _person_text(p)
		var sc: float = p.rig.root.scale.x
		var base: Vector3 = p.rig.root.position
		l.position = Vector3(base.x, base.y + 1.95 * sc + 0.15, base.z)
		l.visible = true

	var you: Label3D = _debug_labels[people.size()]
	if update_text:
		var yrs := int(floor(player.age))
		var mos := int(floor((player.age - float(yrs)) * 12.0))
		you.text = "YOU — %dy %dm (%s)\nchild of %s & %s" % [yrs, mos, player.stage(), father.name, mother.name]
	var psc := player.scale()
	you.position = Vector3(player.pos.x, player.pos.y + 1.95 * psc + 0.2, player.pos.z)
	you.visible = true

func _rebuild_debug_lines() -> void:
	_debug_mesh.clear_surfaces()
	if _debug_mesh.get_surface_count() == 0:
		pass
	_debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var head_y := func(p) -> float:
		return p.rig.root.position.y + 1.95 * p.rig.root.scale.x + 0.1
	var pos_of := func(p) -> Vector3:
		return Vector3(p.rig.root.position.x, head_y.call(p), p.rig.root.position.z)
	var seg := func(a: Vector3, b: Vector3, c: Color) -> void:
		_debug_mesh.surface_set_color(c)
		_debug_mesh.surface_add_vertex(a)
		_debug_mesh.surface_set_color(c)
		_debug_mesh.surface_add_vertex(b)

	for p in people:
		if p.in_interior:
			continue
		if p.spouse >= 0 and p.id < p.spouse and not people[p.spouse].in_interior:
			seg.call(pos_of.call(p) + Vector3(0, 0.45, 0), pos_of.call(people[p.spouse]) + Vector3(0, 0.45, 0), Color(1.0, 0.5, 0.8))
		if p.id == father.id or p.id == mother.id:
			# family line to the player
			seg.call(pos_of.call(p), Vector3(player.pos.x, player.pos.y + 1.95 * player.scale() + 0.2, player.pos.z), Color(1.0, 0.9, 0.3))
		if p.parent >= 0 and not people[p.parent].in_interior:
			seg.call(pos_of.call(p), pos_of.call(people[p.parent]), Color(0.5, 1.0, 0.6))

	_debug_mesh.surface_end()
