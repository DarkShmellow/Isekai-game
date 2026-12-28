class_name EnvironmentObjectSystem
extends Node3D
# Environmental object system (rocks) for the huge island. It is separate from the
# terrain and from the vegetation (tree) system. Every rock is an independent
# RockObject scene with its own transform and its own convex-hull collision, grouped in
# chunk nodes so far chunks can be hidden. Near rocks use a detail mesh, far rocks use a
# low-detail mesh (LOD), and rocks beyond view_distance are not drawn. Rocks never
# process per frame. Later systems can remove, replace or harvest single rocks.

const ROCK_SCENE_PATH := "res://scenes/vegetation/rock.tscn"
const ROCK_COLORS: Array[Color] = [
	Color(0.50, 0.52, 0.54), Color(0.58, 0.57, 0.54), Color(0.44, 0.46, 0.49),
]
const MIN_GAP := 3.4
const MAX_TRIES := 70

@export var view_distance := 150.0
@export var lod_distance := 45.0

var terrain: Terrain
var sites: WorldSites
var rocks: Array[RockObject] = []
var chunks: Dictionary = {}
var chunk_size := 160.0
var half_size := 800.0
var chunks_per_side := 10

var _chunk_centers: Dictionary = {}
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
		rock.size_scale = rng.randf_range(0.55, 1.6)
		rock.rock_color = ROCK_COLORS[rng.randi() % ROCK_COLORS.size()]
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
	if sites != null and sites.is_reserved(p.x, p.y):
		return false
	var sp := terrain.spawn_point_xz()
	if p.distance_to(sp) < VillageLayout.CLEAR_RADIUS:
		return false
	var h := terrain.height_at(p.x, p.y)
	if h < terrain.sea_level + 1.2:
		return false
	var slope := terrain.slope_at(p.x, p.y)
	if slope > 0.9:
		return false
	# More rocks on slopes and high ground, fewer on flat lowland.
	var accept := clampf(0.20 + slope * 0.9 + (0.30 if h > terrain.sea_level + 24.0 else 0.0), 0.08, 0.9)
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
		_chunk_centers[key] = Vector3((cx + 0.5) * chunk_size - half_size, 0.0, (cz + 0.5) * chunk_size - half_size)
	return chunks[key]
