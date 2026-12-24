class_name Village
extends RefCounted
# The village world: ground, paths, the player's detailed house, simple houses, and places people work.

var group := Node3D.new()
var boxes: Array = []    # [Rect2(x, z, w, d), bottom, top]
var circles: Array = []  # [x, z, radius, bottom, top]
var houses: Array = []   # Array of dictionaries: {x, z, door, home, tangent}
var house: House         # the player's detailed house (house 0)

var path_nodes: Array = []
var path_adj: Array = []
var path_edges: Array = []

var farms: Array = [Vector3(9, 0, -14), Vector3(-14, 0, 4), Vector3(7, 0, 14)]
var stalls: Array = [Vector3(-5, 0, 1.8), Vector3(5, 0, 1.8)]
var gate_spots: Array = [Vector3(0, 0, -32.2), Vector3(1.6, 0, -31.5), Vector3(-1.6, 0, -31.5), Vector3(0.8, 0, -29.6), Vector3(-0.8, 0, -29.8), Vector3(0.1, 0, -28.4)]
var builder_spot := Vector3(2.6, 0, -16.5)
var gardener_spots: Array = [Vector3(-2, 0, -1.2), Vector3(2.2, 0, 1.2), Vector3(-3, 0, 3.2), Vector3(3.5, 0, -3.5)]
var healer_spot := Vector3(-3, 0, -21.5)
var mayor_spot := Vector3(4, 0, -26.3)
var station_spot := Vector3(4, 0, -25.2)

var _aura: MeshInstance3D

func _init() -> void:
	_build()

# ---------------- path graph ----------------

func _init_paths() -> void:
	path_nodes = [Vector3(0, 0, -32), Vector3(0, 0, 0), Vector3(0, 0, 19), Vector3(26, 0, 0), Vector3(-26, 0, 0)]
	path_adj = [[], [], [], [], []]
	path_edges = [Vector2i(0, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(1, 4)]

func _add_node(p: Vector3, near := 0.3) -> int:
	for i in range(path_nodes.size()):
		if (path_nodes[i] as Vector3).distance_to(p) < near:
			return i
	path_nodes.append(p)
	path_adj.append([])
	return path_nodes.size() - 1

func _connect(a: int, b: int) -> void:
	if a == b:
		return
	if not (path_adj[a] as Array).has(b):
		path_adj[a].append(b)
	if not (path_adj[b] as Array).has(a):
		path_adj[b].append(a)

func _nearest_on_path(p: Vector3) -> Dictionary:
	var bx := 0.0
	var bz := 0.0
	var bd := INF
	var be := 0
	for ei in range(path_edges.size()):
		var e: Vector2i = path_edges[ei]
		var a: Vector3 = path_nodes[e.x]
		var b: Vector3 = path_nodes[e.y]
		var vx := b.x - a.x
		var vz := b.z - a.z
		var l2 := vx * vx + vz * vz
		if l2 == 0.0:
			l2 = 1.0
		var t := ((p.x - a.x) * vx + (p.z - a.z) * vz) / l2
		t = clampf(t, 0.0, 1.0)
		var qx := a.x + vx * t
		var qz := a.z + vz * t
		var d := sqrt((p.x - qx) * (p.x - qx) + (p.z - qz) * (p.z - qz))
		if d < bd:
			bd = d
			bx = qx
			bz = qz
			be = ei
	return {"x": bx, "z": bz, "edge": be}

func _link_point(p: Vector3) -> int:
	var near := _nearest_on_path(p)
	var j := _add_node(Vector3(near["x"], 0, near["z"]), 0.35)
	var e: Vector2i = path_edges[near["edge"]]
	_connect(j, e.x)
	_connect(j, e.y)
	var q := _add_node(Vector3(p.x, 0, p.z), 0.22)
	_connect(j, q)
	return q

func route(from: Vector3, to: Vector3) -> Array:
	var a := _link_point(from)
	var b := _link_point(to)
	var n := path_nodes.size()
	var dist: Array = []
	var prev: Array = []
	var done: Array = []
	for i in range(n):
		dist.append(INF)
		prev.append(-1)
		done.append(false)
	dist[a] = 0.0
	for _it in range(n):
		var u := -1
		var best := INF
		for i in range(n):
			if not done[i] and dist[i] < best:
				best = dist[i]
				u = i
		if u < 0:
			break
		done[u] = true
		if u == b:
			break
		for v in path_adj[u]:
			var w := (path_nodes[u] as Vector3).distance_to(path_nodes[v])
			if dist[u] + w < dist[v]:
				dist[v] = dist[u] + w
				prev[v] = u
	var chain: Array = []
	var c := b
	while c != -1:
		chain.append(c)
		c = prev[c]
	chain.reverse()
	var pts: Array = []
	for idx in chain:
		pts.append(path_nodes[idx])
	if pts.is_empty() or (pts[pts.size() - 1] as Vector3).distance_to(to) > 0.2:
		pts.append(to)
	return pts

# ---------------- builders ----------------

func _build_house(x: float, z: float, w: float, d: float, wall: int, roof_c: int) -> Dictionary:
	var g := Node3D.new()
	var h := 2.6
	g.add_child(W.box(w, h, d, wall, 0, h / 2.0, 0))
	var roof_m := MeshInstance3D.new()
	var cm := PrismMesh.new()
	cm.size = Vector3(w + 0.7, 1.8, d + 0.7)
	roof_m.mesh = cm
	roof_m.material_override = W.mat(roof_c)
	roof_m.position.y = h + 0.9
	g.add_child(roof_m)
	g.add_child(W.box(0.85, 1.7, 0.12, 0x6b4226, 0, 0.85, d / 2.0 + 0.04))
	g.add_child(W.box(0.1, 0.1, 0.06, 0xd9b23a, 0.28, 0.85, d / 2.0 + 0.1))
	for wx in [-w * 0.3, w * 0.3]:
		g.add_child(W.box(0.65, 0.65, 0.1, 0x9fd0e8, wx, 1.55, d / 2.0 + 0.04))
	var length := sqrt(x * x + z * z)
	if length == 0.0:
		length = 1.0
	var dirx := -x / length
	var dirz := -z / length
	g.position = Vector3(x, 0, z)
	g.rotation.y = atan2(dirx, dirz)
	group.add_child(g)
	var door := Vector3(x + dirx * (d / 2.0 + 0.14), 0, z + dirz * (d / 2.0 + 0.14))
	var home := Vector3(x + dirx * (d / 2.0 + 1.35), 0, z + dirz * (d / 2.0 + 1.35))
	var tangent := Vector3(-dirz, 0, dirx)
	circles.append([x, z, (w / 2.0 + d / 2.0) / 2.0 + 0.3, 0.0, h + 1.8])
	return {"x": x, "z": z, "door": door, "home": home, "tangent": tangent}

func _build() -> void:
	var g := group
	_init_paths()

	# ground
	var ground := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 64.0
	disc.bottom_radius = 64.0
	disc.height = 0.02
	disc.radial_segments = 48
	ground.mesh = disc
	ground.material_override = W.mat(0x6fa24a)
	ground.position.y = -0.01
	g.add_child(ground)
	# plaza
	var plaza := MeshInstance3D.new()
	var pmesh := CylinderMesh.new()
	pmesh.top_radius = 7.0
	pmesh.bottom_radius = 7.0
	pmesh.height = 0.03
	pmesh.radial_segments = 32
	plaza.mesh = pmesh
	plaza.material_override = W.mat(0xc2a475)
	plaza.position.y = 0.015
	g.add_child(plaza)
	# paths
	var x_path := W.box(68, 0.03, 3, 0xbfa274, 0, 0.015, 0)
	g.add_child(x_path)
	g.add_child(W.box(3, 0.03, 54, 0xbfa274, 0, 0.016, -33))
	g.add_child(W.box(2.6, 0.03, 13, 0xbfa274, 0, 0.016, 12.5))

	# houses
	var walls := [0xe8d9b5, 0xd9b38c, 0xcbb994, 0xf0e6d2, 0xb98b6a, 0xd8c8a8]
	var roofs := [0x8a3b2e, 0x6b4423, 0x7a4a3a, 0x4f5d3a, 0x5b4a6b, 0x8a5a2b]
	# 0: own house - the detailed house with an interior
	house = House.new()
	g.add_child(house.group)
	houses.append({"x": 0.0, "z": 22.0, "door": house.npc_door, "home": house.home_spot, "tangent": Vector3(1, 0, 0)})
	var ci := 0
	for a in [30, 60, 90, 120, 150, 210, 240, 270, 300, 330]:
		var rad := deg_to_rad(a)
		var x := 22.0 * sin(rad)
		var z := -22.0 * cos(rad)
		houses.append(_build_house(x, z, 4.6, 3.8, walls[ci % 6], roofs[ci % 6]))
		ci += 1
	for a in [45, 135, 225, 315]:
		var rad2 := deg_to_rad(a)
		var x2 := 11.0 * sin(rad2)
		var z2 := -11.0 * cos(rad2)
		houses.append(_build_house(x2, z2, 4.6, 3.8, walls[ci % 6], roofs[ci % 6]))
		ci += 1
	houses.append(_build_house(15, -6, 4.6, 3.8, walls[ci % 6], roofs[ci % 6]))

	# dirt path from each house door to the nearest main path
	for h in houses:
		var q := _nearest_on_path(h["door"])
		var dx: float = q["x"] - h["door"].x
		var dz: float = q["z"] - h["door"].z
		var length := sqrt(dx * dx + dz * dz)
		if length > 0.5:
			var strip := W.box(1.25, 0.02, length, 0xc4a77a, (h["door"].x + q["x"]) / 2.0, 0.013, (h["door"].z + q["z"]) / 2.0)
			strip.rotation.y = atan2(dx, dz)
			g.add_child(strip)

	# mayor house
	var mg := Node3D.new()
	mg.add_child(W.box(8, 3.4, 5, 0xdcc9a0, 0, 1.7, 0))
	var mroof := MeshInstance3D.new()
	var pr := PrismMesh.new()
	pr.size = Vector3(8.4, 2.2, 5.4)
	mroof.mesh = pr
	mroof.material_override = W.mat(0x7a4a3a)
	mroof.position.y = 3.4 + 1.1
	mg.add_child(mroof)
	mg.add_child(W.box(1.3, 2.1, 0.14, 0x6b4226, 0, 1.05, 2.54))
	for wx in [-2.6, 2.6]:
		mg.add_child(W.box(1.0, 1.0, 0.12, 0x9fd0e8, wx, 1.9, 2.54))
	mg.position = Vector3(-8, 0, -27)
	g.add_child(mg)
	boxes.append([Rect2(-12.3, -29.8, 8.6, 5.6), 0.0, 3.4])

	# mayor station booth
	g.add_child(W.box(0.14, 2.5, 0.14, 0x7a4a3a, 2.9, 1.25, -24.7))
	g.add_child(W.box(0.14, 2.5, 0.14, 0x7a4a3a, 5.1, 1.25, -24.7))
	g.add_child(W.box(0.14, 2.5, 0.14, 0x7a4a3a, 2.9, 1.25, -25.9))
	g.add_child(W.box(0.14, 2.5, 0.14, 0x7a4a3a, 5.1, 1.25, -25.9))
	g.add_child(W.box(2.9, 0.14, 2.0, 0x8a3b2e, 4, 2.6, -25.3))
	g.add_child(W.box(1.7, 0.9, 0.5, 0x8a5a2b, 4, 0.45, -25.2))
	boxes.append([Rect2(3.0, -25.55, 2.0, 0.7), 0.0, 2.7])

	# gate pillars
	for gx in [-2.4, 2.4]:
		g.add_child(W.box(1.0, 2.9, 1.0, 0x8f8f8f, gx, 1.45, -34))
		g.add_child(W.box(1.2, 0.3, 1.2, 0x7a7a7a, gx, 3.0, -34))
		circles.append([gx, -34, 0.75, 0.0, 3.15])

	# market stalls
	var stall_colors := [0xc0392b, 0x2e6da4]
	for i in range(stalls.size()):
		var s: Vector3 = stalls[i]
		var st := Node3D.new()
		st.add_child(W.box(3, 0.16, 1.5, 0x8a5a2b, 0, 0.92, 0))
		for lx in [-1.35, 1.35]:
			for lz in [-0.6, 0.6]:
				st.add_child(W.box(0.12, 0.9, 0.12, 0x6b4226, lx, 0.45, lz))
		for lx in [-1.5, 1.5]:
			for lz in [-0.8, 0.8]:
				st.add_child(W.box(0.12, 2.6, 0.12, 0x6b4226, lx, 1.3, lz))
		st.add_child(W.box(3.5, 0.12, 2.0, stall_colors[i], 0, 2.65, 0))
		st.add_child(W.box(0.4, 0.25, 0.4, 0xd9534f, -0.9, 1.12, 0.3))
		st.add_child(W.box(0.4, 0.25, 0.4, 0xf0c040, -0.3, 1.12, 0.3))
		st.add_child(W.box(0.4, 0.25, 0.4, 0x4caf50, 0.3, 1.12, 0.3))
		st.add_child(W.box(0.4, 0.25, 0.4, 0x8d6e63, 0.9, 1.12, 0.3))
		st.position = s
		g.add_child(st)
		# only the table blocks; the player can jump on it under the canopy
		boxes.append([Rect2(s.x - 1.5, s.z - 0.75, 3.0, 1.5), 0.0, 1.0])

	# farms
	for f in farms:
		g.add_child(W.box(6, 0.05, 4, 0x7a5230, f.x, 0.03, f.z))
		for r in range(4):
			for c in range(7):
				g.add_child(W.box(0.28, 0.32, 0.28, 0x5aa03c, f.x - 2.4 + c * 0.8, 0.19, f.z - 1.4 + r * 0.9))
		for fp in [[-3, -2], [3, -2], [-3, 2], [3, 2]]:
			g.add_child(W.box(0.16, 0.8, 0.16, 0x8a6a44, f.x + fp[0], 0.4, f.z + fp[1]))

	# well
	var well := Node3D.new()
	well.add_child(W.cyl(0.95, 1.05, 0.9, 0x9a9a9a, 0, 0.45, 0, 12))
	well.add_child(W.cyl(0.75, 0.75, 0.05, 0x3d7ea6, 0, 0.86, 0, 12))
	for wx in [-1, 1]:
		well.add_child(W.box(0.14, 2.1, 0.14, 0x6b4226, wx, 1.05, 0))
	well.add_child(W.box(2.6, 0.12, 1.4, 0x8a3b2e, 0, 2.15, 0))
	well.position = Vector3(-3.6, 0, -3.2)
	g.add_child(well)
	circles.append([-3.6, -3.2, 1.05, 0.0, 0.92])

	# healer green aura
	_aura = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.1
	tm.outer_radius = 1.7
	tm.rings = 32
	tm.ring_segments = 6
	_aura.mesh = tm
	_aura.material_override = W.sm(0x4dff88, 0.9, 0.0, 0x4dff88, 1.2)
	_aura.position = Vector3(healer_spot.x, 0.06, healer_spot.z)
	_aura.scale = Vector3(1, 0.15, 1)
	g.add_child(_aura)
	g.add_child(W.box(1.4, 0.08, 0.8, 0x8a5a2b, station_spot.x - 0.4, 0.04, station_spot.z + 0.3))

	# trees around the edge
	var r := W.rng(991)
	var leaf_colors := [0x3f7a3a, 0x4e8a3f, 0x2f6a34, 0x5a8f3a]
	var placed := 0
	var guard := 0
	while guard < 400 and placed < 130:
		guard += 1
		var a := r.randf() * PI * 2.0
		var rad3 := 31.0 + r.randf() * 26.0
		var tx := cos(a) * rad3
		var tz := sin(a) * rad3
		if absf(tx) < 4.5 and tz < -18.0:
			continue
		var pine := r.randf() < 0.45
		g.add_child(W.cyl(0.22, 0.34, 2.4, 0x6b4a2a, tx, 1.2, tz, 6))
		var leaf_col: int = leaf_colors[r.randi() % leaf_colors.size()]
		if pine:
			var leaf := W.cone(1.5, 3.2, leaf_col, tx, 4.0, tz, 7)
			leaf.rotation.y = r.randf() * 3.0
			leaf.scale = Vector3(0.9, 1.2, 0.9)
			g.add_child(leaf)
		else:
			var leaf2 := W.sphere(1.7, leaf_col, tx, 3.4, tz, 6, 4)
			leaf2.rotation.y = r.randf() * 3.0
			g.add_child(leaf2)
		placed += 1

func update(_dt: float, time: float) -> void:
	var s := 1.0 + sin(time * 3.0) * 0.08
	_aura.scale = Vector3(s, 0.15 * s, s)
