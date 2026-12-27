class_name TwoStoreyHouse
extends StaticBody3D
# A larger two-storey villager home: ground floor (living room + compact bathroom),
# a real staircase, and an upper floor under the roof. Built in code from the same
# shared helpers as the small houses.
#
# Node layout (building structure is kept apart from furniture):
#   TwoStoreyHouse (StaticBody3D, all collision shapes)
#     Structure (Node3D)  walls, floors, ceiling slab, stairs, railings, roof, windows, trim
#     Furniture (Node3D)  one separate pivot per furniture object (VillageFurniture.*)
#     Door / BackDoor / BathDoor (reusable VillageDoor scenes)
#     Lantern lights (OmniLight3D, no shadows)
#
# The staircase has a smooth ramp collider with a matching visible wood ramp and tread
# strips, so the player (CharacterBody3D) walks up and down smoothly. The upper floor
# slab has a stairwell opening. The villager body capsule also fits the stairs, and
# the nav markers (stair base, stair top, landing, upstairs) let the path graph plan
# a route to the upper floor.

const DOOR_SCENE := preload("res://scenes/village/door.tscn")

@export var width := 10.0
@export var depth := 8.0
@export var wall_height := 6.4
@export var roof_height := 2.0
@export var door_width := 1.4
@export var door_height := 2.2
@export var back_door_width := 1.2
@export var back_door_height := 2.1
@export var wall_color := Color(0.90, 0.85, 0.74)
@export var roof_color := Color(0.45, 0.29, 0.23)
@export var trim_color := Color(0.34, 0.23, 0.14)
@export var stone_color := Color(0.56, 0.55, 0.52)
@export var floor_color := Color(0.50, 0.37, 0.24)
@export var with_chimney := true
@export var interior_lights_enabled := true

const WALL_T := 0.25
const BASE_H := 0.6
const BASE_T := 0.33
const ROOF_OVERHANG := 0.5
const ROOF_T := 0.16
const EAVE_DROP := 0.15
const GLASS := Color(0.24, 0.33, 0.42)
const FLOOR_TOP := 0.06
const SLAB_T := 0.2			# upper floor slab (also the ground floor ceiling)
const FLOOR2_TOP := 3.4		# top of the upper floor; 3.2 m clear under the slab, 3.0 m above
const STAIR_T := 0.2			# ramp collider thickness
const STAIR_W := 1.2
const STAIR_KEEP := 1.2		# distance from the back wall to the stair top
const STAIR_FRONT := 1.2		# distance from the front wall to the stair foot
const OPEN_PAD := 0.25		# stairwell opening extends this far left of the stairs
const OPEN_Z1 := 1.0			# front edge of the stairwell opening
const BATH_W := 2.0			# bathroom clear width  (x)
const BATH_D := 2.1			# bathroom clear depth  (z)
const PART_T := 0.12
const BATH_DOOR_W := 0.9
const BATH_DOOR_H := 2.0
const RAIL_H := 0.9

# Layout numbers, filled in _configure() from the exported sizes.
var hw := 5.0
var hd := 4.0
var ix := 4.875			# inner face of the side walls
var iz := 3.875			# inner face of the front / back walls
var stair_x0 := 3.675
var stair_cx := 4.275
var stair_bot_z := 2.975
var stair_top_z := -2.675
var open_x0 := 3.425
var bath_x := -2.8
var bath_z := -1.7
var bath_door_x := -3.55

var structure: Node3D
var furniture: Node3D
var furniture_items: Array[Node3D] = []
var door: VillageDoor
var back_door: VillageDoor
var bath_door: VillageDoor
var interior_lights: Array[OmniLight3D] = []

func _ready() -> void:
	_configure()
	structure = Node3D.new()
	structure.name = "Structure"
	add_child(structure)
	furniture = Node3D.new()
	furniture.name = "Furniture"
	add_child(furniture)
	_build_walls()
	_build_partitions()
	_build_floor_and_ceiling()
	_build_stairs()
	_build_trim()
	_build_roof()
	_build_doors()
	_build_furniture()
	_add_interior_lights()

func _configure() -> void:
	hw = width * 0.5
	hd = depth * 0.5
	ix = hw - WALL_T * 0.5
	iz = hd - WALL_T * 0.5
	stair_x0 = ix - STAIR_W
	stair_cx = ix - STAIR_W * 0.5
	stair_bot_z = iz - STAIR_FRONT
	stair_top_z = -iz + STAIR_KEEP
	open_x0 = stair_x0 - OPEN_PAD
	bath_x = -ix + BATH_W
	bath_z = -iz + BATH_D
	bath_door_x = (bath_x + -ix) * 0.5

# ---------- public helpers (markers, tests, furniture access) ----------

func door_outside() -> Vector3:
	return to_global(Vector3(0.0, 0.0, depth * 0.5 + WALL_T * 0.5 + 1.0))

func back_door_outside() -> Vector3:
	return to_global(Vector3(0.0, 0.0, -depth * 0.5 - WALL_T * 0.5 - 1.0))

func inside_center() -> Vector3:
	return to_global(Vector3(0.0, 0.0, 0.9))

func upstairs_center() -> Vector3:
	return to_global(Vector3(0.0, FLOOR2_TOP, 0.5))

func stair_front_point() -> Vector3:
	return to_global(Vector3(2.8, 0.0, stair_bot_z + 0.62))

func stair_base_point() -> Vector3:
	return to_global(Vector3(stair_cx, 0.0, stair_bot_z + 0.62))

func stair_top_point() -> Vector3:
	return to_global(Vector3(stair_cx, FLOOR2_TOP, stair_top_z))

func landing_point() -> Vector3:
	return to_global(Vector3(3.0, FLOOR2_TOP, -3.35))

func bathroom_center() -> Vector3:
	return to_global(Vector3((bath_x + -ix) * 0.5, 0.0, (bath_z + -iz) * 0.5))

func furniture_named(tag: String) -> Node3D:
	for f in furniture_items:
		if f != null and String(f.name) == tag:
			return f
	return null

# ---------- structure ----------

func _build_walls() -> void:
	var wood_h := wall_height - BASE_H
	var wood_cy := BASE_H + wood_h * 0.5
	# front wall (+Z): top door, sides and lintel
	var seg := (width - door_width) * 0.5
	if seg > 0.1:
		for s in [-1.0, 1.0]:
			var x: float = s * (door_width * 0.5 + seg * 0.5)
			VillageUtil.box(structure, Vector3(seg, wood_h, WALL_T), Vector3(x, wood_cy, hd), wall_color, true)
			VillageUtil.box(structure, Vector3(seg + 0.04, BASE_H, BASE_T), Vector3(x, BASE_H * 0.5, hd), stone_color, true)
	var lintel_h := wall_height - door_height
	if lintel_h > 0.05:
		VillageUtil.box(structure, Vector3(door_width, lintel_h, WALL_T), Vector3(0.0, door_height + lintel_h * 0.5, hd), wall_color, true)
	# back wall (-Z): back door
	seg = (width - back_door_width) * 0.5
	if seg > 0.1:
		for s in [-1.0, 1.0]:
			var bx: float = s * (back_door_width * 0.5 + seg * 0.5)
			VillageUtil.box(structure, Vector3(seg, wood_h, WALL_T), Vector3(bx, wood_cy, -hd), wall_color, true)
			VillageUtil.box(structure, Vector3(seg + 0.04, BASE_H, BASE_T), Vector3(bx, BASE_H * 0.5, -hd), stone_color, true)
	var back_lintel := wall_height - back_door_height
	if back_lintel > 0.05:
		VillageUtil.box(structure, Vector3(back_door_width, back_lintel, WALL_T), Vector3(0.0, back_door_height + back_lintel * 0.5, -hd), wall_color, true)
	# side walls (+X and -X), full height
	for s in [-1.0, 1.0]:
		VillageUtil.box(structure, Vector3(WALL_T, wood_h, depth), Vector3(s * hw, wood_cy, 0.0), wall_color, true)
		VillageUtil.box(structure, Vector3(BASE_T, BASE_H, depth + 0.04), Vector3(s * hw, BASE_H * 0.5, 0.0), stone_color, true)

func _build_partitions() -> void:
	# bathroom in the back-left corner: wall along X = bath_x and wall along Z = bath_z
	var wall_plaster := wall_color.lightened(0.06)
	var cz := (-iz + bath_z) * 0.5
	var len_z := bath_z + iz
	VillageUtil.box(structure, Vector3(PART_T, FLOOR2_TOP - SLAB_T, len_z), Vector3(bath_x, (FLOOR2_TOP - SLAB_T) * 0.5, cz), wall_plaster, true)
	# the Z partition has a door opening
	var zx0 := -ix
	var zx1 := bath_x + PART_T * 0.5
	var dx0 := bath_door_x - BATH_DOOR_W * 0.5
	var dx1 := bath_door_x + BATH_DOOR_W * 0.5
	var seg_l := dx0 - zx0
	if seg_l > 0.05:
		VillageUtil.box(structure, Vector3(seg_l, FLOOR2_TOP - SLAB_T, PART_T), Vector3(zx0 + seg_l * 0.5, (FLOOR2_TOP - SLAB_T) * 0.5, bath_z), wall_plaster, true)
	var seg_r := zx1 - dx1
	if seg_r > 0.05:
		VillageUtil.box(structure, Vector3(seg_r, FLOOR2_TOP - SLAB_T, PART_T), Vector3(dx1 + seg_r * 0.5, (FLOOR2_TOP - SLAB_T) * 0.5, bath_z), wall_plaster, true)
	var lintel := (FLOOR2_TOP - SLAB_T) - BATH_DOOR_H
	if lintel > 0.05:
		VillageUtil.box(structure, Vector3(BATH_DOOR_W, lintel, PART_T), Vector3(bath_door_x, BATH_DOOR_H + lintel * 0.5, bath_z), wall_plaster, true)
	# door frame (visual, around the opening)
	var out := PART_T * 0.5 + 0.025
	for s in [-1.0, 1.0]:
		VillageUtil.box(structure, Vector3(0.1, BATH_DOOR_H + 0.08, 0.07), Vector3(bath_door_x + s * (BATH_DOOR_W * 0.5 + 0.05), (BATH_DOOR_H + 0.08) * 0.5, bath_z + out), trim_color)
	VillageUtil.box(structure, Vector3(BATH_DOOR_W + 0.2, 0.1, 0.07), Vector3(bath_door_x, BATH_DOOR_H + 0.05, bath_z + out), trim_color)

func _build_floor_and_ceiling() -> void:
	# ground floor wood floor: visual only (the player walks on the terrain collider)
	var inside_w := width - WALL_T - 0.04
	var inside_d := depth - WALL_T - 0.04
	VillageUtil.box(structure, Vector3(inside_w, FLOOR_TOP, inside_d), Vector3(0.0, FLOOR_TOP * 0.5, 0.0), floor_color)
	# upper floor slab (= ground floor ceiling) with a stairwell opening. Solid.
	var slab_cy := FLOOR2_TOP - SLAB_T * 0.5
	var slab_col := floor_color.lightened(0.04)
	# main slab left of the opening
	VillageUtil.box(structure, Vector3(open_x0 + ix, SLAB_T, iz * 2.0), Vector3((open_x0 - ix) * 0.5, slab_cy, 0.0), slab_col, true)
	# strip right of the opening, in front
	VillageUtil.box(structure, Vector3(ix - open_x0, SLAB_T, iz - OPEN_Z1), Vector3((open_x0 + ix) * 0.5, slab_cy, (OPEN_Z1 + iz) * 0.5), slab_col, true)
	# back landing right of the opening
	VillageUtil.box(structure, Vector3(ix - open_x0, SLAB_T, stair_top_z + iz), Vector3((open_x0 + ix) * 0.5, slab_cy, (-iz + stair_top_z) * 0.5), slab_col, true)

func _build_stairs() -> void:
	var run := stair_bot_z - stair_top_z
	var rise := FLOOR2_TOP
	var ramp_len := sqrt(run * run + rise * rise)
	var angle := atan2(rise, run)
	var normal := Vector3(0.0, cos(angle), sin(angle))
	var deg := rad_to_deg(angle)
	var mid := Vector3(stair_cx, rise * 0.5, (stair_top_z + stair_bot_z) * 0.5)
	# smooth ramp collider + visible wood ramp (top surface runs from the ground to the upper floor)
	VillageUtil.box(structure, Vector3(STAIR_W, STAIR_T, ramp_len), mid - normal * (STAIR_T * 0.5), floor_color.lightened(0.08), true, Vector3(deg, 0.0, 0.0))
	# tread strips on the ramp surface (visual only, flush) so it reads as a staircase
	var steps := 16
	for i in range(1, steps):
		var f := float(i) / float(steps)
		var p := Vector3(stair_cx, f * rise, stair_bot_z + (stair_top_z - stair_bot_z) * f) + normal * 0.014
		VillageUtil.box(structure, Vector3(STAIR_W - 0.02, 0.028, 0.07), p, trim_color.lightened(0.12), false, Vector3(deg, 0.0, 0.0))
	# balustrade on the open (left) side of the stairs, following the slope. It is cut back
	# 0.35 m at the foot (up-slope) so its tilted end does not stick out into the floor in
	# front of the stairs (the villager body and the player walk past it freely).
	var bx := stair_x0 - 0.05
	var up_slope := Vector3(0.0, sin(angle), -cos(angle))
	var bal_len := ramp_len - 0.7
	var bal_base := mid + up_slope * 0.35 + Vector3(bx - stair_cx, 0.0, 0.0)
	VillageUtil.box(structure, Vector3(0.09, 0.9, bal_len), bal_base + normal * (0.9 * 0.5), wall_color.darkened(0.05), true, Vector3(deg, 0.0, 0.0))
	VillageUtil.box(structure, Vector3(0.16, 0.08, bal_len + 0.08), bal_base + normal * 0.94, trim_color, false, Vector3(deg, 0.0, 0.0))
	# newel post at the foot of the stairs (visual only; the balustrade starts at the ramp)
	VillageUtil.box(structure, Vector3(0.14, 1.0, 0.14), Vector3(bx, 0.5, stair_bot_z + 0.05), trim_color)
	# upper floor railings around the stairwell opening
	var rz_len := OPEN_Z1 - stair_top_z
	var rx := open_x0 - 0.04
	var rail_col := wall_color.darkened(0.05)
	VillageUtil.box(structure, Vector3(0.08, RAIL_H, rz_len), Vector3(rx, FLOOR2_TOP + RAIL_H * 0.5, (OPEN_Z1 + stair_top_z) * 0.5), rail_col, true)
	VillageUtil.box(structure, Vector3(0.15, 0.08, rz_len + 0.1), Vector3(rx, FLOOR2_TOP + RAIL_H + 0.04, (OPEN_Z1 + stair_top_z) * 0.5), trim_color)
	var fz_len := ix - open_x0
	var fz := OPEN_Z1 + 0.04
	VillageUtil.box(structure, Vector3(fz_len, RAIL_H, 0.08), Vector3((open_x0 + ix) * 0.5, FLOOR2_TOP + RAIL_H * 0.5, fz), rail_col, true)
	VillageUtil.box(structure, Vector3(fz_len + 0.1, 0.08, 0.15), Vector3((open_x0 + ix) * 0.5, FLOOR2_TOP + RAIL_H + 0.04, fz), trim_color)
	# railing posts (visual)
	for pz in [stair_top_z + 0.15, OPEN_Z1 - 0.1]:
		VillageUtil.box(structure, Vector3(0.17, RAIL_H + 0.02, 0.17), Vector3(rx, FLOOR2_TOP + RAIL_H * 0.5, pz), trim_color)
	VillageUtil.box(structure, Vector3(0.17, RAIL_H + 0.02, 0.17), Vector3(ix - 0.12, FLOOR2_TOP + RAIL_H * 0.5, fz), trim_color)

func _build_trim() -> void:
	var out := WALL_T * 0.5 + 0.03
	var beam_h := 0.14
	# corner posts (visual)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(structure, Vector3(0.24, wall_height, 0.24), Vector3(sx * hw, wall_height * 0.5, sz * hd), trim_color)
	# horizontal timber beams at floor band and roof line (visual)
	for y in [FLOOR2_TOP - 0.08, wall_height - 0.12]:
		VillageUtil.box(structure, Vector3(width + 0.28, beam_h, 0.07), Vector3(0.0, y, -hd - out), trim_color)
		VillageUtil.box(structure, Vector3(width + 0.28, beam_h, 0.07), Vector3(0.0, y, hd + out), trim_color)
		for s in [-1.0, 1.0]:
			VillageUtil.box(structure, Vector3(0.07, beam_h, depth + 0.28), Vector3(s * hw + s * out, y, 0.0), trim_color)
	# low beams split around the doorways (visual)
	var seg := (width - door_width) * 0.5
	if seg > 0.2:
		for s in [-1.0, 1.0]:
			var fx: float = s * (door_width * 0.5 + seg * 0.5)
			VillageUtil.box(structure, Vector3(seg + 0.1, beam_h, 0.07), Vector3(fx, 1.25, hd + out), trim_color)
	seg = (width - back_door_width) * 0.5
	if seg > 0.2:
		for s in [-1.0, 1.0]:
			var bx: float = s * (back_door_width * 0.5 + seg * 0.5)
			VillageUtil.box(structure, Vector3(seg + 0.1, beam_h, 0.07), Vector3(bx, 1.25, -hd - out), trim_color)
	for s in [-1.0, 1.0]:
		VillageUtil.box(structure, Vector3(0.07, beam_h, depth + 0.28), Vector3(s * hw + s * out, 1.25, 0.0), trim_color)
	# door frames (visual, openings stay clear) + step stones
	for s in [-1.0, 1.0]:
		VillageUtil.box(structure, Vector3(0.15, door_height + 0.1, 0.13), Vector3(s * (door_width * 0.5 + 0.075), (door_height + 0.1) * 0.5, hd + out), trim_color)
		VillageUtil.box(structure, Vector3(0.15, back_door_height + 0.1, 0.13), Vector3(s * (back_door_width * 0.5 + 0.075), (back_door_height + 0.1) * 0.5, -hd - out), trim_color)
	VillageUtil.box(structure, Vector3(door_width + 0.4, 0.16, 0.13), Vector3(0.0, door_height + 0.1, hd + out), trim_color)
	VillageUtil.box(structure, Vector3(back_door_width + 0.4, 0.16, 0.13), Vector3(0.0, back_door_height + 0.1, -hd - out), trim_color)
	VillageUtil.box(structure, Vector3(door_width + 0.5, 0.05, 0.7), Vector3(0.0, 0.025, hd + 0.45), stone_color)
	VillageUtil.box(structure, Vector3(back_door_width + 0.5, 0.05, 0.7), Vector3(0.0, 0.025, -hd - 0.45), stone_color)
	# windows on both floors (visual, in front of the wall collider)
	var g := 1.75
	var u := FLOOR2_TOP + 1.6
	_window(Vector3(-2.9, g, hd + out), Vector3(0.9, 0.9, 0.06))
	_window(Vector3(2.9, g, hd + out), Vector3(0.9, 0.9, 0.06))
	_window(Vector3(-3.6, g, -hd - out), Vector3(0.8, 0.8, 0.06))
	_window(Vector3(3.05, g, -hd - out), Vector3(0.8, 0.8, 0.06))
	for z in [-2.9, 0.6, 2.6]:
		_window(Vector3(-hw - out, g, z), Vector3(0.06, 0.8, 0.9))
	_window(Vector3(hw + out, g, 3.35), Vector3(0.06, 0.8, 0.9))
	for x in [-2.8, 2.8]:
		_window(Vector3(x, u, hd + out), Vector3(0.9, 0.9, 0.06))
		_window(Vector3(x, u, -hd - out), Vector3(0.9, 0.9, 0.06))
	for z in [-1.6, 1.9]:
		_window(Vector3(-hw - out, u, z), Vector3(0.06, 0.8, 0.9))
	for z in [-3.3, 2.4]:
		_window(Vector3(hw + out, u, z), Vector3(0.06, 0.8, 0.9))

func _window(pos: Vector3, size: Vector3) -> void:
	var along_x := size.x > size.z
	var fw := size.x + (0.16 if along_x else 0.0)
	var fh := size.y + 0.16
	var fd := size.z + (0.0 if along_x else 0.16)
	VillageUtil.box(structure, Vector3(fw, fh, 0.05 if along_x else fd), pos, trim_color)
	var pane_t := 0.075
	VillageUtil.box(structure, Vector3(size.x if along_x else pane_t, size.y, pane_t if along_x else size.z), pos, GLASS)
	var mull := Vector3(0.05, size.y, 0.095) if along_x else Vector3(0.095, size.y, 0.05)
	VillageUtil.box(structure, mull, pos, trim_color)

func _build_roof() -> void:
	var half_span := depth * 0.5 + ROOF_OVERHANG
	var top := wall_height + roof_height
	var bottom := wall_height - EAVE_DROP
	var rise := top - bottom
	var angle := atan2(rise, half_span)
	var slope_len := sqrt(half_span * half_span + rise * rise) + 0.12
	var roof_w := width + ROOF_OVERHANG * 1.8
	for s in [1.0, -1.0]:
		var mid := Vector3(0.0, (top + bottom) * 0.5 + ROOF_T * 0.5, s * half_span * 0.5)
		VillageUtil.box(structure, Vector3(roof_w, ROOF_T, slope_len), mid, roof_color, true, Vector3(s * rad_to_deg(angle), 0.0, 0.0))
	VillageUtil.box(structure, Vector3(roof_w + 0.08, 0.14, 0.24), Vector3(0.0, top + 0.05, 0.0), trim_color)
	for s in [-1.0, 1.0]:
		var prism := PrismMesh.new()
		prism.size = Vector3(depth, roof_height, 0.2)
		var mi := MeshInstance3D.new()
		mi.mesh = prism
		mi.rotation_degrees.y = 90.0
		mi.position = Vector3(s * (width * 0.5 - 0.04), wall_height + roof_height * 0.5, 0.0)
		mi.material_override = VillageUtil.mat(wall_color)
		structure.add_child(mi)
	if with_chimney:
		var cx := width * 0.24
		var cz := -depth * 0.2
		var surface := top - (absf(cz) / half_span) * rise
		var ch := 1.8
		var cy := surface - 0.35 + ch * 0.5
		VillageUtil.box(structure, Vector3(0.62, ch, 0.62), Vector3(cx, cy, cz), stone_color, true)
		VillageUtil.box(structure, Vector3(0.76, 0.14, 0.76), Vector3(cx, cy + ch * 0.5 + 0.05, cz), Color(0.40, 0.39, 0.38))

func _make_door(node_name: String, hinge: Vector3, leaf_w: float, leaf_h: float, closed_deg: float, open_deg: float) -> VillageDoor:
	var d := DOOR_SCENE.instantiate() as VillageDoor
	d.name = node_name
	d.leaf_width = leaf_w
	d.leaf_height = leaf_h
	d.closed_angle_deg = closed_deg
	d.open_angle_deg = open_deg
	d.wood_color = trim_color.lightened(0.14)
	d.wood_dark = trim_color
	# Set the position BEFORE add_child: an AnimatableBody3D with sync_to_physics keeps the
	# physics server position, so a position set after add_child is ignored. The door's own
	# _ready() sets the closed rotation from closed_angle_deg.
	d.position = hinge
	add_child(d)
	return d

func _build_doors() -> void:
	# front door (outside +Z, hinge left, opens into the house)
	door = _make_door("Door", Vector3(-(door_width - 0.04) * 0.5, 0.0, depth * 0.5 + 0.02), door_width - 0.04, door_height - 0.02, 0.0, 100.0)
	# back door (outside -Z, hinge right at 180 degrees, opens into the house)
	back_door = _make_door("BackDoor", Vector3((back_door_width - 0.04) * 0.5, 0.0, -depth * 0.5 - 0.02), back_door_width - 0.04, back_door_height - 0.02, 180.0, 100.0)
	# bathroom door hinge on the right edge, opens inward along the bathroom's right wall
	bath_door = _make_door("BathDoor", Vector3(bath_door_x + (BATH_DOOR_W - 0.04) * 0.5, 0.0, bath_z + 0.02), BATH_DOOR_W - 0.04, BATH_DOOR_H - 0.04, 180.0, -100.0)

# ---------- furniture (every item is its own reusable pivot under "Furniture") ----------

func _add_furniture(item: Node3D) -> Node3D:
	furniture_items.append(item)
	return item

func _build_furniture() -> void:
	var fy := FLOOR_TOP
	var fy2 := FLOOR2_TOP
	var lantern_y := 1.95
	var blanket_a := Color(0.50, 0.24, 0.20)
	var blanket_b := Color(0.26, 0.36, 0.50)
	# ---- ground floor: living room and kitchen ----
	_add_furniture(VillageFurniture.hearth(furniture, Vector3(2.0, fy, -iz + 0.56), 0.0))
	_add_furniture(VillageFurniture.table(furniture, Vector3(-1.8, fy, 1.1), 0.0, 2, 3, "Table"))
	_add_furniture(VillageFurniture.cabinet(furniture, Vector3(-ix + 0.25, fy, 1.4), 90.0, "Cabinet"))
	_add_furniture(VillageFurniture.rug(furniture, Vector3(0.1, 0.075, 0.55), 0.0, VillageFurniture.RUG_RED))
	_add_furniture(VillageFurniture.stool(furniture, Vector3(-4.35, fy, 3.25), 0.0, "Stool"))
	_add_furniture(VillageFurniture.sack(furniture, Vector3(3.05, fy, -3.55), 20.0))
	_add_furniture(VillageFurniture.woodpile(furniture, Vector3(-0.95, fy, -iz + 0.26), 0.0))
	_add_furniture(VillageFurniture.lantern(furniture, Vector3(-ix, lantern_y, 0.9), 90.0, "LanternGround"))
	_add_furniture(VillageFurniture.herbs(furniture, Vector3(-0.4, 1.85, -iz + 0.24), 0.0))
	# bathroom objects (independent reusable items)
	_add_furniture(VillageFurniture.shower(furniture, Vector3(-ix + 0.46, fy, -iz + 0.46), 0.0))
	_add_furniture(VillageFurniture.toilet(furniture, Vector3(-ix + 0.37, fy, -2.25), 90.0))
	_add_furniture(VillageFurniture.sink(furniture, Vector3(bath_x - 0.30, fy, -3.15), -90.0))
	# ---- upper floor: two sleeping corners and a small sitting corner ----
	_add_furniture(VillageFurniture.bed(furniture, Vector3(-ix + 0.56, fy2, -1.1), 0.0, blanket_a, "BedA"))
	_add_furniture(VillageFurniture.bed(furniture, Vector3(-ix + 0.56, fy2, 2.5), 0.0, blanket_b, "BedB"))
	_add_furniture(VillageFurniture.wardrobe(furniture, Vector3(-ix + 0.32, fy2, 0.7), 90.0))
	_add_furniture(VillageFurniture.table(furniture, Vector3(0.7, fy2, 2.4), 0.0, 2, 9, "TableUp"))
	_add_furniture(VillageFurniture.rug(furniture, Vector3(-0.4, fy2 + 0.015, 0.5), 0.0, VillageFurniture.RUG_BLUE, "RugUp"))
	_add_furniture(VillageFurniture.shelf(furniture, Vector3(-2.6, fy2 + 1.85, -iz), 0.0, 27))
	_add_furniture(VillageFurniture.lantern(furniture, Vector3(-ix, fy2 + lantern_y, 0.3), 90.0, "LanternUp"))
	_add_furniture(VillageFurniture.lantern(furniture, Vector3(0.0, fy2 + lantern_y, -iz), 0.0, "LanternUpBack"))

func _add_interior_lights() -> void:
	if not interior_lights_enabled:
		return
	var spots: Array[Vector3] = [
		Vector3(-1.2, 1.95, 0.4),
		Vector3(2.2, 1.95, -2.2),
		Vector3(-1.2, FLOOR2_TOP + 1.95, 0.6),
		Vector3(0.6, FLOOR2_TOP + 1.95, -1.2),
	]
	for i in spots.size():
		var l := OmniLight3D.new()
		l.name = "LanternLight_%d" % (i + 1)
		l.light_color = Color(1.0, 0.76, 0.46)
		l.light_energy = 0.85
		l.omni_range = 4.6
		l.omni_attenuation = 1.5
		l.shadow_enabled = false
		l.light_specular = 0.15
		l.position = spots[i]
		add_child(l)
		interior_lights.append(l)
