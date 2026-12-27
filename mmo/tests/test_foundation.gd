extends SceneTree
# Headless checks for the Isekai MMO prototype (milestone 1 + village prototype 001).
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

# Press the touch stick with a finger at stick_home + offset (offset in pixels).
func stick_push(tc: TouchControls, index: int, offset: Vector2) -> void:
	var home := tc.stick_home()
	var t := InputEventScreenTouch.new()
	t.index = index
	t.position = home
	t.pressed = true
	root.push_input(t, true)
	var dr := InputEventScreenDrag.new()
	dr.index = index
	dr.position = home + offset
	dr.relative = offset
	root.push_input(dr, true)

func stick_release(tc: TouchControls, index: int, offset: Vector2) -> void:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.position = tc.stick_home() + offset
	t.pressed = false
	root.push_input(t, true)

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
	var got := {"jumps": 0, "look": Vector2.ZERO, "interact": 0}
	tc.look.connect(func(d: Vector2) -> void: got["look"] += d)
	tc.jump.connect(func() -> void: got["jumps"] += 1)
	tc.interact.connect(func() -> void: got["interact"] += 1)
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
	# the finger that grabbed the stick at the center lets go again
	t2.pressed = false
	root.push_input(t2, true)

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

	# USE button (doors)
	var tu := InputEventScreenTouch.new()
	tu.index = 13
	tu.position = tc.interact_center()
	tu.pressed = true
	root.push_input(tu, true)
	check(got["interact"] == 1, "USE button emits interact once")
	tu.pressed = false
	root.push_input(tu, true)
	check(tc.button_radius() < 80.0 and tc.size.x == 1280.0, "buttons stay a sane size (r=%.1f)" % tc.button_radius())

	# ---------- H. airborne movement: low air control, kept momentum ----------
	# (placed here so the stick section uses a clean input state)
	player.teleport(world.get_spawn_position())
	rig.yaw = 0.0
	await frames(30)
	Input.action_press("move_forward")
	Input.action_press("run")
	await frames(80)
	near(player.horizontal_speed, player.run_speed, 0.4, "run speed before the air control check")
	# ground: reverse at once. Forward at yaw 0 is -Z.
	Input.action_release("move_forward")
	Input.action_press("move_back")
	await frames(12)
	var ground_fwd := -player.velocity.z
	check(ground_fwd < 2.5, "ground direction change is quick (only %.2f m/s forward left after 0.2 s)" % ground_fwd)
	Input.action_release("move_back")
	await frames(30)
	check(player.is_on_floor(), "player is back on the floor before the jump test")
	# air: run, jump, then reverse. The old momentum must carry on for a while.
	player.teleport(world.get_spawn_position())
	rig.yaw = 0.0
	await frames(30)
	Input.action_press("move_forward")
	Input.action_press("run")
	await frames(80)
	var jev3 := InputEventAction.new()
	jev3.action = "jump"
	jev3.pressed = true
	root.push_input(jev3, true)
	await physics_frame
	check(player.state == &"air", "jump starts for the air control check")
	Input.action_release("move_forward")
	Input.action_press("move_back")
	await frames(12)
	var air_fwd := -player.velocity.z
	check(player.state == &"air", "still airborne 0.2 s after the jump")
	check(air_fwd > 3.0, "air keeps most of the forward momentum (%.2f m/s forward left)" % air_fwd)
	check(air_fwd > ground_fwd + 2.0, "air direction change is slower than ground (air %.2f vs ground %.2f forward left)" % [air_fwd, ground_fwd])
	check(player.velocity.z < 0.0, "player cannot instantly reverse direction in midair")
	# keep holding back until landing: some control is possible, then ground speed returns
	var air_more := -player.velocity.z
	var air_frames := 0
	for i in 90:
		await physics_frame
		air_frames += 1
		if player.is_on_floor():
			break
		air_more = -player.velocity.z
	check(player.is_on_floor(), "player lands after the air control check (%d frames in air)" % air_frames)
	check(air_more < air_fwd - 0.5, "the player still has some control in the air (%.2f -> %.2f m/s forward left)" % [air_fwd, air_more])
	await frames(30)
	check(player.velocity.z > 1.0 and player.horizontal_speed > 2.0, "landing restores normal ground movement (%.2f m/s)" % player.horizontal_speed)
	Input.action_release("move_back")
	Input.action_release("run")
	await frames(30)
	check(player.air_acceleration < player.acceleration * 0.5 and player.air_deceleration < player.deceleration * 0.5, "separate ground and air rates (ground %.0f/%.0f, air %.0f/%.0f)" % [player.acceleration, player.deceleration, player.air_acceleration, player.air_deceleration])
	check(player.state == &"idle", "idle again after the air control check")

	# ---------- D. joystick direction (up = forward) and fixed speeds ----------
	# Stick axes in intent space: x = right, y = forward (up on the screen).
	var axes := [
		[Vector2(0.0, -1.0), 0.0, 1.0, "stick up = forward"],
		[Vector2(0.0, 1.0), 0.0, -1.0, "stick down = backward"],
		[Vector2(-1.0, 0.0), -1.0, 0.0, "stick left = left"],
		[Vector2(1.0, 0.0), 1.0, 0.0, "stick right = right"],
		[Vector2(-0.7, -0.7), -0.707, 0.707, "stick up-left = diagonal"],
		[Vector2(0.7, 0.7), 0.707, -0.707, "stick down-right = diagonal"],
	]
	for a in axes:
		var aoff: Vector2 = (a[0] as Vector2) * r
		stick_push(tc, 20, aoff)
		near(tc.move.x, float(a[1]), 0.05, "%s (x)" % a[3])
		near(tc.move.y, float(a[2]), 0.05, "%s (y)" % a[3])
		stick_release(tc, 20, aoff)

	# End to end: stick -> PlayerInput -> Player -> real movement, camera at yaw 0.
	pin.touch = tc
	rig.yaw = 0.0
	await frames(20)
	var dirs := [
		[Vector2(0.0, -0.9), Vector3(0.0, 0.0, -1.0), "touch up moves forward, away from the camera"],
		[Vector2(0.0, 0.9), Vector3(0.0, 0.0, 1.0), "touch down moves backward, toward the camera"],
		[Vector2(-0.9, 0.0), Vector3(-1.0, 0.0, 0.0), "touch left moves left"],
		[Vector2(0.9, 0.0), Vector3(1.0, 0.0, 0.0), "touch right moves right"],
		[Vector2(0.7, -0.7), Vector3(0.707, 0.0, -0.707), "touch up-right moves diagonally forward-right"],
		[Vector2(-0.7, -0.7), Vector3(-0.707, 0.0, -0.707), "touch up-left moves diagonally forward-left"],
	]
	for dd in dirs:
		player.teleport(world.get_spawn_position())
		await frames(30)
		var q0 := player.global_position
		var doff: Vector2 = (dd[0] as Vector2) * r
		stick_push(tc, 21, doff)
		await frames(45)
		var dq := player.global_position - q0
		stick_release(tc, 21, doff)
		await frames(30)
		var flatq := Vector3(dq.x, 0.0, dq.z)
		var wantq: Vector3 = (dd[1] as Vector3).normalized()
		check(flatq.length() > 0.5 and flatq.normalized().dot(wantq) > 0.95, "%s (moved %s)" % [dd[2], flatq])

	# Camera turned 90 degrees: stick up still means "where the camera looks".
	rig.yaw = PI * 0.5
	for cd in [[Vector2(0.0, -0.9), Vector3(-sin(rig.yaw), 0.0, -cos(rig.yaw)), "stick up follows the turned camera"], [Vector2(0.9, 0.0), Vector3(cos(rig.yaw), 0.0, -sin(rig.yaw)), "stick right follows the turned camera"]]:
		player.teleport(world.get_spawn_position())
		await frames(30)
		var c0 := player.global_position
		var coff: Vector2 = (cd[0] as Vector2) * r
		stick_push(tc, 22, coff)
		await frames(45)
		var cq := player.global_position - c0
		stick_release(tc, 22, coff)
		await frames(30)
		var flatc := Vector3(cq.x, 0.0, cq.z)
		var wantc: Vector3 = (cd[1] as Vector3).normalized()
		check(flatc.length() > 0.5 and flatc.normalized().dot(wantc) > 0.95, "%s (moved %s)" % [cd[2], flatc])
		rig.yaw = PI * 0.5
	rig.yaw = 0.0

	# Fixed speeds: a small stick tilt near the center still walks at full walk_speed.
	player.teleport(world.get_spawn_position())
	await frames(30)
	var small := Vector2(0.0, -r * 0.30)
	stick_push(tc, 23, small)
	await frames(60)
	check(player.state == &"walk", "small stick tilt near the center walks (state %s)" % player.state)
	near(player.horizontal_speed, player.walk_speed, 0.2, "small stick tilt near the center gives fixed walk speed")
	# RUN toggled on: forced run speed, also with a small tilt.
	tc.run_toggled = true
	await frames(70)
	check(player.state == &"run", "RUN on runs with a small stick tilt (state %s)" % player.state)
	near(player.horizontal_speed, player.run_speed, 0.3, "RUN on gives full run speed regardless of stick tilt")
	# RUN off again: back to walking speed while the stick is still held.
	tc.run_toggled = false
	await frames(60)
	check(player.state == &"walk", "RUN off walks while the stick is still held (state %s)" % player.state)
	near(player.horizontal_speed, player.walk_speed, 0.2, "RUN off returns to fixed walk speed")
	stick_release(tc, 23, small)
	await frames(40)

	# Speed drop while turning in circles: the walk clip shows then.
	player.teleport(world.get_spawn_position())
	await frames(30)
	tc.run_toggled = true
	var big := Vector2(0.0, -r * 0.9)
	stick_push(tc, 24, big)
	await frames(80)
	var run_thresh := lerpf(player.walk_speed, player.run_speed, player.run_anim_fraction)
	check(player.state == &"run" and player.horizontal_speed >= run_thresh, "steady run shows the run state at full run speed")
	# Drag the same finger to the opposite side: the player turns around, speed drops.
	var drv := InputEventScreenDrag.new()
	drv.index = 24
	drv.position = tc.stick_home() + Vector2(0.0, r * 0.9)
	drv.relative = Vector2(0.0, r * 1.8)
	root.push_input(drv, true)
	var saw_walk := false
	var run_slow := false
	for i in 50:
		await physics_frame
		if player.state == &"walk":
			saw_walk = true
		if player.state == &"run" and player.horizontal_speed < run_thresh - 0.1:
			run_slow = true
	check(saw_walk, "speed drop during a turn shows the walk animation")
	check(not run_slow, "run animation shows only near full run speed")
	stick_release(tc, 24, Vector2(0.0, r * 0.9))
	await frames(40)
	tc.run_toggled = false
	pin.touch = null

	root.remove_child(tc)
	tc.free()

	# ---------- E. jump animation: takeoff -> airborne -> landing ----------
	player.teleport(world.get_spawn_position())
	await frames(30)
	check(mazat != null and mazat.mode == "idle", "avatar idles on the ground")
	var jev2 := InputEventAction.new()
	jev2.action = "jump"
	jev2.pressed = true
	root.push_input(jev2, true)
	var saw_takeoff := false
	var saw_air_pose := false
	var saw_land := false
	for i in 130:
		await physics_frame
		if avatar != null:
			avatar._process(1.0 / 60.0)
		if mazat != null and mazat.mode == "jump":
			match mazat.jump_kind:
				"takeoff":
					saw_takeoff = true
				"air":
					saw_air_pose = true
				"land":
					saw_land = true
	check(saw_takeoff, "jump shows the takeoff pose")
	check(saw_air_pose, "jump shows the airborne pose")
	check(saw_land, "jump shows the landing pose")
	for i in 20:
		await physics_frame
		if avatar != null:
			avatar._process(1.0 / 60.0)
	check(mazat != null and mazat.mode == "idle", "avatar returns to idle after the landing pose (got %s)" % (mazat.mode if mazat != null else "none"))

	# ---------- F. prop collision shapes match the visible model ----------
	var pspace := root.find_world_3d().direct_space_state
	var terrain_rid := world.terrain.get_rid()
	var tree_body: StaticBody3D = null
	var rock_body: StaticBody3D = null
	for child in world.props.get_children():
		var sb := child as StaticBody3D
		if sb == null:
			continue
		if tree_body == null and sb.name.begins_with("Tree"):
			tree_body = sb
		if rock_body == null and sb.name.begins_with("Rock"):
			rock_body = sb
	check(tree_body != null and rock_body != null, "a tree and a rock exist for the collision checks")
	if tree_body != null and rock_body != null:
		# --- tree: slim trunk cylinder only, leaves are not solid ---
		var tree_col: CollisionShape3D = null
		for ch in tree_body.get_children():
			if ch is CollisionShape3D:
				tree_col = ch as CollisionShape3D
		var tree_shape: CylinderShape3D = null
		if tree_col != null and tree_col.shape is CylinderShape3D:
			tree_shape = tree_col.shape as CylinderShape3D
		var tree_trunk: CylinderMesh = null
		for ch in tree_body.get_children():
			var tm := ch as MeshInstance3D
			if tm != null and tm.mesh is CylinderMesh:
				tree_trunk = tm.mesh as CylinderMesh
				break
		check(tree_shape != null and tree_trunk != null and tree_shape.radius <= tree_trunk.bottom_radius * 1.15 and tree_shape.height <= tree_trunk.height * 1.1, "tree collision is a slim trunk cylinder (r=%.2f h=%.2f)" % [tree_shape.radius if tree_shape != null else -1.0, tree_shape.height if tree_shape != null else -1.0])
		if tree_shape != null:
			var tp := tree_body.global_position
			var taxis := tree_body.global_transform.basis.x.normalized()
			var tdir := Vector3.UP * 0.8
			var q1 := PhysicsRayQueryParameters3D.create(tp + taxis * 2.0 + tdir, tp + tdir)
			q1.exclude = [terrain_rid]
			var hit1 := pspace.intersect_ray(q1)
			var hit_r := -1.0
			if not hit1.is_empty() and hit1.get("collider") == tree_body:
				hit_r = absf(((hit1["position"] as Vector3) - tp).dot(taxis))
			check(absf(hit_r - tree_shape.radius) < 0.06, "tree trunk blocks at the trunk surface (%.2f m, want %.2f)" % [hit_r, tree_shape.radius])
			# a vertical ray through the leaves, well beside the trunk, must hit nothing
			var s_tree := tree_shape.radius / 0.26
			var leaf_side := taxis * 0.9 * s_tree
			var q2 := PhysicsRayQueryParameters3D.create(tp + leaf_side + Vector3.UP * 6.2 * s_tree, tp + leaf_side + Vector3.UP * 2.5 * s_tree)
			q2.exclude = [terrain_rid]
			var hit2 := pspace.intersect_ray(q2)
			check(hit2.is_empty(), "tree leaves have no collision (ray through the canopy hits nothing)")
			# walk straight at the trunk: the player stops at the trunk, on the ground
			player.teleport(Vector3(tp.x + 2.0, world.ground_height(tp.x + 2.0, tp.z) + 0.1, tp.z))
			rig.yaw = PI * 0.5  # forward = -X, toward the trunk
			await frames(30)
			Input.action_press("move_forward")
			await frames(90)
			Input.action_release("move_forward")
			var pd := Vector2(player.global_position.x - tp.x, player.global_position.z - tp.z)
			check(pd.length() > 0.45 and pd.length() < 1.2 and pd.x > 0.0, "player is stopped by the tree trunk (%.2f m from the axis)" % pd.length())
			check(player.is_on_floor() and absf(player.global_position.y - world.ground_height(player.global_position.x, player.global_position.z)) < 0.35, "player stays on the ground at the tree trunk")
			await frames(30)

		# --- rock: convex hull from the visible rock points ---
		var rock_col: CollisionShape3D = null
		var rmi: MeshInstance3D = null
		for ch in rock_body.get_children():
			if ch is CollisionShape3D:
				rock_col = ch as CollisionShape3D
			elif ch is MeshInstance3D and rmi == null:
				rmi = ch as MeshInstance3D
		var rock_hull: ConvexPolygonShape3D = null
		if rock_col != null and rock_col.shape is ConvexPolygonShape3D:
			rock_hull = rock_col.shape as ConvexPolygonShape3D
		var hull_pts := rock_hull.points.size() if rock_hull != null else -1
		check(rock_hull != null and hull_pts > 8 and hull_pts <= 64, "rock collision is a small convex hull from the rock shape (%d points)" % hull_pts)
		if rock_hull != null and rmi != null:
			var rp := rock_body.global_position
			var rbox: AABB = rmi.transform * rmi.get_aabb()
			var top_want := rp.y + rbox.end.y
			var qr := PhysicsRayQueryParameters3D.create(Vector3(rp.x, rp.y + 8.0, rp.z), Vector3(rp.x, rp.y - 1.0, rp.z))
			qr.exclude = [terrain_rid]
			var hitr := pspace.intersect_ray(qr)
			var top_got := -999.0
			if not hitr.is_empty() and hitr.get("collider") == rock_body:
				top_got = (hitr["position"] as Vector3).y
			check(absf(top_got - top_want) < 0.12, "rock collision top matches the visible rock top (%.2f vs %.2f)" % [top_got, top_want])
			var rs := rmi.scale.z  # rock size scale
			var rdir := rock_body.global_transform.basis.x.normalized()
			var eq_y := rp.y + 0.18 * rs
			var qs := PhysicsRayQueryParameters3D.create(Vector3(rp.x, eq_y, rp.z) + rdir * 4.0, Vector3(rp.x, eq_y, rp.z))
			qs.exclude = [terrain_rid]
			var hits := pspace.intersect_ray(qs)
			var side_got := -1.0
			if not hits.is_empty() and hits.get("collider") == rock_body:
				side_got = absf(((hits["position"] as Vector3) - rp).dot(rdir))
			var side_want := 0.8 * 1.2 * rs
			check(absf(side_got - side_want) < 0.12 * rs, "rock collision side matches the visible rock width (%.2f vs %.2f)" % [side_got, side_want])

	# ---------- G. village prototype 001 ----------
	var village: Village = world.village
	check(village != null and village.get_parent() == world, "village node exists in the world")
	if village == null:
		finish()
		return
	var scene_paths := [
		"res://scenes/village/house.tscn", "res://scenes/village/well.tscn",
		"res://scenes/village/blacksmith.tscn", "res://scenes/village/market_stall.tscn",
		"res://scenes/village/farm_plot.tscn", "res://scenes/village/fence.tscn",
		"res://scenes/village/barrel.tscn", "res://scenes/village/cart.tscn",
		"res://scenes/village/bench.tscn", "res://scenes/village/door.tscn",
	]
	var scenes_ok := true
	for sp in scene_paths:
		if not ResourceLoader.exists(sp) or not (load(sp) is PackedScene):
			scenes_ok = false
			print("  missing village scene: ", sp)
	check(scenes_ok, "reusable village scenes exist (%d)" % scene_paths.size())
	# Park the villagers during the static village checks (doors, walks, rays): a villager
	# must not open a test door or stand in a test ray. Section I wakes them up again.
	var vl_life: VillageLife = game.village_life
	if vl_life != null and vl_life.built:
		vl_life.set_paused(true)
		var vl_park: Vector3 = village.get_marker("road_north")
		for vl_i in vl_life.npcs.size():
			vl_life.npcs[vl_i].global_position = vl_park + Vector3(1.2 + vl_i * 0.12, 0.3, 0.0)
		# and close any door a villager already opened on its way home
		for vl_hc in village.houses:
			vl_hc.door.close_door()
		await frames(45)
	check(village.houses.size() >= 4, "several houses (got %d)" % village.houses.size())
	check(village.market_stalls.size() >= 3, "marketplace with stalls (got %d)" % village.market_stalls.size())
	check(village.well != null, "central well landmark exists")
	check(village.blacksmith != null, "blacksmith workshop exists")
	check(village.farm_plot != null, "farm plot exists")
	check(village.fences.size() >= 16, "farm fence segments (got %d)" % village.fences.size())
	check(village.barrels.size() >= 4 and village.carts.size() >= 2 and village.benches.size() >= 2, "barrels, carts and benches placed")
	# every village object stands on the terrain
	var placed_ok := true
	for child in village.get_children():
		var vnode := child as Node3D
		if vnode == null:
			continue
		var vgh := world.ground_height(vnode.global_position.x, vnode.global_position.z)
		if absf(vnode.global_position.y - vgh) > 0.06:
			placed_ok = false
			print("  village object off ground: ", vnode.name, " y=", vnode.global_position.y, " ground=", vgh)
	check(placed_ok, "every village object sits on the village ground")
	# the village ground is level, the land around it still has hills
	var flat_ok := true
	for fp in [Vector2(-28, -10), Vector2(24, 14), Vector2(0, -28), Vector2(10, 20)]:
		var fgh := world.ground_height(village.position.x + fp.x, village.position.z + fp.y)
		if absf(fgh - spawn.y) > 0.2:
			flat_ok = false
	check(flat_ok, "village ground is level")
	var hill_slope := 0.0
	for ix in 40:
		for iz in 40:
			var hx := -64.0 + ix * 3.2
			var hz := -64.0 + iz * 3.2
			if Vector2(hx, hz).distance_to(Vector2(village.position.x, village.position.z)) < 52.0:
				continue
			if world.ground_height(hx, hz) < world.terrain.sea_level + 1.5:
				continue
			hill_slope = maxf(hill_slope, world.terrain.slope_at(hx, hz))
	check(hill_slope > 0.15, "terrain outside the village still has hills (max slope %.2f)" % hill_slope)
	# dirt roads and grassy ground both exist
	var dirt_hits := 0
	var grass_hits := 0
	for dp in [Vector2(0, 12), Vector2(0, -20), Vector2(-12, -7), Vector2(0, 0)]:
		if world.terrain.dirt_at(village.position.x + dp.x, village.position.z + dp.y) > 0.5:
			dirt_hits += 1
	for gp in [Vector2(-20, -14), Vector2(22, -16), Vector2(-22, 20), Vector2(24, 24)]:
		if world.terrain.dirt_at(village.position.x + gp.x, village.position.z + gp.y) < 0.2:
			grass_hits += 1
	check(dirt_hits >= 3 and grass_hits >= 3, "dirt roads and grass areas are both present (dirt=%d grass=%d)" % [dirt_hits, grass_hits])
	# no trees or rocks inside the village clearing
	var clear_ok := true
	for child in world.props.get_children():
		var pp := child as Node3D
		if pp != null and Vector2(pp.position.x - village.position.x, pp.position.z - village.position.z).length() < VillageLayout.CLEAR_RADIUS - 1.0:
			clear_ok = false
	check(clear_ok, "no trees or rocks inside the village clearing")
	# named markers for later NPC systems
	var marker_names := ["spawn", "plaza", "well", "house_1_door", "house_1_inside", "house_1_door_hinge", "market_1", "blacksmith_door", "farm_gate"]
	var markers_ok := true
	for mn in marker_names:
		if not village.has_marker(mn):
			markers_ok = false
	check(markers_ok, "named location markers exist for future NPCs")

	# player spawns in the village center, on the ground, without being pushed
	player.teleport(world.get_spawn_position())
	rig.yaw = 0.0
	await frames(40)
	check(player.is_on_floor(), "player is on the ground at the village spawn")
	check(Vector2(player.global_position.x - village.position.x, player.global_position.z - village.position.z).length() < 2.0, "player spawns in the village center")

	# ---------- farm scarecrow: middle of the field, between the crop rows, no collision ----------
	var farm: VillageFarmPlot = village.farm_plot
	var sc_local := farm.scarecrow_local_pos()
	check(absf(sc_local.x) < 0.2 and absf(sc_local.z) < 0.2, "scarecrow stands in the middle of the farm (local %s)" % sc_local)
	var row_step := farm.plot_depth / float(farm.rows)
	var min_row := 99.0
	for ri in farm.rows:
		var rz := -farm.plot_depth * 0.5 + row_step * (ri + 0.5)
		min_row = minf(min_row, absf(sc_local.z - rz))
	check(absf(min_row - row_step * 0.5) < 0.12, "scarecrow sits between the crop rows (%.2f m from the nearest row centre, row step %.2f)" % [min_row, row_step])
	var qsc := PhysicsRayQueryParameters3D.create(farm.to_global(sc_local + Vector3(2.0, 1.2, 0.0)), farm.to_global(sc_local + Vector3(-2.0, 1.2, 0.0)))
	qsc.exclude = [terrain_rid, player.get_rid()]
	var hsc := pspace.intersect_ray(qsc)
	check(hsc.is_empty(), "scarecrow does not block paths (no collision)")

	# ---------- houses: bigger, furnished, different layouts ----------
	var min_w := 99.0
	var min_d := 99.0
	var min_hh := 99.0
	var min_house_meshes := 99999
	var styles_seen := {}
	for hh in village.houses:
		min_w = minf(min_w, hh.width)
		min_d = minf(min_d, hh.depth)
		min_hh = minf(min_hh, hh.wall_height)
		styles_seen[hh.interior_style] = true
		var hm := 0
		var hnodes: Array[Node] = [hh]
		while not hnodes.is_empty():
			var hn: Node = hnodes.pop_back()
			if hn is MeshInstance3D:
				hm += 1
			for hc in hn.get_children():
				hnodes.append(hc)
		min_house_meshes = mini(min_house_meshes, hm)
	check(min_w >= 6.0 and min_d >= 5.0 and min_hh >= 2.85, "all houses are bigger (min %.1f x %.1f m, height %.1f m)" % [min_w, min_d, min_hh])
	check(min_house_meshes >= 80, "every house is furnished (min %d meshes per house)" % min_house_meshes)
	check(styles_seen.size() == village.houses.size(), "each house has a different interior layout (%d layouts)" % styles_seen.size())
	# no wall mesh or beam crosses any doorway opening (the old front beam bug)
	var door_clear_ok := true
	for hh in village.houses:
		var hd2: float = hh.depth * 0.5
		for ch in hh.get_children():
			var mi := ch as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var ab: AABB = mi.transform * mi.get_aabb()
			var ob_z0 := ab.position.z
			var ob_z1 := ab.position.z + ab.size.z
			if ob_z1 < hd2 - 0.3 or ob_z0 > hd2 + 0.6:
				continue
			var ob_y0 := ab.position.y
			var ob_y1 := ab.position.y + ab.size.y
			if ob_y1 < 0.15 or ob_y0 > hh.door_height - 0.03:
				continue
			var ob_x0 := ab.position.x
			var ob_x1 := ab.position.x + ab.size.x
			if ob_x1 > -hh.door_width * 0.5 + 0.06 and ob_x0 < hh.door_width * 0.5 - 0.06:
				door_clear_ok = false
				print("  doorway obstruction in ", hh.name, ": mesh box ", ab)
	check(door_clear_ok, "no wall mesh or beam crosses any house doorway opening")

	# ---------- doors: every house has a hinged, interactive door ----------
	var door_count := 0
	var doors_ok := true
	for hh in village.houses:
		if hh.door != null and hh.door is VillageDoor and hh.door.is_inside_tree() and hh.door.is_in_group("interactable") and hh.door.is_in_group("doors"):
			door_count += 1
		else:
			doors_ok = false
	check(doors_ok and door_count == village.houses.size(), "every house has an interactive door in the interactable group (%d doors)" % door_count)

	# house_1: closed door blocks, interact opens (hinge rotation), walk in and out, interact closes
	var house: VillageHouse = village.houses[0]
	var hw := house.width
	var hd := house.depth
	var in_dir := -house.global_transform.basis.z
	var in_yaw := atan2(-in_dir.x, -in_dir.z)
	var door1: VillageDoor = house.door
	check(not door1.is_open, "house door starts closed")
	var qd_closed := PhysicsRayQueryParameters3D.create(house.to_global(Vector3(0.0, 1.1, hd * 0.5 + 1.5)), house.to_global(Vector3(0.0, 1.1, hd * 0.5 - 0.6)))
	qd_closed.exclude = [terrain_rid, player.get_rid()]
	var hd_closed := pspace.intersect_ray(qd_closed)
	check(not hd_closed.is_empty() and hd_closed.get("collider") == door1, "closed door leaf blocks the doorway (collision)")
	# a closed door stops the player from walking in
	player.teleport(house.door_outside() + Vector3(0.0, 0.1, 0.0))
	rig.yaw = in_yaw
	await frames(30)
	Input.action_press("move_forward")
	await frames(80)
	Input.action_release("move_forward")
	await frames(10)
	var dlp := house.to_local(player.global_position)
	check(dlp.z > hd * 0.5 + 0.2 and dlp.z < hd * 0.5 + 1.3, "closed door stops the player outside the house (local z %.2f, door at %.2f)" % [dlp.z, hd * 0.5 + 0.02])
	# use the real key action near the door: it opens (hinge rotation)
	var kint := InputEventAction.new()
	kint.action = "interact"
	kint.pressed = true
	root.push_input(kint, true)
	await frames(45)
	check(door1.is_open, "pressing E/interact at the door opens it (target %s)" % str(game.get_interact_target().name if game.get_interact_target() != null else "none"))
	check(absf(wrapf(door1.rotation.y, -PI, PI) - deg_to_rad(door1.open_angle_deg)) < 0.12, "door leaf turns on its hinge to the open angle (%.1f deg, want %.1f)" % [rad_to_deg(door1.rotation.y), door1.open_angle_deg])
	var qd_open := PhysicsRayQueryParameters3D.create(house.to_global(Vector3(0.0, 1.1, hd * 0.5 + 1.5)), house.to_global(Vector3(0.0, 1.1, hd * 0.5 - 0.6)))
	qd_open.exclude = [terrain_rid, player.get_rid()]
	var hd_open := pspace.intersect_ray(qd_open)
	check(hd_open.is_empty(), "open door leaves the doorway clear (ray passes through)")
	var leaf_mid := door1.to_global(Vector3(door1.leaf_width * 0.5, 1.1, 0.0))
	var leaf_n := door1.global_transform.basis.x.normalized()
	var qleaf := PhysicsRayQueryParameters3D.create(leaf_mid + leaf_n * 0.8, leaf_mid - leaf_n * 0.1)
	qleaf.exclude = [terrain_rid, player.get_rid()]
	var hleaf := pspace.intersect_ray(qleaf)
	check(not hleaf.is_empty() and hleaf.get("collider") == door1, "opened door leaf still has collision at its turned position")
	# walk in through the open doorway
	Input.action_press("move_forward")
	await frames(95)
	Input.action_release("move_forward")
	await frames(10)
	var hlp := house.to_local(player.global_position)
	check(hlp.z < hd * 0.5 - 0.35 and hlp.z > -hd * 0.5 and absf(hlp.x) < 0.6, "player walks into the house through the open doorway (local %s)" % hlp)
	check(player.is_on_floor() and absf(player.global_position.y - world.ground_height(player.global_position.x, player.global_position.z)) < 0.35, "player stands on the house floor")
	# walk out again through the open doorway (no getting stuck on the open leaf)
	rig.yaw = atan2(in_dir.x, in_dir.z)
	await frames(20)
	Input.action_press("move_forward")
	await frames(110)
	Input.action_release("move_forward")
	await frames(20)
	hlp = house.to_local(player.global_position)
	check(hlp.z > hd * 0.5 + 0.6 and absf(hlp.x) < 0.8, "player walks out of the house again (local %s)" % hlp)
	# press interact again: the door closes and blocks the doorway again
	# real key event (E) through the normal input path, not the action name
	var kint2 := InputEventKey.new()
	kint2.physical_keycode = KEY_E
	kint2.keycode = KEY_E
	kint2.pressed = true
	root.push_input(kint2, true)
	await frames(45)
	check(not door1.is_open, "pressing interact again closes the door")
	check(absf(door1.rotation.y) < 0.05, "closed door leaf returns to the doorway (%.1f deg)" % rad_to_deg(door1.rotation.y))
	var qd_shut := PhysicsRayQueryParameters3D.create(house.to_global(Vector3(0.0, 1.1, hd * 0.5 + 1.5)), house.to_global(Vector3(0.0, 1.1, hd * 0.5 - 0.6)))
	qd_shut.exclude = [terrain_rid, player.get_rid()]
	var hd_shut := pspace.intersect_ray(qd_shut)
	check(not hd_shut.is_empty() and hd_shut.get("collider") == door1, "closed door blocks the doorway again")
	# any caller (an NPC later) can use the same door API: interact(who), open/close, can_interact
	var npc_open_res := door1.interact(null)
	await frames(40)
	var npc_ok := npc_open_res and door1.is_open and door1.can_interact(null)
	door1.interact(house)
	await frames(40)
	check(npc_ok and not door1.is_open, "door API opens and closes for any caller (future NPC use)")

	# every house: open the door, walk in, walk out (all 5 interiors have a clear lane)
	var all_in_out := true
	for hi in village.houses.size():
		var hh: VillageHouse = village.houses[hi]
		var h_in := -hh.global_transform.basis.z
		var h_yaw := atan2(-h_in.x, -h_in.z)
		hh.door.open_door()
		player.teleport(hh.door_outside() + Vector3(0.0, 0.1, 0.0))
		rig.yaw = h_yaw
		await frames(30)
		Input.action_press("move_forward")
		await frames(110)
		Input.action_release("move_forward")
		await frames(10)
		var lp_in := hh.to_local(player.global_position)
		var ok_in := lp_in.z < hh.depth * 0.5 - 0.4 and lp_in.z > -hh.depth * 0.5 + 0.3 and absf(lp_in.x) < 0.7
		rig.yaw = atan2(h_in.x, h_in.z)
		await frames(20)
		Input.action_press("move_forward")
		await frames(120)
		Input.action_release("move_forward")
		await frames(20)
		var lp_out := hh.to_local(player.global_position)
		var ok_out := lp_out.z > hh.depth * 0.5 + 0.6 and absf(lp_out.x) < 0.9
		if not (ok_in and ok_out):
			all_in_out = false
			print("  house walk problem: ", hh.name, " style=", hh.interior_style, " in=", lp_in, " out=", lp_out)
		hh.door.close_door()
		await frames(35)
	check(all_in_out, "player enters and exits all %d houses through the open doors" % village.houses.size())

	# a solid wall part of the same house blocks the player
	var wall_local := Vector3(hw * 0.5 - 0.55, 0.0, hd * 0.5 + 1.0)
	player.teleport(house.to_global(wall_local) + Vector3(0.0, 0.1, 0.0))
	rig.yaw = in_yaw
	await frames(30)
	Input.action_press("move_forward")
	await frames(80)
	Input.action_release("move_forward")
	await frames(20)
	var wlp := house.to_local(player.global_position)
	check(wlp.z > hd * 0.5 + 0.3 and wlp.z < hd * 0.5 + 1.0, "house wall blocks the player (local z %.2f, wall at %.2f)" % [wlp.z, hd * 0.5 + 0.125])
	check(absf(wlp.x - wall_local.x) < 0.5, "player does not slip sideways through the wall")

	# blacksmith: open front lets the player in, the back wall stops the player
	var smith: VillageBlacksmith = village.blacksmith
	var s_in := -smith.global_transform.basis.z
	player.teleport(smith.to_global(Vector3(0.0, 0.0, smith.depth * 0.5 + 1.7)) + Vector3(0.0, 0.1, 0.0))
	rig.yaw = atan2(-s_in.x, -s_in.z)
	await frames(30)
	Input.action_press("move_forward")
	await frames(85)
	Input.action_release("move_forward")
	await frames(15)
	var slp := smith.to_local(player.global_position)
	check(slp.z < smith.depth * 0.5 - 0.5 and slp.z > -smith.depth * 0.5 + 0.3 and absf(slp.x) < 1.0, "player walks into the open blacksmith workshop (local %s)" % slp)

	# collision shapes of the main village objects match their visible size
	# well: ring top and ring side
	var wpos := village.well.global_position
	var qw1 := PhysicsRayQueryParameters3D.create(Vector3(wpos.x, wpos.y + 5.0, wpos.z + 0.95), Vector3(wpos.x, wpos.y - 1.0, wpos.z + 0.95))
	qw1.exclude = [terrain_rid]
	var hw1 := pspace.intersect_ray(qw1)
	check(not hw1.is_empty() and hw1.get("collider") == village.well and absf((hw1["position"] as Vector3).y - (wpos.y + 0.95)) < 0.07, "well ring collision top matches the stone ring (%.2f vs %.2f)" % [(hw1["position"] as Vector3).y - wpos.y if not hw1.is_empty() else -9.0, 0.95])
	var qw2 := PhysicsRayQueryParameters3D.create(Vector3(wpos.x + 3.0, wpos.y + 0.4, wpos.z + 0.7), Vector3(wpos.x - 1.0, wpos.y + 0.4, wpos.z + 0.7))
	qw2.exclude = [terrain_rid]
	var hw2 := pspace.intersect_ray(qw2)
	var well_side := -1.0
	if not hw2.is_empty() and hw2.get("collider") == village.well:
		well_side = (hw2["position"] as Vector3).x - wpos.x
	var well_want := sqrt(1.1 * 1.1 - 0.7 * 0.7)
	check(absf(well_side - well_want) < 0.08, "well ring collision side matches the visible ring (%.2f vs %.2f)" % [well_side, well_want])

	# fence segment: top of the upper rail
	var fence: VillageFence = village.fences[0]
	var fpos := fence.global_position
	var qf := PhysicsRayQueryParameters3D.create(Vector3(fpos.x, fpos.y + 5.0, fpos.z), Vector3(fpos.x, fpos.y - 1.0, fpos.z))
	qf.exclude = [terrain_rid]
	var hf := pspace.intersect_ray(qf)
	check(not hf.is_empty() and hf.get("collider") == fence and absf((hf["position"] as Vector3).y - (fpos.y + 0.855)) < 0.06, "fence collision matches the visible rail (top %.2f)" % ((hf["position"] as Vector3).y - fpos.y if not hf.is_empty() else -9.0))

	# barrel: cylinder top and side
	var barrel: VillageBarrel = village.barrels[0]
	var bpos := barrel.global_position
	var qb1 := PhysicsRayQueryParameters3D.create(Vector3(bpos.x, bpos.y + 5.0, bpos.z), Vector3(bpos.x, bpos.y - 1.0, bpos.z))
	qb1.exclude = [terrain_rid]
	var hb1 := pspace.intersect_ray(qb1)
	check(not hb1.is_empty() and hb1.get("collider") == barrel and absf((hb1["position"] as Vector3).y - (bpos.y + 0.85)) < 0.06, "barrel collision top matches the barrel (%.2f vs 0.85)" % ((hb1["position"] as Vector3).y - bpos.y if not hb1.is_empty() else -9.0))
	var qb2 := PhysicsRayQueryParameters3D.create(Vector3(bpos.x + 2.0, bpos.y + 0.4, bpos.z), Vector3(bpos.x, bpos.y + 0.4, bpos.z))
	qb2.exclude = [terrain_rid]
	var hb2 := pspace.intersect_ray(qb2)
	var barrel_side := -1.0
	if not hb2.is_empty() and hb2.get("collider") == barrel:
		barrel_side = (hb2["position"] as Vector3).x - bpos.x
	check(absf(barrel_side - 0.32) < 0.05, "barrel collision side matches the barrel radius (%.2f vs 0.32)" % barrel_side)

	# cart: bed top and side
	var cart: VillageCart = village.carts[0]
	var cpos := cart.global_position
	var qc1 := PhysicsRayQueryParameters3D.create(cart.to_global(Vector3(0.0, 5.0, 0.0)), cart.to_global(Vector3(0.0, -1.0, 0.0)))
	qc1.exclude = [terrain_rid]
	var hc1 := pspace.intersect_ray(qc1)
	check(not hc1.is_empty() and hc1.get("collider") == cart and absf((hc1["position"] as Vector3).y - (cpos.y + 0.93)) < 0.07, "cart collision top matches the cart bed (%.2f vs 0.93)" % ((hc1["position"] as Vector3).y - cpos.y if not hc1.is_empty() else -9.0))
	var qc2 := PhysicsRayQueryParameters3D.create(cart.to_global(Vector3(0.0, 0.6, 3.0)), cart.to_global(Vector3(0.0, 0.6, 0.0)))
	qc2.exclude = [terrain_rid]
	var hc2 := pspace.intersect_ray(qc2)
	var cart_side := -1.0
	if not hc2.is_empty() and hc2.get("collider") == cart:
		cart_side = cart.to_local(hc2["position"] as Vector3).z
	check(absf(cart_side - 0.5) < 0.06, "cart collision side matches the cart body (%.2f vs 0.50)" % cart_side)

	# market stall: awning above and counter side
	var stall: VillageMarketStall = village.market_stalls[0]
	var qs1 := PhysicsRayQueryParameters3D.create(stall.to_global(Vector3(0.5, 5.0, 0.35)), stall.to_global(Vector3(0.5, -1.0, 0.35)))
	qs1.exclude = [terrain_rid]
	var hs1 := pspace.intersect_ray(qs1)
	var stall_top := -1.0
	if not hs1.is_empty() and hs1.get("collider") == stall:
		stall_top = stall.to_local(hs1["position"] as Vector3).y
	check(stall_top > 1.9 and stall_top < 2.45, "stall awning collision sits above the counter (local y %.2f)" % stall_top)
	var qs2 := PhysicsRayQueryParameters3D.create(stall.to_global(Vector3(0.0, 0.5, 3.0)), stall.to_global(Vector3(0.0, 0.5, 0.0)))
	qs2.exclude = [terrain_rid]
	var hs2 := pspace.intersect_ray(qs2)
	var stall_side := -1.0
	if not hs2.is_empty() and hs2.get("collider") == stall:
		stall_side = stall.to_local(hs2["position"] as Vector3).z
	check(absf(stall_side - 0.66) < 0.06, "stall counter collision matches the visible counter (%.2f vs 0.66)" % stall_side)

	# blacksmith: back wall is solid, front is open
	var qsm1 := PhysicsRayQueryParameters3D.create(smith.to_global(Vector3(0.0, 1.3, 0.0)), smith.to_global(Vector3(0.0, 1.3, -3.5)))
	qsm1.exclude = [terrain_rid, player.get_rid()]
	var hsm1 := pspace.intersect_ray(qsm1)
	var smith_back := -99.0
	if not hsm1.is_empty() and hsm1.get("collider") == smith:
		smith_back = smith.to_local(hsm1["position"] as Vector3).z
	check(absf(smith_back - (-smith.depth * 0.5 + 0.14)) < 0.08, "blacksmith back wall collision matches the wall (local z %.2f)" % smith_back)
	var qsm2 := PhysicsRayQueryParameters3D.create(smith.to_global(Vector3(0.0, 1.3, 4.0)), smith.to_global(Vector3(0.0, 1.3, 1.0)))
	qsm2.exclude = [terrain_rid, player.get_rid()]
	var hsm2 := pspace.intersect_ray(qsm2)
	check(hsm2.is_empty(), "blacksmith front is open (no wall across the entrance)")
	# blacksmith interior details (weapon rack, tool board, material shelf, coal, ingots, crates)
	var smith_meshes := 0
	var smith_shapes := 0
	var smith_nodes: Array[Node] = [smith]
	while not smith_nodes.is_empty():
		var sn: Node = smith_nodes.pop_back()
		if sn is MeshInstance3D:
			smith_meshes += 1
		elif sn is CollisionShape3D:
			smith_shapes += 1
		for sc in sn.get_children():
			smith_nodes.append(sc)
	check(smith_meshes >= 100 and smith_shapes >= 20, "blacksmith interior is detailed (meshes=%d shapes=%d)" % [smith_meshes, smith_shapes])
	# weapon rack on the right side has collision; the walk-in lane (x around 0) stays open
	var qrack := PhysicsRayQueryParameters3D.create(smith.to_global(Vector3(smith.width * 0.5 - 0.42, 1.0, 4.0)), smith.to_global(Vector3(smith.width * 0.5 - 0.42, 1.0, 0.0)))
	qrack.exclude = [terrain_rid, player.get_rid()]
	var hrack := pspace.intersect_ray(qrack)
	var rack_z := -99.0
	if not hrack.is_empty() and hrack.get("collider") == smith:
		rack_z = smith.to_local(hrack["position"] as Vector3).z
	check(rack_z > 1.0 and rack_z < 1.9, "blacksmith weapon rack sits on the right and has collision (z %.2f)" % rack_z)

	# ---------- I. village life: path graph, villagers, talk, NPC doors, interior lights ----------
	if vl_life != null and vl_life.built:
		vl_life.reset_day()
		await frames(3)
	check(vl_life != null and vl_life.built, "village life node is built")
	if vl_life != null and vl_life.built:
		var vl_nav: VillageNav = vl_life.nav
		check(vl_nav != null and vl_nav.node_count() >= 30 and vl_nav.edge_count() > 80,
			"path graph is built (nodes=%d edges=%d)" % [vl_nav.node_count() if vl_nav != null else 0, vl_nav.edge_count() if vl_nav != null else 0])
		var vl_pairs := [
			["spawn", "house_1_door"], ["spawn", "house_2_door"], ["spawn", "house_3_door"],
			["spawn", "house_4_door"], ["spawn", "house_5_door"],
			["house_1_door", "house_1_inside"], ["house_2_door", "house_2_inside"],
			["house_3_door", "house_3_inside"], ["house_4_door", "house_4_inside"],
			["house_5_door", "house_5_inside"],
			["spawn", "blacksmith_door"], ["blacksmith_door", "blacksmith_inside"],
			["spawn", "farm_gate"], ["farm_gate", "farm_inside"],
			["house_1_inside", "house_4_inside"], ["house_5_inside", "market_1"],
			["road_south", "market_3"], ["well", "market_2"],
		]
		var vl_routes_ok := 0
		for vl_pair in vl_pairs:
			var vl_r: PackedVector3Array = vl_nav.route(vl_nav.named_point(vl_pair[0]), vl_nav.named_point(vl_pair[1]))
			if vl_r.size() > 0:
				vl_routes_ok += 1
		check(vl_routes_ok == vl_pairs.size(), "path graph connects doors, houses, smith, farm and stalls (%d/%d)" % [vl_routes_ok, vl_pairs.size()])
		# every straight step of a real walk route is clear of walls and props (doors left out)
		var vl_door_rids: Array[RID] = [player.get_rid()]
		for vl_d in vl_life.npcs[0].doors:
			vl_door_rids.append(vl_d.get_rid())
		var vl_steps := 0
		var vl_blocked := 0
		for vl_pair2 in [["house_1_inside", "market_2"], ["house_4_inside", "well"], ["house_5_inside", "market_1"], ["farm_inside", "blacksmith_inside"]]:
			var vl_path: PackedVector3Array = vl_nav.route(vl_nav.named_point(vl_pair2[0]), vl_nav.named_point(vl_pair2[1]))
			var vl_prev: Vector3 = vl_nav.named_point(vl_pair2[0])
			for vl_pt in vl_path:
				vl_steps += 1
				for vl_hh in [0.45, 1.0, 1.65]:
					var vl_q := PhysicsRayQueryParameters3D.create(vl_prev + Vector3.UP * vl_hh, vl_pt + Vector3.UP * vl_hh, 1, vl_door_rids)
					if not pspace.intersect_ray(vl_q).is_empty():
						vl_blocked += 1
						break
				vl_prev = vl_pt
		check(vl_steps >= 4 and vl_blocked == 0, "path steps are clear of walls and props (%d steps, %d blocked)" % [vl_steps, vl_blocked])

		# villagers: placed, named, anime look, on the ground, on their own layer
		check(vl_life.npcs.size() >= 6, "villagers are placed in the village (got %d)" % vl_life.npcs.size())
		var vl_group_ok := true
		var vl_look_ok := true
		var vl_ground_ok := true
		var vl_layer_ok := true
		for vl_v in vl_life.npcs:
			if vl_v.display_name == "" or not vl_v.is_in_group("interactable") or not vl_v.is_in_group("npcs"):
				vl_group_ok = false
			if vl_v.visual == null or vl_v.visual.char == null or vl_v.visual.name_label == null or vl_v.visual.name_label.text != vl_v.display_name:
				vl_look_ok = false
			if absf(vl_v.global_position.y - world.ground_height(vl_v.global_position.x, vl_v.global_position.z)) > 0.4:
				vl_ground_ok = false
			if vl_v.collision_layer != 0 or vl_v.collision_mask != 1:
				vl_layer_ok = false
		check(vl_group_ok, "every villager has a name, a talk group and a work spot")
		check(vl_look_ok, "every villager shows the anime look with a name tag")
		check(vl_ground_ok, "every villager stands on the village ground")
		check(vl_layer_ok and (player.collision_mask & 2) == 0, "villagers are on their own layer (never block the player or path rays)")

		# warm interior lights: one per lantern, no shadows, short range; forge light too
		var vl_lights_ok := true
		var vl_light_count := 0
		for vl_hs in village.houses:
			var vl_hl: Array = vl_hs.interior_lights
			if vl_hl.is_empty() or (vl_hs.interior_style == 3 and vl_hl.size() != 2):
				vl_lights_ok = false
			for vl_l in vl_hl:
				vl_light_count += 1
				if vl_l.shadow_enabled or vl_l.omni_range > 5.5 or vl_l.light_energy < 0.5 or vl_l.light_energy > 1.5:
					vl_lights_ok = false
		check(vl_lights_ok and vl_light_count >= 5, "every house has warm lantern lights with cheap settings (lights=%d)" % vl_light_count)
		var vl_fl: OmniLight3D = smith.forge_light
		check(vl_fl != null and not vl_fl.shadow_enabled and vl_fl.omni_range <= 5.5 and vl_fl.light_energy > 0.5, "blacksmith has a warm forge light (no shadows)")

		# talk to a villager through the real input path (E / USE): hint, line, bubble
		var vl_mira: Villager = vl_life.villager_named("Mira")
		check(vl_mira != null, "Mira the innkeeper exists")
		if vl_mira != null:
			var vl_px := vl_mira.global_position.x + 1.0
			var vl_pz := vl_mira.global_position.z
			player.teleport(Vector3(vl_px, world.ground_height(vl_px, vl_pz) + 0.25, vl_pz))
			await frames(8)
			var vl_hint: Label = game.get_node("UI/Hint") as Label
			check(game.get_interact_target() == vl_mira, "a villager in reach becomes the use target")
			check(vl_hint.text.ends_with("talk to Mira"), "hint shows what USE does near a villager ('%s')" % vl_hint.text)
			var vl_key := InputEventAction.new()
			vl_key.action = "interact"
			vl_key.pressed = true
			root.push_input(vl_key, true)
			await frames(4)
			check(vl_mira.last_line != "" and vl_mira.lines.has(vl_mira.last_line), "pressing E/USE near a villager makes it talk ('%s')" % vl_mira.last_line)
			check(vl_mira.is_talking() and vl_mira.visual.bubble_label.visible and vl_mira.visual.bubble_label.text == vl_mira.last_line, "a talk bubble shows the line above the head")
			await frames(280)
			check(not vl_mira.is_talking() and not vl_mira.visual.bubble_label.visible, "the talk bubble hides again after a few seconds")

		# villagers walk the village by themselves and stay on the ground
		var vl_start := {}
		for vl_v2 in vl_life.npcs:
			vl_start[vl_v2] = vl_v2.global_position
		var vl_moved := 0
		var vl_walked_frames := 0
		var vl_still_grounded := true
		for vl_f in 1800:
			await physics_frame
			if vl_life.walking_count() > 0:
				vl_walked_frames += 1
			if vl_f % 60 == 59:
				var vl_any := 0
				for vl_v3 in vl_life.npcs:
					if (vl_v3.global_position - (vl_start[vl_v3] as Vector3)).length() > 1.5:
						vl_any += 1
					if absf(vl_v3.global_position.y - world.ground_height(vl_v3.global_position.x, vl_v3.global_position.z)) > 0.6:
						vl_still_grounded = false
				vl_moved = maxi(vl_moved, vl_any)
				if vl_moved >= 2 and vl_walked_frames > 120:
					break
		check(vl_moved >= 2, "villagers walk the village by themselves (%d moved, %d walking frames)" % [vl_moved, vl_walked_frames])
		check(vl_still_grounded, "walking villagers stay on the ground")

		# NPC door use: walk into the inn (door opens, closes behind), then walk out again
		if vl_mira != null:
			var vl_h4: VillageHouse = village.houses[3]
			var vl_d4: VillageDoor = vl_h4.door
			vl_d4.close_door()
			player.teleport(village.get_marker("spawn") + Vector3(0.0, 0.25, 0.0))
			await frames(45)
			vl_mira.global_position = vl_nav.named_point("house_4_door")
			vl_mira.start_trip("house_4_inside")
			var vl_enter_open := false
			var vl_enter_inside := false
			for vl_f2 in 480:
				await physics_frame
				if vl_d4.is_open:
					vl_enter_open = true
				var vl_loc := vl_h4.to_local(vl_mira.global_position)
				if absf(vl_loc.x) < vl_h4.width * 0.5 - 0.3 and absf(vl_loc.z) < vl_h4.depth * 0.5 - 0.3:
					vl_enter_inside = true
				if vl_enter_inside and not vl_d4.is_open and vl_mira._wait_t > 0.0:
					break
			check(vl_enter_open and vl_enter_inside, "villager opens the house door and walks in (open=%s inside=%s)" % [vl_enter_open, vl_enter_inside])
			check(vl_enter_inside and not vl_d4.is_open, "villager closes the door behind itself")
			vl_mira.start_trip("market_2")
			var vl_leave_open := false
			var vl_leave_out := false
			for vl_f3 in 540:
				await physics_frame
				if vl_d4.is_open:
					vl_leave_open = true
				var vl_loc2 := vl_h4.to_local(vl_mira.global_position)
				if absf(vl_loc2.z) > vl_h4.depth * 0.5 + 1.0:
					vl_leave_out = true
				if vl_leave_out and not vl_d4.is_open:
					break
			check(vl_leave_open and vl_leave_out, "villager opens the door from inside and walks out (open=%s out=%s)" % [vl_leave_open, vl_leave_out])
			check(vl_leave_out and not vl_d4.is_open, "villager closes the door after leaving")

	# walking on uneven ground outside the village
	var spot := Vector2.ZERO
	var best_slope := 0.0
	for ix in 40:
		for iz in 40:
			var sx := -72.0 + ix * 3.6
			var sz := -72.0 + iz * 3.6
			if Vector2(sx, sz).distance_to(Vector2(village.position.x, village.position.z)) < 54.0:
				continue
			if world.ground_height(sx, sz) < world.terrain.sea_level + 2.0:
				continue
			var ssl := world.terrain.slope_at(sx, sz)
			if ssl > best_slope and ssl < 0.42:
				best_slope = ssl
				spot = Vector2(sx, sz)
	check(best_slope > 0.15, "found a hilly test spot (slope %.2f at %s)" % [best_slope, spot])
	# pick the walking direction with the clearest path away from trees and rocks
	var chosen_yaw := 0.0
	var best_clear := -1.0
	for k in 8:
		var yaw_k := k * PI / 4.0
		var wdir := Vector3(-sin(yaw_k), 0.0, -cos(yaw_k))
		var cclear := 10.0
		for child in world.props.get_children():
			var prop := child as Node3D
			if prop == null:
				continue
			for tt in [0.5, 1.0, 1.5, 2.0, 2.5, 3.0]:
				var qpt: Vector3 = Vector3(spot.x, 0.0, spot.y) + wdir * float(tt)
				cclear = minf(cclear, Vector2(qpt.x - prop.position.x, qpt.z - prop.position.z).length())
		if cclear > best_clear:
			best_clear = cclear
			chosen_yaw = yaw_k
	player.teleport(Vector3(spot.x, world.ground_height(spot.x, spot.y) + 0.1, spot.y))
	rig.yaw = chosen_yaw
	await frames(40)
	var u0 := player.global_position
	var uy_min := u0.y
	var uy_max := u0.y
	Input.action_press("move_forward")
	for i in 80:
		await physics_frame
		uy_min = minf(uy_min, player.global_position.y)
		uy_max = maxf(uy_max, player.global_position.y)
	Input.action_release("move_forward")
	await frames(20)
	var ud := player.global_position - u0
	var uflat := Vector3(ud.x, 0.0, ud.z).length()
	check(uflat > 1.0, "player walks across uneven terrain (moved %.2f m)" % uflat)
	check(uy_max - uy_min > 0.2, "player height changes over the uneven ground (%.2f m)" % (uy_max - uy_min))
	check(player.is_on_floor() and absf(player.global_position.y - world.ground_height(player.global_position.x, player.global_position.z)) < 0.4, "player stays on the ground on uneven terrain")
	check(best_clear > 1.0, "clear test path through the woodland (%.1f m from props)" % best_clear)

	# camera pulls in near a wall (small room / narrow space)
	player.teleport(house.to_global(Vector3(0.0, 0.0, -1.2)) + Vector3(0.0, 0.1, 0.0))
	var out_face := house.global_transform.basis.z.normalized()
	rig.yaw = atan2(-out_face.x, -out_face.z)
	await frames(30)
	await proc_frames(5)
	await frames(15)
	var cam2 := root.get_camera_3d()
	var pivot := Vector3(player.global_position.x, player.global_position.y + 1.5, player.global_position.z)
	var dist_now := cam2.global_position.distance_to(pivot)
	check(dist_now < rig.distance - 0.5, "camera pulls in near a wall (%.2f m, wanted %.2f m)" % [dist_now, rig.distance])
	var cq := PhysicsRayQueryParameters3D.create(pivot, cam2.global_position)
	cq.exclude = [player.get_rid()]
	var chit := pspace.intersect_ray(cq)
	check(chit.is_empty() or (chit["position"] as Vector3).distance_to(pivot) > dist_now - 0.1, "camera does not sit inside the wall")

	# rough mobile budget: count drawn meshes and collision shapes (no phone here)
	var meshes := 0
	var shapes := 0
	var pending: Array[Node] = [world]
	while not pending.is_empty():
		var nd: Node = pending.pop_back()
		if nd is MeshInstance3D:
			meshes += 1
		elif nd is CollisionShape3D:
			shapes += 1
		for ch in nd.get_children():
			pending.append(ch)
	check(meshes < 1700, "mesh count stays in a mobile budget (%d meshes)" % meshes)
	check(shapes < 900, "collision shape count stays in a mobile budget (%d shapes)" % shapes)
	print("  village: houses=%d stalls=%d fences=%d barrels=%d carts=%d meshes=%d shapes=%d" % [village.houses.size(), village.market_stalls.size(), village.fences.size(), village.barrels.size(), village.carts.size(), meshes, shapes])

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
