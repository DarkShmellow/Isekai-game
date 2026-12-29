extends Node3D
# Root of the prototype world. Wires the world, the player, input and the UI together.
# This is the only script that knows about every system.

@onready var world: World = $World
@onready var player: Player = $Player
@onready var player_input: PlayerInput = $PlayerInput
@onready var camera_rig: CameraRig = $Player/CameraRig
@onready var touch_controls: TouchControls = $UI/TouchControls
@onready var hint: Label = $UI/Hint
@onready var ui: CanvasLayer = $UI

var settings_menu: SettingsMenu				# graphics settings button and panel (top-left)

const INTERACT_RANGE := 2.2		# metres from the middle of a door

var _spawn := Vector3.ZERO
var _use_touch := false
var _hint_base := ""					# hint text without the current target
var _interactables: Array[Node] = []	# doors and villagers (group "interactable")
var _target: Node = null				# usable thing or person in reach of the player
var village_life: VillageLife			# villagers, path planner and their daily loop
var city_life: CityLife					# city people (same Villager system, city path graph)

func _ready() -> void:
	_spawn = world.get_spawn_position()
	player.teleport(_spawn)
	player.input = player_input
	player.camera_rig = camera_rig
	camera_rig.input = player_input
	_interactables = get_tree().get_nodes_in_group("interactable")

	_use_touch = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or "--touch" in OS.get_cmdline_user_args()
	if _use_touch:
		player_input.bind_touch(touch_controls)
		_hint_base = "Left stick: move    RUN: run    JUMP: jump    USE: use    FAST: hold to travel fast    3P/1P: camera    LOCK: shift lock    Drag: look"
	else:
		touch_controls.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_hint_base = "WASD: move    Shift: run    Space: jump    E: use    X (hold): fast travel    Mouse: look    Esc: free mouse    V: camera    C: shift lock"
	hint.text = _hint_base
	# Graphics settings: button in the top-left corner, panel applies and saves the settings.
	# While the panel is open, the touch controls ignore input so nothing happens behind it.
	settings_menu = SettingsMenu.new()
	settings_menu.name = "SettingsMenu"
	ui.add_child(settings_menu)
	settings_menu.open_changed.connect(_on_settings_open_changed)
	settings_menu.setup(world, camera_rig.get_camera(), get_viewport())
	# Villagers: build the path planner and place the people before we collect
	# the usable things, so their group is complete.
	village_life = VillageLife.new()
	village_life.name = "VillageLife"
	add_child(village_life)
	village_life.npcs_ready.connect(_refresh_interactables)
	village_life.setup(world, player)
	# City people (World City Update 001): guards, merchants, workers and citizens.
	# Same Villager class and same daily loop, only a city path graph.
	city_life = CityLife.new()
	city_life.name = "CityLife"
	add_child(city_life)
	city_life.npcs_ready.connect(_refresh_interactables)
	city_life.setup(world, player)
	_interactables = get_tree().get_nodes_in_group("interactable")
	print("ISEKAI_READY spawn=", _spawn, " touch=", _use_touch, " npcs=", village_life.npcs.size() + city_life.npcs.size())

func _physics_process(_delta: float) -> void:
	# Safety net: a player who falls out of the world goes back to the spawn point.
	if player.global_position.y < world.kill_y:
		player.teleport(_spawn)
	# Camera mode buttons: 3P/1P view toggle and Shift Lock toggle (touch buttons, V / C keys).
	var want_view := player_input.consume_view()
	var want_lock := player_input.consume_lock()
	if not (settings_menu != null and settings_menu.is_open):
		if want_view:
			camera_rig.toggle_first_person()
		if want_lock:
			camera_rig.toggle_shift_lock()
	touch_controls.set_camera_state(camera_rig.is_first_person(), camera_rig.is_shift_lock())
	_update_target()
	if _use_touch:
		touch_controls.interact_active = _target != null
	if player_input.consume_interact() and _target != null:
		_target.interact(player)

# Find the nearest usable thing (doors now, more things later) in reach of the player.
func _update_target() -> void:
	var best: Node = null
	var best_d := INTERACT_RANGE
	for n in _interactables:
		if not is_instance_valid(n) or not (n as Node3D).is_inside_tree():
			continue
		if n.has_method("can_interact") and not n.can_interact(player):
			continue
		var p: Vector3 = n.center_global() if n.has_method("center_global") else (n as Node3D).global_position
		var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
		if d < best_d and absf(p.y - player.global_position.y) < 2.0:
			best_d = d
			best = n
	_target = best
	# Hint line: show the camera mode (if special) and what E / USE does right now.
	var want := _hint_base + _mode_suffix()
	if _target != null and _target.has_method("interact_hint"):
		want += "   |   " + str(_target.interact_hint())
	if hint.text != want:
		hint.text = want

func get_interact_target() -> Node:
	return _target

# Extra hint text for the camera modes that change the controls.
func _mode_suffix() -> String:
	if camera_rig.is_shift_lock():
		return "   |   SHIFT LOCK ON"
	if camera_rig.is_first_person():
		return "   |   FIRST PERSON"
	return ""

func _on_settings_open_changed(is_open: bool) -> void:
	touch_controls.set_blocked(is_open)
	player_input.reset_pending()

# Collect the usable things again (doors at start, plus villagers when they are ready).
func _refresh_interactables() -> void:
	_interactables = get_tree().get_nodes_in_group("interactable")

func _unhandled_input(event: InputEvent) -> void:
	if _use_touch:
		return
	if settings_menu != null and settings_menu.is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
