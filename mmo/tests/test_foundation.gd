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
