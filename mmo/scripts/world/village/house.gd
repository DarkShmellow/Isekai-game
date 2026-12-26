class_name VillageHouse
extends StaticBody3D
# A small medieval timber-frame house. Built in code from exported sizes and colours,
# so the same scene can make small houses, a big inn, and later more buildings.
# The front wall (+Z) has a real door opening: the player and NPCs can walk in.
# Every wall piece, roof slab and solid prop has a collision shape of the same size.

@export var width := 5.6
@export var depth := 4.6
@export var wall_height := 2.8
@export var roof_height := 1.6
@export var door_width := 1.4
@export var door_height := 2.2
@export var wall_color := Color(0.90, 0.85, 0.74)
@export var roof_color := Color(0.52, 0.26, 0.19)
@export var trim_color := Color(0.34, 0.23, 0.14)
@export var stone_color := Color(0.56, 0.55, 0.52)
@export var floor_color := Color(0.50, 0.37, 0.24)
@export var with_chimney := true
@export var with_table := true

const WALL_T := 0.25
const BASE_H := 0.6
const BASE_T := 0.33
const ROOF_OVERHANG := 0.45
const ROOF_T := 0.16
const EAVE_DROP := 0.15
const GLASS := Color(0.24, 0.33, 0.42)

func _ready() -> void:
	_build_walls()
	_build_trim()
	_build_roof()
	_build_inside()

# World point 1 m in front of the door: where a visitor stands.
func door_outside() -> Vector3:
	return to_global(Vector3(0.0, 0.0, depth * 0.5 + WALL_T * 0.5 + 1.0))

func inside_center() -> Vector3:
	return to_global(Vector3(0.0, 0.0, 0.0))

func _build_walls() -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	var upper_h := wall_height - BASE_H
	var seg := (width - door_width) * 0.5
	# front wall (+Z): two side pieces and the lintel above the door
	if seg > 0.1:
		for s in [-1.0, 1.0]:
			var x: float = s * (door_width * 0.5 + seg * 0.5)
			VillageUtil.box(self, Vector3(seg, upper_h, WALL_T), Vector3(x, BASE_H + upper_h * 0.5, hd), wall_color, true)
			VillageUtil.box(self, Vector3(seg + 0.04, BASE_H, BASE_T), Vector3(x, BASE_H * 0.5, hd), stone_color, true)
	var lintel_h := wall_height - door_height
	if lintel_h > 0.05:
		VillageUtil.box(self, Vector3(door_width, lintel_h, WALL_T), Vector3(0.0, door_height + lintel_h * 0.5, hd), wall_color, true)
	# back wall (-Z)
	VillageUtil.box(self, Vector3(width, upper_h, WALL_T), Vector3(0.0, BASE_H + upper_h * 0.5, -hd), wall_color, true)
	VillageUtil.box(self, Vector3(width + 0.04, BASE_H, BASE_T), Vector3(0.0, BASE_H * 0.5, -hd), stone_color, true)
	# side walls (+X and -X)
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(WALL_T, upper_h, depth), Vector3(s * hw, BASE_H + upper_h * 0.5, 0.0), wall_color, true)
		VillageUtil.box(self, Vector3(BASE_T, BASE_H, depth + 0.04), Vector3(s * hw, BASE_H * 0.5, 0.0), stone_color, true)

func _build_trim() -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	var out := WALL_T * 0.5 + 0.03
	# corner posts (visual)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(0.2, wall_height, 0.2), Vector3(sx * hw, wall_height * 0.5, sz * hd), trim_color)
	# horizontal timber beams on the outside of the walls (visual)
	for y in [1.25, wall_height - 0.1]:
		VillageUtil.box(self, Vector3(width + 0.24, 0.15, 0.07), Vector3(0.0, y, hd + out), trim_color)
		VillageUtil.box(self, Vector3(width + 0.24, 0.15, 0.07), Vector3(0.0, y, -hd - out), trim_color)
		VillageUtil.box(self, Vector3(0.07, 0.15, depth + 0.24), Vector3(hw + out, y, 0.0), trim_color)
		VillageUtil.box(self, Vector3(0.07, 0.15, depth + 0.24), Vector3(-hw - out, y, 0.0), trim_color)
	# door frame (visual only: the opening stays clear)
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.15, door_height + 0.1, 0.13), Vector3(s * (door_width * 0.5 + 0.075), (door_height + 0.1) * 0.5, hd + out), trim_color)
	VillageUtil.box(self, Vector3(door_width + 0.4, 0.16, 0.13), Vector3(0.0, door_height + 0.1, hd + out), trim_color)
	# door step stone (flat visual, no collision)
	VillageUtil.box(self, Vector3(door_width + 0.5, 0.05, 0.7), Vector3(0.0, 0.025, hd + 0.45), stone_color)
	# windows (visual, in front of the wall collider)
	var seg := (width - door_width) * 0.5
	if seg >= 1.4:
		for s in [-1.0, 1.0]:
			_window(Vector3(s * (door_width * 0.5 + seg * 0.5), 1.75, hd + out), Vector3(0.8, 0.8, 0.06))
	_window(Vector3(0.0, 1.75, -hd - out), Vector3(0.8, 0.8, 0.06))
	for s in [-1.0, 1.0]:
		_window(Vector3(s * (hw + out), 1.75, 0.0), Vector3(0.06, 0.8, 0.9))

func _window(pos: Vector3, size: Vector3) -> void:
	var along_x := size.x > size.z
	var fw := size.x + (0.16 if along_x else 0.0)
	var fh := size.y + 0.16
	var fd := size.z + (0.0 if along_x else 0.16)
	VillageUtil.box(self, Vector3(fw, fh, 0.05 if along_x else fd), pos, trim_color)
	var pane_t := 0.075
	VillageUtil.box(self, Vector3(size.x if along_x else pane_t, size.y, pane_t if along_x else size.z), pos, GLASS)
	var mull := Vector3(0.05, size.y, 0.095) if along_x else Vector3(0.095, size.y, 0.05)
	VillageUtil.box(self, mull, pos, trim_color)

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
		VillageUtil.box(self, Vector3(roof_w, ROOF_T, slope_len), mid, roof_color, true, Vector3(s * rad_to_deg(angle), 0.0, 0.0))
	VillageUtil.box(self, Vector3(roof_w + 0.08, 0.14, 0.24), Vector3(0.0, top + 0.05, 0.0), trim_color)
	# gable triangles at both ends (visual)
	for s in [-1.0, 1.0]:
		var prism := PrismMesh.new()
		prism.size = Vector3(depth, roof_height, 0.2)
		var mi := MeshInstance3D.new()
		mi.mesh = prism
		mi.rotation_degrees.y = 90.0
		mi.position = Vector3(s * (width * 0.5 - 0.04), wall_height + roof_height * 0.5, 0.0)
		mi.material_override = VillageUtil.mat(wall_color)
		add_child(mi)
	if with_chimney:
		var cx := width * 0.24
		var cz := -depth * 0.2
		var surface := top - (absf(cz) / half_span) * rise
		var ch := 1.8
		var cy := surface - 0.35 + ch * 0.5
		VillageUtil.box(self, Vector3(0.62, ch, 0.62), Vector3(cx, cy, cz), stone_color, true)
		VillageUtil.box(self, Vector3(0.76, 0.14, 0.76), Vector3(cx, cy + ch * 0.5 + 0.05, cz), Color(0.40, 0.39, 0.38))

func _build_inside() -> void:
	var inside_w := width - WALL_T * 2.0 - 0.04
	var inside_d := depth - WALL_T * 2.0 - 0.04
	# wood floor, flat visual only (the player walks on the terrain collider)
	VillageUtil.box(self, Vector3(inside_w, 0.06, inside_d), Vector3(0.0, 0.03, 0.0), floor_color)
	if with_table:
		var tx := -width * 0.5 + 1.2
		var tz := -depth * 0.5 + 0.7
		VillageUtil.box(self, Vector3(1.1, 0.1, 0.65), Vector3(tx, 0.8, tz), trim_color.lightened(0.12))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				VillageUtil.box(self, Vector3(0.1, 0.75, 0.1), Vector3(tx + sx * 0.46, 0.375, tz + sz * 0.25), trim_color)
		VillageUtil.collider_box(self, Vector3(1.1, 0.85, 0.65), Vector3(tx, 0.425, tz))
