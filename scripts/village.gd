class_name Village
extends RefCounted
# Elden Village: plaza, streets, the player's detailed house, kit-built village houses,
# market, farms, well, smithy, healer garden, gate and trees.
# All houses face a street on the four main directions, so every collider is a real box.

const KIT := "res://Assets/Quaternius/MedievalVillageMegaKit/glTF/"
const WALL_H := 3.12

static var _kit_cache: Dictionary = {}

var group := Node3D.new()
var boxes: Array = []    # [Rect2(x, z, w, d), bottom, top]
var circles: Array = []  # [x, z, radius, bottom, top]
var houses: Array = []   # Array of dictionaries: {x, z, door, home, tangent}
var house: House         # the player's detailed house (house 0)

var path_nodes: Array = []
var path_adj: Array = []
var path_edges: Array = []

var farms: Array = [Vector3(14, 0, 10.5), Vector3(-14, 0, 10.5), Vector3(12, 0, -14)]
var stalls: Array = [Vector3(-5.5, 0, 2.4), Vector3(5.5, 0, 2.4)]
var gate_spots: Array = [Vector3(0, 0, -32.2), Vector3(1.6, 0, -31.5), Vector3(-1.6, 0, -31.5), Vector3(0.8, 0, -29.6), Vector3(-0.8, 0, -29.8), Vector3(0.1, 0, -28.4)]
var builder_spot := Vector3(3.6, 0, -8.4)
var gardener_spots: Array = [Vector3(-4.6, 0, -0.8), Vector3(4.6, 0, -0.8), Vector3(-3.0, 0, 4.4), Vector3(3.0, 0, 4.4)]
var healer_spot := Vector3(-3.2, 0, -23.7)
var mayor_spot := Vector3(4, 0, -26.3)
var station_spot := Vector3(4, 0, -25.2)

var _aura: MeshInstance3D

func _init() -> void:
	_build()

# ---------------- path graph ----------------

func _init_paths() -> void:
	path_nodes = [Vector3(0, 0, -36), Vector3(0, 0, 0), Vector3(0, 0, 19), Vector3(30, 0, 0), Vector3(-30, 0, 0)]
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

# ---------------- kit helpers ----------------

func _kit(piece: String) -> Node3D:
	if not _kit_cache.has(piece):
		_kit_cache[piece] = load(KIT + piece + ".gltf")
	return (_kit_cache[piece] as PackedScene).instantiate() as Node3D

func _put(parent: Node3D, piece: String, pos: Vector3, rot_y := 0.0) -> Node3D:
	var n := _kit(piece)
	n.position = pos
	n.rotation.y = rot_y
	parent.add_child(n)
	return n

# ---------------- house builder ----------------

# A house made from the Medieval Village kit. The front wall (with the door) faces local +z.
# w and d are even numbers of 2 m wall modules. yaw turns the front toward the street:
# 0 = +z, PI = -z, PI/2 = +x, -PI/2 = -x.
func _add_kit_house(x: float, z: float, yaw: float, w: int, d: int, style: String, roof: String, door_x: float, shutters: bool, chimney: bool) -> Dictionary:
	var idx := "Plaster" if style == "plaster" else "UnevenBrick"
	var g := Node3D.new()
	g.position = Vector3(x, 0, z)
	g.rotation.y = yaw
	group.add_child(g)
	var hw := float(w) / 2.0
	var hd := float(d) / 2.0

	# stone plinth under the walls
	g.add_child(W.box(float(w) + 0.30, 0.20, float(d) + 0.30, 0x8f887d if style == "plaster" else 0x857b72, 0, 0.10, 0))

	# front wall (faces +z): door module plus windows
	var fz := hd - 0.09
	var nx := w / 2
	for i in range(nx):
		var mx := -hw + 1.0 + i * 2.0
		if is_equal_approx(mx, door_x):
			_put(g, "Wall_%s_Door_Flat" % idx, Vector3(mx, 0, fz))
			_put(g, "DoorFrame_Flat_WoodDark", Vector3(mx, 0, fz))
			_put(g, "Door_1_Flat", Vector3(mx - 0.56, 0, fz + 0.02))
			g.add_child(W.box(1.5, 0.14, 0.55, 0xa39c8f, mx, 0.07, hd + 0.28))
		else:
			_put(g, "Wall_%s_Window_Wide_Flat" % idx, Vector3(mx, 0, fz))
			_put(g, "Window_Wide_Flat1", Vector3(mx, 0, fz))
			if shutters:
				_put(g, "WindowShutters_Wide_Flat_Open", Vector3(mx, 0, fz))
			# flower box under the window
			g.add_child(W.box(1.1, 0.14, 0.2, 0x7a5231, mx, 0.82, hd + 0.10))
			for k in range(4):
				var fcol: int = [0xe86a7a, 0xf2c94c, 0xf7f1e3, 0xc58be8][(i + k) % 4]
				g.add_child(W.sphere(0.07, fcol, mx - 0.38 + k * 0.25, 0.92, hd + 0.12, 6, 5))

	# back wall (faces -z)
	var bz := -hd + 0.09
	for i in range(nx):
		var mx2 := -hw + 1.0 + i * 2.0
		var win := i % 2 == 1
		_put(g, "Wall_%s_Window_Wide_Flat" % idx if win else "Wall_%s_Straight" % idx, Vector3(mx2, 0, bz), PI)
		if win:
			_put(g, "Window_Wide_Flat1", Vector3(mx2, 0, bz), PI)

	# side walls: west faces -x, east faces +x
	var nz := d / 2
	for j in range(nz):
		var mz := -hd + 1.0 + j * 2.0
		var win_s := j == nz / 2
		_put(g, "Wall_%s_Window_Wide_Flat" % idx if win_s else "Wall_%s_Straight" % idx, Vector3(-hw + 0.06, 0, mz), -PI / 2.0)
		if win_s:
			_put(g, "Window_Wide_Flat1", Vector3(-hw + 0.06, 0, mz), -PI / 2.0)
		_put(g, "Wall_%s_Window_Wide_Flat" % idx if win_s else "Wall_%s_Straight" % idx, Vector3(hw - 0.06, 0, mz), PI / 2.0)
		if win_s:
			_put(g, "Window_Wide_Flat1", Vector3(hw - 0.06, 0, mz), PI / 2.0)

	# timber corner posts on the plaster houses
	if style == "plaster":
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				_put(g, "Corner_Exterior_Wood", Vector3(cx * (hw - 0.05), 0, cz * (hd - 0.05)))

	# roof and chimney
	_put(g, roof, Vector3(0, WALL_H, 0))
	if chimney:
		_put(g, "Prop_Chimney", Vector3(hw * 0.45, WALL_H + 1.9, -hd * 0.25))

	# world-space door and home spots, and a real box collider
	var dirx := sin(yaw)
	var dirz := cos(yaw)
	var tang := Vector3(cos(yaw), 0, -sin(yaw))
	var door := Vector3(x + dirx * (hd + 0.4) + tang.x * door_x, 0, z + dirz * (hd + 0.4) + tang.z * door_x)
	var home := Vector3(x + dirx * (hd + 1.5) + tang.x * door_x, 0, z + dirz * (hd + 1.5) + tang.z * door_x)
	var swap := absf(sin(yaw)) > 0.5
	var hx := (float(d) / 2.0 if swap else float(w) / 2.0) + 0.15
	var hz := (float(w) / 2.0 if swap else float(d) / 2.0) + 0.15
	boxes.append([Rect2(x - hx, z - hz, hx * 2.0, hz * 2.0), 0.0, WALL_H])
	return {"x": x, "z": z, "door": door, "home": home, "tangent": tang}

# ---------------- builders ----------------

func _build_ground() -> void:
	var g := group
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
	# darker grass patches for variety
	var r := W.rng(313)
	for i in range(26):
		var a := r.randf() * TAU
		var rad := 12.0 + r.randf() * 40.0
		var patch := W.cyl(2.2 + r.randf() * 3.0, 2.2 + r.randf() * 3.0, 0.012, 0x679a45 if i % 2 == 0 else 0x77aa52, cos(a) * rad, 0.004, sin(a) * rad, 14)
		g.add_child(patch)

func _build_plaza() -> void:
	var g := group
	# stone rim, then the cobble floor, then a lighter centre medallion
	g.add_child(W.cyl(9.0, 9.0, 0.03, 0xa8946f, 0, 0.012, 0, 40))
	g.add_child(W.cyl(8.5, 8.5, 0.03, 0xc9b089, 0, 0.02, 0, 40))
	g.add_child(W.cyl(2.6, 2.6, 0.03, 0xb8a07a, 0, 0.026, 0, 28))
	g.add_child(W.cyl(2.2, 2.2, 0.03, 0xd6c19a, 0, 0.03, 0, 28))
	# cobble ring lines
	for ring in [[3.4, 0xb59d78], [5.6, 0xb59d78], [7.6, 0xb59d78]]:
		var rr: float = ring[0]
		for k in range(24):
			var a := TAU * float(k) / 24.0
			var stone := W.box(0.55, 0.02, 0.34, ring[1], cos(a) * rr, 0.036, sin(a) * rr)
			stone.rotation.y = -a + PI / 2.0
			g.add_child(stone)
	# small flower beds at the plaza edge
	for bed in [[-6.4, -2.4], [6.4, -2.4], [-6.4, 5.4], [6.4, 5.4]]:
		var bx: float = bed[0]
		var bz: float = bed[1]
		g.add_child(W.cyl(0.95, 1.0, 0.16, 0x8a7a5e, bx, 0.08, bz, 14))
		g.add_child(W.cyl(0.82, 0.82, 0.06, 0x5a8a3c, bx, 0.17, bz, 14))
		for k in range(7):
			var a2 := TAU * float(k) / 7.0 + bx
			var fcol: int = [0xe86a7a, 0xf2c94c, 0xf7f1e3, 0xc58be8][k % 4]
			g.add_child(W.sphere(0.11, fcol, bx + cos(a2) * 0.5, 0.28, bz + sin(a2) * 0.5, 6, 5))
		circles.append([bx, bz, 1.0, 0.0, 0.2])

func _build_paths() -> void:
	var g := group
	# north-south street (gate to the player's house) and east-west street
	g.add_child(W.box(3.0, 0.03, 56.0, 0xbfa274, 0, 0.015, -7.5))
	g.add_child(W.box(60.0, 0.03, 3.0, 0xbfa274, 0, 0.016, 0))
	# stone kerb stones along the streets
	for k in range(18):
		var z := -33.0 + k * 3.0
		if absf(z) < 9.5:
			continue
		g.add_child(W.box(0.22, 0.06, 1.4, 0xa8946f, -1.62, 0.03, z))
		g.add_child(W.box(0.22, 0.06, 1.4, 0xa8946f, 1.62, 0.03, z))
	for k in range(18):
		var x := -28.5 + k * 3.0
		if absf(x) < 9.5:
			continue
		g.add_child(W.box(1.4, 0.06, 0.22, 0xa8946f, x, 0.03, -1.62))
		g.add_child(W.box(1.4, 0.06, 0.22, 0xa8946f, x, 0.03, 1.62))

func _build() -> void:
	var g := group
	_init_paths()
	_build_ground()
	_build_plaza()
	_build_paths()

	# 0: own house - the detailed house with an interior
	house = House.new()
	g.add_child(house.group)
	houses.append({"x": 0.0, "z": 22.0, "door": house.npc_door, "home": house.home_spot, "tangent": Vector3(1, 0, 0)})

	# village houses: [x, z, yaw, w, d, style, roof, door_x, shutters, chimney]
	var specs := [
		# west street, north row (front faces +z)
		[-14.0, -4.8, 0.0, 6, 4, "plaster", "Roof_RoundTiles_6x4", 0.0, true, true],
		[-21.5, -4.8, 0.0, 4, 4, "brick", "Roof_RoundTiles_4x4", -1.0, false, true],
		# west street, south row (front faces -z)
		[-14.0, 4.8, PI, 6, 4, "brick", "Roof_RoundTiles_6x4", 0.0, false, false],
		[-21.5, 4.8, PI, 4, 4, "plaster", "Roof_RoundTiles_4x4", 1.0, true, true],
		# east street, north row
		[14.0, -4.8, 0.0, 4, 4, "plaster", "Roof_RoundTiles_4x4", 1.0, true, false],
		[21.5, -4.8, 0.0, 6, 4, "brick", "Roof_RoundTiles_6x4", 0.0, false, true],
		# east street, south row
		[14.0, 4.8, PI, 4, 4, "brick", "Roof_RoundTiles_4x4", -1.0, false, true],
		[21.5, 4.8, PI, 6, 4, "plaster", "Roof_RoundTiles_6x4", 0.0, true, false],
		# north street, west side (front faces +x)
		[-4.8, -11.8, PI / 2.0, 4, 4, "plaster", "Roof_RoundTiles_4x4", 1.0, true, false],
		[-4.8, -18.9, PI / 2.0, 6, 4, "brick", "Roof_RoundTiles_6x4", 0.0, false, true],
		[-4.8, -27.4, PI / 2.0, 4, 4, "brick", "Roof_RoundTiles_4x4", 1.0, false, false],
		# north street, east side (front faces -x)
		[4.8, -11.8, -PI / 2.0, 4, 4, "plaster", "Roof_RoundTiles_4x4", -1.0, true, true],
		[4.8, -18.6, -PI / 2.0, 6, 4, "plaster", "Roof_RoundTiles_6x4", 0.0, true, false],		# south, beside the player's yard
		[5.2, 11.0, -PI / 2.0, 4, 4, "brick", "Roof_RoundTiles_4x4", -1.0, true, false],
		[-5.2, 11.0, PI / 2.0, 4, 4, "plaster", "Roof_RoundTiles_4x4", 1.0, false, true],
	]
	for s in specs:
		houses.append(_add_kit_house(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9]))

	# dirt path from each house door to the nearest street
	for h in houses:
		var q := _nearest_on_path(h["door"])
		var dx: float = q["x"] - h["door"].x
		var dz: float = q["z"] - h["door"].z
		var length := sqrt(dx * dx + dz * dz)
		if length > 0.5:
			var strip := W.box(1.25, 0.02, length, 0xc4a77a, (h["door"].x + q["x"]) / 2.0, 0.013, (h["door"].z + q["z"]) / 2.0)
			strip.rotation.y = atan2(dx, dz)
			g.add_child(strip)

	_build_mayor()
	_build_booth()
	_build_gate()
	_build_stalls()
	_build_farms()
	_build_well()
	_build_blacksmith()
	_build_healer()
	_build_street_props()
	_build_trees()

func _build_mayor() -> void:
	# the mayor's big house, west of the gate road, built from the kit (8 x 8)
	var h := _add_kit_house(-13.5, -29.5, 0.0, 8, 8, "plaster", "Roof_RoundTiles_8x8", 1.0, true, true)
	houses.append(h)
	# a lantern post beside the mayor's door
	group.add_child(W.box(0.34, 1.5, 0.34, 0x9a9388, -11.0, 0.75, -24.2))
	group.add_child(W.box(0.36, 0.44, 0.36, 0xffd27a, -11.0, 1.7, -24.2))
	group.add_child(W.box(0.42, 0.1, 0.42, 0x3a3a3e, -11.0, 1.95, -24.2))
	circles.append([-11.0, -24.2, 0.24, 0.0, 2.0])

func _build_booth() -> void:
	# mayor station booth near the gate
	var g := group
	for px in [2.9, 5.1]:
		for pz in [-24.7, -25.9]:
			g.add_child(W.box(0.14, 2.5, 0.14, 0x7a4a3a, px, 1.25, pz))
	g.add_child(W.box(2.9, 0.14, 2.0, 0x8a3b2e, 4, 2.6, -25.3))
	g.add_child(W.box(2.7, 0.1, 1.8, 0x6b4423, 4, 2.5, -25.3))
	g.add_child(W.box(1.7, 0.9, 0.5, 0x8a5a2b, 4, 0.45, -25.2))
	g.add_child(W.box(1.9, 0.08, 0.7, 0x6b4423, 4, 0.94, -25.2))
	g.add_child(W.box(0.5, 0.3, 0.08, 0xe8dcc0, 4, 1.5, -24.92))
	# the counter top blocks (player can jump on it); the four posts block on their own
	boxes.append([Rect2(3.05, -25.55, 1.9, 0.7), 0.0, 0.98])
	for px in [2.9, 5.1]:
		for pz in [-24.7, -25.9]:
			circles.append([px, pz, 0.14, 0.0, 2.5])

func _build_gate() -> void:
	var g := group
	for gx in [-2.4, 2.4]:
		# stone pillar with a wooden cap and a banner
		g.add_child(W.box(1.0, 2.9, 1.0, 0x8f8f8f, gx, 1.45, -34))
		g.add_child(W.box(1.2, 0.3, 1.2, 0x7a7a7a, gx, 3.0, -34))
		g.add_child(W.box(0.9, 0.18, 0.9, 0x6b4423, gx, 3.24, -34))
		g.add_child(W.box(0.5, 1.3, 0.06, 0x8a3b2e, gx, 2.1, -33.44))
		g.add_child(W.box(0.3, 0.3, 0.08, 0xe8c15a, gx, 2.35, -33.4))
		circles.append([gx, -34, 0.75, 0.0, 3.15])
	# wooden beam over the road and a hanging sign
	g.add_child(W.box(5.6, 0.22, 0.24, 0x6b4423, 0, 3.55, -34))
	g.add_child(W.box(1.6, 0.5, 0.08, 0x8a5a2b, 0, 3.0, -34))
	g.add_child(W.box(1.2, 0.12, 0.1, 0xe8dcc0, 0, 3.0, -33.94))
	# low stone wall on both sides of the gate
	for sx in [-1.0, 1.0]:
		g.add_child(W.box(6.0, 0.8, 0.5, 0x9a9388, sx * 6.4, 0.4, -34))
		boxes.append([Rect2(sx * 6.4 - 3.0, -34.25, 6.0, 0.5), 0.0, 0.8])

func _build_stalls() -> void:
	var stall_colors := [0xc0392b, 0x2e6da4]
	for i in range(stalls.size()):
		var s: Vector3 = stalls[i]
		var st := Node3D.new()
		st.position = s
		group.add_child(st)
		# counter and legs
		st.add_child(W.box(3.0, 0.16, 1.5, 0x8a5a2b, 0, 0.92, 0))
		st.add_child(W.box(2.8, 0.5, 1.3, 0x7a4a22, 0, 0.62, 0))
		for lx in [-1.35, 1.35]:
			for lz in [-0.6, 0.6]:
				st.add_child(W.box(0.12, 0.9, 0.12, 0x6b4226, lx, 0.45, lz))
		for lx in [-1.5, 1.5]:
			for lz in [-0.8, 0.8]:
				st.add_child(W.box(0.12, 2.6, 0.12, 0x6b4226, lx, 1.3, lz))
		# striped canopy
		for k in range(6):
			var col: int = stall_colors[i] if k % 2 == 0 else 0xf2e8d0
			st.add_child(W.box(0.6, 0.12, 2.0, col, -1.5 + k * 0.6, 2.65, 0))
		st.add_child(W.box(3.6, 0.08, 0.12, 0x6b4226, 0, 2.56, 0.95))
		st.add_child(W.box(3.6, 0.08, 0.12, 0x6b4226, 0, 2.56, -0.95))
		# goods
		st.add_child(W.box(0.4, 0.25, 0.4, 0xd9534f, -0.9, 1.12, 0.3))
		st.add_child(W.box(0.4, 0.25, 0.4, 0xf0c040, -0.3, 1.12, 0.3))
		st.add_child(W.box(0.4, 0.25, 0.4, 0x4caf50, 0.3, 1.12, 0.3))
		st.add_child(W.box(0.4, 0.25, 0.4, 0x8d6e63, 0.9, 1.12, 0.3))
		st.add_child(W.cyl(0.16, 0.16, 0.3, 0x9a6a3a, -0.9, 1.4, -0.35, 10))
		st.add_child(W.cyl(0.16, 0.16, 0.3, 0x9a6a3a, -0.5, 1.4, -0.35, 10))
		st.add_child(W.sphere(0.14, 0xd9534f, 0.6, 1.2, -0.3, 8, 6))
		st.add_child(W.sphere(0.14, 0xf0c040, 0.95, 1.2, -0.3, 8, 6))
		# only the table blocks; the player can jump on it under the canopy
		boxes.append([Rect2(s.x - 1.5, s.z - 0.75, 3.0, 1.5), 0.0, 1.0])

func _build_farms() -> void:
	var g := group
	for f in farms:
		# tilled soil with rows of crops
		g.add_child(W.box(6.0, 0.05, 4.0, 0x7a5230, f.x, 0.03, f.z))
		for r in range(4):
			g.add_child(W.box(5.6, 0.03, 0.5, 0x6a4526, f.x, 0.06, f.z - 1.4 + r * 0.9))
			for c in range(7):
				var crop := W.sphere(0.17, 0x5aa03c if (r + c) % 3 != 0 else 0x7ac04c, f.x - 2.4 + c * 0.8, 0.2, f.z - 1.4 + r * 0.9, 7, 5)
				crop.scale = Vector3(1.0, 1.15, 1.0)
				g.add_child(crop)
		# fence posts and rails around the field
		for fp in [[-3.1, -2.1], [0.0, -2.1], [3.1, -2.1], [-3.1, 2.1], [0.0, 2.1], [3.1, 2.1]]:
			g.add_child(W.box(0.16, 0.9, 0.16, 0x8a6a44, f.x + fp[0], 0.45, f.z + fp[1]))
		for fp2 in [[-3.1, 0.0], [3.1, 0.0]]:
			g.add_child(W.box(0.16, 0.9, 0.16, 0x8a6a44, f.x + fp2[0], 0.45, f.z + fp2[1]))
		for rz in [-2.1, 2.1]:
			g.add_child(W.box(6.2, 0.1, 0.08, 0x9a7a50, f.x, 0.65, f.z + rz))
			g.add_child(W.box(6.2, 0.1, 0.08, 0x9a7a50, f.x, 0.35, f.z + rz))
		# the fence around the field is solid (north, south, west, east)
		boxes.append([Rect2(f.x - 3.15, f.z - 2.2, 6.3, 0.2), 0.0, 0.9])
		boxes.append([Rect2(f.x - 3.15, f.z + 2.0, 6.3, 0.2), 0.0, 0.9])
		boxes.append([Rect2(f.x - 3.2, f.z - 2.2, 0.2, 4.4), 0.0, 0.9])
		boxes.append([Rect2(f.x + 3.0, f.z - 2.2, 0.2, 4.4), 0.0, 0.9])
		# hay bales beside the field
		g.add_child(W.cyl(0.45, 0.45, 0.9, 0xd9b85a, f.x + 3.7, 0.45, f.z + 1.4, 10))
		g.add_child(W.cyl(0.45, 0.45, 0.9, 0xd9b85a, f.x + 3.7, 0.45, f.z + 0.3, 10))
		circles.append([f.x + 3.7, f.z + 1.4, 0.45, 0.0, 0.9])
		circles.append([f.x + 3.7, f.z + 0.3, 0.45, 0.0, 0.9])

func _build_well() -> void:
	var g := group
	var well := Node3D.new()
	well.position = Vector3(-3.8, 0, -3.4)
	g.add_child(well)
	# stone ring made of blocks
	for k in range(12):
		var a := TAU * float(k) / 12.0
		var blk := W.box(0.55, 0.85, 0.36, 0x9a9a9a if k % 2 == 0 else 0x8a8a8a, cos(a) * 0.95, 0.42, sin(a) * 0.95)
		blk.rotation.y = -a + PI / 2.0
		well.add_child(blk)
	well.add_child(W.cyl(0.78, 0.78, 0.06, 0x3d7ea6, 0, 0.72, 0, 14))
	# posts, roof and bucket
	for wx in [-1.0, 1.0]:
		well.add_child(W.box(0.14, 2.2, 0.14, 0x6b4226, wx, 1.1, 0))
	well.add_child(W.box(2.5, 0.12, 0.14, 0x6b4226, 0, 2.05, 0))
	var roof_l := W.box(1.5, 0.1, 1.7, 0x8a3b2e, -0.62, 2.42, 0)
	roof_l.rotation.z = 0.55
	well.add_child(roof_l)
	var roof_r := W.box(1.5, 0.1, 1.7, 0x8a3b2e, 0.62, 2.42, 0)
	roof_r.rotation.z = -0.55
	well.add_child(roof_r)
	well.add_child(W.cyl(0.03, 0.03, 0.7, 0x4a3a2a, 0, 1.65, 0, 6))
	well.add_child(W.cyl(0.16, 0.13, 0.26, 0x8a5a2b, 0, 1.25, 0, 10))
	circles.append([-3.8, -3.4, 1.15, 0.0, 0.92])

func _build_blacksmith() -> void:
	# open forge at the smith's work spot (-4.6, -6.6)
	var g := group
	var sx := -4.6
	var sz := -6.6
	# stone forge with glowing coals and a chimney
	g.add_child(W.box(1.6, 0.9, 1.2, 0x7a7a7a, sx - 0.9, 0.45, sz - 0.7))
	g.add_child(W.box(1.2, 0.16, 0.8, 0xff7a2a, sx - 0.9, 0.95, sz - 0.7))
	g.add_child(W.box(0.7, 2.6, 0.7, 0x8a8a8a, sx - 0.9, 2.2, sz - 0.9))
	# anvil on a stump
	g.add_child(W.cyl(0.32, 0.36, 0.55, 0x6b4a2a, sx + 0.5, 0.28, sz + 0.2, 10))
	g.add_child(W.box(0.75, 0.22, 0.3, 0x3a3a3e, sx + 0.5, 0.66, sz + 0.2))
	g.add_child(W.box(0.3, 0.18, 0.22, 0x3a3a3e, sx + 0.5, 0.84, sz + 0.2))
	# tool rack and a water barrel
	g.add_child(W.box(1.4, 0.1, 0.1, 0x6b4226, sx - 0.9, 1.9, sz + 0.4))
	g.add_child(W.box(0.08, 0.7, 0.08, 0x4a4a4e, sx - 1.3, 1.55, sz + 0.4))
	g.add_child(W.box(0.08, 0.7, 0.08, 0x4a4a4e, sx - 0.9, 1.55, sz + 0.4))
	g.add_child(W.box(0.08, 0.7, 0.08, 0x4a4a4e, sx - 0.5, 1.55, sz + 0.4))
	g.add_child(W.cyl(0.36, 0.32, 0.8, 0x7a5231, sx + 1.4, 0.4, sz - 0.6, 12))
	g.add_child(W.cyl(0.3, 0.3, 0.05, 0x3d7ea6, sx + 1.4, 0.78, sz - 0.6, 12))
	# small canopy roof on four posts
	for px in [-1.7, 1.7]:
		for pz in [-1.2, 1.2]:
			g.add_child(W.box(0.12, 2.5, 0.12, 0x6b4226, sx + px, 1.25, sz + pz))
	g.add_child(W.box(4.0, 0.14, 3.0, 0x7a4a3a, sx, 2.55, sz))
	boxes.append([Rect2(sx - 1.7, sz - 1.3, 1.6, 1.2), 0.0, 0.9])
	circles.append([sx + 0.5, sz + 0.2, 0.42, 0.0, 0.9])
	circles.append([sx + 1.4, sz - 0.6, 0.4, 0.0, 0.85])

func _build_healer() -> void:
	# healer's herb garden with the green aura
	var g := group
	var hx := healer_spot.x
	var hz := healer_spot.z
	g.add_child(W.cyl(1.6, 1.7, 0.08, 0x7a6a4e, hx, 0.04, hz, 18))
	g.add_child(W.cyl(1.4, 1.4, 0.05, 0x5a8a3c, hx, 0.09, hz, 18))
	for k in range(10):
		var a := TAU * float(k) / 10.0
		var px := hx + cos(a) * 1.12
		var pz := hz + sin(a) * 1.12
		g.add_child(W.cyl(0.02, 0.02, 0.3, 0x4d8a3a, px, 0.25, pz, 5))
		g.add_child(W.sphere(0.1, [0x8fd96a, 0xf2c94c, 0xc58be8, 0xffffff][k % 4], px, 0.42, pz, 6, 5))
	# little herb table and a lantern
	g.add_child(W.box(0.9, 0.08, 0.5, 0x8a5a32, hx + 1.9, 0.72, hz - 0.6))
	for lx in [-0.36, 0.36]:
		for lz in [-0.18, 0.18]:
			g.add_child(W.box(0.07, 0.7, 0.07, 0x6e4a2c, hx + 1.9 + lx, 0.35, hz - 0.6 + lz))
	g.add_child(W.cyl(0.1, 0.08, 0.16, 0xd9d2c4, hx + 1.7, 0.84, hz - 0.6, 10))
	g.add_child(W.cyl(0.1, 0.08, 0.16, 0xb5653a, hx + 2.05, 0.84, hz - 0.55, 10))
	g.add_child(W.box(0.12, 2.0, 0.12, 0x6b4226, hx - 1.9, 1.0, hz + 0.9))
	g.add_child(W.box(0.3, 0.36, 0.3, 0xffd27a, hx - 1.9, 2.15, hz + 0.9))
	boxes.append([Rect2(hx + 1.45, hz - 0.85, 0.9, 0.5), 0.0, 0.8])
	circles.append([hx - 1.9, hz + 0.9, 0.25, 0.0, 2.3])

	_aura = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.1
	tm.outer_radius = 1.7
	tm.rings = 32
	tm.ring_segments = 6
	_aura.mesh = tm
	_aura.material_override = W.sm(0x4dff88, 0.9, 0.0, 0x4dff88, 1.2)
	_aura.position = Vector3(hx, 0.16, hz)
	_aura.scale = Vector3(1, 0.15, 1)
	g.add_child(_aura)

func _build_street_props() -> void:
	var g := group
	# lamp posts along the streets
	var lamps := [Vector3(-8.6, 0, -2.1), Vector3(8.6, 0, -2.1), Vector3(-8.6, 0, 2.1), Vector3(8.6, 0, 2.1),
		Vector3(-2.1, 0, -9.0), Vector3(2.1, 0, -9.0), Vector3(-2.1, 0, -15.2), Vector3(2.1, 0, -15.2),
		Vector3(-2.1, 0, -23.0), Vector3(2.1, 0, -23.0), Vector3(-2.1, 0, 7.2), Vector3(2.1, 0, 7.2)]
	for lp in lamps:
		g.add_child(W.cyl(0.2, 0.26, 0.3, 0x8f887d, lp.x, 0.15, lp.z, 8))
		g.add_child(W.box(0.12, 2.5, 0.12, 0x5a3f26, lp.x, 1.55, lp.z))
		g.add_child(W.box(0.34, 0.08, 0.34, 0x3a3a3e, lp.x, 2.84, lp.z))
		g.add_child(W.box(0.28, 0.36, 0.28, 0xffd27a, lp.x, 2.62, lp.z))
		g.add_child(W.box(0.36, 0.08, 0.36, 0x3a3a3e, lp.x, 2.42, lp.z))
		circles.append([lp.x, lp.z, 0.26, 0.0, 2.9])
	# two warm lights on the plaza so the lanterns glow at night
	for lpos in [Vector3(-5.0, 2.7, -2.0), Vector3(5.0, 2.7, -2.0)]:
		var ol := OmniLight3D.new()
		ol.light_color = W.col(0xffc98a)
		ol.light_energy = 1.1
		ol.omni_range = 11.0
		ol.position = lpos
		g.add_child(ol)
	# benches facing the plaza
	for bx in [-2.4, 2.4]:
		var b := Node3D.new()
		b.position = Vector3(bx, 0, 6.4)
		b.rotation.y = PI if bx > 0 else PI
		g.add_child(b)
		b.add_child(W.box(1.5, 0.1, 0.5, 0x8a5a32, 0, 0.46, 0))
		b.add_child(W.box(1.5, 0.5, 0.1, 0x8a5a32, 0, 0.78, -0.22))
		for lx in [-0.62, 0.62]:
			b.add_child(W.box(0.1, 0.46, 0.46, 0x6e4a2c, lx, 0.23, 0))
		boxes.append([Rect2(bx - 0.8, 6.15, 1.6, 0.5), 0.0, 0.5])
	# signpost at the gate road
	g.add_child(W.box(0.14, 2.2, 0.14, 0x6b4226, 2.1, 1.1, -27.0))
	g.add_child(W.box(1.1, 0.34, 0.08, 0x9a7a50, 2.1, 1.95, -27.0))
	g.add_child(W.box(0.9, 0.3, 0.08, 0x9a7a50, 2.1, 1.55, -27.0))
	circles.append([2.1, -27.0, 0.2, 0.0, 2.2])
	# crates and barrels near the market
	for cr in [[-7.6, 0.4, 0.0], [-7.9, 0.4, 1.0], [7.7, 0.4, 0.2], [7.4, 0.4, 1.2]]:
		g.add_child(W.box(0.7, 0.7, 0.7, 0x8a6a44, cr[0], cr[1], cr[2]))
		boxes.append([Rect2(cr[0] - 0.35, cr[2] - 0.35, 0.7, 0.7), 0.0, 0.75])
	g.add_child(W.cyl(0.38, 0.34, 0.85, 0x7a5231, 7.8, 0.42, -1.0, 12))
	g.add_child(W.cyl(0.38, 0.34, 0.85, 0x7a5231, -7.9, 0.42, -1.2, 12))
	circles.append([7.8, -1.0, 0.42, 0.0, 0.85])
	circles.append([-7.9, -1.2, 0.42, 0.0, 0.85])
	# bushes along the streets
	var r := W.rng(555)
	for i in range(34):
		var side := -1.0 if i % 2 == 0 else 1.0
		var along := -30.0 + r.randf() * 58.0
		var bx2 := 0.0
		var bz2 := 0.0
		if i % 3 == 0:
			bx2 = along
			bz2 = side * (2.4 + r.randf() * 0.5)
		else:
			bx2 = side * (2.4 + r.randf() * 0.5)
			bz2 = along
		if absf(bx2) < 9.5 and absf(bz2) < 9.5:
			continue
		var bush := W.sphere(0.45 + r.randf() * 0.25, 0x4a8a3c if i % 2 == 0 else 0x3f7a3a, bx2, 0.35, bz2, 7, 5)
		bush.scale = Vector3(1.2, 0.85, 1.2)
		g.add_child(bush)

func _build_trees() -> void:
	var g := group
	var r := W.rng(991)
	var leaf_colors := [0x3f7a3a, 0x4e8a3f, 0x2f6a34, 0x5a8f3a]
	var placed := 0
	var guard := 0
	while guard < 600 and placed < 150:
		guard += 1
		var a := r.randf() * PI * 2.0
		var rad3 := 31.0 + r.randf() * 26.0
		var tx := cos(a) * rad3
		var tz := sin(a) * rad3
		if absf(tx) < 4.5 and tz < -18.0:
			continue  # keep the gate road clear
		if tx > -20.0 and tx < -8.0 and tz > -36.0 and tz < -23.0:
			continue  # mayor's house
		var pine := r.randf() < 0.45
		g.add_child(W.cyl(0.22, 0.34, 2.4, 0x6b4a2a, tx, 1.2, tz, 6))
		circles.append([tx, tz, 0.3, 0.0, 2.4])
		var leaf_col: int = leaf_colors[r.randi() % leaf_colors.size()]
		if pine:
			var leaf := W.cone(1.5, 3.2, leaf_col, tx, 4.0, tz, 7)
			leaf.rotation.y = r.randf() * 3.0
			leaf.scale = Vector3(0.9, 1.2, 0.9)
			g.add_child(leaf)
			var leaf_top := W.cone(1.0, 2.2, leaf_col, tx, 5.4, tz, 7)
			leaf_top.rotation.y = r.randf() * 3.0
			g.add_child(leaf_top)
		else:
			var leaf2 := W.sphere(1.7, leaf_col, tx, 3.4, tz, 6, 4)
			leaf2.rotation.y = r.randf() * 3.0
			g.add_child(leaf2)
			var leaf3 := W.sphere(1.1, leaf_col, tx + 0.7, 4.1, tz - 0.4, 6, 4)
			g.add_child(leaf3)
		placed += 1

func update(_dt: float, time: float) -> void:
	var s := 1.0 + sin(time * 3.0) * 0.08
	_aura.scale = Vector3(s, 0.15 * s, s)
