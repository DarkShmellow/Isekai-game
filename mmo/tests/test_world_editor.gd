extends SceneTree
# Headless checks for the Developer Mode button and the in-game World Editor.
# Run: godot --headless --path . --fixed-fps 60 --script res://tests/test_world_editor.gd
# Covers: developer authorization (owner allowed, other account blocked), the always
# visible Developer Mode button on the gameplay screen, opening / closing the editor
# with the button (touch tap), build (building, prop, furniture, tree, rock) in the
# live World, select / move / rotate / resize / recolor, building editing (width,
# depth, floors, style, wall, roof), single building part editing, destroy (placed
# item, existing tree, existing rock, DELETE button), terrain raise / lower / level
# with live chunk rebuild, all tool tabs, and normal gameplay after leaving the editor.

const FPS := 60.0
var passed := 0
var failed := 0
var game: Node3D
var world: World
var editor: WorldEditor
var hud: DeveloperHud
var sm: SettingsMenu
var had_dev_cfg := false
var dev_cfg_text := ""

func _initialize() -> void:
	await run()

func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

func near(a: float, b: float, tol: float, label: String) -> void:
	check(absf(a - b) <= tol, "%s (%.4f vs %.4f)" % [label, a, b])

func pframes(n: int) -> void:
	for i in n:
		await physics_frame

func proc_frames(n: int) -> void:
	for i in n:
		await process_frame

func touch_tap(pos: Vector2, index: int) -> void:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.position = pos
	t.pressed = true
	root.push_input(t, true)
	var u := InputEventScreenTouch.new()
	u.index = index
	u.position = pos
	u.pressed = false
	root.push_input(u, true)

func palette_index(tab_name: String, item_id: String) -> int:
	var items := editor.palette_items(tab_name)
	for i in items.size():
		if str((items[i] as Dictionary)["id"]) == item_id:
			return i
	return -1

func first_city_building(root_node: Node) -> CityBuilding:
	if root_node == null:
		return null
	for ch in root_node.get_children():
		if ch is CityBuilding:
			return ch as CityBuilding
	return null

func run() -> void:
	var cfg := "user://developer.cfg"
	had_dev_cfg = FileAccess.file_exists(cfg)
	dev_cfg_text = FileAccess.get_file_as_string(cfg) if had_dev_cfg else ""
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await proc_frames(8)
	await pframes(20)
	world = game.world as World
	editor = game.dev_editor as WorldEditor
	hud = game.dev_hud as DeveloperHud
	sm = game.settings_menu as SettingsMenu
	check(world != null and editor != null and hud != null and sm != null, "setup: game started on the island with the World Editor and the Developer Mode button")
	if world != null and editor != null and hud != null and sm != null:
		await test_authorization()
		if failed == 0 or true:
			await test_toggle_and_gameplay()
			await test_build_and_ui_placement()
			await test_modify_and_building_edit()
			await test_components()
			await test_existing_world_objects()
			await test_terrain()
			await test_plant_furniture_props()
			await test_exit_and_normal_gameplay()
	finish()

func finish() -> void:
	if game != null and is_instance_valid(game):
		root.remove_child(game)
		game.queue_free()
		await proc_frames(3)
	var cfg := "user://developer.cfg"
	if had_dev_cfg:
		var f := FileAccess.open(cfg, FileAccess.WRITE)
		if f != null:
			f.store_string(dev_cfg_text)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg))
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

# ------------------------------------------------------------- authorization --

func test_authorization() -> void:
	print("--- Developer authorization ---")
	check(DeveloperMode.is_account_authorized("DarkShmellow"), "owner account DarkShmellow is authorized")
	check(DeveloperMode.is_account_authorized("darkshmellow"), "account name check ignores letter case")
	check(not DeveloperMode.is_account_authorized("random_player"), "an unknown account is not authorized")
	check(not DeveloperMode.is_account_authorized(""), "an empty account is not authorized")
	check(DeveloperMode.is_authorized(), "this device defaults to the owner account and is authorized")
	check(hud.authorized and hud.visible, "Developer Mode button is visible for the authorized owner account")
	var r := hud.button_rect()
	check(r.position.x >= 0.0 and r.position.y >= 0.0 and r.end.x <= hud.size.x and r.end.y <= hud.size.y, "Developer Mode button is on screen (%s)" % str(r))
	check(r.size.x >= 120.0 and r.size.y >= 44.0, "Developer Mode button is clearly visible and finger sized")
	check(not r.intersects(sm.BTN_RECT), "Developer Mode button does not overlap the SETTINGS button")
	var cfg := "user://dev_auth_test.cfg"
	DeveloperMode.set_account("not_the_developer", cfg)
	check(not DeveloperMode.is_authorized(cfg), "a saved non-developer account is not authorized")
	DeveloperMode.set_account("DarkShmellow", cfg)
	check(DeveloperMode.is_authorized(cfg), "the owner account saved in the config is authorized")
	DeveloperMode.set_extra_accounts(["helper_dev"], cfg)
	check(DeveloperMode.is_account_authorized("helper_dev", DeveloperMode.extra_accounts(cfg)), "extra authorized accounts from the config work")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg))
	# Lock the live game to another account: the button must disappear and taps do nothing.
	DeveloperMode.set_account("not_the_developer")
	hud.refresh_authorization()
	await proc_frames(2)
	check(not hud.authorized and not hud.visible, "button is hidden when the device account is not authorized")
	touch_tap(r.get_center(), 3)
	await proc_frames(2)
	check(not editor.active, "an unauthorized tap cannot open Developer Mode")
	# Restore the owner account: the button comes back and works.
	DeveloperMode.set_account(DeveloperMode.OWNER_ACCOUNT)
	hud.refresh_authorization()
	await proc_frames(2)
	check(hud.authorized and hud.visible, "Developer Mode button is visible again for the authorized owner account")

# --------------------------------------------------- button toggle + gameplay --

func test_toggle_and_gameplay() -> void:
	print("--- Developer Mode button: open / close / normal gameplay ---")
	var screens := hud.size
	check(screens.x >= 640.0 and screens.y >= 480.0, "test screen has a normal landscape size (%s)" % str(screens))
	var r := hud.button_rect()
	touch_tap(r.get_center(), 11)
	await proc_frames(3)
	check(editor.active and editor.visible, "tapping the Developer Mode button opens the World Editor")
	check(editor.visible and editor.is_visible_in_tree(), "the World Editor overlay is shown in the live game UI")
	check(game.player_input.blocked and game.player_input.editor_blocked, "player input is blocked while the editor is open")
	check(game.touch_controls.blocked, "touch controls are blocked while the editor is open")
	check(hud.visible and hud.authorized, "Developer Mode button stays visible while the editor is open (EXIT DEV MODE)")
	var e := editor.exit_rect()
	check(e.position.x >= 0.0 and e.end.x <= editor.size.x and e.size.y >= 44.0, "editor has a finger-sized EXIT DEV MODE button")
	# Tapping the same button again closes the editor.
	touch_tap(r.get_center(), 12)
	await proc_frames(3)
	check(not editor.active and not editor.visible, "tapping the button again closes the editor")
	check(not game.player_input.blocked and not game.player_input.editor_blocked, "player input works again after leaving Developer Mode")
	check(not game.touch_controls.blocked, "touch controls work again after leaving Developer Mode")
	# Normal gameplay: the character can walk.
	var p0: Vector3 = game.player.global_position
	Input.action_press("move_forward")
	await pframes(45)
	Input.action_release("move_forward")
	await pframes(10)
	check(game.player.global_position.distance_to(p0) > 0.2, "the player walks normally after leaving Developer Mode (moved %.2f m)" % game.player.global_position.distance_to(p0))
	# Touch stick goes to the player input again (touch controls are unblocked).
	var keep_move: Vector2 = game.touch_controls.move
	var keep_vis: bool = game.touch_controls.visible
	var keep_touch = game.player_input.touch
	game.player_input.touch = game.touch_controls	# headless runs as a PC (no touch screen), so bind the stick here
	game.touch_controls.visible = true
	game.touch_controls.move = Vector2(0.0, 1.0)
	var mv: Vector2 = game.player_input.move_vector()
	game.touch_controls.move = keep_move
	game.touch_controls.visible = keep_vis
	game.player_input.touch = keep_touch
	check(mv.y > 0.5, "touch stick input reaches the player again after leaving Developer Mode")
	# Settings menu still works, and the Developer button is blocked while it is open.
	touch_tap(sm.BTN_RECT.get_center(), 13)
	await proc_frames(2)
	check(sm.is_open, "the SETTINGS button still opens the settings menu")
	touch_tap(r.get_center(), 14)
	await proc_frames(2)
	check(not editor.active, "the Developer Mode button is blocked while the settings menu is open")
	touch_tap(sm.close_button_rect().get_center(), 15)
	await proc_frames(2)
	check(not sm.is_open, "the settings menu closes again")
	check(hud.visible, "the Developer Mode button is visible on the normal gameplay screen again")

# ---------------------------------------------------- build in the live world --

func test_build_and_ui_placement() -> void:
	print("--- Build in the playable world (UI palette + world tap) ---")
	touch_tap(hud.button_rect().get_center(), 21)
	await proc_frames(3)
	check(editor.active, "Developer Mode open for building")
	check(editor.editor_root == null or editor.editor_root.get_parent() == world, "editor objects are stored under the live World")
	# All tool tabs exist and are finger sized.
	for i in editor.TAB_ORDER.size():
		var tr := editor.tab_rect(i)
		check(tr.size.x >= 40.0 and tr.size.y >= 40.0 and tr.end.x <= editor.size.x + 0.5, "tool tab %s is finger sized (%s)" % [editor.TAB_ORDER[i], str(tr)])
		for it in editor.palette_items(editor.TAB_ORDER[i]):
			check(not str((it as Dictionary).get("label", "")).is_empty(), "tab %s has tool %s" % [editor.TAB_ORDER[i], str((it as Dictionary).get("label", ""))])
		touch_tap(tr.get_center(), 22 + i)
		await proc_frames(1)
		check(editor.tab == editor.TAB_ORDER[i], "tapping tab opens %s tools" % editor.TAB_ORDER[i])
	# Back to BUILD and pick House with a touch.
	touch_tap(editor.tab_rect(0).get_center(), 28)
	await proc_frames(1)
	check(editor.tab == "BUILD", "BUILD tab selected")
	var hi := palette_index("BUILD", "bld_house")
	check(hi >= 0, "House palette button exists")
	var pr := editor.palette_rect(hi)
	check(pr.size.x >= 100.0 and pr.size.y >= 44.0, "palette buttons are finger sized (%s)" % str(pr))
	touch_tap(pr.get_center(), 29)
	await proc_frames(1)
	check(editor.place_id == "bld_house", "tapping House selects the building placement tool")
	# Tap the world at the middle of the screen (raycast from the live camera).
	var center := Vector2(editor.size.x * 0.5, editor.size.y * 0.5)
	var hit := editor.raycast_from_screen(center)
	check(not hit.is_empty(), "a tap at mid-screen hits the live world")
	var before_n := 0
	if editor.editor_root != null:
		before_n = editor.editor_root.get_child_count()
	touch_tap(center, 30)
	await proc_frames(3)
	check(editor.editor_root != null and editor.editor_root.get_parent() == world, "editor object root is a child of the live World")
	check(editor.editor_root != null and editor.editor_root.get_child_count() == before_n + 1, "tapping the ground places a new building in the live world")
	var built := first_city_building(editor.editor_root)
	if built == null:
		built = editor.selected as CityBuilding
	check(built != null, "a CityBuilding was created")
	if built != null:
		check(built.door != null and built.get_child_count() > 20, "placed building is a full CityBuilding with door and parts (%d)" % built.get_child_count())
		check(built.is_in_group("editor_object"), "placed building is tracked as an editor object")
		check(built.get_parent() == editor.editor_root, "placed building sits in the live world, not a test scene")
		near(built.position.y, world.ground_height(built.position.x, built.position.z), 0.02, "placed building stands on the terrain height")
	check(editor.selected == built and editor.sel_building == built, "the new building is selected after placing")
	# Stop placing.
	touch_tap(editor.button_rect("select").get_center(), 31)
	await proc_frames(1)
	check(editor.place_id == "", "SELECT button stops the placement tool")

# ------------------------------------------- select / move / rotate / resize --

func test_modify_and_building_edit() -> void:
	print("--- Select, move, rotate, resize, recolor, edit building ---")
	var b := editor.sel_building
	check(b != null, "a building is selected for editing")
	if b == null:
		return
	var spot: Vector3 = game.player.global_position + Vector3(12.0, 0.0, 10.0)
	check(editor.move_selected_to(spot), "move_selected_to moves the selected object")
	near(b.global_position.x, spot.x, 0.05, "moved building x matches the target")
	near(b.global_position.z, spot.z, 0.05, "moved building z matches the target")
	near(b.global_position.y, world.ground_height(spot.x, spot.z), 0.02, "moved building sits on the ground there")
	var rot0 := b.rotation.y
	check(editor.rotate_selected(30.0), "rotate_selected rotates the object")
	near(b.rotation.y, rot0 + deg_to_rad(30.0), 0.001, "rotation changed by 30 degrees")
	var sc0 := b.scale.x
	check(editor.scale_selected(1.2), "scale_selected resizes the object")
	near(b.scale.x, sc0 * 1.2, 0.001, "scale grew by 20 percent")
	check(editor.scale_selected(1.0 / 1.2), "scale restores the original size")
	near(b.scale.x, sc0, 0.001, "scale is back to the start value")
	# Building editing: each change rebuilds the building in place with the same transform.
	var w0 := b.width
	var pos_before := b.global_position
	var rot_before := b.rotation
	check(editor.building_adjust("width", 2.0), "building width change succeeds")
	var nb: CityBuilding = editor.sel_building
	check(nb != null and nb != b and is_instance_valid(nb), "building was rebuilt in place")
	check(nb != null and absf(nb.width - (w0 + 2.0)) < 0.01, "building width grew by 2 m (%.1f -> %.1f)" % [w0, nb.width if nb != null else -1.0])
	check(nb != null and nb.global_position.distance_to(pos_before) < 0.05 and absf(nb.rotation.y - rot_before.y) < 0.001, "rebuilt building keeps its transform")
	check(nb != null and nb.door != null and nb.get_child_count() > 20, "rebuilt building keeps its door and parts")
	var d0 := nb.depth
	editor.building_adjust("depth", 1.0)
	check(editor.sel_building != null and absf(editor.sel_building.depth - (d0 + 1.0)) < 0.01, "building depth grew by 1 m")
	var f0 := editor.sel_building.floors
	editor.building_adjust("floors", 1.0)
	check(editor.sel_building.floors == f0 + 1, "building floors grew by 1")
	var st0 := editor.sel_building.style
	editor.building_adjust("style", 1.0)
	check(editor.sel_building.style == (st0 + 1) % 6, "building style changed")
	var wc0 := editor.sel_building.wall_color
	editor.building_adjust("wall", 1.0)
	check(not editor.sel_building.wall_color.is_equal_approx(wc0), "building wall colour changed")
	var rc0 := editor.sel_building.roof_color
	editor.building_adjust("roof", 1.0)
	check(not editor.sel_building.roof_color.is_equal_approx(rc0), "building roof colour changed")
	b = editor.sel_building
	# UI buttons for building editing: WIDTH -, FLOOR -, WALL, STYLE.
	var bw0 := b.width
	touch_tap(editor.button_rect("b_width_m").get_center(), 32)
	await proc_frames(2)
	check(editor.sel_building != null and absf(editor.sel_building.width - (bw0 - 2.0)) < 0.01, "WIDTH - button widens edits the building")
	var rot_ui0 := editor.sel_building.rotation.y
	touch_tap(editor.button_rect("rot_plus").get_center(), 33)
	await proc_frames(1)
	near(editor.sel_building.rotation.y, rot_ui0 + deg_to_rad(15.0), 0.001, "ROT +15 button rotates the building")
	var sc_ui0 := editor.sel_building.scale.x
	touch_tap(editor.button_rect("size_plus").get_center(), 34)
	await proc_frames(1)
	check(editor.sel_building.scale.x > sc_ui0, "SIZE + button resizes the building")
	# MOVE button enters move mode and SELECT cancels it.
	var pos_m0 := editor.sel_building.global_position
	touch_tap(editor.button_rect("move").get_center(), 35)
	await proc_frames(1)
	check(editor.move_mode, "MOVE button enters move mode")
	touch_tap(editor.button_rect("select").get_center(), 36)
	await proc_frames(1)
	check(not editor.move_mode and editor.place_id == "", "SELECT button leaves move mode")
	check(editor.sel_building.global_position.distance_to(pos_m0) < 0.01, "cancelling move mode does not move the building")
	# COLOR button recolors the selected object.
	touch_tap(editor.button_rect("color").get_center(), 37)
	await proc_frames(1)
	check(editor.sel_building.has_meta("editor_color_i"), "COLOR button modifies the selected object")

# ------------------------------------------------- individual building parts --

func test_components() -> void:
	print("--- Edit individual building parts ---")
	var b := editor.sel_building
	check(b != null, "building selected for part editing")
	if b == null:
		return
	var comps := editor.building_components(b)
	check(comps.size() >= 10, "building exposes its individual parts (%d)" % comps.size())
	check(editor.select_component_index(0) and editor.sel_component == comps[0], "a single part can be selected")
	var comp := editor.sel_component
	var c_global_target: Vector3 = b.to_global(Vector3(0.5, 0.0, 0.5))
	check(editor.move_selected_to(c_global_target), "move_selected_to moves the selected part")
	near(comp.position.x, 0.5, 0.1, "part local x moved")
	near(comp.position.z, 0.5, 0.1, "part local z moved")
	var crot0 := comp.rotation.y
	check(editor.rotate_selected(15.0), "rotate_selected rotates the part")
	near(comp.rotation.y, crot0 + deg_to_rad(15.0), 0.001, "part rotated 15 degrees")
	var csc0 := comp.scale.x
	check(editor.scale_selected(1.1), "scale_selected resizes the part")
	check(comp.scale.x > csc0, "part scale grew")
	# Find a mesh part to recolor and delete.
	var mi_i := -1
	for i in comps.size():
		if comps[i] is MeshInstance3D:
			mi_i = i
			break
	check(mi_i >= 0, "building has mesh parts that can be modified")
	if mi_i >= 0:
		editor.select_component_index(mi_i)
		var mi := editor.sel_component as MeshInstance3D
		check(mi != null, "mesh part selected")
		var red := Color(1.0, 0.0, 0.0)
		check(editor.modify_selected_color(red), "modify_selected_color changes a single part")
		check(mi != null and mi.material_override is StandardMaterial3D and (mi.material_override as StandardMaterial3D).albedo_color.is_equal_approx(VillageUtil.mat(red).albedo_color), "part material colour changed")
		# PART > / PART < buttons cycle parts.
		var idx0 := editor.sel_component_index
		touch_tap(editor.button_rect("part_next").get_center(), 41)
		await proc_frames(1)
		check(editor.sel_component_index == (idx0 + 1) % comps.size(), "PART > button selects the next part")
		touch_tap(editor.button_rect("part_prev").get_center(), 42)
		await proc_frames(1)
		check(editor.sel_component_index == idx0, "PART < button selects the previous part")
		# Component transform buttons.
		var pr0 := editor.sel_component.rotation.y
		touch_tap(editor.button_rect("rot_plus").get_center(), 43)
		await proc_frames(1)
		near(editor.sel_component.rotation.y, pr0 + deg_to_rad(15.0), 0.001, "ROT +15 rotates the part")
		var ps0 := editor.sel_component.scale.x
		touch_tap(editor.button_rect("size_minus").get_center(), 44)
		await proc_frames(1)
		check(editor.sel_component.scale.x < ps0, "SIZE - resizes the part")
		# Delete this single part.
		var cc0 := b.get_child_count()
		check(editor.delete_selected(), "delete_selected deletes the selected part")
		await proc_frames(2)
		check(b.get_child_count() == cc0 - 1, "building lost exactly one part (%d -> %d)" % [cc0, b.get_child_count()])
		check(editor.sel_component == null and editor.sel_building == b, "after deleting a part the whole building is selected again")
	# PART PICK and BACK TO BUILDING buttons.
	touch_tap(editor.button_rect("part_pick").get_center(), 45)
	await proc_frames(1)
	check(editor.sel_component != null, "EDIT PART button selects a part")
	touch_tap(editor.button_rect("part_back").get_center(), 46)
	await proc_frames(1)
	check(editor.sel_component == null and editor.selected == b, "BACK TO BUILDING button returns to the whole building")

# ------------------------------------------- existing world objects editing ---

func test_existing_world_objects() -> void:
	print("--- Existing city buildings, trees and rocks ---")
	# Existing city building: select, edit, stays in the city, restored afterwards.
	var cb0: CityBuilding = world.city.buildings[0]
	var cb_id := cb0.building_id
	var cb_name := str(cb0.name)
	var cb_w := cb0.width
	var cb_pos := cb0.global_position
	var cb_rot := cb0.rotation
	var city_count := world.city.buildings.size()
	check(editor.select_node(cb0), "an existing city building can be selected")
	check(editor.sel_building == cb0, "selected object is the city building")
	check(editor.building_adjust("width", 1.0), "existing city building can be edited")
	var cb1: CityBuilding = editor.sel_building
	check(cb1 != null and cb1 != cb0 and is_instance_valid(cb1), "city building rebuilt in place")
	check(world.city.buildings.size() == city_count and world.city.buildings[0] == cb1, "edited city building stays in city.buildings")
	check(cb1 != null and cb1.building_id == cb_id and str(cb1.name) == cb_name, "rebuilt city building keeps its id and name")
	check(cb1 != null and absf(cb1.width - (cb_w + 1.0)) < 0.01, "city building width grew by 1 m")
	check(cb1 != null and cb1.global_position.distance_to(cb_pos) < 0.05 and absf(cb1.rotation.y - cb_rot.y) < 0.001, "rebuilt city building keeps its transform")
	check(cb1 != null and world.city.buildings_by_id.get(cb_id) == cb1, "city building lookup still finds it")
	if cb1 != null:
		editor.building_adjust("width", -1.0)
		check(editor.sel_building != null and absf(editor.sel_building.width - cb_w) < 0.01, "city building width restored")
		var part_ok := editor.select_component_index(0) and editor.sel_component != null
		check(part_ok, "a city building part can be selected")
		editor.component_back()
	# Existing island tree: delete it from the live vegetation system.
	var tree_count := world.vegetation.trees.size()
	var tree: TreeObject = world.vegetation.trees[0]
	check(editor.select_node(tree) and editor.selected == tree, "an existing island tree can be selected")
	check(editor.delete_selected(), "an existing island tree can be deleted")
	await proc_frames(2)
	check(world.vegetation.trees.size() == tree_count - 1, "tree removed from the live vegetation system (%d -> %d)" % [tree_count, world.vegetation.trees.size()])
	check(not is_instance_valid(tree), "deleted tree node is gone")
	# Existing island rock: delete it from the live environment object system.
	var rock_count := world.env_objects.rocks.size()
	var rock: RockObject = world.env_objects.rocks[0]
	check(editor.select_node(rock) and editor.selected == rock, "an existing island rock can be selected")
	check(editor.delete_selected(), "an existing island rock can be deleted")
	await proc_frames(2)
	check(world.env_objects.rocks.size() == rock_count - 1, "rock removed from the live rock system (%d -> %d)" % [rock_count, world.env_objects.rocks.size()])
	check(not is_instance_valid(rock), "deleted rock node is gone")
	# Delete placed item with the UI DELETE button.
	var prop := editor.place_prop("res://scenes/village/barrel.tscn", game.player.global_position + Vector3(8.0, 0.0, -6.0))
	check(prop != null and prop is VillageBarrel, "a barrel prop can be placed in the live world")
	if prop != null:
		check(editor.select_node(prop) and editor.selected == prop, "placed barrel is selected")
		var before_n := editor.editor_root.get_child_count()
		var placed_n := editor.placed.size()
		touch_tap(editor.button_rect("delete").get_center(), 51)
		await proc_frames(2)
		check(editor.editor_root.get_child_count() == before_n - 1, "DELETE button removes the selected prop from the world")
		check(editor.placed.size() == placed_n - 1 and editor.selected == null, "deleted prop is no longer tracked or selected")
		check(not is_instance_valid(prop), "deleted prop node is gone")
	# Delete a placed building via the API.
	var extra := editor.place_building(2, Vector3(cb_pos.x + 40.0, 0.0, cb_pos.z + 20.0))
	check(extra != null, "a second building can be placed")
	if extra != null:
		check(editor.select_node(extra) and editor.selected == extra, "second building selected")
		var before_n2 := editor.editor_root.get_child_count()
		var placed_n2 := editor.placed.size()
		check(editor.delete_selected(), "placed building can be deleted")
		await proc_frames(2)
		check(editor.editor_root.get_child_count() == before_n2 - 1 and editor.placed.size() == placed_n2 - 1, "deleted placed building is gone from the live world")
		check(not is_instance_valid(extra), "deleted placed building node is gone")

# ----------------------------------------------------------------- terrain ----

func test_terrain() -> void:
	print("--- Terrain tools: raise, lower, level (live chunk rebuild) ---")
	var tp: Vector3 = game.player.global_position + Vector3(22.0, 0.0, 16.0)
	var t := world.terrain
	var h0 := world.ground_height(tp.x, tp.z)
	var chunk_span := float(t.chunk_cells) * t.cell_size
	var cx := clampi(int(floor((tp.x + t.half_size) / chunk_span)), 0, t.cells / t.chunk_cells - 1)
	var cz := clampi(int(floor((tp.z + t.half_size) / chunk_span)), 0, t.cells / t.chunk_cells - 1)
	var per := t.cells / t.chunk_cells
	var old_chunk: TerrainChunk = t.chunks[cz * per + cx]
	var changed := editor.terrain_tool("raise", tp, 2.0)
	check(changed > 0, "terrain Raise changes the height grid (%d points)" % changed)
	check(world.ground_height(tp.x, tp.z) > h0 + 0.5, "terrain Raise lifts the ground in the live world (%.2f -> %.2f)" % [h0, world.ground_height(tp.x, tp.z)])
	var new_chunk: TerrainChunk = t.chunks[cz * per + cx]
	check(new_chunk != old_chunk and is_instance_valid(new_chunk), "touched terrain chunk was rebuilt")
	check(new_chunk != null and new_chunk.mesh_instance != null and new_chunk.mesh_instance.mesh != null, "rebuilt terrain chunk has a live mesh")
	check(new_chunk != null and new_chunk.shape_node != null and new_chunk.shape_node.shape != null, "rebuilt terrain chunk has live collision")
	await proc_frames(2)
	check(not is_instance_valid(old_chunk), "old terrain chunk is gone")
	var h1 := world.ground_height(tp.x, tp.z)
	check(editor.terrain_tool("lower", tp, 2.0) > 0, "terrain Lower changes the height grid")
	near(world.ground_height(tp.x, tp.z), h0, 0.05, "lower restores the ground height")
	# Raise again then Level at the same point: the ring around it is pulled to the centre.
	editor.terrain_tool("raise", tp, 2.0)
	var ring := Vector3(tp.x + 6.0, 0.0, tp.z)
	var ring_before := world.ground_height(ring.x, ring.z)
	var lvl := editor.terrain_tool("level", tp, 2.0)
	check(lvl > 0, "terrain Level changes the height grid (%d points)" % lvl)
	check(absf(world.ground_height(ring.x, ring.z) - ring_before) > 0.005, "terrain Level pulls the ground around it to one height")
	# Terrain Raise tool from the UI: LAND tab, Raise palette button, tap the world.
	touch_tap(editor.tab_rect(4).get_center(), 61)
	await proc_frames(1)
	check(editor.tab == "LAND", "TERRAIN tab opens")
	var ri := palette_index("LAND", "land_raise")
	check(ri >= 0, "Raise palette button exists")
	touch_tap(editor.palette_rect(ri).get_center(), 62)
	await proc_frames(1)
	check(editor.place_id == "land_raise", "Raise terrain tool selected")
	var center := Vector2(editor.size.x * 0.5, editor.size.y * 0.5)
	var hit := editor.raycast_from_screen(center)
	check(not hit.is_empty(), "terrain tool tap hits the live world")
	if not hit.is_empty():
		var hp: Vector3 = hit.get("position", Vector3.ZERO)
		var th0 := world.ground_height(hp.x, hp.z)
		touch_tap(center, 63)
		await proc_frames(2)
		check(world.ground_height(hp.x, hp.z) > th0 + 0.05, "tapping the ground with the Raise tool lifts the live terrain (%.2f -> %.2f)" % [th0, world.ground_height(hp.x, hp.z)])
	touch_tap(editor.button_rect("select").get_center(), 64)
	await proc_frames(1)
	check(editor.place_id == "", "SELECT stops the terrain tool")

# ----------------------------------- furniture, vegetation, props, plants ----

func test_plant_furniture_props() -> void:
	print("--- Vegetation, furniture and prop tools ---")
	var base: Vector3 = game.player.global_position + Vector3(-12.0, 0.0, 12.0)
	# PLANTS tab.
	touch_tap(editor.tab_rect(3).get_center(), 71)
	await proc_frames(1)
	check(editor.tab == "VEG", "PLANTS tab opens")
	var ti := palette_index("VEG", "veg_tree")
	check(ti >= 0, "Tree palette button exists")
	touch_tap(editor.palette_rect(ti).get_center(), 72)
	await proc_frames(1)
	check(editor.place_id == "veg_tree", "Tree placement tool selected")
	var tree := editor.place_item("veg_tree", base) as TreeObject
	check(tree != null and tree.is_in_group("editor_object"), "a tree can be placed in the live world")
	if tree != null:
		check(tree.get_parent() == editor.editor_root and tree.near_node != null, "placed tree is a real built TreeObject in the World")
		check(tree.variant == 0 and tree.model_index >= 0 and tree.model_index <= 4, "placed tree uses a broadleaf model")
		near(tree.position.y, world.ground_height(tree.position.x, tree.position.z), 0.02, "placed tree stands on the terrain")
		check(editor.select_node(tree) and editor.rotate_selected(20.0) and editor.scale_selected(1.1), "placed tree can be selected, rotated and resized")
	var ancient := editor.place_item("veg_ancient", base + Vector3(6.0, 0.0, 0.0)) as TreeObject
	check(ancient != null and ancient.variant == 2 and ancient.model_index >= 10 and ancient.model_index <= 14, "Ancient Tree uses an ancient model")
	var boulder := editor.place_item("veg_boulder", base + Vector3(0.0, 0.0, 6.0)) as RockObject
	var boulder_shape: Node = boulder.get_node_or_null("RockShape") if boulder != null else null
	check(boulder != null and boulder_shape is CollisionShape3D and (boulder_shape as CollisionShape3D).shape != null, "a boulder rock is placed with its collision shape")
	# FURNITURE tab.
	touch_tap(editor.tab_rect(2).get_center(), 73)
	await proc_frames(1)
	check(editor.tab == "FURN", "FURNITURE tab opens")
	check(editor.palette_items("FURN").size() >= 8, "furniture palette offers the existing furniture builders")
	var fi := palette_index("FURN", "furn_table")
	check(fi >= 0, "Table palette button exists")
	touch_tap(editor.palette_rect(fi).get_center(), 74)
	await proc_frames(1)
	check(editor.place_id == "furn_table", "Table placement tool selected")
	var table := editor.place_item("furn_table", base + Vector3(-6.0, 0.0, 0.0))
	check(table != null and table is StaticBody3D and table.get_parent() == editor.editor_root, "furniture is placed in the live world")
	if table != null:
		var has_col := false
		var has_mesh := false
		for ch in table.get_children():
			if ch is CollisionShape3D:
				has_col = true
			if ch is Node3D and (ch as Node3D).get_child_count() > 0:
				has_mesh = true
		check(has_col and has_mesh, "placed furniture has its meshes and working collision")
		check(editor.select_node(table) and editor.modify_selected_color(Color(0.2, 0.4, 0.8)), "placed furniture can be selected and modified")
		check(editor.rotate_selected(-15.0) and editor.scale_selected(0.9), "placed furniture can be rotated and resized")
	# PROPS tab.
	touch_tap(editor.tab_rect(1).get_center(), 75)
	await proc_frames(1)
	check(editor.tab == "PROPS", "PROPS tab opens")
	var bi := palette_index("PROPS", "prop_barrel")
	check(bi >= 0, "Barrel palette button exists")
	var barrel := editor.place_item("prop_barrel", base + Vector3(3.0, 0.0, 6.0))
	check(barrel != null and barrel is VillageBarrel and barrel.get_parent() == editor.editor_root, "a barrel prop is placed in the live world")
	var stall := editor.place_item("prop_stall", base + Vector3(-8.0, 0.0, 6.0))
	check(stall != null and stall.get_parent() == editor.editor_root, "a market stall prop is placed in the live world")
	# Placed building from the build test is still in the world.
	check(editor.editor_root != null and first_city_building(editor.editor_root) != null, "the placed building is still in the live World")

# ------------------------------------- exit Developer Mode, normal gameplay ---

func test_exit_and_normal_gameplay() -> void:
	print("--- Exit Developer Mode and continue normal gameplay ---")
	var placed_b := first_city_building(editor.editor_root)
	var placed_count := editor.editor_root.get_child_count() if editor.editor_root != null else 0
	check(placed_b != null, "built building exists before leaving Developer Mode")
	# Close with the editor's own EXIT button.
	touch_tap(editor.exit_rect().get_center(), 81)
	await proc_frames(3)
	check(not editor.active and not editor.visible, "EXIT DEV MODE button closes the editor")
	check(not game.player_input.blocked and not game.player_input.editor_blocked, "player input is restored")
	check(not game.touch_controls.blocked, "touch controls are restored")
	check(hud.visible and hud.authorized, "Developer Mode button is visible on the normal gameplay screen again")
	check(is_instance_valid(placed_b) and placed_b.is_inside_tree() and placed_b.get_parent() == editor.editor_root, "built building stays in the live world after leaving Developer Mode")
	check(editor.editor_root.get_child_count() == placed_count, "all editor objects stay after leaving Developer Mode (%d)" % placed_count)
	# Normal gameplay: walk, and the character is not frozen.
	var p0: Vector3 = game.player.global_position
	Input.action_press("move_forward")
	await pframes(35)
	Input.action_release("move_forward")
	await pframes(10)
	check(game.player.global_position.distance_to(p0) > 0.15, "player walks again in normal gameplay (moved %.2f m)" % game.player.global_position.distance_to(p0))
	# Touch controls work again (on a phone the touch controls are always visible).
	var keep_vis2: bool = game.touch_controls.visible
	var keep_touch2 = game.player_input.touch
	game.player_input.touch = game.touch_controls
	game.touch_controls.visible = true
	game.touch_controls.move = Vector2(0.0, -1.0)
	var mv: Vector2 = game.player_input.move_vector()
	game.touch_controls.move = Vector2.ZERO
	game.touch_controls.visible = keep_vis2
	game.player_input.touch = keep_touch2
	check(mv.y < -0.5, "touch stick reaches the player again in normal gameplay")
	# Re-open with the HUD button; the built world is still there and editable.
	touch_tap(hud.button_rect().get_center(), 82)
	await proc_frames(3)
	check(editor.active, "Developer Mode opens again from the gameplay screen")
	check(editor.select_node(placed_b) and editor.selected == placed_b, "a building placed earlier can be selected again")
	check(editor.delete_selected(), "a placed building can be deleted after re-entering Developer Mode")
	await proc_frames(2)
	check(not is_instance_valid(placed_b), "deleted placed building is gone")
	touch_tap(hud.button_rect().get_center(), 83)
	await proc_frames(3)
	check(not editor.active and not game.player_input.blocked and not game.player_input.editor_blocked, "second tap on the Developer Mode button closes the editor again")
	# Interaction still works: the hint is alive and the game processes targets.
	check(game.hint != null and game.hint.text.length() > 0, "normal gameplay HUD hint is active again")
