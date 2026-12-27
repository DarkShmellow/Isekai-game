class_name VillageFurniture
extends RefCounted
# Shared low-poly furniture builders for house and workshop interiors.
# Each builder makes a small pivot at a local position and yaw, then adds meshes.
# Big items get ONE simple collider each (exact outer box, or a cylinder for round
# items). Small decorations have no collision, so they are cheap and never block
# the player or future NPCs. Colours are shared through VillageUtil.mat().

const WOOD := Color(0.42, 0.29, 0.18)
const WOOD_LIGHT := Color(0.58, 0.44, 0.28)
const WOOD_DARK := Color(0.31, 0.21, 0.13)
const IRON := Color(0.20, 0.21, 0.23)
const IRON_LIGHT := Color(0.46, 0.48, 0.51)
const COPPER := Color(0.72, 0.45, 0.22)
const LINEN := Color(0.86, 0.82, 0.72)
const STONE := Color(0.52, 0.51, 0.48)
const EMBER := Color(1.0, 0.45, 0.12)
const FLAME := Color(1.0, 0.72, 0.28)
const CLAY := Color(0.62, 0.38, 0.26)
const GLASS := Color(0.30, 0.42, 0.50)
const HERB := Color(0.42, 0.50, 0.26)
const SACK := Color(0.74, 0.64, 0.44)
const COAL := Color(0.12, 0.12, 0.13)
const GOLD_COLOR := Color(0.80, 0.63, 0.26)
const RUG_RED := Color(0.55, 0.20, 0.17)
const RUG_BLUE := Color(0.22, 0.33, 0.50)
const RUG_GREEN := Color(0.26, 0.40, 0.28)

static func _pivot(parent: Node3D, pos: Vector3, yaw_deg: float, pivot_name: String) -> Node3D:
	var p := Node3D.new()
	p.name = pivot_name
	parent.add_child(p)
	p.position = pos
	p.rotation_degrees.y = yaw_deg
	return p

# Bed: footprint 1.05 x 2.0, head at local -Z.
static func bed(parent: Node3D, pos: Vector3, yaw_deg: float, blanket: Color = Color(0.50, 0.24, 0.20), tag: String = "Bed") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(1.05, 0.3, 2.0), Vector3(0.0, 0.15, 0.0), WOOD_DARK)
	VillageUtil.box(p, Vector3(1.12, 0.72, 0.09), Vector3(0.0, 0.56, -1.0), WOOD)
	VillageUtil.box(p, Vector3(1.05, 0.1, 0.09), Vector3(0.0, 0.36, 1.0), WOOD)
	VillageUtil.box(p, Vector3(0.98, 0.16, 1.9), Vector3(0.0, 0.4, 0.0), LINEN)
	VillageUtil.box(p, Vector3(0.62, 0.1, 0.32), Vector3(0.0, 0.52, -0.72), Color(0.93, 0.91, 0.85))
	VillageUtil.box(p, Vector3(1.0, 0.09, 1.12), Vector3(0.0, 0.5, 0.36), blanket)
	VillageUtil.collider_box(p, Vector3(1.05, 0.58, 2.0), Vector3(0.0, 0.29, 0.0))
	return p

static func _chair_parts(p: Node3D) -> void:
	VillageUtil.box(p, Vector3(0.42, 0.05, 0.42), Vector3(0.0, 0.45, 0.0), WOOD_LIGHT)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(p, Vector3(0.05, 0.45, 0.05), Vector3(sx * 0.17, 0.225, sz * 0.17), WOOD)
	for sx in [-1.0, 1.0]:
		VillageUtil.box(p, Vector3(0.05, 0.44, 0.05), Vector3(sx * 0.17, 0.69, -0.185), WOOD)
	VillageUtil.box(p, Vector3(0.42, 0.2, 0.05), Vector3(0.0, 0.79, -0.185), WOOD_LIGHT)
	VillageUtil.collider_box(p, Vector3(0.44, 0.9, 0.44), Vector3(0.0, 0.45, 0.0))

# Chair: front is +Z, back rest at -Z.
static func chair(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Chair") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	_chair_parts(p)
	return p

# Table with 1, 2 or 4 chairs and some table items. Footprint 1.3 x 0.78 (plus chairs).
static func table(parent: Node3D, pos: Vector3, yaw_deg: float, chairs: int = 2, seed: int = 0, tag: String = "Table") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	var top := 0.78
	VillageUtil.box(p, Vector3(1.3, 0.08, 0.78), Vector3(0.0, top - 0.04, 0.0), WOOD_LIGHT)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(p, Vector3(0.1, 0.74, 0.1), Vector3(sx * 0.55, 0.37, sz * 0.3), WOOD)
	VillageUtil.collider_box(p, Vector3(1.3, 0.84, 0.78), Vector3(0.0, 0.42, 0.0))
	if chairs == 1:
		_chair_parts(_pivot(p, Vector3(0.0, 0.0, 0.62), 180.0, "ChairA"))
	elif chairs == 2:
		_chair_parts(_pivot(p, Vector3(0.0, 0.0, 0.62), 180.0, "ChairA"))
		_chair_parts(_pivot(p, Vector3(0.0, 0.0, -0.62), 0.0, "ChairB"))
	elif chairs >= 4:
		for sx in [-0.32, 0.32]:
			_chair_parts(_pivot(p, Vector3(sx, 0.0, 0.62), 180.0, "ChairA"))
			_chair_parts(_pivot(p, Vector3(sx, 0.0, -0.62), 0.0, "ChairB"))
	# items on the table top (visual)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101 + seed
	VillageUtil.cyl(p, 0.14, 0.025, Vector3(-0.28 + rng.randf_range(-0.05, 0.05), top + 0.012, 0.08), LINEN, false, Vector3.ZERO, -1.0, 0.0, 10)
	VillageUtil.cyl(p, 0.05, 0.12, Vector3(0.36, top + 0.06, 0.14), CLAY, false, Vector3.ZERO, -1.0, 0.0, 7)
	if seed % 2 == 0:
		VillageUtil.box(p, Vector3(0.28, 0.11, 0.16), Vector3(-0.02, top + 0.055, -0.14), Color(0.78, 0.58, 0.32))
	else:
		VillageUtil.cyl(p, 0.1, 0.08, Vector3(-0.02, top + 0.04, -0.14), WOOD_LIGHT, false, Vector3.ZERO, 0.13, 0.0, 8)
	# candle (visual, small glow)
	VillageUtil.cyl(p, 0.03, 0.14, Vector3(0.22, top + 0.07, -0.2), Color(0.94, 0.90, 0.78), false, Vector3.ZERO, -1.0, 0.0, 6)
	VillageUtil.cyl(p, 0.022, 0.045, Vector3(0.22, top + 0.16, -0.2), FLAME, false, Vector3.ZERO, 0.0, 1.6, 6)
	return p

# Tall storage cabinet: footprint 0.95 x 0.46, front is +Z.
static func cabinet(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Cabinet") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(0.95, 1.75, 0.46), Vector3(0.0, 0.875, 0.0), WOOD)
	VillageUtil.box(p, Vector3(1.02, 0.07, 0.52), Vector3(0.0, 1.78, 0.0), WOOD_DARK)
	for s in [-1.0, 1.0]:
		VillageUtil.box(p, Vector3(0.41, 1.35, 0.04), Vector3(s * 0.225, 0.92, 0.24), WOOD_LIGHT)
		VillageUtil.cyl(p, 0.03, 0.05, Vector3(s * 0.06, 0.96, 0.275), IRON, false, Vector3(90.0, 0.0, 0.0), -1.0, 0.0, 6)
	VillageUtil.box(p, Vector3(0.41, 0.42, 0.04), Vector3(0.0, 0.42, 0.24), WOOD_LIGHT)
	VillageUtil.collider_box(p, Vector3(0.95, 1.82, 0.46), Vector3(0.0, 0.91, 0.0))
	return p

# Wall shelf at y = pos.y, sticking out along local +Z from the wall. Decorations only.
static func shelf(parent: Node3D, pos: Vector3, yaw_deg: float, seed: int = 0, tag: String = "Shelf") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(1.1, 0.05, 0.26), Vector3(0.0, 0.0, 0.13), WOOD_LIGHT)
	for s in [-1.0, 1.0]:
		VillageUtil.box(p, Vector3(0.05, 0.22, 0.2), Vector3(s * 0.42, -0.12, 0.1), WOOD_DARK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 211 + seed
	var top := 0.035
	# jars and a folded cloth
	var jar_cols: Array[Color] = [CLAY, Color(0.34, 0.48, 0.40), Color(0.62, 0.52, 0.32)]
	for i in 2:
		var jx := -0.34 + i * 0.3 + rng.randf_range(-0.03, 0.03)
		var jh := rng.randf_range(0.16, 0.26)
		VillageUtil.cyl(p, 0.07, jh, Vector3(jx, top + jh * 0.5, 0.14), jar_cols[(i + seed) % 3], false, Vector3.ZERO, -1.0, 0.0, 7)
	VillageUtil.cyl(p, 0.1, 0.07, Vector3(0.4, top + 0.035, 0.13), LINEN, false, Vector3.ZERO, -1.0, 0.0, 8)
	# a few books on the other side
	for i in 3:
		VillageUtil.box(p, Vector3(0.05, 0.2, 0.15), Vector3(-0.52 + i * 0.06, top + 0.1, 0.13), [Color(0.48, 0.24, 0.18), Color(0.24, 0.34, 0.46), Color(0.36, 0.42, 0.24)][(i + seed) % 3])
	return p

# Hanging herbs: a small bundle near a wall or under a shelf (visual).
static func herbs(parent: Node3D, pos: Vector3, yaw_deg: float = 0.0, tag: String = "Herbs") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(0.3, 0.03, 0.03), Vector3(0.0, 0.0, 0.0), WOOD_DARK)
	for i in 2:
		VillageUtil.cyl(p, 0.035, 0.26, Vector3(-0.06 + i * 0.12, -0.15, 0.0), HERB.darkened(0.05 * i), false, Vector3.ZERO, 0.012, 0.0, 5)
	return p

# Stone cooking hearth with fire glow and a cauldron: footprint 1.35 x 0.8, front +Z.
static func hearth(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Hearth") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(1.35, 0.9, 0.8), Vector3(0.0, 0.45, 0.0), STONE, true)
	VillageUtil.box(p, Vector3(1.45, 0.12, 0.9), Vector3(0.0, 0.94, 0.0), STONE.lightened(0.1))
	VillageUtil.box(p, Vector3(0.86, 0.5, 0.06), Vector3(0.0, 0.44, 0.41), Color(0.10, 0.09, 0.08))
	VillageUtil.box(p, Vector3(0.7, 0.12, 0.05), Vector3(0.0, 0.27, 0.43), EMBER, false, Vector3.ZERO, 1.6)
	VillageUtil.box(p, Vector3(0.34, 0.16, 0.05), Vector3(0.0, 0.34, 0.44), FLAME, false, Vector3.ZERO, 1.8)
	# iron cauldron and a small kettle on the top slab
	VillageUtil.cyl(p, 0.24, 0.28, Vector3(0.28, 1.14, 0.02), IRON, false, Vector3.ZERO, -1.0, 0.0, 10)
	VillageUtil.cyl(p, 0.13, 0.18, Vector3(-0.32, 1.1, 0.04), COPPER.darkened(0.2), false, Vector3.ZERO, -1.0, 0.0, 8)
	# firewood beside the hearth (visual)
	for i in 2:
		VillageUtil.cyl(p, 0.07, 0.62, Vector3(-0.44 + i * 0.02, 0.08 + i * 0.13, 0.55), WOOD, false, Vector3(0.0, 0.0, 90.0), -1.0, 0.0, 6)
	return p

# Wooden log pile against a wall (visual, low). Logs lie along local X.
static func woodpile(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Woodpile") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	for row in 2:
		var n := 3 - row
		for i in n:
			var x := -0.3 + (i + row * 0.5) * 0.24
			VillageUtil.cyl(p, 0.1, 0.85, Vector3(x, 0.1 + row * 0.17, 0.0), WOOD.darkened(0.05 * (i % 2)), false, Vector3(0.0, 0.0, 90.0), -1.0, 0.0, 6)
	return p

# Rug on the floor (visual only, no collision).
static func rug(parent: Node3D, pos: Vector3, yaw_deg: float, color: Color, tag: String = "Rug") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(1.7, 0.016, 1.1), Vector3(0.0, 0.008, 0.0), color)
	VillageUtil.box(p, Vector3(1.5, 0.012, 0.9), Vector3(0.0, 0.019, 0.0), color.lightened(0.16))
	return p

# Wall lantern: bracket at wall face, glowing pane (emissive, no extra light for phones).
static func lantern(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Lantern") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(0.06, 0.06, 0.34), Vector3(0.0, 0.1, 0.17), IRON)
	VillageUtil.box(p, Vector3(0.03, 0.1, 0.03), Vector3(0.0, 0.02, 0.31), IRON)
	VillageUtil.box(p, Vector3(0.2, 0.05, 0.2), Vector3(0.0, -0.04, 0.31), IRON)
	VillageUtil.box(p, Vector3(0.13, 0.2, 0.13), Vector3(0.0, -0.15, 0.31), FLAME, false, Vector3.ZERO, 1.8)
	VillageUtil.box(p, Vector3(0.18, 0.04, 0.18), Vector3(0.0, -0.26, 0.31), IRON)
	return p

# Small wooden crate with wall boards. Footprint = size.
static func crate(parent: Node3D, pos: Vector3, yaw_deg: float, size: float = 0.58, tag: String = "Crate") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	var h := size * 0.88
	VillageUtil.box(p, Vector3(size, h, size), Vector3(0.0, h * 0.5, 0.0), WOOD, true)
	VillageUtil.box(p, Vector3(size + 0.04, 0.07, size + 0.04), Vector3(0.0, h - 0.035, 0.0), WOOD_DARK)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(p, Vector3(0.07, h, 0.07), Vector3(sx * (size * 0.5 - 0.02), h * 0.5, sz * (size * 0.5 - 0.02)), WOOD_DARK)
	VillageUtil.box(p, Vector3(size * 0.8, 0.05, 0.03), Vector3(0.0, h * 0.5, size * 0.5 + 0.01), WOOD_DARK)
	return p

# Sack (grain, flour). Small box collider.
static func sack(parent: Node3D, pos: Vector3, yaw_deg: float, scale: float = 1.0, tag: String = "Sack") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(0.46, 0.42, 0.38) * scale, Vector3(0.0, 0.21 * scale, 0.0), SACK, true)
	VillageUtil.cyl(p, 0.11 * scale, 0.14 * scale, Vector3(0.0, 0.48 * scale, 0.0), SACK.darkened(0.12), false, Vector3.ZERO, 0.07 * scale, 0.0, 6)
	return p

# Three-legged wooden stool. Cylinder collider.
static func stool(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Stool") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.cyl(p, 0.2, 0.06, Vector3(0.0, 0.45, 0.0), WOOD_LIGHT, false, Vector3.ZERO, -1.0, 0.0, 8)
	for i in 3:
		var a := TAU * float(i) / 3.0
		VillageUtil.box(p, Vector3(0.05, 0.44, 0.05), Vector3(cos(a) * 0.14, 0.22, sin(a) * 0.14), WOOD)
	VillageUtil.collider_cylinder(p, 0.2, 0.48, Vector3(0.0, 0.24, 0.0))
	return p

# Indoor barrel (same look as the village barrel, with cylinder collider).
static func barrel(parent: Node3D, pos: Vector3, tag: String = "Barrel") -> Node3D:
	var p := _pivot(parent, pos, 0.0, tag)
	VillageUtil.cyl(p, 0.3, 0.8, Vector3(0.0, 0.4, 0.0), WOOD, true, Vector3.ZERO, -1.0, 0.0, 10)
	VillageUtil.cyl(p, 0.315, 0.06, Vector3(0.0, 0.19, 0.0), IRON, false, Vector3.ZERO, -1.0, 0.0, 10)
	VillageUtil.cyl(p, 0.315, 0.06, Vector3(0.0, 0.61, 0.0), IRON, false, Vector3.ZERO, -1.0, 0.0, 10)
	return p

# Wall weapon rack with swords and an axe (visual, mounted on a wall; +Z = into room).
static func weapon_rack_wall(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "WeaponRack") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(1.8, 0.1, 0.06), Vector3(0.0, 0.0, 0.03), WOOD_DARK)
	for s in [-1.0, 1.0]:
		VillageUtil.box(p, Vector3(0.08, 0.08, 0.09), Vector3(s * 0.55, 0.05, 0.07), IRON)
		for i in 2:
			VillageUtil.box(p, Vector3(0.06, 0.06, 0.1), Vector3(s * 0.55 + (i - 0.5) * 0.95, 0.05, 0.08), IRON)
	# two swords
	for sx in [-0.82, -0.08]:
		VillageUtil.box(p, Vector3(0.07, 0.92, 0.025), Vector3(sx, -0.46, 0.09), IRON_LIGHT)
		VillageUtil.box(p, Vector3(0.24, 0.05, 0.04), Vector3(sx, 0.02, 0.1), COPPER)
		VillageUtil.box(p, Vector3(0.04, 0.2, 0.04), Vector3(sx, 0.14, 0.1), WOOD)
	# battle axe
	VillageUtil.box(p, Vector3(0.05, 1.05, 0.05), Vector3(0.42, -0.47, 0.09), WOOD)
	VillageUtil.box(p, Vector3(0.3, 0.24, 0.05), Vector3(0.44, -0.88, 0.09), IRON_LIGHT)
	# spear
	VillageUtil.box(p, Vector3(0.04, 1.3, 0.04), Vector3(0.78, -0.55, 0.09), WOOD)
	VillageUtil.box(p, Vector3(0.08, 0.2, 0.04), Vector3(0.78, -1.22, 0.09), IRON_LIGHT)
	return p

# Floor weapon rack: base, two posts, two swords and two spears. One box collider.
static func weapon_rack_floor(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "WeaponRack") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(1.0, 0.12, 0.4), Vector3(0.0, 0.06, 0.0), WOOD_DARK)
	for s in [-1.0, 1.0]:
		VillageUtil.box(p, Vector3(0.08, 1.5, 0.08), Vector3(s * 0.46, 0.75, -0.14), WOOD)
	VillageUtil.box(p, Vector3(0.94, 0.08, 0.08), Vector3(0.0, 1.42, -0.14), WOOD)
	for sx in [-0.3, -0.1]:
		VillageUtil.box(p, Vector3(0.06, 0.95, 0.025), Vector3(sx, 0.72, 0.1), IRON_LIGHT)
		VillageUtil.box(p, Vector3(0.22, 0.05, 0.04), Vector3(sx, 1.24, 0.11), COPPER)
		VillageUtil.box(p, Vector3(0.04, 0.2, 0.04), Vector3(sx, 1.36, 0.11), WOOD)
	for sx in [0.18, 0.36]:
		VillageUtil.box(p, Vector3(0.04, 1.28, 0.04), Vector3(sx, 0.78, 0.1), WOOD)
		VillageUtil.box(p, Vector3(0.08, 0.2, 0.04), Vector3(sx, 1.5, 0.1), IRON_LIGHT)
	VillageUtil.collider_box(p, Vector3(1.0, 1.55, 0.36), Vector3(0.0, 0.78, 0.0))
	return p

# Wall tool board with hammer, tongs and chisel (visual, +Z = into room).
static func tool_board(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "ToolBoard") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(1.15, 0.09, 0.05), Vector3(0.0, 0.0, 0.03), WOOD_DARK)
	for sx in [-0.4, 0.0, 0.4]:
		VillageUtil.box(p, Vector3(0.05, 0.07, 0.09), Vector3(sx, 0.03, 0.07), IRON)
	# hammer
	VillageUtil.box(p, Vector3(0.045, 0.5, 0.045), Vector3(-0.4, -0.25, 0.08), WOOD)
	VillageUtil.box(p, Vector3(0.22, 0.11, 0.07), Vector3(-0.4, 0.01, 0.08), IRON)
	# tongs
	for s in [-1.0, 1.0]:
		VillageUtil.box(p, Vector3(0.035, 0.52, 0.035), Vector3(s * 0.045, -0.26, 0.08), IRON, false, Vector3(0.0, 0.0, s * 4.0))
	# chisel and file
	VillageUtil.box(p, Vector3(0.07, 0.36, 0.04), Vector3(0.4, -0.18, 0.08), IRON_LIGHT)
	VillageUtil.box(p, Vector3(0.06, 0.3, 0.05), Vector3(0.3, -0.15, 0.08), WOOD)
	return p

# Ingot stack (visual). Can sit on a shelf/workbench or on the floor.
static func ingot_stack(parent: Node3D, pos: Vector3, yaw_deg: float, metal: Color = IRON_LIGHT, tag: String = "Ingots") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	for i in 3:
		VillageUtil.box(p, Vector3(0.36, 0.075, 0.14), Vector3(-0.38 + i * 0.38, 0.04, 0.0), metal)
	for i in 2:
		VillageUtil.box(p, Vector3(0.36, 0.075, 0.14), Vector3(-0.19 + i * 0.38, 0.115, 0.0), metal.lightened(0.08))
	VillageUtil.box(p, Vector3(0.36, 0.075, 0.14), Vector3(0.0, 0.19, 0.0), metal)
	return p

# Wall shelf for materials: board with ingots, tongs and coils (visual).
static func material_shelf(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "MaterialShelf") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(1.35, 0.06, 0.3), Vector3(0.0, 0.0, 0.15), WOOD_LIGHT)
	for s in [-1.0, 1.0]:
		VillageUtil.box(p, Vector3(0.06, 0.26, 0.24), Vector3(s * 0.52, -0.14, 0.12), WOOD_DARK)
	VillageUtil.box(p, Vector3(0.34, 0.075, 0.14), Vector3(-0.38, 0.07, 0.15), IRON_LIGHT)
	VillageUtil.box(p, Vector3(0.34, 0.075, 0.14), Vector3(-0.38, 0.145, 0.15), IRON)
	VillageUtil.box(p, Vector3(0.34, 0.075, 0.14), Vector3(0.3, 0.07, 0.15), COPPER)
	VillageUtil.box(p, Vector3(0.34, 0.075, 0.14), Vector3(0.3, 0.145, 0.15), GOLD_COLOR)
	VillageUtil.box(p, Vector3(0.3, 0.22, 0.12), Vector3(0.02, 0.14, 0.15), WOOD_DARK)
	return p

# Coal pile on the floor next to a forge (visual, low).
static func coal_pile(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Coal") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	var spots: Array[Vector3] = [Vector3(0.0, 0.08, 0.0), Vector3(0.28, 0.07, 0.08), Vector3(-0.26, 0.07, 0.05), Vector3(0.1, 0.1, -0.2), Vector3(0.06, 0.22, 0.02)]
	var sizes: Array[Vector3] = [Vector3(0.42, 0.16, 0.36), Vector3(0.32, 0.14, 0.3), Vector3(0.34, 0.14, 0.3), Vector3(0.32, 0.14, 0.28), Vector3(0.3, 0.16, 0.26)]
	for i in spots.size():
		VillageUtil.box(p, sizes[i], spots[i], COAL.lightened(0.04 * (i % 3)), false, Vector3(0.0, 20.0 * i, 0.0))
	return p

# Wardrobe: tall clothes cupboard, footprint 1.1 x 0.6, front is +Z.
static func wardrobe(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Wardrobe") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(1.1, 1.95, 0.6), Vector3(0.0, 0.975, 0.0), WOOD)
	VillageUtil.box(p, Vector3(1.18, 0.08, 0.68), Vector3(0.0, 1.99, 0.0), WOOD_DARK)
	VillageUtil.box(p, Vector3(1.16, 0.1, 0.66), Vector3(0.0, 0.05, 0.0), WOOD_DARK)
	for s in [-1.0, 1.0]:
		VillageUtil.box(p, Vector3(0.5, 1.62, 0.04), Vector3(s * 0.265, 1.06, 0.31), WOOD_LIGHT)
		VillageUtil.box(p, Vector3(0.04, 0.16, 0.05), Vector3(s * 0.075, 1.06, 0.34), IRON)
		VillageUtil.box(p, Vector3(0.44, 0.3, 0.035), Vector3(s * 0.265, 0.32, 0.31), WOOD)
	VillageUtil.collider_box(p, Vector3(1.1, 2.03, 0.6), Vector3(0.0, 1.015, 0.0))
	return p

# Compact shower: tray, two wall panels (back -Z, left -X) and a curtain rail. 0.9 x 0.9.
static func shower(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Shower") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(0.9, 0.14, 0.9), Vector3(0.0, 0.07, 0.0), STONE, true)
	VillageUtil.box(p, Vector3(0.88, 0.04, 0.88), Vector3(0.0, 0.15, 0.0), LINEN)
	VillageUtil.box(p, Vector3(0.9, 2.0, 0.06), Vector3(0.0, 1.0, -0.42), CLAY, true)
	VillageUtil.box(p, Vector3(0.06, 2.0, 0.9), Vector3(-0.42, 1.0, 0.0), CLAY, true)
	VillageUtil.box(p, Vector3(0.9, 0.07, 0.07), Vector3(0.0, 1.98, 0.43), IRON)
	VillageUtil.box(p, Vector3(0.04, 1.2, 0.03), Vector3(0.18, 1.36, 0.43), LINEN)
	VillageUtil.box(p, Vector3(0.04, 0.22, 0.04), Vector3(0.0, 1.86, -0.34), IRON)
	VillageUtil.cyl(p, 0.11, 0.04, Vector3(0.0, 1.74, -0.24), IRON_LIGHT, false, Vector3(35.0, 0.0, 0.0), -1.0, 0.0, 8)
	VillageUtil.box(p, Vector3(0.07, 0.07, 0.08), Vector3(-0.32, 1.05, -0.36), IRON)
	return p

# Toilet: tank at the back (-Z), bowl and lid toward +Z. Footprint 0.42 x 0.62.
static func toilet(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Toilet") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(0.34, 0.36, 0.44), Vector3(0.0, 0.18, 0.04), LINEN)
	VillageUtil.box(p, Vector3(0.4, 0.5, 0.18), Vector3(0.0, 0.55, -0.23), LINEN)
	VillageUtil.box(p, Vector3(0.44, 0.06, 0.22), Vector3(0.0, 0.83, -0.23), STONE.lightened(0.1))
	VillageUtil.cyl(p, 0.2, 0.1, Vector3(0.0, 0.41, 0.09), LINEN, false, Vector3.ZERO, 0.16, 0.0, 10)
	VillageUtil.cyl(p, 0.19, 0.05, Vector3(0.0, 0.48, 0.09), WOOD_LIGHT, false, Vector3.ZERO, 0.19, 0.0, 10)
	VillageUtil.box(p, Vector3(0.05, 0.08, 0.14), Vector3(0.17, 0.72, -0.23), IRON)
	VillageUtil.collider_box(p, Vector3(0.44, 0.78, 0.62), Vector3(0.0, 0.39, 0.0))
	return p

# Small wall sink: pedestal, basin, tap and a small mirror. Footprint 0.6 x 0.44, back is -Z.
static func sink(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Sink") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(0.16, 0.72, 0.16), Vector3(0.0, 0.36, -0.04), STONE)
	VillageUtil.box(p, Vector3(0.6, 0.14, 0.44), Vector3(0.0, 0.78, 0.0), LINEN)
	VillageUtil.box(p, Vector3(0.46, 0.05, 0.3), Vector3(0.0, 0.85, 0.02), STONE.lightened(0.15))
	VillageUtil.box(p, Vector3(0.05, 0.16, 0.05), Vector3(0.0, 0.91, -0.17), IRON)
	VillageUtil.box(p, Vector3(0.05, 0.04, 0.14), Vector3(0.0, 0.98, -0.11), IRON)
	VillageUtil.box(p, Vector3(0.4, 0.5, 0.03), Vector3(0.0, 1.36, -0.21), GLASS)
	VillageUtil.box(p, Vector3(0.46, 0.05, 0.05), Vector3(0.0, 1.63, -0.21), WOOD)
	VillageUtil.collider_box(p, Vector3(0.6, 0.9, 0.44), Vector3(0.0, 0.45, 0.0))
	return p

# Anvil on a block (reusable for workshops).
static func anvil(parent: Node3D, pos: Vector3, yaw_deg: float, tag: String = "Anvil") -> Node3D:
	var p := _pivot(parent, pos, yaw_deg, tag)
	VillageUtil.box(p, Vector3(0.5, 0.45, 0.45), Vector3(0.0, 0.225, 0.0), WOOD_DARK)
	VillageUtil.box(p, Vector3(0.95, 0.2, 0.42), Vector3(-0.05, 0.55, 0.0), IRON_LIGHT)
	VillageUtil.cyl(p, 0.08, 0.32, Vector3(-0.62, 0.57, 0.0), IRON_LIGHT, false, Vector3(0.0, 0.0, 90.0), 0.02, 0.0, 6)
	VillageUtil.collider_box(p, Vector3(0.95, 0.65, 0.45), Vector3(-0.05, 0.325, 0.0))
	return p
