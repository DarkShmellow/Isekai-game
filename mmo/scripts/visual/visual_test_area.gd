extends Node3D
# VISUAL QUALITY TEST AREA (World Visual Overhaul 001) - dev scene, not part of the game.
# A small representative patch built with the SAME systems, materials and assets as the
# real world, used to check that everything works together as one style:
#   - several tree species (broadleaf, pine, ancient twisted, extra twisted models, 3 tints)
#   - dense curved-blade anime grass (GrassField), flowers, ferns, bushes, mushrooms (GroundCover)
#   - rock formations, boulders and flat stones (RockObject) with convex hull collision
#   - a sculpted hill with exposed rock, grass -> dirt -> rock -> sand transitions
#   - a stream and a pond (WorldWater depth-based anime water)
#   - the real sky shader, warm sun, cool fill light and graded environment
# It uses a tiny hand-made ground height function instead of the 6.4 km Terrain, but the
# ground mesh, vertex colours and ShaderMaterial are the same as the real world.

const AREA_HALF := 70.0
const CELL := 1.4

const LUSH := Color(0.23, 0.55, 0.18)
const MEADOW := Color(0.42, 0.66, 0.22)
const DRY := Color(0.66, 0.70, 0.31)
const FOREST := Color(0.18, 0.36, 0.15)
const SOIL := Color(0.52, 0.39, 0.25)
const ROCK := Color(0.57, 0.55, 0.54)
const SAND := Color(0.86, 0.80, 0.61)
const DIRT := Color(0.58, 0.47, 0.32)

const STREAM_PTS := [Vector2(-40.0, -34.0), Vector2(-30.0, -20.0), Vector2(-24.0, -8.0), Vector2(-22.0, 4.0), Vector2(-18.0, 12.0)]
const PATH_PTS := [Vector2(4.0, 46.0), Vector2(2.0, 30.0), Vector2(5.0, 18.0), Vector2(2.0, 7.0), Vector2(-2.0, 0.0)]
const POND_CENTER := Vector2(-16.0, 20.0)
const HILL_CENTER := Vector2(15.0, -18.0)
const FOREST_CENTER := Vector2(-25.0, -10.0)

const TREE_SPOTS := [
	{"p": Vector2(-28.0, -11.0), "model": 10, "tint": 2, "s": 0.92},
	{"p": Vector2(-22.0, -17.0), "model": 12, "tint": 0, "s": 0.80},
	{"p": Vector2(-18.0, -8.0), "model": 0, "tint": 0, "s": 1.18},
	{"p": Vector2(-32.0, -18.0), "model": 1, "tint": 1, "s": 1.22},
	{"p": Vector2(-14.0, -15.0), "model": 3, "tint": 2, "s": 1.05},
	{"p": Vector2(-27.0, -3.0), "model": 6, "tint": 0, "s": 1.15},
	{"p": Vector2(-8.0, -22.0), "model": 2, "tint": 1, "s": 1.10},
	{"p": Vector2(-34.0, 2.0), "model": 4, "tint": 0, "s": 1.00},
	{"p": Vector2(25.0, -2.0), "model": 5, "tint": 2, "s": 1.20},
	{"p": Vector2(-2.0, -7.0), "model": 13, "tint": 2, "s": 0.72},
	{"p": Vector2(31.0, 12.0), "model": 8, "tint": 1, "s": 1.10},
	{"p": Vector2(-10.0, -28.0), "model": 14, "tint": 0, "s": 0.78},
]

const ROCK_SPOTS := [
	{"p": Vector2(6.0, -2.0), "model": 0, "s": 2.4, "tint": 0},
	{"p": Vector2(11.5, -5.0), "model": 2, "s": 1.4, "tint": 1},
	{"p": Vector2(17.0, -9.0), "model": 1, "s": 1.8, "tint": 3},
	{"p": Vector2(-4.0, 9.0), "model": 0, "s": 1.1, "tint": 2},
	{"p": Vector2(21.0, 5.0), "model": 3, "s": 1.7, "tint": 0},
	{"p": Vector2(-10.0, 2.0), "model": 2, "s": 0.9, "tint": 0},
	{"p": Vector2(4.0, 16.0), "model": 4, "s": 1.4, "tint": 1},
	{"p": Vector2(14.0, -3.0), "model": 0, "s": 0.8, "tint": 1},
	{"p": Vector2(-6.0, 24.0), "model": 1, "s": 0.7, "tint": 2},
]

var ground: TestGround
var grass: GrassField
var cover: GroundCover
var water: MeshInstance3D
var tree_root: Node3D
var rock_root: Node3D
var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var cam: Camera3D
var close_cam: Camera3D


class TestGround extends RefCounted:
	var sea_level := 0.0
	var stream_pts := PackedVector2Array()
	var path_pts := PackedVector2Array()

	func height_at(x: float, z: float) -> float:
		var h := 2.0 + sin(x * 0.09) * 0.5 + cos(z * 0.075) * 0.45 + sin((x + z) * 0.05) * 0.4
		# Small mountain / hill with an exposed rock face.
		var d := Vector2(x - 15.0, z + 18.0).length()
		var m := clampf(1.0 - d / 23.0, 0.0, 1.0)
		var m2 := m * m * (3.0 - 2.0 * m)
		# Rounded hill with sculpted shoulders, ridges and rock ledges instead of a plain cone.
		var ridge := sin(x * 0.26 + z * 0.17) * 1.7 + sin(z * 0.41 - x * 0.13 + 1.2) * 0.9
		h += m2 * 18.0 + m * ridge * (0.35 + 0.65 * m) + m * 1.5 * sin(x * 0.45) * cos(z * 0.35)
		# Low forest knoll.
		var fd := Vector2(x + 25.0, z + 10.0).length()
		h += (1.0 - smoothstep(0.0, 19.0, fd)) * 1.7
		# Pond basin.
		var pd := Vector2(x + 16.0, z - 20.0).length()
		var pw := 1.0 - smoothstep(9.0, 16.5, pd)
		h = lerpf(h, -1.9, pw)
		# Stream channel winding down to the pond.
		var sd := _poly_dist(Vector2(x, z), stream_pts)
		var sw := 1.0 - smoothstep(2.0, 6.8, sd)
		var bed := -0.45 - (1.0 - smoothstep(0.0, 2.2, sd)) * 0.35
		h = lerpf(h, minf(h, bed), sw * 0.95)
		# Dirt path: slightly worn-in.
		var dd := _poly_dist(Vector2(x, z), path_pts)
		var dw := 1.0 - smoothstep(1.2, 3.6, dd)
		h -= dw * 0.08
		return h

	func slope_at(x: float, z: float) -> float:
		var dx := height_at(x + 0.6, z) - height_at(x - 0.6, z)
		var dz := height_at(x, z + 0.6) - height_at(x, z - 0.6)
		return Vector2(dx, dz).length() / 1.2

	func stream_distance(x: float, z: float) -> float:
		return _poly_dist(Vector2(x, z), stream_pts)

	func dirt_at(x: float, z: float) -> float:
		return 1.0 - smoothstep(1.2, 3.4, _poly_dist(Vector2(x, z), path_pts))

	func forest_amount(x: float, z: float) -> float:
		return 1.0 - smoothstep(11.0, 20.0, Vector2(x + 25.0, z + 10.0).length())

	func ground_color(x: float, z: float, h: float, _normal_y: float) -> Color:
		var sl := slope_at(x, z)
		var drift := sin(x * 0.11 + z * 0.07) * 0.5 + 0.5
		var c := LUSH.lerp(MEADOW, 0.3 + 0.45 * drift)
		c = c.lerp(DRY, smoothstep(8.0, 20.0, h) * 0.8)
		c = c.lerp(FOREST, forest_amount(x, z) * 0.72)
		# Exposed rock on steep ground, bare patches and the hill brow.
		var patch := 0.5 + 0.5 * sin(x * 0.33 + 1.3) * cos(z * 0.29 - 0.7)
		c = c.lerp(SOIL, smoothstep(0.62, 0.9, patch) * 0.45)
		c = c.lerp(ROCK, clampf(smoothstep(0.62, 1.05, sl) + smoothstep(10.0, 15.0, h) * 0.55, 0.0, 1.0) * 0.95)
		c = c.lerp(SAND, 1.0 - smoothstep(0.15, 1.35, h))
		c = c.lerp(DIRT, dirt_at(x, z) * 0.95)
		return c

	func _poly_dist(p: Vector2, pts: PackedVector2Array) -> float:
		var best := 1e9
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			best = minf(best, p.distance_to(a + ab * t))
		return best


func _ready() -> void:
	ground = TestGround.new()
	ground.stream_pts = PackedVector2Array(STREAM_PTS)
	ground.path_pts = PackedVector2Array(PATH_PTS)
	var rig: Dictionary = AnimeStyle.build_sky_and_lights(self)
	sun = rig["sun"] as DirectionalLight3D
	world_environment = rig["world_environment"] as WorldEnvironment
	_build_ground_mesh()
	_build_water()
	_build_trees()
	_build_rocks()
	_build_grass_and_cover()
	_build_cameras()
	_build_title()


func _build_ground_mesh() -> void:
	var n := int(round(AREA_HALF * 2.0 / CELL)) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in n:
		var z := -AREA_HALF + iz * CELL
		for ix in n:
			var x := -AREA_HALF + ix * CELL
			var h := ground.height_at(x, z)
			var hl := ground.height_at(x - 0.7, z)
			var hr := ground.height_at(x + 0.7, z)
			var hu := ground.height_at(x, z - 0.7)
			var hd := ground.height_at(x, z + 0.7)
			var normal := Vector3(hl - hr, 1.4, hu - hd).normalized()
			st.set_normal(normal)
			st.set_color(ground.ground_color(x, z, h, normal.y))
			st.set_uv(Vector2(x, z) / 14.0)
			st.add_vertex(Vector3(x, h, z))
	for iz in n - 1:
		for ix in n - 1:
			var a := iz * n + ix
			var b := a + 1
			var c := a + n
			var d := c + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(b)
			st.add_index(d)
			st.add_index(c)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "TestGroundMesh"
	mi.mesh = mesh
	mi.material_override = AnimeStyle.terrain_material(load("res://Assets/terrain/ground_detail.png") as Texture2D)
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "TestGroundBody"
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)


func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(AREA_HALF * 2.0 + 60.0, AREA_HALF * 2.0 + 60.0)
	water = MeshInstance3D.new()
	water.name = "TestWater"
	water.mesh = plane
	water.position.y = ground.sea_level
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.material_override = AnimeStyle.water_material("sea_water", false, true)
	add_child(water)


func _build_trees() -> void:
	tree_root = Node3D.new()
	tree_root.name = "TestTrees"
	add_child(tree_root)
	var scene := load("res://scenes/vegetation/tree.tscn") as PackedScene
	for i in TREE_SPOTS.size():
		var sp: Dictionary = TREE_SPOTS[i]
		var p: Vector2 = sp["p"]
		var tree := scene.instantiate() as TreeObject
		tree.name = "TestTree_%d" % i
		tree.model_index = int(sp["model"])
		tree.variant = int(TreeObject.MODELS[tree.model_index]["kind"])
		tree.tint_index = int(sp["tint"])
		tree.size_scale = float(sp["s"])
		tree.position = Vector3(p.x, ground.height_at(p.x, p.y), p.y)
		tree.rotation.y = i * 1.37
		tree_root.add_child(tree)


func _build_rocks() -> void:
	rock_root = Node3D.new()
	rock_root.name = "TestRocks"
	add_child(rock_root)
	var scene := load("res://scenes/vegetation/rock.tscn") as PackedScene
	for i in ROCK_SPOTS.size():
		var sp: Dictionary = ROCK_SPOTS[i]
		var p: Vector2 = sp["p"]
		var rock := scene.instantiate() as RockObject
		rock.name = "TestRock_%d" % i
		rock.model_index = int(sp["model"])
		rock.tint_index = int(sp["tint"])
		rock.size_scale = float(sp["s"])
		rock.position = Vector3(p.x, ground.height_at(p.x, p.y) - 0.05 * float(sp["s"]), p.y)
		rock.rotation.y = i * 0.9
		rock_root.add_child(rock)


func _build_grass_and_cover() -> void:
	grass = GrassField.new()
	grass.name = "TestGrass"
	add_child(grass)
	grass.draw_distance = 32.0
	grass.build(ground)
	cover = GroundCover.new()
	cover.name = "TestCover"
	add_child(cover)
	cover.draw_distance = 38.0
	cover.build(ground, 4242)


func _build_cameras() -> void:
	cam = Camera3D.new()
	cam.name = "HeroCamera"
	cam.fov = 62.0
	cam.far = 320.0
	add_child(cam)
	cam.global_position = Vector3(7.0, ground.height_at(7.0, 30.0) + 2.0, 30.0)
	cam.look_at(Vector3(-3.0, ground.height_at(-3.0, -6.0) + 5.2, -6.0), Vector3.UP)
	cam.current = true
	close_cam = Camera3D.new()
	close_cam.name = "CloseCamera"
	close_cam.fov = 55.0
	close_cam.far = 200.0
	add_child(close_cam)
	close_cam.global_position = Vector3(-1.5, ground.height_at(-1.5, 13.0) + 1.35, 13.0)
	close_cam.look_at(Vector3(-8.0, ground.height_at(-8.0, 2.0) + 1.4, 2.0), Vector3.UP)
	# Build every nearby grass/cover tile right away for the static test view.
	grass.max_tiles_per_update = 999
	cover.max_tiles_per_update = 999
	grass.refresh()
	cover.refresh()
	grass.refresh()
	cover.refresh()


func _build_title() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TitleLayer"
	add_child(layer)
	var label := Label.new()
	label.text = "Visual Quality Test Area  -  World Visual Overhaul 001  (dev scene)"
	label.position = Vector2(18.0, 12.0)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(label)
