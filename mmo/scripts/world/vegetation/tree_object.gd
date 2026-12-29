class_name TreeObject
extends StaticBody3D
# One independent, reusable tree. It is a real scene (scenes/vegetation/tree.tscn) with its
# own transform and its own collision (a slim trunk cylinder; the leaves are not solid).
# It is NOT part of the terrain mesh: it can be moved, replaced or removed without
# touching the terrain or any other tree.
#
# Visual style (World Visual Overhaul 001): anime fantasy trees. The visible tree uses
# the Quaternius Stylized Nature MegaKit (Standard, CC0) models with their bark and leaf
# pictures. Bark uses the cel shaded anime material (anime.gdshader + ink outline); the
# canopy uses the wind-swept anime foliage shader (foliage_wind.gdshader) with leaf
# alpha cut-out outline and three colour tints. Near trees show the full model; far trees
# show a cheap cone silhouette (FarLOD, no shadow) between lod_distance and view_distance.
# Graphics setting "Distant Tree LOD" OFF: far trees keep the full model instead.
#
# Architecture for later systems (not implemented yet): every tree is in the group
# "vegetation", carries plain data in `resource_yields`, and can be removed with
# remove_object(). Cutting, burning, gathering and regrowth will build on these objects.

const MODEL_DIR := "res://Assets/nature_trees/"
const PACK_DIR := "res://Assets/nature_pack/"
# The tree asset pack models: file, kind (0 broadleaf, 1 pine, 2 ancient twisted),
# height (m), trunk collision radius (m), canopy radius (m). Extra twisted trees come
# from Assets/nature_pack (same free pack).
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
	{"file": "TwistedTree_3.gltf", "kind": 2, "height": 16.1, "trunk": 0.50, "canopy": 5.0, "dir": PACK_DIR},
	{"file": "TwistedTree_4.gltf", "kind": 2, "height": 18.7, "trunk": 0.52, "canopy": 5.0, "dir": PACK_DIR},
	{"file": "TwistedTree_5.gltf", "kind": 2, "height": 15.7, "trunk": 0.48, "canopy": 4.6, "dir": PACK_DIR},
]
# Leaf colour multipliers (three natural tints: fresh green, warm golden-green, cool deep green).
const TINTS: Array[Color] = [
	Color(0.90, 1.0, 0.82), Color(1.04, 0.98, 0.72), Color(0.78, 0.96, 0.84),
]
const KIND_LEAF_COLORS: Array[Color] = [
	Color(0.24, 0.44, 0.16), Color(0.15, 0.33, 0.17), Color(0.19, 0.36, 0.14),
]
# Trees offered on the far LOD cone, one colour per kind.
const FOLIAGE_TINT := Color(1.0, 1.0, 1.0)
const RED_LEAF_OVERRIDE := false		# true = keep the autumn red leaf sheet on twisted trees

@export_enum("broadleaf", "pine", "ancient") var variant := 0
@export var model_index := 0				# which model of the tree asset pack to show
@export var size_scale := 1.0
@export var leaf_color := Color(0.24, 0.44, 0.16)
@export var tint_index := 0					# 0..2 leaf colour variation
@export var lod_distance := 70.0			# near model ends here; the far LOD starts
@export var view_distance := 300.0			# farthest distance the tree is drawn
@export var resource_yields := {"wood": 3}	# data for future harvesting; no gameplay yet

var built := false
var height := 7.0
var trunk_radius := 0.0
var trunk_height := 0.0
var canopy_radius := 1.8
var distant_lod := true						# false = keep the full model at any distance
var near_node: MeshInstance3D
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

	# Near model: one mesh from the tree asset pack, re-dressed with anime materials.
	var mesh := _pack_mesh(idx, clampi(tint_index, 0, TINTS.size() - 1))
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

	# Far LOD: one cheap painted silhouette, no shadows, drawn only in the distance.
	# Pines use a cone; broadleaf and ancient trees use a round dome canopy.
	var far_mesh: Mesh
	var far_y := height * 0.55
	if variant == 1:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = maxf(canopy_radius * 1.15, 1.3)
		cone.height = maxf(height * 0.82, 4.0)
		cone.radial_segments = 6
		cone.rings = 1
		far_mesh = cone
	else:
		var dome := SphereMesh.new()
		dome.radius = maxf(canopy_radius * 1.0, 1.4)
		dome.height = maxf(height * 0.82, 4.2)
		dome.radial_segments = 7
		dome.rings = 4
		far_mesh = dome
		far_y = height * 0.62
	far_lod = MeshInstance3D.new()
	far_lod.name = "FarLOD"
	far_lod.mesh = far_mesh
	far_lod.position.y = far_y
	far_lod.material_override = _far_mat(variant)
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

# Graphics setting "Distant Tree LOD":
#   enabled true  -> far trees show the cheap FarLOD after lod_distance (normal)
#   enabled false -> far trees keep the full-detail model (no distance range end)
func set_distant_lod(enabled: bool) -> void:
	distant_lod = enabled
	if near_node == null or far_lod == null:
		return
	if enabled:
		near_node.visibility_range_end = lod_distance
		far_lod.visibility_range_begin = lod_distance
		far_lod.visibility_range_end = view_distance
		far_lod.visible = true
	else:
		near_node.visibility_range_end = 0.0	# 0 = no range end: full model at any distance
		far_lod.visible = false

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

# Mesh of one tree pack model in the anime style, loaded once and shared by every tree
# of that model and tint. Bark -> cel material with ink line; leaves -> wind-swept
# cel foliage with alpha cut-out outline.
static func _pack_mesh(index: int, tint := 0) -> Mesh:
	var cache_key := index * 8 + tint
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key]
	var info: Dictionary = MODELS[index]
	var path := str(info.get("dir", MODEL_DIR)) + str(info["file"])
	var wind_height: float = float(info["height"]) * 0.85
	var tint_col: Color = TINTS[clampi(tint, 0, TINTS.size() - 1)]
	var result: Mesh = AnimeStyle.pack_mesh_cached({}, "dummy", path, func(mat_name: String, src_mat: Material) -> Material:
		var tex := AnimeStyle.material_texture(src_mat)
		var tkey := tex.resource_path if tex != null else "none"
		if mat_name.begins_with("Bark"):
			return AnimeStyle.solid_material("tree_bark_" + tkey, tex, true, 0.12)
		# The twisted-tree leaf sheet in the pack is autumn red. Recolour those canopies
		# with the pack's green leaf sheet so ancient trees fit the fresh anime forests
		# (the red sheet stays available, see RED_LEAF_OVERRIDE).
		if tex != null and tex.resource_path.find("Leaves_TwistedTree") >= 0 and not RED_LEAF_OVERRIDE:
			var green := load("res://Assets/nature_trees/Leaves_NormalTree_C.png") as Texture2D
			if green != null:
				tex = green
				tkey = tex.resource_path
		return AnimeStyle.foliage_material("tree_leaf_%s_%d" % [tkey, tint], tex, tint_col, wind_height, true))
	_mesh_cache[cache_key] = result
	return result

static func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html(false)
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		m.metallic_specular = 0.12
		_mat_cache[key] = m
	return _mat_cache[key]

# Far LOD silhouette: flat painted tree colour (no lighting response), so distant forests
# read as soft green (or autumn red for ancient trees) shapes through the haze.
static func _far_mat(kind: int) -> StandardMaterial3D:
	var key := "farlod_%d" % kind
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if kind == 1:
			m.albedo_color = Color(0.12, 0.34, 0.21)
		elif kind == 2:
			m.albedo_color = Color(0.19, 0.44, 0.20)
		else:
			m.albedo_color = Color(0.21, 0.46, 0.17)
		_mat_cache[key] = m
	return _mat_cache[key]
