class_name RockObject
extends StaticBody3D
# One independent, reusable rock (environmental object). It is a real scene
# (scenes/vegetation/rock.tscn) with its own transform and its own collision: a small
# convex hull built from the visible rock points. It is NOT baked into the terrain:
# rocks can be moved, replaced or removed without touching the terrain or any other rock.
#
# Visual style (World Visual Overhaul 001): rocks use the rounded boulders, slabs and
# stones of the Quaternius Stylized Nature MegaKit (Standard, CC0) instead of a plain
# sphere. They are shaded with the anime cel material + ink outline, with light colour
# tints. A cheap sphere is used only as the far LOD.
#
# Architecture for later systems (not implemented yet): every rock is in the group
# "environment_objects", carries plain data in `resource_yields`, and can be removed
# with remove_object(). Removing rocks or gathering stone will build on these objects.

const MODEL_DIR := "res://Assets/nature_pack/"
# model file, base width (m), base height (m), is_boulder
const MODELS := [
	{"file": "Rock_Medium_1.gltf", "width": 3.2, "height": 2.3, "boulder": true},
	{"file": "Rock_Medium_2.gltf", "width": 3.0, "height": 1.9, "boulder": true},
	{"file": "Rock_Medium_3.gltf", "width": 3.4, "height": 2.3, "boulder": true},
	{"file": "RockPath_Round_Wide.gltf", "width": 2.1, "height": 0.30, "boulder": false},
	{"file": "RockPath_Round_Thin.gltf", "width": 1.6, "height": 0.30, "boulder": false},
	{"file": "RockPath_Square_Wide.gltf", "width": 2.1, "height": 0.35, "boulder": false},
	{"file": "RockPath_Round_Small_1.gltf", "width": 1.2, "height": 0.25, "boulder": false},
	{"file": "RockPath_Round_Small_2.gltf", "width": 1.2, "height": 0.25, "boulder": false},
	{"file": "RockPath_Round_Small_3.gltf", "width": 1.2, "height": 0.25, "boulder": false},
]
# Natural stone tints (cool grey, warm sandstone, pale limestone, bluish slate).
const TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(1.08, 1.00, 0.88), Color(1.10, 1.10, 1.05), Color(0.90, 0.95, 1.06),
]

@export var model_index := 0
@export var size_scale := 1.0
@export var tint_index := 0
@export var lod_distance := 42.0
@export var view_distance := 250.0
@export var resource_yields := {"stone": 2}	# data for future gathering; no gameplay yet

var built := false
var near_node: MeshInstance3D
var shape_node: CollisionShape3D
var far_lod: MeshInstance3D

static var _pack_cache: Dictionary = {}

func _ready() -> void:
	if not built:
		build()

func build() -> void:
	if built:
		return
	built = true
	add_to_group("environment_objects")
	var idx := clampi(model_index, 0, MODELS.size() - 1)
	var info: Dictionary = MODELS[idx]
	var s := size_scale
	var tint: Color = TINTS[clampi(tint_index, 0, TINTS.size() - 1)]
	var mesh := _rock_mesh(idx, clampi(tint_index, 0, TINTS.size() - 1))
	if mesh == null:
		mesh = SphereMesh.new()
		(mesh as SphereMesh).radius = 0.8
		(mesh as SphereMesh).height = 1.0

	# The pack rock meshes have their origin at a corner, not at the centre. Shift them so
	# the rock sits centred on its position with its base on the ground.
	var mb: AABB = mesh.get_aabb()
	var mc := mb.get_center()
	var shift := Vector3(-mc.x, -mb.position.y, -mc.z)
	# Near mesh (must stay the first mesh child: the convex hull is built from it).
	near_node = MeshInstance3D.new()
	near_node.name = "RockMesh"
	near_node.mesh = mesh
	near_node.position = shift * s
	near_node.scale = Vector3.ONE * s
	near_node.visibility_range_end = lod_distance
	add_child(near_node)

	# Far LOD: cheap low-poly lump, no shadows, only drawn in the distance.
	var far_mesh := SphereMesh.new()
	far_mesh.radius = 0.5
	far_mesh.height = 1.0
	far_mesh.radial_segments = 6
	far_mesh.rings = 3
	far_lod = MeshInstance3D.new()
	far_lod.name = "FarLOD"
	far_lod.mesh = far_mesh
	far_lod.scale = Vector3(float(info["width"]) * s * 0.82, float(info["height"]) * s * 1.20, float(info["width"]) * s * 0.82)
	far_lod.position.y = float(info["height"]) * s * 0.40
	far_lod.material_override = _far_mat(tint)
	far_lod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_lod.visibility_range_begin = lod_distance
	far_lod.visibility_range_end = view_distance
	add_child(far_lod)

	# Collision: convex hull from the real rock points, so the solid shape follows the
	# visible rock (not a bigger generic box). Small and cheap for phones.
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var pts := PackedVector3Array()
	var step := maxi(1, int(ceil(float(verts.size()) / 56.0)))
	for i in range(0, verts.size(), step):
		pts.append((verts[i] + shift) * s)
	if pts.size() < 8:
		for i in verts.size():
			pts.append((verts[i] + shift) * s)
		if pts.size() > 56:
			pts.resize(56)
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

# Full model mesh in the anime style, shared by every rock of that model and tint.
static func _rock_mesh(index: int, tint_idx: int) -> Mesh:
	var cache_key := index * 16 + tint_idx
	if _pack_cache.has(cache_key):
		return _pack_cache[cache_key]
	var info: Dictionary = MODELS[index]
	var tint: Color = TINTS[clampi(tint_idx, 0, TINTS.size() - 1)]
	var mesh: Mesh = AnimeStyle.pack_mesh_cached({}, "rock", MODEL_DIR + str(info["file"]), func(_mat_name: String, src_mat: Material) -> Material:
		var tex := AnimeStyle.material_texture(src_mat)
		var tkey := tex.resource_path if tex != null else "none"
		return AnimeStyle.solid_material("rockast_" + tkey, tex, true, 0.16, 0.0, tint))
	_pack_cache[cache_key] = mesh
	return mesh

static func _far_mat(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.46, 0.45, 0.48) * tint
	m.roughness = 0.95
	m.metallic_specular = 0.1
	return m
