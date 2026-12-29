class_name CityLayout
extends RefCounted
# The shared plan of the first fantasy city (World City Update 001), "Aurelia".
# One place for the numbers that Terrain, City, GrassField, GroundCover, WorldSites
# and the city tests need. Nothing here draws or spawns anything.
#
# The city is a ring around the central black tower circle at (0, 0):
#   - The black circle (radius 100 m, clear radius 114 m) is NOT touched: no city
#     building, road, wall, lamp or garden comes inside CLEAR_RADIUS.
#   - The outer wall stands at WALL_RADIUS = 200 m, so the city footprint is about
#     404 m across: about TWICE the 200 m diameter of the black circle.
#   - Districts by compass direction: Royal (north), Market (east), Artisan (south-east)
#     and Residential (west and south-west).
#
# Coordinates are world metres: origin = the map centre (tower circle), x = east, z = south.

const CENTER := Vector2(0.0, 0.0)
const CITY_RADIUS := 204.0			# paved stone footprint radius
const FLAT_RADIUS := 214.0			# level city ground pad radius (same height as tower pad)
const PAD_BLEND := 55.0				# gentle blend back into the hills
const RESERVE_RADIUS := 216.0		# no trees, rocks, grass or ground cover inside this
const CLEAR_RADIUS := 114.0			# inner edge: tower circle (100 m) + 14 m clear walk
const WALL_RADIUS := 200.0			# centre line of the defensive wall
const WALL_THICKNESS := 3.4
const WALL_HEIGHT := 7.2
const GATE_HALF_WIDTH := 5.8		# open passage half width at each gate
const AVENUE_HALF_WIDTH := 4.5		# main radial avenues
const RING_INNER_RADIUS := 126.0	# inner ring street
const RING_OUTER_RADIUS := 186.0	# outer ring street
const RING_HALF_WIDTH := 3.0
const PLAZA_CENTER := Vector2(0.0, 132.0)	# small south plaza with the fountain? (market uses its own)

# --- landmarks ---------------------------------------------------------------
const CASTLE_POS := Vector2(0.0, -150.0)
const CASTLE_WIDTH := 64.0
const CASTLE_DEPTH := 34.0
const MARKET_CENTER := Vector2(140.0, 0.0)
const MARKET_RADIUS := 24.0
const ROYAL_GARDEN_POS := Vector2(-46.0, -118.0)
const ROYAL_GARDEN_EAST := Vector2(46.0, -118.0)

# Gate angles in degrees: 0 = east (+X), 90 = south (+Z), 180 = west (-X), 270 = north (-Z).
const GATE_ANGLES: Array[float] = [0.0, 90.0, 180.0, 270.0]
const AVENUE_DIRS: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(-1.0, 0.0), Vector2(0.0, -1.0)]

# Shared colour palette: warm pale stone, terracotta, slate blue and deep royal red.
const WALL_COLORS: Array[Color] = [
	Color(0.94, 0.89, 0.78), Color(0.91, 0.84, 0.69), Color(0.88, 0.85, 0.78),
	Color(0.93, 0.86, 0.72), Color(0.86, 0.82, 0.74), Color(0.90, 0.80, 0.66),
	Color(0.82, 0.86, 0.88), Color(0.95, 0.92, 0.86),
]
const ROOF_COLORS: Array[Color] = [
	Color(0.52, 0.25, 0.19), Color(0.36, 0.24, 0.22), Color(0.44, 0.28, 0.24),
	Color(0.30, 0.32, 0.42), Color(0.48, 0.27, 0.20), Color(0.38, 0.30, 0.44),
	Color(0.24, 0.38, 0.40), Color(0.58, 0.31, 0.20),
]
const STALL_COLORS: Array[Color] = [
	Color(0.72, 0.20, 0.18), Color(0.86, 0.78, 0.58), Color(0.24, 0.48, 0.34),
	Color(0.30, 0.36, 0.62), Color(0.76, 0.45, 0.16),
]
const STONE_COLOR := Color(0.70, 0.68, 0.64)
const STONE_DARK := Color(0.52, 0.50, 0.48)
const PAVE_COLOR := Color(0.72, 0.69, 0.63)
const ROAD_COLOR := Color(0.60, 0.57, 0.52)
const ROYAL_ROOF := Color(0.20, 0.26, 0.48)
const ROYAL_WALL := Color(0.95, 0.92, 0.84)
const ROYAL_TRIM := Color(0.72, 0.56, 0.24)

# --- plots -------------------------------------------------------------------
# Fixed special buildings: houses, shops, inns and workshops. Each entry:
#   id, pos, yaw (degrees), width, depth, floors, style (0 house, 1 estate/townhouse,
#   2 shop, 3 inn, 4 workshop, 5 guardhouse), wall (palette index), roof (palette index),
#   chimney (bool), name (sign text, optional), district.
const FIXED_BUILDINGS := [
	# Royal district: six noble estates around the castle
	{"id": "estate_1", "pos": Vector2(-68.0, -140.0), "width": 18.0, "depth": 12.0, "floors": 2, "style": 1, "wall": 0, "roof": 3, "chimney": true, "district": "royal", "name": "House Valemont"},
	{"id": "estate_2", "pos": Vector2(68.0, -140.0), "width": 18.0, "depth": 12.0, "floors": 2, "style": 1, "wall": 7, "roof": 3, "chimney": true, "district": "royal", "name": "House Aurelian"},
	{"id": "estate_3", "pos": Vector2(-92.0, -106.0), "width": 16.0, "depth": 11.0, "floors": 2, "style": 1, "wall": 3, "roof": 5, "chimney": true, "district": "royal", "name": "House Evercrest"},
	{"id": "estate_4", "pos": Vector2(92.0, -106.0), "width": 16.0, "depth": 11.0, "floors": 2, "style": 1, "wall": 2, "roof": 2, "chimney": true, "district": "royal", "name": "House Lumen"},
	{"id": "estate_5", "pos": Vector2(-52.0, -160.0), "width": 15.0, "depth": 10.0, "floors": 2, "style": 1, "wall": 4, "roof": 0, "chimney": true, "district": "royal", "name": "House Grimhold"},
	{"id": "estate_6", "pos": Vector2(52.0, -160.0), "width": 15.0, "depth": 10.0, "floors": 2, "style": 1, "wall": 1, "roof": 4, "chimney": true, "district": "royal", "name": "House Starfall"},
	# Market district: shops and inns around the market square (east)
	{"id": "shop_1", "pos": Vector2(170.0, 12.5), "width": 14.0, "depth": 9.0, "floors": 2, "style": 2, "wall": 6, "roof": 2, "chimney": false, "district": "market", "name": "Aurelia Apothecary"},
	{"id": "shop_2", "pos": Vector2(140.0, -32.0), "width": 10.0, "depth": 8.0, "floors": 2, "style": 2, "wall": 1, "roof": 0, "chimney": false, "district": "market", "name": "The Arcane Quill"},
	{"id": "shop_3", "pos": Vector2(140.0, 32.0), "width": 10.0, "depth": 8.0, "floors": 2, "style": 2, "wall": 5, "roof": 4, "chimney": false, "district": "market", "name": "Golden Thread Tailors"},
	{"id": "inn_1", "pos": Vector2(166.0, -30.0), "width": 16.0, "depth": 10.0, "floors": 2, "style": 3, "wall": 3, "roof": 1, "chimney": true, "district": "market", "name": "The Gilded Stag Inn"},
	{"id": "inn_2", "pos": Vector2(168.0, 36.0), "width": 15.0, "depth": 10.0, "floors": 2, "style": 3, "wall": 0, "roof": 7, "chimney": true, "district": "market", "name": "The Blue Lantern Inn"},
	# Artisan row (south-east)
	{"id": "workshop_smith", "pos": Vector2(36.0, 150.0), "width": 11.0, "depth": 8.0, "floors": 1, "style": 4, "wall": 4, "roof": 1, "chimney": true, "district": "artisan", "name": "City Forge Blacksmith"},
	{"id": "workshop_bakery", "pos": Vector2(66.0, 138.0), "width": 10.0, "depth": 8.0, "floors": 2, "style": 4, "wall": 7, "roof": 6, "chimney": true, "district": "artisan", "name": "Hearthstone Bakery"},
	{"id": "workshop_carpenter", "pos": Vector2(62.0, 160.0), "width": 11.0, "depth": 8.0, "floors": 1, "style": 4, "wall": 1, "roof": 0, "chimney": false, "district": "artisan", "name": "Oakhand Carpenter"},
	{"id": "workshop_tailor", "pos": Vector2(34.0, 168.0), "width": 10.0, "depth": 8.0, "floors": 2, "style": 4, "wall": 2, "roof": 5, "chimney": false, "district": "artisan", "name": "Silver Needle Workshop"},
	# Guardhouses next to the north and south gates
	{"id": "guardhouse_north", "pos": Vector2(18.0, -172.0), "width": 10.0, "depth": 8.0, "floors": 1, "style": 5, "wall": 6, "roof": 3, "chimney": false, "district": "royal", "name": "North Gate Guardhouse"},
	{"id": "guardhouse_south", "pos": Vector2(18.0, 172.0), "width": 10.0, "depth": 8.0, "floors": 1, "style": 5, "wall": 6, "roof": 3, "chimney": false, "district": "artisan", "name": "South Gate Guardhouse"},
]

static var _plan: Dictionary = {}

# Door angle in degrees so the local +Z (front door) faces the city centre.
static func yaw_to_center(p: Vector2) -> float:
	var d := (CENTER - p).normalized()
	return rad_to_deg(atan2(d.x, d.y))

# District name for any city point (by compass direction from the centre).
static func district_of(p: Vector2) -> String:
	var a := rad_to_deg(atan2(p.x, -p.y))	# 0 = north, +90 = east, 180 = south, -90 = west
	var aa := absf(a)
	if aa <= 50.0:
		return "royal"
	if a >= 50.0 and a <= 120.0:
		return "market"
	if a > 120.0 and a <= 160.0:
		return "artisan"
	return "residential"

# Build (once) and return the full city plan.
static func plan() -> Dictionary:
	if not _plan.is_empty():
		return _plan
	var p := {
		"castle": {"id": "castle", "pos": CASTLE_POS, "width": CASTLE_WIDTH, "depth": CASTLE_DEPTH, "floors": 3, "style": 6, "wall": 0, "roof": 0, "chimney": true, "district": "royal", "name": "Royal Castle Aurelia"},
		"buildings": [],
		"stalls": [],
		"lamps": [],
		"benches": [],
		"gardens": [],
		"trees": [],
		"walls": [],
		"gates": [],
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	# --- fixed buildings -----------------------------------------------------
	var occupied: Array = []
	# castle + royal forecourt
	occupied.append({"pos": CASTLE_POS, "radius": 44.0})
	occupied.append({"pos": ROYAL_GARDEN_POS, "radius": 14.0})
	occupied.append({"pos": ROYAL_GARDEN_EAST, "radius": 14.0})
	# market square
	occupied.append({"pos": MARKET_CENTER, "radius": MARKET_RADIUS + 4.0})
	# gate passages (inner side and outer side)
	for a in GATE_ANGLES:
		var dir := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
		occupied.append({"pos": dir * 186.0, "radius": 14.0})
		occupied.append({"pos": dir * 188.0, "radius": 12.0})
	for f in FIXED_BUILDINGS:
		var b: Dictionary = f.duplicate()
		b["pos"] = f["pos"] as Vector2
		var dir_c := (market_look_target(b["pos"], f["district"]) - (b["pos"] as Vector2)).normalized()
		b["yaw"] = rad_to_deg(atan2(dir_c.x, dir_c.y))
		b["interior"] = true
		p["buildings"].append(b)
		occupied.append({"pos": b["pos"], "radius": footprint_radius(b) + 1.5})
	# --- generated residential and district buildings -------------------------
	var counts := {"residential": 0, "market": 0, "artisan": 0, "royal": 0}
	for gz in range(-8, 9):
		for gx in range(-8, 9):
			var pos := Vector2(gx * 23.0 + rng.randf_range(-4.0, 4.0), gz * 23.0 + rng.randf_range(-4.0, 4.0))
			var r := pos.length()
			if r < 135.0 or r > 179.0:
				continue
			if not road_clear(pos, 11.5):
				continue
			var dist := district_of(pos)
			var chance := 0.30
			match dist:
				"residential": chance = 0.66
				"market": chance = 0.42
				"artisan": chance = 0.36
				"royal": chance = 0.20
			if rng.randf() > chance:
				continue
			var w := rng.randf_range(6.6, 11.4)
			var d := rng.randf_range(5.6, 8.2)
			var fl := 1
			var st := 0
			var nm := ""
			if dist == "royal":
				w = rng.randf_range(11.0, 14.5)
				d = rng.randf_range(8.6, 10.2)
				fl = 2
				st = 1
				nm = str(["House Brightwater", "House Corvane", "House Ashford", "House Meridian"][rng.randi_range(0, 3)])
			elif dist == "market":
				if rng.randf() < 0.72:
					w = rng.randf_range(8.4, 11.2)
					d = rng.randf_range(6.8, 8.2)
					fl = 1 + (1 if rng.randf() < 0.55 else 0)
					st = 2
					nm = str(["Potion & Herb Shop", "Bookshop", "Jeweler", "Cloth Merchant", "Trinkets & Charms", "Tea House"][rng.randi_range(0, 5)])
				else:
					fl = 1 + (1 if rng.randf() < 0.35 else 0)
			elif dist == "artisan":
				fl = 1 + (1 if rng.randf() < 0.25 else 0)
			else:
				fl = 1 + (1 if rng.randf() < 0.32 else 0)
			if w < 7.5 and fl > 1:
				fl = 1
			var cand := {
				"id": "%s_%d" % [dist, counts[dist] + 1], "pos": pos,
				"width": w, "depth": d, "floors": fl, "style": st,
				"wall": rng.randi_range(0, WALL_COLORS.size() - 1),
				"roof": rng.randi_range(0, ROOF_COLORS.size() - 1),
				"chimney": rng.randf() < 0.55, "district": dist, "interior": true,
				"name": nm, "yaw": 0.0,
			}
			if st == 0 and rng.randf() < 0.10:
				cand["style"] = 1	# a larger family townhouse now and then
				cand["floors"] = 2
			var yaw := yaw_to_center(pos)
			cand["yaw"] = yaw
			var rad := footprint_radius(cand) + 1.2
			if not inside_wall(pos, rad + 1.0):
				continue
			var hit := false
			for o in occupied:
				if pos.distance_to(o["pos"] as Vector2) < rad + float(o["radius"]):
					hit = true
					break
			if hit:
				continue
			occupied.append({"pos": pos, "radius": rad})
			p["buildings"].append(cand)
			counts[dist] += 1
	_plan = p
	_plan["stalls"] = _build_stalls()
	_plan["lamps"] = _build_lamps()
	_plan["benches"] = _build_benches()
	_plan["gardens"] = _build_gardens()
	_plan["trees"] = _build_garden_trees()
	_plan["walls"] = _build_wall_segments()
	_plan["gates"] = _build_gates()
	return _plan

# Market shops look at the market square; other buildings look at the city centre.
static func market_look_target(pos: Vector2, district: String) -> Vector2:
	if district == "market" and pos.distance_to(MARKET_CENTER) < 58.0:
		return MARKET_CENTER
	return CENTER

static func footprint_radius(b: Dictionary) -> float:
	var w: float = float(b["width"])
	var d: float = float(b["depth"])
	return sqrt(w * w + d * d) * 0.5 + 1.0

static func inside_wall(pos: Vector2, radius: float) -> bool:
	return pos.length() + radius <= WALL_RADIUS - WALL_THICKNESS * 0.5 - 3.0

# True when a circle at `pos` with radius `radius` stays clear of every street.
static func road_clear(pos: Vector2, radius: float) -> bool:
	if absf(pos.x) < radius + AVENUE_HALF_WIDTH:
		return false
	if absf(pos.y) < radius + AVENUE_HALF_WIDTH:
		return false
	var r := pos.length()
	if absf(r - RING_INNER_RADIUS) < radius + RING_HALF_WIDTH:
		return false
	if absf(r - RING_OUTER_RADIUS) < radius + RING_HALF_WIDTH:
		return false
	return true

# --- stalls around the market square (leave the east-west avenue open) --------
static func _build_stalls() -> Array:
	var out: Array = []
	for i in 8:
		var a := deg_to_rad([38.0, 74.0, 106.0, 142.0, 218.0, 254.0, 286.0, 322.0][i])
		var pos := MARKET_CENTER + Vector2(cos(a), sin(a)) * 13.5
		# the stall front (+Z) faces the middle of the square
		var dir := (MARKET_CENTER - pos).normalized()
		out.append({"id": "market_%d" % (i + 1), "pos": pos, "yaw": rad_to_deg(atan2(dir.x, dir.y)), "cloth": i % STALL_COLORS.size()})
	return out

# Street lamps: along all four avenues, plus the market square and castle forecourt.
static func _build_lamps() -> Array:
	var out: Array = []
	for k in 4:
		var dir: Vector2 = AVENUE_DIRS[k]
		var side := Vector2(-dir.y, dir.x)
		for rr in [136.0, 152.0, 170.0]:
			for s in [-1.0, 1.0]:
				var pos: Vector2 = dir * rr + side * s * 6.4
				if not _near_landmark(pos, 2.2):
					out.append({"pos": pos, "yaw": rad_to_deg(atan2(-pos.x, -pos.y))})
	for i in 6:
		var a := deg_to_rad(i * 60.0 + 30.0)
		var pos := MARKET_CENTER + Vector2(cos(a), sin(a)) * 19.0
		if not _near_landmark(pos, 2.2):
			out.append({"pos": pos, "yaw": rad_to_deg(atan2(MARKET_CENTER.x - pos.x, MARKET_CENTER.y - pos.y))})
	for x in [-40.0, 40.0]:
		out.append({"pos": Vector2(x, -120.0), "yaw": 0.0})
	return out

static func _near_landmark(pos: Vector2, margin: float) -> bool:
	var p := plan()
	for b in p["buildings"]:
		if pos.distance_to(b["pos"] as Vector2) < footprint_radius(b) + margin:
			return true
	if pos.distance_to(CASTLE_POS) < 42.0 + margin:
		return true
	return false

static func _build_benches() -> Array:
	var out: Array = []
	for i in 6:
		var a := deg_to_rad(i * 60.0)
		var pos := MARKET_CENTER + Vector2(cos(a), sin(a)) * 21.0
		if not _near_landmark(pos, 1.5):
			out.append({"pos": pos, "yaw": rad_to_deg(a) + 90.0})
	out.append({"pos": Vector2(-8.0, -120.0), "yaw": 180.0})
	out.append({"pos": Vector2(8.0, -120.0), "yaw": 180.0})
	return out

# Lawns and flower beds: palace forecourt, estates' front gardens, market planters.
static func _build_gardens() -> Array:
	var out: Array = []
	out.append({"pos": ROYAL_GARDEN_POS, "radius": 9.0, "kind": "royal"})
	out.append({"pos": ROYAL_GARDEN_EAST, "radius": 9.0, "kind": "royal"})
	out.append({"pos": MARKET_CENTER + Vector2(0.0, -19.5), "radius": 3.2, "kind": "bed"})
	out.append({"pos": MARKET_CENTER + Vector2(0.0, 19.5), "radius": 3.2, "kind": "bed"})
	out.append({"pos": Vector2(-88.0, -128.0), "radius": 6.0, "kind": "bed"})
	out.append({"pos": Vector2(88.0, -128.0), "radius": 6.0, "kind": "bed"})
	out.append({"pos": Vector2(-36.0, -128.0), "radius": 5.0, "kind": "bed"})
	out.append({"pos": Vector2(36.0, -128.0), "radius": 5.0, "kind": "bed"})
	for b in plan()["buildings"]:
		if str(b["style"]) == "1" and str(b["district"]) != "royal":
			var dir := Vector2(sin(deg_to_rad(float(b["yaw"]))), cos(deg_to_rad(float(b["yaw"]))))
			var fpos: Vector2 = (b["pos"] as Vector2) + dir * (float(b["depth"]) * 0.5 + 5.0)
			if fpos.length() > CLEAR_RADIUS + 3.0 and fpos.length() < WALL_RADIUS - 8.0 and road_clear(fpos, 2.5):
				out.append({"pos": fpos, "radius": 3.0, "kind": "bed"})
	return out

static func _build_garden_trees() -> Array:
	var out: Array = []
	for c in [ROYAL_GARDEN_POS, ROYAL_GARDEN_EAST]:
		for a in [-110.0, -60.0, 0.0, 60.0, 110.0]:
			var r := deg_to_rad(a)
			out.append({"pos": c + Vector2(cos(r), sin(r)) * 5.6, "scale": 0.82})
	for s in [-1.0, 1.0]:
		out.append({"pos": Vector2(s * 112.0, -120.0), "scale": 0.9})
		out.append({"pos": Vector2(s * 118.0, 6.0), "scale": 0.85})
		out.append({"pos": Vector2(s * 30.0, 118.0), "scale": 0.9})
	return out

# Wall segments between the gates: each gate arc gap is GATE_HALF_WIDTH wide.
static func _build_wall_segments() -> Array:
	var out: Array = []
	var gate_half_angle := rad_to_deg(GATE_HALF_WIDTH / WALL_RADIUS)
	var per_side := 8
	for k in 4:
		var a0: float = GATE_ANGLES[k] + gate_half_angle
		var a1: float = GATE_ANGLES[(k + 1) % 4] - gate_half_angle
		if k == 3:
			a1 = GATE_ANGLES[0] + 360.0 - gate_half_angle
		var step := (a1 - a0) / float(per_side)
		for i in per_side:
			var am := deg_to_rad(a0 + step * (i + 0.5))
			var pos := Vector2(cos(am), sin(am)) * WALL_RADIUS
			var chord := 2.0 * WALL_RADIUS * sin(deg_to_rad(step * 0.5)) + 0.25
			# local +Z runs along the wall tangent (box depth = chord): yaw = -angle
			var yaw := -rad_to_deg(am)
			out.append({"pos": pos, "yaw": yaw, "length": chord})
	return out

static func _build_gates() -> Array:
	var out: Array = []
	for a in GATE_ANGLES:
		var rad_a := deg_to_rad(a)
		var dir := Vector2(cos(rad_a), sin(rad_a))
		var side := Vector2(-dir.y, dir.x)
		out.append({
			"id": "gate_%s" % ["east", "south", "west", "north"][int(a / 90.0)],
			"angle": a, "dir": dir, "side": side, "pos": dir * WALL_RADIUS,
			"inside": dir * (WALL_RADIUS - 10.0), "outside": dir * (WALL_RADIUS + 10.0),
		})
	return out

# --- navigation helpers ------------------------------------------------------
# Points on the streets for the villagers' path graph. City adds the door spots.
static func road_nodes() -> Array:
	var out: Array = []
	# main avenues: a node every 16 m from the inner ring out to the gates
	for k in 4:
		var dir: Vector2 = AVENUE_DIRS[k]
		for rr in [122.0, 138.0, 154.0, 170.0, 184.0]:
			out.append({"name": "avenue_%d_%d" % [k, int(rr)], "pos": dir * rr})
	# inner ring street: every 12 degrees (about 26 m apart)
	for a in range(6, 360, 12):
		var r := deg_to_rad(float(a))
		out.append({"name": "ring_in_%d" % a, "pos": Vector2(cos(r), sin(r)) * RING_INNER_RADIUS})
	# outer ring street: every 8 degrees (about 26 m apart)
	for a in range(4, 360, 8):
		var r2 := deg_to_rad(float(a))
		out.append({"name": "ring_out_%d" % a, "pos": Vector2(cos(r2), sin(r2)) * RING_OUTER_RADIUS})
	# market fountain side (clear of the fountain basin) and the other named places
	out.append({"name": "fountain", "pos": Vector2(140.0, 4.8)})
	out.append({"name": "market_square", "pos": Vector2(140.0, 4.8)})
	out.append({"name": "castle_gate", "pos": CASTLE_POS + Vector2(0.0, 22.0)})
	out.append({"name": "royal_garden", "pos": ROYAL_GARDEN_POS + Vector2(0.0, 6.2)})
	out.append({"name": "royal_garden_east", "pos": ROYAL_GARDEN_EAST + Vector2(0.0, 6.2)})
	out.append({"name": "south_plaza", "pos": Vector2(0.0, 132.0)})
	for s in ["east", "south", "west", "north"]:
		var idx := ["east", "south", "west", "north"].find(s)
		var dir2: Vector2 = AVENUE_DIRS[idx]
		out.append({"name": "gate_inside_" + s, "pos": dir2 * 191.0})
		out.append({"name": "gate_outside_" + s, "pos": dir2 * 212.0})
	return out

# --- ground rules shared with vegetation, grass and ground cover ------------
# True inside the city footprint (or the portal clearing): no trees, rocks, grass
# or ground cover there. The city has its own paved ground and garden beds.
static func is_reserved(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	if p.distance_to(CENTER) <= RESERVE_RADIUS:
		return true
	if p.distance_to(WorldLayout.PORTAL_SITE) <= WorldLayout.PORTAL_RESERVE_RADIUS:
		return true
	return false

static func grass_blocked(x: float, z: float) -> bool:
	# No grass in the black tower circle, on city paving, in houses or on roads.
	if Vector2(x, z).distance_to(CENTER) <= CLEAR_RADIUS:
		return true
	return is_reserved(x, z)

# True when a point is a dry, buildable city plot inside the walls.
static func is_city_interior(x: float, z: float) -> bool:
	var r := Vector2(x, z).length()
	return r < WALL_RADIUS - WALL_THICKNESS * 0.5 and r > CLEAR_RADIUS
