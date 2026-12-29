class_name WorldStreams
extends Node3D
# Stream water system (World Prototype 002), separate from the terrain and the sea:
# draws a winding water ribbon along every stream carved by the Terrain system.
# The ribbon follows the stream surface height from the source down to the sea.
# Steep drops turn the water white and foamy (small waterfalls). No collision:
# the player walks on the carved stream bed through the shallow water.

const WATER_COLOR := Color(0.12, 0.43, 0.64, 0.82)
const WATER_SHALLOW := Color(0.24, 0.56, 0.68, 0.72)
const FOAM_COLOR := Color(0.92, 0.96, 1.0, 0.92)
const WATERFALL_DROP := 1.25		# metres of fall between samples that makes a waterfall
const EDGE_OVERLAP := 3.5			# ribbon reaches this far into the rising bank

var terrain: Terrain
var streams: Array = []				# [{id, name, mesh_instance, samples, width}]
var waterfall_count := 0
var _mat: ShaderMaterial

func build(t: Terrain) -> void:
	terrain = t
	# Stylized anime stream water (World Visual Overhaul 001): flowing streaks, sparkling
	# highlights and white waterfall foam from the ribbon's vertex colours.
	_mat = AnimeStyle.water_material("stream_water", true, false)
	for s in t.stream_samples:
		var mi := _build_ribbon(s)
		if mi != null:
			add_child(mi)
			streams.append({"id": s["id"], "name": s["name"], "mesh_instance": mi, "samples": s["samples"], "width": float(s["width"])})

func stream_count() -> int:
	return streams.size()

func _build_ribbon(s: Dictionary) -> MeshInstance3D:
	var samples: PackedVector3Array = s["samples"]
	var count := samples.size()
	if count < 2:
		return null
	var half_w := float(s["width"]) + EDGE_OVERLAP
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := PackedVector3Array()
	side.resize(count)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(count * 2)
	cols.resize(count * 2)
	var dist := 0.0
	for i in count:
		var p := samples[i]
		var a := samples[maxi(i - 1, 0)]
		var b := samples[mini(i + 1, count - 1)]
		var t := Vector2(b.x - a.x, b.z - a.z)
		if t.length_squared() < 1e-6:
			t = Vector2(1, 0)
		t = t.normalized()
		side[i] = Vector3(-t.y, 0.0, t.x)
		if i > 0:
			dist += Vector2(p.x - samples[i - 1].x, p.z - samples[i - 1].z).length()
		var drop := 0.0
		if i < count - 1:
			drop = maxf(p.y - samples[i + 1].y, 0.0)
		elif i > 0:
			drop = maxf(samples[i - 1].y - p.y, 0.0)
		var foam := smoothstep(WATERFALL_DROP * 0.65, WATERFALL_DROP, drop)
		var col := WATER_COLOR.lerp(WATER_SHALLOW, 0.35 if i % 2 == 0 else 0.0)
		col = col.lerp(FOAM_COLOR, foam)
		var l := p + side[i] * half_w
		var r := p - side[i] * half_w
		l.y = p.y
		r.y = p.y
		verts[i * 2] = l
		verts[i * 2 + 1] = r
		cols[i * 2] = col
		cols[i * 2 + 1] = col

	# UV.y runs along the stream (metres / 6) so the water shader can scroll waves and foam.
	var along := 0.0
	for i in count:
		if i > 0:
			along += Vector2(samples[i].x - samples[i - 1].x, samples[i].z - samples[i - 1].z).length()
		var v := along / 6.0
		st.set_normal(Vector3.UP)
		st.set_color(cols[i * 2])
		st.set_uv(Vector2(0.0, v))
		st.add_vertex(verts[i * 2])
		st.set_normal(Vector3.UP)
		st.set_color(cols[i * 2 + 1])
		st.set_uv(Vector2(1.0, v))
		st.add_vertex(verts[i * 2 + 1])

	for i in count - 1:
		var p0 := samples[i]
		var p1 := samples[i + 1]
		if p0.y <= terrain.sea_level - 0.6 and p1.y <= terrain.sea_level - 0.6:
			continue
		var drop := p0.y - p1.y
		if drop >= WATERFALL_DROP:
			waterfall_count += 1
		var a := i * 2
		var b := a + 1
		var c := a + 2
		var d := a + 3
		st.add_index(a)
		st.add_index(c)
		st.add_index(b)
		st.add_index(b)
		st.add_index(c)
		st.add_index(d)
	var mesh := st.commit()
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = "Stream_" + str(s["id"])
	mi.mesh = mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
