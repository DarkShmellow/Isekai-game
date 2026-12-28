class_name VegetationSystem
extends Node3D
# Vegetation system (trees) for the huge island, separate from the terrain and from the
# rock (environmental object) system. Every tree is an independent TreeObject scene with
# its own transform and collision, grouped in chunk nodes so whole far chunks can be
# hidden. Near trees show detailed meshes; far trees show a low-detail mesh (LOD), and
# trees beyond view_distance are not drawn. Trees never process per frame.
#
# Placement is deterministic for a given seed: trees cluster into forests on gentle,
# dry ground, avoid water, steep cliffs, the existing village clearing, the central
# tower circle and the future settlement sites.

const TREE_SCENE_PATH := "res://scenes/vegetation/tree.tscn"
const MIN_GAP := 4.2			# metres between two trees
const MAX_TRIES := 70			# tries per tree before giving up
const LEAF_COLORS: Array[Color] = [
	Color(0.20, 0.46, 0.24), Color(0.27, 0.53, 0.27), Color(0.18, 0.40, 0.23),
	Color(0.34, 0.56, 0.29), Color(0.30, 0.48, 0.22),
]

@export var view_distance := 150.0	# chunk and per-tree draw distance
@export var lod_distance := 55.0	# near detail ends / far LOD starts

var terrain: Terrain
var sites: WorldSites
var trees: Array[TreeObject] = []
var chunks: Dictionary = {}			# Vector2i -> Node3D container
var chunk_size := 160.0
var half_size := 800.0
var chunks_per_side := 10

var _forest := FastNoiseLite.new()
var _chunk_centers: Dictionary = {}	# Vector2i -> Vector3 (chunk centre on the ground plane)
var _vis_timer := 0.0

func build(t: Terrain, s: WorldSites, rng_seed: int, count: int) -> void:
	terrain = t
	sites = s
	half_size = t.size * 0.5
	chunk_size = t.size / float(t.chunks_per_side)
	chunks_per_side = t.chunks_per_side
	_forest.seed = rng_seed + 3
	_forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_forest.frequency = 0.0065
	_forest.fractal_type = FastNoiseLite.FRACTAL_FBM
	_forest.fractal_octaves = 3
	_forest.fractal_gain = 0.5

	var scene := load(TREE_SCENE_PATH) as PackedScene
	if scene == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var placed := PackedVector2Array()
	var tries := 0
	var made := 0
	while made < count and tries < count * MAX_TRIES:
		tries += 1
		var p := _random_island_point(rng)
		if not _good_spot(p, placed, rng):
			continue
		placed.append(p)
		made += 1
		var h := terrain.height_at(p.x, p.y)
		var alt := h - terrain.sea_level
		var r := rng.randf()
		var tree := scene.instantiate() as TreeObject
		tree.name = "Tree_%d" % made
		if alt > 26.0:
			tree.variant = 2 if r < 0.45 else 0
		elif alt < 13.0:
			tree.variant = 1 if r < 0.65 else 0
		else:
			tree.variant = 1 if r < 0.40 else (2 if r < 0.58 else 0)
		tree.size_scale = rng.randf_range(0.82, 1.5)
		tree.leaf_color = LEAF_COLORS[rng.randi() % LEAF_COLORS.size()]
		tree.lod_distance = lod_distance
		tree.view_distance = view_distance
		tree.position = Vector3(p.x, h, p.y)
		tree.rotation.y = rng.randf() * TAU
		_chunk_for(p.x, p.y).add_child(tree)
		trees.append(tree)
	_update_visibility_now()

func tree_count() -> int:
	return trees.size()

# Remove one tree from the system and the scene. Terrain is not touched.
func remove_tree(tree: TreeObject) -> void:
	if tree == null:
		return
	trees.erase(tree)
	if is_instance_valid(tree):
		tree.remove_object()

# Hide far tree chunks and show near chunks (called a few times per second).
func update_visibility(cam_pos: Vector3) -> void:
	for key in chunks:
		var c: Node3D = chunks[key]
		var ctr: Vector3 = _chunk_centers[key]
		var d := Vector2(cam_pos.x - ctr.x, cam_pos.z - ctr.z).length()
		c.visible = d <= view_distance + chunk_size * 0.75

func _process(delta: float) -> void:
	_vis_timer -= delta
	if _vis_timer > 0.0:
		return
	_vis_timer = 0.3
	_update_visibility_now()

func _update_visibility_now() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		update_visibility(cam.global_position)

func _random_island_point(rng: RandomNumberGenerator) -> Vector2:
	var a := rng.randf() * TAU
	var r := sqrt(rng.randf()) * (WorldLayout.ISLAND_FULL_RADIUS + 30.0)
	return Vector2(cos(a), sin(a)) * r

func _good_spot(p: Vector2, placed: PackedVector2Array, rng: RandomNumberGenerator) -> bool:
	# Forest density noise: dense woods in some places, open land in others.
	var dens := _forest.get_noise_2d(p.x, p.y)
	var accept := clampf((dens + 0.08) * 1.35, 0.025, 1.0)
	if rng.randf() > accept:
		return false
	if sites != null and sites.is_reserved(p.x, p.y):
		return false
	var sp := terrain.spawn_point_xz()
	if p.distance_to(sp) < VillageLayout.CLEAR_RADIUS:
		return false
	var h := terrain.height_at(p.x, p.y)
	if h < terrain.sea_level + 1.8:
		return false
	if terrain.slope_at(p.x, p.y) > 0.55:
		return false
	for q in placed:
		if p.distance_to(q) < MIN_GAP:
			return false
	return true

func _chunk_for(x: float, z: float) -> Node3D:
	var cx := clampi(int(floor((x + half_size) / chunk_size)), 0, chunks_per_side - 1)
	var cz := clampi(int(floor((z + half_size) / chunk_size)), 0, chunks_per_side - 1)
	var key := Vector2i(cx, cz)
	if not chunks.has(key):
		var node := Node3D.new()
		node.name = "TreeChunk_%d_%d" % [cx, cz]
		add_child(node)
		chunks[key] = node
		_chunk_centers[key] = Vector3((cx + 0.5) * chunk_size - half_size, 0.0, (cz + 0.5) * chunk_size - half_size)
	return chunks[key]
