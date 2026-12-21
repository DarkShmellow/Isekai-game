class_name W
extends RefCounted
# Small helpers shared by all builders: colors, materials, boxes and 2D collisions.

static var _mats: Dictionary = {}

static func col(hex: int) -> Color:
	return Color(((hex >> 16) & 255) / 255.0, ((hex >> 8) & 255) / 255.0, (hex & 255) / 255.0, 1.0)

# One shared material per color (like three.js mat()).
static func mat(hex: int) -> StandardMaterial3D:
	if not _mats.has(hex):
		var m := StandardMaterial3D.new()
		m.albedo_color = col(hex)
		m.roughness = 0.92
		m.metallic = 0.0
		_mats[hex] = m
	return _mats[hex]

static func sm(hex: int, rough := 0.92, metal := 0.0, emit_hex := -1, emit_energy := 0.0, double_sided := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col(hex)
	m.roughness = rough
	m.metallic = metal
	if emit_hex >= 0:
		m.emission_enabled = true
		m.emission = col(emit_hex)
		m.emission_energy_multiplier = emit_energy
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _material(m) -> Material:
	if typeof(m) == TYPE_INT:
		return mat(m)
	return m as Material

static func box(w: float, h: float, d: float, m, x := 0.0, y := 0.0, z := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, h, d)
	mi.mesh = mesh
	mi.material_override = _material(m)
	mi.position = Vector3(x, y, z)
	return mi

static func sphere(r: float, m, x := 0.0, y := 0.0, z := 0.0, seg := 14, rings := 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = seg
	mesh.rings = rings
	mi.mesh = mesh
	mi.material_override = _material(m)
	mi.position = Vector3(x, y, z)
	return mi

static func cyl(r_top: float, r_bottom: float, h: float, m, x := 0.0, y := 0.0, z := 0.0, seg := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bottom
	mesh.height = h
	mesh.radial_segments = seg
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = _material(m)
	mi.position = Vector3(x, y, z)
	return mi

static func capsule(r: float, length: float, m, x := 0.0, y := 0.0, z := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = r
	mesh.height = length + r * 2.0
	mesh.radial_segments = 10
	mesh.rings = 4
	mi.mesh = mesh
	mi.material_override = _material(m)
	mi.position = Vector3(x, y, z)
	return mi

static func cone(r: float, h: float, m, x := 0.0, y := 0.0, z := 0.0, seg := 8) -> MeshInstance3D:
	return cyl(0.0, r, h, m, x, y, z, seg)

static func box_clamp(pos: Vector3, radius: float, boxes: Array, circles: Array) -> Vector3:
	for it in range(2):
		for b in boxes:
			var r: Rect2 = b
			var cx: float = clampf(pos.x, r.position.x, r.end.x)
			var cz: float = clampf(pos.z, r.position.y, r.end.y)
			var dx: float = pos.x - cx
			var dz: float = pos.z - cz
			var d2: float = dx * dx + dz * dz
			if d2 < radius * radius:
				if d2 > 1e-6:
					var d: float = sqrt(d2)
					var push: float = radius - d
					pos.x += (dx / d) * push
					pos.z += (dz / d) * push
				else:
					var pl: float = pos.x - r.position.x
					var pr: float = r.end.x - pos.x
					var pt: float = pos.z - r.position.y
					var pb: float = r.end.y - pos.z
					var mn: float = min(min(pl, pr), min(pt, pb))
					if mn == pl:
						pos.x = r.position.x - radius
					elif mn == pr:
						pos.x = r.end.x + radius
					elif mn == pt:
						pos.z = r.position.y - radius
					else:
						pos.z = r.end.y + radius
		for c in circles:
			var cv: Vector3 = c  # x, z, radius
			var dx2: float = pos.x - cv.x
			var dz2: float = pos.z - cv.y
			var d3: float = sqrt(dx2 * dx2 + dz2 * dz2)
			var mn2: float = radius + cv.z
			if d3 < mn2:
				if d3 > 1e-5:
					pos.x = cv.x + (dx2 / d3) * mn2
					pos.z = cv.y + (dz2 / d3) * mn2
				else:
					pos.x = cv.x + mn2
	return pos

static func rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r
