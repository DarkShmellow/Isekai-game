class_name Terrain
extends Node3D
# The Great Island terrain (World Prototype 002). Built in code as a grid of
# TerrainChunk bodies: every chunk has its own mesh and its own trimesh collision,
# so far chunks can be hidden and the 6.4 km world stays light enough for phones.
# height_at(x, z) gives the exact ground height at any point, including pads and
# carved stream channels; the collision mesh is built from the same height grid.
#
# Landscape: an organic 6.4 km island with rolling hills, curved mountain ridges in
# the north and west, plateaus, valleys, a lower forest basin in the south-east and
# steep coastal cliffs on some stretches of the coast. Ordinary terrain is kept to
# climbable slopes by a slope limiter; only cliff zones stay steep.
#
# Materials: vertex colours blend lush valley grass, open meadow grass, dry upland
# grass, darker forest floor, soil patches, rock on steep ground, alpine stone, sand
# at the shore and the existing village dirt, plus a subtle tiled ground detail
# texture (Assets/terrain/ground_detail.png) so grass and rock do not look flat.
# Trees, rocks, streams, buildings and water are NOT part of the terrain.

@export var size := WorldLayout.WORLD_SIZE
@export var cells := WorldLayout.TERRAIN_CELLS
@export var chunk_cells := WorldLayout.CHUNK_CELLS
@export var noise_seed := 20261225
@export var sea_level := WorldLayout.SEA_LEVEL
@export var spawn_flat_radius := VillageLayout.FLAT_RADIUS
@export var spawn_flat_blend := VillageLayout.FLAT_BLEND
@export var dirt_blend := 0.92

const DEPTH_UNDER_WATER := WorldLayout.WATER_DEPTH
const MAX_CLIMB_SLOPE := 0.36		# max rise / run per grid axis on ordinary climbable terrain
const SLOPE_PASSES := 24
const CLIFF_KEEP := 0.5			# cliff mask above this keeps a steep cliff face
const STREAM_WATER_DEPTH := 1.2		# water depth over the carved stream bed
const STREAM_BANK := 7.0			# width of the bank rise beside the water
const STREAM_STEP := 6.0			# sample spacing along a stream

# Ground palette (final environment materials, easy to recolour later).
const COLOR_GRASS_LUSH := Color(0.23, 0.55, 0.18)
const COLOR_GRASS_MEADOW := Color(0.42, 0.66, 0.22)
const COLOR_GRASS_DRY := Color(0.66, 0.70, 0.31)
const COLOR_FOREST_FLOOR := Color(0.18, 0.36, 0.15)
const COLOR_SOIL := Color(0.52, 0.39, 0.25)
const COLOR_ROCK := Color(0.57, 0.55, 0.54)
const COLOR_CLIFF := Color(0.46, 0.43, 0.42)
const COLOR_ALPINE := Color(0.72, 0.70, 0.69)
const COLOR_SAND := Color(0.86, 0.80, 0.61)
const COLOR_SEABED := Color(0.24, 0.41, 0.42)

# Black placeholder at the exact map centre (future tower site).
const COLOR_TOWER_BLACK := Color(0.025, 0.025, 0.028)

const GROUND_TEXTURE_PATH := "res://Assets/terrain/ground_detail.png"
const GROUND_UV_SCALE := 14.0		# metres per detail texture tile

var chunks: Array[TerrainChunk] = []
var chunks_per_side := 0
var cell_size := 10.0
var half_size := 3200.0
var pads: Array = []				# [{id, center, flat_radius, blend, height}]
var stream_samples: Array = []		# [{id, name, width, samples: PackedVector3Array}]

var _hills := FastNoiseLite.new()
var _hills2 := FastNoiseLite.new()
var _ridges := FastNoiseLite.new()
var _ridge2 := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _detail2 := FastNoiseLite.new()
var _region := FastNoiseLite.new()
var _flats := FastNoiseLite.new()
var _valley := FastNoiseLite.new()
var _rolling := FastNoiseLite.new()
var _plateau := FastNoiseLite.new()
var _warp := FastNoiseLite.new()
var _warp2 := FastNoiseLite.new()
var _coast := FastNoiseLite.new()
var _coast_detail := FastNoiseLite.new()
var _cliff := FastNoiseLite.new()
var _moist := FastNoiseLite.new()
var _biome := FastNoiseLite.new()
var _rock := FastNoiseLite.new()
var _forest_edge := FastNoiseLite.new()
var _route_noise := FastNoiseLite.new()

var _spawn_center := WorldLayout.VILLAGE_SITE
var _spawn_height := 0.0
var _grid := PackedFloat32Array()		# (cells + 1)^2 final heights
var _cliff_grid := PackedFloat32Array()	# 0..1 cliff zone mask per grid point
var _stream_dist := PackedFloat32Array()	# distance to nearest stream centre per grid point
var _built := false
var _terrain_mat: ShaderMaterial
var _vis_timer := 0.0

func _ready() -> void:
	build()

func _process(delta: float) -> void:
	# Distance-based visibility: hide far terrain chunks now and then (not every frame).
	_vis_timer -= delta
	if _vis_timer > 0.0:
		return
	_vis_timer = 0.25
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	update_visibility(cam.global_position, cam.far)

var build_timing := false

func build() -> void:
	if _built:
		return
	_built = true
	cell_size = size / float(cells)
	half_size = size * 0.5
	var t0 := Time.get_ticks_usec()
	_setup_noise()
	_build_heightfield()
	var t1 := Time.get_ticks_usec()
	_build_chunks()
	var t2 := Time.get_ticks_usec()
	if build_timing:
		print("TERRAIN_TIME heightfield_ms=", snappedf(float(t1 - t0) / 1000.0, 0.1), " chunks_ms=", snappedf(float(t2 - t1) / 1000.0, 0.1))
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		update_visibility(cam.global_position, cam.far)

func spawn_position() -> Vector3:
	return Vector3(_spawn_center.x, _spawn_height + 0.05, _spawn_center.y)

func spawn_point_xz() -> Vector2:
	return _spawn_center

# Height of a named pad (village, tower, or a settlement site id).
func pad_height(pad_id: String) -> float:
	for p in pads:
		if p["id"] == pad_id:
			return float(p["height"])
	return 0.0

func pad_center(pad_id: String) -> Vector2:
	for p in pads:
		if p["id"] == pad_id:
			return p["center"] as Vector2
	return Vector2.ZERO

# Ground height at any point (bilinear on the height grid, including the pads,
# the carved stream channels and the banks).
func height_at(x: float, z: float) -> float:
	return _sample_grid(x, z)

# Steepness at a point: rise in metres per metre.
func slope_at(x: float, z: float) -> float:
	var dx := height_at(x + 0.75, z) - height_at(x - 0.75, z)
	var dz := height_at(x, z + 0.75) - height_at(x, z - 0.75)
	return Vector2(dx, dz).length() / 1.5

# True where the coast is a real cliff (steep rock face down to the sea).
func cliff_at(x: float, z: float) -> float:
	var wx := x + _warp.get_noise_2d(x, z) * WorldLayout.ISLAND_WARP
	var wz := z + _warp.get_noise_2d(x + 413.7, z - 271.3) * WorldLayout.ISLAND_WARP
	var coast_n := _coast.get_noise_2d(wx * 0.82, wz * 0.82) * WorldLayout.ISLAND_COAST_VARIATION \
		+ _coast_detail.get_noise_2d(x * 0.9, z * 0.9) * WorldLayout.ISLAND_COAST_DETAIL
	var inland := WorldLayout.ISLAND_BASE_RADIUS + coast_n - Vector2(wx, wz).length()
	return _cliff_factor(wx, wz, inland)

# Distance from a point to the nearest stream centre line (big when far away).
func stream_distance(x: float, z: float) -> float:
	if _stream_dist.is_empty():
		return 1e9
	return _sample_grid_array(_stream_dist, x, z)

# True where water flows (inside the carved stream channel).
func is_stream_water(x: float, z: float) -> bool:
	for s in stream_samples:
		var w: float = float(s["width"]) - 0.5
		for p in (s["samples"] as PackedVector3Array):
			if absf(p.x - x) <= w and absf(p.z - z) <= w and Vector2(p.x - x, p.z - z).length() <= w:
				return true
	return false

# Basic height/slope colour (grass low, dry grass uplands, rock on steep ground, sand shore).
func surface_color(h: float, normal_y: float) -> Color:
	var slope := 1.0 - normal_y
	var c := COLOR_GRASS_LUSH.lerp(COLOR_GRASS_MEADOW, clampf((h - 4.0) / 22.0, 0.0, 1.0))
	c = c.lerp(COLOR_GRASS_DRY, smoothstep(0.45, 0.78, slope) * 0.0 + smoothstep(26.0, 62.0, h) * 0.6)
	c = c.lerp(COLOR_ROCK, smoothstep(0.42, 0.72, slope))
	c = c.lerp(COLOR_CLIFF, smoothstep(0.85, 1.5, slope) * 0.8)
	c = c.lerp(COLOR_ALPINE, smoothstep(92.0, 128.0, h) * 0.8)
	c = c.lerp(COLOR_SAND, 1.0 - smoothstep(0.6, 2.6, h))
	if h < sea_level:
		c = c.lerp(COLOR_SEABED, smoothstep(0.0, -4.0, h) * 0.7)
	return c

# Dirt strength 0..1 (existing village plaza and roads), with a little noise on the edges.
func dirt_at(x: float, z: float) -> float:
	var local := Vector2(x, z) - _spawn_center
	var base := VillageLayout.dirt_strength(local)
	if base <= 0.0:
		return 0.0
	var n := _detail.get_noise_2d(x * 2.2, z * 2.2)
	return clampf(base + n * 0.22 * (1.0 - base * 0.5), 0.0, 1.0)

# Final ground colour at a point: biome grass/soil/rock blends plus village dirt.
func ground_color(x: float, z: float, h: float, normal_y: float) -> Color:
	var slope := 1.0 - normal_y
	var moisture := _moist.get_noise_2d(x, z)			# -1..1
	var patch := _biome.get_noise_2d(x, z)				# -1..1
	# Grass: lush in wet valleys, medium on meadows, drier on open high ground.
	var grass := COLOR_GRASS_LUSH.lerp(COLOR_GRASS_MEADOW, clampf(0.42 + 0.42 * moisture + clampf((h - 6.0) / 46.0, 0.0, 1.0) * 0.32, 0.0, 1.0))
	grass = grass.lerp(COLOR_GRASS_DRY, clampf(smoothstep(0.10, 0.55, patch) * (0.25 + smoothstep(10.0, 46.0, h) * 0.75), 0.0, 0.85))
	# Great Forest floor: darker and mossier inside the south-east forest.
	var forest_w := forest_amount(x, z)
	var damp := 1.0 - smoothstep(4.0, 26.0, stream_distance(x, z))
	grass = grass.lerp(COLOR_FOREST_FLOOR, forest_w * 0.68)
	grass = grass.lerp(COLOR_FOREST_FLOOR, damp * 0.35)
	# Soil: rocky patches on mid slopes, forest paths, stream banks.
	var soil_w := smoothstep(0.30, 0.65, _rock.get_noise_2d(x, z) * 0.55 + slope * 1.25) * 0.6
	if forest_w > 0.15:
		var pd := WorldLayout.forest_path_distance(Vector2(x, z))
		soil_w = maxf(soil_w, (1.0 - smoothstep(1.5, 4.5, pd)) * forest_w * 0.9)
	soil_w = maxf(soil_w, damp * 0.45)
	var c := grass.lerp(COLOR_SOIL, clampf(soil_w, 0.0, 0.9))
	# Rock on steep ground, cliff stone on real cliffs, alpine stone on high peaks.
	c = c.lerp(COLOR_ROCK, smoothstep(0.42, 0.72, slope))
	c = c.lerp(COLOR_CLIFF, smoothstep(0.85, 1.5, slope) * 0.85)
	c = c.lerp(COLOR_ALPINE, smoothstep(88.0, 126.0, h) * 0.8)
	# Sand only in a narrow band at the sea shore, darker sea bed under water.
	c = c.lerp(COLOR_SAND, (1.0 - smoothstep(0.25, 1.15, h)) * 0.85)
	if h < sea_level:
		c = c.lerp(COLOR_SEABED, smoothstep(0.0, -4.0, h) * 0.75)
	# Existing village dirt roads and plaza.
	var d := dirt_at(x, z)
	if d > 0.0:
		var local := Vector2(x, z) - _spawn_center
		var dirt := VillageLayout.DIRT_COLOR.lerp(VillageLayout.PLAZA_COLOR, 1.0 - smoothstep(6.0, 9.0, local.length()))
		c = c.lerp(dirt, d * dirt_blend)
	return c

# 0..1 amount of Great Forest floor at a point (irregular edge, soft feather).
func forest_amount(x: float, z: float) -> float:
	var d := Vector2(x - WorldLayout.SE_FOREST_CENTER.x, z - WorldLayout.SE_FOREST_CENTER.y).length()
	var edge := WorldLayout.SE_FOREST_RADIUS + _forest_edge.get_noise_2d(x, z) * WorldLayout.SE_FOREST_WOBBLE
	return 1.0 - smoothstep(edge - WorldLayout.SE_FOREST_FEATHER, edge + 60.0, d)

# Distance-based visibility for the terrain chunks. `max_dist` is the camera far plane.
func update_visibility(cam_pos: Vector3, max_dist: float) -> void:
	var reach := maxf(max_dist, 60.0) + 24.0
	# Collision stays on further than drawing (the player moves fast with FAST, and the
	# main landmarks are kept solid from every point of the island), but far terrain
	# chunks no longer take part in physics.
	var solid_reach := maxf(reach + 120.0, 640.0)
	for c in chunks:
		var a := c.aabb
		var q := Vector3(
			clampf(cam_pos.x, a.position.x, a.end.x),
			clampf(cam_pos.y, a.position.y, a.end.y),
			clampf(cam_pos.z, a.position.z, a.end.z))
		var d := q.distance_to(cam_pos)
		c.mesh_instance.visible = d <= reach
		if c.shape_node != null:
			var solid := d <= solid_reach
			if c.shape_node.disabled == solid:
				c.shape_node.set_deferred("disabled", not solid)

# ---------------------------------------------------------------------------

func _setup_noise() -> void:
	_hills.seed = noise_seed
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 0.00055
	_hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	_hills.fractal_octaves = 4
	_hills.fractal_gain = 0.45

	_hills2.seed = noise_seed + 41
	_hills2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills2.frequency = 0.0014
	_hills2.fractal_type = FastNoiseLite.FRACTAL_FBM
	_hills2.fractal_octaves = 3
	_hills2.fractal_gain = 0.45

	_ridges.seed = noise_seed + 17
	_ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ridges.frequency = 0.00062
	_ridges.fractal_type = FastNoiseLite.FRACTAL_FBM
	_ridges.fractal_octaves = 2
	_ridges.fractal_gain = 0.5

	_ridge2.seed = noise_seed + 59
	_ridge2.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ridge2.frequency = 0.00115
	_ridge2.fractal_type = FastNoiseLite.FRACTAL_FBM
	_ridge2.fractal_octaves = 2
	_ridge2.fractal_gain = 0.5

	_detail.seed = noise_seed + 101
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail.frequency = 0.028
	_detail.fractal_type = FastNoiseLite.FRACTAL_FBM
	_detail.fractal_octaves = 2

	_detail2.seed = noise_seed + 211
	_detail2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail2.frequency = 0.010
	_detail2.fractal_type = FastNoiseLite.FRACTAL_FBM
	_detail2.fractal_octaves = 2

	_region.seed = noise_seed + 307
	_region.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_region.frequency = 0.00042
	_region.fractal_type = FastNoiseLite.FRACTAL_FBM
	_region.fractal_octaves = 2

	_flats.seed = noise_seed + 409
	_flats.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_flats.frequency = 0.00085
	_flats.fractal_type = FastNoiseLite.FRACTAL_FBM
	_flats.fractal_octaves = 2

	_valley.seed = noise_seed + 433
	_valley.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_valley.frequency = 0.00075
	_valley.fractal_type = FastNoiseLite.FRACTAL_FBM
	_valley.fractal_octaves = 2

	_rolling.seed = noise_seed + 449
	_rolling.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_rolling.frequency = 0.0075
	_rolling.fractal_type = FastNoiseLite.FRACTAL_FBM
	_rolling.fractal_octaves = 2
	_rolling.fractal_gain = 0.45

	_plateau.seed = noise_seed + 467
	_plateau.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_plateau.frequency = 0.00095
	_plateau.fractal_type = FastNoiseLite.FRACTAL_NONE

	_warp.seed = noise_seed + 601
	_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_warp.frequency = 0.00045
	_warp.fractal_type = FastNoiseLite.FRACTAL_FBM
	_warp.fractal_octaves = 2

	_warp2.seed = noise_seed + 641
	_warp2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_warp2.frequency = 0.0011
	_warp2.fractal_type = FastNoiseLite.FRACTAL_FBM
	_warp2.fractal_octaves = 2

	_coast.seed = noise_seed + 503
	_coast.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_coast.frequency = 0.00075
	_coast.fractal_type = FastNoiseLite.FRACTAL_FBM
	_coast.fractal_octaves = 3
	_coast.fractal_gain = 0.5

	_coast_detail.seed = noise_seed + 521
	_coast_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_coast_detail.frequency = 0.0028
	_coast_detail.fractal_type = FastNoiseLite.FRACTAL_FBM
	_coast_detail.fractal_octaves = 2

	_cliff.seed = noise_seed + 563
	_cliff.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_cliff.frequency = 0.0011
	_cliff.fractal_type = FastNoiseLite.FRACTAL_FBM
	_cliff.fractal_octaves = 2
	_cliff.fractal_gain = 0.45

	_moist.seed = noise_seed + 701
	_moist.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_moist.frequency = 0.0018
	_moist.fractal_type = FastNoiseLite.FRACTAL_FBM
	_moist.fractal_octaves = 2

	_biome.seed = noise_seed + 733
	_biome.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_biome.frequency = 0.0013
	_biome.fractal_type = FastNoiseLite.FRACTAL_FBM
	_biome.fractal_octaves = 2

	_rock.seed = noise_seed + 769
	_rock.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_rock.frequency = 0.004
	_rock.fractal_type = FastNoiseLite.FRACTAL_FBM
	_rock.fractal_octaves = 2

	_forest_edge.seed = noise_seed + 811
	_forest_edge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_forest_edge.frequency = 0.0016
	_forest_edge.fractal_type = FastNoiseLite.FRACTAL_FBM
	_forest_edge.fractal_octaves = 2

	_route_noise.seed = noise_seed + 853
	_route_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_route_noise.frequency = 0.0026
	_route_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_route_noise.fractal_octaves = 2

# Build the whole heightfield: raw organic terrain, slope limiter, stream carving, pads.
func _build_heightfield() -> void:
	var n := cells + 1
	_grid.resize(n * n)
	_cliff_grid.resize(n * n)
	_stream_dist.resize(n * n)
	_stream_dist.fill(1e9)
	for iz in n:
		var z := -half_size + iz * cell_size
		var row := iz * n
		for ix in n:
			var x := -half_size + ix * cell_size
			var wx := x + _warp.get_noise_2d(x, z) * WorldLayout.ISLAND_WARP
			var wz := z + _warp.get_noise_2d(x + 413.7, z - 271.3) * WorldLayout.ISLAND_WARP
			var coast_n := _coast.get_noise_2d(wx * 0.82, wz * 0.82) * WorldLayout.ISLAND_COAST_VARIATION \
				+ _coast_detail.get_noise_2d(x * 0.9, z * 0.9) * WorldLayout.ISLAND_COAST_DETAIL
			var inland := WorldLayout.ISLAND_BASE_RADIUS + coast_n - Vector2(wx, wz).length()
			var cw := _cliff_factor(wx, wz, inland)
			_cliff_grid[row + ix] = cw
			_grid[row + ix] = _raw_height_from(x, z, wx, wz, inland, cw)
	var ta := Time.get_ticks_usec()
	_limit_slopes()
	var tb := Time.get_ticks_usec()
	_setup_streams()
	var tc := Time.get_ticks_usec()
	_setup_pads()
	if build_timing:
		print("TERRAIN_TIME limits_ms=", snappedf(float(tb - ta) / 1000.0, 0.1), " streams_ms=", snappedf(float(tc - tb) / 1000.0, 0.1), " pads_ms=", snappedf(float(Time.get_ticks_usec() - tc) / 1000.0, 0.1))

func _cliff_factor(wx: float, wz: float, inland: float) -> float:
	if inland <= 0.0:
		return 0.0
	var near := 1.0 - smoothstep(180.0, 460.0, inland)
	if near <= 0.0:
		return 0.0
	var n := _cliff.get_noise_2d(wx, wz)
	return smoothstep(0.10, 0.36, n) * near

func _raw_height_from(x: float, z: float, wx: float, wz: float, inland: float, cw: float) -> float:
	if inland <= 0.0:
		return -DEPTH_UNDER_WATER * smoothstep(0.0, WorldLayout.COAST_SHELF, -inland)
	var span := lerpf(WorldLayout.COAST_BEACH_SPAN, WorldLayout.COAST_CLIFF_SPAN, cw)
	var s := clampf(inland / span, 0.0, 1.0)
	var hs := s * s * (3.0 - 2.0 * s)
	var land_h := _interior_height(x, z, wx, wz, cw, inland)
	land_h = maxf(land_h, 0.8)
	return land_h * hs

func _interior_height(x: float, z: float, wx: float, wz: float, cw: float, inland: float) -> float:
	# Rolling hills and medium undulation (domain warped, so nothing is square).
	var hills := _hills.get_noise_2d(wx, wz)
	var hills2 := _hills2.get_noise_2d(wx, wz)
	var relief := 0.35 + 0.65 * smoothstep(-0.45, 0.35, _flats.get_noise_2d(wx * 1.25, wz * 1.25))
	var base := 11.0 + hills * 15.0 * relief + hills2 * 5.0 * relief
	# Valleys and basins: gentle depressions between hills.
	var valley := smoothstep(0.12, 0.62, _valley.get_noise_2d(wx, wz))
	base -= valley * 6.5
	# Mountain belts: north, north-west, west and the north-east hills.
	var north := smoothstep(250.0, 1500.0, -z)
	var nw := smoothstep(300.0, 1500.0, (-x - z) * 0.7071)
	var west := smoothstep(650.0, 1800.0, -x)
	var east := smoothstep(850.0, 1900.0, x) * (0.30 + 0.45 * smoothstep(200.0, -900.0, z))
	var region_n := _region.get_noise_2d(wx * 1.3, wz * 1.3)
	var belt := maxf(maxf(north * 0.95, nw * 1.0), maxf(west * 0.85, east * 0.8)) + region_n * 0.38
	# The Great Forest basin in the south-east stays low and rolling.
	var fd := Vector2(x - WorldLayout.SE_FOREST_CENTER.x, z - WorldLayout.SE_FOREST_CENTER.y).length()
	var forest := 1.0 - smoothstep(WorldLayout.SE_FOREST_RADIUS - 180.0, WorldLayout.SE_FOREST_RADIUS + 220.0, fd)
	belt *= 1.0 - 0.88 * forest
	var mountain := clampf(smoothstep(0.32, 0.82, belt), 0.0, 1.0)
	# Curved mountain ridges from two warped ridge noises.
	var warpx := wx + _warp2.get_noise_2d(wx, wz) * 160.0
	var warpz := wz + _warp2.get_noise_2d(wx + 731.0, wz - 517.0) * 160.0
	var r1 := clampf(1.0 - absf(_ridges.get_noise_2d(warpx, warpz) * 1.45), 0.0, 1.0)
	var r2 := clampf(1.0 - absf(_ridge2.get_noise_2d(warpx + 700.0, warpz - 500.0) * 1.55), 0.0, 1.0)
	var crest := pow(r1, 2.2) * 0.74 + pow(r2, 2.4) * 0.26
	var peaks := crest * 112.0 * mountain
	# Soft plateaus in the west and south-west.
	var plateau_n := smoothstep(0.24, 0.52, _plateau.get_noise_2d(wx * 1.5, wz * 1.5))
	var plateau := plateau_n * 15.0 * clampf(west + nw * 0.5, 0.0, 1.0) * (1.0 - 0.7 * forest)
	# Rolling local hills (keeps the land natural and uneven, not a smooth bowl).
	var rolling := _rolling.get_noise_2d(x, z) * 5.0 * (0.55 + 0.45 * relief)
	# Rough detail in two sizes.
	var detail := _detail.get_noise_2d(x, z) * 0.9 + _detail2.get_noise_2d(x, z) * 2.2
	var h := base + peaks + plateau + rolling + detail * (0.55 + 0.45 * relief)
	# Higher rim near cliff coasts so the cliffs are tall, dramatic features.
	h += cw * smoothstep(0.0, 150.0, inland) * 8.0
	return h

# Keeps ordinary terrain to climbable slopes. Cliff zones keep their steep faces.
func _limit_slopes() -> void:
	var n := cells + 1
	var max_step := MAX_CLIMB_SLOPE * cell_size
	for _pass in SLOPE_PASSES:
		var changed := false
		for iz in n:
			var row := iz * n
			for ix in cells:
				var i := row + ix
				if _cliff_grid[i] > CLIFF_KEEP or _cliff_grid[i + 1] > CLIFF_KEEP:
					continue
				var a := _grid[i]
				var b := _grid[i + 1]
				if a < 0.0 and b < 0.0:
					continue
				var d := b - a
				if absf(d) > max_step:
					var fix := (absf(d) - max_step) * 0.5 * signf(d)
					_grid[i] = a + fix
					_grid[i + 1] = b - fix
					changed = true
		for iz in cells:
			var row := iz * n
			var row2 := row + n
			for ix in n:
				var i := row + ix
				var j := row2 + ix
				if _cliff_grid[i] > CLIFF_KEEP or _cliff_grid[j] > CLIFF_KEEP:
					continue
				var a := _grid[i]
				var b := _grid[j]
				if a < 0.0 and b < 0.0:
					continue
				var d := b - a
				if absf(d) > max_step:
					var fix := (absf(d) - max_step) * 0.5 * signf(d)
					_grid[i] = a + fix
					_grid[j] = b - fix
					changed = true
		if not changed:
			break

# Build every stream: find a natural downhill valley route from the source to the sea,
# get a falling surface height, carve the shallow channel and banks into the height grid
# and remember the samples for WorldStreams.
func _setup_streams() -> void:
	stream_samples.clear()
	for si in WorldLayout.STREAMS.size():
		var st: Dictionary = WorldLayout.STREAMS[si]
		var width: float = float(st["width"])
		var guide: Array = st.get("guide", [])
		var pts: PackedVector2Array = _stream_route(st["source"] as Vector2, si, guide)
		var count := pts.size()
		if count < 2:
			continue
		var surf := PackedFloat32Array()
		surf.resize(count)
		var prev := 1e9
		for i in count:
			var p := pts[i]
			var h := _sample_grid(p.x, p.y)
			if i == 0:
				prev = h + 0.25
			else:
				prev = minf(h, prev - 0.008)
			surf[i] = prev
		var samples := PackedVector3Array()
		samples.resize(count)
		var radius := width + STREAM_BANK
		for i in count:
			var p := pts[i]
			var y := surf[i]
			samples[i] = Vector3(p.x, y, p.y)
			if y <= sea_level + 0.05:
				continue
			var gx0 := maxi(0, int(floor((p.x - radius + half_size) / cell_size)))
			var gx1 := mini(cells, int(ceil((p.x + radius + half_size) / cell_size)))
			var gz0 := maxi(0, int(floor((p.y - radius + half_size) / cell_size)))
			var gz1 := mini(cells, int(ceil((p.y + radius + half_size) / cell_size)))
			for gz in range(gz0, gz1 + 1):
				var wz := -half_size + gz * cell_size
				for gx in range(gx0, gx1 + 1):
					var wx := -half_size + gx * cell_size
					var d := Vector2(wx - p.x, wz - p.y).length()
					if d > radius:
						continue
					var idx := gz * (cells + 1) + gx
					if d < _stream_dist[idx]:
						_stream_dist[idx] = d
					var target: float
					if d <= width - 0.5:
						target = y - STREAM_WATER_DEPTH
					else:
						var t := smoothstep(width - 0.5, width + STREAM_BANK, d)
						target = y - STREAM_WATER_DEPTH + t * (STREAM_WATER_DEPTH + 1.0)
					if target < _grid[idx]:
						_grid[idx] = target
		stream_samples.append({"id": st["id"], "name": st["name"], "width": width, "samples": samples})

# True inside a reserved location (streams keep clear of pads and settlements).
func _reserved_for_stream(x: float, z: float) -> bool:
	if Vector2(x - WorldLayout.TOWER_CENTER.x, z - WorldLayout.TOWER_CENTER.y).length() < WorldLayout.TOWER_CLEAR_RADIUS + 30.0:
		return true
	if Vector2(x - WorldLayout.VILLAGE_SITE.x, z - WorldLayout.VILLAGE_SITE.y).length() < VillageLayout.CLEAR_RADIUS + 20.0:
		return true
	for s in WorldLayout.SITES:
		if Vector2(x - (s["pos"] as Vector2).x, z - (s["pos"] as Vector2).y).length() < WorldLayout.SITE_RESERVE_RADIUS + 25.0:
			return true
	return false

# Find a winding natural stream route: a cost-to-sea field on a coarse flow grid
# (downhill cheap, uphill expensive, steep drops and cliffs expensive, reserved spots
# avoided) is traced from the high source down to the sea, then smoothed and resampled.
func _stream_route(src: Vector2, stream_index: int, guide: Array = []) -> PackedVector2Array:
	var n := 160
	var fc := size / float(n)
	var first := -half_size + fc * 0.5
	var total := n * n
	var hts := PackedFloat32Array()
	hts.resize(total)
	var passable := PackedByteArray()
	passable.resize(total)
	for iz in n:
		var z := first + iz * fc
		var row := iz * n
		for ix in n:
			var x := first + ix * fc
			hts[row + ix] = _sample_grid(x, z)
			passable[row + ix] = 0 if _reserved_for_stream(x, z) else 1
	var dist := PackedFloat32Array()
	dist.resize(total)
	dist.fill(1e30)
	var done := PackedByteArray()
	done.resize(total)
	var keys: Array = []
	var vals: Array = []
	for i in total:
		if hts[i] <= 0.01:
			dist[i] = 0.0
			_heap_push(keys, vals, 0.0, i)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	while keys.size() > 0:
		var b := _heap_pop(keys, vals)
		if done[b] != 0:
			continue
		done[b] = 1
		var bx := b % n
		var bz := b / n
		var hb := hts[b]
		for d in dirs:
			var ax: int = bx + d.x
			var az: int = bz + d.y
			if ax < 0 or az < 0 or ax >= n or az >= n:
				continue
			var a := az * n + ax
			if done[a] != 0 or passable[a] == 0 or hts[a] <= 0.0:
				continue
			var ha := hts[a]
			var step := fc * (1.41421356 if (d.x != 0 and d.y != 0) else 1.0)
			var dh := hb - ha
			var up := maxf(0.0, dh / step)
			var down := maxf(0.0, -dh / step)
			var c := step * (1.0 + 7.0 * up + 1.3 * down + 16.0 * maxf(0.0, absf(dh) / step - 0.5))
			var xa := first + ax * fc
			var za := first + az * fc
			if cliff_at(xa, za) > 0.55:
				c *= 5.0
			c *= 1.0 + 0.55 * _route_noise.get_noise_2d(xa + stream_index * 1731.0, za - stream_index * 977.0)
			if guide.size() >= 2:
				var gd: float = WorldLayout.polyline_distance(Vector2(xa, za), guide)
				if gd < 300.0:
					c *= lerpf(0.06, 1.0, smoothstep(90.0, 300.0, gd))
			var nd := dist[b] + c
			if nd < dist[a]:
				dist[a] = nd
				_heap_push(keys, vals, nd, a)
	# Trace from the source cell downhill to the sea.
	var sx := clampi(int((src.x + half_size) / fc), 0, n - 1)
	var sz := clampi(int((src.y + half_size) / fc), 0, n - 1)
	var cur := sz * n + sx
	var raw := PackedVector2Array()
	var prev := -1
	for _k in 4000:
		var cx := cur % n
		var cz := cur / n
		raw.append(Vector2(first + cx * fc, first + cz * fc))
		if hts[cur] <= 0.01:
			break
		var best := -1
		var best_score := 1e30
		for d in dirs:
			var ax: int = cx + d.x
			var az: int = cz + d.y
			if ax < 0 or az < 0 or ax >= n or az >= n:
				continue
			var a := az * n + ax
			if a == prev or dist[a] >= 1e29:
				continue
			var score := dist[a] + maxf(0.0, hts[a]) * 0.01
			if score < best_score:
				best_score = score
				best = a
		if best < 0 or best == cur:
			break
		prev = cur
		cur = best
	if raw.size() < 2:
		return PackedVector2Array()
	# Smooth the zig-zag grid route with two Chaikin passes.
	var smooth := raw
	for _pass in 2:
		if smooth.size() < 3:
			break
		var out := PackedVector2Array()
		out.append(smooth[0])
		for i in smooth.size() - 1:
			var a := smooth[i]
			var b := smooth[i + 1]
			out.append(a * 0.75 + b * 0.25)
			out.append(a * 0.25 + b * 0.75)
		out.append(smooth[smooth.size() - 1])
		smooth = out
	# Resample every STREAM_STEP metres.
	var res := PackedVector2Array()
	res.append(smooth[0])
	var acc := 0.0
	for i in smooth.size() - 1:
		var a := smooth[i]
		var b := smooth[i + 1]
		var seg := a.distance_to(b)
		if seg < 1e-4:
			continue
		var t := 0.0
		while acc + (seg - t) >= STREAM_STEP:
			t += STREAM_STEP - acc
			acc = 0.0
			res.append(a.lerp(b, t / seg))
		acc += seg - t
	if res[res.size() - 1].distance_to(smooth[smooth.size() - 1]) > 0.5:
		res.append(smooth[smooth.size() - 1])
	return res

func _heap_push(keys: Array, vals: Array, k: float, v: int) -> void:
	keys.append(k)
	vals.append(v)
	var i := keys.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if keys[p] <= keys[i]:
			break
		var tk = keys[p]
		keys[p] = keys[i]
		keys[i] = tk
		var tv: int = vals[p]
		vals[p] = vals[i]
		vals[i] = tv
		i = p

func _heap_pop(keys: Array, vals: Array) -> int:
	var top: int = vals[0]
	var last := keys.size() - 1
	if last == 0:
		keys.pop_back()
		vals.pop_back()
		return top
	keys[0] = keys[last]
	vals[0] = vals[last]
	keys.pop_back()
	vals.pop_back()
	var n := keys.size()
	var i := 0
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < n and keys[l] < keys[m]:
			m = l
		if r < n and keys[r] < keys[m]:
			m = r
		if m == i:
			break
		var tk = keys[m]
		keys[m] = keys[i]
		keys[i] = tk
		var tv: int = vals[m]
		vals[m] = vals[i]
		vals[i] = tv
		i = m
	return top

# Build the pad list, pick pad heights from the terrain and flatten the ground.
func _setup_pads() -> void:
	pads.clear()
	_spawn_center = WorldLayout.VILLAGE_SITE
	var plan: Array = WorldLayout.pad_plan(spawn_flat_radius, spawn_flat_blend)
	for p in plan:
		var c: Vector2 = p["center"]
		var h := _sample_grid(c.x, c.y)
		var min_h := sea_level + 4.5
		if p["id"] == "tower" or p["id"] == "city":
			min_h = sea_level + 6.0
		elif p["id"] != "village":
			min_h = sea_level + 4.5
		var pad: Dictionary = (p as Dictionary).duplicate()
		pad["height"] = maxf(h, min_h)
		# The city ground is exactly as high as the tower pad: same centre, no step.
		if p["id"] == "city":
			pad["height"] = pad_height("tower")
		pads.append(pad)
	_spawn_height = pad_height("village")
	var n := cells + 1
	for pad in pads:
		var pc: Vector2 = pad["center"]
		var ph: float = pad["height"]
		var pr: float = pad["flat_radius"]
		var pb: float = pad["blend"]
		var reach := pr + pb
		var gx0 := maxi(0, int(floor((pc.x - reach + half_size) / cell_size)))
		var gx1 := mini(cells, int(ceil((pc.x + reach + half_size) / cell_size)))
		var gz0 := maxi(0, int(floor((pc.y - reach + half_size) / cell_size)))
		var gz1 := mini(cells, int(ceil((pc.y + reach + half_size) / cell_size)))
		for gz in range(gz0, gz1 + 1):
			var wz := -half_size + gz * cell_size
			var row := gz * n
			for gx in range(gx0, gx1 + 1):
				var wx := -half_size + gx * cell_size
				var d := Vector2(wx - pc.x, wz - pc.y).length()
				if d >= reach:
					continue
				var w := 1.0 - smoothstep(pr, reach, d)
				_grid[row + gx] = lerpf(_grid[row + gx], ph, w)

# Bilinear height read from the final grid.
func _sample_grid(x: float, z: float) -> float:
	if _grid.is_empty():
		return sea_level - DEPTH_UNDER_WATER
	return _sample_grid_array(_grid, x, z)

func _sample_grid_array(arr: PackedFloat32Array, x: float, z: float) -> float:
	var gx := (x + half_size) / cell_size
	var gz := (z + half_size) / cell_size
	if gx < 0.0 or gz < 0.0 or gx > float(cells) or gz > float(cells):
		return -DEPTH_UNDER_WATER
	var ix := mini(int(floor(gx)), cells - 1)
	var iz := mini(int(floor(gz)), cells - 1)
	var fx := gx - float(ix)
	var fz := gz - float(iz)
	var n := cells + 1
	var i := iz * n + ix
	var h00 := arr[i]
	var h10 := arr[i + 1]
	var h01 := arr[i + n]
	var h11 := arr[i + n + 1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)

func _build_chunks() -> void:
	chunks_per_side = cells / chunk_cells
	# Anime fantasy ground material (World Visual Overhaul 001): vertex colours + detail
	# daubs + soft cel-banded sunlight and cool shade. See scripts/visual/anime_style.gd.
	var tex := load(GROUND_TEXTURE_PATH) as Texture2D
	_terrain_mat = AnimeStyle.terrain_material(tex)
	for cz in chunks_per_side:
		for cx in chunks_per_side:
			var chunk := _build_chunk(cx, cz)
			if chunk != null:
				chunks.append(chunk)

func _build_chunk(cx: int, cz: int) -> TerrainChunk:
	var data := _chunk_mesh_data(cx, cz)
	if data.is_empty():
		return null
	return _make_chunk_node(cx, cz, data["mesh"] as Mesh, float(data["min_h"]), float(data["max_h"]))

# Vertex buffer + colours of one chunk (geometry and collision are unchanged).
func _chunk_mesh_data(cx: int, cz: int) -> Dictionary:
	var n := cells + 1
	var ix0 := cx * chunk_cells
	var iz0 := cz * chunk_cells
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var min_h := INF
	var max_h := -INF
	for lz in chunk_cells + 1:
		var iz := iz0 + lz
		var wz := -half_size + iz * cell_size
		for lx in chunk_cells + 1:
			var ix := ix0 + lx
			var wx := -half_size + ix * cell_size
			var h := _grid[iz * n + ix]
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)
			var hl := _grid[iz * n + maxi(ix - 1, 0)]
			var hr := _grid[iz * n + mini(ix + 1, cells)]
			var hu := _grid[maxi(iz - 1, 0) * n + ix]
			var hd := _grid[mini(iz + 1, cells) * n + ix]
			var normal := Vector3(hl - hr, 2.0 * cell_size, hu - hd).normalized()
			st.set_normal(normal)
			st.set_color(ground_color(wx, wz, h, normal.y))
			st.set_uv(Vector2(wx, wz) / GROUND_UV_SCALE)
			st.add_vertex(Vector3(wx, h, wz))
	var ln := chunk_cells + 1	# vertices per chunk side (indices are local to this chunk)
	for lz in chunk_cells:
		for lx in chunk_cells:
			var a := lz * ln + lx
			var b := a + 1
			var c := a + ln
			var d := c + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(b)
			st.add_index(d)
			st.add_index(c)
	var mesh := st.commit()
	if mesh == null:
		return {}
	return {"mesh": mesh, "min_h": min_h, "max_h": max_h}

# Scene node, mesh instance and collision shape of one chunk (main thread only).
func _make_chunk_node(cx: int, cz: int, mesh: Mesh, min_h: float, max_h: float) -> TerrainChunk:
	var chunk := TerrainChunk.new()
	chunk.name = "Chunk_%d_%d" % [cx, cz]
	chunk.coord = Vector2i(cx, cz)
	chunk.collision_layer = 1
	chunk.collision_mask = 0
	var x0 := -half_size + cx * chunk_cells * cell_size
	var z0 := -half_size + cz * chunk_cells * cell_size
	var span := chunk_cells * cell_size
	chunk.aabb = AABB(Vector3(x0, min_h, z0), Vector3(span, max_h - min_h, span))

	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = _terrain_mat
	chunk.mesh_instance = mi
	chunk.add_child(mi)

	var shape := mesh.create_trimesh_shape()
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	cs.shape = shape
	chunk.shape_node = cs
	chunk.add_child(cs)
	add_child(chunk)
	return chunk

# ---------- World Editor: live terrain height editing ----------

# Change the height grid around (x, z) and rebuild the touched terrain chunks (mesh and
# collision), so the change is visible and walkable in the live world at once.
#   delta != 0      : raise (+) or lower (-) by delta metres at the centre, with a soft
#                     falloff to zero at `radius`.
#   level_to != INF : pull the ground inside `radius` toward height `level_to`.
# Returns the number of grid points that changed.
func edit_height(x: float, z: float, delta: float = 0.0, radius: float = 12.0, level_to: float = INF) -> int:
	if _grid.is_empty() or cells <= 0:
		return 0
	var n := cells + 1
	var r := maxf(radius, cell_size)
	var ix0 := clampi(int(floor((x - r + half_size) / cell_size)), 0, cells)
	var ix1 := clampi(int(ceil((x + r + half_size) / cell_size)), 0, cells)
	var iz0 := clampi(int(floor((z - r + half_size) / cell_size)), 0, cells)
	var iz1 := clampi(int(ceil((z + r + half_size) / cell_size)), 0, cells)
	var changed := 0
	for iz in range(iz0, iz1 + 1):
		var wz := -half_size + float(iz) * cell_size
		for ix in range(ix0, ix1 + 1):
			var wx := -half_size + float(ix) * cell_size
			var d := Vector2(wx - x, wz - z).length()
			if d > r:
				continue
			var w := 1.0 - smoothstep(0.0, r, d)
			if w <= 0.001:
				continue
			var idx := iz * n + ix
			var old_h := _grid[idx]
			var new_h := old_h
			if level_to != INF:
				new_h = lerpf(old_h, level_to, w)
			else:
				new_h = old_h + delta * w
			if absf(new_h - old_h) > 0.0001:
				_grid[idx] = new_h
				changed += 1
	if changed > 0:
		var per := cells / chunk_cells
		if per > 0:
			for cz in range(iz0 / chunk_cells, iz1 / chunk_cells + 1):
				for cx in range(ix0 / chunk_cells, ix1 / chunk_cells + 1):
					if cx >= 0 and cz >= 0 and cx < per and cz < per:
						_rebuild_chunk_now(cx, cz)
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null:
			update_visibility(cam.global_position, cam.far)
	return changed

# Replace one terrain chunk (mesh + trimesh collision) after its heights changed.
func _rebuild_chunk_now(cx: int, cz: int) -> void:
	if chunks.is_empty():
		return
	var per := cells / chunk_cells
	if per <= 0:
		return
	var idx := cz * per + cx
	if idx < 0 or idx >= chunks.size():
		return
	var data := _chunk_mesh_data(cx, cz)
	if data.is_empty():
		return
	var old: TerrainChunk = chunks[idx]
	if old != null and is_instance_valid(old):
		if old.get_parent() == self:
			remove_child(old)
		old.queue_free()
	chunks[idx] = _make_chunk_node(cx, cz, data["mesh"] as Mesh, float(data["min_h"]), float(data["max_h"]))
