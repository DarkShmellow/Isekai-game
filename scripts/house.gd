class_name House
extends RefCounted
# The player's house, built with the Quaternius Medieval Village MegaKit (pack 34).
# Walls, floor, windows, door, roof and outside props are kit models. Furniture is simple boxes.
# The house faces north (toward the village); the door is on the front wall at z = 19.
# The house and its interior are in one scene; the roof is hidden when the player is inside.

const KIT := "res://Assets/Quaternius/MedievalVillageMegaKit/glTF/"

const HZ := 22.0
const HW := 3.0
const HD := 3.0
const WALL_H := 3.12
const GRASS := 6.5
const FLOOR_Y := 0.05

# inside faces of the walls
const IN_X0 := -2.63
const IN_X1 := 2.63
const IN_Z0 := 19.40
const IN_Z1 := 24.60
const DOOR_HW := 0.62

var group := Node3D.new()
var roof := Node3D.new()

var door_open := false
var door_pos := Vector3(0, 0, 18.9)       # where the player presses E
var npc_door := Vector3(0, 0, 18.85)       # route target for villagers
var home_spot := Vector3(0, 0, 18.0)
var inside_door := Vector3(0, 0, 20.3)    # waypoints for walking through the door
var outside_door := Vector3(0, 0, 18.2)
var mom_start := Vector3(0.2, 0, 21.4)
var mom_home := Vector3(1.55, 0, 21.35)
var bed_side := Vector3(-0.6, 0, 23.4)
var bed_approach := Vector3(-0.5, 0, 23.4)
var cam_bounds := {"min_x": -2.5, "max_x": 2.5, "min_z": 19.6, "max_z": 24.4, "max_y": 8.0}

# the showcase man walks on this ellipse around the house
var walk_a := 4.3
var walk_b := 4.2

var _door_pivot := Node3D.new()
var _door_angle := 0.0
var _static_cols: Array = []
var _closed_cols: Array = []

func _init() -> void:
	_build_grass()
	_build_shell()
	_build_kit_door()
	_build_kit_roof()
	_build_props()
	_build_furniture()

	# Every collider has a real top height, so the player can jump or fly onto it.
	# Format: [Rect2(x, z, w, d), bottom, top]
	var wall_boxes := [
		[Rect2(-3.03, 19.0, 2.41, 0.42), 0.0, 3.12],      # front left, left of the door
		[Rect2(0.62, 19.0, 2.41, 0.42), 0.0, 3.12],       # front right, right of the door
		[Rect2(-3.03, 24.60, 6.06, 0.42), 0.0, 3.12],     # back
		[Rect2(-3.03, 19.0, 0.42, 6.0), 0.0, 3.12],       # west
		[Rect2(2.61, 19.0, 0.42, 6.0), 0.0, 3.12],        # east
	]
	var fence_boxes := [
		[Rect2(-6.5, 15.5, 5.35, 0.24), 0.0, 1.0],       # front left of the path gap
		[Rect2(1.15, 15.5, 5.35, 0.24), 0.0, 1.0],       # front right of the path gap
		[Rect2(-6.5, 28.26, 13.0, 0.24), 0.0, 1.0],      # back
		[Rect2(-6.5, 15.5, 0.24, 13.0), 0.0, 1.0],       # west
		[Rect2(6.26, 15.5, 0.24, 13.0), 0.0, 1.0],       # east
	]
	var furn_boxes := [
		[Rect2(-2.5, 22.25, 1.48, 2.2), 0.0, 0.55],       # bed
		[Rect2(0.89, 22.88, 1.7, 1.0), 0.0, 0.82],        # table
		[Rect2(1.5, 22.18, 0.52, 0.52), 0.0, 0.9],        # chair north
		[Rect2(0.3, 23.14, 0.5, 0.52), 0.0, 0.9],         # chair west
		[Rect2(1.98, 19.7, 0.62, 1.36), 0.0, 0.95],       # dresser
		[Rect2(-2.63, 19.98, 0.33, 1.15), 0.0, 1.75],     # bookcase
		[Rect2(2.1, 24.05, 0.44, 0.44), 0.0, 0.9],        # plant
		[Rect2(-6.3, 19.35, 2.0, 5.55), 0.0, 1.1],        # wagon
		[Rect2(3.65, 24.05, 1.1, 1.1), 0.0, 0.9],         # crates
	]
	var door_col := [Rect2(-0.66, 19.1, 1.32, 0.16), 0.0, 2.1]
	_static_cols = wall_boxes + fence_boxes + furn_boxes
	_closed_cols = _static_cols + [door_col]

# ---------------- public API ----------------

func is_inside(p: Vector3) -> bool:
	return p.x > IN_X0 and p.x < IN_X1 and p.z > IN_Z0 and p.z < IN_Z1

func colliders() -> Array:
	return _static_cols if door_open else _closed_cols

func toggle_door() -> void:
	door_open = not door_open

func set_door(open: bool) -> void:
	door_open = open

func update(dt: float, player_inside: bool) -> void:
	var target := 1.85 if door_open else 0.0
	_door_angle += (target - _door_angle) * minf(1.0, dt * 9.0)
	_door_pivot.rotation.y = _door_angle
	roof.visible = not player_inside  # open roof so you can see the rooms from inside

# ---------------- kit helpers ----------------

func _kit(piece: String) -> Node3D:
	var ps: PackedScene = load(KIT + piece + ".gltf")
	return ps.instantiate() as Node3D

func _put(parent: Node3D, piece: String, pos: Vector3, rot_y := 0.0) -> Node3D:
	var n := _kit(piece)
	n.position = pos
	n.rotation.y = rot_y
	parent.add_child(n)
	return n

# ---------------- builders ----------------

func _build_grass() -> void:
	var g := group
	var r := W.rng(4242)

	# lawn square
	g.add_child(W.box(GRASS * 2.0, 0.04, GRASS * 2.0, 0x5a9644, 0, 0.02, HZ))
	g.add_child(W.box(GRASS * 2.0, 0.02, 0.16, 0x4a8238, 0, 0.045, HZ - GRASS))
	g.add_child(W.box(GRASS * 2.0, 0.02, 0.16, 0x4a8238, 0, 0.045, HZ + GRASS))
	g.add_child(W.box(0.16, 0.02, GRASS * 2.0, 0x4a8238, -GRASS, 0.045, HZ))
	g.add_child(W.box(0.16, 0.02, GRASS * 2.0, 0x4a8238, GRASS, 0.045, HZ))

	# stone walk from the village path to the door
	g.add_child(W.box(1.8, 0.03, 3.6, 0xb9ac8c, 0, 0.05, 17.3))
	for i in range(5):
		g.add_child(W.box(1.5, 0.05, 0.6, 0xc7bfae if i % 2 == 1 else 0xc0b7a3, 0, 0.07, 15.85 + i * 0.72))
	g.add_child(W.box(2.0, 0.08, 0.5, 0xa39c8f, 0, 0.06, 18.8))   # door step
	g.add_child(W.box(1.4, 0.03, 0.58, 0x8a6a4a, 0, 0.1, 18.45))  # doormat

	# grass blades: one multi-mesh instance for 1500 small tufts
	var blade_mesh := ArrayMesh.new()
	var verts := PackedVector3Array([
		Vector3(-0.05, 0, 0), Vector3(0.05, 0, 0), Vector3(0, 0.26, 0),
		Vector3(0, 0, -0.05), Vector3(0, 0, 0.05), Vector3(0, 0.26, 0),
		Vector3(-0.035, 0, -0.035), Vector3(0.035, 0, 0.035), Vector3(0, 0.22, 0),
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
		Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 1, 0),
		Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 1, 0),
		Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 1, 0),
	])
	blade_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var blade_mat := StandardMaterial3D.new()
	blade_mat.vertex_color_use_as_albedo = true
	blade_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	blade_mat.roughness = 0.95
	blade_mesh.surface_set_material(0, blade_mat)

	var count := 1500
	var tufts := MultiMesh.new()
	tufts.transform_format = MultiMesh.TRANSFORM_3D
	tufts.use_colors = true
	tufts.mesh = blade_mesh
	tufts.instance_count = count
	var placed := 0
	var guard := 0
	while placed < count and guard < 30000:
		guard += 1
		var x := (r.randf() * 2.0 - 1.0) * (GRASS - 0.3)
		var z := HZ + (r.randf() * 2.0 - 1.0) * (GRASS - 0.3)
		if absf(x) < HW + 0.25 and z > 18.7 and z < 25.3:
			continue  # under the house
		if absf(x) < 1.2 and z < 19.35:
			continue  # on the walkway
		var basis := Basis(Vector3.UP, r.randf() * PI).scaled(Vector3(0.8 + r.randf() * 0.5, 0.65 + r.randf() * 0.8, 0.8 + r.randf() * 0.5))
		tufts.set_instance_transform(placed, Transform3D(basis, Vector3(x, 0.045, z)))
		var t := r.randf()
		tufts.set_instance_color(placed, Color(0.17 + t * 0.12, 0.38 + t * 0.18, 0.13 + t * 0.06))
		placed += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = tufts
	g.add_child(mmi)

	# small flowers
	var flower_cols := [0xffffff, 0xffe066, 0xff9fc0, 0xc9a8ff, 0xfff2b0]
	for i in range(36):
		var x2 := 0.0
		var z2 := 0.0
		var tries := 0
		while true:
			x2 = (r.randf() * 2.0 - 1.0) * (GRASS - 0.5)
			z2 = HZ + (r.randf() * 2.0 - 1.0) * (GRASS - 0.5)
			tries += 1
			if tries >= 60:
				break
			if not ((absf(x2) < HW + 0.4 and z2 > 18.6 and z2 < 25.4) or (absf(x2) < 1.3 and z2 < 19.5)):
				break
		g.add_child(W.cyl(0.012, 0.012, 0.16, 0x4d8a3a, x2, 0.13, z2, 5))
		var petal := W.sphere(0.042, flower_cols[i % flower_cols.size()], x2, 0.22, z2, 7, 5)
		petal.scale = Vector3(1, 0.55, 1)
		g.add_child(petal)
		var eye := W.sphere(0.042, 0xf2b632, x2, 0.236, z2, 7, 5)
		eye.scale = Vector3(0.42, 0.35, 0.42)
		g.add_child(eye)

# Walls, windows and floor from the kit.
# Kit walls are 2 m wide and 3.12 m high. The outside face is at local z = +0.09,
# the inside face is at local z = -0.31. The house is 3 x 3 modules (6 m x 6 m).
func _build_shell() -> void:
	var g := group

	# floor: 3 x 3 wooden tiles, top of the floor at FLOOR_Y + 0.01
	for ix in [-2.0, 0.0, 2.0]:
		for iz in [20.0, 22.0, 24.0]:
			_put(g, "Floor_WoodLight", Vector3(ix, FLOOR_Y, iz))

	# front wall (faces the village, -z): window, door, window
	var fz := 19.09
	_put(g, "Wall_Plaster_Window_Wide_Flat", Vector3(-2.0, 0, fz), PI)
	_put(g, "Window_Wide_Flat1", Vector3(-2.0, 0, fz), PI)
	_put(g, "Wall_Plaster_Door_Flat", Vector3(0.0, 0, fz), PI)
	_put(g, "Wall_Plaster_Window_Wide_Flat", Vector3(2.0, 0, fz), PI)
	_put(g, "Window_Wide_Flat1", Vector3(2.0, 0, fz), PI)

	# back wall (+z): plain, window, plain
	var bz := 24.91
	_put(g, "Wall_Plaster_Straight", Vector3(-2.0, 0, bz))
	_put(g, "Wall_Plaster_Window_Wide_Flat", Vector3(0.0, 0, bz))
	_put(g, "Window_Wide_Flat1", Vector3(0.0, 0, bz))
	_put(g, "Wall_Plaster_Straight", Vector3(2.0, 0, bz))

	# west wall (-x): plain, window, plain
	for z in [20.0, 22.0, 24.0]:
		_put(g, "Wall_Plaster_Window_Wide_Flat" if z == 22.0 else "Wall_Plaster_Straight", Vector3(-2.94, 0, z), -PI / 2.0)
	_put(g, "Window_Wide_Flat1", Vector3(-2.94, 0, 22.0), -PI / 2.0)
	# east wall (+x)
	for z in [20.0, 22.0, 24.0]:
		_put(g, "Wall_Plaster_Window_Wide_Flat" if z == 22.0 else "Wall_Plaster_Straight", Vector3(2.94, 0, z), PI / 2.0)
	_put(g, "Window_Wide_Flat1", Vector3(2.94, 0, 22.0), PI / 2.0)

# Door frame and door leaf from the kit. The door leaf hangs on a pivot at its left edge
# and swings into the house when it opens.
func _build_kit_door() -> void:
	var g := group
	# the frame sits on the door wall (same place and turn as Wall_Plaster_Door_Flat)
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0, 19.09)
	holder.rotation.y = PI
	g.add_child(holder)
	_put(holder, "DoorFrame_Flat_WoodDark", Vector3.ZERO)
	_door_pivot.position = Vector3(-0.56, 0.0, 0.02)
	holder.add_child(_door_pivot)
	_put(_door_pivot, "Door_1_Flat", Vector3.ZERO)

func _build_kit_roof() -> void:
	var g := group
	var rf := roof
	g.add_child(rf)
	# wooden ceiling, hidden together with the roof when the player is inside
	for ix in [-2.0, 0.0, 2.0]:
		for iz in [20.0, 22.0, 24.0]:
			_put(rf, "Floor_WoodDark", Vector3(ix, WALL_H - 0.03, iz))
	_put(rf, "Roof_RoundTiles_6x6", Vector3(0.0, WALL_H, HZ))
	_put(rf, "Prop_Chimney", Vector3(1.55, 5.2, 23.2))

# Fences around the grass square and props from the kit.
func _build_props() -> void:
	var g := group
	var gr := 0.04  # top of the grass

	# wooden fence around the grass square, with a gap in front for the path
	var fy := 15.62
	for sx in [-1.0, 1.0]:
		for cx in [2.06, 3.96, 5.86]:
			_put(g, "Prop_WoodenFence_Single", Vector3(sx * cx, gr, fy))
	for cx in [-5.8, -3.8, -1.8, 0.0, 1.8, 3.8, 5.8]:
		_put(g, "Prop_WoodenFence_Single", Vector3(cx, gr, 28.38))
	for cz in [16.6, 18.6, 20.6, 22.6, 24.6, 26.6, 27.6]:
		_put(g, "Prop_WoodenFence_Single", Vector3(-6.38, gr, cz), PI / 2.0)
		_put(g, "Prop_WoodenFence_Single", Vector3(6.38, gr, cz), PI / 2.0)

	# props on the grass
	_put(g, "Prop_Wagon", Vector3(-5.3, gr, 22.5))
	_put(g, "Prop_Crate", Vector3(4.2, gr, 24.6), 0.35)
	_put(g, "Prop_Crate", Vector3(3.75, gr, 25.7), -0.2)
	_put(g, "Prop_Brick1", Vector3(-3.5, gr + 0.11, 18.6), 0.4)
	_put(g, "Prop_Brick2", Vector3(-3.2, gr + 0.11, 18.35), 1.1)
	_put(g, "Prop_Brick3", Vector3(3.45, gr + 0.11, 18.5), 0.2)
	_put(g, "Prop_Brick4", Vector3(3.75, gr + 0.11, 18.75), 2.0)
	# vines on the walls
	_put(g, "Prop_Vine2", Vector3(-2.9, 2.7, 19.0), PI)
	_put(g, "Prop_Vine1", Vector3(2.7, 2.7, 25.0))
	_put(g, "Prop_Vine2", Vector3(-3.03, 2.7, 24.5), -PI / 2.0)

func _build_furniture() -> void:
	var g := group
	var wood_l := W.mat(0x8a5a32)
	var wood_m := W.mat(0x6e4a2c)
	var brass := W.mat(0xd9a441)

	# floor mat + round rug
	g.add_child(W.box(1.2, 0.025, 0.6, 0x8a6a4a, 0, 0.075, 19.85))
	for rr in [[1.05, 0x9c4a3a, 0.068], [0.74, 0xc9784f, 0.072], [0.37, 0x9c4a3a, 0.076]]:
		var ring := W.cyl(rr[0], rr[0], 0.012, rr[1], 0.2, rr[2], 21.7, 24)
		g.add_child(ring)

	# ----- bed (west wall, head toward the back) -----
	var bx := -1.76
	g.add_child(W.box(1.45, 0.3, 2.15, wood_l, bx, 0.17, 23.33))
	g.add_child(W.box(1.48, 0.95, 0.1, wood_m, bx, 0.48, 24.38))
	g.add_child(W.box(1.3, 0.2, 1.95, 0xf2eee2, bx, 0.42, 23.28))
	g.add_child(W.box(0.92, 0.15, 0.44, 0xffffff, bx, 0.59, 23.96))
	g.add_child(W.box(1.34, 0.09, 1.25, 0xb0543f, bx, 0.56, 22.82))
	g.add_child(W.box(1.34, 0.04, 0.16, 0xf2eee2, bx, 0.6, 23.5))

	# ----- table and chairs (east side) -----
	var tx := 1.74
	var tz := 23.38
	g.add_child(W.box(1.7, 0.08, 1.0, wood_l, tx, 0.78, tz))
	g.add_child(W.box(1.5, 0.1, 0.8, wood_m, tx, 0.69, tz))
	for lx in [-0.74, 0.74]:
		for lz in [-0.4, 0.4]:
			g.add_child(W.box(0.09, 0.72, 0.09, wood_m, tx + lx, 0.36, tz + lz))
	_add_chair(tx, tz - 0.98, 0.0)
	_add_chair(tx - 1.23, tz, PI / 2.0)

	# things on the table
	g.add_child(W.cyl(0.17, 0.15, 0.025, 0xe6e0d4, tx - 0.36, 0.835, tz - 0.18, 16))
	var bread := W.sphere(0.09, 0xc98a4b, tx - 0.36, 0.895, tz - 0.18, 10, 8)
	bread.scale = Vector3(1.5, 0.75, 1.0)
	g.add_child(bread)
	g.add_child(W.cyl(0.11, 0.075, 0.08, 0xd9d2c4, tx + 0.36, 0.86, tz + 0.2, 12))
	g.add_child(W.cyl(0.05, 0.045, 0.11, 0x4f7a8a, tx + 0.52, 0.875, tz - 0.24, 10))
	g.add_child(W.cyl(0.045, 0.07, 0.22, 0x6a8aa8, tx + 0.12, 0.93, tz + 0.32, 10))
	g.add_child(W.cyl(0.01, 0.01, 0.22, 0x4d8a3a, tx + 0.12, 1.13, tz + 0.32, 5))
	g.add_child(W.sphere(0.06, 0xf78fb3, tx + 0.12, 1.26, tz + 0.32, 8, 6))

	# ----- dresser with lamp (east wall, front) -----
	var dx := 2.29
	var dz := 20.35
	g.add_child(W.box(0.62, 0.9, 1.3, wood_l, dx, 0.45, dz))
	g.add_child(W.box(0.68, 0.06, 1.36, wood_m, dx, 0.93, dz))
	for lz2 in [-0.33, 0.33]:
		for ly in [0.22, 0.47, 0.72]:
			g.add_child(W.box(0.03, 0.22, 0.56, 0x7a5231, dx - 0.325, ly, dz + lz2))
			g.add_child(W.sphere(0.028, brass, dx - 0.35, ly, dz + lz2, 8, 6))
	g.add_child(W.box(0.2, 0.04, 0.2, 0x3a3a3a, dx - 0.01, 0.98, dz - 0.29))
	g.add_child(W.cyl(0.022, 0.028, 0.3, 0x6a5a2a, dx - 0.01, 1.15, dz - 0.29, 8))
	var shade_mat := W.sm(0xffe7b8, 0.9, 0.0, 0xffc878, 0.7, true)
	g.add_child(W.cyl(0.09, 0.19, 0.22, shade_mat, dx - 0.01, 1.36, dz - 0.29, 14))
	for i in range(3):
		g.add_child(W.box(0.1, 0.3 - i * 0.03, 0.24, [0x9a3b2e, 0x2e5a8a, 0x3f7a4a][i], dx - 0.17, 1.11 + i * 0.02, dz + 0.42))

	# ----- bookcase (west wall, front) -----
	var kbx := -2.605
	g.add_child(W.box(0.05, 1.75, 1.15, wood_m, kbx, 0.875, 20.55))
	for lz3 in [-0.55, 0.55]:
		g.add_child(W.box(0.3, 1.75, 0.05, wood_l, kbx + 0.155, 0.875, 20.55 + lz3))
	for sy in [0.08, 0.5, 0.92, 1.34, 1.72]:
		g.add_child(W.box(0.3, 0.05, 1.1, wood_l, kbx + 0.155, sy, 20.55))
	var b_cols := [0x9a3b2e, 0x2e5a8a, 0x3f7a4a, 0xc9a05a, 0x6a4a8a, 0xb5653a, 0xd9d2c4]
	var rb := W.rng(77)
	for sy in [0.105, 0.525, 0.945, 1.365]:
		var z := 20.05
		while z < 20.95:
			var bw := 0.055 + rb.randf() * 0.05
			var bh := 0.26 + rb.randf() * 0.08
			if rb.randf() < 0.88:
				g.add_child(W.box(0.2, bh, bw, b_cols[rb.randi() % b_cols.size()], kbx + 0.215, sy + bh / 2.0, z + bw / 2.0))
			z += bw + 0.012

	# ----- potted plant (back corner) -----
	g.add_child(W.cyl(0.17, 0.13, 0.34, 0xb0603a, 2.3, 0.17, 24.25, 12))
	g.add_child(W.cyl(0.15, 0.15, 0.03, 0x4a3626, 2.3, 0.34, 24.25, 12))
	for lf in [[2.3, 0.62, 24.25, 1.05, 0x4f8a3d], [2.13, 0.5, 24.15, 0.72, 0x5a9a45], [2.46, 0.52, 24.33, 0.68, 0x3f7a3a], [2.31, 0.8, 24.25, 0.64, 0x62a84c]]:
		var leaf := W.sphere(0.16, lf[4], lf[0], lf[1], lf[2], 6, 4)
		leaf.scale = Vector3(lf[3], lf[3] * 1.15, lf[3])
		leaf.rotation = Vector3(lf[0] * 3.0, lf[1] * 5.0, lf[2] * 2.0)
		g.add_child(leaf)

	# ----- picture on the back wall -----
	g.add_child(W.box(0.95, 0.72, 0.05, wood_m, -0.5, 1.95, IN_Z1 - 0.055))
	g.add_child(W.box(0.8, 0.57, 0.02, 0x9fc6d8, -0.5, 1.95, IN_Z1 - 0.085))
	g.add_child(W.box(0.78, 0.22, 0.012, 0x6f9a52, -0.5, 1.8, IN_Z1 - 0.095))
	g.add_child(W.box(0.2, 0.2, 0.012, 0xffe28a, -0.25, 2.1, IN_Z1 - 0.095))
	# coat pegs near the door (west of it)
	g.add_child(W.box(0.6, 0.1, 0.04, wood_m, -1.9, 1.7, IN_Z0 + 0.06))
	for px in [-2.1, -1.9, -1.7]:
		var peg := W.cyl(0.022, 0.022, 0.12, wood_l, px, 1.7, IN_Z0 + 0.11, 6)
		peg.rotation.x = PI / 2.0
		g.add_child(peg)

	# room lights
	var room := OmniLight3D.new()
	room.light_color = W.col(0xffd9a8)
	room.light_energy = 2.2
	room.omni_range = 8.0
	room.position = Vector3(0, 2.55, 22.2)
	g.add_child(room)
	var desk_lamp := OmniLight3D.new()
	desk_lamp.light_color = W.col(0xffc98a)
	desk_lamp.light_energy = 0.8
	desk_lamp.omni_range = 4.0
	desk_lamp.position = Vector3(2.28, 1.4, 20.06)
	g.add_child(desk_lamp)

func _add_chair(x: float, z: float, rot_y: float) -> void:
	var c := Node3D.new()
	var wood_l := W.mat(0x8a5a32)
	var wood_m := W.mat(0x6e4a2c)
	c.add_child(W.box(0.48, 0.06, 0.48, wood_l, 0, 0.46, 0))
	for lx in [-0.19, 0.19]:
		for lz in [-0.19, 0.19]:
			c.add_child(W.box(0.06, 0.46, 0.06, wood_m, lx, 0.23, lz))
	for lx in [-0.19, 0.19]:
		c.add_child(W.box(0.06, 0.58, 0.06, wood_m, lx, 0.75, -0.21))
	c.add_child(W.box(0.42, 0.12, 0.045, wood_l, 0, 0.9, -0.21))
	c.add_child(W.box(0.42, 0.08, 0.045, wood_l, 0, 0.72, -0.21))
	c.position = Vector3(x, 0, z)
	c.rotation.y = rot_y
	group.add_child(c)
