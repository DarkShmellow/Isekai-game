class_name Showcase
extends RefCounted
# The building-pack showcase. It sits outside Elden Village, north of the gate.
# One zone for each building pack. Each zone has:
#   - a row of 4 buildings: small villager house, medium house, big house, small shop
#   - a small fortress on a raised mound (terrain is not flat)
#   - its own hilly forest and green land
#   - a wooden sign with the pack name in front of everything

const MVC := "res://Assets/Quaternius/MedievalVillageMegaKit/glTF/"
const TAV := "res://Assets/FoolsFoundry/TavernKit/glTF/"
const SLAV := "res://Assets/EmaceArt/Slavic World Free/Prefabs/"
const NAT := "res://Assets/Quaternius/StylizedNatureMegaKit/glTF/"

const ZC := -88.0         # z of the house row
const FZ := -128.0        # z of the fortress
const LAND_FRONT := -156.0
const LAND_BACK := -262.0
const AREA_X := 126.0
const WALK_Z0 := -176.0   # the player can walk to here from the village
const WALK_Z1 := -46.0
const HILL_FROM := -178.0
const HILL_FULL := -198.0
const GAP := 2.5

const ZONES := [
	{"key": "mvc", "name": "Quaternius Medieval Village MegaKit", "cx": -84.0, "green": 0x5a9644, "phase": 0.4,
		"trees": ["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_4", "CommonTree_5", "Pine_1", "Pine_2"]},
	{"key": "tavern", "name": "Fool's Foundry Tavern Kit", "cx": 0.0, "green": 0x4f8a42, "phase": 2.1,
		"trees": ["TwistedTree_1", "TwistedTree_2", "TwistedTree_3", "CommonTree_3", "CommonTree_5", "DeadTree_1", "DeadTree_2"]},
	{"key": "slavic", "name": "EmaceArt Slavic World Free", "cx": 84.0, "green": 0x6a9a4a, "phase": 4.3,
		"trees": ["Pine_1", "Pine_2", "Pine_3", "Pine_4", "CommonTree_1", "CommonTree_2", "Pine_5"]},
]

const TITLES := ["Small villager house", "Medium house", "Big house", "Small shop"]

var group := Node3D.new()
var boxes: Array = []      # [Rect2(x, z, w, d), bottom, top]
var circles: Array = []    # Vector3(x, z, radius)
var buildings: Array = []  # enterable buildings: {x, z, w, d, roof, cam, label, in_*}

func _init() -> void:
	_build()

# ---------------- public API ----------------

# Real ground height: hills at the back and the fortress mounds. Flat 0 elsewhere.
func terrain_height(x: float, z: float) -> float:
	var h := 0.0
	for zn in ZONES:
		var cx: float = zn["cx"]
		var ph: float = zn["phase"]
		# fortress mound: a smooth walkable ramp up to the flat top
		if z < FZ + 14.0:
			var d := sqrt((x - cx) * (x - cx) + (z - FZ) * (z - FZ))
			if d <= 4.62:
				h = maxf(h, 2.0)
			elif d <= 7.48:
				h = maxf(h, lerpf(2.0, 1.125, (d - 4.62) / 2.86))
			elif d <= 11.0:
				h = maxf(h, lerpf(1.125, 0.0, (d - 7.48) / 3.52))
		# hilly forest land at the back
		if z <= LAND_FRONT and z >= LAND_BACK and absf(x - cx) <= 40.0:
			var fx := clampf((40.0 - absf(x - cx)) / 4.0, 0.0, 1.0)
			var fz := clampf((z - LAND_BACK) / 4.0, 0.0, 1.0)
			h = maxf(h, _hill(x, z, ph) * minf(fx, fz))
	return h

func inside_of(pos: Vector3):
	for b in buildings:
		if pos.x > b["in_x0"] and pos.x < b["in_x1"] and pos.z > b["in_z0"] and pos.z < b["in_z1"]:
			return b
	return null

func update(pos: Vector3) -> void:
	for b in buildings:
		var inside: bool = pos.x > b["in_x0"] and pos.x < b["in_x1"] and pos.z > b["in_z0"] and pos.z < b["in_z1"]
		(b["roof"] as Node3D).visible = not inside

func place_name(pos: Vector3) -> String:
	if pos.z > -46.0 or pos.x < -AREA_X or pos.x > AREA_X:
		return ""
	for zn in ZONES:
		if absf(pos.x - float(zn["cx"])) <= 42.0:
			return "Pack showcase — " + str(zn["name"])
	return ""

# ---------------- kit helpers ----------------

func _kit(dir: String, piece: String) -> Node3D:
	var ps: PackedScene = load(dir + piece)
	if ps == null:
		push_error("Showcase: missing " + dir + piece)
		return Node3D.new()
	return ps.instantiate() as Node3D

func _put(parent: Node3D, dir: String, piece: String, pos: Vector3, rot_y := 0.0, sc := Vector3.ONE) -> Node3D:
	var n := _kit(dir, piece)
	n.position = pos
	n.rotation.y = rot_y
	n.scale = sc
	parent.add_child(n)
	return n

func _spans(width: float) -> Array:
	var out: Array = []
	var x := -int(width * 0.5) + 1
	while x <= int(width * 0.5) - 1:
		out.append(float(x))
		x += 2
	return out

func _aabb_of(n: Node, xf: Transform3D = Transform3D.IDENTITY) -> AABB:
	var out := AABB()
	var first := true
	if n is Node3D:
		xf = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out = xf * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for c in n.get_children():
		var sub := _aabb_of(c, xf)
		if sub.size != Vector3.ZERO:
			if first:
				out = sub
				first = false
			else:
				out = out.merge(sub)
	return out

# ---------------- build ----------------

func _build() -> void:
	# green base ground under the whole showcase area
	group.add_child(W.box(AREA_X * 2.0 + 8.0, 0.04, 226.0, 0x6fa24a, 0.0, -0.025, -152.0))
	# dirt road in front of the house rows, and the path from the village gate to it
	group.add_child(W.box(AREA_X * 2.0, 0.03, 3.0, 0xcbb07c, 0.0, 0.012, -80.5))
	group.add_child(W.box(3.0, 0.03, 22.0, 0xcbb07c, 0.0, 0.014, -70.0))
	for zn in ZONES:
		_build_zone(zn)

func _build_zone(zn: Dictionary) -> void:
	var cx: float = zn["cx"]
	var widths := _widths(str(zn["key"]))
	var total := GAP * (widths.size() - 1)
	for wv in widths:
		total += wv
	var x: float = cx - total * 0.5
	for i in range(widths.size()):
		var bw: float = widths[i]
		_build_one(zn, x + bw * 0.5, ZC, i)
		x += bw + GAP
	_build_fortress(zn, cx)
	_build_land(zn)
	_sign(cx - 26.0, -68.0, str(zn["name"]) + "\nBUILDING PACK", 72.0)

func _widths(key: String) -> Array:
	if key == "slavic":
		return [5.2, 9.0, 9.3, 11.1]
	return [4.0, 6.0, 8.0, 6.0]

func _build_one(zn: Dictionary, bx: float, bz: float, bi: int) -> void:
	var kind := ""
	match bi:
		0: kind = "small"
		1: kind = "medium"
		2: kind = "big"
		_: kind = "shop"
	var rec: Dictionary = {}
	match str(zn["key"]):
		"mvc":
			rec = _mvc_building(bx, bz, kind)
		"tavern":
			rec = _tavern_building(bx, bz, kind)
		_:
			rec = _slavic_building(bx, bz, kind)
	var w: float = rec["w"]
	var d: float = rec["d"]
	_sign(bx + w * 0.25, bz + d * 0.5 + 1.45, TITLES[bi] + "\n" + str(zn["name"]))

func _add_enterable(root: Node3D, roof: Node3D, bx: float, bz: float, w: float, d: float) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var rec := {
		"x": bx, "z": bz, "w": w, "d": d, "roof": roof,
		"in_x0": bx - hw + 0.45, "in_x1": bx + hw - 0.45,
		"in_z0": bz - hd + 0.45, "in_z1": bz + hd - 0.45,
		"cam": {"min_x": bx - hw + 0.5, "max_x": bx + hw - 0.5, "min_z": bz - hd + 0.5, "max_z": bz + hd - 0.5, "max_y": 8.0},
	}
	buildings.append(rec)
	root.set_meta("rec", rec)
	# wall colliders, with a gap for the door in the middle of the front (+z) wall
	var wall_h := 3.1
	boxes.append([Rect2(bx - hw, bz + hd - 0.25, hw - 0.72, 0.5), 0.0, wall_h])
	boxes.append([Rect2(bx + 0.72, bz + hd - 0.25, hw - 0.72, 0.5), 0.0, wall_h])
	boxes.append([Rect2(bx - hw, bz - hd - 0.25, w, 0.5), 0.0, wall_h])
	boxes.append([Rect2(bx - hw - 0.25, bz - hd, 0.5, d), 0.0, wall_h])
	boxes.append([Rect2(bx + hw - 0.25, bz - hd, 0.5, d), 0.0, wall_h])

# ---------------- Quaternius Medieval Village MegaKit buildings ----------------

func _mvc_building(bx: float, bz: float, kind: String) -> Dictionary:
	var w := 4.0
	var d := 4.0
	var floor_p := "Floor_WoodLight"
	var wall_p := "Plaster"
	match kind:
		"small":
			w = 4.0; d = 4.0; floor_p = "Floor_WoodLight"; wall_p = "Plaster"
		"medium":
			w = 6.0; d = 6.0; floor_p = "Floor_WoodDark"; wall_p = "Plaster"
		"big":
			w = 8.0; d = 8.0; floor_p = "Floor_WoodDark"; wall_p = "UnevenBrick"
		"shop":
			w = 6.0; d = 4.0; floor_p = "Floor_Brick"; wall_p = "Plaster"
	var root := Node3D.new()
	root.position = Vector3(bx, 0.0, bz)
	group.add_child(root)
	var hw := w * 0.5
	var hd := d * 0.5
	var xs := _spans(w)
	var zs := _spans(d)
	for xi in xs:
		for zi in zs:
			_put(root, MVC, floor_p + ".gltf", Vector3(xi, 0.05, zi))
	# roof node: hidden when the player is inside
	var roof := Node3D.new()
	root.add_child(roof)
	for xi in xs:
		for zi in zs:
			_put(roof, MVC, "Floor_WoodDark.gltf", Vector3(xi, 3.09, zi))
	_put(roof, MVC, "Roof_RoundTiles_%dx%d.gltf" % [int(w), int(d)], Vector3(0.0, 3.12, 0.0))
	_put(roof, MVC, "Prop_Chimney.gltf", Vector3(w * 0.24, 3.12 + 1.0 + 0.2 * d, -d * 0.24))
	# front wall (+z): windows and the open door
	var fz := hd - 0.09
	for xi in xs:
		var pos := Vector3(xi, 0.0, fz)
		if is_zero_approx(xi):
			_put(root, MVC, "Wall_%s_Door_Flat.gltf" % wall_p, pos)
			_put(root, MVC, "DoorFrame_Flat_WoodDark.gltf", pos)
		else:
			_put(root, MVC, "Wall_%s_Window_Wide_Flat.gltf" % wall_p, pos)
			_put(root, MVC, "Window_Wide_Flat1.gltf", pos)
	# back wall (-z)
	for xi in xs:
		var pos := Vector3(xi, 0.0, -hd + 0.09)
		if is_zero_approx(xi):
			_put(root, MVC, "Wall_%s_Window_Wide_Flat.gltf" % wall_p, pos, PI)
			_put(root, MVC, "Window_Wide_Flat1.gltf", pos, PI)
		else:
			_put(root, MVC, "Wall_%s_Straight.gltf" % wall_p, pos, PI)
	# side walls
	for zi in zs:
		if is_zero_approx(zi):
			_put(root, MVC, "Wall_%s_Window_Wide_Flat.gltf" % wall_p, Vector3(-hw + 0.06, 0.0, zi), -PI / 2.0)
			_put(root, MVC, "Window_Wide_Flat1.gltf", Vector3(-hw + 0.06, 0.0, zi), -PI / 2.0)
			_put(root, MVC, "Wall_%s_Window_Wide_Flat.gltf" % wall_p, Vector3(hw - 0.06, 0.0, zi), PI / 2.0)
			_put(root, MVC, "Window_Wide_Flat1.gltf", Vector3(hw - 0.06, 0.0, zi), PI / 2.0)
		else:
			_put(root, MVC, "Wall_%s_Straight.gltf" % wall_p, Vector3(-hw + 0.06, 0.0, zi), -PI / 2.0)
			_put(root, MVC, "Wall_%s_Straight.gltf" % wall_p, Vector3(hw - 0.06, 0.0, zi), PI / 2.0)
	_furnish_mvc(root, hw, hd, kind)
	_add_enterable(root, roof, bx, bz, w, d)
	return {"w": w, "d": d}

func _furnish_mvc(root: Node3D, hw: float, hd: float, kind: String) -> void:
	var fy := 0.07
	var wood_l := 0x8a5a32
	var wood_m := 0x6e4a2c
	if kind == "shop":
		root.add_child(W.box(2.4, 0.95, 0.7, wood_l, 0.0, fy + 0.47, -hd + 0.95))
		root.add_child(W.box(2.6, 0.08, 0.85, wood_m, 0.0, fy + 0.99, -hd + 0.95))
		for i in range(3):
			root.add_child(W.box(2.2, 0.06, 0.4, wood_m, 0.0, fy + 0.6 + i * 0.5, -hd + 0.35))
		for gi in range(4):
			var gx: float = -0.7 + gi * 0.47
			var gc: int = [0xb5653a, 0xd9a441, 0x9a3b2e, 0x5a7a3a][gi]
			root.add_child(W.cyl(0.1, 0.08, 0.18, gc, gx, fy + 1.12, -hd + 0.95, 8))
		root.add_child(W.box(0.6, 0.6, 0.6, wood_l, hw - 0.55, fy + 0.3, hd - 0.6))
		root.add_child(W.box(0.5, 0.5, 0.5, 0xb98b5a, hw - 0.55, fy + 0.85, hd - 0.6))
		return
	# bed against the left wall
	root.add_child(W.box(1.3, 0.32, 1.9, wood_l, -hw + 0.78, fy + 0.16, -hd + 1.25))
	root.add_child(W.box(1.2, 0.16, 1.75, 0xf2eee2, -hw + 0.78, fy + 0.4, -hd + 1.25))
	root.add_child(W.box(0.8, 0.13, 0.4, 0xffffff, -hw + 0.78, fy + 0.55, -hd + 0.55))
	root.add_child(W.box(1.22, 0.08, 1.0, 0xb0543f, -hw + 0.78, fy + 0.52, -hd + 1.65))
	# table and a chair
	var tx := hw - 1.05
	var tz := hd - 1.25
	root.add_child(W.box(0.95, 0.08, 0.95, wood_l, tx, fy + 0.74, tz))
	root.add_child(W.box(0.85, 0.08, 0.85, wood_m, tx, fy + 0.66, tz))
	for lx in [-0.38, 0.38]:
		for lz in [-0.38, 0.38]:
			root.add_child(W.box(0.08, 0.66, 0.08, wood_m, tx + lx, fy + 0.33, tz + lz))
	root.add_child(W.box(0.45, 0.06, 0.45, wood_l, tx, fy + 0.45, tz - 0.75))
	for cx in [-0.18, 0.18]:
		for cz in [-0.18, 0.18]:
			root.add_child(W.box(0.06, 0.45, 0.06, wood_m, tx + cx, fy + 0.225, tz - 0.75 + cz))
	root.add_child(W.box(0.45, 0.5, 0.06, wood_m, tx, fy + 0.72, tz - 0.95))
	# rug
	root.add_child(W.box(1.9, 0.02, 1.3, 0x9c4a3a, 0.1, fy + 0.01, 0.1))
	root.add_child(W.box(1.5, 0.02, 0.9, 0xc9784f, 0.1, fy + 0.025, 0.1))
	# shelf on the right wall
	root.add_child(W.box(0.35, 1.6, 1.1, wood_m, hw - 0.25, fy + 0.8, -hd + 1.5))
	for i in range(3):
		root.add_child(W.box(0.3, 0.05, 1.0, wood_l, hw - 0.25, fy + 0.4 + i * 0.45, -hd + 1.5))

# ---------------- Fool's Foundry Tavern Kit buildings ----------------

func _tavern_building(bx: float, bz: float, kind: String) -> Dictionary:
	var w := 4.0
	var d := 4.0
	var wall_a := "FF_Tavern_Wall_Plank"
	var wall_b := "FF_Tavern_Wall_Timber"
	var floor_p := "FF_Tavern_Floor_Plank"
	match kind:
		"small":
			w = 4.0; d = 4.0; wall_a = "FF_Tavern_Wall_Plank"; wall_b = "FF_Tavern_Wall_Timber"
		"medium":
			w = 6.0; d = 6.0; wall_a = "FF_Tavern_Wall_Timber"; wall_b = "FF_Tavern_Wall_Timber_Stone"
		"big":
			w = 8.0; d = 8.0; wall_a = "FF_Tavern_Wall_Timber_Stone"; wall_b = "FF_Tavern_Wall_Stone"; floor_p = "FF_Tavern_Floor_Stone"
		"shop":
			w = 6.0; d = 4.0; wall_a = "FF_Tavern_Wall_Timber"; wall_b = "FF_Tavern_Wall_Plank"
	var root := Node3D.new()
	root.position = Vector3(bx, 0.0, bz)
	group.add_child(root)
	var hw := w * 0.5
	var hd := d * 0.5
	var xs := _spans(w)
	var zs := _spans(d)
	var by := 0.04
	for xi in xs:
		for zi in zs:
			_put(root, TAV, floor_p + ".gltf", Vector3(xi, by + 0.06, zi))
	# walls
	for xi in xs:
		if is_zero_approx(xi):
			_put(root, TAV, "FF_Tavern_Wall_Door.gltf", Vector3(xi, by, hd))
		else:
			_put(root, TAV, "FF_Tavern_Wall_Window.gltf", Vector3(xi, by, hd))
		_put(root, TAV, wall_b + ".gltf", Vector3(xi, by, -hd), PI)
	for zi in zs:
		if is_zero_approx(zi):
			_put(root, TAV, "FF_Tavern_Wall_Round_Window.gltf", Vector3(-hw, by, zi), -PI / 2.0)
			_put(root, TAV, "FF_Tavern_Wall_Round_Window.gltf", Vector3(hw, by, zi), PI / 2.0)
		else:
			_put(root, TAV, wall_a + ".gltf", Vector3(-hw, by, zi), -PI / 2.0)
			_put(root, TAV, wall_a + ".gltf", Vector3(hw, by, zi), PI / 2.0)
	# roof node: hidden when the player is inside
	var roof := Node3D.new()
	root.add_child(roof)
	_tavern_roof(roof, w, d, by + 2.6)
	_put(roof, TAV, "FF_Tavern_Chimney.gltf", Vector3(w * 0.22, by + 2.6 + 1.6 + 0.8 * hd, -d * 0.22))
	_furnish_tavern(root, hw, hd, kind, by)
	_add_enterable(root, roof, bx, bz, w, d)
	return {"w": w, "d": d}

# Gable roof of the tavern kit: ridge runs along x at z = 0.
# One Roof_Slope is 2 m long and its top (ridge) edge is at local z = -1.11, the eave at +1.33.
# The slope drops 0.803 m for 1 m of run.
func _tavern_roof(roof: Node3D, w: float, d: float, wall_top: float) -> void:
	var xs := _spans(w)
	var half := d * 0.5
	var ridge_y := wall_top + 0.803 * half
	var oy := ridge_y - 1.87
	for xi in xs:
		_put(roof, TAV, "FF_Tavern_Roof_Slope.gltf", Vector3(xi, oy, 1.11))
		_put(roof, TAV, "FF_Tavern_Roof_Slope.gltf", Vector3(xi, oy, -1.11), PI)
		_put(roof, TAV, "FF_Tavern_Roof_Ridge.gltf", Vector3(xi, ridge_y - 0.22, 0.0))
	var sy := (ridge_y - wall_top) / 2.24
	var sx := half / 2.27
	var gy := ridge_y - 1.98 * sy
	for side in [-1.0, 1.0]:
		_put(roof, TAV, "FF_Tavern_Roof_Gable.gltf", Vector3(side * w * 0.5, gy, 0.0), side * PI / 2.0, Vector3(sx, sy, 1.0))

func _furnish_tavern(root: Node3D, hw: float, hd: float, kind: String, by: float) -> void:
	if kind == "shop":
		_put(root, TAV, "FF_Tavern_Counter.gltf", Vector3(0.0, by, -hd + 0.8))
		_put(root, TAV, "FF_Tavern_Shelf.gltf", Vector3(-0.6, by, -hd + 0.25))
		_put(root, TAV, "FF_Tavern_Shelf.gltf", Vector3(0.6, by, -hd + 0.25))
		_put(root, TAV, "FF_Tavern_Crate_Stack.gltf", Vector3(hw - 0.9, by, hd - 0.75), 0.3)
		_put(root, TAV, "FF_Tavern_Barrel.gltf", Vector3(-hw + 0.65, by, hd - 0.7))
		return
	_put(root, TAV, "FF_Tavern_Bed.gltf", Vector3(-hw + 1.15, by, -hd + 0.75))
	_put(root, TAV, "FF_Tavern_Table_Long.gltf", Vector3(hw - 1.15, by, hd - 1.6), PI / 2.0)
	_put(root, TAV, "FF_Tavern_Chair_Slat.gltf", Vector3(hw - 0.55, by, hd - 1.6), -PI / 2.0)
	_put(root, TAV, "FF_Tavern_Rug.gltf", Vector3(0.2, by + 0.01, 0.3))
	_put(root, TAV, "FF_Tavern_Shelf.gltf", Vector3(-hw + 0.25, by, hd - 0.9), PI / 2.0)
	_put(root, TAV, "FF_Tavern_Barrel.gltf", Vector3(hw - 0.65, by, -hd + 0.65))
	_put(root, TAV, "FF_Tavern_Crate_Large.gltf", Vector3(hw - 1.55, by, -hd + 0.6), 0.2)

# ---------------- EmaceArt Slavic World Free buildings ----------------

func _slavic_building(bx: float, bz: float, kind: String) -> Dictionary:
	var piece := ""
	match kind:
		"small":
			piece = "Village/OutBuilding/EA03_Village_OutBuilding_WoodRoof_01b_PRE.prefab.scn"
		"medium":
			piece = "Village/Building/Other/EA03_Village_OutBuilding_Cubby_01d_PRE.prefab.scn"
		"big":
			piece = "Village/OutBuilding/EA03_Village_OutBuilding_PentHouse_01a_PRE.prefab.scn"
		_:
			piece = "Village/OutBuilding/EA03_Village_OutBuilding_Shed_01a_PRE.prefab.scn"
	var n := _kit(SLAV, piece)
	n.position = Vector3(bx, 0.0, bz)
	group.add_child(n)
	var ab := _aabb_of(n)
	var rec_w := ab.size.x
	var rec_d := ab.size.z
	var top_y: float = maxf(1.0, ab.position.y + ab.size.y)
	boxes.append([Rect2(bx + ab.position.x, bz + ab.position.z, ab.size.x, ab.size.z), 0.0, top_y])
	# the pack's own room scenes inside the buildings
	match kind:
		"medium", "big":
			_put(group, SLAV, "EA_Room_Int_LivingRoom_Comp_7x7_01a_PRE.prefab.scn", Vector3(bx, 0.05, bz))
		"shop":
			_put(group, SLAV, "EA_Room_Int_Kitchen_Comp_7x10_01a_PRE.prefab.scn", Vector3(bx, 0.05, bz))
	if kind == "shop":
		_put(group, SLAV, "Prop/Village/EA03_Prop_Stand_Sheet_01a_PRE.prefab.scn", Vector3(bx + rec_w * 0.5 + 2.6, 0.0, bz + 1.5), -PI / 2.0)
	return {"w": rec_w, "d": rec_d}

# ---------------- fortress on a mound ----------------

func _build_fortress(zn: Dictionary, fx: float) -> void:
	var g := group
	var fz := FZ
	var r := 11.0
	# raised earth mound: two steps, so the ground is not flat
	g.add_child(W.cyl(r * 0.68, r, 1.15, 0x7f9a52, fx, 0.55, fz, 28))
	g.add_child(W.cyl(r * 0.42, r * 0.68, 0.9, 0x8fa85e, fx, 1.55, fz, 28))
	var root := Node3D.new()
	root.position = Vector3(fx, 2.0, fz)
	g.add_child(root)
	match str(zn["key"]):
		"mvc":
			_mvc_fortress(root)
		"tavern":
			_tavern_fortress(root)
		_:
			_slavic_fortress(root)
	_sign(fx + 10.5, fz + 10.0, "Small fortress\n" + str(zn["name"]))

# Quaternius: a 6 x 6 keep of uneven brick, 2 stories, roof of round tiles, and a corner tower.
func _mvc_fortress(root: Node3D) -> void:
	var keep := Node3D.new()
	keep.position = Vector3(-1.5, 0.0, 0.0)
	root.add_child(keep)
	var xs := [-2.0, 0.0, 2.0]
	for story in range(2):
		var y := story * 3.12
		for xi in xs:
			for zi in xs:
				_put(keep, MVC, "Floor_UnevenBrick.gltf", Vector3(xi, y + 0.05, zi))
			var fpiece := "Wall_UnevenBrick_Straight.gltf"
			if story == 0 and is_zero_approx(xi):
				fpiece = "Wall_UnevenBrick_Door_Flat.gltf"
			elif story == 1 and is_zero_approx(xi):
				fpiece = "Wall_UnevenBrick_Window_Wide_Flat.gltf"
			_put(keep, MVC, fpiece, Vector3(xi, y, 2.91))
			_put(keep, MVC, "Wall_UnevenBrick_Straight.gltf", Vector3(xi, y, -2.91), PI)
			_put(keep, MVC, "Wall_UnevenBrick_Straight.gltf", Vector3(-2.94, y, xi), -PI / 2.0)
			_put(keep, MVC, "Wall_UnevenBrick_Straight.gltf", Vector3(2.94, y, xi), PI / 2.0)
	_put(keep, MVC, "Roof_RoundTiles_6x6.gltf", Vector3(0.0, 6.24, 0.0))
	_put(keep, MVC, "Prop_Chimney2.gltf", Vector3(-1.5, 8.5, 1.4))
	# corner tower 4 x 4, 2 stories + round tile tower roof
	var tower := Node3D.new()
	tower.position = Vector3(4.2, 0.0, 2.6)
	root.add_child(tower)
	for story in range(2):
		var y := story * 3.12
		for sx in [-1.0, 1.0]:
			var fpiece := "Wall_UnevenBrick_Straight.gltf"
			if story == 0 and sx < 0.0:
				fpiece = "Wall_UnevenBrick_Door_Flat.gltf"
			elif story == 1:
				fpiece = "Wall_UnevenBrick_Window_Wide_Flat.gltf"
			_put(tower, MVC, fpiece, Vector3(sx, y, 1.91))
			_put(tower, MVC, "Wall_UnevenBrick_Straight.gltf", Vector3(sx, y, -1.91), PI)
			_put(tower, MVC, "Wall_UnevenBrick_Straight.gltf", Vector3(-1.94, y, sx), -PI / 2.0)
			_put(tower, MVC, "Wall_UnevenBrick_Straight.gltf", Vector3(1.94, y, sx), PI / 2.0)
		_put(tower, MVC, "Floor_UnevenBrick.gltf", Vector3(0.0, y + 0.05, 0.0))
	_put(tower, MVC, "Floor_UnevenBrick.gltf", Vector3(0.0, 3.12, 0.0))
	_put(tower, MVC, "Roof_Tower_RoundTiles.gltf", Vector3(0.0, 6.24, 0.0))

# Tavern kit: stone tower with a gable roof, plus a low courtyard wall in front.
func _tavern_fortress(root: Node3D) -> void:
	var by := 0.04
	var tower := Node3D.new()
	tower.position = Vector3(-1.5, 0.0, 0.0)
	root.add_child(tower)
	for story in range(2):
		var y := by + story * 2.6
		for sx in [-1.0, 1.0]:
			_put(tower, TAV, "FF_Tavern_Wall_Stone.gltf", Vector3(sx, y, 2.0))
			_put(tower, TAV, "FF_Tavern_Wall_Stone.gltf", Vector3(sx, y, -2.0), PI)
			_put(tower, TAV, "FF_Tavern_Wall_Stone.gltf", Vector3(-2.0, y, sx), -PI / 2.0)
			_put(tower, TAV, "FF_Tavern_Wall_Stone.gltf", Vector3(2.0, y, sx), PI / 2.0)
	_put(tower, TAV, "FF_Tavern_Floor_Stone.gltf", Vector3(-1.0, by, 0.0))
	_put(tower, TAV, "FF_Tavern_Floor_Stone.gltf", Vector3(1.0, by, 0.0))
	_put(tower, TAV, "FF_Tavern_Floor_Upper.gltf", Vector3(0.0, by + 2.6, 0.0))
	var roof := Node3D.new()
	roof.position = Vector3(0.0, 0.0, 0.0)
	tower.add_child(roof)
	_tavern_roof(roof, 4.0, 4.0, by + 5.2)
	_put(roof, TAV, "FF_Tavern_Chimney.gltf", Vector3(1.0, by + 5.2 + 2.0, -0.7))
	# courtyard wall, 8 x 6 around the tower, open in front
	for cx in [-3.0, -1.0, 1.0, 3.0]:
		_put(root, TAV, "FF_Tavern_Wall_Stone.gltf", Vector3(cx, by, -3.0), PI)
		if absf(cx) > 1.5:
			_put(root, TAV, "FF_Tavern_Wall_Stone.gltf", Vector3(cx, by, 3.0))
	for cz in [-2.0, 0.0, 2.0]:
		_put(root, TAV, "FF_Tavern_Wall_Stone.gltf", Vector3(-4.0, by, cz), -PI / 2.0)
		_put(root, TAV, "FF_Tavern_Wall_Stone.gltf", Vector3(4.0, by, cz), PI / 2.0)

# Slavic pack: its ready tower scene, ringed by its fence walls.
func _slavic_fortress(root: Node3D) -> void:
	_put(root, SLAV, "Village/Building/Other/EA03_Village_Tover_01a_PRE.prefab.scn", Vector3(-0.5, 0.0, 0.0))
	var fence := "Fence/Wall/EA03_Fence_Wall_01b_PRE.prefab.scn"
	for sx in [-4.0, 4.0]:
		_put(root, SLAV, fence, Vector3(sx, 0.0, 5.6))
		_put(root, SLAV, fence, Vector3(sx, 0.0, -5.6), PI)
	for sz in [-3.0, 3.0]:
		_put(root, SLAV, fence, Vector3(-8.4, 0.0, sz), PI / 2.0)
		_put(root, SLAV, fence, Vector3(7.4, 0.0, sz), PI / 2.0)

# ---------------- hilly forest and green land per pack ----------------

func _hill(x: float, z: float, ph: float) -> float:
	var depth := clampf((HILL_FROM - z) / (HILL_FROM - HILL_FULL), 0.0, 1.0)
	if depth <= 0.0:
		return 0.0
	var h := 2.6 + 1.3 * sin(x * 0.085 + ph) + 1.1 * sin(z * 0.11 + ph * 2.0) + 0.8 * sin((x + z) * 0.15 + ph * 0.5)
	h += 1.5 * sin(x * 0.21 + 1.3) * cos(z * 0.17)
	return maxf(0.0, h) * depth

func _build_land(zn: Dictionary) -> void:
	var cx: float = zn["cx"]
	var ph: float = zn["phase"]
	var x0 := cx - 40.0
	var x1 := cx + 40.0
	var nx := 32
	var nz := 40
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var base_c := W.col(int(zn["green"]))
	var dark_c := base_c.darkened(0.18)
	var light_c := base_c.lightened(0.12)
	for iz in range(nz + 1):
		var z := lerpf(LAND_FRONT, LAND_BACK, float(iz) / nz)
		for ix in range(nx + 1):
			var x := lerpf(x0, x1, float(ix) / nx)
			var h := _hill(x, z, ph)
			verts.append(Vector3(x, h + 0.03, z))
			var e := 0.5
			var hx := _hill(x + e, z, ph) - _hill(x - e, z, ph)
			var hz := _hill(x, z + e, ph) - _hill(x, z - e, ph)
			norms.append(Vector3(-hx, 2.0 * e, -hz).normalized())
			var t := clampf(0.5 + 0.5 * sin(x * 0.13 + z * 0.07 + ph), 0.0, 1.0)
			cols.append(dark_c.lerp(light_c, t))
	for iz in range(nz):
		for ix in range(nx):
			var a := iz * (nx + 1) + ix
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			idx.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	group.add_child(mi)
	# forest
	var r := W.rng(1000 + int(cx) + 500)
	var names: Array = zn["trees"]
	for i in range(36):
		var tx := cx + (r.randf() * 2.0 - 1.0) * 37.0
		var tz := r.randf() * (LAND_FRONT - 6.0 - (LAND_BACK + 8.0)) + (LAND_BACK + 8.0)
		var ty := _hill(tx, tz, ph) + 0.02
		var s := 1.2 + r.randf() * 1.0
		_put(group, NAT, str(names[r.randi() % names.size()]) + ".gltf", Vector3(tx, ty, tz), r.randf() * TAU, Vector3(s, s, s))
	for i in range(8):
		var rx := cx + (r.randf() * 2.0 - 1.0) * 36.0
		var rz := r.randf() * (LAND_FRONT - 8.0 - (LAND_BACK + 10.0)) + (LAND_BACK + 10.0)
		var ry := _hill(rx, rz, ph) + 0.1
		var s2 := 1.0 + r.randf() * 1.4
		_put(group, NAT, "Rock_Medium_%d.gltf" % (1 + r.randi() % 3), Vector3(rx, ry, rz), r.randf() * TAU, Vector3(s2, s2, s2))
	_sign(cx, LAND_FRONT + 3.0, "Forest + green land\n" + str(zn["name"]))

# ---------------- wooden sign with the pack name ----------------

func _sign(x: float, z: float, text: String, big: float = 0.0) -> void:
	var lines := text.split("\n")
	var maxlen := 0
	for l in lines:
		maxlen = maxi(maxlen, l.length())
	var fs := 64.0 if big > 0.0 else 50.0
	var px := 0.0060 if big > 0.0 else 0.0048
	var char_w := fs * px * 0.56
	var bw := clampf(maxlen * char_w + 0.7, 2.4, 11.0)
	var bh := 0.45 + lines.size() * (fs * px * 1.45)
	var board_y := 2.0 + bh * 0.5
	group.add_child(W.box(0.2, board_y, 0.2, 0x6a4a2c, x, board_y * 0.5, z))
	group.add_child(W.box(bw, bh, 0.12, 0x8a5a32, x, board_y, z + 0.08))
	group.add_child(W.box(bw + 0.16, bh + 0.16, 0.08, 0x6a4a2c, x, board_y, z + 0.03))
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = int(fs)
	lbl.pixel_size = px
	lbl.outline_size = 14
	lbl.modulate = Color(1.0, 0.95, 0.82)
	lbl.outline_modulate = Color(0.12, 0.07, 0.03, 0.95)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.width = int((bw - 0.35) / px)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.position = Vector3(x, board_y, z + 0.16)
	group.add_child(lbl)
