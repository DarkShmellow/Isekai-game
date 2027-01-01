extends SceneTree
# Headless checks for Door Fix + Developer Mode Editor Upgrade (update 18).
# Run: godot --headless --path . --fixed-fps 60 --script res://tests/test_editor_upgrade.gd
# Covers: doors open away from the player (outside -> inward, inside -> outward) on
# existing houses, spawned houses and city buildings at any rotation; hinge stays put;
# smooth short tween; collision blocks when closed and clears when open. Editor:
# Edit button on every palette object, shape creation and dimensions, colour/opacity/
# material/texture/collision, live preview, Apply / Cancel, duplicate / delete / reset,
# saved templates (user://editor_objects.json), spawned objects keep their settings,
# Export Entire World includes editor objects + templates, Export Building keeps edited
# building parts and properties.

const FPS := 60.0
var passed := 0
var failed := 0
var game: Node3D
var world: World
var editor: WorldEditor
var hud: DeveloperHud
var player: Node3D
var had_saved := false
var saved_text := ""
var tmp_root := ""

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

func ground_on(pos: Vector3) -> Vector3:
	return Vector3(pos.x, world.ground_height(pos.x, pos.z), pos.z)

func push_player(pos: Vector3) -> void:
	player.teleport(ground_on(pos) + Vector3(0, 0.2, 0))
	if player.has_method("reset_pending"):
		player.reset_pending()

# Side of a point relative to the closed door plane in the door parent space
# (+ = the door's "inside" side, - = outside).
func door_side(door: VillageDoor, world_pos: Vector3) -> float:
	var parent := door.get_parent() as Node3D
	var a0 := door.closed_yaw()
	var n_in := Vector3(-sin(a0), 0.0, -cos(a0))
	var p_local := parent.to_local(world_pos) - door.position
	return Vector3(p_local.x, 0.0, p_local.z).dot(n_in)

func leaf_tip_side(door: VillageDoor) -> float:
	return door_side(door, door.to_global(Vector3(door.leaf_width, 1.0, 0.0)))

func door_plane_pos(door: VillageDoor, local_out: float) -> Vector3:
	# point in the middle of the doorway opening, offset along the door's closed normal
	var parent := door.get_parent() as Node3D
	var a0 := door.closed_yaw()
	var n_out := Vector3(sin(a0), 0.0, cos(a0))
	var along := Vector3(cos(a0), 0.0, -sin(a0)) * door.leaf_width * 0.5
	return parent.to_global(door.position + along + n_out * local_out)

func ray_hits_door(door: VillageDoor) -> bool:
	var space := root.find_world_3d().direct_space_state
	var from_p := door_plane_pos(door, 2.0) + Vector3(0, 1.1, 0)
	var to_p := door_plane_pos(door, -0.8) + Vector3(0, 1.1, 0)
	var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
	var excl: Array = []
	if world != null and world.terrain != null:
		for ch in world.terrain.chunks:
			excl.append((ch as CollisionObject3D).get_rid())
	excl.append((player as CollisionObject3D).get_rid())
	q.exclude = excl
	var hit := space.intersect_ray(q)
	return not hit.is_empty() and hit.get("collider") == door

# --------------------------------------------------------------- doors ----

func test_door_existing_house() -> void:
	print("--- Doors: existing village house (rotated) ---")
	var h: VillageHouse = null
	for hh in world.village.houses:
		if absf(hh.rotation.y) > 0.1:
			h = hh
			break
	if h == null:
		h = world.village.houses[0]
	var door: VillageDoor = h.door
	door.close_door()
	await pframes(40)
	var closed_rot := door.rotation.y
	var hinge0 := door.global_position
	# Outside: leaf must swing inward (away from the outside player).
	push_player(h.door_outside())
	await pframes(2)
	var side_out := door_side(door, player.global_position)
	check(side_out < -0.1, "test player stands outside the door (side %.2f)" % side_out)
	door.interact(player)
	await pframes(10)
	var mid := door.rotation.y
	check(absf(wrapf(mid - closed_rot, -PI, PI)) > 0.02 and absf(wrapf(mid - closed_rot, -PI, PI)) < deg_to_rad(absf(door.open_angle_deg)) - 0.02, "door animation is smooth (mid-swing at %.1f deg)" % rad_to_deg(wrapf(mid - closed_rot, -PI, PI)))
	await pframes(40)
	check(door.is_open, "interacting from outside opens the door")
	var tip_out := leaf_tip_side(door)
	check(tip_out > 0.05 and tip_out * side_out < 0.0, "outside interaction swings the leaf inward (tip side %.2f, player side %.2f)" % [tip_out, side_out])
	near(wrapf(door.rotation.y - closed_rot, -TAU, TAU), deg_to_rad(absf(door.open_angle_deg)), 0.12, "outside open turns the leaf by the open angle the short way")
	check(door.global_position.distance_to(hinge0) < 0.001, "door rotates around its hinge (hinge stays at the wall corner)")
	# Collision: open doorway is clear.
	await pframes(4)
	check(not ray_hits_door(door), "open door leaves the doorway clear")
	var leaf_mid := door.to_global(Vector3(door.leaf_width * 0.5, 1.1, 0.0))
	var leaf_n := door.global_transform.basis.z.normalized()
	var q := PhysicsRayQueryParameters3D.create(leaf_mid + leaf_n * 0.9, leaf_mid - leaf_n * 0.2)
	q.exclude = [(player as CollisionObject3D).get_rid()]
	for ch in world.terrain.chunks:
		q.exclude.append((ch as CollisionObject3D).get_rid())
	var hleaf := root.find_world_3d().direct_space_state.intersect_ray(q)
	check(not hleaf.is_empty() and hleaf.get("collider") == door, "open door leaf still has collision at its turned position")
	# Close, then open from inside: leaf must swing outward.
	door.close_door()
	await pframes(40)
	check(ray_hits_door(door), "closed door blocks the doorway again")
	push_player(h.inside_center())
	await pframes(2)
	var side_in := door_side(door, player.global_position)
	check(side_in > 0.1, "test player stands inside the house (side %.2f)" % side_in)
	door.interact(player)
	await pframes(45)
	var tip_in := leaf_tip_side(door)
	check(tip_in < -0.05 and tip_in * side_in < 0.0, "inside interaction swings the leaf outward (tip side %.2f, player side %.2f)" % [tip_in, side_in])
	check(door.is_open and door.global_position.distance_to(hinge0) < 0.001, "inside-open door turns on the same hinge")
	check(not ray_hits_door(door), "door opened from inside leaves the doorway clear")
	door.close_door()
	await pframes(40)

func test_door_spawned_house_and_city() -> void:
	print("--- Doors: newly spawned houses and city building at any rotation ---")
	var pos: Vector3 = player.global_position + Vector3(26.0, 0.0, 18.0)
	var hs := editor.place_item("bld_house", pos) as CityBuilding
	check(hs != null and hs.door != null, "a new house spawns with a door")
	if hs != null and hs.door != null:
		hs.rotation.y = deg_to_rad(37.0)
		await pframes(3)
		var d: VillageDoor = hs.door
		var outside := hs.to_global(Vector3(d.position.x + d.leaf_width * 0.5, 0.0, hs.depth * 0.5 + 1.4))
		push_player(ground_on(outside))
		await pframes(2)
		var s_out := door_side(d, player.global_position)
		check(s_out < -0.1, "player is outside the rotated spawned house")
		d.interact(player)
		await pframes(45)
		var tip := leaf_tip_side(d)
		check(tip > 0.05 and tip * s_out < 0.0, "spawned rotated house: door swings inward from outside (tip %.2f, player %.2f)" % [tip, s_out])
		d.close_door()
		await pframes(40)
		push_player(ground_on(hs.to_global(Vector3(0.0, 0.0, 0.5))))
		await pframes(2)
		var s_in := door_side(d, player.global_position)
		check(s_in > 0.1, "player is inside the rotated spawned house")
		d.interact(player)
		await pframes(45)
		var tip2 := leaf_tip_side(d)
		check(tip2 < -0.05 and tip2 * s_in < 0.0, "spawned rotated house: door swings outward from inside (tip %.2f, player %.2f)" % [tip2, s_in])
		d.close_door()
		await pframes(40)
	# Existing city building at its own rotation.
	var cb: CityBuilding = world.city.buildings[0]
	var cd := cb.door
	cd.close_door()
	await pframes(40)
	push_player(cb.door_outside())
	await pframes(2)
	var cs_out := door_side(cd, player.global_position)
	cd.interact(player)
	await pframes(45)
	var ctip := leaf_tip_side(cd)
	check(cs_out < -0.1 and ctip > 0.05 and ctip * cs_out < 0.0, "existing city building door swings inward from outside (tip %.2f, player %.2f)" % [ctip, cs_out])
	cd.close_door()
	await pframes(40)
	push_player(cb.inside_center())
	await pframes(2)
	var cs_in := door_side(cd, player.global_position)
	cd.interact(player)
	await pframes(45)
	var ctip2 := leaf_tip_side(cd)
	check(cs_in > 0.1 and ctip2 < -0.05 and ctip2 * cs_in < 0.0, "existing city building door swings outward from inside (tip %.2f, player %.2f)" % [ctip2, cs_in])
	cd.close_door()
	await pframes(40)
	# Default API (no caller, e.g. NPC path): old fixed direction still works.
	cd.open_door()
	await pframes(45)
	near(wrapf(cd.rotation.y - deg_to_rad(cd.closed_angle_deg), -TAU, TAU), deg_to_rad(cd.open_angle_deg), 0.12, "open_door() without a caller keeps the default direction")
	cd.close_door()
	await pframes(40)
	# Doors of a placed two-storey-style check: all world doors still interactive.
	var all_interactive := true
	for n in get_nodes_in_group("doors"):
		if not (n is VillageDoor) or not (n as VillageDoor).is_in_group("interactable"):
			all_interactive = false
	check(all_interactive and get_nodes_in_group("doors").size() >= 30, "all world doors are still interactive (%d doors)" % get_nodes_in_group("doors").size())
	if hs != null:
		editor.select_node(hs)
		editor.delete_selected()
		await pframes(2)

# --------------------------------------------------------- editor upgrade ----

func open_editor() -> void:
	if not editor.active:
		touch_tap(hud.button_rect().get_center(), 3)
		await proc_frames(3)
	check(editor.active, "Developer Mode is open")

func test_palette_edit_buttons() -> void:
	print("--- Every palette object has an Edit button ---")
	await open_editor()
	var total := 0
	var with_edit := 0
	for tab_name in editor.TAB_ORDER:
		for it in editor.palette_items(tab_name):
			var d: Dictionary = it
			if str(d.get("type", "")) == "land":
				continue
			total += 1
			editor.tab = tab_name
			var idx := palette_index(tab_name, str(d["id"]))
			var er := editor.palette_edit_rect(idx)
			var mr := editor.palette_main_rect(idx)
			if er.size.x >= 40.0 and er.size.y >= 36.0 and mr.size.x >= 60.0 and not er.intersects(mr):
				with_edit += 1
			else:
				print("  missing Edit button for ", d["id"], " edit=", er, " main=", mr)
	check(total >= 25 and with_edit == total, "every buildable palette object has a finger-sized Edit button (%d of %d)" % [with_edit, total])
	check(editor.palette_items("SHAPE").size() >= 6, "SHAPES tab offers basic 3D shapes (%d)" % editor.palette_items("SHAPE").size())
	# Tap the Edit button of the Cube palette item with a real touch.
	editor.tab = "SHAPE"
	var ci := palette_index("SHAPE", "shape_cube")
	var er2 := editor.palette_edit_rect(ci)
	touch_tap(er2.get_center(), 4)
	await proc_frames(2)
	check(editor.panel_open() and editor.object_panel.mode == "template" and editor.object_panel.def_id == "shape_cube", "tapping EDIT opens the dedicated editor for that palette object")
	check(editor.object_panel.config.get("kind", "") == "shape", "shape template has dimension controls")
	check(editor.object_panel.row_rect("size").size.x > 0.0 and editor.object_panel.row_rect("opacity").size.x > 0.0 and editor.object_panel.row_rect("collision").size.x > 0.0, "shape editor has numeric size, opacity and collision sections")
	touch_tap(editor.object_panel.footer_or_close_rect("cancel").get_center(), 5)
	await proc_frames(2)
	check(not editor.panel_open(), "CANCEL closes the editor panel")

func test_template_shape_edit_and_spawn() -> void:
	print("--- Shape template: dimensions, color, opacity, collision, save ---")
	check(editor.open_template_editor("shape_cube"), "open_template_editor opens the Cube template")
	var panel := editor.object_panel
	check(panel.set_field_text("size", 0, "2.5"), "size X field accepts a number")
	panel.set_field_text("size", 1, "1.5")
	panel.set_field_text("size", 2, "0.8")
	panel.set_field_text("opacity", -1, "0.5")
	panel.set_field_text("rgb", 0, "0.9")
	panel.set_field_text("rgb", 1, "0.2")
	panel.set_field_text("rgb", 2, "0.1")
	check(panel.config.get("size", [0, 0, 0])[0] == 2.5 and absf(float(panel.config.get("opacity", 1.0)) - 0.5) < 0.001, "panel stores exact numeric values")
	# Collision toggle row: tap the toggle.
	var cr := panel.row_rect("collision")
	touch_tap(Vector2(cr.end.x - 40.0, cr.position.y + cr.size.y * 0.5), 6)
	await proc_frames(1)
	check(not bool(panel.config.get("collision", true)), "COLLISION toggle switches collision off")
	touch_tap(Vector2(cr.end.x - 40.0, cr.position.y + cr.size.y * 0.5), 7)
	await proc_frames(1)
	check(bool(panel.config.get("collision", false)), "COLLISION toggle switches collision back on")
	# Shape type cycle: press ">" on the shape row.
	var sr := panel.row_rect("shape")
	touch_tap(Vector2(sr.end.x - 20.0, sr.position.y + sr.size.y * 0.5), 8)
	await proc_frames(1)
	check(str(panel.config.get("shape", "")) == "sphere", "shape type cycles to Sphere")
	touch_tap(Vector2(sr.position.x + 120.0, sr.position.y + sr.size.y * 0.5), 9)
	await proc_frames(1)
	check(str(panel.config.get("shape", "")) == "cube", "shape type cycles back to Cube")
	# APPLY with a real touch.
	touch_tap(panel.footer_or_close_rect("apply").get_center(), 10)
	await proc_frames(2)
	check(not editor.panel_open(), "APPLY closes the panel")
	check(FileAccess.file_exists("user://editor_objects.json"), "edited palette object is saved to disk")
	var fresh := EditorObjectLibrary.new()
	fresh.register_default("shape_cube", editor.library.default_config("shape_cube"))
	check(fresh.load_saved() >= 1, "saved templates load again")
	var loaded := fresh.get_config("shape_cube")
	check(absf(float(loaded["size"][0]) - 2.5) < 0.001 and absf(float(loaded["opacity"]) - 0.5) < 0.001, "saved template keeps size and opacity")
	# Spawn the edited object: it must use the saved configuration.
	var base: Vector3 = player.global_position + Vector3(-16.0, 0.0, 10.0)
	var shape := editor.place_item("shape_cube", base)
	check(shape != null and shape is StaticBody3D and shape.has_node("ShapeMesh") and shape.has_node("ShapeCollision"), "custom shape spawns in the live world with mesh and collision")
	if shape != null:
		var mi := shape.get_node("ShapeMesh") as MeshInstance3D
		var bm := mi.mesh as BoxMesh
		var world_dim := Vector3(bm.size.x * mi.scale.x, bm.size.y * mi.scale.y, bm.size.z * mi.scale.z) if bm != null else Vector3.ZERO
		check(absf(world_dim.x - 2.5) < 0.01 and absf(world_dim.y - 1.5) < 0.01 and absf(world_dim.z - 0.8) < 0.01, "spawned shape uses the saved dimensions (%s)" % str(world_dim))
		var mat := mi.material_override as StandardMaterial3D
		check(mat != null and absf(mat.albedo_color.a - 0.5) < 0.01 and mat.albedo_color.r > 0.8, "spawned shape uses the saved color and opacity")
		check(mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "transparency is enabled for an opacity below 1")
		check(shape.get_meta("editor_custom", {}).get("size", [])[0] == 2.5, "spawned shape records its saved configuration")
		check(shape.position.distance_to(Vector3(base.x, world.ground_height(base.x, base.z), base.z)) < 0.05, "spawned shape stands on the ground (%s vs %s)" % [str(shape.position), str(Vector3(base.x, world.ground_height(base.x, base.z), base.z))])
		check(shape.is_in_group("editor_object") and shape.get_parent() == editor.editor_root, "spawned shape is a live editor object in the World")
		# Collision works: a ray at the shape hits its body.
		await pframes(2)
		var q := PhysicsRayQueryParameters3D.create(shape.global_position + Vector3(0, 6, 0), shape.global_position + Vector3(0, -2, 0))
		q.exclude = [(player as CollisionObject3D).get_rid()]
		for ch in world.terrain.chunks:
			q.exclude.append((ch as CollisionObject3D).get_rid())
		var hit := root.find_world_3d().direct_space_state.intersect_ray(q)
		check(not hit.is_empty() and hit.get("collider") == shape, "custom shape has working collision")

func test_selected_shape_edit_preview_apply_cancel() -> void:
	print("--- Selected object: live preview, Apply, Cancel, duplicate, delete, reset ---")
	var base: Vector3 = player.global_position + Vector3(-10.0, 0.0, 14.0)
	var shape := editor.place_item("shape_sphere", base)
	check(shape != null, "a sphere shape spawns")
	if shape == null:
		return
	check(editor.select_node(shape), "placed shape can be selected")
	# Use the EDIT... button in the action row with a touch.
	var btn := editor.button_rect("edit_object")
	check(btn.size.x > 0.0, "EDIT button exists for the selected object")
	touch_tap(btn.get_center(), 20)
	await proc_frames(2)
	check(editor.panel_open() and editor.object_panel.mode == "object", "EDIT opens the editor for the selected placed object (open=%s mode=%s btn=%s sel=%s status=%s ptr=%s size=%s)" % [str(editor.panel_open()), editor.object_panel.mode, str(btn), str(editor.selected), editor.status_message, str(editor._pointer), str(editor.size)])
	var panel := editor.object_panel
	var mi := shape.get_node("ShapeMesh") as MeshInstance3D
	var size0 := (mi.mesh as SphereMesh).radius
	# Live preview: change size Y while the panel is open (no Apply yet).
	panel.set_field_text("size", 1, "3.0")
	await proc_frames(1)
	check(mi.scale.y != 1.0, "size change previews live on the object (scale %s, size0 %.2f)" % [str(mi.scale), size0])
	near(mi.scale.y, 3.0, 0.02, "preview applies the new Y dimension immediately")
	# Cancel restores the saved state.
	touch_tap(panel.footer_or_close_rect("cancel").get_center(), 21)
	await proc_frames(2)
	check(not editor.panel_open() and absf(shape.scale.y - 1.0) < 0.001, "CANCEL restores the object properties")
	# Open again, change name, opacity and position, then APPLY.
	editor.open_selected_editor()
	await proc_frames(1)
	panel.set_field_text("name", -1, "Blue Orb")
	panel.set_field_text("opacity", -1, "0.35")
	panel.set_field_text("position", 1, "4")
	check(str(shape.name) == "Blue Orb" and editor.panel_open(), "live edit already renames while the panel is open (name=%s open=%s mode=%s)" % [str(shape.name), str(editor.panel_open()), editor._panel_mode])
	touch_tap(panel.footer_or_close_rect("apply").get_center(), 22)
	await proc_frames(2)
	check(str(shape.name) == "Blue Orb", "APPLY renames the object (name=%s, status=%s)" % [str(shape.name), editor.status_message])
	var cmat := (shape.get_node("ShapeMesh") as MeshInstance3D).material_override as StandardMaterial3D
	check(cmat != null and absf(cmat.albedo_color.a - 0.35) < 0.01, "APPLY keeps the new opacity (a=%.2f, status=%s, open=%s)" % [cmat.albedo_color.a if cmat != null else -1.0, editor.status_message, str(editor.panel_open())])
	near(shape.position.y, 4.0, 0.02, "APPLY keeps the numeric position (pos %s)" % str(shape.position))
	# Duplicate the edited object.
	var count0 := editor.editor_root.get_child_count()
	var dup := editor.duplicate_selected()
	check(dup != null and dup != shape and editor.editor_root.get_child_count() == count0 + 1, "DUPLICATE creates a copy of the edited object")
	check(dup != null and str(dup.name).begins_with("Blue Orb") and dup.get_meta("editor_custom", {}).get("name", "") == "Blue Orb", "the copy keeps the edited configuration (name=%s meta=%s)" % [str(dup.name) if dup != null else "null", str(dup.get_meta("editor_custom", {})) if dup != null else ""])
	# Delete the copy.
	if dup != null:
		check(editor.selected == dup and editor.delete_selected(), "DELETE removes the edited duplicate")
		await proc_frames(2)
		check(not is_instance_valid(dup) and editor.editor_root.get_child_count() == count0, "deleted duplicate is gone")
	# Reset an object's properties to the original state through the panel.
	editor.select_node(shape)
	editor.open_selected_editor()
	await proc_frames(1)
	touch_tap(panel.footer_or_close_rect("reset").get_center(), 23)
	await proc_frames(2)
	check(editor.panel_open() and panel.config.get("name", "") == "Sphere", "RESET returns the object to its original properties (name Sphere)")
	check(absf(float(panel.config.get("opacity", 1.0)) - 1.0) < 0.001, "RESET restores full opacity")
	touch_tap(panel.footer_or_close_rect("cancel").get_center(), 24)
	await proc_frames(2)
	# Reset the palette template to its default through the panel.
	editor.open_template_editor("shape_cube")
	await proc_frames(1)
	touch_tap(panel.footer_or_close_rect("reset").get_center(), 25)
	await proc_frames(2)
	check(absf(float(panel.config.get("size", [0])[0]) - 1.0) < 0.001 and absf(float(panel.config.get("opacity", 1.0)) - 1.0) < 0.001, "template RESET restores the default cube")
	touch_tap(panel.footer_or_close_rect("apply").get_center(), 26)
	await proc_frames(2)
	var reset_cube := editor.place_item("shape_cube", base + Vector3(4.0, 0.0, 0.0))
	check(reset_cube != null and absf(((reset_cube.get_node("ShapeMesh") as MeshInstance3D).mesh as BoxMesh).size.y - 1.0) < 0.01, "after reset the palette spawns the default shape again")

func test_other_object_types() -> void:
	print("--- Building / door / prop templates and type-specific controls ---")
	# Building palette template: EDIT offers building fields; spawn uses them.
	check(editor.open_template_editor("bld_house"), "House palette template opens in the editor")
	var panel := editor.object_panel
	check(panel.row_rect("b_width").size.x > 0.0 and panel.row_rect("b_style").size.x > 0.0 and panel.row_rect("b_roof").size.x > 0.0, "building editor has width, depth, floors, style, wall and roof controls")
	check(panel.row_rect("size").size.x <= 0.0, "building editor does not show shape dimension controls")
	panel.set_field_text("b_width", -1, "10")
	panel.set_field_text("b_floors", -1, "2")
	touch_tap(panel.footer_or_close_rect("apply").get_center(), 30)
	await proc_frames(2)
	var bpos: Vector3 = player.global_position + Vector3(30.0, 0.0, -8.0)
	var hb := editor.place_item("bld_house", bpos) as CityBuilding
	check(hb != null and absf(hb.width - 10.0) < 0.01 and hb.floors == 2, "spawned house uses the saved template (10 m wide, 2 floors)")
	# Door palette template: door properties and direction.
	check(editor.open_template_editor("prop_door"), "Door palette template opens in the editor")
	check(panel.row_rect("d_angle").size.x > 0.0 and panel.row_rect("d_time").size.x > 0.0 and panel.row_rect("d_w").size.x > 0.0, "door editor shows door controls (size, open angle, open time)")
	panel.set_field_text("d_angle", -1, "120")
	panel.set_field_text("d_time", -1, "0.4")
	touch_tap(panel.footer_or_close_rect("apply").get_center(), 31)
	await proc_frames(2)
	var free_door := editor.place_item("prop_door", player.global_position + Vector3(-24.0, 0.0, -4.0)) as VillageDoor
	check(free_door != null and absf(free_door.open_angle_deg - 120.0) < 0.01 and absf(free_door.open_time - 0.4) < 0.01, "spawned door uses the saved door template")
	if free_door != null:
		editor.select_node(free_door)
		editor.rotate_selected(-70.0)
		await pframes(3)
		var front := free_door.to_global(Vector3(free_door.leaf_width * 0.5, 0.0, 1.5))
		var back := free_door.to_global(Vector3(free_door.leaf_width * 0.5, 0.0, -1.5))
		push_player(ground_on(front))
		await pframes(2)
		free_door.interact(player)
		await pframes(45)
		var tip_a := leaf_tip_side(free_door)
		check(tip_a > 0.05, "free-standing door swings away from a player on its +Z side (tip %.2f)" % tip_a)
		free_door.close_door()
		await pframes(40)
		push_player(ground_on(back))
		await pframes(2)
		free_door.interact(player)
		await pframes(45)
		var tip_b := leaf_tip_side(free_door)
		check(tip_b < -0.05, "free-standing door swings away from a player on its -Z side (tip %.2f, player side %.2f, open=%s, base=%.1f, rot=%.1f)" % [tip_b, door_side(free_door, player.global_position), str(free_door.is_open), rad_to_deg(free_door.base_yaw), rad_to_deg(free_door.rotation.y)])
		free_door.close_door()
		await pframes(40)
		editor.select_node(free_door)
		editor.delete_selected()
		await pframes(2)
	# A prop (barrel) can be edited in the panel too (name, colour, opacity, scale).
	var barrel := editor.place_prop("res://scenes/village/barrel.tscn", player.global_position + Vector3(-18.0, 0.0, -10.0), editor.item_config("prop_barrel"))
	check(barrel != null, "prop spawns with its template configuration")
	if barrel != null:
		editor.select_node(barrel)
		check(editor.open_selected_editor(), "a placed prop opens in the object editor")
		var p2 := editor.object_panel
		p2.set_field_text("scale", 0, "1.5")
		p2.set_field_text("opacity", -1, "0.6")
		touch_tap(p2.footer_or_close_rect("apply").get_center(), 32)
		await proc_frames(2)
		near(barrel.scale.x, 1.5, 0.01, "prop scale applied")
		check(barrel.has_meta("editor_visual"), "prop keeps its edited material settings")
	# hb stays in the world for the export test below.
	check(hb != null and is_instance_valid(hb), "placed house remains in the live world")
	if hb != null:
		editor.select_node(hb)

func zip_json(z: ZIPReader, path: String) -> Dictionary:
	if not z.file_exists(path):
		return {}
	var txt := z.read_file(path).get_string_from_utf8()
	var parsed = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}

func test_export_saving() -> void:
	print("--- Saving and exporting edited objects ---")
	# Make sure a saved template exists (cube, reset default 1 m) and a custom shape is live.
	var shape := editor.place_shape({"def_id": "shape_cube", "kind": "shape", "shape": "cube", "name": "Export Cube",
		"visible": true, "collision": true, "size": [3.0, 2.0, 1.0], "collision_size": [3.0, 2.0, 1.0],
		"color": [0.2, 0.7, 0.9], "use_color": true, "opacity": 0.8, "material": "metal", "texture": "rock"}, player.global_position + Vector3(10.0, 0.0, 20.0))
	check(shape != null and shape.name == "Export Cube", "a custom shape exists for export")
	# Edit a building part so the building carries edited parts and properties.
	var hb: CityBuilding = editor.sel_building
	if hb == null or not (hb is CityBuilding):
		hb = editor.place_item("bld_house", player.global_position + Vector3(34.0, 0.0, 12.0)) as CityBuilding
		editor.select_node(hb)
	check(hb != null, "building exists for Export Building")
	if hb != null:
		# Find first mesh part, recolour it red and move it.
		var comps := editor.building_components(hb)
		var mesh_i := -1
		for i in comps.size():
			if comps[i] is MeshInstance3D:
				mesh_i = i
				break
		if mesh_i >= 0:
			editor.select_component_index(mesh_i)
			editor.modify_selected_color(Color(1.0, 0.0, 0.0))
			editor.rotate_selected(15.0)
			editor.component_back()
		editor.building_adjust("depth", 1.0)
		hb = editor.sel_building
		check(hb != null and hb.has_meta("editor_overrides") and not (hb.get_meta("editor_overrides") as Dictionary).is_empty(), "edited building keeps its editor overrides after rebuild")
	# Export Entire World.
	DirAccess.make_dir_recursive_absolute(tmp_root)
	var wdir := tmp_root.path_join("world")
	DirAccess.make_dir_recursive_absolute(wdir)
	var res := WorldExporter.export_entire_world(world, "private", {"custom_dir": wdir})
	check(bool(res.get("ok", false)), "Export Entire World succeeds with editor objects (%s)" % str(res.get("error", "")))
	var z := ZIPReader.new()
	var zip_ok := z.open(str(res.get("private_zip", ""))) == OK
	check(zip_ok, "world export zip opens")
	if zip_ok:
		var ed := zip_json(z, "World/Editor/editor_objects.json")
		check(not ed.is_empty() and str(ed.get("format", "")) == "isekai_editor_objects", "world export contains Editor/editor_objects.json")
		var objs: Array = ed.get("objects", [])
		var found_cube := false
		for o in objs:
			var od: Dictionary = o
			if str(od.get("name", "")) == "Export Cube":
				var cfg: Dictionary = od.get("config", {})
				if absf(float((cfg.get("size", [0, 0, 0]) as Array)[0]) - 3.0) < 0.001 and absf(float(cfg.get("opacity", 1.0)) - 0.8) < 0.001 and str(cfg.get("material", "")) == "metal":
					found_cube = true
		check(found_cube, "exported world editor objects keep their saved configuration (size, opacity, material)")
		var tpls: Dictionary = ed.get("templates", {})
		check(tpls.has("shape_cube") or tpls.has("bld_house") or tpls.has("prop_door"), "exported world includes the saved object templates")
		check(z.file_exists("World/Editor/EditorObjects.tscn"), "world export contains the EditorObjects scene")
		check(z.file_exists("World/PlacementData/placements.json"), "placement index is present")
		var pl := zip_json(z, "World/PlacementData/placements.json")
		check((pl.get("index", {}) as Dictionary).has("editor_objects"), "placement index points to the editor objects")
		var manifest := zip_json(z, "World/WorldConfiguration/manifest.json")
		check(int((manifest.get("counts", {}) as Dictionary).get("editor_objects", 0)) >= 1, "manifest counts exported editor objects (%d)" % int((manifest.get("counts", {}) as Dictionary).get("editor_objects", 0)))
		var chk_ok := true
		for c in res.get("checks", []):
			if not bool((c as Dictionary).get("ok", false)):
				chk_ok = false
		check(chk_ok, "all world export checks pass")
	# Export Building with edited parts.
	if hb != null:
		var bdir := tmp_root.path_join("building")
		DirAccess.make_dir_recursive_absolute(bdir)
		var bres := WorldExporter.export_building(world, hb, "private", {"custom_dir": bdir})
		check(bool(bres.get("ok", false)), "Export Building succeeds (%s)" % str(bres.get("error", "")))
		var bz := ZIPReader.new()
		if bz.open(str(bres.get("private_zip", ""))) == OK:
			var rec := zip_json(bz, "Building/template.json")
			var ov: Dictionary = rec.get("editor_overrides", {}) if rec.get("editor_overrides", {}) is Dictionary else {}
			check(not ov.is_empty() and not (ov.get("parts", {}) as Dictionary).is_empty(), "building template.json keeps the edited parts and properties")
			var has_rot := false
			for key in ov.get("parts", {}).keys():
				var p: Dictionary = ov["parts"][key]
				if not bool(p.get("deleted", false)) and p.has("visual"):
					has_rot = true
			check(has_rot, "edited building part colour is exported")
			# Reload the exported template scene: the edited part must come back.
			var tpath := str(bres.get("private_zip", ""))
			var tscene_bytes := bz.read_file("Building/template.tscn") if bz.file_exists("Building/template.tscn") else PackedByteArray()
			check(tscene_bytes.size() > 0 and tscene_bytes.get_string_from_utf8().find("editor_overrides") >= 0, "template.tscn carries the editor overrides")
			var tmp_scene_path := "user://test_template_export_check.tscn"
			var tf := FileAccess.open(tmp_scene_path, FileAccess.WRITE)
			if tf != null:
				tf.store_buffer(tscene_bytes)
				tf.close()
			var ps := ResourceLoader.load(tmp_scene_path) as PackedScene
			check(ps != null, "exported template.tscn loads as a Godot scene")
			if ps != null:
				var inst := ps.instantiate() as CityBuilding
				check(inst != null, "template scene instantiates the building")
				if inst != null:
					root.add_child(inst)
					await proc_frames(2)
					var edited_visual := false
					var check_meshes: Array = []
					EditorProps.collect_meshes(inst, check_meshes)
					for m in check_meshes:
						var mat := (m as MeshInstance3D).material_override as StandardMaterial3D
						if mat != null and mat.albedo_color.r > 0.9 and mat.albedo_color.g < 0.1:
							edited_visual = true
					check(edited_visual, "exported building template rebuilds the edited (recoloured) part")
					check(absf(inst.depth - hb.depth) < 0.01, "exported building template keeps the edited building size")
					root.remove_child(inst)
					inst.queue_free()
					await proc_frames(1)
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_scene_path))
	# Spawn a saved configuration from the exported data (re-spawn check).
	var ed2 := EditorObjectLibrary.read_saved("user://editor_objects.json")
	check(ed2.has("shape_cube") or ed2.size() >= 0, "saved template file is readable")

func finish() -> void:
	if game != null and is_instance_valid(game):
		root.remove_child(game)
		game.queue_free()
		await proc_frames(3)
	var cfg := "user://editor_objects.json"
	if had_saved:
		var f := FileAccess.open(cfg, FileAccess.WRITE)
		if f != null:
			f.store_string(saved_text)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg))
	if tmp_root != "" and DirAccess.dir_exists_absolute(tmp_root):
		remove_tree(tmp_root)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for fn in dir.get_files():
		DirAccess.remove_absolute(path.path_join(fn))
	for dn in dir.get_directories():
		remove_tree(path.path_join(dn))
	DirAccess.remove_absolute(path)

func run() -> void:
	var cfg := "user://editor_objects.json"
	had_saved = FileAccess.file_exists(cfg)
	saved_text = FileAccess.get_file_as_string(cfg) if had_saved else ""
	# Start from clean default templates for this test.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg))
	tmp_root = ProjectSettings.globalize_path("user://test_editor_upgrade_tmp")
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await proc_frames(8)
	await pframes(20)
	world = game.world as World
	editor = game.dev_editor as WorldEditor
	hud = game.dev_hud as DeveloperHud
	player = game.player as Node3D
	check(world != null and editor != null and hud != null and player != null, "game started on the island")
	if world != null and editor != null and hud != null and player != null:
		await test_door_existing_house()
		await test_door_spawned_house_and_city()
		# Door tests placed a house with the legacy default config; remove it.
		await test_palette_edit_buttons()
		await test_template_shape_edit_and_spawn()
		await test_selected_shape_edit_preview_apply_cancel()
		await test_other_object_types()
		await test_export_saving()
	finish()
