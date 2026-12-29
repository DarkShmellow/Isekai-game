extends SceneTree
# Dev probe: builds the world headless and prints city facts. Not part of the game.

func _initialize() -> void:
	await run()

func run() -> void:
	var t0 := Time.get_ticks_msec()
	var world := World.new()
	root.add_child(world)
	await process_frame
	print("build ms: ", Time.get_ticks_msec() - t0)
	var t := world.terrain
	print("tower pad h=", t.pad_height("tower"), " city pad h=", t.pad_height("city"))
	print("tower center h=", t.height_at(0, 0), " city h at 150=", t.height_at(150, 0), " h at 210=", t.height_at(210, 0), " h at 300=", t.height_at(300, 0))
	var city := world.city
	print("buildings=", city.buildings.size(), " stalls=", city.stalls.size(), " lamps=", city.lamps.size(), " walls=", city.wall_segment_count, " gates=", city.gate_count, " garden trees=", city.tree_count)
	var counts := {}
	var furniture_total := 0
	for b in city.buildings:
		counts[b.district] = int(counts.get(b.district, 0)) + 1
		furniture_total += b.furniture_count
	print("districts=", counts, " furniture=", furniture_total)
	for b in city.buildings:
		if b.district == "residential":
			pass
	var styles := {}
	for b in city.buildings:
		styles[b.style] = int(styles.get(b.style, 0)) + 1
	print("styles=", styles)
	var p := world.portal
	print("portal center=", p.portal_center, " reserve=", WorldLayout.PORTAL_RESERVE_RADIUS)
	var pm := Vector2(p.portal_center.x, p.portal_center.z)
	print("portal terrain h: center=", t.height_at(pm.x, pm.y), " edges: ",
		t.height_at(pm.x + 14, pm.y), ", ", t.height_at(pm.x - 14, pm.y), ", ", t.height_at(pm.x, pm.y + 14), ", ", t.height_at(pm.x, pm.y - 14),
		" stream dist=", t.stream_distance(pm.x, pm.y), " slope=", t.slope_at(pm.x, pm.y))
	# trees/rocks inside city?
	var in_city_trees := 0
	for tr in get_nodes_in_group("vegetation"):
		var gp: Vector3 = (tr as Node3D).global_position
		if Vector2(gp.x, gp.z).length() < 216.0:
			in_city_trees += 1
	var in_city_rocks := 0
	for rk in get_nodes_in_group("environment_objects"):
		var gp2: Vector3 = (rk as Node3D).global_position
		if Vector2(gp2.x, gp2.z).length() < 216.0:
			in_city_rocks += 1
	print("trees in city=", in_city_trees, " rocks in city=", in_city_rocks)
	# city life markers / nav
	var roster: Array = CityLife.new().make_roster(city)
	print("roster=", roster.size())
	var missing := 0
	for e in roster:
		for key in [str(e["home"]), str(e["work"])]:
			if not city.markers.has(key):
				missing += 1
				print("missing marker ", key, " for ", e["name"])
	print("missing markers=", missing, " city markers=", city.markers.size(), " nav names=", city.nav_names.size())
	# reserved checks
	print("grass_blocked(0,0)=", city.blocks_ground(0, 0), " (50,0)=", city.blocks_ground(50, 0), " (150,0)=", city.blocks_ground(150, 0), " (0,0)=", CityLayout.grass_blocked(0, 0))
	quit(0)
