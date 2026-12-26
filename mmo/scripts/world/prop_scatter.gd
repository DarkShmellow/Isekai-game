class_name PropScatter
extends Node3D
# Scatters simple low-poly trees and rocks on the dry, gentle parts of the terrain.
# Every prop is a StaticBody3D on layer 1, so the player and the camera collide with it.

const TRUNK_COLOR := Color(0.42, 0.29, 0.18)
const LEAF_COLORS: Array[Color] = [Color(0.22, 0.50, 0.26), Color(0.29, 0.57, 0.28), Color(0.19, 0.44, 0.25), Color(0.36, 0.60, 0.30)]
const ROCK_COLORS: Array[Color] = [Color(0.50, 0.52, 0.54), Color(0.58, 0.57, 0.54), Color(0.44, 0.46, 0.49)]
const MIN_GAP := 4.5		# meters between two props
const SPAWN_CLEAR := 16.0	# no props inside this radius around the spawn point
const MAX_TRIES := 40		# tries per prop before giving up

# Tree foliage layers: [bottom radius, height, center y], multiplied by the tree scale.
const TREE_LAYERS := [[1.75, 2.2, 2.9], [1.35, 1.9, 4.1], [0.95, 1.6, 5.2]]

var _mats: Dictionary = {}
var _counter := 0

func scatter(terrain: Terrain, trees: int, rocks: int, rng_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var placed: PackedVector2Array = []
	var made := 0
	var tries := 0
	while made < trees and tries < trees * MAX_TRIES:
		tries += 1
		var p := _random_point(rng, terrain.size * 0.5)
		if not _is_good_spot(terrain, p, placed):
			continue
		placed.append(p)
		_add_tree(p, terrain.height_at(p.x, p.y), rng)
		made += 1
	made = 0
	tries = 0
	while made < rocks and tries < rocks * MAX_TRIES:
		tries += 1
		var p := _random_point(rng, terrain.size * 0.5)
		if not _is_good_spot(terrain, p, placed):
			continue
		placed.append(p)
		_add_rock(p, terrain.height_at(p.x, p.y), rng)
		made += 1

func _random_point(rng: RandomNumberGenerator, half: float) -> Vector2:
	var a := rng.randf() * TAU
	var r := sqrt(rng.randf()) * half * 0.70
	return Vector2(cos(a), sin(a)) * r

func _is_good_spot(terrain: Terrain, p: Vector2, placed: PackedVector2Array) -> bool:
	var h := terrain.height_at(p.x, p.y)
	if h < terrain.sea_level + 1.4:
		return false
	if terrain.slope_at(p.x, p.y) > 0.55:
		return false
	if p.distance_to(terrain.spawn_point_xz()) < SPAWN_CLEAR:
		return false
	for q in placed:
		if p.distance_to(q) < MIN_GAP:
			return false
	return true

func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html(false)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		m.metallic_specular = 0.15
		_mats[key] = m
	return _mats[key]

func _add_tree(p: Vector2, y: float, rng: RandomNumberGenerator) -> void:
	var s := rng.randf_range(0.85, 1.35)
	_counter += 1
	var body := StaticBody3D.new()
	body.name = "Tree_%d" % _counter
	body.position = Vector3(p.x, y, p.y)
	body.rotation.y = rng.randf() * TAU

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16 * s
	trunk.bottom_radius = 0.26 * s
	trunk.height = 2.4 * s
	trunk.radial_segments = 7
	trunk.rings = 1
	var tm := MeshInstance3D.new()
	tm.mesh = trunk
	tm.position.y = 1.2 * s
	tm.material_override = _mat(TRUNK_COLOR)
	body.add_child(tm)

	var leaf := _mat(LEAF_COLORS[rng.randi() % LEAF_COLORS.size()])
	for layer in TREE_LAYERS:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = layer[0] * s
		cone.height = layer[1] * s
		cone.radial_segments = 8
		cone.rings = 1
		var cm := MeshInstance3D.new()
		cm.mesh = cone
		cm.position.y = layer[2] * s
		cm.material_override = leaf
		body.add_child(cm)

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.35 * s
	shape.height = 2.6 * s
	col.shape = shape
	col.position.y = 1.3 * s
	body.add_child(col)
	add_child(body)

func _add_rock(p: Vector2, y: float, rng: RandomNumberGenerator) -> void:
	var s := rng.randf_range(0.6, 1.5)
	_counter += 1
	var body := StaticBody3D.new()
	body.name = "Rock_%d" % _counter
	body.position = Vector3(p.x, y, p.y)
	body.rotation.y = rng.randf() * TAU

	var mesh := SphereMesh.new()
	mesh.radius = 0.8
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.scale = Vector3(1.2 * s, 0.75 * s, 1.0 * s)
	mi.position.y = 0.18 * s
	mi.material_override = _mat(ROCK_COLORS[rng.randi() % ROCK_COLORS.size()])
	body.add_child(mi)

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.85 * s
	col.shape = shape
	col.position.y = 0.3 * s
	col.scale = Vector3(1.1, 0.75, 1.0)
	body.add_child(col)
	add_child(body)
