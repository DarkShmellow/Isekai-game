class_name VegetationSystem
extends Node3D
# Vegetation system (trees) for the great island, separate from the terrain and from the
# rock (environmental object) system. Every tree is an independent TreeObject scene with
# its own transform and collision, grouped in chunk nodes so whole far chunks can be
# hidden. Near trees show their full tree-pack model; far trees show a cheap far LOD;
# trees beyond view_distance are not drawn. Trees in hidden chunks also turn their
# collision off. Trees never process per frame.
#
# Placement is deterministic for a given seed. A huge, irregular Great Forest fills the
# south-east region (with clearings, grouped stands and two winding forest paths); the
# rest of the island has open fields, scattered trees and smaller woods on gentle, dry
# ground. Trees avoid water, streams, steep cliffs, the existing village clearing, the
# central tower circle and all future settlement sites.

const TREE_SCENE_PATH := "res://scenes/vegetation/tree.tscn"
const MAX_TRIES_FACTOR := 70
const SE_FOREST_SHARE := 0.36			# part of all trees that stands in the Great Forest

@export var view_distance := 300.0		# chunk and per-tree draw distance
@export var lod_distance := 70.0		# near detail ends / far LOD starts
@export var physics_distance := 55.0		# trunk collision only within this distance of the camera
var distant_tree_lod := true			# graphics setting "Distant Tree LOD"
@export var min_gap_forest := 3.0
@export var min_gap_open := 3.8

var terrain: Terrain
var sites: WorldSites
var trees: Array[TreeObject] = []
var chunks: Dictionary = {}				# Vector2i -> Node3D container
var chunk_size := 400.0
var half_size := 3200.0
var chunks_per_side := 16
var forest_tree_count := 0				# trees standing inside the Great Forest

var _forest := FastNoiseLite.new()
var _forest2 := FastNoiseLite.new()
var _edge := FastNoiseLite.new()
var _clear := FastNoiseLite.new()
var _chunk_centers: Dictionary = {}
var _chunk_on: Dictionary = {}      # render state per chunk (distance + view frustum)
var _chunk_phys: Dictionary = {}    # true while the chunk's trees have near collision
var _vis_timer := 0.0
var visibility_report: Dictionary = {"render_chunks": 0, "frustum_hidden": 0, "near_collision": 0}

func build(t: Terrain, s: WorldSites, rng_seed: int, count: int) -> void:
	terrain = t
	sites = s
	half_size = t.size * 0.5
	chunk_size = t.size / float(t.chunks_per_side)
	chunks_per_side = t.chunks_per_side
	_forest.seed = rng_seed + 3
	_forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_forest.frequency = 0.0011
	_forest.fractal_type = FastNoiseLite.FRACTAL_FBM
	_forest.fractal_octaves = 3
	_forest.fractal_gain = 0.5
	_forest2.seed = rng_seed + 41
	_forest2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_forest2.frequency = 0.0026
	_forest2.fractal_type = FastNoiseLite.FRACTAL_FBM
	_forest2.fractal_octaves = 2
	_edge.seed = rng_seed + 77
	_edge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_edge.frequency = 0.0016
	_edge.fractal_type = FastNoiseLite.FRACTAL_FBM
	_edge.fractal_octaves = 2
	_clear.seed = rng_seed + 99
	_clear.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_clear.frequency = 0.0042
	_clear.fractal_type = FastNoiseLite.FRACTAL_FBM
	_clear.fractal_octaves = 2

	var scene := load(TREE_SCENE_PATH) as PackedScene
	if scene == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var placed := PackedVector2Array()
	var forest_target := int(round(float(count) * SE_FOREST_SHARE))
	# Phase A: the Great Forest in the south-east (dense, irregular, with clearings and paths).
	var tries := 0
	var made := 0
	while made < forest_target and tries < forest_target * MAX_TRIES_FACTOR:
		tries += 1
		var p := _random_forest_point(rng)
		if not _good_forest_spot(p, placed, rng):
			continue
		placed.append(p)
		made += 1
		_add_tree(scene, rng, p, true, made)
		forest_tree_count += 1
	# Phase B: the rest of the island (open fields, scattered trees, smaller woods).
	var total_tries := 0
	while made < count and total_tries < count * MAX_TRIES_FACTOR:
		total_tries += 1
		var p := _random_island_point(rng)
		if not _good_spot(p, placed, rng):
			continue
		placed.append(p)
		made += 1
		_add_tree(scene, rng, p, false, made)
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

# Graphics setting "Distant Tree LOD" (trees only):
#   ON  = far trees switch to the cheap FarLOD after lod_distance (normal behaviour)
#   OFF = every drawn tree keeps its full-detail model; tree chunks reach the camera far plane
func set_distant_tree_lod(enabled: bool) -> void:
	distant_tree_lod = enabled
	for tr in trees:
		tr.set_distant_lod(enabled)
	_update_visibility_now()

# Client performance (Dungeon Run Update 001):
#   Rendering: a chunk is drawn only when it is inside the draw distance AND inside the
#   camera view frustum. Chunks outside the view are hidden (no draw calls) and shown
#   again as soon as the camera turns back. Rendering is the ONLY thing view culling
#   turns off: trees near the camera keep their collision even when the camera looks
#   away, so walking backwards into a tree still works.
#   Physics: trunk collision is only active within physics_distance of the camera
#   (far trees cost no physics work).
# `max_dist` is the camera far plane: with Distant Tree LOD OFF, trees stay drawn to it.
func update_visibility(cam_pos: Vector3, max_dist := 0.0, camera: Camera3D = null) -> void:
	var reach := view_distance
	if max_dist > 0.0:
		# Render distance is the camera far plane. Trees are never drawn beyond it.
		# ON: far LOD up to min(view_distance, far). OFF: full model up to the far plane.
		reach = minf(view_distance, max_dist) if distant_tree_lod else max_dist
	var use_frustum := camera != null and camera.is_inside_tree()
	var draw_on := 0
	var frustum_hidden := 0
	var near_collision := 0
	var phys_reach := physics_distance + chunk_size * 0.75
	for key in chunks:
		var c: Node3D = chunks[key]
		var ctr: Vector3 = _chunk_centers[key]
		var d := Vector2(cam_pos.x - ctr.x, cam_pos.z - ctr.z).length()
		var on := d <= reach + chunk_size * 0.75
		if on and use_frustum and not _chunk_in_frustum(camera, ctr):
			on = false
			frustum_hidden += 1
		if on:
			draw_on += 1
		if _chunk_on.get(key, true) != on or c.visible != on:
			c.visible = on
			_chunk_on[key] = on
		# Collision: near trees only, independent from what the camera looks at.
		if d > phys_reach:
			if bool(_chunk_phys.get(key, true)):
				_chunk_phys[key] = false
				for ch in c.get_children():
					if ch is TreeObject and (ch as TreeObject).collision_layer != 0:
						(ch as TreeObject).set_active(false)
		else:
			_chunk_phys[key] = true
			for ch in c.get_children():
				if ch is TreeObject:
					var tr := ch as TreeObject
					var want := Vector2(tr.position.x - cam_pos.x, tr.position.z - cam_pos.z).length() <= physics_distance
					if (tr.collision_layer != 0) != want:
						tr.set_active(want)
					if want:
						near_collision += 1
	visibility_report = {"render_chunks": draw_on, "frustum_hidden": frustum_hidden, "near_collision": near_collision}

# True when any part of the chunk box can be inside the camera view.
func _chunk_in_frustum(camera: Camera3D, ctr: Vector3) -> bool:
	var half := chunk_size * 0.5 + 8.0
	if absf(camera.global_position.x - ctr.x) <= half and absf(camera.global_position.z - ctr.z) <= half:
		return true
	for x in [ctr.x - half, ctr.x + half]:
		for z in [ctr.z - half, ctr.z + half]:
			if camera.is_position_in_frustum(Vector3(float(x), 2.0, float(z))) or camera.is_position_in_frustum(Vector3(float(x), 24.0, float(z))):
				return true
	return false

func _process(delta: float) -> void:
	_vis_timer -= delta
	if _vis_timer > 0.0:
		return
	_vis_timer = 0.3
	_update_visibility_now()

func _update_visibility_now() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		update_visibility(cam.global_position, cam.far, cam)

# --- placement -------------------------------------------------------------

func _add_tree(scene: PackedScene, rng: RandomNumberGenerator, p: Vector2, in_forest: bool, made: int) -> void:
	var h := terrain.height_at(p.x, p.y)
	var alt := h - terrain.sea_level
	var r := rng.randf()
	var kind := 0
	var model := 0
	if alt > 55.0:
		# High mountains: mostly pines.
		kind = 1 if r < 0.8 else 0
	elif alt > 24.0:
		kind = 1 if r < 0.55 else (2 if r < 0.60 else 0)
	else:
		if in_forest:
			kind = 1 if r < 0.20 else (2 if r < 0.28 else 0)
		else:
			kind = 1 if r < 0.22 else (2 if r < 0.26 else 0)
	var first := 0
	var span := 5
	if kind == 1:
		first = 5
		span = 5
	elif kind == 2:
		first = 10
		span = 5		# 2 ancient models + 3 extra twisted trees from nature_pack
	model = first + rng.randi() % span
	var tree := scene.instantiate() as TreeObject
	tree.name = "Tree_%d" % made
	tree.variant = kind
	tree.model_index = model
	tree.tint_index = rng.randi() % TreeObject.TINTS.size()
	var s := rng.randf_range(0.80, 1.30)
	if kind == 2:
		s *= rng.randf_range(0.62, 0.86)	# big ancient trees stay in proportion
	tree.size_scale = s
	tree.lod_distance = lod_distance
	tree.view_distance = view_distance
	tree.position = Vector3(p.x, h, p.y)
	tree.rotation.y = rng.randf() * TAU
	_chunk_for(p.x, p.y).add_child(tree)
	trees.append(tree)

func _se_forest_mask(p: Vector2) -> float:
	var d := p.distance_to(WorldLayout.SE_FOREST_CENTER)
	var edge := WorldLayout.SE_FOREST_RADIUS + _edge.get_noise_2d(p.x + 500.0, p.y - 200.0) * WorldLayout.SE_FOREST_WOBBLE
	return 1.0 - smoothstep(edge - WorldLayout.SE_FOREST_FEATHER, edge + 30.0, d)

func _random_forest_point(rng: RandomNumberGenerator) -> Vector2:
	var a := rng.randf() * TAU
	var r := sqrt(rng.randf()) * (WorldLayout.SE_FOREST_RADIUS + WorldLayout.SE_FOREST_WOBBLE)
	return WorldLayout.SE_FOREST_CENTER + Vector2(cos(a), sin(a)) * r

func _random_island_point(rng: RandomNumberGenerator) -> Vector2:
	var a := rng.randf() * TAU
	var r := sqrt(rng.randf()) * (WorldLayout.ISLAND_BASE_RADIUS + 150.0)
	return Vector2(cos(a), sin(a)) * r

func _good_forest_spot(p: Vector2, placed: PackedVector2Array, rng: RandomNumberGenerator) -> bool:
	var mask := _se_forest_mask(p)
	if mask < 0.15:
		return false
	if rng.randf() > minf(mask * WorldLayout.SE_FOREST_DENSITY, 1.0):
		return false
	# Clearings: small natural open spaces inside the forest.
	var clr := _clear.get_noise_2d(p.x, p.y)
	if clr > 0.30 and rng.randf() < 0.85:
		return false
	# Winding forest paths stay tree-free.
	if WorldLayout.forest_path_distance(p) < 4.5:
		return false
	if not _base_ok(p, min_gap_forest, placed):
		return false
	return true

func _good_spot(p: Vector2, placed: PackedVector2Array, rng: RandomNumberGenerator) -> bool:
	# No extra trees deep inside the Great Forest: phase A already fills it.
	if _se_forest_mask(p) > 0.35:
		return false
	var dens := _forest.get_noise_2d(p.x, p.y)
	var fine := _forest2.get_noise_2d(p.x * 1.3 + 80.0, p.y * 1.3 - 40.0)
	var accept := 0.10 + 0.72 * smoothstep(-0.02, 0.42, dens + fine * 0.35)
	# Very high mountains have sparse trees, not thick forest.
	var h := terrain.height_at(p.x, p.y)
	if h > terrain.sea_level + 82.0:
		accept *= 0.25
	if rng.randf() > accept:
		return false
	if not _base_ok(p, min_gap_open, placed):
		return false
	return true

func _base_ok(p: Vector2, min_gap: float, placed: PackedVector2Array) -> bool:
	if sites != null and sites.is_reserved(p.x, p.y):
		return false
	var sp := terrain.spawn_point_xz()
	if p.distance_to(sp) < VillageLayout.CLEAR_RADIUS:
		return false
	var h := terrain.height_at(p.x, p.y)
	if h < terrain.sea_level + 1.8:
		return false
	if terrain.slope_at(p.x, p.y) > 0.5:
		return false
	# Keep trees out of the stream water and the wet bank right beside it.
	if terrain.stream_distance(p.x, p.y) < 8.0:
		return false
	for q in placed:
		if p.distance_squared_to(q) < min_gap * min_gap:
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
		_chunk_on[key] = true
		_chunk_centers[key] = Vector3((cx + 0.5) * chunk_size - half_size, 0.0, (cz + 0.5) * chunk_size - half_size)
	return chunks[key]
