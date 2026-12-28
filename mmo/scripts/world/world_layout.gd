class_name WorldLayout
extends RefCounted
# The shared plan of the huge island world (World Prototype 001).
# One place for the numbers that Terrain, WorldSites, VegetationSystem and the tools need.
# World coordinates: origin (0, 0) = exact map centre, x = east, z = south. Units: metres.
# Nothing here draws or spawns anything; it only holds plain data.

# Terrain square and chunk grid. Cell size = WORLD_SIZE / TERRAIN_CELLS = 8 m.
const WORLD_SIZE := 1600.0			# terrain square side (-800 .. 800)
const TERRAIN_CELLS := 200			# quads per side
const CHUNK_CELLS := 20				# cells per terrain chunk -> 10 x 10 chunks of 160 m
const SEA_LEVEL := 0.0
const WATER_DEPTH := 9.0			# land sinks to this depth under the sea

# Island shape: full-height land inside FULL_RADIUS, sea outside EDGE_RADIUS,
# plus an irregular coastline (COAST_NOISE) and a gentle domain warp.
const ISLAND_FULL_RADIUS := 560.0
const ISLAND_EDGE_RADIUS := 690.0
const ISLAND_COAST_NOISE := 45.0
const ISLAND_WARP := 55.0

# --- future central tower placeholder -------------------------------------
# The black circle sits at the exact map centre (0, 0). It is only a visual
# footprint marker: no tower, no buildings, no trees, no rocks, no decorations.
const TOWER_CENTER := Vector2(0.0, 0.0)
const TOWER_RADIUS := 60.0			# black circle radius (120 m diameter)
const TOWER_PAD_RADIUS := 66.0		# level ground under and just around the circle
const TOWER_PAD_BLEND := 30.0		# gentle blend back into the hills
const TOWER_CLEAR_RADIUS := 72.0	# no trees or rocks inside this radius

# --- existing village prototype -------------------------------------------
# The village from the earlier milestones is kept exactly as it is, but it now
# stands at this site on the big island instead of at the map centre.
const VILLAGE_SITE := Vector2(-360.0, 300.0)

# --- future village settlement sites --------------------------------------
# Empty, flat, dry and tree-free ground for future villages. Nothing is built
# on them in this update. reserve_radius keeps trees and rocks out of the site.
const SITES := [
	{"id": "site_north", "name": "North Field", "pos": Vector2(320.0, -340.0),
		"flat_radius": 44.0, "blend": 26.0, "reserve_radius": 60.0},
	{"id": "site_east", "name": "East Field", "pos": Vector2(280.0, 380.0),
		"flat_radius": 44.0, "blend": 26.0, "reserve_radius": 60.0},
	{"id": "site_west", "name": "West Field", "pos": Vector2(-260.0, -410.0),
		"flat_radius": 44.0, "blend": 26.0, "reserve_radius": 60.0},
]

# All terrain pads in one list: [id, center, flat radius, blend].
static func pad_plan(village_flat_radius: float, village_blend: float) -> Array:
	var pads: Array = [
		{"id": "village", "center": VILLAGE_SITE, "flat_radius": village_flat_radius, "blend": village_blend},
		{"id": "tower", "center": TOWER_CENTER, "flat_radius": TOWER_PAD_RADIUS, "blend": TOWER_PAD_BLEND},
	]
	for s in SITES:
		pads.append({"id": s["id"], "center": s["pos"], "flat_radius": s["flat_radius"], "blend": s["blend"]})
	return pads
