class_name City
extends Node3D
# The first fantasy city, "Aurelia" (World City Update 001).
# It is built as its own node from the shared CityLayout plan, separate from the
# terrain, the vegetation and the village:
#   - stone paving, avenues, ring streets and the market square (visual ground discs)
#   - the defensive wall with 4 gatehouses and merlons
#   - the royal castle, 6 noble estates, shops, inns, workshops, guardhouses and
#     many varied houses (reusable CityBuilding scenes with real doors and interiors)
#   - the market stalls, fountain, lamps, benches, barrels, carts, gardens and signs
# The central black tower circle (radius 100 m, clear radius 114 m) is NOT touched:
# nothing here comes inside CityLayout.CLEAR_RADIUS.
# Named spots (doors, insides, market stalls, gates, streets) are saved in `markers`
# so CityLife and the tests can find them. `terrain` and `markers` also let VillageNav
# build the city walking graph with no new navigation system.

const STALL_SCENE := preload("res://scenes/village/market_stall.tscn")
const BENCH_SCENE := preload("res://scenes/village/bench.tscn")
const BARREL_SCENE := preload("res://scenes/village/barrel.tscn")
const CART_SCENE := preload("res://scenes/village/cart.tscn")

const PAVE_LIGHT := Color(0.76, 0.72, 0.65)
const PAVE_MID := Color(0.70, 0.67, 0.61)
const PAVE_DARK := Color(0.63, 0.60, 0.55)
const ROAD_STONE := Color(0.58, 0.55, 0.51)
const WALL_STONE := Color(0.66, 0.64, 0.60)
const WALL_DARK := Color(0.50, 0.49, 0.47)
const ROYAL_BLUE := Color(0.20, 0.27, 0.52)
const ROYAL_GOLD := Color(0.84, 0.68, 0.30)
const ROYAL_RED := Color(0.62, 0.15, 0.16)
const LAWN := Color(0.34, 0.58, 0.26)
const SOIL := Color(0.42, 0.31, 0.21)
const WATER_BLUE := Color(0.24, 0.56, 0.76)
const LAMP_GLOW := Color(1.0, 0.80, 0.45)
const LEAF_COLORS: Array[Color] = [Color(0.22, 0.46, 0.24), Color(0.30, 0.54, 0.28), Color(0.18, 0.40, 0.32)]

var terrain: Terrain
var plan: Dictionary = {}
var ground_y := 0.0
var markers: Dictionary = {}
var nav_names: PackedStringArray = PackedStringArray()
var buildings: Array[CityBuilding] = []
var buildings_by_id: Dictionary = {}
var stalls: Array[Node3D] = []
var castle_body: StaticBody3D
var walls_body: StaticBody3D
var gates: Array[Dictionary] = []
var lamps: Array[Node3D] = []
var stall_records: Array[Dictionary] = []
var tree_count := 0
var wall_segment_count := 0
var gate_count := 0
var fountain_pos := Vector3.ZERO

func build(t: Terrain) -> void:
	terrain = t
	plan = CityLayout.plan()
	ground_y = t.pad_height("city")
	position = Vector3(0.0, 0.0, 0.0)
	_build_ground()
	_build_walls_and_gates()
	_build_castle()
	_build_buildings()
	_build_stalls()
	_build_plaza_and_fountain()
	_build_gardens()
	_build_lamps()
	_build_small_props()
	_record_markers()

func get_marker(marker_name: String) -> Vector3:
	return markers.get(marker_name, Vector3.ZERO)

func has_marker(marker_name: String) -> bool:
	return markers.has(marker_name)

# No grass, flowers or ground cover anywhere in the city footprint (checked by
# GrassField and GroundCover; the whole ring is paved, built on or a garden bed).
func blocks_ground(x: float, z: float) -> bool:
	return CityLayout.grass_blocked(x, z)

func building_ids() -> Array:
	var out: Array = []
	for b in buildings:
		out.append(b.building_id)
	return out

# ============================ ground =========================================

func _build_ground() -> void:
	var root := Node3D.new()
	root.name = "Paving"
	add_child(root)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.metallic_specular = 0.08
	# paved annulus from the tower clear edge to the outer wall foot
	_annulus(root, CityLayout.CLEAR_RADIUS, CityLayout.CITY_RADIUS + 1.0, ground_y + 0.035, mat, 96)
	# inner promenade band slightly lighter
	_ring_band(root, CityLayout.CLEAR_RADIUS, 120.0, ground_y + 0.05, PAVE_LIGHT)
	_ring_band(root, CityLayout.RING_OUTER_RADIUS - CityLayout.RING_HALF_WIDTH, CityLayout.RING_OUTER_RADIUS + CityLayout.RING_HALF_WIDTH, ground_y + 0.075, ROAD_STONE)
	_ring_band(root, CityLayout.RING_INNER_RADIUS - CityLayout.RING_HALF_WIDTH, CityLayout.RING_INNER_RADIUS + CityLayout.RING_HALF_WIDTH, ground_y + 0.075, ROAD_STONE)
	# four radial avenues
	for k in 4:
		var dir: Vector2 = CityLayout.AVENUE_DIRS[k]
		var r_mid := (CityLayout.CLEAR_RADIUS + CityLayout.WALL_RADIUS) * 0.5
		var length := CityLayout.WALL_RADIUS - CityLayout.CLEAR_RADIUS
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(CityLayout.AVENUE_HALF_WIDTH * 2.0, 0.03, length)
		mi.mesh = bm
		mi.position = Vector3(dir.x * r_mid, ground_y + 0.07, dir.y * r_mid)
		mi.rotation.y = atan2(dir.x, dir.y)
		mi.material_override = VillageUtil.mat(ROAD_STONE)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		# lighter kerb strips on both sides
		var side := Vector2(-dir.y, dir.x)
		for s in [-1.0, 1.0]:
			var kerb := MeshInstance3D.new()
			var km := BoxMesh.new()
			km.size = Vector3(0.34, 0.09, length)
			kerb.mesh = km
			kerb.position = Vector3(dir.x * r_mid + side.x * s * (CityLayout.AVENUE_HALF_WIDTH + 0.2), ground_y + 0.075, dir.y * r_mid + side.y * s * (CityLayout.AVENUE_HALF_WIDTH + 0.2))
			kerb.rotation.y = atan2(dir.x, dir.y)
			kerb.material_override = VillageUtil.mat(PAVE_LIGHT)
			kerb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(kerb)
	# market square paving
	var sq := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = CityLayout.MARKET_RADIUS
	cm.bottom_radius = CityLayout.MARKET_RADIUS
	cm.height = 0.03
	cm.radial_segments = 48
	cm.rings = 1
	sq.mesh = cm
	sq.position = Vector3(CityLayout.MARKET_CENTER.x, ground_y + 0.085, CityLayout.MARKET_CENTER.y)
	sq.material_override = VillageUtil.mat(PAVE_LIGHT)
	sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sq)
	# decorative inner circle pattern around the market fountain
	for rr in [7.5, 16.0]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = rr - 0.18
		tm.outer_radius = rr + 0.18
		tm.rings = 40
		tm.ring_segments = 6
		ring.mesh = tm
		ring.position = Vector3(CityLayout.MARKET_CENTER.x, ground_y + 0.10, CityLayout.MARKET_CENTER.y)
		ring.scale = Vector3(1.0, 0.08, 1.0)
		ring.material_override = VillageUtil.mat(PAVE_DARK)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)

func _annulus(parent: Node3D, r_in: float, r_out: float, y: float, mat: Material, seg: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var c0 := PAVE_MID.lerp(PAVE_DARK, 0.35 if i % 2 == 0 else 0.0)
		c0 = c0.lerp(PAVE_LIGHT, 0.25 if i % 3 == 0 else 0.0)
		var p00 := Vector3(cos(a0) * r_in, y, sin(a0) * r_in)
		var p01 := Vector3(cos(a1) * r_in, y, sin(a1) * r_in)
		var p10 := Vector3(cos(a0) * r_out, y, sin(a0) * r_out)
		var p11 := Vector3(cos(a1) * r_out, y, sin(a1) * r_out)
		for v in [p00, p10, p01, p01, p10, p11]:
			st.set_normal(Vector3.UP)
			st.set_color(c0)
			st.add_vertex(v)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "CityPavingAnnulus"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _ring_band(parent: Node3D, r_in: float, r_out: float, y: float, col: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 96
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var p00 := Vector3(cos(a0) * r_in, y, sin(a0) * r_in)
		var p01 := Vector3(cos(a1) * r_in, y, sin(a1) * r_in)
		var p10 := Vector3(cos(a0) * r_out, y, sin(a0) * r_out)
		var p11 := Vector3(cos(a1) * r_out, y, sin(a1) * r_out)
		for v in [p00, p10, p01, p01, p10, p11]:
			st.add_vertex(v)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = VillageUtil.mat(col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ============================ walls and gates ================================

func _build_walls_and_gates() -> void:
	walls_body = StaticBody3D.new()
	walls_body.name = "CityWalls"
	add_child(walls_body)
	var merlon_mm := MultiMesh.new()
	merlon_mm.transform_format = MultiMesh.TRANSFORM_3D
	var merlon_mesh := BoxMesh.new()
	merlon_mesh.size = Vector3(1.5, 1.15, 1.0)
	merlon_mm.mesh = merlon_mesh
	var xforms: Array[Transform3D] = []
	for seg in plan["walls"]:
		var pos: Vector2 = seg["pos"]
		var yaw := deg_to_rad(float(seg["yaw"]))
		var length: float = float(seg["length"])
		var tangent := Vector2(sin(yaw), cos(yaw))
		var body_pos := Vector3(pos.x, ground_y, pos.y)
		walls_body.position = Vector3.ZERO
		# wall body box: local +Z runs along the wall
		var wall := StaticBody3D.new()
		wall.name = "Wall"
		wall.position = body_pos
		wall.rotation.y = yaw
		walls_body.add_child(wall)
		VillageUtil.box(wall, Vector3(CityLayout.WALL_THICKNESS, CityLayout.WALL_HEIGHT, length), Vector3(0.0, CityLayout.WALL_HEIGHT * 0.5, 0.0), WALL_STONE, true)
		VillageUtil.box(wall, Vector3(CityLayout.WALL_THICKNESS + 0.5, 0.5, length + 0.1), Vector3(0.0, CityLayout.WALL_HEIGHT + 0.05, 0.0), WALL_DARK)
		VillageUtil.box(wall, Vector3(CityLayout.WALL_THICKNESS + 0.8, 0.8, length + 0.2), Vector3(0.0, 0.4, 0.0), WALL_DARK)
		wall_segment_count += 1
		# merlons along the top, both sides every 2.9 m
		var n := int(floor(length / 2.9))
		var step := length / float(maxi(n, 1))
		for i in n:
			var along := -length * 0.5 + step * (float(i) + 0.5)
			for s in [-1.0, 1.0]:
				var wp: Vector3 = Vector3(pos.x, ground_y, pos.y) + Vector3(tangent.x, 0.0, tangent.y) * along + Vector3(cos(yaw), 0.0, -sin(yaw)) * float(s) * (CityLayout.WALL_THICKNESS * 0.5)
				xforms.append(Transform3D(Basis(Vector3.UP, yaw), wp + Vector3(0.0, CityLayout.WALL_HEIGHT + 0.85, 0.0)))
	merlon_mm.instance_count = xforms.size()
	for i in xforms.size():
		merlon_mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "WallMerlons"
	mmi.multimesh = merlon_mm
	mmi.material_override = VillageUtil.mat(WALL_STONE)
	add_child(mmi)
	# four gatehouses
	for g in plan["gates"]:
		_build_gate(g)

func _build_gate(g: Dictionary) -> void:
	var dir: Vector2 = g["dir"]
	var side: Vector2 = g["side"]
	var pos: Vector2 = g["pos"]
	var yaw := atan2(dir.x, dir.y)
	var gate := StaticBody3D.new()
	gate.name = "Gate_" + str(g["id"])
	gate.position = Vector3(pos.x, ground_y, pos.y)
	gate.rotation.y = yaw
	add_child(gate)
	var hw: float = CityLayout.GATE_HALF_WIDTH
	var tower_off := hw + 2.6
	for s in [-1.0, 1.0]:
		var lx: float = float(s) * tower_off
		# tower base + shaft
		VillageUtil.box(gate, Vector3(5.4, 11.0, 5.8), Vector3(lx, 5.5, 0.0), WALL_STONE, true)
		VillageUtil.box(gate, Vector3(6.0, 0.6, 6.4), Vector3(lx, 11.0, 0.0), WALL_DARK)
		VillageUtil.box(gate, Vector3(5.9, 0.8, 6.2), Vector3(lx, 0.4, 0.0), WALL_DARK)
		# cone roof
		VillageUtil.cyl(gate, 4.1, 4.6, Vector3(lx, 13.4, 0.0), ROYAL_BLUE, false, Vector3.ZERO, 0.08, 0.0, 8)
		VillageUtil.box(gate, Vector3(0.4, 0.9, 0.4), Vector3(lx, 16.0, 0.0), ROYAL_GOLD, false, Vector3(0.0, 0.0, 45.0))
		# banner
		VillageUtil.box(gate, Vector3(1.7, 3.0, 0.08), Vector3(lx, 7.3, 3.05), ROYAL_RED)
		VillageUtil.box(gate, Vector3(1.0, 0.34, 0.1), Vector3(lx, 7.9, 3.09), ROYAL_GOLD)
		# arrow slits
		for wy in [3.6, 6.6]:
			VillageUtil.box(gate, Vector3(0.28, 1.1, 0.1), Vector3(lx, wy, 2.93), Color(0.12, 0.12, 0.14))
		# small battlements on the tower front
		for bx in [-1.8, 0.0, 1.8]:
			VillageUtil.box(gate, Vector3(1.0, 0.9, 0.8), Vector3(lx + bx, 11.9, 2.7), WALL_STONE)
	# lintel joining the two towers over the open passage
	VillageUtil.box(gate, Vector3(tower_off * 2.0, 3.0, 5.2), Vector3(0.0, 8.6, 0.0), WALL_STONE, true)
	VillageUtil.box(gate, Vector3(tower_off * 2.0 + 0.4, 0.55, 5.7), Vector3(0.0, 10.2, 0.0), WALL_DARK)
	# arch stones under the lintel (visual)
	for i in 7:
		var ax := -hw + 0.6 + float(i) * (hw * 2.0 - 1.2) / 6.0
		VillageUtil.box(gate, Vector3(0.9, 0.55, 5.24), Vector3(ax, 7.45, 0.0), WALL_DARK)
	# gold emblem over the arch on both faces
	for s in [-1.0, 1.0]:
		VillageUtil.box(gate, Vector3(2.2, 2.2, 0.12), Vector3(0.0, 9.0, s * 2.62), ROYAL_RED)
		VillageUtil.box(gate, Vector3(1.1, 1.1, 0.14), Vector3(0.0, 9.0, s * 2.66), ROYAL_GOLD, false, Vector3(0.0, 0.0, 45.0))
		# gate name sign on the outside
		var nm: String = String(g["id"]).replace("gate_", "").capitalize() + " Gate"
		var lbl := Label3D.new()
		lbl.text = nm
		lbl.font_size = 64
		lbl.pixel_size = 0.006
		lbl.modulate = Color(0.96, 0.86, 0.55)
		lbl.outline_size = 8
		lbl.outline_modulate = Color(0.12, 0.09, 0.06)
		lbl.position = Vector3(0.0, 6.75, s * 2.72)
		lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		gate.add_child(lbl)
	# record marker points in world space
	var gate_id := str(g["id"])
	markers[gate_id] = Vector3(pos.x, ground_y, pos.y)
	markers[gate_id + "_inside"] = Vector3(g["inside"].x, ground_y, g["inside"].y)
	markers[gate_id + "_outside"] = Vector3(g["outside"].x, ground_y, g["outside"].y)
	gates.append({"id": gate_id, "node": gate, "pos": pos, "dir": dir, "side": side})
	gate_count += 1

# ============================ royal castle ===================================

func _build_castle() -> void:
	var c: Dictionary = plan["castle"]
	var base := Vector2(c["pos"])
	var body := StaticBody3D.new()
	body.name = "RoyalCastle"
	body.position = Vector3(base.x, ground_y, base.y)
	castle_body = body
	add_child(body)
	var w := float(c["width"])	# 64
	var d := float(c["depth"])	# 34
	var hw := w * 0.5
	var hd := d * 0.5
	# raised stone terrace (2 low steps)
	VillageUtil.box(body, Vector3(w + 8.0, 0.35, d + 8.0), Vector3(0.0, 0.16, 0.0), CityLayout.STONE_COLOR)
	VillageUtil.box(body, Vector3(w + 12.0, 0.3, d + 12.0), Vector3(0.0, 0.04, 0.0), CityLayout.STONE_DARK)
	# main keep block (two tiers)
	var keep_h := 16.0
	VillageUtil.box(body, Vector3(w, keep_h, d), Vector3(0.0, keep_h * 0.5, 0.0), CityLayout.ROYAL_WALL, true)
	VillageUtil.box(body, Vector3(w + 0.8, 0.9, d + 0.8), Vector3(0.0, 1.0, 0.0), CityLayout.STONE_COLOR)
	VillageUtil.box(body, Vector3(w + 0.8, 0.7, d + 0.8), Vector3(0.0, 9.0, 0.0), CityLayout.STONE_COLOR)
	VillageUtil.box(body, Vector3(w + 1.2, 1.1, d + 1.2), Vector3(0.0, keep_h + 0.1, 0.0), CityLayout.STONE_DARK)
	# roof: a tall royal blue gable roof with gold ridge
	var half_span: float = hd + 1.2
	var rise := 9.0
	var top := keep_h + rise
	var angle := atan2(rise, half_span)
	var slope_len := sqrt(half_span * half_span + rise * rise) + 0.2
	for s in [1.0, -1.0]:
		VillageUtil.box(body, Vector3(w + 3.4, 0.3, slope_len),
			Vector3(0.0, keep_h + rise * 0.5 + 0.25, s * half_span * 0.5),
			ROYAL_BLUE, true, Vector3(s * rad_to_deg(angle), 0.0, 0.0))
	VillageUtil.box(body, Vector3(w + 3.6, 0.42, 0.5), Vector3(0.0, top + 0.25, 0.0), ROYAL_GOLD)
	# central high spire tower (square keep tower with blue cone)
	var th := 27.0
	VillageUtil.box(body, Vector3(13.0, th, 12.0), Vector3(0.0, th * 0.5, -2.0), CityLayout.ROYAL_WALL, true)
	VillageUtil.box(body, Vector3(14.2, 1.0, 13.2), Vector3(0.0, th + 0.3, -2.0), CityLayout.STONE_COLOR)
	VillageUtil.box(body, Vector3(14.4, 0.6, 13.4), Vector3(0.0, 18.5, -2.0), CityLayout.STONE_COLOR)
	VillageUtil.cyl(body, 8.2, 10.5, Vector3(0.0, th + 5.9, -2.0), ROYAL_BLUE, false, Vector3.ZERO, 0.05, 0.0, 8)
	for s in [-1.0, 1.0]:
		for k in [-1.0, 1.0]:
			VillageUtil.box(body, Vector3(1.0, 1.4, 1.0), Vector3(s * 4.2, 28.5, -2.0 + k * 3.8), CityLayout.ROYAL_WALL, true)
	VillageUtil.cyl(body, 0.16, 3.6, Vector3(0.0, th + 13.4, -2.0), ROYAL_GOLD, false, Vector3.ZERO, -1.0, 0.0, 6)
	VillageUtil.box(body, Vector3(1.6, 1.0, 0.14), Vector3(0.75, th + 14.2, -2.0), ROYAL_RED)
	# four big corner towers with conical blue roofs
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var tp := Vector3(sx * (hw - 1.2), 0.0, sz * (hd - 1.2))
			VillageUtil.cyl(body, 4.3, 21.0, tp + Vector3(0.0, 10.5, 0.0), CityLayout.ROYAL_WALL, true, Vector3.ZERO, -1.0, 0.0, 12)
			VillageUtil.cyl(body, 4.9, 1.1, tp + Vector3(0.0, 21.2, 0.0), CityLayout.STONE_COLOR, false, Vector3.ZERO, -1.0, 0.0, 12)
			VillageUtil.cyl(body, 5.2, 2.1, tp + Vector3(0.0, 22.6, 0.0), CityLayout.STONE_COLOR, false, Vector3.ZERO, -1.0, 0.0, 12)
			VillageUtil.cyl(body, 4.6, 7.8, tp + Vector3(0.0, 27.2, 0.0), ROYAL_BLUE, false, Vector3.ZERO, 0.05, 0.0, 12)
			VillageUtil.cyl(body, 0.14, 2.6, tp + Vector3(0.0, 32.4, 0.0), ROYAL_GOLD, false, Vector3.ZERO, -1.0, 0.0, 6)
			VillageUtil.box(body, Vector3(1.3, 0.8, 0.12), tp + Vector3(0.7, 32.9, 0.0) + Vector3(sx * 0.4, 0.0, 0.0), ROYAL_RED)
			# arrow slits and glowing windows up the tower
			for wy in [8.0, 12.0, 16.0]:
				var wpos := tp + Vector3(sx * 0.0, wy, sz * 4.32)
				_window_box(body, Vector3(0.5, 1.0, 0.12), wpos, Color(1.0, 0.86, 0.55))
	# front gatehouse block (south face, toward the tower circle)
	VillageUtil.box(body, Vector3(13.0, 11.0, 5.2), Vector3(0.0, 5.5, hd + 0.4), CityLayout.ROYAL_WALL, true)
	VillageUtil.box(body, Vector3(14.2, 0.8, 6.0), Vector3(0.0, 11.2, hd + 0.4), CityLayout.STONE_DARK)
	for bx in [-5.0, -2.5, 0.0, 2.5, 5.0]:
		VillageUtil.box(body, Vector3(1.3, 1.0, 1.0), Vector3(bx, 12.0, hd + 3.4), CityLayout.ROYAL_WALL)
	# gate arch (dark gateway with gold portcullis bars)
	VillageUtil.box(body, Vector3(3.6, 4.6, 0.3), Vector3(0.0, 2.4, hd + 3.06), Color(0.10, 0.09, 0.08))
	for gx in [-1.2, -0.4, 0.4, 1.2]:
		VillageUtil.box(body, Vector3(0.14, 3.8, 0.14), Vector3(gx, 2.3, hd + 3.25), ROYAL_GOLD)
	for gy in [1.2, 2.3, 3.4]:
		VillageUtil.box(body, Vector3(2.8, 0.12, 0.12), Vector3(0.0, gy, hd + 3.27), ROYAL_GOLD)
	VillageUtil.box(body, Vector3(4.6, 0.5, 0.5), Vector3(0.0, 4.85, hd + 3.15), CityLayout.STONE_COLOR)
	# banners on the front
	for s in [-1.0, 1.0]:
		VillageUtil.box(body, Vector3(1.9, 5.2, 0.1), Vector3(s * (hw * 0.55), 11.0, hd + 0.07), ROYAL_RED)
		VillageUtil.box(body, Vector3(1.2, 1.2, 0.12), Vector3(s * (hw * 0.55), 12.0, hd + 0.11), ROYAL_GOLD, false, Vector3(0.0, 0.0, 45.0))
	# rows of tall windows on the front and sides
	for fl in 3:
		var wy: float = 4.2 + float(fl) * 4.0
		for i in 9:
			var wx: float = -hw + 5.0 + float(i) * (w - 10.0) / 8.0
			if absf(wx) < 8.0 and fl == 0:
				continue
			_window_box(body, Vector3(1.1, 2.2, 0.12), Vector3(wx, wy, hd + 0.07), Color(0.40, 0.58, 0.78))
		for i in 4:
			var wz: float = -hd + 5.0 + float(i) * (d - 10.0) / 3.0
			for s in [-1.0, 1.0]:
				_window_box(body, Vector3(0.12, 2.2, 1.1), Vector3(s * (hw + 0.06), wy, wz), Color(0.40, 0.58, 0.78))
	# golden name plate over the gate
	var lbl := Label3D.new()
	lbl.name = "CastleSign"
	lbl.text = "ROYAL CASTLE AURELIA"
	lbl.font_size = 64
	lbl.pixel_size = 0.007
	lbl.modulate = ROYAL_GOLD.lightened(0.2)
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0.10, 0.08, 0.06)
	lbl.position = Vector3(0.0, 8.6, hd + 3.25)
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	body.add_child(lbl)
	# two royal guard statues / braziers beside the gate
	for s in [-1.0, 1.0]:
		VillageUtil.cyl(body, 0.5, 2.2, Vector3(s * 4.6, 1.4, hd + 5.2), CityLayout.STONE_COLOR, true, Vector3.ZERO, 0.34, 0.0, 8)
		VillageUtil.box(body, Vector3(1.0, 0.34, 1.0), Vector3(s * 4.6, 2.6, hd + 5.2), ROYAL_GOLD)
		VillageUtil.box(body, Vector3(0.7, 0.5, 0.7), Vector3(s * 4.6, 3.0, hd + 5.2), Color(1.0, 0.55, 0.18), false, Vector3.ZERO, 2.2)
	markers["castle_gate"] = Vector3(base.x, ground_y, base.y + hd + 8.0)
	markers["castle_forecourt"] = Vector3(base.x, ground_y, base.y + hd + 15.0)

func _window_box(parent: Node3D, size: Vector3, pos: Vector3, col: Color) -> void:
	VillageUtil.box(parent, size * 1.3, pos, CityLayout.STONE_DARK)
	VillageUtil.box(parent, size, pos + Vector3(0.0, 0.0, 0.02 if size.z < size.x else 0.0), col, false, Vector3.ZERO, 0.25)

# ============================ city buildings =================================

func _build_buildings() -> void:
	for spec in plan["buildings"]:
		var b := CityBuilding.new()
		b.configure(spec)
		b.name = "House_" + b.building_id
		var pos: Vector2 = spec["pos"]
		b.position = Vector3(pos.x, terrain.height_at(pos.x, pos.y), pos.y)
		b.rotation.y = deg_to_rad(float(spec["yaw"]))
		add_child(b)
		buildings.append(b)
		buildings_by_id[b.building_id] = b

# ============================ market stalls ==================================

func _build_stalls() -> void:
	for s in plan["stalls"]:
		var pos: Vector2 = s["pos"]
		var stall := STALL_SCENE.instantiate() as Node3D
		stall.name = "Stall_" + str(s["id"])
		stall.position = Vector3(pos.x, terrain.height_at(pos.x, pos.y), pos.y)
		stall.rotation.y = deg_to_rad(float(s["yaw"]))
		if "cloth_color" in stall:
			stall.set("cloth_color", CityLayout.STALL_COLORS[int(s["cloth"]) % CityLayout.STALL_COLORS.size()])
		add_child(stall)
		stalls.append(stall)
		var dir := (CityLayout.MARKET_CENTER - pos).normalized()
		stall_records.append({"id": s["id"], "pos": pos, "customer": pos + dir * 1.9})
		# a crate of goods beside some stalls and a barrel beside others
		var side := Vector2(-dir.y, dir.x)
		if abs(hash(s["id"])) % 2 == 0:
			var crate := BARREL_SCENE.instantiate() as Node3D
			crate.position = Vector3(pos.x + side.x * 1.9 + dir.x * 0.5, terrain.height_at(pos.x, pos.y), pos.y + side.y * 1.9 + dir.y * 0.5)
			crate.rotation.y = float(abs(hash(s["id"])) % 360)
			add_child(crate)

# ============================ fountain =======================================

func _build_plaza_and_fountain() -> void:
	var c := CityLayout.MARKET_CENTER
	var y := ground_y
	var body := StaticBody3D.new()
	body.name = "MarketFountain"
	body.position = Vector3(c.x, y, c.y)
	add_child(body)
	# octagonal stone basin and water
	VillageUtil.cyl(body, 3.0, 0.85, Vector3(0.0, 0.42, 0.0), CityLayout.STONE_COLOR, true, Vector3.ZERO, -1.0, 0.0, 8)
	VillageUtil.cyl(body, 2.7, 0.14, Vector3(0.0, 0.87, 0.0), CITY_WATER, false, Vector3.ZERO, -1.0, 0.5, 16)
	VillageUtil.cyl(body, 0.55, 2.6, Vector3(0.0, 1.3, 0.0), CityLayout.STONE_COLOR, true, Vector3.ZERO, 0.4, 0.0, 8)
	VillageUtil.cyl(body, 1.45, 0.22, Vector3(0.0, 2.5, 0.0), CityLayout.STONE_DARK, true, Vector3.ZERO, -1.0, 0.0, 12)
	VillageUtil.cyl(body, 1.25, 0.1, Vector3(0.0, 2.63, 0.0), CITY_WATER, false, Vector3.ZERO, -1.0, 0.6, 12)
	VillageUtil.cyl(body, 0.28, 1.5, Vector3(0.0, 3.2, 0.0), CityLayout.STONE_COLOR, false, Vector3.ZERO, 0.2, 0.0, 8)
	VillageUtil.box(body, Vector3(0.6, 0.6, 0.6), Vector3(0.0, 4.1, 0.0), ROYAL_GOLD, false, Vector3(0.0, 0.0, 45.0))
	# falling water arcs (visual)
	for i in 6:
		var a := TAU * float(i) / 6.0
		VillageUtil.cyl(body, 0.06, 1.45, Vector3(cos(a) * 1.3, 1.95, sin(a) * 1.3), Color(0.72, 0.88, 0.96), false, Vector3(rad_to_deg(0.35), 0.0, 0.0), -1.0, 0.4, 5)
	fountain_pos = body.position

const CITY_WATER := Color(0.26, 0.60, 0.82)

# ============================ gardens ========================================

func _build_gardens() -> void:
	for g in plan["gardens"]:
		var p: Vector2 = g["pos"]
		var r: float = float(g["radius"])
		if str(g["kind"]) == "royal":
			_royal_garden(p, r)
		else:
			_flower_bed(p, r)
	for t in plan["trees"]:
		_garden_tree(t["pos"], float(t["scale"]))

func _royal_garden(p: Vector2, r: float) -> void:
	var y := ground_y
	var root := Node3D.new()
	root.name = "RoyalGarden"
	root.position = Vector3(p.x, y, p.y)
	add_child(root)
	# round lawn with a stone kerb
	var lawn := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r + 0.25
	cm.height = 0.16
	cm.radial_segments = 40
	lawn.mesh = cm
	lawn.position = Vector3(0.0, 0.07, 0.0)
	lawn.material_override = VillageUtil.mat(LAWN)
	lawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lawn)
	# circular flower bed ring around the statue
	var bed := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 3.4
	bm.bottom_radius = 3.4
	bm.height = 0.22
	bm.radial_segments = 24
	bed.mesh = bm
	bed.position = Vector3(0.0, 0.2, 0.0)
	bed.material_override = VillageUtil.mat(SOIL)
	root.add_child(bed)
	# statue of the first king: pedestal, robed figure, raised sword (stylized)
	var st := StaticBody3D.new()
	st.name = "RoyalStatue"
	root.add_child(st)
	VillageUtil.box(st, Vector3(2.2, 1.5, 2.2), Vector3(0.0, 1.0, 0.0), CityLayout.STONE_COLOR, true)
	VillageUtil.box(st, Vector3(2.5, 0.3, 2.5), Vector3(0.0, 1.9, 0.0), CityLayout.STONE_DARK)
	VillageUtil.cyl(st, 0.62, 2.5, Vector3(0.0, 3.3, 0.0), ROYAL_GOLD, true, Vector3.ZERO, 0.42, 0.0, 8)
	VillageUtil.box(st, Vector3(1.5, 0.42, 0.52), Vector3(0.0, 4.15, 0.0), ROYAL_GOLD)
	VillageUtil.cyl(st, 0.4, 0.75, Vector3(0.0, 5.05, 0.0), ROYAL_GOLD, false, Vector3.ZERO, 0.42, 0.0, 8)
	VillageUtil.box(st, Vector3(0.14, 2.3, 0.14), Vector3(0.82, 4.7, 0.22), Color(0.86, 0.88, 0.92), false, Vector3(0.0, 0.0, -18.0))
	VillageUtil.box(st, Vector3(0.62, 0.14, 0.16), Vector3(0.88, 5.45, 0.22), ROYAL_GOLD)
	# flower ring: colourful daubs on the soil bed
	var cols: Array[Color] = [Color(0.92, 0.36, 0.38), Color(0.96, 0.80, 0.30), Color(0.78, 0.50, 0.86), Color(0.96, 0.94, 0.88)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	for i in 34:
		var a := rng.randf() * TAU
		var rr := rng.randf_range(1.8, 3.1)
		VillageUtil.box(root, Vector3(0.22, 0.24, 0.22), Vector3(cos(a) * rr, 0.42, sin(a) * rr), cols[i % 4])
		VillageUtil.box(root, Vector3(0.07, 0.22, 0.07), Vector3(cos(a) * rr, 0.24, sin(a) * rr), Color(0.22, 0.46, 0.22))
	# clipped hedges along the front half
	for i in 10:
		var a2 := PI + PI * (float(i) + 0.5) / 10.0
		if absf(cos(a2)) < 0.16:
			continue
		VillageUtil.box(root, Vector3(1.5, 0.95, 0.85), Vector3(cos(a2) * 11.5, 0.6, sin(a2) * 11.5), Color(0.20, 0.42, 0.24), false, Vector3(0.0, -rad_to_deg(a2), 0.0))
	# four rose beds at the corners of the lawn
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var bp := Vector3(sx * 7.8, 0.3, sz * 6.0)
			VillageUtil.cyl(root, 1.3, 0.2, bp, SOIL, false, Vector3.ZERO, -1.0, 0.0, 10)
			for k in 7:
				var a3 := TAU * float(k) / 7.0
				VillageUtil.box(root, Vector3(0.24, 0.22, 0.24), bp + Vector3(cos(a3) * 0.8, 0.2, sin(a3) * 0.8), cols[(k + int(sx + sz)) % 4])

func _flower_bed(p: Vector2, r: float) -> void:
	var root := Node3D.new()
	root.position = Vector3(p.x, ground_y, p.y)
	add_child(root)
	VillageUtil.cyl(root, r, 0.26, Vector3(0.0, 0.13, 0.0), CityLayout.STONE_COLOR, false, Vector3.ZERO, -1.0, 0.0, 14)
	VillageUtil.cyl(root, r - 0.28, 0.28, Vector3(0.0, 0.16, 0.0), SOIL, false, Vector3.ZERO, -1.0, 0.0, 14)
	var cols: Array[Color] = [Color(0.92, 0.36, 0.38), Color(0.96, 0.80, 0.30), Color(0.78, 0.50, 0.86), Color(0.96, 0.94, 0.88), Color(0.46, 0.66, 0.90)]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p)
	var n := int(maxf(6.0, r * r * 1.6))
	for i in n:
		var a := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * (r - 0.5)
		var fp := Vector3(cos(a) * rr, 0.38, sin(a) * rr)
		var col: Color = cols[i % cols.size()]
		VillageUtil.box(root, Vector3(0.2, 0.2, 0.2), fp, col)
		if i % 3 == 0:
			VillageUtil.box(root, Vector3(0.46, 0.14, 0.46), Vector3(cos(a) * (rr + 0.5), 0.36, sin(a) * (rr + 0.5)), Color(0.22, 0.44, 0.22))
	# small low hedge ring on bigger beds
	if r >= 5.0:
		for i in 12:
			var a2 := TAU * float(i) / 12.0
			VillageUtil.box(root, Vector3(1.4, 0.8, 0.7), Vector3(cos(a2) * (r * 0.72), 0.5, sin(a2) * (r * 0.72)), Color(0.20, 0.42, 0.24), false, Vector3(0.0, -rad_to_deg(a2), 0.0))

func _garden_tree(p: Vector2, sc: float) -> void:
	var body := StaticBody3D.new()
	body.name = "GardenTree"
	body.position = Vector3(p.x, ground_y, p.y)
	add_child(body)
	var leaf: Color = LEAF_COLORS[tree_count % LEAF_COLORS.size()]
	# slim cypress-like ornamental tree
	VillageUtil.cyl(body, 0.24 * sc, 2.6 * sc, Vector3(0.0, 1.3 * sc, 0.0), Color(0.36, 0.25, 0.16), true, Vector3.ZERO, 0.14 * sc, 0.0, 7)
	VillageUtil.cyl(body, 1.45 * sc, 3.2 * sc, Vector3(0.0, 3.9 * sc, 0.0), leaf, false, Vector3.ZERO, 0.25 * sc, 0.0, 8)
	VillageUtil.cyl(body, 1.05 * sc, 2.4 * sc, Vector3(0.0, 5.9 * sc, 0.0), leaf.lightened(0.08), false, Vector3.ZERO, 0.05 * sc, 0.0, 8)
	tree_count += 1

# ============================ street lamps and props ========================

func _build_lamps() -> void:
	var root := Node3D.new()
	root.name = "StreetLamps"
	add_child(root)
	for l in plan["lamps"]:
		var p: Vector2 = l["pos"]
		var n := Node3D.new()
		n.name = "Lamp"
		n.position = Vector3(p.x, ground_y, p.y)
		n.rotation.y = deg_to_rad(float(l["yaw"]))
		root.add_child(n)
		# stone foot, dark iron post, curved arm, warm glowing lantern and cap
		VillageUtil.cyl(n, 0.36, 0.45, Vector3(0.0, 0.22, 0.0), CityLayout.STONE_DARK, false, Vector3.ZERO, 0.28, 0.0, 8)
		VillageUtil.cyl(n, 0.11, 4.0, Vector3(0.0, 2.4, 0.0), Color(0.18, 0.19, 0.22), false, Vector3.ZERO, 0.08, 0.0, 8)
		VillageUtil.box(n, Vector3(0.1, 0.1, 0.85), Vector3(0.0, 4.35, 0.36), Color(0.18, 0.19, 0.22))
		VillageUtil.box(n, Vector3(0.36, 0.5, 0.36), Vector3(0.0, 4.1, 0.72), LAMP_GLOW, false, Vector3.ZERO, 2.4)
		VillageUtil.box(n, Vector3(0.48, 0.08, 0.48), Vector3(0.0, 4.4, 0.72), ROYAL_GOLD)
		VillageUtil.box(n, Vector3(0.42, 0.1, 0.42), Vector3(0.0, 3.82, 0.72), Color(0.18, 0.19, 0.22))
		VillageUtil.box(n, Vector3(0.24, 0.24, 0.24), Vector3(0.0, 4.55, 0.72), ROYAL_GOLD, false, Vector3(0.0, 0.0, 45.0))
		lamps.append(n)

func _build_small_props() -> void:
	var root := Node3D.new()
	root.name = "CityProps"
	add_child(root)
	for b in plan["benches"]:
		var p: Vector2 = b["pos"]
		var bench := BENCH_SCENE.instantiate() as Node3D
		bench.position = Vector3(p.x, ground_y, p.y)
		bench.rotation.y = deg_to_rad(float(b["yaw"]))
		root.add_child(bench)
	# carts near the market square (outside the stall ring)
	var carts := [
		{"pos": CityLayout.MARKET_CENTER + Vector2(-19.0, 10.5), "yaw": 30.0},
		{"pos": CityLayout.MARKET_CENTER + Vector2(17.5, -13.5), "yaw": 115.0},
		{"pos": Vector2(-14.0, 96.0), "yaw": 75.0},
		{"pos": Vector2(44.0, 126.0), "yaw": 20.0},
	]
	for c in carts:
		var pos: Vector2 = c["pos"]
		var cart := CART_SCENE.instantiate() as Node3D
		cart.position = Vector3(pos.x, ground_y, pos.y)
		cart.rotation.y = deg_to_rad(float(c["yaw"]))
		root.add_child(cart)
	# barrels and crates around the shops and workshops
	var barrels := [
		Vector2(166.0, -22.5), Vector2(172.0, -24.0), Vector2(164.0, 22.5),
		Vector2(36.0 - 7.5, 150.0 + 2.0), Vector2(66.0 - 7.5, 138.0 - 2.0),
		Vector2(66.0 + 7.5, 168.0 + 1.5), Vector2(12.5, 174.0), Vector2(-12.5, 174.0),
		Vector2(-12.5, -174.0), Vector2(12.5, -174.0),
	]
	for i in barrels.size():
		var pos: Vector2 = barrels[i]
		var barrel := BARREL_SCENE.instantiate() as Node3D
		barrel.position = Vector3(pos.x, ground_y, pos.y)
		barrel.rotation.y = float((i * 53) % 360)
		root.add_child(barrel)
	# street sign posts near the four gates and the market square
	_signpost(root, Vector2(0.0, 191.0), "Aurelia  |  North Gate")
	_signpost(root, Vector2(0.0, -191.0), "Aurelia  |  South Gate")
	_signpost(root, Vector2(-191.0, 0.0), "Aurelia  |  East Gate")
	_signpost(root, Vector2(191.0, 0.0), "Aurelia  |  West Gate")
	_signpost(root, Vector2(130.5, -8.0), "Market Square  |  Royal Castle")

func _signpost(parent: Node3D, p: Vector2, text: String) -> void:
	var n := Node3D.new()
	n.name = "Signpost"
	n.position = Vector3(p.x, ground_y, p.y)
	n.rotation.y = rad_to_deg(atan2(-p.x, -p.y))
	parent.add_child(n)
	VillageUtil.cyl(n, 0.12, 2.9, Vector3(0.0, 1.45, 0.0), CityLayout.STONE_DARK, false, Vector3.ZERO, 0.09, 0.0, 6)
	VillageUtil.box(n, Vector3(2.4, 0.62, 0.12), Vector3(0.0, 2.55, 0.1), Color(0.46, 0.32, 0.20))
	VillageUtil.box(n, Vector3(2.2, 0.46, 0.04), Vector3(0.0, 2.55, 0.18), Color(0.90, 0.82, 0.62))
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 40
	lbl.pixel_size = 0.0032
	lbl.modulate = Color(0.20, 0.13, 0.07)
	lbl.outline_size = 0
	lbl.position = Vector3(0.0, 2.55, 0.21)
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	n.add_child(lbl)

# ============================ markers ========================================

func _record_markers() -> void:
	for b in buildings:
		markers["house_" + b.building_id + "_door"] = b.door_outside()
		markers["house_" + b.building_id + "_inside"] = b.inside_center()
	for r in stall_records:
		markers[str(r["id"])] = Vector3(r["customer"].x, ground_y, r["customer"].y)
	for n in CityLayout.road_nodes():
		var np: Vector2 = n["pos"]
		markers[str(n["name"])] = Vector3(np.x, ground_y, np.y)
	markers["spawn_city_ring"] = Vector3(0.0, ground_y, 120.0)
	# collect the path-graph anchor names: every marker that is a walkable ground spot
	nav_names = PackedStringArray()
	for key in markers.keys():
		if str(key).ends_with("_door_hinge"):
			continue
		nav_names.append(str(key))
