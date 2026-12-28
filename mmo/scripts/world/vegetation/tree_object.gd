class_name TreeObject
extends StaticBody3D
# One independent, reusable tree. It is a real scene (scenes/vegetation/tree.tscn) with its
# own transform and its own collision (a slim trunk cylinder; the leaves are not solid).
# It is NOT part of the terrain mesh: it can be moved, replaced or removed without
# touching the terrain or any other tree.
#
# Architecture for later systems (not implemented yet): every tree is in the group
# "vegetation", carries plain data in `resource_yields`, and can be removed with
# remove_object(). Cutting, burning, gathering and regrowth will build on these objects.

@export_enum("pine", "broadleaf", "tall_pine") var variant := 0
@export var size_scale := 1.0
@export var leaf_color := Color(0.22, 0.50, 0.26)
@export var trunk_color := Color(0.42, 0.29, 0.18)
@export var lod_distance := 55.0		# near meshes end here; the low-detail mesh starts
@export var view_distance := 150.0		# farthest distance the tree is drawn
@export var resource_yields := {"wood": 3}	# data for future harvesting; no gameplay yet

var built := false
var trunk_radius := 0.0
var trunk_height := 0.0
var far_lod: MeshInstance3D

const TRUNK_RADIUS := 0.26
# Foliage layers as [bottom radius, height, center y] x size_scale.
const PINE_LAYERS := [[1.75, 2.2, 2.9], [1.35, 1.9, 4.1], [0.95, 1.6, 5.2]]
const TALL_LAYERS := [[1.45, 2.0, 2.8], [1.25, 1.9, 4.0], [1.0, 1.8, 5.2], [0.7, 1.6, 6.3]]
const BROAD_LAYERS := [[1.65, 3.25], [1.15, 4.35]]	# [radius, center y]

static var _mat_cache: Dictionary = {}

func _ready() -> void:
	if not built:
		build()

func build() -> void:
	if built:
		return
	built = true
	add_to_group("vegetation")
	var s := size_scale
	trunk_radius = TRUNK_RADIUS * s
	trunk_height = 2.4 * s
	var trunk_mat := _mat(trunk_color)
	var leaf_mat := _mat(leaf_color)

	# Trunk: must stay the first mesh child (tests read it as the tree trunk).
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16 * s
	trunk.bottom_radius = 0.26 * s
	trunk.height = 2.4 * s
	trunk.radial_segments = 7
	trunk.rings = 1
	var tm := MeshInstance3D.new()
	tm.name = "Trunk"
	tm.mesh = trunk
	tm.position.y = 1.2 * s
	tm.material_override = trunk_mat
	tm.visibility_range_end = lod_distance
	add_child(tm)

	if variant == 1:
		# Broadleaf: round canopy of two low-poly balls.
		for layer in BROAD_LAYERS:
			var ball := SphereMesh.new()
			ball.radius = layer[0] * s
			ball.height = layer[0] * 2.0 * s
			ball.radial_segments = 8
			ball.rings = 4
			var bm := MeshInstance3D.new()
			bm.name = "Leaves"
			bm.mesh = ball
			bm.position.y = layer[1] * s
			bm.material_override = leaf_mat
			bm.visibility_range_end = lod_distance
			add_child(bm)
	else:
		var layers: Array = TALL_LAYERS if variant == 2 else PINE_LAYERS
		for layer in layers:
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = layer[0] * s
			cone.height = layer[1] * s
			cone.radial_segments = 8
			cone.rings = 1
			var cm := MeshInstance3D.new()
			cm.name = "Leaves"
			cm.mesh = cone
			cm.position.y = layer[2] * s
			cm.material_override = leaf_mat
			cm.visibility_range_end = lod_distance
			add_child(cm)

	# Far LOD: one simple 5-sided silhouette, no shadows, drawn only in the distance.
	var far_mesh := CylinderMesh.new()
	far_mesh.top_radius = 0.0
	far_mesh.bottom_radius = (1.85 if variant == 1 else 1.7) * s
	far_mesh.height = (5.2 if variant == 1 else 4.4) * s
	far_mesh.radial_segments = 5
	far_mesh.rings = 1
	far_lod = MeshInstance3D.new()
	far_lod.name = "FarLOD"
	far_lod.mesh = far_mesh
	far_lod.position.y = (3.9 if variant == 1 else 3.7) * s
	far_lod.material_override = leaf_mat
	far_lod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_lod.visibility_range_begin = lod_distance
	far_lod.visibility_range_end = view_distance
	add_child(far_lod)

	# Collision: only the trunk is solid. Leaves never block walking or the camera.
	var col := CollisionShape3D.new()
	col.name = "TrunkShape"
	var shape := CylinderShape3D.new()
	shape.radius = trunk_radius
	shape.height = trunk_height
	col.shape = shape
	col.position.y = trunk_height * 0.5
	add_child(col)

# Move the whole tree to another place (transform stays independent from the terrain).
func move_to(world_pos: Vector3, yaw := 0.0) -> void:
	global_position = world_pos
	rotation.y = yaw

# Remove this tree. The terrain and the other trees are not changed.
func remove_object() -> void:
	remove_from_group("vegetation")
	queue_free()

static func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html(false)
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		m.metallic_specular = 0.15
		_mat_cache[key] = m
	return _mat_cache[key]
