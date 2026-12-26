class_name World
extends Node3D
# The playable world: sky, sun, terrain island, water, scattered woodland and the village.
# Everything is deterministic for a given world_seed, so the same seed gives the same map.

@export var world_seed := 20261225
@export var terrain_size := 256.0
@export var terrain_cells := 128
@export var tree_count := 120
@export var rock_count := 55

const WATER_LEVEL := 0.0

var terrain: Terrain
var props: PropScatter
var village: Village
var water: MeshInstance3D
var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var kill_y := -25.0		# players below this height go back to the spawn point

func _ready() -> void:
	_build_sky_and_sun()
	_build_terrain()
	_build_water()
	_build_props()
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
	terrain.collision_layer = 1
	terrain.collision_mask = 0
	add_child(terrain)

func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(terrain_size * 2.2, terrain_size * 2.2)
	water = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.position.y = WATER_LEVEL
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.44, 0.66, 0.78)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic = 0.15
	mat.metallic_specular = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	water.material_override = mat
	add_child(water)

func _build_props() -> void:
	props = PropScatter.new()
	props.name = "Props"
	add_child(props)
	props.scatter(terrain, tree_count, rock_count, world_seed + 7, VillageLayout.CLEAR_RADIUS)

func _build_village() -> void:
	village = Village.new()
	village.name = "Village"
	add_child(village)
	village.build(terrain)
