extends SceneTree
func _initialize() -> void:
	var world := World.new()
	root.add_child(world)
	await process_frame
	for i in 2:
		await physics_frame
	var city := world.city
	var player_probe := Node3D.new()
	root.add_child(player_probe)
	var life := CityLife.new()
	root.add_child(life)
	life.setup(world, player_probe)
	for i in 4:
		await physics_frame
	var nav: VillageNav = life.nav
	print("npcs=", life.npcs.size(), " nodes=", nav.node_count(), " edges=", nav.edge_count())
	# degree per node
	var deg := {}
	for i in nav.node_count():
		deg[i] = 0
	for ep in nav.edge_pairs():
		deg[ep.x] += 1
		deg[ep.y] += 1
	var deg0: Array = []
	for i in nav.node_count():
		if deg[i] == 0:
			deg0.append(nav.names[i])
	print("isolated nodes: ", deg0)
	# BFS components
	var adj := {}
	for i in nav.node_count():
		adj[i] = []
	for ep in nav.edge_pairs():
		adj[ep.x].append(ep.y)
		adj[ep.y].append(ep.x)
	var comp := {}
	var cid := 0
	var sizes := []
	for i in nav.node_count():
		if comp.has(i):
			continue
		cid += 1
		var q := [i]
		comp[i] = cid
		var sz := 0
		while not q.is_empty():
			var u = q.pop_back()
			sz += 1
			for w in adj[u]:
				if not comp.has(w):
					comp[w] = cid
					q.append(w)
		sizes.append(sz)
	print("components: ", sizes)
	for pair in [["gate_inside_north","gate_inside_south"],["gate_inside_east","gate_inside_west"],["gate_inside_south","fountain"],["fountain","castle_gate"],["south_plaza","royal_garden"]]:
		var a = nav.names.find(pair[0]); var b = nav.names.find(pair[1])
		print(pair, " comp=", comp.get(a, -1), "/", comp.get(b, -1), " route=", nav.route(nav.named_point(pair[0]), nav.named_point(pair[1])).size())
	var bad := 0
	for v in life.npcs:
		var ha = nav.names.find(v.home_marker); var wa = nav.names.find(v.work_marker)
		var r := nav.route(nav.named_point(v.home_marker), nav.named_point(v.work_marker))
		if r.size() < 2:
			bad += 1
			if bad <= 10:
				print("NO ROUTE ", v.display_name, " home=", v.home_marker, "(", comp.get(ha,-1), ", deg", deg.get(ha,0), ", blocked ", nav.spot_blocked(nav.named_point(v.home_marker)), ") work=", v.work_marker, "(", comp.get(wa,-1), ", deg", deg.get(wa,0), ", blocked ", nav.spot_blocked(nav.named_point(v.work_marker)), ")")
	print("bad routes=", bad)
	for v in life.npcs:
		if bad > 0 and v.display_name == "Sir Garrett":
			print("garrett route=", nav.route(nav.named_point(v.work_marker), nav.named_point(v.home_marker)).size())
	quit(0)
