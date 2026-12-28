class_name TreeObject
extends StaticBody3D
# One independent, reusable tree. It is a real scene (scenes/vegetation/tree.tscn) with its
# own transform and its own collision (a slim trunk cylinder; the leaves are not solid).
# It is NOT part of the terrain mesh: it can be moved, replaced or removed without
# touching the terrain or any other tree.
#
# The visible tree uses the provided high-quality tree asset pack (Quaternius Stylized
# Nature MegaKit, CC0): 12 tree models with their bark and leaf textures, copied into
# Assets/nature_trees. Near trees show the full model; far trees show a cheap cone
# silhouette (FarLOD, no shadow) between lod_distance and view_distance.
#
# Architecture for later systems (not implemented yet): every tree is in the group
# "vegetation", carries plain data in `resource_yields`, and can be removed with
# remove_object(). Cutting, burning, gathering and regrowth will build on these objects.

const MODEL_DIR := "res://Assets/nature_trees/"
# The tree asset pack models: file, kind (0 broadleaf, 1 pine, 2 ancient twisted),
# height (m), trunk collision radius (m), canopy radius (m), far LOD colour.
const MODELS := [
	{"file": "CommonTree_1.gltf", "kind": 0, "height": 7.3, "trunk": 0.26, "canopy": 2.0},
	{"file": "CommonTree_2.gltf", "kind": 0, "height": 7.6, "trunk": 0.26, "canopy": 2.1},
	{"file": "CommonTree_3.gltf", "kind": 0, "height": 9.4, "trunk": 0.30, "canopy": 1.9},
	{"file": "CommonTree_4.gltf", "kind": 0, "height": 9.4, "trunk": 0.30, "canopy": 1.8},
	{"file": "CommonTree_5.gltf", "kind": 0, "height": 7.0, "trunk": 0.25, "canopy": 2.0},
	{"file": "Pine_1.gltf", "kind": 1, "height": 7.3, "trunk": 0.24, "canopy": 2.1},
	{"file": "Pine_2.gltf", "kind": 1, "height": 7.4, "trunk": 0.24, "canopy": 2.4},
	{"file": "Pine_3.gltf", "kind": 1, "height": 7.4, "trunk": 0.22, "canopy": 1.8},
	{"file": "Pine_4.gltf", "kind": 1, "height": 10.2, "trunk": 0.28, "canopy": 2.4},
	{"file": "Pine_5.gltf", "kind": 1, "height": 8.7, "trunk": 0.30, "canopy": 2.8},
	{"file": "TwistedTree_1.gltf", "kind": 2, "height": 16.7, "trunk": 0.55, "canopy": 5.2},
	{"file": "TwistedTree_2.gltf", "kind": 2, "height": 18.9, "trunk": 0.55, "canopy": 5.0},
]
const KIND_LEAF_COLORS: Array[Color] = [
	Color(0.24, 0.44, 0.16), Color(0.15, 0.33, 0.17), Color(0.19, 0.36, 0.14),
]

@export_enum("broadleaf", "pine", "ancient") var variant := 0
@export var model_index := 0				# which model of the tree asset pack to show
@export var size_scale := 1.0
@export var leaf_color := Color(0.24, 0.44, 0.16)
@export var lod_distance := 48.0			# near model ends here; the far LOD starts
@export var view_distance := 240.0			# farthest distance the tree is drawn
@export var resource_yields := {"wood": 3}	# data for future harvesting; no gameplay yet

var built := false
var height := 7.0
var trunk_radius := 0.0
var trunk_height := 0.0
var canopy_radius := 1.8
var far_lod: MeshInstance3D
var shape_node: CollisionShape3D

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}

func _ready() -> void:
	if not built:
		build()

func build() -> void:
	if built:
		return
	built = true
	add_to_group("vegetation")
	var idx := clampi(model_index, 0, MODELS.size() - 1)
	var info: Dictionary = MODELS[idx]
	var s := size_scale
	height = float(info["height"]) * s
	trunk_radius = float(info["trunk"]) * s
	trunk_height = minf(2.8 * s, height * 0.45)
	canopy_radius = float(info["canopy"]) * s
	leaf_color = KIND_LEAF_COLORS[int(info["kind"])]

	# Near model: one mesh from the tree asset pack (bark + leaf textures built in).
	var mesh := _pack_mesh(idx)
	var near_node: MeshInstance3D
	if mesh != null:
		near_node = MeshInstance3D.new()
		near_node.name = "TreeModel"
		near_node.mesh = mesh
	else:
		# Small fallback (only if a pack file is missing).
		var fallback := CylinderMesh.new()
		fallback.top_radius = 0.0
		fallback.bottom_radius = canopy_radius * 0.9
		fallback.height = height * 0.7
		fallback.radial_segments = 6
		near_node = MeshInstance3D.new()
		near_node.name = "TreeModel"
		near_node.mesh = fallback
		near_node.position.y = height * 0.55
		near_node.material_override = _mat(leaf_color)
	near_node.visibility_range_end = lod_distance
	add_child(near_node)

	# Far LOD: one cheap cone silhouette, no shadows, drawn only in the distance.
	var far_mesh := CylinderMesh.new()
	far_mesh.top_radius = 0.0
	far_mesh.bottom_radius = maxf(canopy_radius, 1.2)
	far_mesh.height = maxf(height * 0.78, 4.0)
	far_mesh.radial_segments = 5
	far_mesh.rings = 1
	far_lod = MeshInstance3D.new()
	far_lod.name = "FarLOD"
	far_lod.mesh = far_mesh
	far_lod.position.y = height * 0.55
	far_lod.material_override = _mat(leaf_color)
	far_lod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_lod.visibility_range_begin = lod_distance
	far_lod.visibility_range_end = view_distance
	add_child(far_lod)

	# Collision: only the trunk is solid. Leaves never block walking or the camera.
	shape_node = CollisionShape3D.new()
	shape_node.name = "TrunkShape"
	var shape := CylinderShape3D.new()
	shape.radius = trunk_radius
	shape.height = trunk_height
	shape_node.shape = shape
	shape_node.position.y = trunk_height * 0.5
	add_child(shape_node)

# Far trees (hidden chunks) turn their collision off so physics stays light.
func set_active(active: bool) -> void:
	collision_layer = 1 if active else 0

# Move the whole tree to another place (transform stays independent from the terrain).
func move_to(world_pos: Vector3, yaw := 0.0) -> void:
	global_position = world_pos
	rotation.y = yaw

# Remove this tree. The terrain and the other trees are not changed.
func remove_object() -> void:
	remove_from_group("vegetation")
	queue_free()

# Mesh of one tree pack model, loaded once and shared by every tree of that model.
static func _pack_mesh(index: int) -> Mesh:
	if _mesh_cache.has(index):
		return _mesh_cache[index]
	var info: Dictionary = MODELS[index]
	var path := MODEL_DIR + str(info["file"])
	var scene := load(path) as PackedScene
	var result: Mesh = null
	if scene != null:
		var inst := scene.instantiate()
		var mi := _first_mesh_instance(inst)
		if mi != null and mi.mesh != null:
			var src := mi.mesh
			var mesh := src.duplicate() as Mesh
			for si in mesh.get_surface_count():
				var mat := mi.get_active_material(si)
				if mat == null:
					mat = src.surface_get_material(si)
				if mat != null:
					mesh.surface_set_material(si, mat)
			result = mesh
		inst.free()
	_mesh_cache[index] = result
	return result

static func _first_mesh_instance(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n as MeshInstance3D
	for ch in n.get_children():
		var found := _first_mesh_instance(ch)
		if found != null:
			return found
	return null

static func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html(false)
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		m.metallic_specular = 0.12
		_mat_cache[key] = m
	return _mat_cache[key]
