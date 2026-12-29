extends SceneTree
func _initialize() -> void:
	var world := World.new()
	root.add_child(world)
	await process_frame
	var city := world.city
	for b in city.buildings:
		var p := Vector2(b.global_position.x, b.global_position.z)
		var half_min := minf(b.width, b.depth) * 0.5
		if not CityLayout.road_clear(p, half_min + 0.3):
			print("ON ROAD: ", b.building_id, " pos=", p, " half=", half_min, " r=", p.length(), " |z|=", absf(p.y), " |x|=", absf(p.x))
		var rad := 0.0
		for c in [Vector2(-b.width*0.5,-b.depth*0.5),Vector2(b.width*0.5,-b.depth*0.5),Vector2(-b.width*0.5,b.depth*0.5),Vector2(b.width*0.5,b.depth*0.5)]:
			var wp: Vector3 = b.to_global(Vector3(c.x, 0, c.y))
			rad = minf(rad, Vector2(wp.x, wp.z).length()) if rad != 0.0 else Vector2(wp.x, wp.z).length()
		if rad < CityLayout.CLEAR_RADIUS + 2.0:
			print("IN CIRCLE: ", b.building_id, " edge=", rad)
	for g in city.plan["gardens"]:
		if (g["pos"] as Vector2).length() - float(g["radius"]) < CityLayout.CLEAR_RADIUS:
			print("GARDEN IN CIRCLE: ", g)
	for l in city.lamps:
		if Vector2(l.global_position.x, l.global_position.z).length() < CityLayout.CLEAR_RADIUS + 2.0:
			print("LAMP IN CIRCLE: ", l.global_position)
	var player_probe := Node3D.new()
	root.add_child(player_probe)
	var life := CityLife.new()
	root.add_child(life)
	life.setup(world, player_probe)
	for i in 6:
		await physics_frame
	print("built=", life.built, " npcs=", life.npcs.size(), " nodes=", life.nav.node_count(), " edges=", life.nav.edge_count())
	var homes := {}
	for v in life.npcs:
		homes[v.home_marker] = true
	print("homes=", homes.keys())
	for pair in [["gate_inside_north","gate_inside_south"],["gate_inside_east","gate_inside_west"],["gate_inside_south","fountain"],["fountain","castle_gate"],["south_plaza","royal_garden"]]:
		var a = pair[0]; var b = pair[1]
		print(pair, " has=", life.nav.has_named(a), life.nav.has_named(b), " blocked=", life.nav.spot_blocked(life.nav.named_point(a)), life.nav.spot_blocked(life.nav.named_point(b)), " route=", life.nav.route(life.nav.named_point(a), life.nav.named_point(b)).size())
	var bad := 0
	for v in life.npcs:
		var r := life.nav.route(life.nav.named_point(v.home_marker), life.nav.named_point(v.work_marker))
		if r.size() < 2:
			bad += 1
			if bad <= 8:
				print("NO ROUTE ", v.display_name, " home=", v.home_marker, " work=", v.work_marker, " hb=", life.nav.spot_blocked(life.nav.named_point(v.home_marker)), " wb=", life.nav.spot_blocked(life.nav.named_point(v.work_marker)))
	print("portal y diff=", world.portal.portal_center.y - (world.terrain.height_at(0,330)+1.25))
	quit(0)
