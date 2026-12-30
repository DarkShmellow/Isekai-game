class_name World
extends Dimension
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
var distant_tree_lod := true	# graphics setting "Distant Tree LOD" (ON = far trees use the far LOD)

var build_timing := false		# set before add_child to print build times (profiling tool)

func _ready() -> void:
	dimension_id = "world_island"
	var t0 := Time.get_ticks_usec()
	_build_sky_and_sun()
	_timed("sky", t0)
	_build_terrain()
	_timed("terrain", t0)
	_build_water()
	_build_streams()
	_timed("water", t0)
	_build_sites()
	_build_village()
	_timed("village", t0)
	_build_city()
	_timed("city", t0)
	_build_vegetation()
	_timed("vegetation", t0)
	_build_environment_objects()
	_timed("rocks", t0)
	_build_grass()
	_build_ground_cover()
	_timed("grass_cover", t0)
	_build_portal()
	_timed("portal", t0)

var _last_t := 0

func _timed(label: String, _t0: int) -> void:
	var now := Time.get_ticks_usec()
	if build_timing:
		print("BUILD_TIME ", label, " ms=", snappedf(float(now - (_last_t if _last_t > 0 else now)) / 1000.0, 0.1))
	_last_t = now

func get_spawn_position(_spawn_id := "") -> Vector3:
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

# Graphics settings hook: the island culling (trees, rocks, terrain, grass, cover)
# follows the camera far plane (render distance), so a lower render distance really
# removes far objects from the frame and from collision.
func apply_graphics_settings(_settings: Dictionary, camera: Camera3D) -> void:
	if camera == null:
		return
	var far := camera.far
	if vegetation != null:
		vegetation.update_visibility(camera.global_position, far, camera)
	if env_objects != null:
		env_objects.update_visibility(camera.global_position, far, camera)
	if terrain != null:
		terrain.update_visibility(camera.global_position, far)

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
	terrain.build_timing = build_timing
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
	# This portal leads to ONE fixed destination (see PortalLink).
	portal.set_link(PortalLink.PORTAL_AURELIA_SOUTH)

func _build_village() -> void:
	village = Village.new()
	village.name = "Village"
	add_child(village)
	village.build(terrain)
