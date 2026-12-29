class_name GrassField
extends Node3D
# Dense, wind-swept anime grass around the player (World Visual Overhaul 001).
# Separate from the terrain and vegetation: the ground itself is not changed. Grass is
# drawn as small tiles of MultiMesh clusters (curved blades, GrassClusterMesh) that
# appear near the camera and are freed when far away, so the 6.4 km island never holds
# millions of blades at once. No collision. Deterministic for a fixed world seed.

@export var draw_distance := 36.0
@export var mobile_draw_distance := 24.0
@export var tile_size := 12.0
@export var clusters_per_tile := 300		# tufts per 12 x 12 m tile
@export var max_tiles_per_update := 2

var terrain								# Terrain (or the visual test ground)
var ground_blocker := Callable()		# optional: world rule (city, tower circle, houses, roads)
var tiles: Dictionary = {}					# Vector2i -> MeshInstance3D
var tile_count := 0
var _cluster_mesh: Mesh
var _queue: Array[Vector2i] = []
var _queued: Dictionary = {}
var _far2 := 0.0
var _timer := 0.0
var _built := false

func build(t, blocker := Callable()) -> void:
	terrain = t
	ground_blocker = blocker
	if OS.has_feature("mobile"):
		draw_distance = mobile_draw_distance
	_far2 = pow(draw_distance + tile_size * 1.7, 2.0)
	_cluster_mesh = GrassClusterMesh.build(7)
	_built = true

func _process(delta: float) -> void:
	if not _built:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.2
	_update_tiles()

# Force an immediate update (used by tools and tests that teleport the camera).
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
			var ctr := Vector2((k.x + 0.5) * tile_size, (k.y + 0.5) * tile_size)
			var d := Vector2(cp.x, cp.z).distance_squared_to(ctr)
			if d < best_d:
				best_d = d
				best_i = i
		var key := _queue[best_i]
		_queue.remove_at(best_i)
		_queued.erase(key)
		if best_d > _far2:
			continue
		_make_tile(key)
		made += 1

func _make_tile(key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 7701))
	var orig := Vector2(key.x * tile_size, key.y * tile_size)
	var xforms: Array[Transform3D] = []
	var customs: Array[Color] = []
	# Jittered grid so tufts cover the tile evenly but never look like rows.
	var side := int(ceil(sqrt(float(clusters_per_tile))))
	var step := tile_size / float(side)
	for gz in side:
		for gx in side:
			var x := orig.x + (gx + rng.randf()) * step
			var z := orig.y + (gz + rng.randf()) * step
			if not _accept(x, z, rng):
				continue
			var h = terrain.height_at(x, z)
			var scale := rng.randf_range(0.72, 1.28)
			var yaw := rng.randf() * TAU
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale, rng.randf_range(0.75, 1.35), scale))
			xforms.append(Transform3D(basis, Vector3(x, h - 0.03, z)))
			customs.append(Color(rng.randf_range(0.80, 1.18), rng.randf_range(0.5, 20.0), 0.0, 0.0))
	if xforms.is_empty():
		tiles[key] = null
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _cluster_mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_custom_data(i, customs[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "GrassTile_%d_%d" % [key.x, key.y]
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2.0
	add_child(mi)
	tiles[key] = mi
	tile_count += 1

# Grass grows on green, gently sloped, dry ground away from stream water and village dirt.
# World City Update 001: no grass in the central black circle, in the city, on the
# portal dais, inside buildings or on any solid structure (world `ground_blocker`).
func _accept(x: float, z: float, rng: RandomNumberGenerator) -> bool:
	if ground_blocker.is_valid() and ground_blocker.call(x, z):
		return false
	var h = terrain.height_at(x, z)
	if h < terrain.sea_level + 0.8:
		return false
	if terrain.stream_distance(x, z) < 5.2:
		return false
	if terrain.dirt_at(x, z) > 0.30:
		return false
	if terrain.slope_at(x, z) > 0.66:
		return false
	var c = terrain.ground_color(x, z, h, 1.0)
	var green := clampf((c.g - c.r) * 3.2 + (c.g - c.b) * 1.6, 0.0, 1.0)
	if green < 0.22:
		return false
	# Lush meadows are thick; dry uplands, forest floor and rock edges are thinner.
	var forest = terrain.forest_amount(x, z)
	var dens := 0.35 + 0.65 * green
	dens *= 1.0 - 0.30 * forest
	return rng.randf() <= dens

# Free every tile (used if the grass system is ever rebuilt).
func clear_tiles() -> void:
	for key in tiles:
		var node = tiles[key]
		if node != null and is_instance_valid(node):
			node.queue_free()
	tiles.clear()
	_queue.clear()
	_queued.clear()
