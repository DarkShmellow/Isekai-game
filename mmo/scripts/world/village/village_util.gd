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
	cs.position = pos
	cs.rotation_degrees = rot_deg
	parent.add_child(cs)
	return cs

static func collider_cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, rot_deg := Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	cs.shape = shape
	cs.position = pos
	cs.rotation_degrees = rot_deg
	parent.add_child(cs)
	return cs
