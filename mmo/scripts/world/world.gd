class_name World
extends Node3D
# The playable world (World Prototype 002): a great island of 6.4 km surrounded by water,
# with separate systems that never merge into each other:
#   Terrain      - chunked organic island ground with grass/rock materials (terrain.gd)
#   WorldWater   - ocean water plane around the island (water.gd)
#   WorldStreams - stream water ribbons along the carved waterways (streams.gd)
#   WorldSites   - central black tower placeholder + future settlement sites (world_sites.gd)
#   VegetationSystem - independent tree objects using the tree asset pack
#   EnvironmentObjectSystem - independent rock objects (scripts/world/environment_objects/)
#   Village      - the existing village prototype, unchanged, at WorldLayout.VILLAGE_SITE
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
var village: Village
var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var kill_y := -25.0		# players below this height go back to the spawn point

func _ready() -> void:
	_build_sky_and_sun()
	_build_terrain()
	_build_water()
	_build_streams()
	_build_sites()
	_build_vegetation()
	_build_environment_objects()
	_build_village()

func get_spawn_position() -> Vector3:
	return terrain.spawn_position()

func ground_height(x: float, z: float) -> float:
	return terrain.height_at(x, z)

func _build_sky_and_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.20, 0.42, 0.82)
	sky_mat.sky_horizon_color = Color(0.72, 0.83, 0.94)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.18, 0.30, 0.38)
	sky_mat.ground_horizon_color = Color(0.72, 0.83, 0.94)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.fog_enabled = true
	env.fog_light_color = Color(0.70, 0.82, 0.94)
	env.fog_density = 0.003
	env.fog_sky_affect = 0.15
	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = env
	add_child(world_environment)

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

func _build_village() -> void:
	village = Village.new()
	village.name = "Village"
	add_child(village)
	village.build(terrain)
