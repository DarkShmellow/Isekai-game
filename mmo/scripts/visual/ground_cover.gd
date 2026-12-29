class_name GroundCover
extends Node3D
# Flowers, ferns, bushes, tall grass and mushrooms from the Quaternius Stylized Nature
# MegaKit (Standard, CC0) around the player (World Visual Overhaul 001).
# Streamed like GrassField: MultiMesh tiles near the camera, freed when far away, so the
# ground cover is dense and detailed up close without loading the whole island at once.
# Each species uses the anime grass/foliage shader with wind. No collision: decorative.

const PACK_DIR := "res://Assets/nature_pack/"

# file, scale min, scale max, instances per m2, wind height (m), alpha cut, wind, region
# region: 0 = everywhere green, 1 = forest floor, 2 = open meadow / forest edge
const SPECIES := [
	{"file": "Bush_Common.gltf", "smin": 0.70, "smax": 1.20, "density": 0.004, "wind_h": 1.2, "alpha": true, "wind": 0.16, "region": 2},
	{"file": "Bush_Common_Flowers.gltf", "smin": 0.65, "smax": 1.05, "density": 0.003, "wind_h": 1.2, "alpha": true, "wind": 0.16, "region": 2},
	{"file": "Flower_3_Group.gltf", "smin": 0.24, "smax": 0.38, "density": 0.016, "wind_h": 1.6, "alpha": true, "wind": 0.10, "region": 2},
	{"file": "Flower_4_Group.gltf", "smin": 0.22, "smax": 0.36, "density": 0.011, "wind_h": 1.9, "alpha": true, "wind": 0.10, "region": 2},
	{"file": "Fern_1.gltf", "smin": 0.15, "smax": 0.25, "density": 0.020, "wind_h": 1.6, "alpha": true, "wind": 0.12, "region": 1},
	{"file": "Plant_1.gltf", "smin": 0.40, "smax": 0.75, "density": 0.028, "wind_h": 0.8, "alpha": true, "wind": 0.10, "region": 1},
	{"file": "Plant_1_Big.gltf", "smin": 0.26, "smax": 0.48, "density": 0.005, "wind_h": 2.6, "alpha": true, "wind": 0.22, "region": 1},
	{"file": "Clover_2.gltf", "smin": 0.40, "smax": 0.70, "density": 0.030, "wind_h": 0.9, "alpha": true, "wind": 0.08, "region": 0},
	{"file": "Mushroom_Common.gltf", "smin": 0.70, "smax": 1.40, "density": 0.008, "wind_h": 0.3, "alpha": false, "wind": 0.0, "region": 1},
	{"file": "Grass_Wispy_Tall.gltf", "smin": 0.36, "smax": 0.58, "density": 0.045, "wind_h": 1.4, "alpha": true, "wind": 0.20, "region": 0},
	{"file": "Grass_Common_Tall.gltf", "smin": 0.36, "smax": 0.56, "density": 0.030, "wind_h": 1.6, "alpha": false, "wind": 0.22, "region": 2},
]

@export var draw_distance := 46.0
@export var mobile_draw_distance := 30.0
@export var tile_size := 16.0
@export var max_tiles_per_update := 1

var terrain								# Terrain (or the visual test ground)
var ground_blocker := Callable()		# optional: world rule (city, tower circle, houses, roads)
var tiles: Dictionary = {}					# Vector2i -> Node3D container
var species_count := 0
var _species_meshes: Array = []				# Array of {mesh, material}
var _queue: Array[Vector2i] = []
var _queued: Dictionary = {}
var _far2 := 0.0
var _timer := 0.0
var _built := false
static var _pack_cache: Dictionary = {}

func build(t, rng_seed: int, blocker := Callable()) -> void:
	terrain = t
	species_count = rng_seed
	ground_blocker = blocker
	if OS.has_feature("mobile"):
		draw_distance = mobile_draw_distance
	_far2 = pow(draw_distance + tile_size * 1.7, 2.0)
	_species_meshes.clear()
	for sp in SPECIES:
		var mesh := _species_mesh(sp)
		_species_meshes.append(mesh)
	_built = true

func _species_mesh(sp: Dictionary) -> Mesh:
	var file: String = sp["file"]
	var path := PACK_DIR + file
	var wind_h: float = sp["wind_h"]
	var wind: float = sp["wind"]
	var alpha_cut: bool = sp["alpha"]
	var key := file
	if _pack_cache.has(key):
		return _pack_cache[key]
	var mesh := AnimeStyle.pack_mesh_cached({}, file, path, func(mat_name: String, src_mat: Material) -> Material:
		var tex := AnimeStyle.material_texture(src_mat)
		if tex != null and tex.resource_path.find("Leaves_TwistedTree") >= 0:
			var green := load("res://Assets/nature_trees/Leaves_NormalTree_C.png") as Texture2D
			if green != null:
				tex = green
		var mkey := "cover_%s_%s" % [file, mat_name]
		# Leaves are always alpha cut when the surface has a leafy picture; opaque ones (mushrooms, grass cards) stay solid.
		var cut := alpha_cut and tex != null
		return AnimeStyle.cover_material(mkey, tex, Color(1, 1, 1), wind_h, cut, wind))
	_pack_cache[key] = mesh
	return mesh

func _process(delta: float) -> void:
	if not _built:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	_update_tiles()

func refresh() -> void:
	_update_tiles()

func _update_tiles() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or terrain == null:
		return
	var cp := cam.global_position
	# Follow the render distance too: at a low render distance the near ground cover
	# shrinks with the far plane instead of keeping its full radius.
	var eff := draw_distance
	if cam.far > 0.0:
		eff = minf(draw_distance, maxf(8.0, cam.far * 0.6))
	_far2 = pow(eff + tile_size * 1.7, 2.0)
	var ck := Vector2i(int(floor(cp.x / tile_size)), int(floor(cp.z / tile_size)))
	var rad := int(ceil(eff / tile_size)) + 1
	for key in tiles.keys():
		var ctr := Vector2((key.x + 0.5) * tile_size, (key.y + 0.5) * tile_size)
		if Vector2(cp.x, cp.z).distance_squared_to(ctr) > _far2:
			var node: Node3D = tiles[key]
			tiles.erase(key)
			if node != null and is_instance_valid(node):
				node.queue_free()
	for dz in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var key := ck + Vector2i(dx, dz)
			if tiles.has(key) or _queued.has(key):
				continue
			var ctr := Vector2((key.x + 0.5) * tile_size, (key.y + 0.5) * tile_size)
			if Vector2(cp.x, cp.z).distance_squared_to(ctr) > _far2:
				continue
			_queued[key] = true
			_queue.append(key)
	var made := 0
	while made < max_tiles_per_update and not _queue.is_empty():
		var best_i := 0
		var best_d := 1e18
		for i in _queue.size():
			var k: Vector2i = _queue[i]
			var ctr2 := Vector2((k.x + 0.5) * tile_size, (k.y + 0.5) * tile_size)
			var d := Vector2(cp.x, cp.z).distance_squared_to(ctr2)
			if d < best_d:
				best_d = d
				best_i = i
		var key2 := _queue[best_i]
		_queue.remove_at(best_i)
		_queued.erase(key2)
		if best_d > _far2:
			continue
		_make_tile(key2)
		made += 1

func _make_tile(key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 5521))
	var orig := Vector2(key.x * tile_size, key.y * tile_size)
	var root := Node3D.new()
	root.name = "CoverTile_%d_%d" % [key.x, key.y]
	var area := tile_size * tile_size
	var total := 0
	for si in SPECIES.size():
		var sp: Dictionary = SPECIES[si]
		var mesh: Mesh = _species_meshes[si]
		if mesh == null:
			continue
		var want := int(round(float(sp["density"]) * area * rng.randf_range(0.75, 1.25)))
		var xforms: Array[Transform3D] = []
		var customs: Array[Color] = []
		for _i in want:
			var x := orig.x + rng.randf() * tile_size
			var z := orig.y + rng.randf() * tile_size
			if not _accept(x, z, int(sp["region"]), rng):
				continue
			var h = terrain.height_at(x, z)
			var s := rng.randf_range(float(sp["smin"]), float(sp["smax"]))
			var yaw := rng.randf() * TAU
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(s, s * rng.randf_range(0.85, 1.15), s))
			xforms.append(Transform3D(basis, Vector3(x, h - 0.02, z)))
			customs.append(Color(rng.randf_range(0.86, 1.14), rng.randf_range(0.5, 20.0), 0.0, 0.0))
		if xforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
			mm.set_instance_custom_data(i, customs[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = "Cover_%d" % si
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2.0
		root.add_child(mi)
		total += xforms.size()
	if total == 0:
		root.free()
		tiles[key] = null
		return
	add_child(root)
	tiles[key] = root

# region 0 = everywhere green, 1 = forest floor, 2 = open meadow and forest edge.
# World City Update 001: no flowers, bushes or tall grass in the city, the black
# circle, on the portal dais or inside any building (world `ground_blocker`).
func _accept(x: float, z: float, region: int, rng: RandomNumberGenerator) -> bool:
	if ground_blocker.is_valid() and ground_blocker.call(x, z):
		return false
	var h = terrain.height_at(x, z)
	if h < terrain.sea_level + 1.0:
		return false
	if terrain.stream_distance(x, z) < 8.0:
		return false
	if terrain.dirt_at(x, z) > 0.25:
		return false
	if terrain.slope_at(x, z) > 0.50:
		return false
	var c = terrain.ground_color(x, z, h, 1.0)
	var green := clampf((c.g - c.r) * 3.2 + (c.g - c.b) * 1.6, 0.0, 1.0)
	if green < 0.20:
		return false
	var forest = terrain.forest_amount(x, z)
	var p := 1.0
	if region == 1:
		p = 0.08 + 0.92 * forest
	elif region == 2:
		p = 0.30 + 0.70 * (1.0 - forest)
	else:
		p = 0.55 + 0.45 * green
	# Flower groups and tall grass prefer sunny meadows; keep dense dark forest floor for ferns and mushrooms.
	if region == 2 and h > terrain.sea_level + 55.0:
		p *= 0.35
	return rng.randf() <= p

func clear_tiles() -> void:
	for key in tiles:
		var node = tiles[key]
		if node != null and is_instance_valid(node):
			node.queue_free()
	tiles.clear()
	_queue.clear()
	_queued.clear()
