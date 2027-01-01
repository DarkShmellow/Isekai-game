class_name VillageUtil
extends RefCounted
# Shared helpers for the village scenes: shared low-poly materials, and mesh + exact
# collision shape in one call. A "solid" part always gets a shape of the same size.
# Only use solid = true when the parent is a StaticBody3D (or another physics body).

static var _mats: Dictionary = {}

# One shared material per colour, so many boxes use the same material (cheap on phones).
static func mat(c: Color, emission := 0.0) -> StandardMaterial3D:
	var key := "%s_%.2f" % [c.to_html(false), emission]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		m.metallic_specular = 0.2
		if emission > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = emission
		_mats[key] = m
	return _mats[key]

static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, solid := false, rot_deg := Vector3.ZERO, emission := 0.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	# Deterministic name (build order), so editor part edits survive rebuilds and exports.
	mi.name = "Box_%d" % parent.get_child_count()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat(color, emission)
	parent.add_child(mi)
	if solid:
		collider_box(parent, size, pos, rot_deg)
	return mi

static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, solid := false, rot_deg := Vector3.ZERO, top_radius := -1.0, emission := 0.0, segments := 8) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	var mi := MeshInstance3D.new()
	mi.name = "Cyl_%d" % parent.get_child_count()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat(color, emission)
	parent.add_child(mi)
	if solid:
		collider_cylinder(parent, radius, height, pos, rot_deg)
	return mi

static func collider_box(parent: Node3D, size: Vector3, pos: Vector3, rot_deg := Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	_attach(parent, cs, pos, rot_deg)
	return cs

static func collider_cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, rot_deg := Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	cs.shape = shape
	_attach(parent, cs, pos, rot_deg)
	return cs

# A CollisionShape3D only works on the physics body itself (a direct child of the
# StaticBody3D / AnimatableBody3D). Furniture is built under a rotated pivot Node3D,
# so the shape is attached to the nearest body with the pivot transform folded in.
static func _attach(parent: Node3D, cs: CollisionShape3D, pos: Vector3, rot_deg: Vector3) -> void:
	var local_xf := Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), pos)
	var body: Node = parent
	while body != null and not (body is CollisionObject3D):
		body = body.get_parent()
	if body == null or body == parent or not parent.is_inside_tree() or not (body as Node3D).is_inside_tree():
		cs.transform = local_xf
		cs.name = "Col_%d" % parent.get_child_count()
		parent.add_child(cs)
		return
	var rel: Transform3D = (body as Node3D).global_transform.affine_inverse() * parent.global_transform * local_xf
	cs.name = "Col_%d" % body.get_child_count()
	body.add_child(cs)
	cs.transform = rel
