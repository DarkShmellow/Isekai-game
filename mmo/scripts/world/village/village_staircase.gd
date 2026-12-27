class_name VillageStaircase
extends StaticBody3D
# Independent reusable staircase with its own collision. It is a separate scene and
# body, so a building (or any other place) can add, move or remove it without touching
# the permanent structure.
#
# Origin = centre of the foot of the stairs, on the floor. The ramp goes up toward
# local -Z: the top edge is at local (0, rise, -run). Width is along local X.
#
# The stairs are walked as one smooth ramp (a tilted box collider with a matching wood
# ramp and tread strips on top). Individual real steps are NOT simulated here.
# Optional guard railings sit around the stairwell opening in the floor above:
#   left side   x = -(width/2 + opening_pad + 0.04)
#   front side  z = -run + opening_len
#   right side  the upper floor edge at x = +width/2
#   back side   the wall / slab edge at z = -run

const STAIR_T := 0.2		# ramp collider thickness
const RAIL_H := 0.9			# guard railing height above the upper floor
const BALUSTRADE_H := 0.9
const BALUSTRADE_CUT := 0.35	# balustrade starts this far up the slope from the foot

@export_group("Size")
@export var width := 1.2
@export var run := 5.65		# horizontal length of the ramp (foot to top)
@export var rise := 3.4		# height gained (floor to floor)
@export var steps := 16		# visual tread strips on the ramp

@export_group("Stairwell railings")
@export var with_upper_railings := true
@export var opening_pad := 0.25		# stairwell opening extends this far left of the stairs
@export var opening_len := 3.675	# length of the stairwell opening measured from the top

@export_group("Colors")
@export var floor_color := Color(0.54, 0.41, 0.27)
@export var wall_color := Color(0.90, 0.85, 0.74)
@export var trim_color := Color(0.34, 0.23, 0.14)

var built := false
var ramp_mesh: MeshInstance3D
var shape_count := 0

func _ready() -> void:
	build()

func build() -> void:
	if built:
		return
	built = true
	var ramp_len := sqrt(run * run + rise * rise)
	var angle := atan2(rise, run)
	var normal := Vector3(0.0, cos(angle), sin(angle))
	var deg := rad_to_deg(angle)
	var mid := Vector3(0.0, rise * 0.5, -run * 0.5)
	# smooth ramp collider + visible wood ramp (top surface runs from the floor to the upper floor)
	ramp_mesh = VillageUtil.box(self, Vector3(width, STAIR_T, ramp_len), mid - normal * (STAIR_T * 0.5), floor_color.lightened(0.08), true, Vector3(deg, 0.0, 0.0))
	shape_count += 1
	# tread strips on the ramp surface (visual only, flush) so it reads as a staircase
	for i in range(1, steps):
		var f := float(i) / float(steps)
		var p := Vector3(0.0, f * rise, -run * f) + normal * 0.014
		VillageUtil.box(self, Vector3(width - 0.02, 0.028, 0.07), p, trim_color.lightened(0.12), false, Vector3(deg, 0.0, 0.0))
	# balustrade on the open (left) side of the stairs, following the slope. It is cut back
	# at the foot so its tilted end does not stick out into the floor in front of the stairs.
	var bx := -width * 0.5 - 0.05
	var up_slope := Vector3(0.0, sin(angle), -cos(angle))
	var bal_len := ramp_len - 0.7
	var bal_base := mid + up_slope * BALUSTRADE_CUT + Vector3(bx, 0.0, 0.0)
	VillageUtil.box(self, Vector3(0.09, BALUSTRADE_H, bal_len), bal_base + normal * (BALUSTRADE_H * 0.5), wall_color.darkened(0.05), true, Vector3(deg, 0.0, 0.0))
	shape_count += 1
	VillageUtil.box(self, Vector3(0.16, 0.08, bal_len + 0.08), bal_base + normal * 0.94, trim_color, false, Vector3(deg, 0.0, 0.0))
	# newel post at the foot of the stairs (visual only; the balustrade starts at the ramp)
	VillageUtil.box(self, Vector3(0.14, 1.0, 0.14), Vector3(bx, 0.5, 0.05), trim_color)
	# optional railings around the stairwell opening in the upper floor
	if with_upper_railings:
		var rail_col := wall_color.darkened(0.05)
		var rx := -width * 0.5 - opening_pad - 0.04
		var rz_len := opening_len
		var rz_mid := -run + opening_len * 0.5
		VillageUtil.box(self, Vector3(0.08, RAIL_H, rz_len), Vector3(rx, rise + RAIL_H * 0.5, rz_mid), rail_col, true)
		shape_count += 1
		VillageUtil.box(self, Vector3(0.15, 0.08, rz_len + 0.1), Vector3(rx, rise + RAIL_H + 0.04, rz_mid), trim_color)
		var fz_len := width + opening_pad
		var fz := -run + opening_len + 0.04
		VillageUtil.box(self, Vector3(fz_len, RAIL_H, 0.08), Vector3(-opening_pad * 0.5, rise + RAIL_H * 0.5, fz), rail_col, true)
		shape_count += 1
		VillageUtil.box(self, Vector3(fz_len + 0.1, 0.08, 0.15), Vector3(-opening_pad * 0.5, rise + RAIL_H + 0.04, fz), trim_color)
		# railing posts (visual)
		for pz in [-run + 0.15, -run + opening_len - 0.1]:
			VillageUtil.box(self, Vector3(0.17, RAIL_H + 0.02, 0.17), Vector3(rx, rise + RAIL_H * 0.5, pz), trim_color)
		VillageUtil.box(self, Vector3(0.17, RAIL_H + 0.02, 0.17), Vector3(width * 0.5 - 0.12, rise + RAIL_H * 0.5, fz), trim_color)

# Top of the ramp, in local space (useful for markers and tests).
func top_point() -> Vector3:
	return Vector3(0.0, rise, -run)
