class_name WorldLayout
extends RefCounted
# The shared plan of the great island world (World Prototype 002).
# One place for the numbers that Terrain, WorldSites, WorldStreams, VegetationSystem,
# EnvironmentObjectSystem and the tools need. Nothing here draws or spawns anything.
# World coordinates: origin (0, 0) = exact map centre, x = east, z = south. Units: metres.

# Terrain square and chunk grid. Cell size = WORLD_SIZE / TERRAIN_CELLS = 10 m.
const WORLD_SIZE := 6400.0				# terrain square side (-3200 .. 3200)
const TERRAIN_CELLS := 640				# quads per side
const CHUNK_CELLS := 40					# cells per terrain chunk -> 16 x 16 chunks of 400 m
const SEA_LEVEL := 0.0
const WATER_DEPTH := 11.0				# sea bed depth far from the coast
const COAST_SHELF := 260.0				# sea bed falls to WATER_DEPTH over this distance
const WATER_PLANE_MARGIN := 2.6			# water plane side = world size * this

# Island shape: organic coastline around a big landmass with many bays and headlands.
const ISLAND_BASE_RADIUS := 2300.0		# average coast distance from the centre
const ISLAND_COAST_VARIATION := 260.0	# large bays and headlands
const ISLAND_COAST_DETAIL := 90.0		# smaller wiggles on the coastline
const ISLAND_WARP := 180.0				# domain warp that bends every shape (no grid look)
const COAST_BEACH_SPAN := 520.0			# gentle shore: land rises over this distance
const COAST_CLIFF_SPAN := 55.0			# cliff coast: land rises over this short distance

# --- future central tower placeholder -------------------------------------
# The black circle sits at the exact map centre (0, 0). It is only a visual
# footprint marker: no tower, no buildings, no trees, no rocks, no decorations.
const TOWER_CENTER := Vector2(0.0, 0.0)
const TOWER_RADIUS := 100.0				# black circle radius (200 m diameter)
const TOWER_PAD_RADIUS := 106.0			# level ground under and just around the circle
const TOWER_PAD_BLEND := 44.0			# gentle blend back into the hills
const TOWER_CLEAR_RADIUS := 112.0		# no trees or rocks inside this radius

# --- settlement footprints -------------------------------------------------
# Every future settlement site has a flat usable centre and a reserved footprint.
# Nothing is built on them in this update.
const SITE_FLAT_RADIUS := 66.0
const SITE_BLEND := 40.0
const SITE_RESERVE_RADIUS := 104.0

# --- existing village prototype -------------------------------------------
# The village from the earlier milestones is kept exactly as it is, at this site.
const VILLAGE_SITE := Vector2(-360.0, 300.0)

# --- first fantasy city (World City Update 001) -----------------------------
# A ring city around the central black circle at (0, 0). See city/city_layout.gd.
# The city pad is level and as high as the tower pad, so the black circle is unchanged.
const CITY_PAD_ID := "city"

# --- portal placeholder structure ------------------------------------------
# One reusable fantasy portal outside the south gate of the city. It is only a
# placeholder for a future dungeon entrance: no teleport, no dungeon, no gameplay.
const PORTAL_SITE := Vector2(0.0, 330.0)
const PORTAL_RESERVE_RADIUS := 20.0		# no trees, rocks, grass or cover near the portal

# --- future village settlement sites --------------------------------------
# 19 empty, flat, dry and tree-free sites spread over every region of the island.
# The first three are the original World Prototype 001 sites, kept at the same spots.
const SITES := [
	# original World Prototype 001 sites (kept, larger footprint)
	{"id": "site_north", "name": "North Field", "region": "central north meadow", "pos": Vector2(320.0, -340.0)},
	{"id": "site_east", "name": "East Field", "region": "central east meadow", "pos": Vector2(280.0, 380.0)},
	{"id": "site_west", "name": "West Field", "region": "central west meadow", "pos": Vector2(-260.0, -410.0)},
	# new Great Island Expansion sites
	{"id": "site_dawnhill", "name": "Dawnhill Fields", "region": "eastern plains", "pos": Vector2(980.0, -440.0)},
	{"id": "site_highland", "name": "Highland Gate", "region": "north-east hills", "pos": Vector2(1270.0, -1330.0)},
	{"id": "site_cedar", "name": "Cedar Hollow", "region": "north forest edge", "pos": Vector2(670.0, -1670.0)},
	{"id": "site_frostpeak", "name": "Frostpeak Rest", "region": "north-west mountains", "pos": Vector2(-800.0, -1750.0)},
	{"id": "site_lakewatch", "name": "Lakewatch", "region": "north-west river valley", "pos": Vector2(-1290.0, -1020.0)},
	{"id": "site_westwind", "name": "Westwind Plateau", "region": "western plateau", "pos": Vector2(-1590.0, -350.0)},
	{"id": "site_riverbend", "name": "Riverbend", "region": "south-west river valley", "pos": Vector2(-1170.0, 650.0)},
	{"id": "site_cliffside", "name": "Cliffside", "region": "south-west coastal cliffs", "pos": Vector2(-1310.0, 1150.0)},
	{"id": "site_southmeadow", "name": "Southmeadow", "region": "south meadow valley", "pos": Vector2(-530.0, 1580.0)},
	{"id": "site_twinfalls", "name": "Twin Falls", "region": "south river valley", "pos": Vector2(270.0, 1850.0)},
	{"id": "site_greatwood", "name": "Greatwood Edge", "region": "great forest west edge", "pos": Vector2(320.0, 1000.0)},
	{"id": "site_deepwood", "name": "Deepwood Glade", "region": "great forest glade", "pos": Vector2(1250.0, 1410.0)},
	{"id": "site_blackwater", "name": "Blackwater Cove", "region": "south-east cove", "pos": Vector2(1620.0, 600.0)},
	{"id": "site_suncoast", "name": "Sun Coast", "region": "east coast", "pos": Vector2(1720.0, -150.0)},
	{"id": "site_goldfield", "name": "Goldfield", "region": "east fields", "pos": Vector2(1450.0, 350.0)},
	{"id": "site_maple", "name": "Maple Hollow", "region": "central south woods", "pos": Vector2(-40.0, 820.0)},
]

# --- the Great Forest (south-east, bottom-right region) --------------------
# A huge, irregular forest landmark that covers the south-east of the island.
const SE_FOREST_CENTER := Vector2(1150.0, 1150.0)
const SE_FOREST_RADIUS := 840.0			# average radius
const SE_FOREST_WOBBLE := 210.0			# irregular forest edge
const SE_FOREST_FEATHER := 190.0		# soft transition into the grasslands
const SE_FOREST_DENSITY := 1.0			# tree density inside the forest

# Two winding forest paths (tree-free corridors with a soft woodland track colour).
const FOREST_PATHS := [
	[Vector2(300.0, 780.0), Vector2(560.0, 900.0), Vector2(760.0, 1120.0), Vector2(980.0, 1230.0), Vector2(1150.0, 1480.0), Vector2(1300.0, 1700.0), Vector2(1550.0, 1900.0)],
	[Vector2(1050.0, 420.0), Vector2(1180.0, 640.0), Vector2(1400.0, 840.0), Vector2(1560.0, 1080.0), Vector2(1650.0, 1350.0), Vector2(1750.0, 1600.0)],
]

# --- streams (natural waterways) ------------------------------------------
# Every stream starts at a high source and is routed downhill through real terrain
# valleys to the sea (the Terrain system finds the route on the heightfield).
# width = half width of the water surface in metres. Terrain carves a channel and
# natural banks around every stream; WorldStreams draws the water ribbon.
# The optional 'guide' line only nudges the route toward a region of the island
# (the stream still follows real downhill terrain inside that region).
const STREAMS := [
	{"id": "stream_west", "name": "West River", "width": 6.5, "source": Vector2(-850.0, -750.0),
		"guide": [Vector2(-850.0, -750.0), Vector2(-1100.0, -100.0), Vector2(-1250.0, 650.0), Vector2(-1650.0, 1100.0), Vector2(-2200.0, 1550.0), Vector2(-2700.0, 2000.0)]},
	{"id": "stream_south", "name": "South River", "width": 6.0, "source": Vector2(-1450.0, 150.0),
		"guide": [Vector2(-1450.0, 150.0), Vector2(-1000.0, 650.0), Vector2(-500.0, 1050.0), Vector2(0.0, 1400.0), Vector2(270.0, 1850.0), Vector2(650.0, 2350.0), Vector2(1000.0, 2850.0)]},
	{"id": "stream_forest", "name": "Great Forest River", "width": 7.5, "source": Vector2(1150.0, -900.0),
		"guide": [Vector2(1150.0, -900.0), Vector2(1000.0, -100.0), Vector2(1080.0, 500.0), Vector2(1180.0, 1150.0), Vector2(1060.0, 1400.0), Vector2(1180.0, 1750.0), Vector2(1450.0, 2250.0), Vector2(1800.0, 2850.0)]},
	{"id": "stream_north", "name": "North River", "width": 6.5, "source": Vector2(-300.0, -1500.0),
		"guide": [Vector2(-300.0, -1500.0), Vector2(-800.0, -1400.0), Vector2(-1290.0, -1020.0), Vector2(-1750.0, -900.0), Vector2(-2350.0, -1100.0), Vector2(-2850.0, -1250.0)]},
	{"id": "stream_east", "name": "East River", "width": 6.0, "source": Vector2(1000.0, -1100.0),
		"guide": [Vector2(1000.0, -1100.0), Vector2(1400.0, -800.0), Vector2(1650.0, -400.0), Vector2(1900.0, 50.0), Vector2(2350.0, 200.0), Vector2(2850.0, 250.0)]},
]

# All terrain pads in one list: [id, center, flat radius, blend].
static func pad_plan(village_flat_radius: float, village_blend: float) -> Array:
	var pads: Array = [
		{"id": "village", "center": VILLAGE_SITE, "flat_radius": village_flat_radius, "blend": village_blend},
		{"id": "tower", "center": TOWER_CENTER, "flat_radius": TOWER_PAD_RADIUS, "blend": TOWER_PAD_BLEND},
		{"id": "city", "center": TOWER_CENTER, "flat_radius": 214.0, "blend": 55.0},
		{"id": "portal", "center": PORTAL_SITE, "flat_radius": 15.0, "blend": 14.0},
	]
	for s in SITES:
		pads.append({"id": s["id"], "center": s["pos"], "flat_radius": SITE_FLAT_RADIUS, "blend": SITE_BLEND})
	return pads

# Shortest distance from a point to a polyline (used for forest paths and tests).
static func polyline_distance(p: Vector2, pts: Array) -> float:
	var best := 1e9
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best

# Distance to the nearest forest path (0 = on a path, large = far from all paths).
static func forest_path_distance(p: Vector2) -> float:
	var best := 1e9
	for path in FOREST_PATHS:
		best = minf(best, polyline_distance(p, path))
	return best
