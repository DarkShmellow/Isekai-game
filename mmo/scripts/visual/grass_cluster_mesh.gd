class_name GrassClusterMesh
extends RefCounted
# Builds the curved grass blade cluster used by GrassField (World Visual Overhaul 001).
# Each cluster is a small tuft of curved, tapered blades of different heights and
# greens. The shape is smooth (4 segments per blade), not a triangle spike. Vertex
# colour runs from a deep green root to a bright yellow-green tip; UV.y is the height
# along the blade (the grass shader uses it for wind weight). No collision.

const BLADES_PER_CLUSTER := 7

static func build(seed_value: int = 7, blade_count: int = BLADES_PER_CLUSTER) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root_colors: Array[Color] = [Color(0.10, 0.28, 0.11), Color(0.13, 0.33, 0.12), Color(0.09, 0.26, 0.13)]
	var tip_colors: Array[Color] = [Color(0.36, 0.66, 0.20), Color(0.46, 0.74, 0.24), Color(0.32, 0.62, 0.22)]
	var segs := 4
	for b in blade_count:
		var yaw := rng.randf() * TAU
		var lean := rng.randf_range(0.18, 0.52)
		var height := rng.randf_range(0.30, 0.66)
		var width := rng.randf_range(0.020, 0.036)
		var base_off := Vector2(rng.randf_range(-0.09, 0.09), rng.randf_range(-0.09, 0.09))
		var ci := rng.randi() % root_colors.size()
		var root_c := root_colors[ci]
		var tip_c := tip_colors[(ci + rng.randi() % tip_colors.size()) % tip_colors.size()]
		var dir := Vector2(cos(yaw), sin(yaw))
		var side := Vector2(-dir.y, dir.x)
		var base_index := st.get_meta("verts", 0) as int
		# Each segment gets a left and right vertex; center curves along dir.
		for s in segs + 1:
			var t := float(s) / float(segs)
			# Curve: leans out with t^2, then droops a little at the tip.
			var bend := lean * t * t
			var droop := bend * bend * 0.55
			var center := Vector3(base_off.x, 0.0, base_off.y) + Vector3(dir.x * bend, height * (t - droop), dir.y * bend)
			var half_w := width * (1.0 - t * 0.92)
			# Blade faces across its bend direction.
			var l := center + Vector3(side.x, 0.0, side.y) * half_w
			var r := center - Vector3(side.x, 0.0, side.y) * half_w
			var col := root_c.lerp(tip_c, pow(t, 0.85))
			var nrm := Vector3(dir.x * 0.25, 1.0, dir.y * 0.25).normalized()
			st.set_color(col)
			st.set_normal(nrm)
			st.set_uv(Vector2(0.0, t))
			st.add_vertex(l)
			st.set_color(col)
			st.set_normal(nrm)
			st.set_uv(Vector2(1.0, t))
			st.add_vertex(r)
		for s in segs:
			var a := base_index + s * 2
			var b2 := a + 1
			var c := a + 2
			var d := a + 3
			st.add_index(a)
			st.add_index(c)
			st.add_index(b2)
			st.add_index(b2)
			st.add_index(c)
			st.add_index(d)
		st.set_meta("verts", base_index + (segs + 1) * 2)
	var mesh := st.commit()
	if mesh != null:
		mesh.surface_set_material(0, AnimeStyle.grass_material())
	return mesh
