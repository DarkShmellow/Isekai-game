class_name Village
extends Node3D
# Builds the whole village from reusable scenes and the shared VillageLayout plan.
# Nothing here knows about the player or about NPCs. Named spots (doors, plaza, well,
# market stalls, blacksmith, farm gate, roads) are saved in `markers` so later NPC
# systems can find them by name instead of hard-coding positions again.
# To expand the village: add entries to the plan arrays below, or change one reusable
# scene (for example house.tscn) and every house updates.

const HOUSE_SCENE := preload("res://scenes/village/house.tscn")
const TWO_STOREY_SCENE := preload("res://scenes/village/two_storey_house.tscn")
const WELL_SCENE := preload("res://scenes/village/well.tscn")
const BLACKSMITH_SCENE := preload("res://scenes/village/blacksmith.tscn")
const STALL_SCENE := preload("res://scenes/village/market_stall.tscn")
const FARM_SCENE := preload("res://scenes/village/farm_plot.tscn")
const FENCE_SCENE := preload("res://scenes/village/fence.tscn")
const BARREL_SCENE := preload("res://scenes/village/barrel.tscn")
const CART_SCENE := preload("res://scenes/village/cart.tscn")
const BENCH_SCENE := preload("res://scenes/village/bench.tscn")

# One shared palette keeps the houses looking like one settlement.
const WALL_COLORS: Array[Color] = [
	Color(0.92, 0.87, 0.76), Color(0.89, 0.81, 0.65), Color(0.87, 0.84, 0.77),
	Color(0.90, 0.84, 0.71), Color(0.85, 0.80, 0.67),
]
const ROOF_COLORS: Array[Color] = [
	Color(0.52, 0.26, 0.19), Color(0.37, 0.25, 0.20), Color(0.45, 0.29, 0.23),
	Color(0.34, 0.26, 0.25), Color(0.50, 0.29, 0.21),
]
const STALL_COLORS: Array[Color] = [
	Color(0.66, 0.22, 0.18), Color(0.84, 0.78, 0.62), Color(0.28, 0.48, 0.31),
]

# Houses: pos = local center, yaw = degrees, size = (width, depth), wall/roof = palette index,
# style = interior layout (0 cottage, 1 farmhouse, 2 tradesman, 3 inn, 4 small home).
# The door is on the local +Z side; yaw turns it toward the plaza or the nearest road.
const HOUSE_PLAN := [
	{"id": "house_1", "pos": Vector2(-15.0, -8.0), "yaw": 90.0, "size": Vector2(7.2, 5.8), "height": 3.0, "wall": 0, "roof": 0, "chimney": true, "style": 0},
	{"id": "house_2", "pos": Vector2(-15.0, 7.0), "yaw": 100.0, "size": Vector2(6.8, 5.6), "height": 3.0, "wall": 1, "roof": 1, "chimney": true, "style": 1},
	{"id": "house_3", "pos": Vector2(14.0, -11.0), "yaw": -55.0, "size": Vector2(7.0, 5.8), "height": 3.0, "wall": 2, "roof": 2, "chimney": false, "style": 2},
	{"id": "house_4", "pos": Vector2(17.0, 8.0), "yaw": -90.0, "size": Vector2(9.4, 6.8), "height": 3.3, "wall": 3, "roof": 3, "chimney": true, "style": 3},
	{"id": "house_5", "pos": Vector2(-6.0, -19.0), "yaw": 0.0, "size": Vector2(6.2, 5.2), "height": 2.9, "wall": 4, "roof": 4, "chimney": false, "style": 4},
]
# Larger two-storey villager home (update 7): ground floor + upper floor + bathroom.
# Same plan format as HOUSE_PLAN; the door faces the plaza.
const TWO_STOREY_PLAN := [
	{"id": "house_6", "pos": Vector2(-20.5, 16.5), "yaw": 125.0, "wall": 0, "roof": 2},
]
const STALL_PLAN := [	{"id": "market_1", "pos": Vector2(-5.2, -5.2), "yaw": 45.0, "cloth": 0},
	{"id": "market_2", "pos": Vector2(-6.6, 0.5), "yaw": 90.0, "cloth": 1},
	{"id": "market_3", "pos": Vector2(6.4, 3.2), "yaw": -120.0, "cloth": 2},
]
const WELL_POS := Vector2(3.5, -3.0)
const BLACKSMITH_POS := Vector2(-9.5, 15.0)
const BLACKSMITH_YAW := 180.0
const FARM_POS := Vector2(12.0, 22.0)
const FARM_GATE := Vector2(5.0, 22.0)
const BENCH_PLAN := [
	{"pos": Vector2(-3.6, 3.6), "yaw": 135.0},
	{"pos": Vector2(3.8, 4.4), "yaw": -139.0},
]
const BARREL_POS: Array[Vector2] = [
	Vector2(-3.6, -7.8), Vector2(-8.2, 1.7), Vector2(12.95, 10.6),
	Vector2(-4.4, 12.7), Vector2(1.0, 11.6),
]
const CART_PLAN := [
	{"pos": Vector2(8.5, -0.5), "yaw": 70.0},
	{"pos": Vector2(2.8, 17.2), "yaw": 15.0},
]

var terrain: Terrain
var houses: Array[VillageHouse] = []
var two_storey_houses: Array[TwoStoreyHouse] = []
var market_stalls: Array[VillageMarketStall] = []
var well: VillageWell
var blacksmith: VillageBlacksmith
var farm_plot: VillageFarmPlot
var benches: Array[VillageBench] = []
var barrels: Array[VillageBarrel] = []
var carts: Array[VillageCart] = []
var fences: Array[VillageFence] = []
var markers: Dictionary = {}		# name -> world position, for later NPC navigation
var map_marks: Array = []		# [local Vector2, kind] used by the map preview tool
var ground_blocks: Array = []	# [{c: Vector2 world centre, h: Vector2 half size, yaw: float radians}]
	# footprints where no grass, flowers or ground cover may grow

func build(t: Terrain) -> void:
	terrain = t
	var c := t.spawn_point_xz()
	position = Vector3(c.x, 0.0, c.y)
	_build_houses()
	_build_two_storey()
	_build_well()
	_build_market()
	_build_blacksmith()
	_build_farm()
	_build_small_props()
	_record_markers()

# True inside a village building or prop footprint (World City Update 001 cleanup):
# grass and ground cover never grow inside houses, the blacksmith, stalls or props.
func blocks_ground(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for r in ground_blocks:
		var d: Vector2 = p - (r["c"] as Vector2)
		var yaw: float = float(r["yaw"])
		var lx := d.x * cos(yaw) - d.y * sin(yaw)
		var lz := d.x * sin(yaw) + d.y * cos(yaw)
		var h: Vector2 = r["h"]
		if absf(lx) <= h.x and absf(lz) <= h.y:
			return true
	return false

func _add_ground_block(local: Vector2, half: Vector2, yaw_deg: float) -> void:
	ground_blocks.append({
		"c": Vector2(position.x + local.x, position.z + local.y),
		"h": half + Vector2(0.45, 0.45), "yaw": deg_to_rad(yaw_deg),
	})

func get_marker(marker_name: String) -> Vector3:
	return markers.get(marker_name, Vector3.ZERO)

func has_marker(marker_name: String) -> bool:
	return markers.has(marker_name)

# Instantiate a reusable scene at a local village position, on the village ground.
func _make(scene: PackedScene, local: Vector2, yaw_deg: float, node_name: String) -> Node3D:
	var n: Node3D = scene.instantiate()
	n.name = node_name
	var gx := position.x + local.x
	var gz := position.z + local.y
	n.position = Vector3(local.x, terrain.height_at(gx, gz), local.y)
	n.rotation.y = deg_to_rad(yaw_deg)
	return n

func _add(n: Node3D, local: Vector2, kind: String) -> void:
	add_child(n)
	map_marks.append([local, kind])

func _build_houses() -> void:
	for h in HOUSE_PLAN:
		var pos: Vector2 = h["pos"]
		var house := _make(HOUSE_SCENE, pos, float(h["yaw"]), "House_" + str(h["id"])) as VillageHouse
		house.width = (h["size"] as Vector2).x
		house.depth = (h["size"] as Vector2).y
		house.wall_height = float(h["height"])
		house.wall_color = WALL_COLORS[int(h["wall"])]
		house.roof_color = ROOF_COLORS[int(h["roof"])]
		house.with_chimney = bool(h["chimney"])
		house.interior_style = int(h["style"])
		_add(house, pos, "house")
		houses.append(house)
		_add_ground_block(pos, Vector2(house.width * 0.5, house.depth * 0.5), float(h["yaw"]))

func _build_two_storey() -> void:
	for h in TWO_STOREY_PLAN:
		var pos: Vector2 = h["pos"]
		var house := _make(TWO_STOREY_SCENE, pos, float(h["yaw"]), "TwoStoreyHouse_" + str(h["id"])) as TwoStoreyHouse
		house.wall_color = WALL_COLORS[int(h["wall"])]
		house.roof_color = ROOF_COLORS[int(h["roof"])]
		_add(house, pos, "house")
		two_storey_houses.append(house)
		_add_ground_block(pos, Vector2(house.width * 0.5, house.depth * 0.5), float(h["yaw"]))

func _build_well() -> void:
	well = _make(WELL_SCENE, WELL_POS, 0.0, "Well") as VillageWell
	_add(well, WELL_POS, "well")
	_add_ground_block(WELL_POS, Vector2(1.5, 1.5), 0.0)

func _build_market() -> void:
	for s in STALL_PLAN:
		var pos: Vector2 = s["pos"]
		var stall := _make(STALL_SCENE, pos, float(s["yaw"]), "Stall_" + str(s["id"])) as VillageMarketStall
		stall.cloth_color = STALL_COLORS[int(s["cloth"])]
		_add(stall, pos, "stall")
		market_stalls.append(stall)
		_add_ground_block(pos, Vector2(1.8, 1.3), float(s["yaw"]))

func _build_blacksmith() -> void:
	blacksmith = _make(BLACKSMITH_SCENE, BLACKSMITH_POS, BLACKSMITH_YAW, "Blacksmith") as VillageBlacksmith
	_add(blacksmith, BLACKSMITH_POS, "smith")
	_add_ground_block(BLACKSMITH_POS, Vector2(blacksmith.width * 0.5, blacksmith.depth * 0.5), BLACKSMITH_YAW)

func _build_farm() -> void:
	farm_plot = _make(FARM_SCENE, FARM_POS, 0.0, "FarmPlot") as VillageFarmPlot
	_add(farm_plot, FARM_POS, "farm")
	_add_ground_block(FARM_POS, Vector2(7.2, 5.2), 0.0)
	# fence around the field (x 5..19, z 17..27), with a 2 m gate on the west side at z 21..23
	var count := 0
	for x in [6.0, 8.0, 10.0, 12.0, 14.0, 16.0, 18.0]:
		for z in [17.0, 27.0]:
			count += 1
			_add_fence(Vector2(x, z), 0.0, count)
	for z in [18.0, 20.0, 24.0, 26.0]:
		count += 1
		_add_fence(Vector2(5.0, z), 90.0, count)
	for z in [18.0, 20.0, 22.0, 24.0, 26.0]:
		count += 1
		_add_fence(Vector2(19.0, z), 90.0, count)

func _add_fence(local: Vector2, yaw_deg: float, index: int) -> void:
	var f := _make(FENCE_SCENE, local, yaw_deg, "Fence_%02d" % index) as VillageFence
	_add(f, local, "fence")
	fences.append(f)

func _build_small_props() -> void:
	var i := 0
	for b in BENCH_PLAN:
		i += 1
		var pos: Vector2 = b["pos"]
		var bench := _make(BENCH_SCENE, pos, float(b["yaw"]), "Bench_%d" % i) as VillageBench
		_add(bench, pos, "bench")
		benches.append(bench)
		_add_ground_block(pos, Vector2(1.0, 0.5), float(b["yaw"]))
	i = 0
	for pos in BARREL_POS:
		i += 1
		var barrel := _make(BARREL_SCENE, pos, float((i * 37) % 360), "Barrel_%d" % i) as VillageBarrel
		_add(barrel, pos, "barrel")
		barrels.append(barrel)
		_add_ground_block(pos, Vector2(0.45, 0.45), 0.0)
	i = 0
	for c in CART_PLAN:
		i += 1
		var pos: Vector2 = c["pos"]
		var cart := _make(CART_SCENE, pos, float(c["yaw"]), "Cart_%d" % i) as VillageCart
		_add(cart, pos, "cart")
		carts.append(cart)
		_add_ground_block(pos, Vector2(1.7, 1.0), float(c["yaw"]))

func _ground_local(local: Vector2) -> Vector3:
	var y := terrain.height_at(position.x + local.x, position.z + local.y)
	return to_global(Vector3(local.x, y, local.y))

func _record_markers() -> void:
	markers["spawn"] = terrain.spawn_position()
	markers["plaza"] = _ground_local(VillageLayout.PLAZA_CENTER)
	markers["well"] = well.to_global(Vector3(0.0, 0.0, 2.2))
	markers["blacksmith_door"] = blacksmith.to_global(Vector3(0.0, 0.0, blacksmith.depth * 0.5 + 1.0))
	markers["blacksmith_inside"] = blacksmith.to_global(Vector3(0.0, 0.0, 0.5))
	markers["farm_gate"] = _ground_local(FARM_GATE)
	markers["farm_inside"] = farm_plot.global_position
	markers["road_north"] = _ground_local(Vector2(-1.7, -24.0))
	markers["road_south"] = _ground_local(Vector2(0.0, 20.0))
	for i in houses.size():
		var h := houses[i]
		var id_name := "house_%d" % (i + 1)
		markers[id_name + "_door"] = h.door_outside()
		markers[id_name + "_inside"] = h.inside_center()
		if h.door != null:
			markers[id_name + "_door_hinge"] = h.door.global_position
	for i in two_storey_houses.size():
		var t := two_storey_houses[i]
		var tid := "house_%d" % (houses.size() + i + 1)
		markers[tid + "_door"] = t.door_outside()
		markers[tid + "_inside"] = t.inside_center()
		markers[tid + "_back_door"] = t.back_door_outside()
		markers[tid + "_upstairs"] = t.upstairs_center()
		markers[tid + "_stair_front"] = t.stair_front_point()
		markers[tid + "_stair_base"] = t.stair_base_point()
		markers[tid + "_stair_top"] = t.stair_top_point()
		markers[tid + "_landing"] = t.landing_point()
		if t.door != null:
			markers[tid + "_door_hinge"] = t.door.global_position
	for i in market_stalls.size():
		var s := market_stalls[i]
		markers["market_%d" % (i + 1)] = s.to_global(Vector3(0.0, 0.0, 1.35))
