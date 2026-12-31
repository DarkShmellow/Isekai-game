extends Node3D
# Root of the game. Wires the current dimension (the island World, or a Dungeon),
# the persistent Player, input and the UI together. Only ONE dimension is loaded at a
# time: a portal transition removes and frees the old dimension scene and loads the
# destination scene. The Player, input, UI and graphics settings stay in this root, so
# the character and its state are kept across a transition.

@onready var world: World = $World			# current island world (null while in a dungeon)
var dungeon: Dungeon = null						# current dungeon (null while on the island)
var dimension: Dimension = null					# the ONE loaded environment (World or Dungeon)
var _spawn_id := ""								# spawn ID used in the current dimension
var _traveling := false							# true while a dimension change is running

@onready var player: Player = $Player
@onready var player_input: PlayerInput = $PlayerInput
@onready var camera_rig: CameraRig = $Player/CameraRig
@onready var touch_controls: TouchControls = $UI/TouchControls
@onready var hint: Label = $UI/Hint
@onready var ui: CanvasLayer = $UI

var settings_menu: SettingsMenu				# graphics settings button and panel (top-left)
var dev_editor: WorldEditor					# in-game World Editor (Developer Mode)
var dev_hud: DeveloperHud					# always-visible Developer Mode button (authorized account only)
var health_bar: PlayerHealthBar				# player health display + DEFEATED message
var complete_label: Label					# "DUNGEON COMPLETE" shown when the boss is defeated

const INTERACT_RANGE := 2.2		# metres from the middle of a door

var _spawn := Vector3.ZERO
var _use_touch := false
var _hint_base := ""					# hint text without the current target
var _interactables: Array[Node] = []	# doors and villagers (group "interactable")
var _target: Node = null				# usable thing or person in reach of the player
var village_life: VillageLife			# villagers, path planner and their daily loop
var city_life: CityLife					# city people (same Villager system, city path graph)

func _ready() -> void:
	dimension = world
	_spawn = dimension.get_spawn_position(_spawn_id)
	player.teleport(_spawn)
	player.input = player_input
	player.camera_rig = camera_rig
	camera_rig.input = player_input
	_interactables = get_tree().get_nodes_in_group("interactable")

	_use_touch = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or "--touch" in OS.get_cmdline_user_args()
	if _use_touch:
		player_input.bind_touch(touch_controls)
		_hint_base = "Left stick: move    RUN: run    JUMP: jump    ATTACK: attack    USE: use    FAST: hold to travel fast    3P/1P: camera    LOCK: shift lock    Drag: look"
	else:
		touch_controls.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_hint_base = "WASD: move    Shift: run    Space: jump    M1: attack    E: use    X (hold): fast travel    Mouse: look    Esc: free mouse    V: camera    C: shift lock"
	hint.text = _hint_base
	# Graphics settings: button in the top-left corner, panel applies and saves the settings.
	# While the panel is open, the touch controls ignore input so nothing happens behind it.
	settings_menu = SettingsMenu.new()
	settings_menu.name = "SettingsMenu"
	ui.add_child(settings_menu)
	settings_menu.open_changed.connect(_on_settings_open_changed)
	settings_menu.setup(world, camera_rig.get_camera(), get_viewport())
	settings_menu.player = player
	# Developer Mode: the World Editor overlay in the live world, plus the Developer Mode
	# button on the normal gameplay screen (shown only for the authorized account).
	# The button is added AFTER the editor so it stays on top and its tap works while the
	# editor is open (tap again = close the editor and return to normal gameplay).
	dev_editor = WorldEditor.new()
	dev_editor.name = "WorldEditor"
	ui.add_child(dev_editor)
	dev_editor.setup(world, player, camera_rig.get_camera())
	dev_editor.active_changed.connect(_on_editor_active_changed)
	dev_hud = DeveloperHud.new()
	dev_hud.name = "DeveloperHud"
	ui.add_child(dev_hud)
	dev_hud.setup(dev_editor, settings_menu)
	dev_hud.set_available(world != null)
	# Player health display (top-left, under the settings button); it listens to the
	# persistent Player's CombatHealth, so it stays valid in every dimension.
	health_bar = PlayerHealthBar.new()
	health_bar.name = "PlayerHealthBar"
	ui.add_child(health_bar)
	health_bar.bind(player)
	# Dungeon run result message (Dungeon Run Update 001): hidden until the boss falls.
	complete_label = Label.new()
	complete_label.name = "DungeonComplete"
	complete_label.text = "DUNGEON COMPLETE"
	complete_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	complete_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	complete_label.anchor_left = 0.0
	complete_label.anchor_right = 1.0
	complete_label.anchor_top = 0.3
	complete_label.anchor_bottom = 0.3
	complete_label.offset_top = -40.0
	complete_label.offset_bottom = 40.0
	complete_label.add_theme_font_size_override("font_size", 52)
	complete_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	complete_label.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.08))
	complete_label.add_theme_constant_override("outline_size", 12)
	complete_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	complete_label.visible = false
	ui.add_child(complete_label)
	# The island dimension owns its people (VillageLife, CityLife) as children, so when
	# the world scene is unloaded at a portal transition they are freed with it.
	_setup_island_life(world)
	_interactables = get_tree().get_nodes_in_group("interactable")
	print("ISEKAI_READY spawn=", _spawn, " touch=", _use_touch, " npcs=", village_life.npcs.size() + city_life.npcs.size())

# Create the island people for a World dimension (same systems as before).
func _setup_island_life(island: World) -> void:
	if island == null:
		return
	if island.portal != null and not island.portal.used.is_connected(_on_portal_used):
		island.portal.used.connect(_on_portal_used)
	# Villagers: build the path planner and place the people before we collect
	# the usable things, so their group is complete.
	village_life = VillageLife.new()
	village_life.name = "VillageLife"
	island.add_child(village_life)
	village_life.npcs_ready.connect(_refresh_interactables)
	village_life.setup(island, player)
	# City people (World City Update 001): guards, merchants, workers and citizens.
	# Same Villager class and same daily loop, only a city path graph.
	city_life = CityLife.new()
	city_life.name = "CityLife"
	island.add_child(city_life)
	city_life.npcs_ready.connect(_refresh_interactables)
	city_life.setup(island, player)

# ---------- dimension transition ----------

# A portal was used: go to its ONE fixed destination (see PortalLink).
func _on_portal_used(_portal_id: String, scene_path: String, spawn_id: String) -> void:
	enter_dimension(scene_path, spawn_id, "portal")

# Unload the current dimension scene and load another dimension scene by itself.
# The Player node, camera rig, input, UI and graphics settings are kept as they are.
# Returns true when the transition started.
func enter_dimension(scene_path: String, spawn_id := "", reason := "") -> bool:
	if _traveling:
		return false
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		push_warning("Dimension scene not found: " + scene_path)
		return false
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_warning("Dimension scene is not a scene: " + scene_path)
		return false
	_traveling = true
	# 1. Unload the old dimension: remove it from the tree at once (all its processing
	#    stops now) and free it, including its terrain, city, NPCs, grass and so on.
	var old_dim := dimension
	if old_dim != null:
		if old_dim.get_parent() == self:
			remove_child(old_dim)
		old_dim.queue_free()
	dimension = null
	world = null
	dungeon = null
	village_life = null
	city_life = null
	if complete_label != null:
		complete_label.visible = false
	_interactables.clear()
	_target = null
	# 2. Load the new dimension scene on its own.
	var node := packed.instantiate() as Dimension
	if node == null:
		push_warning("Dimension scene root must extend Dimension: " + scene_path)
		_traveling = false
		return false
	node.name = "Dungeon" if node is Dungeon else "World"
	add_child(node)
	dimension = node
	if node is World:
		world = node as World
		_setup_island_life(world)
	elif node is Dungeon:
		dungeon = node as Dungeon
		if not dungeon.dungeon_completed.is_connected(_on_dungeon_completed):
			dungeon.dungeon_completed.connect(_on_dungeon_completed)
	# The dimension gets the persistent Player (dungeon enemies attack this player).
	node.bind_player(player)
	# 3. Put the SAME player at the destination spawn point.
	_spawn_id = spawn_id
	_spawn = dimension.get_spawn_position(spawn_id)
	player.teleport(_spawn)
	player_input.reset_pending()
	if camera_rig != null:
		var cam := camera_rig.get_camera()
		if cam != null:
			cam.current = true
	# 4. Apply the saved graphics settings to the new dimension (same settings).
	if settings_menu != null:
		settings_menu.bind_dimension(dimension, camera_rig.get_camera(), get_viewport())
	if dev_editor != null:
		if dev_editor.active:
			dev_editor.exit_editor()
		dev_editor.bind_dimension(dimension, camera_rig.get_camera())
	if dev_hud != null:
		dev_hud.set_available(dimension is World)
	_refresh_interactables()
	_traveling = false
	print("DIMENSION_ENTERED ", dimension.dimension_id, " scene=", scene_path, " spawn=", _spawn, " reason=", reason)
	return true

# The dungeon run is complete: show the result message (no rewards or loot yet).
func _on_dungeon_completed() -> void:
	if complete_label != null:
		complete_label.visible = true
	print("DUNGEON_COMPLETED")

func _physics_process(_delta: float) -> void:
	if _traveling or dimension == null:
		return
	# Safety net: a player who falls out of the current world goes back to its spawn point.
	if player.global_position.y < dimension.kill_y:
		player.teleport(dimension.get_spawn_position(_spawn_id))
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
	var want_interact := player_input.consume_interact()
	if want_interact and _target != null and not player.is_defeated:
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
	if is_open and dev_editor != null and dev_editor.active:
		dev_editor.exit_editor()
	touch_controls.set_blocked(is_open)
	player_input.blocked = is_open
	player_input.reset_pending()
	if dev_hud != null:
		dev_hud.set_blocked(is_open)

# Developer Mode / World Editor opened or closed: stop (or restore) normal gameplay
# input and the player controls, so the editor works on the live world without the
# character walking or attacking behind the editor UI.
func _on_editor_active_changed(active: bool) -> void:
	touch_controls.set_blocked(active)
	player_input.editor_blocked = active
	player_input.blocked = active or (settings_menu != null and settings_menu.is_open)
	player_input.reset_pending()
	if not _use_touch:
		var menus_open := active or (settings_menu != null and settings_menu.is_open)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if menus_open else Input.MOUSE_MODE_CAPTURED
	if dev_hud != null:
		dev_hud.queue_redraw()
	if dev_editor != null:
		dev_editor.queue_redraw()

# Collect the usable things again (doors at start, plus villagers when they are ready).
func _refresh_interactables() -> void:
	_interactables = get_tree().get_nodes_in_group("interactable")

func _unhandled_input(event: InputEvent) -> void:
	if _use_touch:
		return
	if dev_editor != null and dev_editor.active:
		return
	if settings_menu != null and settings_menu.is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
