class_name VillageHouse
extends StaticBody3D
# A medieval timber-frame house. Built in code from exported sizes and colours,
# so the same scene makes small homes, a farmhouse and a big inn.
# The front wall (+Z) has a real door opening with a hinged door (VillageDoor) that
# the player can open and close. Every wall piece, roof slab and solid furniture item
# has a collision shape of the same size.
# interior_style picks one of five furniture layouts so houses look different.

const DOOR_SCENE := preload("res://scenes/village/door.tscn")

@export var width := 6.6
@export var depth := 5.4
@export var wall_height := 3.0
@export var roof_height := 1.7
@export var door_width := 1.4
@export var door_height := 2.2
@export var wall_color := Color(0.90, 0.85, 0.74)
@export var roof_color := Color(0.52, 0.26, 0.19)
@export var trim_color := Color(0.34, 0.23, 0.14)
@export var stone_color := Color(0.56, 0.55, 0.52)
@export var floor_color := Color(0.50, 0.37, 0.24)
@export var with_chimney := true
@export_enum("Cottage", "Farmhouse", "Tradesman", "Inn", "SmallHome") var interior_style := 0
@export var interior_lights_enabled := true	# warm OmniLight3D next to the wall lanterns

const WALL_T := 0.25
const BASE_H := 0.6
const BASE_T := 0.33
const ROOF_OVERHANG := 0.48
const ROOF_T := 0.16
const EAVE_DROP := 0.15
const GLASS := Color(0.24, 0.33, 0.42)
const FLOOR_TOP := 0.06

var door: VillageDoor
var interior_lights: Array[OmniLight3D] = []

func _ready() -> void:
	_build_walls()
	_build_trim()
	_build_roof()
	_build_inside()
	_build_door()
	_add_interior_lights()
	if has_meta("editor_overrides"):
		var ov = get_meta("editor_overrides")
		if ov is Dictionary and not (ov as Dictionary).is_empty():
			EditorProps.apply_overrides(self, ov)

# One warm light next to each wall lantern of this layout (no shadows, short range,
# cheap on phones). The meshes only glow; these lights light the room and furniture.
func _add_interior_lights() -> void:
	if not interior_lights_enabled:
		return
	var ix := width * 0.5 - WALL_T * 0.5
	var spots: Array[Vector3] = []
	match clampi(interior_style, 0, 4):
		0:
			spots = [Vector3(ix - 0.45, 1.85, 1.35)]
		1:
			spots = [Vector3(-ix + 0.45, 1.85, 1.35)]
		2:
			spots = [Vector3(ix - 0.45, 1.85, 2.0)]
		3:
			spots = [Vector3(ix - 0.45, 1.85, 1.4), Vector3(-ix + 0.45, 1.85, 1.4)]
		_:
			spots = [Vector3(-ix + 0.45, 1.85, 1.8)]
	for i in spots.size():
		var l := OmniLight3D.new()
		l.name = "LanternLight_%d" % (i + 1)
		l.light_color = Color(1.0, 0.76, 0.46)
		l.light_energy = 0.85
		l.omni_range = 4.2
		l.omni_attenuation = 1.5
		l.shadow_enabled = false
		l.light_specular = 0.15
		l.position = spots[i]
		add_child(l)
		interior_lights.append(l)

# World point 1 m in front of the door: where a visitor stands.
func door_outside() -> Vector3:
	return to_global(Vector3(0.0, 0.0, depth * 0.5 + WALL_T * 0.5 + 1.0))

func inside_center() -> Vector3:
	return to_global(Vector3(0.0, 0.0, 0.0))

func _build_door() -> void:
	door = DOOR_SCENE.instantiate() as VillageDoor
	door.name = "Door"
	door.leaf_width = door_width - 0.04
	door.leaf_height = door_height - 0.02
	door.wood_color = trim_color.lightened(0.14)
	door.wood_dark = trim_color
	add_child(door)
	# hinge sits on the left edge of the opening (seen from outside), in the wall plane
	door.position = Vector3(-door.leaf_width * 0.5, 0.0, depth * 0.5 + 0.02)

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
	var beam_h := 0.13
	# corner posts (visual)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(0.2, wall_height, 0.2), Vector3(sx * hw, wall_height * 0.5, sz * hd), trim_color)
	# horizontal timber beams on the outside of the walls (visual).
	# The front beam at mid height is SPLIT around the doorway, so nothing crosses the opening.
	for y in [1.25, wall_height - 0.1]:
		VillageUtil.box(self, Vector3(width + 0.24, beam_h, 0.07), Vector3(0.0, y, -hd - out), trim_color)
		VillageUtil.box(self, Vector3(0.07, beam_h, depth + 0.24), Vector3(hw + out, y, 0.0), trim_color)
		VillageUtil.box(self, Vector3(0.07, beam_h, depth + 0.24), Vector3(-hw - out, y, 0.0), trim_color)
	# top front beam runs above the door (y = 2.9 or more, door top = 2.2), so it is safe
	VillageUtil.box(self, Vector3(width + 0.24, beam_h, 0.07), Vector3(0.0, wall_height - 0.1, hd + out), trim_color)
	# lower front beam: left and right of the doorway only
	var seg := (width - door_width) * 0.5
	if seg > 0.2:
		for s in [-1.0, 1.0]:
			var bx: float = s * (door_width * 0.5 + seg * 0.5)
			VillageUtil.box(self, Vector3(seg + 0.12, beam_h, 0.07), Vector3(bx + s * 0.06, 1.25, hd + out), trim_color)
	# door frame (visual only: the opening stays clear)
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.15, door_height + 0.1, 0.13), Vector3(s * (door_width * 0.5 + 0.075), (door_height + 0.1) * 0.5, hd + out), trim_color)
	VillageUtil.box(self, Vector3(door_width + 0.4, 0.16, 0.13), Vector3(0.0, door_height + 0.1, hd + out), trim_color)
	# door step stone (flat visual, no collision)
	VillageUtil.box(self, Vector3(door_width + 0.5, 0.05, 0.7), Vector3(0.0, 0.025, hd + 0.45), stone_color)
	# windows (visual, in front of the wall collider)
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
	var inside_w := width - WALL_T - 0.04
	var inside_d := depth - WALL_T - 0.04
	# wood floor, flat visual only (the player walks on the terrain collider)
	VillageUtil.box(self, Vector3(inside_w, FLOOR_TOP, inside_d), Vector3(0.0, FLOOR_TOP * 0.5, 0.0), floor_color)
	_furnish()

func _furnish() -> void:
	var ix := width * 0.5 - WALL_T * 0.5	# inner face of the side walls
	var iz := depth * 0.5 - WALL_T * 0.5	# inner face of the front / back walls
	var fy := FLOOR_TOP
	var rugs: Array[Color] = [VillageFurniture.RUG_RED, VillageFurniture.RUG_BLUE, VillageFurniture.RUG_GREEN, VillageFurniture.RUG_RED, VillageFurniture.RUG_BLUE]
	var blankets: Array[Color] = [Color(0.50, 0.24, 0.20), Color(0.26, 0.36, 0.50), Color(0.32, 0.42, 0.26), Color(0.62, 0.48, 0.20), Color(0.46, 0.34, 0.48)]
	var style := clampi(interior_style, 0, 4)
	var rug_col := rugs[style]
	var blanket := blankets[style]
	# The middle lane from the door (x around 0) is kept clear in every style, and the
	# left-front corner stays free for the inward-swinging door leaf.
	match style:
		0:
			# Cottage: bed back-left, hearth back-right, table on the right.
			VillageFurniture.bed(self, Vector3(-ix + 0.56, fy, -iz + 1.0), 0.0, blanket)
			VillageFurniture.shelf(self, Vector3(-ix + 1.25, 1.85, -iz), 0.0, 11)
			VillageFurniture.hearth(self, Vector3(ix - 0.72, fy, -iz + 0.42), 0.0)
			VillageFurniture.table(self, Vector3(ix - 0.88, fy, 0.35), 0.0, 2, 3)
			VillageFurniture.cabinet(self, Vector3(-0.1, fy, -iz + 0.24), 0.0)
			VillageFurniture.rug(self, Vector3(0.0, 0.075, 0.45), 0.0, rug_col)
			VillageFurniture.lantern(self, Vector3(ix, 1.95, 1.5), -90.0)
			VillageFurniture.sack(self, Vector3(-ix + 0.45, fy, 0.2), 20.0)
			VillageFurniture.stool(self, Vector3(-ix + 1.85, fy, 1.15), 0.0)
			VillageFurniture.woodpile(self, Vector3(-ix + 0.35, fy, -iz + 2.35), 0.0)
			VillageFurniture.herbs(self, Vector3(ix - 1.05, 1.75, -iz + 0.85), 0.0)
		1:
			# Farmhouse: bed back-right, hearth back-left, table on the left.
			VillageFurniture.bed(self, Vector3(ix - 0.56, fy, -iz + 1.0), 0.0, blanket)
			VillageFurniture.shelf(self, Vector3(ix - 1.25, 1.85, -iz), 0.0, 15)
			VillageFurniture.hearth(self, Vector3(-ix + 0.72, fy, -iz + 0.42), 0.0)
			VillageFurniture.table(self, Vector3(-ix + 0.88, fy, 0.35), 0.0, 2, 5)
			VillageFurniture.cabinet(self, Vector3(0.1, fy, -iz + 0.24), 0.0)
			VillageFurniture.rug(self, Vector3(0.0, 0.075, 0.45), 0.0, rug_col)
			VillageFurniture.lantern(self, Vector3(-ix, 1.95, 1.5), 90.0)
			VillageFurniture.sack(self, Vector3(ix - 0.45, fy, 0.25), -15.0)
			VillageFurniture.stool(self, Vector3(ix - 1.8, fy, 1.2), 0.0)
			VillageFurniture.woodpile(self, Vector3(ix - 0.45, fy, -iz + 2.35), 0.0)
			VillageFurniture.herbs(self, Vector3(-ix + 1.1, 1.75, -iz + 0.85), 0.0)
		2:
			# Tradesman: bed back-left, work table and shelf on the right, hearth on the right wall.
			VillageFurniture.bed(self, Vector3(-ix + 0.56, fy, -iz + 1.0), 0.0, blanket)
			VillageFurniture.hearth(self, Vector3(ix - 0.42, fy, -0.55), -90.0)
			VillageFurniture.cabinet(self, Vector3(ix - 0.24, fy, -iz + 0.85), -90.0)
			VillageFurniture.table(self, Vector3(ix - 0.88, fy, 1.4), 0.0, 1, 8)
			VillageFurniture.stool(self, Vector3(-ix + 2.15, fy, -0.15), 0.0)
			VillageFurniture.shelf(self, Vector3(ix, 1.75, 1.4), -90.0, 23)
			VillageFurniture.lantern(self, Vector3(ix, 1.95, 2.2), -90.0)
			VillageFurniture.rug(self, Vector3(0.0, 0.075, 0.55), 0.0, rug_col)
			VillageFurniture.sack(self, Vector3(-ix + 0.45, fy, 0.55), 10.0)
			VillageFurniture.woodpile(self, Vector3(0.2, fy, -iz + 0.24), 0.0)
			VillageFurniture.herbs(self, Vector3(ix, 1.75, -iz + 1.45), -90.0)
		3:
			# Inn: two beds, two tables, hearth at the back, cabinets, barrels and crates.
			VillageFurniture.bed(self, Vector3(-ix + 0.56, fy, -iz + 1.0), 0.0, blanket, "BedA")
			VillageFurniture.bed(self, Vector3(ix - 0.56, fy, -iz + 1.0), 0.0, blanket.lightened(0.2), "BedB")
			VillageFurniture.hearth(self, Vector3(0.0, fy, -iz + 0.42), 0.0)
			VillageFurniture.cabinet(self, Vector3(-ix + 0.24, fy, -0.3), 90.0)
			VillageFurniture.cabinet(self, Vector3(ix - 0.24, fy, -0.3), -90.0)
			VillageFurniture.shelf(self, Vector3(0.0, 1.65, -iz), 0.0, 17)
			VillageFurniture.shelf(self, Vector3(-2.2, 1.85, -iz), 0.0, 19)
			VillageFurniture.shelf(self, Vector3(2.2, 1.85, -iz), 0.0, 21)
			VillageFurniture.table(self, Vector3(-2.1, fy, 0.55), 0.0, 4, 12, "TableLeft")
			VillageFurniture.table(self, Vector3(2.15, fy, 0.65), 90.0, 2, 14, "TableRight")
			VillageFurniture.lantern(self, Vector3(ix, 1.95, 1.6), -90.0)
			VillageFurniture.lantern(self, Vector3(-ix, 1.95, 1.6), 90.0)
			VillageFurniture.rug(self, Vector3(0.0, 0.075, 0.35), 0.0, rug_col)
			VillageFurniture.rug(self, Vector3(0.0, 0.075, 1.95), 0.0, rug_col.darkened(0.08), "RugDoor")
			VillageFurniture.barrel(self, Vector3(-ix + 0.55, fy, 2.4), "BarrelA")
			VillageFurniture.barrel(self, Vector3(ix - 0.55, fy, 2.4), "BarrelB")
			VillageFurniture.crate(self, Vector3(1.45, fy, -iz + 0.36), 6.0, 0.6, "CrateA")
			VillageFurniture.sack(self, Vector3(-3.6, fy, -0.95), 25.0)
			VillageFurniture.herbs(self, Vector3(0.0, 1.5, -iz + 0.2), 0.0)
		_:
			# Small home: bed back-right, hearth back-left, table on the left, cabinet on the right wall.
			VillageFurniture.bed(self, Vector3(ix - 0.56, fy, -iz + 1.0), 0.0, blanket)
			VillageFurniture.hearth(self, Vector3(-ix + 0.72, fy, -iz + 0.42), 0.0)
			VillageFurniture.table(self, Vector3(-ix + 0.88, fy, 0.35), 0.0, 2, 7)
			VillageFurniture.cabinet(self, Vector3(ix - 0.24, fy, 0.4), -90.0)
			VillageFurniture.shelf(self, Vector3(ix, 1.75, -iz + 1.1), -90.0, 31)
			VillageFurniture.rug(self, Vector3(0.0, 0.075, 0.4), 0.0, rug_col)
			VillageFurniture.lantern(self, Vector3(-ix, 1.95, 2.0), 90.0)
			VillageFurniture.woodpile(self, Vector3(0.15, fy, -iz + 0.24), 0.0)
			VillageFurniture.sack(self, Vector3(ix - 0.5, fy, 1.55), 15.0)
			VillageFurniture.herbs(self, Vector3(-0.75, 1.75, -iz + 0.45), 0.0)
