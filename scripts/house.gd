class_name House
extends RefCounted
# The player's house with a real interior, in the same world as the village.
# The house faces north (toward the village); the door is on the front wall.

const HZ := 22.0
const HW := 3.6
const HD := 2.8
const WT := 0.32
const WALL_H := 2.9
const RIDGE_H := 2.35
const DOOR_HW := 0.85
const DOOR_H := 2.25
const DOOR_Z := HZ - HD + WT / 2.0
const IN_X0 := -HW + WT
const IN_X1 := HW - WT
const IN_Z0 := HZ - HD + WT
const IN_Z1 := HZ + HD - WT
const GRASS := 6.5

var group := Node3D.new()
var roof := Node3D.new()

var door_open := false
var door_pos := Vector3(0, 0, 19.1)       # where the player presses E
var npc_door := Vector3(0, 0, 18.9)       # route target for villagers
var home_spot := Vector3(0, 0, 18.0)
var inside_door := Vector3(0, 0, 20.3)    # waypoints for walking through the door
var outside_door := Vector3(0, 0, 18.2)
var mom_start := Vector3(0.2, 0, 21.4)
var mom_home := Vector3(1.75, 0, 21.25)
var bed_side := Vector3(-1.25, 0, 23.1)
var bed_approach := Vector3(-0.75, 0, 23.1)
var cam_bounds := {"min_x": -3.05, "max_x": 3.05, "min_z": 19.85, "max_z": 24.2, "max_y": 8.0}

# the showcase man walks on this ellipse around the house
var walk_a := 5.2
var walk_b := 4.3

var _door_pivot := Node3D.new()
var _door_angle := 0.0
var _static_cols: Array = []
var _closed_cols: Array = []

func _init() -> void:
	_build_grass()
	_build_walls()
	_build_door()
	_build_roof()
	_build_windows()
	_build_furniture()

	var wall_boxes := [
		Rect2(-HW, DOOR_Z - WT / 2.0, HW - DOOR_HW, WT),              # front left
		Rect2(DOOR_HW, DOOR_Z - WT / 2.0, HW - DOOR_HW, WT),          # front right
		Rect2(-HW, HZ + HD - WT, HW * 2.0, WT),                       # back
		Rect2(-HW, HZ - HD, WT, HD * 2.0),                            # west
		Rect2(IN_X1, HZ - HD, WT, HD * 2.0),                          # east
	]
	var furn_boxes := [
		Rect2(-3.3, 22.2, 1.5, 2.25),     # bed
		Rect2(1.48, 22.58, 1.77, 1.04),   # table
		Rect2(2.06, 21.84, 0.6, 0.56),    # chair north
		Rect2(0.86, 22.8, 0.56, 0.6),     # chair west
		Rect2(2.55, 19.9, 0.73, 1.3),     # dresser
		Rect2(-3.3, 19.95, 0.45, 1.2),    # bookcase
		Rect2(2.6, 23.85, 0.55, 0.55),    # plant
	]
	var door_col := Rect2(-DOOR_HW - 0.04, DOOR_Z - 0.09, DOOR_HW * 2.0 + 0.08, 0.18)
	_static_cols = wall_boxes + furn_boxes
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
	var target := 2.15 if door_open else 0.0
	_door_angle += (target - _door_angle) * minf(1.0, dt * 9.0)
	_door_pivot.rotation.y = _door_angle
	roof.visible = not player_inside  # open roof so you can see the rooms from inside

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
	g.add_child(W.box(1.8, 0.03, 3.9, 0xb9ac8c, 0, 0.05, 17.4))
	for i in range(5):
		g.add_child(W.box(1.5, 0.05, 0.6, 0xc7bfae if i % 2 == 1 else 0xc0b7a3, 0, 0.07, 15.8 + i * 0.78))
	g.add_child(W.box(2.0, 0.08, 0.52, 0xa39c8f, 0, 0.06, 18.96))  # door step
	g.add_child(W.box(1.4, 0.03, 0.58, 0x8a6a4a, 0, 0.1, 18.6))    # doormat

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
		if absf(x) < HW + 0.35 and z > 18.8 and z < 25.2:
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
			if not ((absf(x2) < HW + 0.5 and z2 > 18.7 and z2 < 25.3) or (absf(x2) < 1.3 and z2 < 19.5)):
				break
		g.add_child(W.cyl(0.012, 0.012, 0.16, 0x4d8a3a, x2, 0.13, z2, 5))
		var petal := W.sphere(0.042, flower_cols[i % flower_cols.size()], x2, 0.22, z2, 7, 5)
		petal.scale = Vector3(1, 0.55, 1)
		g.add_child(petal)
		var eye := W.sphere(0.042, 0xf2b632, x2, 0.236, z2, 7, 5)
		eye.scale = Vector3(0.42, 0.35, 0.42)
		g.add_child(eye)

func _build_walls() -> void:
	var g := group
	var plaster := W.mat(0xf0e3c8)
	var plaster_in := W.mat(0xf7ecd8)
	var timber := W.mat(0x6b452a)
	var wood_w := W.mat(0x9a6a3f)
	var stone := W.mat(0x9c978d)
	var h := WALL_H

	# outer walls
	var seg_w := HW - DOOR_HW
	g.add_child(W.box(seg_w, h, WT, plaster, -(DOOR_HW + seg_w / 2.0), h / 2.0, DOOR_Z))
	g.add_child(W.box(seg_w, h, WT, plaster, DOOR_HW + seg_w / 2.0, h / 2.0, DOOR_Z))
	g.add_child(W.box(DOOR_HW * 2.0, h - DOOR_H, WT, plaster, 0, DOOR_H + (h - DOOR_H) / 2.0, DOOR_Z))
	g.add_child(W.box(HW * 2.0, h, WT, plaster, 0, h / 2.0, HZ + HD - WT / 2.0))
	g.add_child(W.box(WT, h, HD * 2.0, plaster, -HW + WT / 2.0, h / 2.0, HZ))
	g.add_child(W.box(WT, h, HD * 2.0, plaster, HW - WT / 2.0, h / 2.0, HZ))

	# stone base course around the outside (not across the door)
	g.add_child(W.box(seg_w, 0.45, 0.07, stone, -(DOOR_HW + seg_w / 2.0), 0.225, DOOR_Z - WT / 2.0 - 0.03))
	g.add_child(W.box(seg_w, 0.45, 0.07, stone, DOOR_HW + seg_w / 2.0, 0.225, DOOR_Z - WT / 2.0 - 0.03))
	g.add_child(W.box(HW * 2.0 + 0.07, 0.45, 0.07, stone, 0, 0.225, HZ + HD + 0.03))
	g.add_child(W.box(0.07, 0.45, HD * 2.0 + 0.07, stone, -HW - 0.03, 0.225, HZ))
	g.add_child(W.box(0.07, 0.45, HD * 2.0 + 0.07, stone, HW + 0.03, 0.225, HZ))

	# wooden floor of the room, with board seams
	g.add_child(W.box(IN_X1 - IN_X0, 0.05, IN_Z1 - IN_Z0, 0x9a6a3f, 0, 0.025, HZ))
	for i in range(1, 9):
		var px := IN_X0 + (i * (IN_X1 - IN_X0)) / 9.0
		g.add_child(W.box(0.025, 0.052, IN_Z1 - IN_Z0, 0x7a5231, px, 0.025, HZ))

	# interior wall lining
	var t := 0.03
	var lin_w := IN_X1 - IN_X0 - DOOR_HW * 2.0
	var lin_l := -(DOOR_HW + lin_w / 2.0)
	g.add_child(W.box(lin_w, h, t, plaster_in, lin_l, h / 2.0, IN_Z0 + t / 2.0))
	g.add_child(W.box(lin_w, h, t, plaster_in, -lin_l, h / 2.0, IN_Z0 + t / 2.0))
	g.add_child(W.box(DOOR_HW * 2.0, h - DOOR_H, t, plaster_in, 0, DOOR_H + (h - DOOR_H) / 2.0, IN_Z0 + t / 2.0))
	g.add_child(W.box(IN_X1 - IN_X0, h, t, plaster_in, 0, h / 2.0, IN_Z1 - t / 2.0))
	g.add_child(W.box(t, h, IN_Z1 - IN_Z0, plaster_in, IN_X0 + t / 2.0, h / 2.0, HZ))
	g.add_child(W.box(t, h, IN_Z1 - IN_Z0, plaster_in, IN_X1 - t / 2.0, h / 2.0, HZ))

	# wooden wainscot on the lower part of the inside walls
	var w_y := 0.46
	var w_h := 0.92
	g.add_child(W.box(IN_X1 - IN_X0 - 0.04, w_h, 0.03, wood_w, 0, w_y, IN_Z1 - 0.05))
	g.add_child(W.box(0.03, w_h, IN_Z1 - IN_Z0 - 0.06, wood_w, IN_X0 + 0.05, w_y, HZ))
	g.add_child(W.box(0.03, w_h, IN_Z1 - IN_Z0 - 0.06, wood_w, IN_X1 - 0.05, w_y, HZ))
	g.add_child(W.box(lin_w - 0.04, w_h, 0.03, wood_w, lin_l, w_y, IN_Z0 + 0.05))
	g.add_child(W.box(lin_w - 0.04, w_h, 0.03, wood_w, -lin_l, w_y, IN_Z0 + 0.05))
	# chair rail
	g.add_child(W.box(IN_X1 - IN_X0 - 0.04, 0.06, 0.05, 0x5e3d24, 0, 0.95, IN_Z1 - 0.06))
	g.add_child(W.box(0.05, 0.06, IN_Z1 - IN_Z0 - 0.06, 0x5e3d24, IN_X0 + 0.06, 0.95, HZ))
	g.add_child(W.box(0.05, 0.06, IN_Z1 - IN_Z0 - 0.06, 0x5e3d24, IN_X1 - 0.06, 0.95, HZ))

	# timber frame on the outside
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			g.add_child(W.box(0.24, h, 0.24, timber, sx * (HW - 0.02), h / 2.0, HZ + sz * (HD - 0.02)))
	g.add_child(W.box(HW * 2.0 + 0.1, 0.2, 0.08, timber, 0, 2.78, HZ - HD - 0.02))
	g.add_child(W.box(HW * 2.0 + 0.1, 0.2, 0.08, timber, 0, 2.78, HZ + HD + 0.02))
	g.add_child(W.box(0.08, 0.2, HD * 2.0 + 0.06, timber, -HW - 0.02, 2.78, HZ))
	g.add_child(W.box(0.08, 0.2, HD * 2.0 + 0.06, timber, HW + 0.02, 2.78, HZ))
	# side and back studs
	for sx in [-1, 1]:
		g.add_child(W.box(0.07, 2.5, 0.15, timber, sx * (HW + 0.01), 1.4, 23.5))
		g.add_child(W.box(0.07, 2.5, 0.15, timber, sx * (HW + 0.01), 1.4, 20.9))
	for sx in [-1, 1]:
		g.add_child(W.box(0.15, 2.5, 0.07, timber, sx * 1.75, 1.4, HZ + HD + 0.01))
	# corner brackets under the roof
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var b := W.box(0.55, 0.09, 0.09, 0x5e3d24, sx * (HW - 0.28), 2.58, HZ + sz * (HD + 0.01))
			b.rotation.z = sx * 0.6
			g.add_child(b)

func _build_door() -> void:
	var g := group
	var timber := W.mat(0x6b452a)
	var wood_dark := W.mat(0x4f3220)
	var door_wood := W.mat(0x8a5a32)
	var brass := W.mat(0xd9a441)

	# threshold under the door
	g.add_child(W.box(DOOR_HW * 2.0, 0.05, WT + 0.06, 0x8a6a4a, 0, 0.025, DOOR_Z))

	# frame
	g.add_child(W.box(0.2, DOOR_H + 0.06, WT + 0.16, timber, -(DOOR_HW + 0.1), (DOOR_H + 0.06) / 2.0, DOOR_Z))
	g.add_child(W.box(0.2, DOOR_H + 0.06, WT + 0.16, timber, DOOR_HW + 0.1, (DOOR_H + 0.06) / 2.0, DOOR_Z))
	g.add_child(W.box(DOOR_HW * 2.0 + 0.4, 0.2, WT + 0.16, timber, 0, DOOR_H + 0.1, DOOR_Z))

	# door panel: the pivot sits at the left hinge, so rotating it swings the door open
	_door_pivot.position = Vector3(-DOOR_HW, 0, DOOR_Z)
	g.add_child(_door_pivot)
	var pw := DOOR_HW * 2.0 - 0.02
	var ph := DOOR_H - 0.06
	var cx := pw / 2.0 + 0.01
	_door_pivot.add_child(W.box(pw, ph, 0.08, door_wood, cx, ph / 2.0 + 0.02, 0))
	for sy in [0.6, 1.62]:
		for sz in [-1, 1]:
			_door_pivot.add_child(W.box(pw - 0.36, 0.74, 0.03, 0x7a4e2b, cx, sy, sz * 0.05))
	for sy in [0.28, 2.02]:
		for sz in [-1, 1]:
			_door_pivot.add_child(W.box(pw - 0.1, 0.07, 0.025, wood_dark, cx, sy, sz * 0.048))
	for sy in [0.3, 1.95]:
		for sz in [-1, 1]:
			_door_pivot.add_child(W.box(0.22, 0.06, 0.03, 0x2f2a26, 0.13, sy, sz * 0.05))
	# handle on both sides
	_door_pivot.add_child(W.box(0.08, 0.22, 0.11, brass, pw - 0.16, 1.05, 0))
	_door_pivot.add_child(W.sphere(0.055, brass, pw - 0.16, 1.05, 0, 12, 10))

func _build_roof() -> void:
	var g := group
	var rf := roof
	g.add_child(rf)
	var plaster := W.mat(0xf0e3c8)
	var stone := W.mat(0x9c978d)
	var roof_mat := W.sm(0x9a3f30, 0.82)
	var roof_d := W.mat(0x74302a)

	var ridge_y := WALL_H + RIDGE_H
	var over := 0.6   # front/back overhang
	var side_over := 0.7
	var run_z := HD + over
	var eave_y := ridge_y - RIDGE_H * (run_z / HD)
	var rise := ridge_y - eave_y
	var l := sqrt(run_z * run_z + rise * rise)
	var th := atan2(rise, run_z)
	var cs := cos(th)
	var sn := sin(th)

	# two slopes
	var north_c_y := ridge_y - sn * l / 2.0 + cs * 0.1
	var north_c_z := HZ - run_z / 2.0 - sn * 0.1
	var north_slab := W.box(HW * 2.0 + side_over * 2.0, 0.16, l + 0.08, roof_mat, 0, north_c_y, north_c_z)
	north_slab.rotation.x = -th
	rf.add_child(north_slab)
	var south_slab := W.box(HW * 2.0 + side_over * 2.0, 0.16, l + 0.08, roof_mat, 0, north_c_y, HZ + run_z / 2.0 + sn * 0.1)
	south_slab.rotation.x = th
	rf.add_child(south_slab)

	# ridge cap
	rf.add_child(W.box(HW * 2.0 + side_over * 2.0 + 0.06, 0.2, 0.4, roof_d, 0, ridge_y + 0.13, HZ))

	# roof tile rows (battens) and ribs
	for side in [-1, 1]:
		var rot := -th if side < 0 else th
		for k in range(1, 7):
			var off := (k / 7.0) * l
			var y := ridge_y - sn * off + cs * 0.19
			var z: float = HZ + side * (cs * off + sn * 0.19)
			var row := W.box(HW * 2.0 + side_over * 2.0 + 0.02, 0.055, 0.11, roof_d, 0, y, z)
			row.rotation.x = rot
			rf.add_child(row)
		var rib_n := 16
		var span := (HW + side_over) * 2.0
		for i in range(rib_n + 1):
			var x := -(HW + side_over) + i * (span / rib_n)
			var y2 := ridge_y - sn * l / 2.0 + cs * 0.19
			var z2: float = HZ + side * (cs * l / 2.0 + sn * 0.19)
			var rib := W.box(0.075, 0.05, l + 0.04, roof_d, x, y2, z2)
			rib.rotation.x = rot
			rf.add_child(rib)

	# gable end walls (the triangles under the roof)
	for sx in [-1, 1]:
		var prism := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(HD * 2.0, RIDGE_H, WT)
		prism.mesh = pm
		prism.material_override = plaster
		prism.rotation.y = PI / 2.0
		prism.position = Vector3(sx * (HW - WT / 2.0), WALL_H + RIDGE_H / 2.0, HZ)
		rf.add_child(prism)
	# small gable vents and trim
	for sx in [-1, 1]:
		rf.add_child(W.box(0.24, 0.34, 0.06, 0x5e3d24, sx * (HW + 0.005), WALL_H + 0.55, HZ))
		rf.add_child(W.box(0.1, 1.5, 0.07, 0x6b452a, sx * (HW + 0.01), WALL_H + 0.75, HZ))

	# chimney
	rf.add_child(W.box(0.64, 1.75, 0.64, stone, 2.3, 4.9, 23.35))
	rf.add_child(W.box(0.8, 0.16, 0.8, 0x7d786f, 2.3, 5.8, 23.35))
	rf.add_child(W.box(0.5, 0.12, 0.5, 0x3a3632, 2.3, 5.9, 23.35))

func _add_window(x: float, y: float, z: float, rot: float, w: float, h: float) -> void:
	var g := Node3D.new()
	var timber := W.mat(0x6b452a)
	var wood_dark := W.mat(0x4f3220)
	var glass := W.sm(0xa9d8ef, 0.2, 0.1, 0x35566b, 0.4)
	g.add_child(W.box(w, h, 0.06, glass, 0, 0, 0.02))
	g.add_child(W.box(w + 0.24, 0.11, 0.16, timber, 0, h / 2.0 + 0.05, 0.05))
	g.add_child(W.box(w + 0.24, 0.11, 0.16, timber, 0, -h / 2.0 - 0.05, 0.05))
	g.add_child(W.box(0.11, h + 0.22, 0.16, timber, -(w / 2.0 + 0.06), 0, 0.05))
	g.add_child(W.box(0.11, h + 0.22, 0.16, timber, w / 2.0 + 0.06, 0, 0.05))
	g.add_child(W.box(0.05, h, 0.1, timber, 0, 0, 0.07))
	g.add_child(W.box(w, 0.05, 0.1, timber, 0, 0.04, 0.07))
	g.add_child(W.box(w + 0.36, 0.09, 0.28, wood_dark, 0, -h / 2.0 - 0.14, 0.11))
	# window on the room side
	var zin := -WT - 0.03
	g.add_child(W.box(w, h, 0.03, glass, 0, 0, zin))
	g.add_child(W.box(w + 0.22, 0.1, 0.07, timber, 0, h / 2.0 + 0.04, zin - 0.012))
	g.add_child(W.box(w + 0.22, 0.1, 0.07, timber, 0, -h / 2.0 - 0.04, zin - 0.012))
	g.add_child(W.box(0.1, h + 0.18, 0.07, timber, -(w / 2.0 + 0.05), 0, zin - 0.012))
	g.add_child(W.box(0.1, h + 0.18, 0.07, timber, w / 2.0 + 0.05, 0, zin - 0.012))
	g.add_child(W.box(0.05, h, 0.06, timber, 0, 0, zin - 0.03))
	g.add_child(W.box(w, 0.05, 0.06, timber, 0, 0.04, zin - 0.03))
	g.position = Vector3(x, y, z)
	g.rotation.y = rot
	group.add_child(g)

func _build_windows() -> void:
	var g := group
	# front (north wall): one on each side of the door
	_add_window(-2.2, 1.62, HZ - HD, PI, 1.15, 1.0)
	_add_window(2.2, 1.62, HZ - HD, PI, 1.15, 1.0)
	# sides and back
	_add_window(-HW, 1.75, 20.95, -PI / 2.0, 1.0, 0.9)
	_add_window(HW, 1.75, 20.95, PI / 2.0, 1.0, 0.9)
	_add_window(0, 1.75, HZ + HD, 0, 1.1, 0.9)

	# flower boxes under the two front windows
	var cols := [0xe8505b, 0xffd166, 0xf78fb3, 0xf4f1ea, 0xc38bff]
	for fx in [-2.2, 2.2]:
		g.add_child(W.box(1.28, 0.2, 0.3, 0x7a4e2c, fx, 0.82, HZ - HD - 0.15))
		g.add_child(W.box(1.16, 0.1, 0.22, 0x4f8a3d, fx, 0.94, HZ - HD - 0.15))
		for i in range(5):
			var ci: int = (i + (0 if fx < 0 else 2)) % cols.size()
			g.add_child(W.sphere(0.07, cols[ci], fx - 0.46 + i * 0.23, 1.02, HZ - HD - 0.16, 8, 6))

func _build_furniture() -> void:
	var g := group
	var wood_l := W.mat(0x8a5a32)
	var wood_m := W.mat(0x6e4a2c)
	var brass := W.mat(0xd9a441)

	# floor mat + round rug
	g.add_child(W.box(1.2, 0.025, 0.6, 0x8a6a4a, 0, 0.065, 20.0))
	for rr in [[1.2, 0x9c4a3a, 0.058], [0.84, 0xc9784f, 0.062], [0.42, 0x9c4a3a, 0.066]]:
		var ring := W.cyl(rr[0], rr[0], 0.012, rr[1], 0.15, rr[2], 22.35, 28)
		g.add_child(ring)

	# ----- bed (west wall, head toward the back) -----
	g.add_child(W.box(1.45, 0.3, 2.15, wood_l, -2.55, 0.17, 23.33))
	g.add_child(W.box(1.48, 0.95, 0.1, wood_m, -2.55, 0.48, 24.38))
	g.add_child(W.box(1.3, 0.2, 1.95, 0xf2eee2, -2.55, 0.42, 23.28))
	g.add_child(W.box(0.92, 0.15, 0.44, 0xffffff, -2.55, 0.59, 23.96))
	g.add_child(W.box(1.34, 0.09, 1.25, 0xb0543f, -2.55, 0.56, 22.82))
	g.add_child(W.box(1.34, 0.04, 0.16, 0xf2eee2, -2.55, 0.6, 23.5))

	# ----- table and chairs (east side) -----
	g.add_child(W.box(1.7, 0.08, 1.0, wood_l, 2.36, 0.78, 23.1))
	g.add_child(W.box(1.5, 0.1, 0.8, wood_m, 2.36, 0.69, 23.1))
	for lx in [-0.74, 0.74]:
		for lz in [-0.4, 0.4]:
			g.add_child(W.box(0.09, 0.72, 0.09, wood_m, 2.36 + lx, 0.36, 23.1 + lz))
	_add_chair(2.36, 22.12, 0.0)
	_add_chair(1.13, 23.1, PI / 2.0)

	# things on the table
	g.add_child(W.cyl(0.17, 0.15, 0.025, 0xe6e0d4, 2.0, 0.835, 22.92, 16))
	var bread := W.sphere(0.09, 0xc98a4b, 2.0, 0.895, 22.92, 10, 8)
	bread.scale = Vector3(1.5, 0.75, 1.0)
	g.add_child(bread)
	g.add_child(W.cyl(0.11, 0.075, 0.08, 0xd9d2c4, 2.72, 0.86, 23.3, 12))
	g.add_child(W.cyl(0.05, 0.045, 0.11, 0x4f7a8a, 2.88, 0.875, 22.86, 10))
	g.add_child(W.cyl(0.045, 0.07, 0.22, 0x6a8aa8, 2.48, 0.93, 23.42, 10))
	g.add_child(W.cyl(0.01, 0.01, 0.22, 0x4d8a3a, 2.48, 1.13, 23.42, 5))
	g.add_child(W.sphere(0.06, 0xf78fb3, 2.48, 1.26, 23.42, 8, 6))

	# ----- dresser with lamp (east wall, front) -----
	g.add_child(W.box(0.62, 0.9, 1.3, wood_l, 2.94, 0.45, 20.55))
	g.add_child(W.box(0.68, 0.06, 1.36, wood_m, 2.94, 0.93, 20.55))
	for lz in [-0.33, 0.33]:
		for ly in [0.22, 0.47, 0.72]:
			g.add_child(W.box(0.03, 0.22, 0.56, 0x7a5231, 2.615, ly, 20.55 + lz))
			g.add_child(W.sphere(0.028, brass, 2.59, ly, 20.55 + lz, 8, 6))
	g.add_child(W.box(0.2, 0.04, 0.2, 0x3a3a3a, 2.9, 0.98, 20.25))
	g.add_child(W.cyl(0.022, 0.028, 0.3, 0x6a5a2a, 2.9, 1.15, 20.25, 8))
	var shade_mat := W.sm(0xffe7b8, 0.9, 0.0, 0xffc878, 0.7, true)
	var shade := W.cyl(0.09, 0.19, 0.22, shade_mat, 2.9, 1.36, 20.25, 14)
	g.add_child(shade)
	for i in range(3):
		g.add_child(W.box(0.1, 0.3 - i * 0.03, 0.24, [0x9a3b2e, 0x2e5a8a, 0x3f7a4a][i], 2.74, 1.11 + i * 0.02, 20.95))

	# ----- bookcase (west wall, front) -----
	g.add_child(W.box(0.05, 1.75, 1.15, wood_m, -3.255, 0.875, 20.55))
	for lz in [-0.55, 0.55]:
		g.add_child(W.box(0.3, 1.75, 0.05, wood_l, -3.1, 0.875, 20.55 + lz))
	for sy in [0.08, 0.5, 0.92, 1.34, 1.72]:
		g.add_child(W.box(0.3, 0.05, 1.1, wood_l, -3.1, sy, 20.55))
	var b_cols := [0x9a3b2e, 0x2e5a8a, 0x3f7a4a, 0xc9a05a, 0x6a4a8a, 0xb5653a, 0xd9d2c4]
	var rb := W.rng(77)
	for sy in [0.105, 0.525, 0.945, 1.365]:
		var z := 20.05
		while z < 20.95:
			var bw := 0.055 + rb.randf() * 0.05
			var bh := 0.26 + rb.randf() * 0.08
			if rb.randf() < 0.88:
				g.add_child(W.box(0.2, bh, bw, b_cols[rb.randi() % b_cols.size()], -3.04, sy + bh / 2.0, z + bw / 2.0))
			z += bw + 0.012

	# ----- potted plant (back corner) -----
	g.add_child(W.cyl(0.17, 0.13, 0.34, 0xb0603a, 2.85, 0.17, 24.1, 12))
	g.add_child(W.cyl(0.15, 0.15, 0.03, 0x4a3626, 2.85, 0.34, 24.1, 12))
	for lf in [[2.85, 0.62, 24.1, 1.15, 0x4f8a3d], [2.66, 0.5, 24.0, 0.8, 0x5a9a45], [3.04, 0.52, 24.18, 0.75, 0x3f7a3a], [2.86, 0.82, 24.1, 0.7, 0x62a84c]]:
		var leaf := W.sphere(0.16, lf[4], lf[0], lf[1], lf[2], 6, 4)
		leaf.scale = Vector3(lf[3], lf[3] * 1.15, lf[3])
		leaf.rotation = Vector3(lf[0] * 3.0, lf[1] * 5.0, lf[2] * 2.0)
		g.add_child(leaf)

	# ----- picture on the back wall -----
	g.add_child(W.box(0.95, 0.72, 0.05, wood_m, -0.6, 1.95, IN_Z1 - 0.055))
	g.add_child(W.box(0.8, 0.57, 0.02, 0x9fc6d8, -0.6, 1.95, IN_Z1 - 0.085))
	g.add_child(W.box(0.78, 0.22, 0.012, 0x6f9a52, -0.6, 1.8, IN_Z1 - 0.095))
	g.add_child(W.box(0.2, 0.2, 0.012, 0xffe28a, -0.35, 2.1, IN_Z1 - 0.095))
	# coat pegs near the door (west of it)
	g.add_child(W.box(0.6, 0.1, 0.04, wood_m, -2.1, 1.7, IN_Z0 + 0.06))
	for px in [-2.3, -2.1, -1.9]:
		var peg := W.cyl(0.022, 0.022, 0.12, wood_l, px, 1.7, IN_Z0 + 0.11, 6)
		peg.rotation.x = PI / 2.0
		g.add_child(peg)

	# room lights
	var room := OmniLight3D.new()
	room.light_color = W.col(0xffd9a8)
	room.light_energy = 2.2
	room.omni_range = 8.0
	room.position = Vector3(0, 2.35, 22.2)
	g.add_child(room)
	var desk_lamp := OmniLight3D.new()
	desk_lamp.light_color = W.col(0xffc98a)
	desk_lamp.light_energy = 0.8
	desk_lamp.omni_range = 4.0
	desk_lamp.position = Vector3(2.86, 1.35, 20.3)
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
