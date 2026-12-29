class_name World
extends Node3D
# The playable world (World Prototype 002 + World Visual Overhaul 001): a great island
# of 6.4 km surrounded by water, with separate systems that never merge into each other:
#   Terrain      - chunked organic island ground with anime grass/rock materials (terrain.gd)
#   WorldWater   - stylized anime sea around the island (water.gd)
#   WorldStreams - stream water ribbons along the carved waterways (streams.gd)
#   WorldSites   - central black tower placeholder + future settlement sites (world_sites.gd)
#   VegetationSystem - independent tree objects using the tree asset pack
#   EnvironmentObjectSystem - independent rock objects (scripts/world/environment_objects/)
#   GrassField   - wind-swept anime grass tiles around the player (scripts/visual/grass_field.gd)
#   GroundCover  - flowers, ferns, bushes, mushrooms around the player (scripts/visual/ground_cover.gd)
#   Village      - the existing village prototype, unchanged, at WorldLayout.VILLAGE_SITE
# Visual direction: scripts/visual/anime_style.gd (cel shading, cool violet shade, ink
# outlines on trees and rocks, warm sun and painted sky).
# Everything is deterministic for a given world_seed, so the same seed gives the same map.

@export var world_seed := 20261225
@export var terrain_size := WorldLayout.WORLD_SIZE
@export var terrain_cells := WorldLayout.TERRAIN_CELLS
@export var tree_count := 5200
@export var rock_count := 1100

const WATER_LEVEL := WorldLayout.SEA_LEVEL

var terrain: Terrain
var water_system: WorldWater
var water: MeshInstance3D
var streams: WorldStreams
var sites: WorldSites
var vegetation: VegetationSystem
var env_objects: EnvironmentObjectSystem
var grass: GrassField
var ground_cover: GroundCover
var village: Village
var city: City
var portal: PortalStructure
var sun: DirectionalLight3D
var fill_light: DirectionalLight3D
var world_environment: WorldEnvironment
var distant_tree_lod := true	# graphics setting "Distant Tree LOD" (ON = far trees use the far LOD)
var kill_y := -25.0		# players below this height go back to the spawn point

func _ready() -> void:
	_build_sky_and_sun()
	_build_terrain()
	_build_water()
	_build_streams()
	_build_sites()
	_build_village()
	_build_city()
	_build_vegetation()
	_build_environment_objects()
	_build_grass()
	_build_ground_cover()
	_build_portal()

func get_spawn_position() -> Vector3:
	return terrain.spawn_position()

func ground_height(x: float, z: float) -> float:
	return terrain.height_at(x, z)

func _build_sky_and_sun() -> void:
	# Warm sun, cool fill light, painted anime fantasy sky and graded environment.
	# Shared with the visual test area: see AnimeStyle.build_sky_and_lights.
	var rig: Dictionary = AnimeStyle.build_sky_and_lights(self)
	sun = rig["sun"] as DirectionalLight3D
	fill_light = rig["fill"] as DirectionalLight3D
	world_environment = rig["world_environment"] as WorldEnvironment

# Graphics setting "Distant Tree LOD": ON = automatic far LOD for trees; OFF = every
# drawn tree keeps its full-detail model. Other LOD systems (rocks, terrain) are not changed.
func set_distant_tree_lod(enabled: bool) -> void:
	distant_tree_lod = enabled
	if vegetation != null:
		vegetation.set_distant_tree_lod(enabled)

func _build_terrain() -> void:
	terrain = Terrain.new()
	terrain.name = "Terrain"
	terrain.size = terrain_size
	terrain.cells = terrain_cells
	terrain.noise_seed = world_seed
	terrain.sea_level = WATER_LEVEL
	add_child(terrain)

func _build_water() -> void:
	water_system = WorldWater.new()
	water_system.name = "WaterSystem"
	add_child(water_system)
	water_system.build(terrain_size * WorldLayout.WATER_PLANE_MARGIN, WATER_LEVEL)
	water = water_system.mesh_instance

func _build_streams() -> void:
	streams = WorldStreams.new()
	streams.name = "Streams"
	add_child(streams)
	streams.build(terrain)

func _build_sites() -> void:
	sites = WorldSites.new()
	sites.name = "WorldSites"
	add_child(sites)
	sites.build(terrain)

func _build_vegetation() -> void:
	vegetation = VegetationSystem.new()
	vegetation.name = "Vegetation"
	add_child(vegetation)
	vegetation.build(terrain, sites, world_seed + 7, tree_count)

func _build_environment_objects() -> void:
	env_objects = EnvironmentObjectSystem.new()
	env_objects.name = "EnvironmentObjects"
	add_child(env_objects)
	env_objects.build(terrain, sites, world_seed + 29, rock_count)

func _build_grass() -> void:
	grass = GrassField.new()
	grass.name = "GrassField"
	add_child(grass)
	grass.build(terrain, Callable(self, "_ground_blocked"))

func _build_ground_cover() -> void:
	ground_cover = GroundCover.new()
	ground_cover.name = "GroundCover"
	add_child(ground_cover)
	ground_cover.build(terrain, world_seed + 53, Callable(self, "_ground_blocked"))

# World rule (World City Update 001 cleanup): no grass, flowers, bushes or tall grass
# inside the city, in the black circle, on the portal dais, inside buildings or on roads.
func _ground_blocked(x: float, z: float) -> bool:
	if city != null and city.blocks_ground(x, z):
		return true
	if village != null and village.blocks_ground(x, z):
		return true
	return false

func _build_city() -> void:
	city = City.new()
	city.name = "City"
	add_child(city)
	city.build(terrain)

func _build_portal() -> void:
	portal = PortalStructure.new()
	portal.name = "PortalPlaceholder"
	add_child(portal)
	portal.build(terrain, WorldLayout.PORTAL_SITE, 0.0)

func _build_village() -> void:
	village = Village.new()
	village.name = "Village"
	add_child(village)
	village.build(terrain)
