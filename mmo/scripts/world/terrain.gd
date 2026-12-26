class_name Terrain
extends StaticBody3D
# The island. Built in code: one noise heightmap mesh with vertex colours
# (sand, grass, rock, snow, plus dirt for the village plaza and roads) and a matching
# trimesh collision shape. height_at(x, z) gives the exact ground height at any point.
# The village ground is a level pad around the spawn point (see VillageLayout).

@export var size := 256.0			# world size in meters (square, centered at origin)
@export var cells := 128			# quads per side; cell size = size / cells
@export var noise_seed := 20261225
@export var sea_level := 0.0
@export var island_inner := 0.50	# radius fraction where the land still has full height
@export var island_outer := 0.92	# radius fraction where the land has sunk under water
@export var spawn_flat_radius := VillageLayout.FLAT_RADIUS
@export var spawn_flat_blend := VillageLayout.FLAT_BLEND
@export var dirt_blend := 0.92

const DEPTH_UNDER_WATER := 9.0
const COLOR_SAND := Color(0.87, 0.79, 0.57)
const COLOR_GRASS_LOW := Color(0.36, 0.60, 0.29)
const COLOR_GRASS_HIGH := Color(0.50, 0.64, 0.33)
const COLOR_ROCK := Color(0.52, 0.51, 0.49)
const COLOR_SNOW := Color(0.93, 0.94, 0.96)

var _hills := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _spawn_center := Vector2.ZERO
var _spawn_height := 0.0
var _heights := PackedFloat32Array()
var _built := false

func _ready() -> void:
	build()

func build() -> void:
	if _built:
		return
	_built = true
	_setup_noise()
	_choose_spawn()
	_build_mesh()

func spawn_position() -> Vector3:
	return Vector3(_spawn_center.x, _spawn_height + 0.05, _spawn_center.y)

func spawn_point_xz() -> Vector2:
	return _spawn_center

# Ground height at any point, including the flat spawn area.
func height_at(x: float, z: float) -> float:
	var h := _raw_height(x, z)
	var d := Vector2(x - _spawn_center.x, z - _spawn_center.y).length()
	var w := 1.0 - smoothstep(spawn_flat_radius, spawn_flat_radius + spawn_flat_blend, d)
	return lerpf(h, _spawn_height, w)

# Steepness at a point: rise in meters per meter.
func slope_at(x: float, z: float) -> float:
	var dx := height_at(x + 0.75, z) - height_at(x - 0.75, z)
	var dz := height_at(x, z + 0.75) - height_at(x, z - 0.75)
	return Vector2(dx, dz).length() / 1.5

# Ground colour for a height and a surface normal's up part (normal_y = 1 on flat ground).
func surface_color(h: float, normal_y: float) -> Color:
	var slope := 1.0 - normal_y
	var c := COLOR_GRASS_LOW.lerp(COLOR_GRASS_HIGH, clampf((h - 2.0) / 14.0, 0.0, 1.0))
	c = c.lerp(COLOR_SAND, 1.0 - smoothstep(sea_level + 0.4, sea_level + 1.6, h))
	c = c.lerp(COLOR_ROCK, smoothstep(0.22, 0.42, slope))
	c = c.lerp(COLOR_SNOW, smoothstep(17.0, 21.0, h) * (1.0 - smoothstep(0.30, 0.55, slope)))
	return c

# Dirt strength 0..1 (village plaza and roads), with a little noise on the edges.
func dirt_at(x: float, z: float) -> float:
	var local := Vector2(x, z) - _spawn_center
	var base := VillageLayout.dirt_strength(local)
	if base <= 0.0:
		return 0.0
	var n := _detail.get_noise_2d(x * 2.2, z * 2.2)
	return clampf(base + n * 0.22 * (1.0 - base * 0.5), 0.0, 1.0)

# Final ground colour at a point: normal terrain colour, blended to dirt on the plaza and roads.
func ground_color(x: float, z: float, h: float, normal_y: float) -> Color:
	var c := surface_color(h, normal_y)
	var d := dirt_at(x, z)
	if d > 0.0:
		var local := Vector2(x, z) - _spawn_center
		var dirt := VillageLayout.DIRT_COLOR.lerp(VillageLayout.PLAZA_COLOR, 1.0 - smoothstep(6.0, 9.0, local.length()))
		c = c.lerp(dirt, d * dirt_blend)
	return c

func _setup_noise() -> void:
	_hills.seed = noise_seed
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 0.008
	_hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	_hills.fractal_octaves = 4
	_hills.fractal_lacunarity = 2.0
	_hills.fractal_gain = 0.45

	_detail.seed = noise_seed + 101
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail.frequency = 0.045
	_detail.fractal_type = FastNoiseLite.FRACTAL_FBM
	_detail.fractal_octaves = 2

func _raw_height(x: float, z: float) -> float:
	var half := size * 0.5
	var rn := Vector2(x, z).length() / half
	var mask := clampf(1.0 - smoothstep(island_inner, island_outer, rn), 0.0, 1.0)
	var hills := _hills.get_noise_2d(x, z)
	var detail := _detail.get_noise_2d(x, z)
	var peaks := maxf(hills, 0.0)
	var land := 5.5 + hills * 6.0 + peaks * peaks * 12.0 + detail * 1.1
	return lerpf(sea_level - DEPTH_UNDER_WATER, land, mask)

# Pick the gentlest dry spot near the middle of the island as the spawn point.
func _choose_spawn() -> void:
	var best := Vector2.ZERO
	var best_score := -INF
	var r := 0.0
	while r <= 36.0:
		var steps := 1 if r < 0.01 else 12
		for i in steps:
			var a := TAU * float(i) / float(steps)
			var p := Vector2(cos(a), sin(a)) * r
			var h := _raw_height(p.x, p.y)
			if h < sea_level + 2.0 or h > sea_level + 11.0:
				continue
			var slope := absf(_raw_height(p.x + 1.5, p.y) - _raw_height(p.x - 1.5, p.y)) \
				+ absf(_raw_height(p.x, p.y + 1.5) - _raw_height(p.x, p.y - 1.5))
			var score := -slope * 2.0 - r * 0.05 + minf(h - sea_level, 4.0) * 0.2
			if score > best_score:
				best_score = score
				best = p
		r += 3.0
	_spawn_center = best
	_spawn_height = maxf(_raw_height(best.x, best.y), sea_level + 2.5)

func _build_mesh() -> void:
	var n := cells + 1
	var cell := size / float(cells)
	var half := size * 0.5
	_heights.resize(n * n)
	for iz in n:
		for ix in n:
			_heights[iz * n + ix] = height_at(-half + ix * cell, -half + iz * cell)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in n:
		for ix in n:
			var i := iz * n + ix
			var h := _heights[i]
			var hl := _heights[iz * n + maxi(ix - 1, 0)]
			var hr := _heights[iz * n + mini(ix + 1, cells)]
			var hu := _heights[maxi(iz - 1, 0) * n + ix]
			var hd := _heights[mini(iz + 1, cells) * n + ix]
			var normal := Vector3(hl - hr, 2.0 * cell, hu - hd).normalized()
			st.set_normal(normal)
			st.set_color(ground_color(-half + ix * cell, -half + iz * cell, h, normal.y))
			st.set_uv(Vector2(float(ix) / float(cells), float(iz) / float(cells)))
			st.add_vertex(Vector3(-half + ix * cell, h, -half + iz * cell))
	for iz in cells:
		for ix in cells:
			var a := iz * n + ix
			var b := a + 1
			var c := a + n
			var d := c + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(b)
			st.add_index(d)
			st.add_index(c)
	var mesh := st.commit()

	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mat.metallic_specular = 0.15
	mi.material_override = mat
	add_child(mi)

	var shape := mesh.create_trimesh_shape()
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	cs.shape = shape
	add_child(cs)
