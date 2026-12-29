class_name VillageNav
extends RefCounted
# Walking graph for the village. Nodes are the named village markers plus a few helper
# points around the plaza and on the roads. Two nodes are connected when a capsule with
# the villager's body size can sweep from one to the other without touching anything.
# That body-clearance test means a narrow gap (too small for the villager) never becomes
# a link, so villagers never try to squeeze through it. House doors and the player are
# left out of the test, because villagers open a door before they walk through it and
# the player moves (the villager steers around the player at run time).
# route(from, to) gives a list of world points to walk along, using AStar3D.
# spot_blocked() and segment_clear() use the same body capsule, so the villager's
# run-time obstacle checks and the path graph agree on what is "too narrow".

const EDGE_MAX_DIST := 30.0		# longest straight walk between two nodes (metres)
const RAY_MASK := 1				# world colliders only (NPCs are on layer 0)
# Body capsule of a villager (body radius 0.3 + safety margin), used for clearance.
const BODY_RADIUS := 0.36
const BODY_HEIGHT := 1.6
const BODY_CENTER_Y := 0.9
const SNAP_FROM_DIST := 0.35		# do not walk back to a node we already stand on
const SNAP_TO_DIST := 0.05
const ANCHOR_KEYS := [
	"spawn", "plaza", "well", "market_1", "market_2", "market_3",
	"house_1_door", "house_2_door", "house_3_door", "house_4_door", "house_5_door",
	"house_1_inside", "house_2_inside", "house_3_inside", "house_4_inside", "house_5_inside",
	"house_6_door", "house_6_back_door", "house_6_inside", "house_6_stair_front", "house_6_stair_base",
	"house_6_stair_top", "house_6_landing", "house_6_upstairs",
	"blacksmith_door", "blacksmith_inside", "farm_gate", "farm_inside",
	"road_north", "road_south",
]

var points: Array[Vector3] = []
var names: PackedStringArray = PackedStringArray()

var _astar := AStar3D.new()
var _village: Node3D				# owns `markers` and `terrain` (Village or City)
var _edges := 0
var _edge_pairs: Array[Vector2i] = []	# [i, j] of every link, for tests
var _space: PhysicsDirectSpaceState3D	# physics space used for all clearance queries
var _shape: CapsuleShape3D				# body capsule for clearance queries
var _exclude: Array[RID] = []			# doors (and the player) that never block
var _query: PhysicsShapeQueryParameters3D	# reused query object (no per-call allocate)
var _base_exclude: Array[RID] = []

# `anchor_keys` replaces the village anchor list when `add_defaults` is false (the
# city passes its own markers and its own street helper nodes).
func build(village: Node3D, exclude_rids: Array[RID] = [], anchor_keys: PackedStringArray = PackedStringArray(), add_defaults := true) -> void:
	_village = village
	points.clear()
	names = PackedStringArray()
	_astar = AStar3D.new()
	_edges = 0
	_edge_pairs.clear()
	_exclude.clear()
	for r in exclude_rids:
		_exclude.append(r)
	if village == null:
		return
	_shape = CapsuleShape3D.new()
	_shape.radius = BODY_RADIUS
	_shape.height = BODY_HEIGHT
	_space = village.get_world_3d().direct_space_state
	_base_exclude = []
	for r in _exclude:
		_base_exclude.append(r)
	_query = PhysicsShapeQueryParameters3D.new()
	_query.shape = _shape
	_query.collision_mask = RAY_MASK
	_query.collide_with_bodies = true
	_query.collide_with_areas = false
	_query.exclude = _base_exclude
	# 1. named anchor nodes from the markers
	var keys: PackedStringArray = ANCHOR_KEYS if add_defaults else anchor_keys
	for key in keys:
		if village.markers.has(key):
			_add_node(key, village.markers[key] as Vector3)
	if add_defaults:
		# 2. helper nodes: two rings around the plaza, a few points on the roads
		for k in 8:
			var a := deg_to_rad(float(k) * 45.0)
			_add_local("ring_4_%d" % k, cos(a) * 4.8, sin(a) * 4.8)
			_add_local("ring_8_%d" % k, cos(a) * 8.5, sin(a) * 8.5)
		_add_local("road_north_mid", -1.0, -16.5)
		_add_local("road_south_mid", 0.0, 12.0)
		_add_local("road_farm", 2.5, 17.5)
		_add_local("plaza_mid", 0.0, 3.0)
		# two helper points on the open ground between the inn, the blacksmith and the
		# two-storey house (city block gap), so the new house door connects to the graph
		_add_local("house_6_junction", -8.0, 11.5)
		_add_local("house_6_path", -13.5, 11.9)
	# 3. edges: the whole body must fit along the line
	var n := points.size()
	for i in n:
		_astar.add_point(i, points[i])
	for i in n:
		for j in range(i + 1, n):
			if _xz_dist(points[i], points[j]) > EDGE_MAX_DIST:
				continue
			if segment_clear(points[i], points[j]):
				_astar.connect_points(i, j, true)
				_edges += 1
				_edge_pairs.append(Vector2i(i, j))

func node_count() -> int:
	return points.size()

func edge_count() -> int:
	return _edges

# Node index pairs [i, j] of every path link.
func edge_pairs() -> Array[Vector2i]:
	return _edge_pairs

func find_node(point: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in points.size():
		var d := _xz_dist(points[i], point)
		if d < best_d:
			best_d = d
			best = i
	return best

func has_named(node_name: String) -> bool:
	return names.find(node_name) != -1

func named_point(node_name: String) -> Vector3:
	var idx := names.find(node_name)
	if idx == -1:
		return Vector3.ZERO
	return points[idx]

func nearest_named(point: Vector3) -> String:
	var idx := find_node(point)
	return "" if idx == -1 else String(names[idx])

# World points to walk along from `from` to `to`. Empty when there is no path.
func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if points.is_empty():
		return out
	var i_from := find_node(from)
	var i_to := find_node(to)
	if i_from == -1 or i_to == -1:
		return out
	var ids := _astar.get_id_path(i_from, i_to)
	if ids.is_empty():
		return out
	var start := 0
	if _xz_dist(points[ids[0]], from) <= SNAP_FROM_DIST:
		start = 1
	for k in range(start, ids.size()):
		out.append(_ground(points[ids[k]]))
	var goal := _ground(to)
	if out.is_empty():
		return out
	if _xz_dist(out[out.size() - 1], goal) > SNAP_TO_DIST:
		out.append(goal)
	return out

# True when the villager body fits at `ground_pos` without touching a wall, prop or the
# ground slope. Doors and the player are ignored (see build()).
func spot_blocked(ground_pos: Vector3, exclude_rids: Array = []) -> bool:
	if _space == null or _shape == null or _query == null:
		return false
	var q := _body_query(ground_pos, exclude_rids)
	return not _space.intersect_shape(q, 1).is_empty()

# True when the whole body capsule can move in a straight line from `a` to `b` (ground
# points) without touching anything solid. This is the body-clearance test: a gap that
# is narrower than the body blocks the line.
func segment_clear(a: Vector3, b: Vector3, exclude_rids: Array = []) -> bool:
	if _space == null or _shape == null:
		return true
	var q := _body_query(a, exclude_rids)
	q.motion = b - a
	var hit := _space.cast_motion(q)
	return hit.size() >= 2 and hit[0] >= 0.999

# One reused query object: NPC obstacle checks run every physics frame, so no new
# query and no new exclude array is made for the common case (no extra excludes).
func _body_query(ground_pos: Vector3, exclude_rids: Array) -> PhysicsShapeQueryParameters3D:
	var q := _query
	q.transform = Transform3D(Basis.IDENTITY, ground_pos + Vector3.UP * BODY_CENTER_Y)
	q.motion = Vector3.ZERO
	if exclude_rids.is_empty():
		q.exclude = _base_exclude
	else:
		var ex: Array[RID] = _base_exclude.duplicate()
		for r in exclude_rids:
			var rid := r as RID
			if not ex.has(rid):
				ex.append(rid)
		q.exclude = ex
	return q

func _add_node(node_name: String, world_pos: Vector3) -> void:
	names.append(node_name)
	points.append(_ground(world_pos))

func _add_local(node_name: String, lx: float, lz: float) -> void:
	var gx := _village.position.x + lx
	var gz := _village.position.z + lz
	var ly: float = _village.terrain.height_at(gx, gz)
	var w := _village.to_global(Vector3(lx, ly, lz))
	_add_node(node_name, Vector3(w.x, _village.terrain.height_at(w.x, w.z), w.z))

# Ground point on the terrain, or the point's own height when it is above the terrain
# (upper floor, stair top). Ground-floor and outdoor points are unchanged.
func _ground(p: Vector3) -> Vector3:
	if _village == null or _village.terrain == null:
		return p
	var ty: float = _village.terrain.height_at(p.x, p.z)
	return Vector3(p.x, p.y if p.y > ty + 0.25 else ty, p.z)

func _xz_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
