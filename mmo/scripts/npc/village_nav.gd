class_name VillageNav
extends RefCounted
# Walking graph for the village. Nodes are the named village markers plus a few helper
# points around the plaza and on the roads. Two nodes are connected when three physics
# rays between them (at 0.45, 1.0 and 1.65 m height) hit nothing. House doors are left
# out of the ray test, because villagers open a door before they walk through it.
# route(from, to) gives a list of world points to walk along, using AStar3D.

const EDGE_MAX_DIST := 30.0		# longest straight walk between two nodes (metres)
const RAY_MASK := 1			# world colliders only (NPCs are on layer 2)
const RAY_HEIGHTS: Array[float] = [0.45, 1.0, 1.65]
const SNAP_FROM_DIST := 0.35		# do not walk back to a node we already stand on
const SNAP_TO_DIST := 0.05
const ANCHOR_KEYS := [
	"spawn", "plaza", "well", "market_1", "market_2", "market_3",
	"house_1_door", "house_2_door", "house_3_door", "house_4_door", "house_5_door",
	"house_1_inside", "house_2_inside", "house_3_inside", "house_4_inside", "house_5_inside",
	"blacksmith_door", "blacksmith_inside", "farm_gate", "farm_inside",
	"road_north", "road_south",
]

var points: Array[Vector3] = []
var names: PackedStringArray = PackedStringArray()

var _astar := AStar3D.new()
var _village: Village
var _edges := 0

func build(village: Village, exclude_rids: Array[RID] = []) -> void:
	_village = village
	points.clear()
	names = PackedStringArray()
	_astar = AStar3D.new()
	_edges = 0
	if village == null:
		return
	# 1. named anchor nodes from the village markers
	for key in ANCHOR_KEYS:
		if village.markers.has(key):
			_add_node(key, village.markers[key] as Vector3)
	# 2. helper nodes: two rings around the plaza, a few points on the roads
	for k in 8:
		var a := deg_to_rad(float(k) * 45.0)
		_add_local("ring_4_%d" % k, cos(a) * 4.8, sin(a) * 4.8)
		_add_local("ring_8_%d" % k, cos(a) * 8.5, sin(a) * 8.5)
	_add_local("road_north_mid", -1.0, -16.5)
	_add_local("road_south_mid", 0.0, 12.0)
	_add_local("road_farm", 2.5, 17.5)
	_add_local("plaza_mid", 0.0, 3.0)
	# 3. edges: clear line of sight at all three heights
	var n := points.size()
	for i in n:
		_astar.add_point(i, points[i])
	var space := village.get_world_3d().direct_space_state
	for i in n:
		for j in range(i + 1, n):
			if _xz_dist(points[i], points[j]) > EDGE_MAX_DIST:
				continue
			if _clear(space, points[i], points[j], exclude_rids):
				_astar.connect_points(i, j, true)
				_edges += 1

func node_count() -> int:
	return points.size()

func edge_count() -> int:
	return _edges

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

func _add_node(node_name: String, world_pos: Vector3) -> void:
	names.append(node_name)
	points.append(_ground(world_pos))

func _add_local(node_name: String, lx: float, lz: float) -> void:
	var gx := _village.position.x + lx
	var gz := _village.position.z + lz
	var ly := _village.terrain.height_at(gx, gz)
	var w := _village.to_global(Vector3(lx, ly, lz))
	_add_node(node_name, Vector3(w.x, _village.terrain.height_at(w.x, w.z), w.z))

func _ground(p: Vector3) -> Vector3:
	if _village == null or _village.terrain == null:
		return p
	return Vector3(p.x, _village.terrain.height_at(p.x, p.z), p.z)

func _clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, exclude: Array[RID]) -> bool:
	for h in RAY_HEIGHTS:
		var off := Vector3.UP * h
		var q := PhysicsRayQueryParameters3D.create(a + off, b + off, RAY_MASK, exclude)
		if not space.intersect_ray(q).is_empty():
			return false
	return true

func _xz_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
