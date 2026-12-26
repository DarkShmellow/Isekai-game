class_name VillageFarmPlot
extends Node3D
# Visual crop field: soil rows, alternating wheat and vegetable rows, and a scarecrow.
# Small plants and thin soil have no collision (the player can walk over the field);
# the farm fence is a separate reusable scene with real collision.

@export var plot_width := 13.4
@export var plot_depth := 9.4
@export var rows := 6
@export var plants_per_row := 11
@export var seed := 7

const SOIL := Color(0.33, 0.24, 0.16)
const SOIL_EDGE := Color(0.40, 0.30, 0.20)
const WHEAT := Color(0.80, 0.68, 0.28)
const CABBAGE := Color(0.36, 0.60, 0.27)
const CABBAGE_DARK := Color(0.28, 0.52, 0.24)

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	VillageUtil.box(self, Vector3(plot_width + 0.5, 0.05, plot_depth + 0.5), Vector3(0.0, 0.025, 0.0), SOIL_EDGE)
	var row_step := plot_depth / float(rows)
	var row_w := plot_width - 0.8
	for r in rows:
		var z := -plot_depth * 0.5 + row_step * (r + 0.5)
		VillageUtil.box(self, Vector3(row_w, 0.10, row_step * 0.62), Vector3(0.0, 0.07, z), SOIL)
		var wheat := r % 2 == 0
		for i in plants_per_row:
			var x := -row_w * 0.5 + 0.4 + (row_w - 0.8) * float(i) / float(plants_per_row - 1)
			var c := WHEAT
			if not wheat:
				c = CABBAGE if i % 3 != 0 else CABBAGE_DARK
			var h := rng.randf_range(0.38, 0.56) if wheat else rng.randf_range(0.26, 0.36)
			VillageUtil.cyl(self, 0.17 if wheat else 0.2, h, Vector3(x, 0.12 + h * 0.5, z + rng.randf_range(-0.08, 0.08)), c, false, Vector3.ZERO, 0.0, 0.0, 5)
	_scarecrow(SCARECROW_POS)

# Middle of the field, in the gap between the two centre crop rows (z = 0 is the row gap).
const SCARECROW_POS := Vector3(0.0, 0.0, 0.0)

func scarecrow_local_pos() -> Vector3:
	return SCARECROW_POS

func _scarecrow(pos: Vector3) -> void:
	var wood := Color(0.40, 0.28, 0.17)
	var cloth := Color(0.76, 0.64, 0.44)
	VillageUtil.cyl(self, 0.05, 1.7, pos + Vector3(0.0, 0.85, 0.0), wood, false, Vector3.ZERO, -1.0, 0.0, 6)
	VillageUtil.box(self, Vector3(1.15, 0.07, 0.07), pos + Vector3(0.0, 1.32, 0.0), wood)
	VillageUtil.box(self, Vector3(0.34, 0.42, 0.24), pos + Vector3(0.0, 1.2, 0.0), cloth)
	VillageUtil.cyl(self, 0.15, 0.3, pos + Vector3(0.0, 1.58, 0.0), cloth.lightened(0.15), false, Vector3.ZERO, -1.0, 0.0, 7)
	VillageUtil.cyl(self, 0.33, 0.22, pos + Vector3(0.0, 1.86, 0.0), wood.darkened(0.1), false, Vector3.ZERO, 0.0, 0.0, 7)
