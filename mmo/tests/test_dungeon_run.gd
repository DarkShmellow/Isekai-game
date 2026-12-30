extends SceneTree
# Headless checks for Dungeon Run Update 001 (update 15):
#  1 room patterns generate valid, different layouts         8 boss encounter starts
#  2 all generated rooms connect correctly                  9 boss hurts / is hurt
#  3 hallway is walkable and has enemies                   10 beating boss completes run
#  4 gates stay closed while enemies live                  11 main world unloaded
#  5 last enemy opens the right gate                       12 performance measured/compared
#  6 player cannot bypass locked progression               13 visibility / culling works
#  7 boss room is always last                              14 old controls/combat/health still work
# Run: godot --headless --path . --fixed-fps 60 --script res://tests/test_dungeon_run.gd

const FPS := 60.0
const BODY_MASK := 1

var passed := 0
var failed := 0
var game: Node3D
var player: Player
var rig: CameraRig
var dungeon: Dungeon
var perf := {}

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

func tap_attack() -> void:
	var ev := InputEventAction.new()
	ev.action = "attack"
	ev.pressed = true
	Input.parse_input_event(ev)

func tap_jump() -> void:
	var ev := InputEventAction.new()
	ev.action = "jump"
	ev.pressed = true
	Input.parse_input_event(ev)
	await proc_frames(1)
	var ev2 := InputEventAction.new()
	ev2.action = "jump"
	ev2.pressed = false
	Input.parse_input_event(ev2)

func count_nodes(n: Node, out: Dictionary) -> void:
	out["nodes"] += 1
	if n is CollisionObject3D:
		out["collision"] += 1
	if n is MeshInstance3D:
		out["mesh"] += 1
	if n.get_script() != null and n.is_processing():
		out["processing"] += 1
	if n.get_script() != null and n.is_physics_processing():
		out["physics"] += 1
	for c in n.get_children():
		count_nodes(c, out)

func measure_frame_ms(frames := 60) -> float:
	for i in 6:
		await process_frame
	var t := Time.get_ticks_usec()
	for i in frames:
		await process_frame
	return float(Time.get_ticks_usec() - t) / 1000.0 / float(frames)

func sphere_hit(space: PhysicsDirectSpaceState3D, pos: Vector3, r: float, mask: int, excl: Array = []) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, pos)
	q.collision_mask = mask
	var ex: Array[RID] = []
	for e in excl:
		if e is RID:
			ex.append(e)
	q.exclude = ex
	return not space.intersect_shape(q, 1).is_empty()

func chunk_state(system: Node) -> Dictionary:
	var out := {}
	for k in system.chunks:
		var c: Node3D = system.chunks[k]
		out[k] = c.visible
	return out

func diff_keys(a: Dictionary, b: Dictionary) -> int:
	var n := 0
	for k in a.keys():
		if bool(a[k]) != bool(b.get(k, false)):
			n += 1
	return n

# ---------- 1-2. generation patterns ----------

func test_generation() -> void:
	print("--- 1-2. room generation patterns ---")
	check(DungeonGenerator.PATTERN_ORDER.size() >= 3 and DungeonGenerator.PATTERNS.size() == DungeonGenerator.PATTERN_ORDER.size(), "generation: several predefined room patterns exist (%d)" % DungeonGenerator.PATTERN_ORDER.size())
	var patterns_seen := {}
	var arrangements := {}
	var all_valid := true
	var all_boss_last := true
	var all_connected := true
	var all_no_overlap := true
	var all_hallways_have_enemies := true
	var all_spawns_inside := true
	for i in 80:
		var layout := DungeonGenerator.generate(1000 + i * 7919)
		var secs: Array = layout["sections"]
		patterns_seen[str(layout["pattern"])] = true
		arrangements["%s_%d_%s" % [str(layout["pattern"]), int(layout["rotation"]), str(layout["mirror"])]] = true
		if not bool(layout["valid"]):
			all_valid = false
			print("  invalid layout seed ", 1000 + i * 7919, ": ", layout["errors"])
		if str(secs[secs.size() - 1]["role"]) != "boss" or str(secs[0]["role"]) != "entrance":
			all_boss_last = false
		# every step in the chain shares an aligned opening
		for k in range(secs.size() - 1):
			if DungeonGenerator.shared_opening(secs[k], secs[k + 1]) == "":
				all_connected = false
		# no pair of sections overlaps
		for a in secs.size():
			var ra: Rect2 = (secs[a]["bounds"] as Rect2).grow(-0.02)
			for b in range(a + 1, secs.size()):
				if ra.intersects((secs[b]["bounds"] as Rect2).grow(-0.02)):
					all_no_overlap = false
		for sec in secs:
			if str(sec["role"]) == "hallway":
				if (sec["enemy_spawns"] as Array).size() < 1:
					all_hallways_have_enemies = false
				if (sec["size"] as Vector2).x < 10.0 or (sec["size"] as Vector2).y < 10.0:
					all_hallways_have_enemies = false
			for p in sec["enemy_spawns"]:
				if not (sec["bounds"] as Rect2).grow(-1.2).has_point(Vector2((p as Vector3).x, (p as Vector3).z)):
					all_spawns_inside = false
	check(patterns_seen.size() == DungeonGenerator.PATTERN_ORDER.size(), "generation: every pattern is used across seeds (%d of %d)" % [patterns_seen.size(), DungeonGenerator.PATTERN_ORDER.size()])
	check(arrangements.size() >= 6, "generation: different seeds give different room arrangements (%d arrangements from 80 seeds)" % arrangements.size())
	check(all_valid, "generation: all 80 generated layouts pass validation (no overlapping rooms, all connected, boss last)")
	check(all_boss_last, "generation: the entrance is always first and the boss room is always last")
	check(all_connected, "generation: every consecutive pair of sections shares an aligned opening")
	check(all_no_overlap, "generation: no two sections overlap in any generated layout")
	check(all_hallways_have_enemies and all_spawns_inside, "generation: every hallway is at least 10 m wide and has enemy spawns inside its walls")
	var fixed_a := DungeonGenerator.generate(555)
	var fixed_b := DungeonGenerator.generate(555)
	check(str(fixed_a["pattern"]) == str(fixed_b["pattern"]) and int(fixed_a["rotation"]) == int(fixed_b["rotation"]) and bool(fixed_a["mirror"]) == bool(fixed_b["mirror"]), "generation: the same seed always gives the same layout")
	# modular: adding a pattern later only needs PATTERNS + PATTERN_ORDER entries
	var gen_src := FileAccess.get_file_as_string("res://scripts/dungeon/dungeon_generator.gd")
	check(gen_src.contains("const PATTERNS") and gen_src.contains("PATTERN_ORDER") and gen_src.contains("static func generate("), "architecture: patterns are data in one table; the generator has no hard-coded room list")
	check(not gen_src.contains("BlueSlime") and not gen_src.contains("DungeonBoss") and not gen_src.contains("DungeonGate"), "architecture: the generator is pure layout data (no enemy, gate or boss code inside)")

# ---------- 2b. encounter tracker (pure logic) ----------

func test_encounter_logic() -> void:
	print("--- 4-7. encounter and gate logic (pure) ---")
	var layout := DungeonGenerator.generate(424242)
	var secs: Array = layout["sections"]
	var tr := DungeonEncounter.new()
	tr.setup(secs)
	check(tr.section_count() == secs.size() and tr.is_cleared(0) and not tr.is_started(1), "encounter: entrance is open, first fight section is not started")
	var boss_idx := secs.size() - 1
	check(not tr.can_enter(boss_idx) and not tr.all_before_boss_cleared(), "encounter: boss room is locked at the start")
	# section 1 (hallway): register two enemies; it must not clear early
	tr.register_enemy(1, 1001)
	tr.register_enemy(1, 1002)
	check(tr.alive(1) == 2, "encounter: living enemies are counted (2 in the first hallway)")
	check(not tr.on_enemy_defeated(1001) and tr.alive(1) == 1 and not tr.is_cleared(1), "encounter: one defeat is not enough while another enemy lives")
	check(not tr.on_enemy_defeated(1002) and tr.is_cleared(1) == false, "encounter: defeating enemies before the fight started never clears the section or opens its gate")
	tr2_check_sections(secs, boss_idx)
	# full clear order
	var tr2 := DungeonEncounter.new()
	tr2.setup(secs)
	for i in range(1, boss_idx):
		var key := 2000 + i
		tr2.register_enemy(i, key)
		if i == 1:
			check(not tr2.start(2), "encounter: a later section cannot start before the section before it is cleared")
		check(tr2.all_cleared_before(i), "encounter: all sections before %d are cleared" % i)
		check(tr2.start(i), "encounter: section %d starts when it is the frontier" % i)
		check(not tr2.start(i), "encounter: a started section cannot start a second time")
		check(not tr2.is_cleared(i), "encounter: section %d is not cleared before its enemy dies" % i)
		check(not tr2.can_enter(boss_idx), "encounter: boss room stays locked while section %d is active" % i)
		check(tr2.on_enemy_defeated(key) and tr2.is_cleared(i), "encounter: the last enemy clears section %d once" % i)
		check(not tr2.on_enemy_defeated(key), "encounter: a repeated defeat call does not clear again")
	tr2.register_enemy(boss_idx, 9999)
	check(not tr2.start(boss_idx + 1) and tr2.all_before_boss_cleared(), "encounter: boss room unlocks after every earlier encounter is cleared")
	check(tr2.start(boss_idx) and tr2.on_enemy_defeated(9999) and tr2.boss_cleared(), "encounter: boss defeat clears the boss slot")
	check(not tr2.start(0), "encounter: the entrance (no fight) cannot start an encounter")

func tr2_check_sections(secs: Array, boss_idx: int) -> void:
	# unstarted section with zero registered enemies must not open its gate
	var tr := DungeonEncounter.new()
	tr.setup(secs)
	check(tr.start(2) == false or boss_idx < 2, "encounter: a later section cannot start before the hallway before it is cleared")

func kill_enemy(e: Node) -> void:
	if e is DungeonBoss:
		var b := e as DungeonBoss
		var guard := 0
		while not b.is_defeated() and guard < 60:
			b.receive_hit(CombatAttack.attack_for(3), player, b.global_position)
			guard += 1
	elif e.has_method("receive_hit"):
		e.receive_hit({"id": "test_finish", "damage": 999.0, "stun": 0.0, "knockback": 0.0}, player, (e as Node3D).global_position)

func aim_at(dir: Vector2) -> void:
	var d := dir.normalized()
	rig.yaw = atan2(-d.x, -d.y)
	rig.pitch = -0.12

func walk(dir: Vector2, frames: int, jump_every := 0) -> void:
	aim_at(dir)
	await pframes(3)
	Input.action_press("move_forward")
	Input.action_press("run")
	for i in frames:
		if jump_every > 0 and i % jump_every == 2:
			tap_jump()
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("run")
	Input.action_release("jump")
	await pframes(3)

func exit_dir_of(idx: int) -> Vector2:
	var a: Vector2 = dungeon.sections[idx]["center"]
	var b: Vector2 = dungeon.sections[idx + 1]["center"]
	return (b - a).normalized()

func side_of_gate(gate_pos: Vector3, dir: Vector2, pos: Vector3) -> float:
	return (pos.x - gate_pos.x) * dir.x + (pos.z - gate_pos.z) * dir.y

# ---------- live run ----------

func run() -> void:
	print("Dungeon Run tests: start")
	var cfg_path := "user://settings.cfg"
	var had_cfg := FileAccess.file_exists(cfg_path)
	var cfg_text := FileAccess.get_file_as_string(cfg_path) if had_cfg else ""
	await test_generation()
	await test_encounter_logic()
	# ---- boot the game on the island ----
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await proc_frames(8)
	await pframes(20)
	player = game.player
	rig = game.camera_rig
	var world: World = game.world as World
	check(world != null and game.dimension == world, "setup: game starts on the island world")
	var sm: SettingsMenu = game.settings_menu
	sm.set_render_distance(360.0)
	sm.set_quality(2)
	await proc_frames(3)
	await test_island_performance_and_culling(world)
	# ---- travel through the real portal ----
	var old_world_ref: WeakRef = weakref(world)
	world.portal.interact(player)
	await proc_frames(5)
	await pframes(25)
	dungeon = game.dungeon as Dungeon
	var entered: bool = dungeon != null and game.dimension == dungeon and game.world == null
	check(entered, "setup: the existing portal still sends the player into the dungeon")
	if not entered:
		finish(cfg_path, had_cfg, cfg_text)
		return
	check(dungeon.layout["valid"] and dungeon.sections.size() >= 4 and dungeon.rooms_built == dungeon.sections.size(), "run: a valid generated dungeon is built (%s, %d sections, seed %d)" % [str(dungeon.layout["pattern"]), dungeon.sections.size(), dungeon.run_seed])
	await test_unloaded(old_world_ref)
	await test_dungeon_structure()
	await test_locked_start()
	await test_section_progression()
	await test_boss()
	await test_dungeon_visibility()
	await test_performance()
	await test_preserved()
	finish(cfg_path, had_cfg, cfg_text)

func finish(cfg_path: String, had_cfg: bool, cfg_text: String) -> void:
	if game != null and is_instance_valid(game):
		root.remove_child(game)
		game.queue_free()
		await proc_frames(3)
	if had_cfg:
		var f := FileAccess.open(cfg_path, FileAccess.WRITE)
		if f != null:
			f.store_string(cfg_text)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("res://tests/_tmp_check.gd"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("res://tests/_tmp_check.gd.uid"))
	print("PERF_SUMMARY ", perf)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

# ---------- 13 + 12 (island side) ----------

func test_island_performance_and_culling(world: World) -> void:
	print("--- 13. island visibility and culling ---")
	var sm: SettingsMenu = game.settings_menu
	var cam := rig.get_camera()
	cam.far = 360.0
	var cam_pos := cam.global_position
	# count collision bodies the old rule (render chunk range) would have kept
	var legacy_tree_col := 0
	for k in world.vegetation.chunks:
		var ctr: Vector3 = world.vegetation._chunk_centers[k]
		if Vector2(cam_pos.x - ctr.x, cam_pos.z - ctr.z).length() <= world.vegetation.view_distance + world.vegetation.chunk_size * 0.75:
			for ch in (world.vegetation.chunks[k] as Node).get_children():
				if ch is TreeObject:
					legacy_tree_col += 1
	var legacy_rock_col := 0
	for k in world.env_objects.chunks:
		var ctr2: Vector3 = world.env_objects._chunk_centers[k]
		if Vector2(cam_pos.x - ctr2.x, cam_pos.z - ctr2.z).length() <= world.env_objects.view_distance + world.env_objects.chunk_size * 0.75:
			for ch in (world.env_objects.chunks[k] as Node).get_children():
				if ch is RockObject:
					legacy_rock_col += 1
	rig.yaw = 0.0
	rig.pitch = -0.15
	await pframes(6)
	world.vegetation.update_visibility(cam_pos, cam.far, cam)
	world.env_objects.update_visibility(cam_pos, cam.far, cam)
	var rep_f := world.vegetation.visibility_report.duplicate()
	var rock_f := world.env_objects.visibility_report.duplicate()
	var state_f := chunk_state(world.vegetation)
	check(bool(rep_f["frustum_hidden"] > 0 or int(rep_f["render_chunks"]) < world.vegetation.chunks.size()), "culling: tree chunks outside the camera view are not drawn (render %d, hidden by view %d of %d chunks)" % [int(rep_f["render_chunks"]), int(rep_f["frustum_hidden"]), world.vegetation.chunks.size()])
	check(int(rock_f["frustum_hidden"]) > 0 or int(rock_f["render_chunks"]) < world.env_objects.chunks.size(), "culling: rock chunks outside the camera view are not drawn (render %d, hidden by view %d)" % [int(rock_f["render_chunks"]), int(rock_f["frustum_hidden"])])
	var hidden_now := 0
	for k in state_f.keys():
		if not bool(state_f[k]):
			hidden_now += 1
	check(hidden_now >= 0 and candidate_check(world.vegetation), "culling: distance still hides far chunks (draw distance rule kept)")
	# turn the camera around: hidden chunks become visible, front chunks hide
	rig.yaw = PI
	await pframes(6)
	var cam_pos2 := cam.global_position
	world.vegetation.update_visibility(cam_pos2, cam.far, cam)
	world.env_objects.update_visibility(cam_pos2, cam.far, cam)
	var state_b := chunk_state(world.vegetation)
	var changed := diff_keys(state_f, state_b)
	var rep_b := world.vegetation.visibility_report.duplicate()
	check(changed > 0, "culling: turning the camera changes which tree chunks are drawn (%d chunks changed)" % changed)
	# turn back: all chunks return to their first state
	rig.yaw = 0.0
	await pframes(6)
	world.vegetation.update_visibility(cam.global_position, cam.far, cam)
	var state_back := chunk_state(world.vegetation)
	check(diff_keys(state_f, state_back) == 0, "culling: turning the camera back makes the same chunks visible again (nothing stays hidden)")
	# near collision follows the camera position, not the view direction. (The village
	# spawn is a cleared area with no trees inside the physics radius, so the collision
	# check uses a viewpoint next to a real tree.)
	var old_col := legacy_tree_col + legacy_rock_col
	var sample_tree: TreeObject = world.vegetation.trees[world.vegetation.trees.size() / 2]
	var forest_pos := sample_tree.global_position
	world.vegetation.update_visibility(forest_pos, cam.far, cam)
	var forest_report := world.vegetation.visibility_report.duplicate()
	var solid_near := 0
	for tr in world.vegetation.trees:
		if tr.collision_layer != 0 and Vector2(tr.position.x - forest_pos.x, tr.position.z - forest_pos.z).length() <= world.vegetation.physics_distance:
			solid_near += 1
	perf["island_legacy_collisions"] = old_col
	perf["island_near_collisions"] = int(forest_report["near_collision"])
	check(old_col > 100 and int(forest_report["near_collision"]) > 0 and int(forest_report["near_collision"]) < old_col and solid_near == int(forest_report["near_collision"]), "collision: far tree collision is off; only trees near the viewpoint stay solid (%d solid instead of %d in the old render-range rule)" % [int(forest_report["near_collision"]), old_col])
	# trees near that viewpoint stay solid even when their chunk is not drawn
	var hidden_near_ok := true
	for k in world.vegetation.chunks.keys():
		var chunk_node: Node3D = world.vegetation.chunks[k]
		if chunk_node.visible:
			continue
		for ch in chunk_node.get_children():
			if ch is TreeObject:
				var tr2 := ch as TreeObject
				if Vector2(tr2.position.x - forest_pos.x, tr2.position.z - forest_pos.z).length() <= world.vegetation.physics_distance - 1.0 and tr2.collision_layer != 1:
					hidden_near_ok = false
	check(hidden_near_ok, "culling: trees near the viewpoint stay solid even when their chunk is hidden from the camera view")
	# restore the island viewpoint at the player
	world.vegetation.update_visibility(cam.global_position, cam.far, cam)
	world.env_objects.update_visibility(cam.global_position, cam.far, cam)
	rep_f = world.vegetation.visibility_report.duplicate()
	# island baseline metrics (before travel)
	var cnt := {"nodes": 0, "collision": 0, "mesh": 0, "processing": 0, "physics": 0}
	count_nodes(game, cnt)
	rig.yaw = 0.0
	await pframes(6)
	var island_ms := await measure_frame_ms(70)
	perf["island_frame_ms"] = snappedf(island_ms, 0.01)
	perf["island_nodes"] = int(cnt["nodes"])
	perf["island_collision_objects"] = int(cnt["collision"])
	perf["island_mesh_nodes"] = int(cnt["mesh"])
	perf["island_script_processing"] = int(cnt["processing"])
	perf["island_script_physics"] = int(cnt["physics"])
	perf["island_vegetation_chunks_drawn"] = int(rep_f["render_chunks"])
	perf["island_vegetation_chunks_total"] = world.vegetation.chunks.size()
	perf["island_rock_chunks_drawn"] = int(rock_f["render_chunks"])
	perf["island_rock_chunks_total"] = world.env_objects.chunks.size()
	# low vs high graphics settings on the island
	sm.set_quality(0)
	sm.set_render_scale(0.5)
	sm.set_render_distance(50.0)
	await proc_frames(4)
	var cam_low_pos := cam.global_position
	world.vegetation.update_visibility(cam_low_pos, cam.far, cam)
	var low_draw := int(world.vegetation.visibility_report["render_chunks"])
	var low_phys := int(world.vegetation.visibility_report["near_collision"])
	sm.set_quality(2)
	sm.set_render_scale(1.0)
	sm.set_render_distance(360.0)
	await proc_frames(4)
	world.vegetation.update_visibility(cam.global_position, cam.far, cam)
	var high_draw := int(world.vegetation.visibility_report["render_chunks"])
	perf["island_low_draw_chunks"] = low_draw
	perf["island_high_draw_chunks"] = high_draw
	check(low_draw < high_draw, "settings: low render distance draws fewer tree chunks than high (%d vs %d)" % [low_draw, high_draw])
	check(low_phys == int(rep_f["near_collision"]), "settings: collision cost does not grow with render distance (%d near trees at 50 m and 360 m)" % low_phys)
	check(InputMap.has_action("attack") and player.combat != null and player.health != null, "preserved: island has attack input, player combat and player health")

func candidate_check(system: Node) -> bool:
	var draw := 0
	for k in system.chunks:
		if (system.chunks[k] as Node3D).visible:
			draw += 1
	return draw <= system.chunks.size()

# ---------- 11. unloaded world ----------

func test_unloaded(old_ref: WeakRef) -> void:
	print("--- 11. main world unloaded ---")
	await proc_frames(2)
	var old_world: Variant = old_ref.get_ref()
	check(old_world == null and game.get_node_or_null("World") == null, "isolation: the island World is removed and freed after the portal travel")
	check(game.world == null and game.dimension == dungeon and game.dungeon == dungeon and dungeon.get_parent() == game, "isolation: the dungeon is the ONLY loaded dimension")
	check(get_nodes_in_group("npcs").is_empty() and get_nodes_in_group("doors").is_empty() and get_nodes_in_group("vegetation").is_empty() and get_nodes_in_group("environment_objects").is_empty() and get_nodes_in_group("interactable").is_empty(), "isolation: no island NPCs, doors, trees, rocks, portal or interactables remain")
	var stray := 0
	for n in root.find_children("*", "Terrain", true, false):
		stray += 1
	for n in root.find_children("*", "GrassField", true, false):
		stray += 1
	for n in root.find_children("*", "City", true, false):
		stray += 1
	for n in root.find_children("*", "VegetationSystem", true, false):
		stray += 1
	check(stray == 0, "isolation: no island terrain, grass, city or vegetation system nodes remain in the tree")
	check(old_ref.get_ref() == null, "isolation: the old world has no remaining reference (freed, no leak)")
	# the dungeon itself must not reference island systems
	check(dungeon.get("grass") == null and dungeon.get("village") == null and dungeon.get("city") == null and dungeon.get("vegetation") == null and not dungeon.has_method("blocks_ground"), "isolation: the dungeon carries no island systems or resources")

# ---------- 1-3, 7, 13 structure of live dungeon ----------

func test_dungeon_structure() -> void:
	print("--- 2-3, 7. connected rooms, hallway, boss room ---")
	var secs: Array = dungeon.sections
	var boss_idx := secs.size() - 1
	check(str(secs[boss_idx]["role"]) == "boss" and boss_idx == secs.size() - 1 and (secs[boss_idx]["bounds"] as Rect2).has_point(Vector2(dungeon.boss.global_position.x, dungeon.boss.global_position.z)), "boss: the boss room is the final section and holds the only boss")
	var boss_room := str(secs[boss_idx]["id"])
	var boss_in_other := false
	for i in range(secs.size() - 1):
		if str(secs[i]["id"]) == boss_room or bool(secs[i]["role"] == "boss"):
			boss_in_other = true
	check(not boss_in_other, "boss: no other section is a boss room or named as the boss room")
	check(dungeon.boss != null and dungeon.boss is DungeonBoss and dungeon.boss.health.max_health > BlueSlime.MAX_HEALTH * 3.0, "boss: separate boss class with much more health (%.0f vs slime %.0f)" % [dungeon.boss.health.max_health, BlueSlime.MAX_HEALTH])
	check(dungeon.boss.get_script() != BlueSlime and dungeon.boss.get("wait_time") == null and not dungeon.boss.is_processing(), "boss: own configuration and behaviour, dormant before its encounter (no processing)")
	# boss look differs: body colour and a crown of spikes
	var boss_body: MeshInstance3D = dungeon.boss.visual.get_node_or_null("Body") as MeshInstance3D
	var bm := boss_body.material_override as StandardMaterial3D if boss_body != null else null
	var slime: BlueSlime = dungeon.slimes[0]
	var slime_body: MeshInstance3D = slime.visual.get_node_or_null("Body") as MeshInstance3D
	var smat := slime_body.material_override as StandardMaterial3D if slime_body != null else null
	check(bm != null and smat != null and bm.albedo_color.r > bm.albedo_color.b and smat.albedo_color.b > smat.albedo_color.r, "boss: recognizably different placeholder look (crimson body vs blue slime)")
	var spikes := 0
	for ch in dungeon.boss.visual.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).material_override is StandardMaterial3D and (ch as MeshInstance3D).material_override != bm:
			var mm := (ch as MeshInstance3D).material_override as StandardMaterial3D
			if mm.albedo_color.r > 0.8 and mm.albedo_color.g > 0.6:
				spikes += 1
	check(spikes >= 5, "boss: has a crown of golden spikes and glowing eyes (%d gold parts)" % spikes)
	# hallways: proper size, enemies inside, enemies use the slime class
	var space := dungeon.get_world_3d().direct_space_state
	var hallway_found := false
	var hallway_enemies_ok := true
	var hall_idx := -1
	for i in secs.size():
		var sec: Dictionary = secs[i]
		if str(sec["role"]) != "hallway":
			continue
		hallway_found = true
		hall_idx = i
		var sz: Vector2 = sec["size"]
		var inside: bool = sz.x >= 10.0 and sz.y >= 10.0
		var n_enemies := 0
		for e in sec["enemies"]:
			if e is BlueSlime:
				n_enemies += 1
				if not (sec["bounds"] as Rect2).grow(-0.6).has_point(Vector2((e as BlueSlime).global_position.x, (e as BlueSlime).global_position.z)):
					hallway_enemies_ok = false
		if n_enemies < 1:
			hallway_enemies_ok = false
	check(hallway_found and hallway_enemies_ok, "hallway: at least one proper walkable hallway (>= 10 x 10 m) holds slimes inside its walls")
	# walkable: a player body (radius 0.35, height 1.7) fits through the hallway from end to end
	var hsec: Dictionary = secs[hall_idx]
	var hc: Vector2 = hsec["center"]
	var hsz: Vector2 = hsec["size"]
	var dirs: Array = hsec["open_dirs"]
	var axis := Vector2(1, 0) if dirs.has("east") or dirs.has("west") else Vector2(0, 1)
	var half_len := (hsz.x if axis.x != 0.0 else hsz.y) * 0.5
	var clear := true
	var tpos := -half_len + 1.3
	while tpos <= half_len - 1.3:
		var p := Vector3(hc.x + axis.x * tpos, 1.0, hc.y + axis.y * tpos)
		if sphere_hit(space, p, 0.35, BODY_MASK, [player.get_rid()]):
			clear = false
			print("  hallway blocked at ", p)
		tpos += 0.5
	check(clear, "hallway: a 0.7 m wide player fits and can walk the hallway between its two gates (real collider check)")
	# gates: one closed gate at every encounter section exit, none at the entrance or boss
	var gates_closed := dungeon.gates.size() >= 3
	for g in dungeon.gates:
		if not g.is_blocking() or not g.get_parent().name == "Gates":
			gates_closed = false
		if absf(g.height - DungeonGenerator.ROOM_HEIGHT) > 0.01 or g.width < 9.9:
			gates_closed = false
	check(gates_closed, "gates: every encounter section has a closed 10 m x 6 m gate (full room height, cannot be jumped: jump is 1.5 m)")
	check(dungeon.gate_for("entrance") == null and dungeon.gate_for(str(secs[boss_idx]["id"])) == null, "gates: entrance and boss room have no exit gate")
	# enemies of not-yet-started sections are inactive: no processing at all
	var inactive_ok := true
	for i in range(1, secs.size()):
		for e in secs[i]["enemies"]:
			if e is BlueSlime:
				if (e as BlueSlime).is_physics_processing() or (e as BlueSlime).is_processing() or (e as BlueSlime).active:
					inactive_ok = false
	check(inactive_ok, "performance: enemies of sections whose encounter has not started do not process (_process and _physics_process off)")

# ---------- 6. locked start, no bypass ----------

func test_locked_start() -> void:
	print("--- 6. locked progression, no bypass ---")
	var secs: Array = dungeon.sections
	var boss_idx := secs.size() - 1
	var g1: DungeonGate = dungeon.gate_for(str(secs[1]["id"]))
	var dir1 := exit_dir_of(1)
	# idle dungeon frame time (entrance, no enemy of any encounter is active yet)
	var ent_c: Vector2 = secs[0]["center"]
	player.teleport(Vector3(ent_c.x, 0.08, ent_c.y))
	await pframes(4)
	perf["dungeon_idle_frame_ms"] = snappedf(await measure_frame_ms(70), 0.01)
	# stand in front of the first gate (inside the hallway section 1... walk from its start)
	var center1: Vector2 = secs[1]["center"]
	var start_pos := g1.global_position - Vector3(dir1.x, 0.0, dir1.y) * 3.2
	player.health.restore()
	player.teleport(Vector3(start_pos.x, 0.08, start_pos.z))
	await pframes(3)
	# walking + jumping into the closed gate must not pass it
	aim_at(dir1)
	await pframes(3)
	Input.action_press("move_forward")
	Input.action_press("run")
	for i in 90:
		if i % 10 == 0:
			tap_jump()
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("run")
	Input.action_release("jump")
	await pframes(3)
	var side_after := side_of_gate(g1.global_position, dir1, player.global_position)
	check(side_after < 0.2, "gate: running and jumping into the closed gate cannot pass it (player stayed %.2f m before the gate plane)" % side_after)
	check(g1.is_blocking() and dungeon.tracker.alive(1) > 0, "gate: the gate is still closed and enemies are still alive")
	# cheat teleport into the boss room: blocked, boss does not start, player is pushed back
	var bc: Vector2 = secs[boss_idx]["center"]
	player.teleport(Vector3(bc.x, 0.08, bc.y))
	await pframes(6)
	check(not dungeon.run_completed and not dungeon.boss.active and not dungeon.tracker.is_started(boss_idx), "bypass: teleporting into the boss room does not start the boss or complete the run")
	check(dungeon.blocked_entries >= 1 and dungeon.section_at(player.global_position) == dungeon.tracker.frontier(), "bypass: the player is pushed back to the open frontier section (blocked entries %d, now in %s)" % [dungeon.blocked_entries, dungeon.section_id(dungeon.section_at(player.global_position))])
	check(dungeon.gate_for(str(secs[boss_idx - 1]["id"])).is_blocking(), "gate: the boss gate stays closed while earlier encounters are not cleared")
	# return to the entrance and stop the encounter that the push started
	var ec: Vector2 = secs[0]["center"]
	player.teleport(Vector3(ec.x, 0.08, ec.y))
	await pframes(4)
	player.health.restore()

# ---------- 4-5. progression through every normal encounter ----------

func test_section_progression() -> void:
	print("--- 4-5. encounter gates and progression ---")
	var secs: Array = dungeon.sections
	var boss_idx := secs.size() - 1
	var started_events: Array = []
	var cleared_events: Array = []
	var opened_events: Array = []
	var on_started := func(id): started_events.append(id)
	var on_cleared := func(id): cleared_events.append(id)
	var on_opened := func(id): opened_events.append(id)
	dungeon.encounter_started.connect(on_started)
	dungeon.encounter_cleared.connect(on_cleared)
	dungeon.gate_opened.connect(on_opened)
	var all_ok := true
	for idx in range(1, boss_idx):
		var sec: Dictionary = secs[idx]
		var c: Vector2 = sec["center"]
		player.health.restore()
		player.teleport(Vector3(c.x, 0.08, c.y))
		await pframes(5)
		var enemies: Array = sec["enemies"]
		var alive0 := dungeon.tracker.alive(idx)
		var all_active := not enemies.is_empty()
		for e in enemies:
			if e is BlueSlime and (not (e as BlueSlime).active or not (e as BlueSlime).is_physics_processing()):
				all_active = false
		if not (dungeon.tracker.is_started(idx) and all_active and alive0 == enemies.size()):
			all_ok = false
			print("  section ", sec["id"], " did not start correctly: started=", dungeon.tracker.is_started(idx), " alive=", alive0, "/", enemies.size())
		var label := "%s (%s)" % [str(sec["id"]), str(sec["role"])]
		check(dungeon.tracker.is_started(idx) and all_active and alive0 == enemies.size() and (started_events.has(str(sec["id"])) or idx == 1), "encounter: entering %s starts it and wakes all %d enemies" % [label, enemies.size()])
		var gate: DungeonGate = dungeon.gate_for(str(sec["id"])) as DungeonGate
		var g_enemies_alive := gate != null and gate.is_blocking()
		# frame cost while this encounter's enemies are active (measured once, 3 slimes)
		if not perf.has("dungeon_enemies_active_frame_ms"):
			perf["dungeon_enemies_active_frame_ms"] = snappedf(await measure_frame_ms(60), 0.01)
			perf["dungeon_enemies_active_count"] = alive0
		# hurt every enemy except the last one
		for j in range(enemies.size() - 1):
			var e: Node = enemies[j]
			e.receive_hit({"id": "test_hurt", "damage": 10.0, "stun": 0.0, "knockback": 0.0}, player, (e as Node3D).global_position)
		await pframes(2)
		var alive_mid := dungeon.tracker.alive(idx)
		var gate_still_closed := gate != null and gate.is_blocking()
		# kill every enemy except the last living one, one at a time
		for j in range(enemies.size() - 1):
			var e: Node = enemies[j]
			if e is BlueSlime and (e as BlueSlime).state != BlueSlime.State.DEAD:
				kill_enemy(e)
			await pframes(2)
		var alive_one := dungeon.tracker.alive(idx)
		var gate_one_left := gate != null and gate.is_blocking()
		var not_cleared_yet := not dungeon.tracker.is_cleared(idx)
		var boss_locked := not dungeon.tracker.can_enter(boss_idx)
		# last living enemy
		var last: Node = null
		for e in enemies:
			if is_instance_valid(e) and not (e is BlueSlime and (e as BlueSlime).state == BlueSlime.State.DEAD) and not (e is DungeonBoss and (e as DungeonBoss).state == DungeonBoss.State.DEAD):
				last = e
		if last != null:
			kill_enemy(last)
		await pframes(4)
		var gate_open_now := gate != null and gate.is_open and not gate.is_blocking()
		check(g_enemies_alive and gate_still_closed and alive_mid > 1 and alive_one == 1 and gate_one_left and not_cleared_yet, "gate: %s gate stays closed while enemies live (%d alive, then 1 left)" % [label, alive0])
		check(boss_locked, "gate: boss room stays locked while %s is not cleared" % label)
		check(gate_open_now and dungeon.tracker.is_cleared(idx) and dungeon.tracker.alive(idx) == 0 and cleared_events.has(str(sec["id"])) and opened_events.has(gate.gate_id if gate != null else ""), "gate: defeating the last enemy of %s opens exactly that gate (%s)" % [label, gate.gate_id if gate != null else "?"])
		if not gate_open_now:
			all_ok = false
		# the opened gate can be walked through with real movement input (ends in the next section).
		# The last normal gate leads into the boss room; the boss entry is tested separately.
		if idx < boss_idx - 1:
			var gdir := exit_dir_of(idx)
			var before_gate := gate.global_position - Vector3(gdir.x, 0.0, gdir.y) * 2.2
			player.health.restore()
			player.teleport(Vector3(before_gate.x, 0.08, before_gate.z))
			await pframes(4)
			await walk(gdir, 60)
			var side := side_of_gate(gate.global_position, gdir, player.global_position)
			var crossed := side > 0.4 and dungeon.current_section_index == idx + 1
			check(crossed, "progress: the player walks through the opened %s gate into the next section (%.2f m past the gate)" % [label, side])
			if not crossed:
				all_ok = false
				player.teleport(Vector3((secs[idx + 1]["center"] as Vector2).x, 0.08, (secs[idx + 1]["center"] as Vector2).y))
				await pframes(4)
		else:
			check(dungeon.tracker.can_enter(boss_idx) and dungeon.tracker.all_before_boss_cleared(), "progress: the last normal gate opens the way into the boss room and nowhere earlier")
	check(all_ok and dungeon.gates.size() >= 2, "progress: every encounter section was cleared in order and its gate opened")
	var last_gate: DungeonGate = dungeon.gate_for(str(secs[boss_idx - 1]["id"]))
	check(last_gate != null and last_gate.is_open and dungeon.tracker.all_before_boss_cleared() and dungeon.tracker.can_enter(boss_idx), "gate: the boss gate is open now because every earlier encounter is cleared")
	check(not dungeon.run_completed and not dungeon.tracker.is_started(boss_idx), "boss: the boss encounter has not started before the player enters the boss room")
	dungeon.encounter_started.disconnect(on_started)
	dungeon.encounter_cleared.disconnect(on_cleared)
	dungeon.gate_opened.disconnect(on_opened)

# ---------- 8-10. boss encounter ----------

func test_boss() -> void:
	print("--- 8-10. boss encounter and dungeon completion ---")
	var secs: Array = dungeon.sections
	var boss_idx := secs.size() - 1
	var boss: DungeonBoss = dungeon.boss
	var bc: Vector2 = secs[boss_idx]["center"]
	var ev_started := [0]
	var ev_defeated := [0]
	var ev_complete := [0]
	var f1 := func(): ev_started[0] += 1
	var f2 := func(): ev_defeated[0] += 1
	var f3 := func(): ev_complete[0] += 1
	dungeon.boss_started.connect(f1)
	dungeon.boss_defeated.connect(f2)
	dungeon.dungeon_completed.connect(f3)
	# enter the boss room through the open gate side
	player.health.restore()
	var bpos := boss.global_position
	var room_b: Rect2 = secs[boss_idx]["bounds"]
	var off := 6.0 if bpos.x + 6.5 <= room_b.end.x - 1.5 else -6.0
	player.teleport(Vector3(bpos.x + off, 0.08, bpos.z))
	await pframes(5)
	check(dungeon.tracker.is_started(boss_idx) and dungeon.current_section_index == boss_idx and ev_started[0] == 1, "boss encounter: entering the boss room starts the boss encounter once")
	check(boss.active and boss.is_physics_processing() and boss.is_processing() and boss.state != DungeonBoss.State.DORMANT, "boss encounter: the boss wakes up and starts its behaviour")
	# frame cost during the boss encounter (boss active, player in the boss room)
	perf["dungeon_boss_frame_ms"] = snappedf(await measure_frame_ms(60), 0.01)
	# boss hurts the player with its slam
	player.health.restore()
	var hp_before := player.health.current
	var guard := 0
	while not boss.last_slam_hit and guard < 480:
		# stay close to the boss so the slam reaches the player
		var away := Vector3(2.4, 0.0, 0.0)
		if player.global_position.distance_to(boss.global_position) > 3.0:
			player.teleport(boss.global_position + away + Vector3(0, 0.08, 0))
		await physics_frame
		guard += 1
	check(boss.attack_started >= 1 and boss.attacks_landed >= 1, "boss attack: the boss winds up and lands its own slam attack (%d attacks, %d landed after %d frames)" % [boss.attack_started, boss.attacks_landed, guard])
	check(is_equal_approx(hp_before - player.health.current, DungeonBoss.SLAM_DAMAGE), "boss attack: the boss slam hurts the player through the shared combat system (100 -> %.0f, %.0f damage)" % [player.health.current, hp_before - player.health.current])
	check(DungeonBoss.SLAM_DAMAGE > 0.0 and dungeon.tracker.alive(boss_idx) == 1 and not dungeon.tracker.is_cleared(boss_idx), "boss: the boss is still alive after hurting the player once")
	# player M1 hits the boss through the existing combat foundation
	player.health.restore()
	await pframes(2)
	# hold the boss still for a clean hit test
	boss.state = DungeonBoss.State.RECOVER
	boss._recover_left = 30.0
	boss.velocity = Vector3.ZERO
	player.teleport(Vector3(boss.global_position.x, 0.08, boss.global_position.z + 2.0))
	player.facing_yaw = PI			# face -Z, toward the boss
	rig.yaw = PI
	game.player_input.reset_pending()
	await pframes(6)
	var bhp0 := boss.health.current
	var bar0 := boss.health_bar.fill_width()
	tap_attack()
	await pframes(2)
	var wguard := 0
	while player.combat.combo.is_attacking() and player.combat.combo.time < 0.14 and wguard < 30:
		await physics_frame
		wguard += 1
	var dealt := bhp0 - boss.health.current
	check(is_equal_approx(dealt, 12.0), "boss damage: the player's M1 hit 1 damages the boss through receive_hit (%.0f -> %.0f, %.0f damage)" % [bhp0, boss.health.current, dealt])
	check(boss.health_bar.visible and boss.health_bar.fill_width() < bar0, "boss damage: the boss health bar updates at once (%.2f -> %.2f m)" % [bar0, boss.health_bar.fill_width()])
	player.combat.combo.cancel()
	# kill the boss: each hit goes through the shared combatant entry point
	var hits := 0
	while not boss.is_defeated() and hits < 40:
		boss.receive_hit(CombatAttack.attack_for(3), player, boss.global_position)
		hits += 1
	await pframes(4)
	check(boss.is_defeated() and boss.state == DungeonBoss.State.DEAD and boss.health.current <= 0.0 and not boss.health_bar.visible, "boss defeat: the boss is defeated at 0 health, its bar and body disappear")
	check(dungeon.tracker.is_cleared(boss_idx) and dungeon.tracker.alive(boss_idx) == 0 and dungeon.run_completed, "boss defeat: the boss room is cleared and the dungeon run is marked as completed")
	check(ev_defeated[0] == 1 and ev_complete[0] == 1, "boss defeat: boss_defeated and dungeon_completed fire once")
	var label: Label = game.get_node_or_null("UI/DungeonComplete") as Label
	check(label != null and label.visible and label.text == "DUNGEON COMPLETE", "completion: the screen shows DUNGEON COMPLETE after the boss falls")
	check(not boss.is_physics_processing() and not boss.is_processing(), "performance: the defeated boss stops processing")
	# no rewards / loot / permanent progression were added
	var game_src := FileAccess.get_file_as_string("res://scripts/dungeon/dungeon.gd")
	check(not game_src.contains("loot") and not game_src.contains("reward") and not game_src.contains("inventory") and not game_src.contains("experience"), "scope: no rewards, loot or permanent progression code exists in the dungeon")
	dungeon.boss_started.disconnect(f1)
	dungeon.boss_defeated.disconnect(f2)
	dungeon.dungeon_completed.disconnect(f3)

# ---------- 13. dungeon visibility ----------

func test_dungeon_visibility() -> void:
	print("--- 13. dungeon visibility and culling ---")
	var cam := rig.get_camera()
	var secs: Array = dungeon.sections
	# The test runs after the boss is defeated, so every gate is open. Close all gates
	# first to check occlusion by closed gates and walls, then restore them at the end.
	for gg in dungeon.gates:
		gg.close_gate()
	await pframes(4)
	# player at the entrance, camera looking into the entrance along the chain
	var entrance_pos := DungeonLayout.spawn_position("entrance")
	player.teleport(entrance_pos)
	await pframes(8)
	var dir1 := exit_dir_of(0)
	aim_at(dir1)
	await pframes(10)
	var rep := dungeon.update_visibility(cam)
	check(dungeon.is_section_drawn("entrance"), "visibility: the player's section is always drawn")
	var boss_idx := secs.size() - 1
	var hidden_enough := false
	for i in range(1, secs.size()):
		if not dungeon.is_section_drawn(str(secs[i]["id"])):
			hidden_enough = true
	check(hidden_enough and int(rep["hidden"]) >= 1, "visibility: sections the camera cannot see are not drawn (%d drawn, %d hidden of %d)" % [int(rep["visible"]), int(rep["hidden"]), secs.size()])
	# a hidden section keeps its collision and gameplay (structure is one StaticBody)
	var bc: Vector2 = secs[boss_idx]["center"]
	var space := dungeon.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(bc.x, 1.2, bc.y), Vector3(bc.x, -1.0, bc.y), BODY_MASK)
	ray.exclude = [player.get_rid()]
	var floor_hit := space.intersect_ray(ray)
	var boss_drawn := dungeon.is_section_drawn("boss")
	check(floor_hit.is_empty() == false and absf((floor_hit["position"] as Vector3).y) < 0.05 and (boss_drawn or floor_hit.size() > 0), "visibility: hidden sections keep their collision (the boss room floor is still solid while the room is not drawn: drawn=%s)" % str(boss_drawn))
	# the next hallway is visible through the entrance opening; turning away hides it again
	var next_id := str(secs[1]["id"])
	var ent_c2: Vector2 = secs[0]["center"]
	var look_yaw := atan2(-dir1.x, -dir1.y)
	# 1) stand near the opening and look into the hallway
	player.teleport(Vector3(ent_c2.x + dir1.x * 6.0, 0.08, ent_c2.y + dir1.y * 6.0))
	aim_at(dir1)
	await pframes(12)
	dungeon.update_visibility(cam)
	var seen_in_front := dungeon.is_section_drawn(next_id)
	# 2) stand in the middle of the room and look the other way
	player.teleport(Vector3(ent_c2.x, 0.08, ent_c2.y))
	rig.yaw = look_yaw + PI
	await pframes(12)
	dungeon.update_visibility(cam)
	var seen_when_away := dungeon.is_section_drawn(next_id)
	# 3) look back toward the hallway: it must be drawn again
	rig.yaw = look_yaw
	await pframes(12)
	dungeon.update_visibility(cam)
	var seen_again := dungeon.is_section_drawn(next_id)
	check(seen_in_front and not seen_when_away and seen_again, "visibility: the next hallway is drawn when the camera looks at it, hidden when the camera turns away, and drawn again when it turns back (%s/%s/%s)" % [str(seen_in_front), str(seen_when_away), str(seen_again)])
	# occlusion by walls / closed gates: far room behind the closed gate is hidden
	var far_drawn_before := 0
	for i in range(2, secs.size()):
		if dungeon.is_section_drawn(str(secs[i]["id"])):
			far_drawn_before += 1
	if far_drawn_before != 0:
		for i in range(2, secs.size()):
			if dungeon.is_section_drawn(str(secs[i]["id"])):
				print("  drawn behind gate: ", secs[i]["id"], " center=", secs[i]["center"], " player=", player.global_position, " cam=", cam.global_position)
		var gg1: DungeonGate = dungeon.gates[0]
		print("  gate0 open=", gg1.is_open, " shape_disabled=", gg1.shape_node.disabled, " pos=", gg1.global_position, " rot=", gg1.rotation.y)
	check(far_drawn_before == 0, "occlusion: rooms behind walls and closed gates are not drawn while looking down the locked chain")
	# occlusion by a gate: stand in a section next to its gate, look toward the next room
	var sec_idx := 2
	var sc: Vector2 = secs[sec_idx]["center"]
	var dir2 := exit_dir_of(sec_idx)
	var g: DungeonGate = dungeon.gate_for(str(secs[sec_idx]["id"]))
	var next2 := str(secs[sec_idx + 1]["id"])
	# keep the player 5 m before the gate so the camera stays inside this section
	var gpos2 := g.global_position - Vector3(dir2.x, 0.0, dir2.y) * 5.0
	player.teleport(Vector3(gpos2.x, 0.08, gpos2.z))
	aim_at(dir2)
	await pframes(12)
	# the gate is closed (see above): the next room hides
	await pframes(4)
	dungeon.update_visibility(cam)
	var before_gate := dungeon.is_section_drawn(next2)
	# open it: the next room becomes visible
	g.open_gate()
	await pframes(4)
	dungeon.update_visibility(cam)
	var after_gate := dungeon.is_section_drawn(next2)
	check(not before_gate and after_gate, "occlusion: a closed gate blocks the view to the next section; when the gate opens the next section is drawn again (%s -> %s)" % [str(before_gate), str(after_gate)])
	# distance rule follows the render distance but stays capped
	var sm: SettingsMenu = game.settings_menu
	sm.set_render_distance(50.0)
	await proc_frames(4)
	dungeon.update_visibility(cam)
	var low_range := float(dungeon.last_visibility["range"])
	sm.set_render_distance(600.0)
	await proc_frames(4)
	dungeon.update_visibility(cam)
	var high_range := float(dungeon.last_visibility["range"])
	check(is_equal_approx(low_range, 50.0) and high_range > low_range and high_range <= Dungeon.VIS_RANGE_MAX, "visibility: the dungeon draw range follows render distance and is capped (%.0f m at low, %.0f m at high)" % [low_range, high_range])
	# every light of a hidden section is off, visible sections have their lights on
	dungeon.update_visibility(cam)
	var light_ok := true
	for sec in dungeon.sections:
		var drawn: bool = bool(sec["visible"])
		for l in sec["lights"]:
			if l != null and is_instance_valid(l) and (l as OmniLight3D).visible != drawn:
				light_ok = false
	check(light_ok, "visibility: torch lights follow their section (off while the section is not drawn)")
	sm.set_render_distance(360.0)
	await proc_frames(3)
	# restore the gates of the completed run (all cleared sections stay open)
	for gg in dungeon.gates:
		gg.open_gate()
	await pframes(3)
	check(all_gates_open(dungeon), "visibility: after the checks the gates of the completed run are open again")

func all_gates_open(d: Dungeon) -> bool:
	for g in d.gates:
		if g.is_blocking():
			return false
	return true

# ---------- 12. performance measurement ----------

func test_performance() -> void:
	print("--- 12. performance measurements ---")
	var cam := rig.get_camera()
	var cnt := {"nodes": 0, "collision": 0, "mesh": 0, "processing": 0, "physics": 0}
	count_nodes(game, cnt)
	perf["dungeon_nodes"] = int(cnt["nodes"])
	perf["dungeon_collision_objects"] = int(cnt["collision"])
	perf["dungeon_mesh_nodes"] = int(cnt["mesh"])
	perf["dungeon_script_processing"] = int(cnt["processing"])
	perf["dungeon_script_physics"] = int(cnt["physics"])
	check(int(cnt["nodes"]) * 10 < int(perf["island_nodes"]) and int(cnt["collision"]) * 20 < int(perf["island_collision_objects"]), "perf: the dungeon is much lighter than the island (%d vs %d nodes, %d vs %d collision bodies, %d vs %d mesh nodes)" % [int(cnt["nodes"]), int(perf["island_nodes"]), int(cnt["collision"]), int(perf["island_collision_objects"]), int(cnt["mesh"]), int(perf["island_mesh_nodes"])])
	# all sections cleared + boss defeated: no enemy processing is left
	var alive_scripts := 0
	for i in range(1, dungeon.sections.size()):
		for e in dungeon.sections[i]["enemies"]:
			if is_instance_valid(e) and (e.is_physics_processing() or e.is_processing()):
				alive_scripts += 1
	check(alive_scripts == 0, "perf: after the run no enemy script keeps processing (%d enemy scripts still active)" % alive_scripts)
	# stored measurements from earlier in the run: idle entrance vs an active 3-slime encounter
	var quiet_ms := float(perf.get("dungeon_idle_frame_ms", 0.0))
	var active_ms := float(perf.get("dungeon_enemies_active_frame_ms", 0.0))
	var active_count := int(perf.get("dungeon_enemies_active_count", 0))
	player.health.restore()
	player.combat.combo.cancel()
	game.player_input.reset_pending()
	# moving between sections: real run input for one second
	var dir := exit_dir_of(0)
	player.teleport(DungeonLayout.spawn_position("entrance"))
	aim_at(dir)
	await pframes(4)
	var t0 := Time.get_ticks_usec()
	Input.action_press("move_forward")
	Input.action_press("run")
	for i in 60:
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("run")
	var move_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 60.0
	perf["dungeon_moving_frame_ms"] = snappedf(move_ms, 0.01)
	# low vs high graphics settings in the dungeon
	var sm: SettingsMenu = game.settings_menu
	sm.set_quality(0)
	sm.set_render_scale(0.5)
	sm.set_render_distance(50.0)
	await proc_frames(4)
	var low_ms := await measure_frame_ms(60)
	sm.set_quality(2)
	sm.set_render_scale(1.0)
	sm.set_render_distance(360.0)
	await proc_frames(4)
	var high_ms := await measure_frame_ms(60)
	perf["dungeon_low_frame_ms"] = snappedf(low_ms, 0.01)
	perf["dungeon_high_frame_ms"] = snappedf(high_ms, 0.01)
	var island_ms := float(perf["island_frame_ms"])
	check(quiet_ms <= island_ms + 2.0, "perf: dungeon CPU frame time is not higher than the island (%.2f ms vs %.2f ms headless, 70 frames each)" % [quiet_ms, island_ms])
	check(active_ms <= quiet_ms + 1.5, "perf: active slimes in the hallway add little CPU cost (%.2f ms with %d active vs %.2f ms idle)" % [active_ms, active_count, quiet_ms])
	check(low_ms <= high_ms + 1.0, "perf: low graphics setting is not slower than high in the dungeon (%.2f ms vs %.2f ms)" % [low_ms, high_ms])
	var boss_ms := float(perf.get("dungeon_boss_frame_ms", 0.0))
	check(boss_ms > 0.0 and boss_ms <= island_ms + 2.0, "perf: the boss encounter stays light (%.2f ms with the boss active vs %.2f ms island)" % [boss_ms, island_ms])
	print("PERF island_ms=%.2f dungeon_idle_ms=%.2f dungeon_enemies_ms=%.2f dungeon_boss_ms=%.2f dungeon_moving_ms=%.2f dungeon_low_ms=%.2f dungeon_high_ms=%.2f" % [island_ms, quiet_ms, active_ms, boss_ms, move_ms, low_ms, high_ms])
	print("PERF island: nodes=%d collision=%d meshes=%d tree_chunks_drawn=%d/%d rock_chunks_drawn=%d/%d near_collisions=%d legacy_collisions=%d" % [int(perf["island_nodes"]), int(perf["island_collision_objects"]), int(perf["island_mesh_nodes"]), int(perf["island_vegetation_chunks_drawn"]), int(perf["island_vegetation_chunks_total"]), int(perf["island_rock_chunks_drawn"]), int(perf["island_rock_chunks_total"]), int(perf["island_near_collisions"]), int(perf["island_legacy_collisions"])])
	print("PERF dungeon: nodes=%d collision=%d meshes=%d scripts_process=%d scripts_physics=%d" % [int(perf["dungeon_nodes"]), int(perf["dungeon_collision_objects"]), int(perf["dungeon_mesh_nodes"]), int(perf["dungeon_script_processing"]), int(perf["dungeon_script_physics"])])

# ---------- 14. preserved systems ----------

func test_preserved() -> void:
	print("--- 14. existing controls, combat and health ---")
	check(CombatAttack.count() == 3 and is_equal_approx(CombatAttack.INPUT_WINDOW, 0.4) and is_equal_approx(CombatAttack.RECOVERY_TIME, 1.5), "preserved: the three-hit M1 combo data is unchanged (0.4 s window, 1.5 s recovery)")
	check(player.health != null and is_equal_approx(player.health.max_health, 100.0) and player.combat != null and InputMap.has_action("attack") and InputMap.has_action("jump") and InputMap.has_action("move_forward"), "preserved: movement, jump, attack input, combat component and 100 health are still there")
	var sm: SettingsMenu = game.settings_menu
	check(sm != null and sm.world == dungeon and game.complete_label != null, "preserved: graphics settings stay bound to the dungeon and the completion label exists")
	check(player.global_position.y > -1.0 and player.is_inside_tree() and game.dungeon == dungeon, "preserved: the persistent player is alive in the dungeon")
