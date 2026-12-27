class_name VillageBlacksmith
extends StaticBody3D
# Open-front blacksmith workshop. The front (+Z) is open, so the player and NPCs can walk in.
# Forge, chimney, anvil, workbench, walls and roof all have collision shapes of the same size.

@export var width := 6.2
@export var depth := 5.0
@export var wall_height := 2.6
@export var roof_height := 1.5
@export var stone_color := Color(0.53, 0.52, 0.50)
@export var wall_color := Color(0.62, 0.57, 0.50)
@export var roof_color := Color(0.30, 0.25, 0.23)
@export var trim_color := Color(0.31, 0.21, 0.13)
@export var iron_color := Color(0.20, 0.21, 0.23)
@export var ember_color := Color(1.0, 0.42, 0.10)

const WALL_T := 0.28
const BASE_H := 0.6
const POST := 0.2
const ROOF_OVERHANG := 0.5
const ROOF_T := 0.16
const EAVE_DROP := 0.1

var forge_light: OmniLight3D

func _ready() -> void:
	_build_shell()
	_build_roof()
	_build_forge()
	_build_working_area()
	_build_details()
	_add_forge_light()

# Warm light on the coals: lights the forge front and the middle lane (no shadows).
func _add_forge_light() -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	var fx := -hw + 1.35
	var fz := -hd + 1.15
	forge_light = OmniLight3D.new()
	forge_light.name = "ForgeLight"
	forge_light.light_color = Color(1.0, 0.60, 0.28)
	forge_light.light_energy = 1.0
	forge_light.omni_range = 5.0
	forge_light.omni_attenuation = 1.5
	forge_light.shadow_enabled = false
	forge_light.light_specular = 0.15
	forge_light.position = Vector3(fx, 1.5, fz + 0.75)
	add_child(forge_light)

func _build_shell() -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	var upper_h := wall_height - BASE_H
	# stone floor (visual; the player walks on the terrain collider)
	VillageUtil.box(self, Vector3(width - 0.3, 0.06, depth - 0.3), Vector3(0.0, 0.03, 0.0), Color(0.46, 0.44, 0.41))
	# back wall (-Z)
	VillageUtil.box(self, Vector3(width, upper_h, WALL_T), Vector3(0.0, BASE_H + upper_h * 0.5, -hd), wall_color, true)
	VillageUtil.box(self, Vector3(width + 0.04, BASE_H, WALL_T + 0.08), Vector3(0.0, BASE_H * 0.5, -hd), stone_color, true)
	# side walls
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(WALL_T, upper_h, depth), Vector3(s * hw, BASE_H + upper_h * 0.5, 0.0), wall_color, true)
		VillageUtil.box(self, Vector3(WALL_T + 0.08, BASE_H, depth + 0.04), Vector3(s * hw, BASE_H * 0.5, 0.0), stone_color, true)
	# front corner posts and the beam across the open front
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(POST, wall_height, POST), Vector3(s * (hw - POST * 0.5), wall_height * 0.5, hd - POST * 0.5), trim_color, true)
		VillageUtil.box(self, Vector3(0.2, wall_height, 0.2), Vector3(s * hw, wall_height * 0.5, -hd), trim_color)
	VillageUtil.box(self, Vector3(width, 0.2, 0.2), Vector3(0.0, wall_height - 0.12, hd - 0.1), trim_color, true)
	# timber frame on the back wall (visual)
	VillageUtil.box(self, Vector3(width + 0.1, 0.15, 0.06), Vector3(0.0, wall_height - 0.1, -hd - WALL_T * 0.5 - 0.03), trim_color)
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.14, wall_height, 0.06), Vector3(s * (hw - 0.8), wall_height * 0.5, -hd - WALL_T * 0.5 - 0.03), trim_color)
	# tool rack on the back wall (visual)
	VillageUtil.box(self, Vector3(1.7, 0.14, 0.08), Vector3(0.0, 1.75, -hd + WALL_T * 0.5 + 0.06), trim_color)
	for i in 3:
		VillageUtil.box(self, Vector3(0.07, 0.42, 0.05), Vector3(-0.5 + i * 0.5, 1.55, -hd + WALL_T * 0.5 + 0.08), iron_color)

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
	for s in [-1.0, 1.0]:
		var prism := PrismMesh.new()
		prism.size = Vector3(depth, roof_height, 0.2)
		var mi := MeshInstance3D.new()
		mi.mesh = prism
		mi.rotation_degrees.y = 90.0
		mi.position = Vector3(s * (width * 0.5 - 0.04), wall_height + roof_height * 0.5, 0.0)
		mi.material_override = VillageUtil.mat(wall_color)
		add_child(mi)

func _build_forge() -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	var fx := -hw + 1.35
	var fz := -hd + 1.15
	# stone body with glowing embers on top, and the hood / chimney above it
	VillageUtil.box(self, Vector3(1.8, 1.05, 1.45), Vector3(fx, 0.525, fz), stone_color.darkened(0.14), true)
	VillageUtil.box(self, Vector3(1.3, 0.08, 1.0), Vector3(fx, 1.09, fz), ember_color, false, Vector3.ZERO, 1.6)
	VillageUtil.box(self, Vector3(0.85, 3.3, 0.85), Vector3(fx, 2.7, fz), stone_color.darkened(0.08), true)
	VillageUtil.box(self, Vector3(0.95, 1.3, 0.95), Vector3(fx, 1.8, fz), stone_color.darkened(0.2), true)

func _build_working_area() -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	# anvil near the front right of the forge
	var ax := 1.55
	var az := 0.5
	VillageUtil.box(self, Vector3(0.5, 0.45, 0.45), Vector3(ax, 0.225, az), iron_color)
	VillageUtil.box(self, Vector3(0.95, 0.2, 0.42), Vector3(ax - 0.05, 0.55, az), iron_color.lightened(0.12))
	VillageUtil.cyl(self, 0.08, 0.32, Vector3(ax - 0.62, 0.57, az), iron_color.lightened(0.12), false, Vector3(0.0, 0.0, 90.0), 0.02, 0.0, 6)
	VillageUtil.collider_box(self, Vector3(0.95, 0.65, 0.45), Vector3(ax - 0.05, 0.325, az))
	# workbench along the back wall on the right
	var wx := hw - 1.45
	var wz := -hd + 0.75
	VillageUtil.box(self, Vector3(1.9, 0.1, 0.75), Vector3(wx, 0.86, wz), trim_color.lightened(0.1))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(0.12, 0.82, 0.12), Vector3(wx + sx * 0.82, 0.41, wz + sz * 0.28), trim_color)
	VillageUtil.box(self, Vector3(0.75, 0.06, 0.08), Vector3(wx - 0.3, 0.94, wz), iron_color.lightened(0.2))
	VillageUtil.collider_box(self, Vector3(1.9, 0.92, 0.75), Vector3(wx, 0.46, wz))
	# quench trough near the anvil
	VillageUtil.box(self, Vector3(0.95, 0.45, 0.55), Vector3(hw - 1.35, 0.225, 0.95), trim_color, true)
	VillageUtil.box(self, Vector3(0.8, 0.04, 0.4), Vector3(hw - 1.35, 0.455, 0.95), Color(0.15, 0.34, 0.48))

# Workshop details: weapon rack, tool board, material shelf, coal, ingots, crates,
# barrel and sacks. The middle lane from the open front stays clear for walking.
func _build_details() -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	var fy := 0.06
	# floor-standing weapon rack on the right side near the front
	VillageFurniture.weapon_rack_floor(self, Vector3(hw - 0.42, fy, 1.1), -90.0)
	# wall tool board on the right wall
	VillageFurniture.tool_board(self, Vector3(hw - 0.15, 1.5, -0.5), -90.0)
	# material shelf on the back wall (ingots and stock), below the tool rack
	VillageFurniture.material_shelf(self, Vector3(0.0, 1.2, -hd + WALL_T * 0.5 + 0.02), 0.0)
	# coal heap beside the forge
	VillageFurniture.coal_pile(self, Vector3(-0.5, fy, -hd + 0.5), 0.0)
	# crates (one stacked), barrel and sacks on the left side near the front
	VillageFurniture.crate(self, Vector3(-2.45, fy, 1.35), 8.0, 0.62, "CrateA")
	VillageFurniture.crate(self, Vector3(-2.47, fy + 0.62 * 0.88, 1.35), -10.0, 0.42, "CrateB")
	VillageFurniture.barrel(self, Vector3(-1.8, fy, 2.1), "BarrelA")
	VillageFurniture.sack(self, Vector3(0.3, fy, -hd + 0.45), 15.0)
	VillageFurniture.sack(self, Vector3(-1.15, fy, 0.4), -20.0, 0.9)
	# metal bars on the workbench
	VillageFurniture.ingot_stack(self, Vector3(2.05, 0.91, -hd + 0.75), 0.0, VillageFurniture.IRON_LIGHT)
	VillageFurniture.ingot_stack(self, Vector3(1.3, 0.91, -hd + 0.88), 0.0, VillageFurniture.COPPER, "CopperIngots")
