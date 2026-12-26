extends SceneTree
# Headless foundation test for the Isekai MMO prototype (milestone 1).
# Run:  godot --headless --path . --script res://tests/test_foundation.gd
# Exit code 0 = all checks passed, 1 = some check failed.

var passed := 0
var failed := 0
var game: Node
var player: Player
var world: World
var rig: CameraRig
var pin: PlayerInput

func _initialize() -> void:
	await run()

func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

func near(actual: float, expected: float, tol: float, label: String) -> void:
	check(absf(actual - expected) <= tol, "%s (got %.3f, want %.3f +/- %.3f)" % [label, actual, expected, tol])

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func proc_frames(n: int) -> void:
	for i in n:
		await process_frame

func run() -> void:
	var packed: PackedScene = load("res://main.tscn")
	check(packed != null, "main.tscn loads")
	if packed == null:
		finish()
		return
	game = packed.instantiate()
	root.add_child(game)
	await proc_frames(2)

	player = game.get_node("Player") as Player
	world = game.get_node("World") as World
	rig = game.get_node("Player/CameraRig") as CameraRig
	pin = game.get_node("PlayerInput") as PlayerInput
	check(player != null and world != null and rig != null and pin != null, "main scene nodes exist")

	# anime avatar from Another World loads and finds its idle / walk / run clips
	var avatar := player.get_node_or_null("Avatar") as PlayerAvatar
	var mazat: MazatCharacter = null
	if avatar != null and avatar.get_child_count() > 0:
		mazat = avatar.get_child(0) as MazatCharacter
	check(mazat != null and mazat._skeleton != null, "anime avatar loads with its skeleton")
	check(mazat != null and mazat._clip_ok and mazat._clip_names.size() >= 19, "avatar finds the idle/walk/run clips")

	# ---------- A. world / scene ----------
	check(world.terrain != null and world.terrain.get_node_or_null("Mesh") != null, "terrain mesh exists")
	check(world.terrain.get_node_or_null("Shape") != null, "terrain collision shape exists")
	check(world.water != null and world.water.position.y == World.WATER_LEVEL, "water plane at sea level")
	check(world.sun != null and world.sun.shadow_enabled, "sun light with shadows")
	var env: Environment = world.world_environment.environment if world.world_environment != null else null
	check(env != null and env.background_mode == Environment.BG_SKY and env.sky != null and env.sky.sky_material != null, "environment with sky")
	var cam := root.get_camera_3d()
	check(cam != null and cam.current, "a current 3D camera exists")
	var cam_ok := world.terrain.height_at(120.0, 120.0) < world.terrain.sea_level \
		and world.terrain.height_at(-120.0, -100.0) < world.terrain.sea_level
	check(cam_ok, "island edges are under water")

	# terrain shape: dry land and water both exist, heights are sane
	var dry := 0
	var wet := 0
	var hmin := 1e9
	var hmax := -1e9
	for iz in 33:
		for ix in 33:
			var x := -128.0 + ix * 8.0
			var z := -128.0 + iz * 8.0
			var h := world.terrain.height_at(x, z)
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
			if h > world.terrain.sea_level + 0.5:
				dry += 1
			else:
				wet += 1
	check(dry > 100 and wet > 100, "map has land and sea (dry=%d wet=%d)" % [dry, wet])
	check(hmin > -20.0 and hmax < 45.0, "height range sane (min %.1f max %.1f)" % [hmin, hmax])

	# props exist, sit on the ground, and stay off the spawn pad
	var trees := 0
	var rocks := 0
	var props_ok := true
	var pad_clear := true
	for child in world.props.get_children():
		var p := child as Node3D
		if p == null:
			continue
		if p.name.begins_with("Tree"):
			trees += 1
		elif p.name.begins_with("Rock"):
			rocks += 1
		var gh := world.ground_height(p.position.x, p.position.z)
		if absf(p.position.y - gh) > 0.05:
			props_ok = false
		if p.position.distance_to(world.get_spawn_position()) < 15.5:
			pad_clear = false
	check(trees >= 50 and rocks >= 30, "trees and rocks placed (trees=%d rocks=%d)" % [trees, rocks])
	check(props_ok, "every prop sits on the terrain height")
	check(pad_clear, "no prop inside the spawn clearing")

	# collision matches the visible terrain: ray from above hits at the ground height
	await frames(5)
	var space := root.find_world_3d().direct_space_state
	var ray_ok := true
	for pt in [Vector2(0, 0), Vector2(18, -14), Vector2(-22, 20), Vector2(30, 26)]:
		var expected := world.ground_height(pt.x, pt.y)
		var q := PhysicsRayQueryParameters3D.create(Vector3(pt.x, 80.0, pt.y), Vector3(pt.x, -30.0, pt.y))
		var hit := space.intersect_ray(q)
		if hit.is_empty() or absf(float(hit["position"].y) - expected) > 1.0:
			ray_ok = false
			print("  ray mismatch at ", pt, " expected ", expected, " got ", hit.get("position", "no hit"))
	check(ray_ok, "terrain collision matches the ground height (raycast)")

	# ---------- B. player / camera ----------
	var spawn := world.get_spawn_position()
	check(spawn.y > world.terrain.sea_level + 1.0, "spawn point is dry land")
	await frames(100)
	check(player.is_on_floor(), "player lands on the terrain after spawn")
	near(player.global_position.y, world.ground_height(player.global_position.x, player.global_position.z), 0.35, "player rests on the ground")
	near(Vector3(player.global_position.x, 0, player.global_position.z).distance_to(Vector3(spawn.x, 0, spawn.z)), 0.0, 0.05, "player does not slide while idle")

	cam = root.get_camera_3d()
	check(cam != null, "camera still current after physics")
	if cam != null:
		var rel := cam.global_position - player.global_position
		check(rel.z > 1.5 and rel.y > 0.5, "camera sits behind and above the player (rel=%s)" % [rel])
		check(rel.length() > 2.0 and rel.length() < 8.0, "camera distance sane (%.2f m)" % [rel.length()])

	# walk forward
	var p0 := player.global_position
	Input.action_press("move_forward")
	await frames(60)
	var walk_state := player.state
	var walk_speed := player.horizontal_speed
	var p1 := player.global_position
	Input.action_release("move_forward")
	check(walk_state == &"walk", "walking state while moving (got %s)" % [walk_state])
	near(walk_speed, player.walk_speed, 0.25, "walk speed matches walk_speed")
	var d1 := p1 - p0
	check(d1.z < -1.5 and absf(d1.x) < 0.3, "W moves forward away from the camera (moved %s)" % [d1])
	near(d1.length(), player.walk_speed * 1.0, 0.5, "walk covers about walk_speed * 1 s")
	await frames(40)
	near(player.horizontal_speed, 0.0, 0.05, "player stops after keys are released")
	check(player.state == &"idle", "idle state after stop (got %s)" % [player.state])

	# run
	p0 = player.global_position
	Input.action_press("move_forward")
	Input.action_press("run")
	await frames(90)
	var run_state := player.state
	var run_speed := player.horizontal_speed
	Input.action_release("move_forward")
	Input.action_release("run")
	check(run_state == &"run", "running state while Shift is held (got %s)" % [run_state])
	near(run_speed, player.run_speed, 0.35, "run speed matches run_speed")
	await frames(50)
	check(player.state == &"idle" and player.horizontal_speed < 0.05, "player stops after running")

	# jump (through the real input path: action event -> PlayerInput -> Player)
	check(player.is_on_floor(), "player on floor before jump")
	var y0 := player.global_position.y
	var jev := InputEventAction.new()
	jev.action = "jump"
	jev.pressed = true
	root.push_input(jev, true)
	var peak := y0
	var saw_air := false
	for i in 70:
		await physics_frame
		peak = maxf(peak, player.global_position.y)
		if player.state == &"air":
			saw_air = true
	check(saw_air, "jump leaves the floor")
	check(peak - y0 > 1.0 and peak - y0 < 2.0, "jump height is about jump_height (%.2f m)" % (peak - y0))
	check(player.is_on_floor(), "player lands after the jump")
	near(player.global_position.y, world.ground_height(player.global_position.x, player.global_position.z), 0.35, "landed back on the ground")
	check(player.state == &"idle", "idle after landing")

	# camera look and movement relative to the camera
	pin.add_look(Vector2(100.0, 0.0))
	await proc_frames(3)
	near(rig.yaw, -100.0 * rig.look_sensitivity, 0.01, "mouse look turns the camera yaw")
	p0 = player.global_position
	Input.action_press("move_forward")
	await frames(50)
	Input.action_release("move_forward")
	var d2 := player.global_position - p0
	var flat := Vector3(d2.x, 0.0, d2.z)
	var want := Vector3(-sin(rig.yaw), 0.0, -cos(rig.yaw))
	check(flat.length() > 0.5 and flat.normalized().dot(want) > 0.95, "movement follows the camera direction")
	await frames(40)
	# zoom
	var before_dist := rig.distance
	var pin_zoom := pin.consume_zoom()	# clear anything buffered
	pin_zoom += 0.0
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_WHEEL_UP
	mb.pressed = true
	root.push_input(mb, true)
	await proc_frames(3)
	check(rig.distance < before_dist, "mouse wheel zooms the camera in")
	# pitch clamp
	pin.add_look(Vector2(0.0, -5000.0))
	await proc_frames(3)
	near(rig.pitch, rig.max_pitch, 0.001, "camera pitch stops at max_pitch")

	# ---------- C. touch controls (standalone, through the real input path) ----------
	var tc := TouchControls.new()
	root.add_child(tc)
	tc.position = Vector2.ZERO
	tc.size = Vector2(1280, 720)
	await proc_frames(2)
	# GDScript lambdas copy captured values, so the counters live in a Dictionary.
	var got := {"jumps": 0, "look": Vector2.ZERO}
	tc.look.connect(func(d: Vector2) -> void: got["look"] += d)
	tc.jump.connect(func() -> void: got["jumps"] += 1)
	var home := tc.stick_home()
	var r := tc.stick_radius()

	var t := InputEventScreenTouch.new()
	t.index = 7
	t.position = home
	t.pressed = true
	root.push_input(t, true)
	var dr := InputEventScreenDrag.new()
	dr.index = 7
	dr.position = home + Vector2(r * 0.8, 0.0)
	dr.relative = Vector2(r * 0.8, 0.0)
	root.push_input(dr, true)
	near(tc.move.x, 0.8, 0.06, "stick drag right gives move.x = 0.8")
	near(tc.move.y, 0.0, 0.06, "stick drag right keeps move.y = 0")
	var t_up := InputEventScreenTouch.new()
	t_up.index = 7
	t_up.position = dr.position
	t_up.pressed = false
	root.push_input(t_up, true)
	check(tc.move == Vector2.ZERO, "releasing the stick stops movement")

	# second finger drags to look while the stick is held: they must not interfere
	var t2 := InputEventScreenTouch.new()
	t2.index = 11
	t2.position = home
	t2.pressed = true
	root.push_input(t2, true)
	var t3 := InputEventScreenTouch.new()
	t3.index = 8
	t3.position = Vector2(640.0, 300.0)
	t3.pressed = true
	root.push_input(t3, true)
	var dr3 := InputEventScreenDrag.new()
	dr3.index = 8
	dr3.position = Vector2(660.0, 312.0)
	dr3.relative = Vector2(20.0, 12.0)
	root.push_input(dr3, true)
	near(got["look"].x, 20.0, 0.01, "a second finger drags the camera (look.x = 20)")
	near(got["look"].y, 12.0, 0.01, "a second finger drags the camera (look.y = 12)")
	check(tc.move == Vector2.ZERO, "look finger does not move the stick")
	# a stray finger on the stick area must not steal the held stick
	var t4 := InputEventScreenTouch.new()
	t4.index = 12
	t4.position = home
	t4.pressed = true
	root.push_input(t4, true)
	check(tc.move == Vector2.ZERO, "a second finger on the stick area does not grab the stick")
	t4.pressed = false
	root.push_input(t4, true)

	# jump button
	var tj := InputEventScreenTouch.new()
	tj.index = 9
	tj.position = tc.jump_center()
	tj.pressed = true
	root.push_input(tj, true)
	check(got["jumps"] == 1, "JUMP button emits jump once")
	tj.pressed = false
	root.push_input(tj, true)

	# run button toggles
	var tr := InputEventScreenTouch.new()
	tr.index = 10
	tr.position = tc.run_center()
	tr.pressed = true
	root.push_input(tr, true)
	tr.pressed = false
	root.push_input(tr, true)
	check(tc.run_toggled, "RUN button turns running on")
	tr.pressed = true
	root.push_input(tr, true)
	tr.pressed = false
	root.push_input(tr, true)
	check(not tc.run_toggled, "RUN button turns running off again")

	root.remove_child(tc)
	tc.free()
	finish()

func finish() -> void:
	player = null
	world = null
	rig = null
	pin = null
	if is_instance_valid(game):
		root.remove_child(game)
		game.queue_free()
	await proc_frames(2)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
