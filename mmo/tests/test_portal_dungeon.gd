extends SceneTree
# Headless checks for Portal Travel update (update 13):
#   - the existing portal works and has ONE fixed dungeon destination
#   - the player keeps character and state and lands on the dungeon spawn point
#   - the island world is unloaded (no hidden background world / NPCs / processing)
#   - the dungeon is clean and cheap (no island objects)
#   - graphics settings now lower the real rendering load (render distance culling)
# Run: godot --headless --path . --fixed-fps 60 --script res://tests/test_portal_dungeon.gd

var passed := 0
var failed := 0

func _initialize() -> void:
	await run()

func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

func pframes(n: int) -> void:
	for i in n:
		await physics_frame

func proc_frames(n: int) -> void:
	for i in n:
		await process_frame

func count_nodes(n: Node, out: Dictionary) -> void:
	out["nodes"] += 1
	if n is CollisionObject3D:
		out["collision"] += 1
	if n is MeshInstance3D:
		out["mesh"] += 1
	if n is CollisionShape3D:
		out["shapes"] += 1
	if n.get_script() != null and n.is_processing():
		out["processing"] += 1
	if n.get_script() != null and n.is_physics_processing():
		out["physics"] += 1
	for c in n.get_children():
		count_nodes(c, out)

func find_type(n: Node, cls: String) -> Array:
	var out: Array = []
	for c in n.find_children("*", cls, true, false):
		out.append(c)
	return out

func measure_frame_ms(frames := 90) -> float:
	for i in 6:
		await process_frame
	var t := Time.get_ticks_usec()
	for i in frames:
		await process_frame
	return float(Time.get_ticks_usec() - t) / 1000.0 / float(frames)

func count_visible_chunks(system: Node, key := "visible") -> int:
	var n := 0
	for k in system.chunks:
		var c: Node3D = system.chunks[k]
		if c != null and is_instance_valid(c) and c.visible:
			n += 1
	return n

# Open the game once, walk through the portal with the real USE path, return the facts.
func open_game_and_travel(use_real_input: bool) -> Dictionary:
	var game := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await proc_frames(8)
	var world: World = game.get_node("World") as World
	var player: Player = game.player
	var rig: CameraRig = game.camera_rig
	var out := {"game": game, "ok": false}
	# ---- 1. performance settings really cull the island ----
	var sm: SettingsMenu = game.settings_menu
	var save_before := sm.settings.duplicate()
	var cam := rig.get_camera()
	# render distance 360 m (default)
	sm.set_render_distance(360.0)
	await proc_frames(2)
	# let the grass / cover streamers fill their tiles around the camera
	for i in 60:
		world.grass.refresh()
		world.ground_cover.refresh()
		await proc_frames(1)
	var veg_far := count_visible_chunks(world.vegetation)
	var rocks_far := count_visible_chunks(world.env_objects)
	var ter_far := 0
	for c in world.terrain.chunks:
		if c.mesh_instance.visible:
			ter_far += 1
	var grass_far := 0
	for k in world.grass.tiles:
		if world.grass.tiles[k] != null:
			grass_far += 1
	var cover_far := 0
	for k in world.ground_cover.tiles:
		if world.ground_cover.tiles[k] != null:
			cover_far += 1
	# render distance 50 m (lowest)
	sm.set_render_distance(50.0)
	await proc_frames(3)
	var veg_near := count_visible_chunks(world.vegetation)
	var rocks_near := count_visible_chunks(world.env_objects)
	var ter_near := 0
	for c in world.terrain.chunks:
		if c.mesh_instance.visible:
			ter_near += 1
	# let the grass / cover streamers drop the far tiles to the new smaller area
	for i in 60:
		world.grass.refresh()
		world.ground_cover.refresh()
		await proc_frames(1)
	var grass_near := 0
	for k in world.grass.tiles:
		if world.grass.tiles[k] != null:
			grass_near += 1
	var cover_near := 0
	for k in world.ground_cover.tiles:
		if world.ground_cover.tiles[k] != null:
			cover_near += 1
	var solid_off := 0
	for c in world.terrain.chunks:
		if c.shape_node != null and c.shape_node.disabled:
			solid_off += 1
	out["perf"] = {"veg_far": veg_far, "veg_near": veg_near, "rocks_far": rocks_far, "rocks_near": rocks_near,
		"ter_far": ter_far, "ter_near": ter_near, "grass_far": grass_far, "grass_near": grass_near,
		"cover_far": cover_far, "cover_near": cover_near, "solid_off": solid_off}
	check(veg_near < veg_far and veg_near > 0, "perf: low render distance hides far tree chunks (%d vs %d visible at 360 m)" % [veg_near, veg_far])
	check(rocks_near < rocks_far and rocks_near > 0, "perf: low render distance hides far rock chunks (%d vs %d)" % [rocks_near, rocks_far])
	check(ter_near < ter_far and ter_near > 0, "perf: low render distance hides far terrain chunks (%d vs %d)" % [ter_near, ter_far])
	check(grass_near > 0 and grass_near <= grass_far, "perf: low render distance does not grow the grass workload (%d vs %d tiles)" % [grass_near, grass_far])
	check(cover_near > 0 and cover_near <= cover_far, "perf: low render distance does not grow the ground cover workload (%d vs %d tiles)" % [cover_near, cover_far])
	check(solid_off > 0, "perf: far terrain chunks switch their collision off (%d chunks, physics gets lighter)" % solid_off)
	# set a mid render distance for the transition test
	sm.set_render_distance(120.0)
	await proc_frames(2)
	save_before = sm.settings.duplicate()

	# ---- 2. portal is interactive and linked to ONE fixed dungeon ----
	var portal: PortalStructure = world.portal
	var link := PortalLink.link_for(portal.portal_id)
	out["portal_scene"] = portal.destination_scene
	out["portal_spawn"] = portal.destination_spawn
	out["portal_id"] = portal.portal_id
	check(portal.is_in_group("interactable") and portal.can_interact(player), "portal: existing portal is now usable (in interactable group, can_interact)")
	check(portal.destination_scene == PortalLink.DUNGEON_FIRST_SCENE and portal.destination_scene == "res://scenes/dungeon/dungeon.tscn", "portal: linked to its ONE fixed dungeon scene (%s)" % portal.destination_scene)
	check(portal.destination_spawn == "entrance" and DungeonLayout.has_spawn(portal.destination_spawn), "portal: linked to a fixed dungeon spawn point (%s)" % portal.destination_spawn)
	check(not link.is_empty() and str(link["scene"]) == portal.destination_scene and str(link["spawn"]) == portal.destination_spawn, "portal: destination comes from the PortalLink registry")
	var reg_src := FileAccess.get_file_as_string("res://scripts/world/portal/portal_link.gd")
	check(not reg_src.contains("randi") and not reg_src.contains("randf") and not reg_src.contains("pick_random"), "portal: no random destination selection exists in the registry")
	check(PortalLink.link_for("unknown_portal_id").is_empty(), "portal: unknown portal IDs get no destination (safe)")
	check(portal.interact_hint().contains("portal"), "portal: shows a clear USE hint (%s)" % portal.interact_hint())

	# ---- 3. stand on the portal dais, set player state, press USE ----
	player.teleport(portal.portal_center + Vector3(0.0, 0.06, 0.0))
	rig.set_mode(CameraRig.Mode.SHIFT_LOCK)
	rig.yaw = 0.73
	rig.pitch = -0.21
	player.facing_yaw = 1.17
	# Stand-in for future character systems: plain data on the persistent Player node.
	player.set_meta("test_equipment", {"weapon": "iron sword", "armor": "traveler cloak"})
	player.set_meta("test_progress", {"level": 7, "xp": 340})
	await pframes(30)
	await proc_frames(2)
	var target: Node = game.get_interact_target()
	out["target"] = target
	check(target == portal, "portal: standing at the portal makes it the USE target (%s)" % (str(target.name) if target != null else "none"))
	var hint_label: Label = game.get_node("UI/Hint") as Label
	check(hint_label.text.contains("enter the portal"), "portal: on-screen hint shows the portal action")
	# Actual state right before the transition (SHIFT_LOCK turns the character to the camera)
	var state_before := {"mode": rig.mode, "yaw": rig.yaw, "pitch": rig.pitch, "facing": player.facing_yaw}
	# Facts before the transition
	var player_before: Player = player
	var old_world: World = world
	var old_terrain: Terrain = world.terrain
	var old_grass: GrassField = world.grass
	var old_people := get_nodes_in_group("npcs").size()
	var old_doors := get_nodes_in_group("doors").size()
	out["old_counts"] = {"nodes": 0, "collision": 0, "mesh": 0, "shapes": 0, "processing": 0, "physics": 0}
	count_nodes(old_world, out["old_counts"])
	out["people_before"] = old_people
	check(old_people >= 20 and old_doors >= 30, "before travel: island has its people (%d) and doors (%d)" % [old_people, old_doors])
	var world_frame_ms := await measure_frame_ms(60)
	out["world_frame_ms"] = world_frame_ms
	# Use: real input event path (touch/USE latches -> PlayerInput -> Game -> portal.interact)
	if use_real_input:
		var ev := InputEventAction.new()
		ev.action = "interact"
		ev.pressed = true
		Input.parse_input_event(ev)
		await proc_frames(3)
	else:
		out["direct_result"] = portal.interact(player)
	await proc_frames(4)
	# ---- 4. the dungeon is loaded, the island is gone ----
	var dungeon: Dungeon = game.dungeon as Dungeon
	var ok_d: bool = dungeon != null and game.dimension == dungeon and game.world == null
	check(ok_d, "travel: the portal sent the player into the Dungeon dimension")
	if not ok_d:
		out["ok"] = false
		return out
	check(dungeon.scene_file_path == "res://scenes/dungeon/dungeon.tscn" and dungeon.get_parent() == game and dungeon.name == "Dungeon", "travel: the loaded scene is the separate dungeon scene (res://scenes/dungeon/dungeon.tscn)")
	check(game.get_node_or_null("World") == null and not is_instance_valid(old_world) and not is_instance_valid(old_terrain), "unload: the old island World is removed from the tree and freed (no hidden main island)")
	check(not is_instance_valid(old_grass) and game.village_life == null and game.city_life == null, "unload: island grass and island NPC managers are freed with the world")
	check(find_type(root, "Terrain").is_empty() and find_type(root, "GrassField").is_empty() and find_type(root, "GroundCover").is_empty() and find_type(root, "VegetationSystem").is_empty() and find_type(root, "EnvironmentObjectSystem").is_empty(), "unload: no island terrain, grass, cover, trees or rocks remain in the tree")
	check(get_nodes_in_group("npcs").is_empty() and get_nodes_in_group("doors").is_empty() and get_nodes_in_group("vegetation").is_empty() and get_nodes_in_group("environment_objects").is_empty() and get_nodes_in_group("interactable").is_empty(), "unload: island NPCs, doors, trees, rocks, portal and interactables are gone from the groups")
	# ---- 5. spawn point and player state ----
	var spawn_want := DungeonLayout.spawn_position("entrance")
	check(player == player_before and player.get_parent() == game, "state: the SAME player character node is kept (not recreated)")
	check(player.global_position.distance_to(game.dimension.get_spawn_position("entrance")) < 1.2 and game.dimension.get_spawn_position("entrance").distance_to(spawn_want) < 0.01, "spawn: player appears at the dungeon entrance spawn point (%s)" % str(player.global_position))
	await pframes(30)
	check(player.is_on_floor() and absf(player.global_position.y - spawn_want.y) < 0.6 and player.global_position.y > -0.5, "spawn: player stands on the dungeon floor (y=%.2f, on_floor=%s)" % [player.global_position.y, str(player.is_on_floor())])
	var eq: Dictionary = player.get_meta("test_equipment")
	var pr: Dictionary = player.get_meta("test_progress")
	check(str(eq.get("weapon", "")) == "iron sword" and str(eq.get("armor", "")) == "traveler cloak" and int(pr.get("level", 0)) == 7 and int(pr.get("xp", 0)) == 340, "state: player data (equipment and progression data on the character) is preserved")
	check(rig.mode == state_before["mode"] and is_equal_approx(rig.yaw, state_before["yaw"]) and is_equal_approx(rig.pitch, state_before["pitch"]) and absf(angle_difference(player.facing_yaw, state_before["facing"])) < 0.01, "state: camera mode (%s), camera angles (yaw %.2f, pitch %.2f) and facing (%.2f) are preserved" % [str(rig.mode), rig.yaw, rig.pitch, player.facing_yaw])
	check(rig.get_camera().current and game.get_viewport().get_camera_3d() == rig.get_camera(), "state: the same player camera is active in the dungeon")
	check(is_equal_approx(rig.get_camera().far, 120.0) and sm.world == dungeon and sm.settings == save_before, "state: the same graphics settings stay applied in the dungeon (render distance %.0f m)" % rig.get_camera().far)
	# ---- 6. dungeon environment: clean and separate ----
	check(dungeon.rooms_built >= 1 and dungeon.structure != null and dungeon.structure.get_child_count() > 20, "dungeon: placeholder hall structure is built with solid parts (%d children)" % dungeon.structure.get_child_count())
	check(not dungeon.markers_root.get_node_or_null("Spawn_entrance") == null and dungeon.spawns.has("entrance"), "dungeon: has its own spawn marker nodes (Spawn_entrance)")
	check(dungeon.sun != null and dungeon.world_environment != null and dungeon.world_environment.get_parent() == dungeon.sky_root, "dungeon: has its own lights and environment, separate from the world sky")
	check(dungeon.torch_lights.size() >= 2, "dungeon: placeholder torch lights exist (%d)" % dungeon.torch_lights.size())
	check(not dungeon.has_method("blocks_ground") and dungeon.get("grass") == null and dungeon.get("village") == null and dungeon.get("city") == null and dungeon.get("vegetation") == null, "dungeon: no island systems exist on the dungeon dimension (world does not leak in)")
	var dcount := {"nodes": 0, "collision": 0, "mesh": 0, "shapes": 0, "processing": 0, "physics": 0}
	count_nodes(dungeon, dcount)
	var gcount := {"nodes": 0, "collision": 0, "mesh": 0, "shapes": 0, "processing": 0, "physics": 0}
	count_nodes(game, gcount)
	out["dungeon_counts"] = dcount
	out["game_counts"] = gcount
	# Update 15: the dungeon is now a generated run (entrance, hallways, encounter rooms,
	# boss room, gates, enemies), so the limits scale with the run, still far below the island.
	check(int(gcount["nodes"]) < 1200 and int(gcount["collision"]) < 40 and int(gcount["physics"]) < 40, "dungeon: total scene is small and light (%d nodes, %d collision bodies, %d physics scripts, %d processing scripts)" % [gcount["nodes"], gcount["collision"], gcount["physics"], gcount["processing"]])
	check(int(gcount["nodes"]) * 20 < int(out["old_counts"]["nodes"]), "dungeon: far fewer nodes than the island (%d vs %d)" % [gcount["nodes"], out["old_counts"]["nodes"]])
	# ---- 7. CPU frame cost in the dungeon vs the island ----
	await pframes(90)
	var dungeon_frame_ms := await measure_frame_ms(120)
	out["dungeon_frame_ms"] = dungeon_frame_ms
	print("PERF world_frame_ms=%.2f dungeon_frame_ms=%.2f world_nodes=%d dungeon_game_nodes=%d" % [world_frame_ms, dungeon_frame_ms, int(out["old_counts"]["nodes"]), int(gcount["nodes"])])
	check(dungeon_frame_ms <= world_frame_ms + 0.5, "perf: dungeon CPU frame cost is not higher than the island (%.2f ms vs %.2f ms headless)" % [dungeon_frame_ms, world_frame_ms])
	out["ok"] = true
	return out

func run() -> void:
	print("Portal Travel tests: start")
	# Save the user settings around the run (the test changes render distance on purpose).
	var cfg_path := "user://settings.cfg"
	var had_cfg := FileAccess.file_exists(cfg_path)
	var cfg_text := FileAccess.get_file_as_string(cfg_path) if had_cfg else ""
	var g1: Dictionary = await open_game_and_travel(true)
	if bool(g1.get("ok", false)):
		var game: Node = g1["game"]
		root.remove_child(game)
		game.queue_free()
		await proc_frames(3)
	else:
		check(false, "first portal run did not reach the dungeon")
		if g1.has("game") and is_instance_valid(g1["game"]):
			g1["game"].queue_free()
			await proc_frames(2)
	# ---- 8. a second fresh game: the same portal goes to the same dungeon and spawn ----
	var g2: Dictionary = await open_game_and_travel(false)
	check(bool(g2.get("ok", false)), "repeat: a second run through the portal also reaches the dungeon")
	if bool(g2.get("ok", false)):
		check(g2.get("portal_scene") == g1.get("portal_scene") and g2.get("portal_spawn") == g1.get("portal_spawn") and g2.get("portal_scene") == PortalLink.DUNGEON_FIRST_SCENE and g2.get("portal_spawn") == "entrance", "repeat: destination scene and spawn are identical every time (%s, %s)" % [str(g2.get("portal_scene")), str(g2.get("portal_spawn"))])
		var game2: Node = g2["game"]
		game2.queue_free()
		await proc_frames(3)
	# restore saved settings
	if had_cfg:
		var f := FileAccess.open(cfg_path, FileAccess.WRITE)
		if f != null:
			f.store_string(cfg_text)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	# ---- 9. future compatibility (registry, not hard-coded in the portal) ----
	var portal_src := FileAccess.get_file_as_string("res://scripts/world/portal/portal_structure.gd")
	check(not portal_src.contains("dungeon.tscn") and portal_src.contains("PortalLink.link_for"), "future: port structure has no hard-coded dungeon; destination comes from PortalLink (different portals can link to different scenes)")
	check(PortalLink.LINKS.size() >= 1 and str(PortalLink.LINKS[PortalLink.PORTAL_AURELIA_SOUTH]["scene"]) == "res://scenes/dungeon/dungeon.tscn", "future: one portal entry exists for this update (only the existing portal is required)")
	check(FileAccess.file_exists("res://scenes/dungeon/dungeon.tscn") and FileAccess.file_exists("res://main.tscn") and PortalLink.DUNGEON_FIRST_SCENE != "res://main.tscn" and PortalLink.DUNGEON_FIRST_SCENE != "res://scenes/world.tscn", "future: dungeon dimension is its own scene, separate from the main island scene")
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
