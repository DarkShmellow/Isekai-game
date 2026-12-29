class_name EnvironmentObjectSystem
extends Node3D
# Environmental object system (rocks) for the great island. It is separate from the
# terrain and from the vegetation (tree) system. Every rock is an independent
# RockObject scene with its own transform and its own convex-hull collision, grouped in
# chunk nodes so far chunks can be hidden. Near rocks use a detail mesh, far rocks use a
# low-detail mesh (LOD), and rocks beyond view_distance are not drawn. Rocks in hidden
# chunks switch their collision off. Rocks never process per frame. Later systems can
# remove, replace or harvest single rocks.

const ROCK_SCENE_PATH := "res://scenes/vegetation/rock.tscn"
const BOULDER_MODELS := 3				# first 3 RockObject models are round boulders
const MIN_GAP := 4.5
const MAX_TRIES := 60
const FORMATION_CHANCE := 0.10			# share of boulders that grow into large rock formations

@export var view_distance := 250.0
@export var lod_distance := 42.0

var terrain: Terrain
var sites: WorldSites
var rocks: Array[RockObject] = []
var chunks: Dictionary = {}
var chunk_size := 400.0
var half_size := 3200.0
var chunks_per_side := 16

var _chunk_centers: Dictionary = {}
var _chunk_on: Dictionary = {}
var _vis_timer := 0.0

func build(t: Terrain, s: WorldSites, rng_seed: int, count: int) -> void:
	terrain = t
	sites = s
	half_size = t.size * 0.5
	chunk_size = t.size / float(t.chunks_per_side)
	chunks_per_side = t.chunks_per_side
	var scene := load(ROCK_SCENE_PATH) as PackedScene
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
		var rock := scene.instantiate() as RockObject
		rock.name = "Rock_%d" % made
		# Visual overhaul: rounded boulders, flat stones and (now and then) large rock formations.
		var r := rng.randf()
		if r < 0.60:
			rock.model_index = rng.randi() % BOULDER_MODELS
			if rng.randf() < FORMATION_CHANCE:
				rock.size_scale = rng.randf_range(2.8, 5.0)
			else:
				rock.size_scale = rng.randf_range(0.65, 2.0)
		else:
			rock.model_index = BOULDER_MODELS + rng.randi() % (RockObject.MODELS.size() - BOULDER_MODELS)
			rock.size_scale = rng.randf_range(0.7, 1.8)
		rock.tint_index = rng.randi() % RockObject.TINTS.size()
		rock.lod_distance = lod_distance
		rock.view_distance = view_distance
		rock.position = Vector3(p.x, h, p.y)
		rock.rotation.y = rng.randf() * TAU
		_chunk_for(p.x, p.y).add_child(rock)
		rocks.append(rock)
	_update_visibility_now()

func rock_count() -> int:
	return rocks.size()

# Remove one rock from the system and the scene. Terrain is not touched.
func remove_rock(rock: RockObject) -> void:
	if rock == null:
		return
	rocks.erase(rock)
	if is_instance_valid(rock):
		rock.remove_object()

func update_visibility(cam_pos: Vector3, max_dist := 0.0) -> void:
	var reach := view_distance
	if max_dist > 0.0:
		reach = minf(view_distance, max_dist)	# never drawn beyond the render distance
	for key in chunks:
		var c: Node3D = chunks[key]
		var ctr: Vector3 = _chunk_centers[key]
		var d := Vector2(cam_pos.x - ctr.x, cam_pos.z - ctr.z).length()
		var on := d <= reach + chunk_size * 0.75
		if _chunk_on.get(key, true) == on and c.visible == on:
			continue
		c.visible = on
		_chunk_on[key] = on
		for ch in c.get_children():
			if ch is RockObject:
				(ch as RockObject).set_active(on)

func _process(delta: float) -> void:
	_vis_timer -= delta
	if _vis_timer > 0.0:
		return
	_vis_timer = 0.3
	_update_visibility_now()

func _update_visibility_now() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		update_visibility(cam.global_position, cam.far)

func _random_island_point(rng: RandomNumberGenerator) -> Vector2:
	var a := rng.randf() * TAU
	var r := sqrt(rng.randf()) * (WorldLayout.ISLAND_BASE_RADIUS + 100.0)
	return Vector2(cos(a), sin(a)) * r

func _good_spot(p: Vector2, placed: PackedVector2Array, rng: RandomNumberGenerator) -> bool:
	if sites != null and sites.is_reserved(p.x, p.y):
		return false
	var sp := terrain.spawn_point_xz()
	if p.distance_to(sp) < VillageLayout.CLEAR_RADIUS:
		return false
	var h := terrain.height_at(p.x, p.y)
	if h < terrain.sea_level + 1.2:
		return false
	if terrain.stream_distance(p.x, p.y) < 7.5:
		return false
	var slope := terrain.slope_at(p.x, p.y)
	if slope > 0.9:
		return false
	# More rocks on slopes, high ground and cliffs, fewer on flat lowland.
	var accept := clampf(0.16 + slope * 1.0 + (0.30 if h > terrain.sea_level + 30.0 else 0.0) + (0.25 if terrain.cliff_at(p.x, p.y) > 0.15 else 0.0), 0.06, 0.9)
	if rng.randf() > accept:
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
		node.name = "RockChunk_%d_%d" % [cx, cz]
		add_child(node)
		chunks[key] = node
		_chunk_on[key] = true
		_chunk_centers[key] = Vector3((cx + 0.5) * chunk_size - half_size, 0.0, (cz + 0.5) * chunk_size - half_size)
	return chunks[key]
