class_name RockObject
extends StaticBody3D
# One independent, reusable rock (environmental object). It is a real scene
# (scenes/vegetation/rock.tscn) with its own transform and its own collision: a small
# convex hull built from the visible rock points. It is NOT baked into the terrain:
# rocks can be moved, replaced or removed without touching the terrain.
#
# Architecture for later systems (not implemented yet): every rock is in the group
# "environment_objects", carries plain data in `resource_yields`, and can be removed
# with remove_object(). Removing rocks or gathering stone will build on these objects.

@export var size_scale := 1.0
@export var rock_color := Color(0.50, 0.52, 0.54)
@export var lod_distance := 45.0
@export var view_distance := 150.0
@export var resource_yields := {"stone": 2}	# data for future gathering; no gameplay yet

var built := false
var far_lod: MeshInstance3D

static var _mat_cache: Dictionary = {}

func _ready() -> void:
	if not built:
		build()

func build() -> void:
	if built:
		return
	built = true
	add_to_group("environment_objects")
	var s := size_scale
	var rock_scale := Vector3(1.2 * s, 0.75 * s, 1.0 * s)
	var rock_y := 0.18 * s
	var mat := _mat(rock_color)

	# Near mesh (must stay the first mesh child: the convex hull is built from it).
	var mesh := SphereMesh.new()
	mesh.radius = 0.8
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var mi := MeshInstance3D.new()
	mi.name = "RockMesh"
	mi.mesh = mesh
	mi.scale = rock_scale
	mi.position.y = rock_y
	mi.material_override = mat
	mi.visibility_range_end = lod_distance
	add_child(mi)

	# Far LOD: coarser, lower-poly rock, no shadows, only drawn in the distance.
	var far_mesh := SphereMesh.new()
	far_mesh.radius = 0.8
	far_mesh.height = 1.0
	far_mesh.radial_segments = 5
	far_mesh.rings = 3
	far_lod = MeshInstance3D.new()
	far_lod.name = "FarLOD"
	far_lod.mesh = far_mesh
	far_lod.scale = rock_scale
	far_lod.position.y = rock_y
	far_lod.material_override = mat
	far_lod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_lod.visibility_range_begin = lod_distance
	far_lod.visibility_range_end = view_distance
	add_child(far_lod)

	# Collision: convex hull from the real rock points, so the solid shape follows the
	# visible rock (not a bigger generic box). Small and cheap for phones.
	var verts: PackedVector3Array = mesh.get_mesh_arrays()[Mesh.ARRAY_VERTEX]
	var pts := PackedVector3Array()
	pts.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		pts[i] = Vector3(v.x * rock_scale.x, v.y * rock_scale.y + rock_y, v.z * rock_scale.z)
	var hull := ConvexPolygonShape3D.new()
	hull.points = pts
	var col := CollisionShape3D.new()
	col.name = "RockShape"
	col.shape = hull
	add_child(col)

# Far rocks (hidden chunks) turn their collision off so physics stays light.
func set_active(active: bool) -> void:
	collision_layer = 1 if active else 0

# Move the whole rock to another place (transform stays independent from the terrain).
func move_to(world_pos: Vector3, yaw := 0.0) -> void:
	global_position = world_pos
	rotation.y = yaw

# Remove this rock. The terrain and the other objects are not changed.
func remove_object() -> void:
	remove_from_group("environment_objects")
	queue_free()

static func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html(false)
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.95
		m.metallic_specular = 0.12
		_mat_cache[key] = m
	return _mat_cache[key]
