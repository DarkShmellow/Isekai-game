class_name EditorProps
extends RefCounted
# Shared helpers for the Developer Mode object editor (Editor Upgrade, update 18).
# Config dictionaries use JSON-safe values (arrays for vectors, degrees for rotation)
# so a template or a placed object can be saved to disk and exported as-is.

const SHAPES: Array[String] = ["cube", "sphere", "cylinder", "cone", "capsule", "prism"]
const MATERIALS: Array[String] = ["original", "matte", "wood", "stone", "metal", "glass", "glowing"]
const TEXTURE_NAMES: Array[String] = ["none", "ground", "bark", "twisted bark", "rock", "path stone", "leaves"]
const TEXTURE_PATHS := {
	"none": "",
	"ground": "res://Assets/terrain/ground_detail.png",
	"bark": "res://Assets/nature_trees/Bark_NormalTree.png",
	"twisted bark": "res://Assets/nature_trees/Bark_TwistedTree.png",
	"rock": "res://Assets/nature_pack/Rocks_Diffuse.png",
	"path stone": "res://Assets/nature_pack/PathRocks_Diffuse.png",
	"leaves": "res://Assets/nature_pack/Leaves.png",
}
const SWATCHES: Array[Color] = [
	Color(0.92, 0.90, 0.86), Color(0.46, 0.32, 0.20), Color(0.52, 0.50, 0.47), Color(0.42, 0.42, 0.45),
	Color(0.92, 0.30, 0.28), Color(0.95, 0.78, 0.30), Color(0.32, 0.62, 0.90), Color(0.35, 0.78, 0.45),
]
const SHAPE_LABELS := {
	"cube": "Cube", "sphere": "Sphere", "cylinder": "Cylinder",
	"cone": "Cone", "capsule": "Capsule", "prism": "Pyramid",
}

static func arr3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]

static func to_v3(a, fallback := Vector3.ZERO) -> Vector3:
	if a is Vector3:
		return a
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback

static func to_color(a, fallback := Color(0.8, 0.8, 0.8)) -> Color:
	if a is Color:
		return a
	if a is Array and (a as Array).size() >= 3:
		return Color(float(a[0]), float(a[1]), float(a[2]))
	if a is Dictionary:
		return Color(float(a.get("r", fallback.r)), float(a.get("g", fallback.g)), float(a.get("b", fallback.b)))
	return fallback

static func color_arr(c: Color) -> Array:
	return [snappedf(c.r, 0.001), snappedf(c.g, 0.001), snappedf(c.b, 0.001)]

# ------------------------------------------------------------- defaults ----

# Original (default) configuration for every palette item.
static func default_config(info: Dictionary) -> Dictionary:
	var kind := str(info.get("type", "prop"))
	var label := str(info.get("label", "Object"))
	var cfg := {
		"def_id": str(info.get("id", "")), "kind": kind, "palette_type": kind,
		"name": label, "visible": true, "collision": true,
		"position": [0.0, 0.0, 0.0], "rotation": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0],
		"size": [1.0, 1.0, 1.0], "collision_size": [1.0, 1.0, 1.0],
		"color": color_arr(SWATCHES[2]), "use_color": false, "opacity": 1.0,
		"material": "original", "texture": "none",
	}
	match kind:
		"shape":
			cfg["kind"] = "shape"
			cfg["shape"] = str(info.get("shape", "cube"))
			cfg["material"] = "matte"
			cfg["use_color"] = true
			cfg["color"] = color_arr(SWATCHES[0])
		"building":
			cfg["kind"] = "building"
			var style := int(info.get("style", 0))
			cfg["building"] = {
				"id": "", "district": "editor", "name": label,
				"width": 8.0, "depth": 6.5, "floors": 1, "style": style,
				"wall": 0, "roof": 0, "chimney": style == 0 or style == 3, "interior": true,
			}
		"door":
			cfg["kind"] = "door"
			cfg["leaf_width"] = 1.46
			cfg["leaf_height"] = 2.12
			cfg["open_angle"] = 100.0
			cfg["open_time"] = 0.5
			cfg["use_color"] = false
		"furniture":
			cfg["kind"] = "furniture"
			cfg["furniture_kind"] = str(info.get("kind", "table"))
		"tree":
			cfg["kind"] = "tree"
			cfg["variant"] = int(info.get("variant", 0))
		"rock":
			cfg["kind"] = "rock"
			cfg["model"] = int(info.get("model", 0))
		"prop":
			cfg["kind"] = "prop"
			cfg["scene"] = str(info.get("scene", ""))
		_:
			cfg["kind"] = "object"
	return cfg

# Copy a config safely (deep copy of the JSON-like data).
static func copy_config(cfg: Dictionary) -> Dictionary:
	return cfg.duplicate(true)

# ----------------------------------------------------------- materials ----

static func make_material(color: Color, opacity: float, material: String, texture: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var a := clampf(opacity, 0.0, 1.0)
	m.albedo_color = Color(color.r, color.g, color.b, a)
	m.roughness = 0.85
	m.metallic_specular = 0.2
	match material:
		"wood":
			m.roughness = 0.9
			m.metallic_specular = 0.12
		"stone":
			m.roughness = 0.96
			m.metallic_specular = 0.08
		"metal":
			m.metallic = 0.75
			m.roughness = 0.38
			m.metallic_specular = 0.6
		"glass":
			m.roughness = 0.08
			m.metallic_specular = 0.8
			a = minf(a, 0.45)
			m.albedo_color.a = a
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"glowing":
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = 1.4
	if a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tex_path := str(TEXTURE_PATHS.get(texture, ""))
	if tex_path != "" and ResourceLoader.exists(tex_path):
		m.albedo_texture = load(tex_path) as Texture2D
		m.uv1_scale = Vector3(2.0, 2.0, 1.0)
	return m

static func collect_meshes(n: Node, out: Array) -> void:
	for ch in n.get_children():
		if ch is MeshInstance3D:
			out.append(ch)
		if ch.get_child_count() > 0:
			collect_meshes(ch, out)

# Apply a shared material to every mesh under `node`.
static func apply_visual(node: Node, color: Color, opacity: float, material: String, texture: String) -> void:
	var meshes: Array = []
	if node is MeshInstance3D:
		meshes.append(node)
	else:
		collect_meshes(node, meshes)
	if meshes.is_empty():
		return
	var mat := make_material(color, opacity, material, texture)
	for mi in meshes:
		(mi as MeshInstance3D).material_override = mat

static func set_visual_meta(node: Node, color: Color, opacity: float, material: String, texture: String) -> void:
	node.set_meta("editor_visual", {
		"color": color_arr(color), "opacity": clampf(opacity, 0.0, 1.0),
		"material": material, "texture": texture,
	})

static func get_visual_meta(node: Node) -> Dictionary:
	if node != null and node.has_meta("editor_visual"):
		var m = node.get_meta("editor_visual")
		if m is Dictionary:
			return (m as Dictionary).duplicate(true)
	return {}

static func visual_from_config(cfg: Dictionary) -> Dictionary:
	return {
		"color": color_arr(to_color(cfg.get("color", color_arr(SWATCHES[2])))),
		"opacity": clampf(float(cfg.get("opacity", 1.0)), 0.0, 1.0),
		"material": str(cfg.get("material", "original")),
		"texture": str(cfg.get("texture", "none")),
	}

# Re-apply a saved visual dictionary to a node.
static func apply_visual_dict(node: Node, vis: Dictionary) -> void:
	if vis.is_empty():
		return
	var mat := str(vis.get("material", "original"))
	var op := clampf(float(vis.get("opacity", 1.0)), 0.0, 1.0)
	if mat == "original" and op >= 0.999 and not bool(vis.get("use_color", false)):
		return
	apply_visual(node, to_color(vis.get("color", [])), op, mat, str(vis.get("texture", "none")))
	set_visual_meta(node, to_color(vis.get("color", [])), op, mat, str(vis.get("texture", "none")))

# ------------------------------------------------------------- shapes ----

static func _shape_mesh(shape: String, size: Vector3) -> Mesh:
	match shape:
		"sphere":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 20
			s.rings = 10
			return s
		"cylinder":
			var c := CylinderMesh.new()
			c.top_radius = 0.5
			c.bottom_radius = 0.5
			c.height = 1.0
			c.radial_segments = 18
			return c
		"cone":
			var cn := CylinderMesh.new()
			cn.top_radius = 0.0
			cn.bottom_radius = 0.5
			cn.height = 1.0
			cn.radial_segments = 18
			return cn
		"capsule":
			var cap := CapsuleMesh.new()
			cap.radius = 0.5
			cap.height = 1.0
			cap.radial_segments = 16
			cap.rings = 6
			return cap
		"prism":
			var p := PrismMesh.new()
			p.size = Vector3(1.0, 1.0, 1.0)
			return p
		_:
			var b := BoxMesh.new()
			b.size = Vector3.ONE
			return b

static func _shape_collision(shape: String) -> Shape3D:
	match shape:
		"sphere":
			var s := SphereShape3D.new()
			s.radius = 0.5
			return s
		"cylinder", "cone", "capsule":
			var c := CylinderShape3D.new()
			c.radius = 0.5
			c.height = 1.0
			return c
		_:
			var b := BoxShape3D.new()
			b.size = Vector3.ONE
			return b

static func shape_size(cfg: Dictionary) -> Vector3:
	var s := to_v3(cfg.get("size", [1.0, 1.0, 1.0]), Vector3.ONE)
	return Vector3(clampf(s.x, 0.05, 100.0), clampf(s.y, 0.05, 100.0), clampf(s.z, 0.05, 100.0))

static func collision_size(cfg: Dictionary) -> Vector3:
	var s := to_v3(cfg.get("collision_size", cfg.get("size", [1.0, 1.0, 1.0])), Vector3.ONE)
	return Vector3(clampf(s.x, 0.05, 100.0), clampf(s.y, 0.05, 100.0), clampf(s.z, 0.05, 100.0))

# Build a custom shape object (StaticBody3D with one mesh and optional collision).
static func build_shape(cfg: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	var nm := str(cfg.get("name", "Shape")).validate_node_name()
	body.name = nm if nm != "" else "Shape"
	body.add_to_group("editor_object")
	var shape := str(cfg.get("shape", "cube"))
	if not SHAPES.has(shape):
		shape = "cube"
	var size := shape_size(cfg)
	var mi := MeshInstance3D.new()
	mi.name = "ShapeMesh"
	mi.mesh = _shape_mesh(shape, size)
	mi.scale = size
	mi.material_override = make_material(to_color(cfg.get("color", [])), float(cfg.get("opacity", 1.0)),
		str(cfg.get("material", "matte")), str(cfg.get("texture", "none")))
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.name = "ShapeCollision"
	cs.shape = _shape_collision(shape)
	cs.scale = collision_size(cfg)
	body.add_child(cs)
	set_visual_meta(body, to_color(cfg.get("color", [])), float(cfg.get("opacity", 1.0)),
		str(cfg.get("material", "matte")), str(cfg.get("texture", "none")))
	apply_config_to_node(body, cfg, true)
	body.set_meta("editor_custom", copy_config(cfg))
	return body

# Apply the common properties of a config to an already built node. `set_transform`
# is false for fresh shapes (position is set by the caller) and true when re-applying.
static func apply_config_to_node(node: Node3D, cfg: Dictionary, set_transform := true) -> void:
	if node == null or not is_instance_valid(node):
		return
	var nm := str(cfg.get("name", "")).validate_node_name()
	if nm != "" and str(node.name) != nm:
		node.name = nm
	if set_transform:
		if cfg.has("position"):
			node.position = to_v3(cfg["position"], node.position)
		if cfg.has("rotation"):
			node.rotation_degrees = to_v3(cfg["rotation"], Vector3.ZERO)
		if cfg.has("scale"):
			var s := to_v3(cfg["scale"], Vector3.ONE)
			node.scale = Vector3(clampf(s.x, 0.05, 50.0), clampf(s.y, 0.05, 50.0), clampf(s.z, 0.05, 50.0))
	node.visible = bool(cfg.get("visible", true))
	var col_on := bool(cfg.get("collision", true))
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 1 if col_on else 0
		(node as CollisionObject3D).collision_mask = 1 if col_on else 0
	for c in node.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = not col_on
	# visual
	var mat := str(cfg.get("material", "original"))
	var op := clampf(float(cfg.get("opacity", 1.0)), 0.0, 1.0)
	var use_col := bool(cfg.get("use_color", false))
	if use_col or mat != "original" or op < 0.999:
		apply_visual(node, to_color(cfg.get("color", [])), op, mat, str(cfg.get("texture", "none")))
		set_visual_meta(node, to_color(cfg.get("color", [])), op, mat, str(cfg.get("texture", "none")))
	# door properties
	if node is VillageDoor:
		apply_door_config(node as VillageDoor, cfg)
		var rr := to_v3(cfg.get("rotation", [0.0, 0.0, 0.0]), Vector3.ZERO)
		var dv := node as VillageDoor
		dv.rotation_degrees = Vector3(rr.x, 0.0, rr.z)
		dv.set_base_yaw(deg_to_rad(rr.y))
	# shape dimensions / collision box
	if node.has_node("ShapeMesh") and node.has_node("ShapeCollision"):
		var shape := str(cfg.get("shape", "cube"))
		if not SHAPES.has(shape):
			shape = "cube"
		var size := shape_size(cfg)
		var mi := node.get_node("ShapeMesh") as MeshInstance3D
		if mi != null:
			mi.mesh = _shape_mesh(shape, size)
			mi.scale = size
		var cs := node.get_node("ShapeCollision") as CollisionShape3D
		if cs != null:
			cs.shape = _shape_collision(shape)
			cs.scale = collision_size(cfg)
			cs.disabled = not col_on
		if use_col or mat != "original" or op < 0.999:
			if mi != null:
				mi.material_override = make_material(to_color(cfg.get("color", [])), op, mat, str(cfg.get("texture", "none")))
	node.set_meta("editor_custom", copy_config(cfg))

static func apply_door_config(door: VillageDoor, cfg: Dictionary) -> void:
	if door == null:
		return
	var lw := clampf(float(cfg.get("leaf_width", door.leaf_width)), 0.4, 4.0)
	var lh := clampf(float(cfg.get("leaf_height", door.leaf_height)), 1.0, 5.0)
	var ang := float(cfg.get("open_angle", absf(door.open_angle_deg)))
	var ot := clampf(float(cfg.get("open_time", door.open_time)), 0.1, 3.0)
	door.leaf_width = lw
	door.leaf_height = lh
	door.open_angle_deg = ang
	door.open_time = ot
	# Rebuild the leaf meshes so size and colour changes show immediately.
	if door.is_inside_tree():
		for ch in door.get_children():
			door.remove_child(ch)
			ch.queue_free()
		door._build_leaf()
		var mat := str(cfg.get("material", "original"))
		var op := clampf(float(cfg.get("opacity", 1.0)), 0.0, 1.0)
		if bool(cfg.get("use_color", false)) or mat != "original" or op < 0.999:
			apply_visual(door, to_color(cfg.get("color", [])), op, mat, str(cfg.get("texture", "none")))

# ------------------------------------------------- overrides (buildings) ----

static func _part_dict(n: Node3D) -> Dictionary:
	return {
		"position": arr3(n.position), "rotation": arr3(n.rotation_degrees), "scale": arr3(n.scale),
		"visible": n.visible, "visual": get_visual_meta(n),
	}

static func capture_overrides(building: Node3D) -> Dictionary:
	if building != null and building.has_meta("editor_overrides"):
		var ov = building.get_meta("editor_overrides")
		if ov is Dictionary:
			return (ov as Dictionary).duplicate(true)
	return {}

static func _store_overrides(building: Node3D, ov: Dictionary) -> void:
	building.set_meta("editor_overrides", ov.duplicate(true))

# Remember the current properties of one direct part of a building (for saving/export).
static func record_part_override(building: Node3D, part: Node3D) -> void:
	if building == null or part == null or part.get_parent() != building:
		return
	var ov := capture_overrides(building)
	if not ov.has("parts"):
		ov["parts"] = {}
	var parts: Dictionary = ov["parts"]
	var key := str(part.name)
	var rec := _part_dict(part)
	parts[key] = rec
	_store_overrides(building, ov)

static func mark_part_deleted(building: Node3D, part_name: String) -> void:
	if building == null or part_name == "":
		return
	var ov := capture_overrides(building)
	if not ov.has("parts"):
		ov["parts"] = {}
	(ov["parts"] as Dictionary)[part_name] = {"deleted": true}
	_store_overrides(building, ov)

static func record_common_override(node: Node3D) -> void:
	if node == null:
		return
	var ov := capture_overrides(node)
	ov["common"] = {
		"position": arr3(node.position), "rotation": arr3(node.rotation_degrees), "scale": arr3(node.scale),
		"visible": node.visible, "visual": get_visual_meta(node),
	}
	_store_overrides(node, ov)

# Apply saved overrides to a freshly built building / object. Missing parts are skipped.
static func apply_overrides(root: Node3D, ov: Dictionary) -> void:
	if root == null or ov.is_empty():
		return
	if ov.has("common") and ov["common"] is Dictionary:
		var c: Dictionary = ov["common"]
		if c.has("position"):
			root.position = to_v3(c["position"], root.position)
		if c.has("rotation"):
			root.rotation_degrees = to_v3(c["rotation"], Vector3.ZERO)
		if c.has("scale"):
			root.scale = to_v3(c["scale"], root.scale)
		if c.has("visible"):
			root.visible = bool(c["visible"])
		var vis = c.get("visual", {})
		if vis is Dictionary and not (vis as Dictionary).is_empty():
			apply_visual_dict(root, vis as Dictionary)
	if ov.has("parts") and ov["parts"] is Dictionary:
		var parts: Dictionary = ov["parts"]
		for key in parts.keys():
			var p = parts[key]
			if not (p is Dictionary):
				continue
			var child := root.get_node_or_null(NodePath(str(key)))
			if child == null:
				continue
			var pd: Dictionary = p
			if bool(pd.get("deleted", false)):
				root.remove_child(child)
				child.queue_free()
				continue
			if child is Node3D:
				var n3 := child as Node3D
				if pd.has("position"):
					n3.position = to_v3(pd["position"], n3.position)
				if pd.has("rotation"):
					n3.rotation_degrees = to_v3(pd["rotation"], n3.rotation_degrees)
				if pd.has("scale"):
					n3.scale = to_v3(pd["scale"], n3.scale)
				if pd.has("visible"):
					n3.visible = bool(pd["visible"])
				var vis2 = pd.get("visual", {})
				if vis2 is Dictionary and not (vis2 as Dictionary).is_empty():
					apply_visual_dict(n3, vis2 as Dictionary)
