extends SceneTree
# Dev tool: renders screenshots of the world with the real game scene into docs/screenshots/.
# Run on a real display or under Xvfb + software Vulkan (llvmpipe):
#   godot --path . --rendering-method mobile --script res://tools/capture_view.gd -- [shot names...]
# Without names it takes every shot. This tool is NOT part of the game or the tests.

const OUT_DIR := "res://docs/screenshots/"

var game: Node
var world: World
var player: Player
var cam: Camera3D
var rig: Node

func _initialize() -> void:
	await run()

func wait_frames(n: int) -> void:
	for i in n:
		await process_frame

func run() -> void:
	var wanted: Array = []
	for a in OS.get_cmdline_user_args():
		if not str(a).begins_with("--"):
			wanted.append(str(a))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var t0 := Time.get_ticks_msec()
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await wait_frames(3)
	world = game.get_node("World") as World
	player = game.get_node("Player") as Player
	rig = game.get_node("Player/CameraRig")
	print("world built in ", Time.get_ticks_msec() - t0, " ms")
	# Clean scenery shots: no HUD.
	(game.get_node("UI/Hint") as CanvasItem).visible = false
	(game.get_node("UI/TouchControls") as CanvasItem).visible = false
	cam = Camera3D.new()
	cam.name = "CaptureCam"
	cam.fov = 62.0
	cam.near = 0.08
	game.add_child(cam)
	cam.current = true
	# The real settings menu is shown only in the "settings" shot.
	var sm: SettingsMenu = game.get_node("UI/SettingsMenu") as SettingsMenu
	sm.visible = false

	var shots := _shots()
	for s in shots:
		var shot_name: String = s["name"]
		if not wanted.is_empty() and not (shot_name in wanted):
			continue
		await _take(s)
	print("capture done in ", Time.get_ticks_msec() - t0, " ms")
	quit(0)

func _shots() -> Array:
	var list: Array = []
	# 1. Village spawn view (the existing village, kept intact).
	var vs := world.get_spawn_position()
	list.append({"name": "01_village_spawn", "pos": Vector3(vs.x, vs.y + 2.6, vs.z + 7.0), "target": Vector3(vs.x - 6.0, vs.y + 2.2, vs.z - 16.0), "far": 360.0, "show_player": true})
	# 2. Open meadow near the East Field (grass, flowers, trees, sky).
	list.append({"name": "02_meadow", "pos": Vector3(310.0, 0.0, 262.0), "target": Vector3(440.0, 0.0, 180.0), "far": 460.0, "ground": true, "eye": 1.7})
	# 3. Great Forest edge (dense trees, forest floor cover).
	list.append({"name": "03_forest_edge", "pos": Vector3(560.0, 0.0, 1050.0), "target": Vector3(830.0, 0.0, 1190.0), "far": 420.0, "ground": true, "eye": 1.7})
	# 4. Inside the Great Forest (bushes, ferns, mushrooms, huge trees).
	list.append({"name": "04_forest_inside", "pos": Vector3(880.0, 0.0, 1120.0), "target": Vector3(1060.0, 0.0, 1230.0), "far": 340.0, "ground": true, "eye": 1.7})
	# 5. River bank (stream water, banks, trees) near the South River.
	var rs := _stream_view("stream_south", 0.42, 11.0, 24.0)
	if not rs.is_empty():
		list.append({"name": "05_river", "far": 320.0, "ground": true, "eye": 1.7, "pos": rs["pos"], "target": rs["target"]})
	# 6. Cliff coast / sea view on the east shore.
	var cs := _coast_view(Vector2(1.0, 0.15))
	list.append({"name": "06_coast", "far": 500.0, "ground": true, "eye": 2.2, "pos": cs["pos"], "target": cs["target"]})
	# 7. High mountain view toward the north.
	var ms := _highest_view()
	list.append({"name": "07_mountain_view", "far": 600.0, "ground": true, "eye": 2.0, "pos": ms["pos"], "target": ms["target"]})
	# 8. A big rock formation (if one is near).
	var rk := _formation_view()
	if not rk.is_empty():
		list.append({"name": "08_rocks", "far": 300.0, "ground": true, "eye": 1.7, "pos": rk["pos"], "target": rk["target"]})
	# 9. Aerial overview of the island (no fog hiding the shape).
	list.append({"name": "09_overview", "pos": Vector3(-1400.0, 620.0, 1500.0), "target": Vector3(500.0, 0.0, 0.0), "far": 6000.0, "ground": false, "fog": false})
	# 10. Settings panel with the new Distant Tree LOD setting.
	list.append({"name": "10_settings", "pos": Vector3(310.0, 0.0, 262.0), "target": Vector3(440.0, 0.0, 180.0), "far": 460.0, "ground": true, "eye": 1.7, "settings": true})
	return list

func _stream_view(stream_id: String, frac: float, side_dist: float, ahead: float) -> Dictionary:
	for s in world.terrain.stream_samples:
		if s["id"] != stream_id:
			continue
		var sm: PackedVector3Array = s["samples"]
		var i := clampi(int(sm.size() * frac), 1, sm.size() - 2)
		var p := sm[i]
		var a := sm[maxi(i - 1, 0)]
		var b := sm[mini(i + 1, sm.size() - 1)]
		var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
		var side := Vector2(-dir.y, dir.x)
		var pos2 := Vector2(p.x, p.z) + side * side_dist
		# make sure the standing spot is dry ground; try the other side then closer.
		for k in 8:
			var test := Vector2(p.x, p.z) + side * (side_dist - k * 1.5) * (1.0 if k % 2 == 0 else -1.0)
			if world.terrain.height_at(test.x, test.y) > world.terrain.sea_level + 1.5 and world.terrain.stream_distance(test.x, test.y) > 8.0:
				pos2 = test
				break
		var pos := Vector3(pos2.x, world.terrain.height_at(pos2.x, pos2.y), pos2.y)
		var tgt2 := Vector2(p.x, p.z) + dir * ahead + side * 2.0
		var tgt := Vector3(tgt2.x, world.terrain.height_at(tgt2.x, tgt2.y) - 1.0, tgt2.y)
		return {"pos": pos, "target": tgt}
	return {}

func _coast_view(dir: Vector2) -> Dictionary:
	var d := dir.normalized()
	var r := 1200.0
	while r < 3100.0:
		var p := d * r
		if world.terrain.height_at(p.x, p.y) < world.terrain.sea_level - 0.5:
			break
		r += 8.0
	var back := d * (r - 34.0)
	var pos := Vector3(back.x, world.terrain.height_at(back.x, back.y), back.y)
	var see := d * (r + 250.0)
	return {"pos": pos, "target": Vector3(see.x, -6.0, see.y)}

func _highest_view() -> Dictionary:
	var best := Vector3.ZERO
	var best_h := -1e9
	for iz in 41:
		for ix in 41:
			var x := -2000.0 + ix * 100.0
			var z := -2000.0 + iz * 100.0
			var h := world.terrain.height_at(x, z)
			if h > best_h:
				best_h = h
				best = Vector3(x, h, z)
	var pos := Vector3(best.x, world.terrain.height_at(best.x, best.z), best.z)
	return {"pos": pos, "target": Vector3(0.0, best_h * 0.45, 0.0)}

func _formation_view() -> Dictionary:
	var best: RockObject = null
	var best_s := 2.5
	for r in world.env_objects.rocks:
		if r.model_index < 3 and r.size_scale > best_s:
			best_s = r.size_scale
			best = r
	if best == null:
		return {}
	var p := best.global_position
	var off := Vector2(13.0, 9.0)
	var pos2 := Vector2(p.x, p.z) + off
	var pos := Vector3(pos2.x, world.terrain.height_at(pos2.x, pos2.y), pos2.y)
	return {"pos": pos, "target": Vector3(p.x, p.y + best.size_scale * 0.8, p.z)}

func _take(s: Dictionary) -> void:
	var pos: Vector3 = s["pos"]
	if bool(s.get("ground", false)):
		pos.y = world.terrain.height_at(pos.x, pos.z) + float(s.get("eye", 1.7))
	var tgt: Vector3 = s["target"]
	if bool(s.get("ground", false)):
		tgt.y = world.terrain.height_at(tgt.x, tgt.z) + 1.2
	player.global_position = Vector3(pos.x, world.terrain.height_at(pos.x, pos.z) + 0.1, pos.z)
	player.visible = bool(s.get("show_player", false))
	cam.global_position = pos
	cam.look_at(tgt, Vector3.UP)
	cam.far = float(s.get("far", 360.0))
	cam.current = true
	var env := world.world_environment.environment
	var fog_was := env.fog_enabled
	if s.has("fog") and not bool(s["fog"]):
		env.fog_enabled = false
		env.fog_density = 0.0
	# Build every nearby grass / cover tile at once for the screenshot.
	var grass_saved := world.grass.max_tiles_per_update
	var cover_saved := world.ground_cover.max_tiles_per_update
	world.grass.max_tiles_per_update = 999
	world.ground_cover.max_tiles_per_update = 999
	world.grass.refresh()
	world.ground_cover.refresh()
	world.grass.refresh()
	world.ground_cover.refresh()
	# Show the settings panel only where asked.
	var sm: SettingsMenu = game.get_node("UI/SettingsMenu") as SettingsMenu
	sm.visible = bool(s.get("settings", false))
	if sm.visible:
		sm.set_open(true)
		cam.current = true
	else:
		sm.set_open(false)
		sm.visible = false
	await wait_frames(3)
	cam.current = true
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := OUT_DIR + str(s["name"]) + ".png"
	var err := img.save_png(ProjectSettings.globalize_path(path))
	print("shot ", s["name"], " -> ", path, " err=", err)
	# restore
	env.fog_enabled = fog_was
	if fog_was:
		env.fog_density = 0.6
	world.grass.max_tiles_per_update = grass_saved
	world.ground_cover.max_tiles_per_update = cover_saved
