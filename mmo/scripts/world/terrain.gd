class_name Terrain
extends Node3D
# The huge island terrain (World Prototype 001). Built in code as a grid of
# TerrainChunk bodies: every chunk has its own mesh and its own trimesh collision,
# so far chunks can be hidden and the island stays light enough for phones.
# height_at(x, z) gives the exact ground height at any point, including the flat pads:
# the existing village site, the central tower pad and the three future settlement sites.
#
# Terrain appearance is intentionally simple: one basic brown colour with only light
# shading by height and slope (no grass textures). Change the COLOUR_* constants below
# to recolour the whole island. Trees, rocks, buildings and water are NOT part of the
# terrain: they are separate systems (see world.gd).

@export var size := WorldLayout.WORLD_SIZE		# world size in meters (square, centred at origin)
@export var cells := WorldLayout.TERRAIN_CELLS	# quads per side; cell size = size / cells
@export var chunk_cells := WorldLayout.CHUNK_CELLS
@export var noise_seed := 20261225
@export var sea_level := WorldLayout.SEA_LEVEL
@export var spawn_flat_radius := VillageLayout.FLAT_RADIUS
@export var spawn_flat_blend := VillageLayout.FLAT_BLEND
@export var dirt_blend := 0.92

const DEPTH_UNDER_WATER := WorldLayout.WATER_DEPTH

# Basic brown terrain material colours (easy to recolour later).
const COLOR_BROWN := Color(0.45, 0.33, 0.22)		# main ground
const COLOR_BROWN_LIGHT := Color(0.54, 0.41, 0.28)	# higher dry ground
const COLOR_BROWN_DARK := Color(0.34, 0.26, 0.18)	# wet low ground near the sea
const COLOR_CLIFF := Color(0.35, 0.30, 0.26)		# steep rock faces

# Black placeholder at the exact map centre (future tower site).
const COLOR_TOWER_BLACK := Color(0.025, 0.025, 0.028)

var chunks: Array[TerrainChunk] = []
var chunks_per_side := 0
var pads: Array = []				# [{id, center, flat_radius, blend, height}]

var _hills := FastNoiseLite.new()
var _ridges := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _detail2 := FastNoiseLite.new()
var _region := FastNoiseLite.new()
var _flats := FastNoiseLite.new()
var _warp := FastNoiseLite.new()
var _coast := FastNoiseLite.new()
var _spawn_center := WorldLayout.VILLAGE_SITE
var _spawn_height := 0.0
var _heights := PackedFloat32Array()	# (cells + 1)^2 grid used while building
var _built := false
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

func build() -> void:
	if _built:
		return
	_built = true
	_setup_noise()
	_setup_pads()
	_build_chunks()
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

# Ground height at any point, including the flat pads.
func height_at(x: float, z: float) -> float:
	var h := _raw_height(x, z)
	for p in pads:
		var pc: Vector2 = p["center"]
		var d := Vector2(x - pc.x, z - pc.y).length()
		var pr: float = p["flat_radius"]
		var pb: float = p["blend"]
		if d >= pr + pb:
			continue
		var w := 1.0 - smoothstep(pr, pr + pb, d)
		h = lerpf(h, float(p["height"]), w)
	return h

# Steepness at a point: rise in meters per meter.
func slope_at(x: float, z: float) -> float:
	var dx := height_at(x + 0.75, z) - height_at(x - 0.75, z)
	var dz := height_at(x, z + 0.75) - height_at(x, z - 0.75)
	return Vector2(dx, dz).length() / 1.5

# Ground colour for a height and a surface normal's up part (normal_y = 1 on flat ground).
# Simple brown palette only: no grass textures or final terrain materials yet.
func surface_color(h: float, normal_y: float) -> Color:
	var slope := 1.0 - normal_y
	var c := COLOR_BROWN.lerp(COLOR_BROWN_LIGHT, clampf((h - 6.0) / 40.0, 0.0, 1.0))
	c = c.lerp(COLOR_BROWN_DARK, 1.0 - smoothstep(sea_level + 0.3, sea_level + 2.5, h))
	c = c.lerp(COLOR_CLIFF, smoothstep(0.22, 0.45, slope))
	return c

# Dirt strength 0..1 (existing village plaza and roads), with a little noise on the edges.
func dirt_at(x: float, z: float) -> float:
	var local := Vector2(x, z) - _spawn_center
	var base := VillageLayout.dirt_strength(local)
	if base <= 0.0:
		return 0.0
	var n := _detail.get_noise_2d(x * 2.2, z * 2.2)
	return clampf(base + n * 0.22 * (1.0 - base * 0.5), 0.0, 1.0)

# Final ground colour at a point: basic brown, blended to dirt on the village plaza and roads.
func ground_color(x: float, z: float, h: float, normal_y: float) -> Color:
	var c := surface_color(h, normal_y)
	var d := dirt_at(x, z)
	if d > 0.0:
		var local := Vector2(x, z) - _spawn_center
		var dirt := VillageLayout.DIRT_COLOR.lerp(VillageLayout.PLAZA_COLOR, 1.0 - smoothstep(6.0, 9.0, local.length()))
		c = c.lerp(dirt, d * dirt_blend)
	return c

# Distance-based visibility for the terrain chunks. `max_dist` is the camera far plane.
func update_visibility(cam_pos: Vector3, max_dist: float) -> void:
	var reach := maxf(max_dist, 60.0) + 24.0
	for c in chunks:
		var a := c.aabb
		var q := Vector3(
			clampf(cam_pos.x, a.position.x, a.end.x),
			clampf(cam_pos.y, a.position.y, a.end.y),
			clampf(cam_pos.z, a.position.z, a.end.z))
		c.mesh_instance.visible = q.distance_to(cam_pos) <= reach

func _setup_noise() -> void:
	_hills.seed = noise_seed
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 0.0017
	_hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	_hills.fractal_octaves = 4
	_hills.fractal_gain = 0.45

	_ridges.seed = noise_seed + 17
	_ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ridges.frequency = 0.0042
	_ridges.fractal_type = FastNoiseLite.FRACTAL_FBM
	_ridges.fractal_octaves = 3
	_ridges.fractal_gain = 0.5

	_detail.seed = noise_seed + 101
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail.frequency = 0.028
	_detail.fractal_type = FastNoiseLite.FRACTAL_FBM
	_detail.fractal_octaves = 2

	_detail2.seed = noise_seed + 211
	_detail2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail2.frequency = 0.012
	_detail2.fractal_type = FastNoiseLite.FRACTAL_FBM
	_detail2.fractal_octaves = 2

	_region.seed = noise_seed + 307
	_region.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_region.frequency = 0.0009
	_region.fractal_type = FastNoiseLite.FRACTAL_NONE

	_flats.seed = noise_seed + 409
	_flats.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_flats.frequency = 0.0011
	_flats.fractal_type = FastNoiseLite.FRACTAL_FBM
	_flats.fractal_octaves = 2

	_warp.seed = noise_seed + 601
	_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_warp.frequency = 0.0016
	_warp.fractal_type = FastNoiseLite.FRACTAL_FBM
	_warp.fractal_octaves = 2

	_coast.seed = noise_seed + 503
	_coast.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_coast.frequency = 0.004
	_coast.fractal_type = FastNoiseLite.FRACTAL_FBM
	_coast.fractal_octaves = 2

# Build the pad list (village, tower, settlement sites) and pick their heights
# from the raw terrain, so each pad blends naturally into its surroundings.
func _setup_pads() -> void:
	pads.clear()
	_spawn_center = WorldLayout.VILLAGE_SITE
	for p in WorldLayout.pad_plan(spawn_flat_radius, spawn_flat_blend):
		var c: Vector2 = p["center"]
		var h := _raw_height(c.x, c.y)
		var min_h := sea_level + 3.5
		if p["id"] == "tower":
			min_h = sea_level + 6.0
		elif p["id"] != "village":
			min_h = sea_level + 4.5
		var pad: Dictionary = (p as Dictionary).duplicate()
		pad["height"] = maxf(h, min_h)
		pads.append(pad)
	_spawn_height = pad_height("village")

func _raw_height(x: float, z: float) -> float:
	# Organic island: warp the coordinates a little and wiggle the coastline.
	var wx := x + _warp.get_noise_2d(x, z) * WorldLayout.ISLAND_WARP
	var wz := z + _warp.get_noise_2d(x + 413.7, z - 271.3) * WorldLayout.ISLAND_WARP
	var d := Vector2(wx, wz).length() + _coast.get_noise_2d(x, z) * WorldLayout.ISLAND_COAST_NOISE
	var mask := clampf(1.0 - smoothstep(WorldLayout.ISLAND_FULL_RADIUS, WorldLayout.ISLAND_EDGE_RADIUS, d), 0.0, 1.0)
	if mask <= 0.0:
		return sea_level - DEPTH_UNDER_WATER

	# Land shape: rolling hills, flat basins, highlands with ridges and terrace shelves
	# (terraces form cliffs and flatter steps), plus two sizes of rough detail.
	var hills := _hills.get_noise_2d(wx, wz)
	var ridg := clampf(1.0 - absf(_ridges.get_noise_2d(wx, wz) * 1.6), 0.0, 1.0)
	var detail := _detail.get_noise_2d(x, z) * 1.15 + _detail2.get_noise_2d(x, z) * 2.0
	var relief := 0.40 + 0.60 * smoothstep(-0.45, 0.35, _flats.get_noise_2d(x, z))
	var highland := smoothstep(0.0, 0.40, _region.get_noise_2d(x, z))
	var land := 6.5 + hills * 12.0 * relief + detail * (0.55 + 0.45 * relief)
	land += ridg * ridg * 32.0 * highland * (0.35 + 0.65 * relief)
	var terrace_w := smoothstep(13.0, 22.0, land) * highland * 0.55
	if terrace_w > 0.0:
		land = lerpf(land, _terrace(land, 6.0), terrace_w)
	return lerpf(sea_level - DEPTH_UNDER_WATER, land, mask)

# Flat shelves with short steep risers (cliffs).
func _terrace(h: float, step: float) -> float:
	var k := floorf(h / step)
	var f := h / step - k
	return (k + smoothstep(0.30, 0.70, f)) * step

func _build_chunks() -> void:
	var n := cells + 1
	var cell := size / float(cells)
	var half := size * 0.5
	_heights.resize(n * n)
	for iz in n:
		for ix in n:
			_heights[iz * n + ix] = height_at(-half + ix * cell, -half + iz * cell)

	chunks_per_side = cells / chunk_cells
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mat.metallic_specular = 0.15

	for cz in chunks_per_side:
		for cx in chunks_per_side:
			var chunk := _build_chunk(cx, cz, n, cell, half, mat)
			if chunk != null:
				chunks.append(chunk)

func _build_chunk(cx: int, cz: int, n: int, cell: float, half: float, mat: StandardMaterial3D) -> TerrainChunk:
	var ix0 := cx * chunk_cells
	var iz0 := cz * chunk_cells
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var min_h := INF
	var max_h := -INF
	for lz in chunk_cells + 1:
		var iz := iz0 + lz
		for lx in chunk_cells + 1:
			var ix := ix0 + lx
			var i := iz * n + ix
			var h := _heights[i]
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)
			var hl := _heights[iz * n + maxi(ix - 1, 0)]
			var hr := _heights[iz * n + mini(ix + 1, n - 1)]
			var hu := _heights[maxi(iz - 1, 0) * n + ix]
			var hd := _heights[mini(iz + 1, n - 1) * n + ix]
			var normal := Vector3(hl - hr, 2.0 * cell, hu - hd).normalized()
			var wx := -half + ix * cell
			var wz := -half + iz * cell
			st.set_normal(normal)
			st.set_color(ground_color(wx, wz, h, normal.y))
			st.set_uv(Vector2(float(ix) / float(cells), float(iz) / float(cells)))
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
		return null

	var chunk := TerrainChunk.new()
	chunk.name = "Chunk_%d_%d" % [cx, cz]
	chunk.coord = Vector2i(cx, cz)
	chunk.collision_layer = 1
	chunk.collision_mask = 0
	var x0 := -half + ix0 * cell
	var z0 := -half + iz0 * cell
	var span := chunk_cells * cell
	chunk.aabb = AABB(Vector3(x0, min_h, z0), Vector3(span, max_h - min_h, span))

	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = mat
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
