extends SceneTree
# Temporary profiling tool (not part of the game): measures client CPU cost.
# Run: godot --headless --path . --script res://tools/profile_perf.gd

func _count(n: Node, out: Dictionary) -> void:
	out["nodes"] += 1
	if n is Node3D:
		out["node3d"] += 1
	if n is CollisionObject3D:
		out["collision"] += 1
	if n is MeshInstance3D:
		out["mesh"] += 1
	if n is MultiMeshInstance3D:
		out["mmesh"] += 1
		out["mmesh_instances"] += (n as MultiMeshInstance3D).multimesh.instance_count if (n as MultiMeshInstance3D).multimesh != null else 0
	if n is Skeleton3D:
		out["skeleton"] += 1
	if n is Label3D:
		out["label3d"] += 1
	if n.get_script() != null and n.is_processing():
		out["processing_scripts"] += 1
	if n.get_script() != null and n.is_physics_processing():
		out["physics_scripts"] += 1
	for c in n.get_children():
		_count(c, out)

func _measure(label: String, frames := 90) -> float:
	for i in 6:
		await process_frame
	var t := Time.get_ticks_usec()
	for i in frames:
		await process_frame
	var ms := float(Time.get_ticks_usec() - t) / 1000.0 / float(frames)
	print("PROFILE ", label, " frame_ms=", snappedf(ms, 0.01))
	return ms

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var t0 := Time.get_ticks_usec()
	var t_w := Time.get_ticks_usec()
	var w := World.new()
	w.build_timing = true
	root.add_child(w)
	print("PROFILE world_build_ms=", snappedf(float(Time.get_ticks_usec() - t_w) / 1000.0, 1.0))
	var t_f := Time.get_ticks_usec()
	w.queue_free()
	await process_frame
	await process_frame
	print("PROFILE world_free_ms=", snappedf(float(Time.get_ticks_usec() - t_f) / 1000.0, 1.0))
	await process_frame
	var game := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var t_add := Time.get_ticks_usec() - t0
	for i in 20:
		await process_frame
	var t_ready := Time.get_ticks_usec() - t0
	var stats := {"nodes": 0, "node3d": 0, "collision": 0, "mesh": 0, "mmesh": 0, "mmesh_instances": 0, "skeleton": 0, "label3d": 0, "processing_scripts": 0, "physics_scripts": 0}
	_count(game, stats)
	print("PROFILE add_ms=", snappedf(t_add / 1000.0, 1.0), " ready_ms=", snappedf(t_ready / 1000.0, 1.0))
	print("PROFILE stats=", stats)
	print("PROFILE groups interactable=", get_nodes_in_group("interactable").size(), " doors=", get_nodes_in_group("doors").size(), " npcs=", get_nodes_in_group("npcs").size(), " veg=", get_nodes_in_group("vegetation").size(), " rocks=", get_nodes_in_group("environment_objects").size())
	await _measure("baseline")
	var world: World = game.world
	# 1) disable all NPC physics
	world.get_tree().call_group("npcs", "set_physics_process", false)
	await _measure("no_npc_physics")
	# 2) disable vegetation + rocks
	world.vegetation.set_process(false)
	world.env_objects.set_process(false)
	await _measure("no_veg_rock_visibility")
	# 3) disable grass + ground cover
	world.grass.set_process(false)
	world.ground_cover.set_process(false)
	await _measure("no_grass_cover")
	# 4) terrain visibility
	world.terrain.set_process(false)
	await _measure("no_terrain_visibility")
	# 5) all scripts off except player
	world.set_process(false)
	game.player.set_physics_process(false)
	world.get_tree().call_group("doors", "set_process", false)
	await _measure("no_player_world")
	# 6) dungeon dimension: build time, transition time, steady frame time
	var t_d := Time.get_ticks_usec()
	var dungeon: Dungeon = (load("res://scenes/dungeon/dungeon.tscn") as PackedScene).instantiate() as Dungeon
	root.add_child(dungeon)
	print("PROFILE dungeon_build_ms=", snappedf(float(Time.get_ticks_usec() - t_d) / 1000.0, 1.0), " nodes=", dungeon.structure.get_child_count(), " lights=", dungeon.torch_lights.size())
	dungeon.queue_free()
	await process_frame
	await process_frame
	# fresh game, then portal transition through Game.enter_dimension (same code the portal uses)
	var game2 := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game2)
	for i in 30:
		await process_frame
	var world_before_ms := await _measure("world_default")
	var t_tr := Time.get_ticks_usec()
	game2.enter_dimension(PortalLink.DUNGEON_FIRST_SCENE, "entrance", "profile")
	var tr_ms := float(Time.get_ticks_usec() - t_tr) / 1000.0
	await _measure("dungeon_after_portal")
	print("PROFILE transition_ms=", snappedf(tr_ms, 1.0), " world_frame_ms=", snappedf(world_before_ms, 0.01), " world_freed=", not is_instance_valid(game2.world), " dimension=", game2.dimension.dimension_id if game2.dimension != null else "none")
	quit(0)
