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

# One finger tap (press + release) at a canvas position, through the real input path.
func touch_tap(pos: Vector2, index: int = 7) -> void:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.position = pos
	t.pressed = true
	root.push_input(t, true)
	var u := InputEventScreenTouch.new()
	u.index = index
	u.position = pos
	u.pressed = false
	root.push_input(u, true)

# One finger drag (press, move, release) through the real input path.
func touch_drag(index: int, from: Vector2, to: Vector2) -> void:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.position = from
	t.pressed = true
	root.push_input(t, true)
	var d := InputEventScreenDrag.new()
	d.index = index
	d.position = to
	d.relative = to - from
	root.push_input(d, true)
	var u := InputEventScreenTouch.new()
	u.index = index
	u.position = to
	u.pressed = false
	root.push_input(u, true)

# One left mouse click (press + release) at a canvas position.
func mouse_click(pos: Vector2) -> void:
	var p := InputEventMouseButton.new()
	p.button_index = MOUSE_BUTTON_LEFT
	p.pressed = true
	p.position = pos
	root.push_input(p, true)
	var r := InputEventMouseButton.new()
	r.button_index = MOUSE_BUTTON_LEFT
	r.pressed = false
	r.position = pos
	root.push_input(r, true)

# Count MeshInstance3D nodes under a node (used for the two-storey house structure/furniture check).
func count_meshes(n: Node) -> int:
	var c := 0
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			c += 1
		for ch in cur.get_children():
			stack.append(ch)
	return c

# Solid test box on layer 1 (blocks the player, villagers and their clearance probes).
func add_test_box(pos: Vector3, box_size: Vector3, box_name: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = box_name
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = box_size
	cs.shape = bs
	b.add_child(cs)
	b.position = pos
	game.add_child(b)
	return b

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

# All terrain chunk collision RIDs (terrain is chunked, so rays leave every chunk out).
func terrain_excl(extra: Array = []) -> Array:
	var out: Array = []
	if world != null and world.terrain != null:
		for ch in world.terrain.chunks:
			out.append((ch as CollisionObject3D).get_rid())
	for r in extra:
		out.append(r)
	return out

# Every independent tree and rock object in the world, as one flat list for checks.
func all_props() -> Array:
	var out: Array = []
	if world == null:
		return out
	if world.vegetation != null:
		for t in world.vegetation.trees:
			out.append(t)
	if world.env_objects != null:
		for r in world.env_objects.rocks:
			out.append(r)
	return out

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
	check(world.terrain != null and world.terrain.chunks.size() == 256 and world.terrain.chunks_per_side == 16 and world.terrain.chunks[0].get_node_or_null("Mesh") != null, "terrain is built as 256 chunks, each with its own mesh")
	check(world.terrain.chunks[0].get_node_or_null("Shape") != null, "terrain chunks have collision shapes")
	check(world.water != null and world.water.position.y == World.WATER_LEVEL, "water plane at sea level")
	check(world.sun != null and world.sun.shadow_enabled, "sun light with shadows")
	var env: Environment = world.world_environment.environment if world.world_environment != null else null
	check(env != null and env.background_mode == Environment.BG_SKY and env.sky != null and env.sky.sky_material != null, "environment with sky")
	var cam := root.get_camera_3d()
	check(cam != null and cam.current, "a current 3D camera exists")
	var cam_ok := world.terrain.height_at(3190.0, 0.0) < world.terrain.sea_level \
		and world.terrain.height_at(-3185.0, 200.0) < world.terrain.sea_level \
		and world.terrain.height_at(0.0, 3188.0) < world.terrain.sea_level
	check(cam_ok, "island edges are under water")

	# terrain shape: dry land and water both exist, heights are sane
	var dry := 0
	var wet := 0
	var hmin := 1e9
	var hmax := -1e9
	for iz in 61:
		for ix in 61:
			var x := -3120.0 + ix * 104.0
			var z := -3120.0 + iz * 104.0
			var h := world.terrain.height_at(x, z)
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
			if h > world.terrain.sea_level + 0.5:
				dry += 1
			else:
				wet += 1
	check(dry > 900 and wet > 900, "map has land and sea (dry=%d wet=%d of 3721 samples)" % [dry, wet])
	check(hmin > -20.0 and hmax < 200.0, "height range sane (min %.1f max %.1f)" % [hmin, hmax])

	# trees and rocks exist as independent objects, sit on the ground, and stay off the spawn pad
	var trees := world.vegetation.trees.size()
	var rocks := world.env_objects.rocks.size()
	var props_ok := true
	var pad_clear := true
	for child in all_props():
		var p := child as Node3D
		if p == null:
			continue
		var gh := world.ground_height(p.position.x, p.position.z)
		if absf(p.position.y - gh) > 0.05:
			props_ok = false
		if p.position.distance_to(world.get_spawn_position()) < 15.5:
			pad_clear = false
	check(trees >= 600 and rocks >= 200, "trees and rocks placed as independent objects (trees=%d rocks=%d)" % [trees, rocks])
	check(props_ok, "every tree and rock sits on the terrain height")
	check(pad_clear, "no tree or rock inside the spawn clearing")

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
	# Dungeon Run Update 001: trunk/rock collision only stays on near the viewpoint.
	# For the shape checks the near-collision radius is opened wide, then restored.
	var f_phys_t: float = world.vegetation.physics_distance
	var f_phys_r: float = world.env_objects.physics_distance
	world.vegetation.physics_distance = 100000.0
	world.env_objects.physics_distance = 100000.0
	world.vegetation.update_visibility(world.get_spawn_position(), 0.0)
	world.env_objects.update_visibility(world.get_spawn_position(), 0.0)
	var pspace := root.find_world_3d().direct_space_state
	var tree_body: StaticBody3D = null
	var rock_body: StaticBody3D = null
	var f_spawn := world.get_spawn_position()
	var f_best_t := 1e9
	# Dungeon Run Update 001: tree trunk / rock collision is only active near the
	# viewpoint (physics_distance), so pick the nearest objects and put the viewpoint
	# next to them before the collision checks.
	for child in world.vegetation.trees:
		var f_tr := child as TreeObject
		if f_tr == null:
			continue
		var f_td := Vector2(f_tr.position.x - f_spawn.x, f_tr.position.z - f_spawn.z).length()
		if f_td < f_best_t:
			f_best_t = f_td
			tree_body = f_tr
	var f_best_r := 1e9
	for child in world.env_objects.rocks:
		var f_rk := child as RockObject
		if f_rk == null:
			continue
		var f_rd := Vector2(f_rk.position.x - f_spawn.x, f_rk.position.z - f_spawn.z).length()
		if f_rd < f_best_r:
			f_best_r = f_rd
			rock_body = f_rk
	if tree_body != null:
		world.vegetation.update_visibility(tree_body.position, 0.0)
	if rock_body != null:
		world.env_objects.update_visibility(rock_body.position, 0.0)
	check(tree_body != null and rock_body != null and tree_body.collision_layer != 0 and rock_body.collision_layer != 0, "a tree and a rock exist and are solid near the viewpoint for the collision checks")
	if tree_body != null and rock_body != null:
		# --- tree: slim trunk cylinder only, leaves are not solid ---
		var tree_col: CollisionShape3D = null
		for ch in tree_body.get_children():
			if ch is CollisionShape3D:
				tree_col = ch as CollisionShape3D
		var tree_shape: CylinderShape3D = null
		if tree_col != null and tree_col.shape is CylinderShape3D:
			tree_shape = tree_col.shape as CylinderShape3D
		var tree_obj := tree_body as TreeObject
		check(tree_shape != null and tree_obj != null and tree_shape.radius > 0.08 and tree_shape.radius <= tree_obj.height * 0.15 + 0.01 and tree_shape.height <= tree_obj.height and tree_shape.height >= 1.0, "tree collision is a slim trunk cylinder (r=%.2f h=%.2f)" % [tree_shape.radius if tree_shape != null else -1.0, tree_shape.height if tree_shape != null else -1.0])
		if tree_shape != null:
			var tp := tree_body.global_position
			var taxis := tree_body.global_transform.basis.x.normalized()
			var tdir := Vector3.UP * 0.8
			var q1 := PhysicsRayQueryParameters3D.create(tp + taxis * 2.0 + tdir, tp + tdir)
			q1.exclude = terrain_excl()
			var hit1 := pspace.intersect_ray(q1)
			var hit_r := -1.0
			if not hit1.is_empty() and hit1.get("collider") == tree_body:
				hit_r = absf(((hit1["position"] as Vector3) - tp).dot(taxis))
			check(absf(hit_r - tree_shape.radius) < 0.06, "tree trunk blocks at the trunk surface (%.2f m, want %.2f)" % [hit_r, tree_shape.radius])
			# a vertical ray through the leaves, well beside the trunk, must hit nothing
			var s_tree := tree_shape.radius / 0.26
			var leaf_side := taxis * 0.9 * s_tree
			var q2 := PhysicsRayQueryParameters3D.create(tp + leaf_side + Vector3.UP * 6.2 * s_tree, tp + leaf_side + Vector3.UP * 2.5 * s_tree)
			q2.exclude = terrain_excl()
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
			qr.exclude = terrain_excl()
			var hitr := pspace.intersect_ray(qr)
			var top_got := -999.0
			if not hitr.is_empty() and hitr.get("collider") == rock_body:
				top_got = (hitr["position"] as Vector3).y
			check(absf(top_got - top_want) < 0.12, "rock collision top matches the visible rock top (%.2f vs %.2f)" % [top_got, top_want])
			var rs := rmi.scale.z  # rock size scale
			var rdir := rock_body.global_transform.basis.x.normalized()
			# Ray at half the rock height from the side: it must hit the rock body near its
			# visible half width (the pack boulders are round, widest around mid height).
			var eq_y := rp.y + rbox.size.y * 0.5
			var qs := PhysicsRayQueryParameters3D.create(Vector3(rp.x, eq_y, rp.z) + rdir * (rbox.size.x + 4.0), Vector3(rp.x, eq_y, rp.z))
			qs.exclude = terrain_excl()
			var hits := pspace.intersect_ray(qs)
			var side_got := -1.0
			if not hits.is_empty() and hits.get("collider") == rock_body:
				side_got = absf(((hits["position"] as Vector3) - rp).dot(rdir))
			var side_want := maxf(absf(rbox.position.x), absf(rbox.end.x))
			check(side_got > side_want * 0.5 and side_got <= side_want + 0.05 * rs, "rock collision side matches the visible rock width (%.2f vs %.2f)" % [side_got, side_want])
			check(absf(rbox.position.y - rbox.size.y * 0.0) < 6.0 and rock_body.position.y + rbox.position.y <= rp.y + 0.05, "rock base sits on its ground position (visible bottom at %.2f)" % (rbox.position.y))

	# restore the normal near-collision radius for the later world checks
	world.vegetation.physics_distance = f_phys_t
	world.env_objects.physics_distance = f_phys_r
	var f_spawn_back := world.get_spawn_position()
	world.vegetation.update_visibility(f_spawn_back, 0.0)
	world.env_objects.update_visibility(f_spawn_back, 0.0)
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
			var hx := village.position.x - 64.0 + ix * 3.2
			var hz := village.position.z - 64.0 + iz * 3.2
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
	for child in all_props():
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
	qsc.exclude = terrain_excl([player.get_rid()])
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
	qd_closed.exclude = terrain_excl([player.get_rid()])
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
	qd_open.exclude = terrain_excl([player.get_rid()])
	var hd_open := pspace.intersect_ray(qd_open)
	check(hd_open.is_empty(), "open door leaves the doorway clear (ray passes through)")
	var leaf_mid := door1.to_global(Vector3(door1.leaf_width * 0.5, 1.1, 0.0))
	var leaf_n := door1.global_transform.basis.x.normalized()
	var qleaf := PhysicsRayQueryParameters3D.create(leaf_mid + leaf_n * 0.8, leaf_mid - leaf_n * 0.1)
	qleaf.exclude = terrain_excl([player.get_rid()])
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
	qd_shut.exclude = terrain_excl([player.get_rid()])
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
	qw1.exclude = terrain_excl()
	var hw1 := pspace.intersect_ray(qw1)
	check(not hw1.is_empty() and hw1.get("collider") == village.well and absf((hw1["position"] as Vector3).y - (wpos.y + 0.95)) < 0.07, "well ring collision top matches the stone ring (%.2f vs %.2f)" % [(hw1["position"] as Vector3).y - wpos.y if not hw1.is_empty() else -9.0, 0.95])
	var qw2 := PhysicsRayQueryParameters3D.create(Vector3(wpos.x + 3.0, wpos.y + 0.4, wpos.z + 0.7), Vector3(wpos.x - 1.0, wpos.y + 0.4, wpos.z + 0.7))
	qw2.exclude = terrain_excl()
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
	qf.exclude = terrain_excl()
	var hf := pspace.intersect_ray(qf)
	check(not hf.is_empty() and hf.get("collider") == fence and absf((hf["position"] as Vector3).y - (fpos.y + 0.855)) < 0.06, "fence collision matches the visible rail (top %.2f)" % ((hf["position"] as Vector3).y - fpos.y if not hf.is_empty() else -9.0))

	# barrel: cylinder top and side
	var barrel: VillageBarrel = village.barrels[0]
	var bpos := barrel.global_position
	var qb1 := PhysicsRayQueryParameters3D.create(Vector3(bpos.x, bpos.y + 5.0, bpos.z), Vector3(bpos.x, bpos.y - 1.0, bpos.z))
	qb1.exclude = terrain_excl()
	var hb1 := pspace.intersect_ray(qb1)
	check(not hb1.is_empty() and hb1.get("collider") == barrel and absf((hb1["position"] as Vector3).y - (bpos.y + 0.85)) < 0.06, "barrel collision top matches the barrel (%.2f vs 0.85)" % ((hb1["position"] as Vector3).y - bpos.y if not hb1.is_empty() else -9.0))
	var qb2 := PhysicsRayQueryParameters3D.create(Vector3(bpos.x + 2.0, bpos.y + 0.4, bpos.z), Vector3(bpos.x, bpos.y + 0.4, bpos.z))
	qb2.exclude = terrain_excl()
	var hb2 := pspace.intersect_ray(qb2)
	var barrel_side := -1.0
	if not hb2.is_empty() and hb2.get("collider") == barrel:
		barrel_side = (hb2["position"] as Vector3).x - bpos.x
	check(absf(barrel_side - 0.32) < 0.05, "barrel collision side matches the barrel radius (%.2f vs 0.32)" % barrel_side)

	# cart: bed top and side
	var cart: VillageCart = village.carts[0]
	var cpos := cart.global_position
	var qc1 := PhysicsRayQueryParameters3D.create(cart.to_global(Vector3(0.0, 5.0, 0.0)), cart.to_global(Vector3(0.0, -1.0, 0.0)))
	qc1.exclude = terrain_excl()
	var hc1 := pspace.intersect_ray(qc1)
	check(not hc1.is_empty() and hc1.get("collider") == cart and absf((hc1["position"] as Vector3).y - (cpos.y + 0.93)) < 0.07, "cart collision top matches the cart bed (%.2f vs 0.93)" % ((hc1["position"] as Vector3).y - cpos.y if not hc1.is_empty() else -9.0))
	var qc2 := PhysicsRayQueryParameters3D.create(cart.to_global(Vector3(0.0, 0.6, 3.0)), cart.to_global(Vector3(0.0, 0.6, 0.0)))
	qc2.exclude = terrain_excl()
	var hc2 := pspace.intersect_ray(qc2)
	var cart_side := -1.0
	if not hc2.is_empty() and hc2.get("collider") == cart:
		cart_side = cart.to_local(hc2["position"] as Vector3).z
	check(absf(cart_side - 0.5) < 0.06, "cart collision side matches the cart body (%.2f vs 0.50)" % cart_side)

	# market stall: awning above and counter side
	var stall: VillageMarketStall = village.market_stalls[0]
	var qs1 := PhysicsRayQueryParameters3D.create(stall.to_global(Vector3(0.5, 5.0, 0.35)), stall.to_global(Vector3(0.5, -1.0, 0.35)))
	qs1.exclude = terrain_excl()
	var hs1 := pspace.intersect_ray(qs1)
	var stall_top := -1.0
	if not hs1.is_empty() and hs1.get("collider") == stall:
		stall_top = stall.to_local(hs1["position"] as Vector3).y
	check(stall_top > 1.9 and stall_top < 2.45, "stall awning collision sits above the counter (local y %.2f)" % stall_top)
	var qs2 := PhysicsRayQueryParameters3D.create(stall.to_global(Vector3(0.0, 0.5, 3.0)), stall.to_global(Vector3(0.0, 0.5, 0.0)))
	qs2.exclude = terrain_excl()
	var hs2 := pspace.intersect_ray(qs2)
	var stall_side := -1.0
	if not hs2.is_empty() and hs2.get("collider") == stall:
		stall_side = stall.to_local(hs2["position"] as Vector3).z
	check(absf(stall_side - 0.66) < 0.06, "stall counter collision matches the visible counter (%.2f vs 0.66)" % stall_side)

	# blacksmith: back wall is solid, front is open
	var qsm1 := PhysicsRayQueryParameters3D.create(smith.to_global(Vector3(0.0, 1.3, 0.0)), smith.to_global(Vector3(0.0, 1.3, -3.5)))
	qsm1.exclude = terrain_excl([player.get_rid()])
	var hsm1 := pspace.intersect_ray(qsm1)
	var smith_back := -99.0
	if not hsm1.is_empty() and hsm1.get("collider") == smith:
		smith_back = smith.to_local(hsm1["position"] as Vector3).z
	check(absf(smith_back - (-smith.depth * 0.5 + 0.14)) < 0.08, "blacksmith back wall collision matches the wall (local z %.2f)" % smith_back)
	var qsm2 := PhysicsRayQueryParameters3D.create(smith.to_global(Vector3(0.0, 1.3, 4.0)), smith.to_global(Vector3(0.0, 1.3, 1.0)))
	qsm2.exclude = terrain_excl([player.get_rid()])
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
	qrack.exclude = terrain_excl([player.get_rid()])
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

	# ---------- J. update 006: NPC obstacle avoidance and body clearance ----------
	if vl_life != null and vl_life.built:
		var jn: VillageNav = vl_life.nav
		# every path link passes the full-body clearance test
		var j_edges_bad := 0
		for ep in jn.edge_pairs():
			if not jn.segment_clear(jn.points[ep.x], jn.points[ep.y]):
				j_edges_bad += 1
		check(jn.edge_pairs().size() >= 150 and j_edges_bad == 0, "every path link fits the villager body (links=%d bad=%d)" % [jn.edge_pairs().size(), j_edges_bad])
		# park everybody for the steering checks
		vl_life.set_paused(true)
		for jv in vl_life.npcs:
			jv.set_physics_process(false)
			jv.global_position = village.get_marker("road_north") + Vector3(3.0 + jv.get_index() * 0.45, 0.3, 0.0)
		await frames(3)
		# narrow gap: find open ground with a clear line and open sides
		var j_gap_base := false
		var j_gx := 0.0
		var j_gz := 0.0
		var j_gy := 0.0
		for cand in [Vector3(3.0, 0.0, -22.0), Vector3(4.0, 0.0, -23.0), Vector3(2.0, 0.0, -21.0), Vector3(-24.0, 0.0, -2.0), Vector3(24.0, 0.0, 6.0)]:
			var wp2: Vector3 = village.to_global(cand)
			var gy2 := world.ground_height(wp2.x, wp2.z)
			var a0 := Vector3(wp2.x - 2.0, gy2 + 0.05, wp2.z)
			var b0 := Vector3(wp2.x + 2.0, gy2 + 0.05, wp2.z)
			if not jn.segment_clear(a0, b0):
				continue
			var ok2 := true
			for dx in [-1.0, 0.0, 1.0]:
				for dz in [-1.1, 1.1]:
					if jn.spot_blocked(Vector3(wp2.x + dx, gy2 + 0.05, wp2.z + dz)):
						ok2 = false
			if ok2:
				j_gx = wp2.x
				j_gz = wp2.z
				j_gy = gy2
				j_gap_base = true
				break
		check(j_gap_base, "found open ground for the narrow-gap check")
		if j_gap_base:
			var j_a := Vector3(j_gx - 2.0, j_gy + 0.05, j_gz)
			var j_b := Vector3(j_gx + 2.0, j_gy + 0.05, j_gz)
			# two walls on either side of the path: the gap is the passage between them
			# gap 0.50 m: too narrow for the 0.72 m body
			var wl1 := add_test_box(Vector3(j_gx, j_gy + 0.8, j_gz - 0.40), Vector3(2.4, 2.0, 0.3), "TestWallL1")
			var wr1 := add_test_box(Vector3(j_gx, j_gy + 0.8, j_gz + 0.40), Vector3(2.4, 2.0, 0.3), "TestWallR1")
			await frames(3)
			check(not jn.segment_clear(j_a, j_b), "a gap too narrow for the body is rejected (0.50 m)")
			wl1.queue_free()
			wr1.queue_free()
			await frames(3)
			# gap 1.10 m between the walls: fits the body
			var wl2 := add_test_box(Vector3(j_gx, j_gy + 0.8, j_gz - 0.70), Vector3(2.4, 2.0, 0.3), "TestWallL2")
			var wr2 := add_test_box(Vector3(j_gx, j_gy + 0.8, j_gz + 0.70), Vector3(2.4, 2.0, 0.3), "TestWallR2")
			await frames(3)
			check(jn.segment_clear(j_a, j_b), "a gap wide enough for the body is accepted (1.10 m)")
			wl2.queue_free()
			wr2.queue_free()
			await frames(3)
		# a villager walks around the player who stands in the path
		var jk: Villager = vl_life.villager_named("Kito")
		var j_start := jn.named_point("road_north") + Vector3(0.0, 0.08, 0.0)
		jk.global_position = j_start
		jk.velocity = Vector3.ZERO
		jk.start_trip("plaza")
		await frames(2)
		var j_dir := jk._route[0] - j_start
		j_dir.y = 0.0
		j_dir = j_dir.normalized()
		var j_player_at := j_start + j_dir * 0.9
		player.teleport(Vector3(j_player_at.x, world.ground_height(j_player_at.x, j_player_at.z) + 0.1, j_player_at.z))
		await frames(3)
		jk._prev_pos = jk.global_position
		jk.set_physics_process(true)
		var j_min_p := 99.0
		var j_passed := false
		var j_max_step := 0.0
		var j_last := jk.global_position
		for jf in 540:
			await physics_frame
			j_min_p = minf(j_min_p, Vector2(jk.global_position.x - player.global_position.x, jk.global_position.z - player.global_position.z).length())
			j_max_step = maxf(j_max_step, Vector2(jk.global_position.x - j_last.x, jk.global_position.z - j_last.z).length())
			j_last = jk.global_position
			if (jk.global_position - j_start).dot(j_dir) > (player.global_position - j_start).dot(j_dir) + 0.5:
				j_passed = true
		jk.set_physics_process(false)
		check(j_passed, "a villager walks around the player who blocks the path")
		check(j_min_p > 0.55, "the villager keeps a body gap from the player (min %.2f m)" % j_min_p)
		check(j_max_step < 0.12, "no teleporting while walking around the player (largest step %.3f m)" % j_max_step)
		check(jk.destination == "plaza", "the villager keeps its destination after going around the player")
		player.teleport(world.get_spawn_position())
		await frames(3)
		# a villager walks around a static obstacle on its path
		jk.global_position = j_start
		jk.velocity = Vector3.ZERO
		jk.start_trip("plaza")
		await frames(2)
		var j_box_at := j_start + j_dir * 1.1
		var j_box := add_test_box(Vector3(j_box_at.x, world.ground_height(j_box_at.x, j_box_at.z) + 0.7, j_box_at.z), Vector3(0.7, 1.4, 0.7), "TestObstacle")
		await frames(3)
		jk._prev_pos = jk.global_position
		jk.set_physics_process(true)
		var j_min_b := 99.0
		var j_past := false
		var j_max_step2 := 0.0
		j_last = jk.global_position
		for jf2 in 600:
			await physics_frame
			j_min_b = minf(j_min_b, Vector2(jk.global_position.x - j_box_at.x, jk.global_position.z - j_box_at.z).length())
			j_max_step2 = maxf(j_max_step2, Vector2(jk.global_position.x - j_last.x, jk.global_position.z - j_last.z).length())
			j_last = jk.global_position
			if (jk.global_position - j_start).dot(j_dir) > (j_box_at - j_start).dot(j_dir) + 0.9:
				j_past = true
		jk.set_physics_process(false)
		j_box.queue_free()
		await frames(3)
		check(j_past, "a villager walks around a static obstacle on its path")
		check(j_min_b > 0.55, "the villager keeps clear of the obstacle (min %.2f m)" % j_min_b)
		check(j_max_step2 < 0.12, "no teleporting while walking around the obstacle (largest step %.3f m)" % j_max_step2)
		check(jk.destination == "plaza", "the villager keeps its destination after going around the obstacle")
		# two villagers meet head-on: both step aside and keep walking
		var ja: Villager = vl_life.villager_named("Kito")
		var jb: Villager = vl_life.villager_named("Nia")
		var sa2 := jn.named_point("road_north") + Vector3(0.0, 0.08, 0.0)
		ja.global_position = sa2
		ja.velocity = Vector3.ZERO
		ja.start_trip("plaza")
		await frames(2)
		var sb2 := sa2 + j_dir * 3.0
		sb2.y = world.ground_height(sb2.x, sb2.z) + 0.08
		jb.global_position = sb2
		jb.velocity = Vector3.ZERO
		jb.start_trip("road_north")
		await frames(2)
		ja.set_physics_process(true)
		jb.set_physics_process(true)
		var j_pair := 99.0
		for jf3 in 540:
			await physics_frame
			j_pair = minf(j_pair, Vector2(ja.global_position.x - jb.global_position.x, ja.global_position.z - jb.global_position.z).length())
		ja.set_physics_process(false)
		jb.set_physics_process(false)
		var ja_moved := Vector2(ja.global_position.x - sa2.x, ja.global_position.z - sa2.z).length()
		var jb_moved := Vector2(jb.global_position.x - sb2.x, jb.global_position.z - sb2.z).length()
		check(ja_moved > 2.0 and jb_moved > 2.0, "two villagers pass each other and both keep walking (%.1f m, %.1f m)" % [ja_moved, jb_moved])
		check(j_pair > 0.5, "two villagers stay apart while passing (min %.2f m)" % j_pair)
		check(ja.destination == "plaza" and jb.destination == "road_north", "both villagers keep their destination")
		# last resort: the small position correction is short and never a jump
		var jr: Villager = vl_life.villager_named("Toma")
		jr.global_position = j_start
		jr.velocity = Vector3.ZERO
		jr.start_trip("plaza")
		await frames(2)
		var j_before := jr.global_position
		jr._small_step()
		var j_step := Vector2(jr.global_position.x - j_before.x, jr.global_position.z - j_before.z).length()
		check(j_step > 0.0 and j_step <= Villager.LAST_STEP + 0.01, "last-resort correction is a small step (%.2f m, max %.2f m)" % [j_step, Villager.LAST_STEP])
		# villagers go back to their normal day
		vl_life.reset_day()
		await frames(3)

	# walking on uneven ground outside the village
	var spot := Vector2.ZERO
	var best_slope := 0.0
	for ix in 40:
		for iz in 40:
			var sx := village.position.x - 72.0 + ix * 3.6
			var sz := village.position.z - 72.0 + iz * 3.6
			if Vector2(sx, sz).distance_to(Vector2(village.position.x, village.position.z)) < 54.0:
				continue
			if world.ground_height(sx, sz) < world.terrain.sea_level + 2.0:
				continue
			var ssl := world.terrain.slope_at(sx, sz)
			if ssl > best_slope and ssl < 0.42:
				best_slope = ssl
				spot = Vector2(sx, sz)
	check(best_slope > 0.15, "found a hilly test spot (slope %.2f at %s)" % [best_slope, spot])
	# pick a clear walking direction away from trees and rocks that crosses a slope
	var chosen_yaw := 0.0
	var best_clear := -1.0
	var best_dh := -1.0
	for k in 8:
		var yaw_k := k * PI / 4.0
		var wdir := Vector3(-sin(yaw_k), 0.0, -cos(yaw_k))
		var cclear := 10.0
		for child in all_props():
			var prop := child as Node3D
			if prop == null:
				continue
			for tt in [0.5, 1.0, 1.5, 2.0, 2.5, 3.0]:
				var qpt: Vector3 = Vector3(spot.x, 0.0, spot.y) + wdir * float(tt)
				cclear = minf(cclear, Vector2(qpt.x - prop.position.x, qpt.z - prop.position.z).length())
		var end_h := world.ground_height(spot.x + wdir.x * 3.0, spot.y + wdir.z * 3.0)
		var dh := absf(end_h - world.ground_height(spot.x, spot.y))
		if cclear > 1.0 and dh > best_dh:
			best_dh = dh
			best_clear = cclear
			chosen_yaw = yaw_k
		elif cclear > best_clear and best_dh <= 0.0:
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

	# rough mobile budget for the village itself: count meshes and collision shapes (no phone here).
	# The huge island (terrain chunks, trees, rocks) is budgeted in section N.
	var meshes := count_meshes(village)
	var shapes := 0
	var pending: Array[Node] = [village]
	while not pending.is_empty():
		var nd: Node = pending.pop_back()
		if nd is CollisionShape3D:
			shapes += 1
		for ch in nd.get_children():
			pending.append(ch)
	# Budget raised from 1700 to 2100 in update 7: one two-storey house was added (about 320 meshes).
	check(meshes < 2100, "village mesh count stays in a mobile budget (%d meshes)" % meshes)
	check(shapes < 900, "village collision shape count stays in a mobile budget (%d shapes)" % shapes)
	print("  village: houses=%d stalls=%d fences=%d barrels=%d carts=%d meshes=%d shapes=%d" % [village.houses.size(), village.market_stalls.size(), village.fences.size(), village.barrels.size(), village.carts.size(), meshes, shapes])

	# ---------- K. update 006: graphics settings menu (quality, render scale, render distance) ----------
	var sm: SettingsMenu = game.get_node_or_null("UI/SettingsMenu") as SettingsMenu
	check(sm != null and sm.built, "settings menu node exists and is built")
	if sm != null and sm.built:
		var tc3: TouchControls = game.get_node("UI/TouchControls") as TouchControls
		var kwin := root as Window
		var kcam := root.get_camera_3d()
		var kenv: Environment = world.world_environment.environment
		var ksun: DirectionalLight3D = world.sun
		var k_before: Dictionary = sm.settings.duplicate()
		var k_btn := SettingsMenu.BTN_RECT
		check(k_btn.position.x < 40.0 and k_btn.position.y < 40.0 and k_btn.size.x >= 44.0 and k_btn.size.y >= 44.0, "settings button sits in the top-left corner and is finger sized (%s)" % k_btn)
		var k_home0 := tc3.stick_home()
		check(k_btn.get_center().distance_to(k_home0) > tc3.stick_radius() + 100.0, "settings button does not overlap the joystick")
		# touch tap on the button opens the panel; gameplay controls stop behind it
		tc3.visible = true
		touch_tap(k_btn.get_center(), 10)
		await frames(2)
		check(sm.is_open, "a touch on the top-left settings button opens the menu")
		check(tc3.blocked, "touch controls are blocked while the menu is open")
		var k_panel := sm.panel_rect()
		check(k_panel.position.x >= 0.0 and k_panel.position.y >= 0.0 and k_panel.end.x <= sm.size.x and k_panel.end.y <= sm.size.y, "the settings panel fits on the screen (%s in %s)" % [k_panel, sm.size])
		stick_push(tc3, 11, Vector2(0.0, -80.0))
		await frames(3)
		check(tc3.move == Vector2.ZERO, "the joystick does not move behind the open menu")
		stick_release(tc3, 11, Vector2(0.0, -80.0))
		await frames(2)
		# quality presets (Low / Medium / High) change MSAA and sun shadows and save
		touch_tap(sm.quality_rect(0).get_center(), 12)
		await frames(2)
		check(int(sm.settings["quality"]) == 0 and kwin.msaa_3d == Viewport.MSAA_DISABLED and not ksun.shadow_enabled, "Low quality turns MSAA and sun shadows off")
		check(int(GameSettings.load_settings(sm.save_path)["quality"]) == 0, "the quality choice is saved to the settings file")
		touch_tap(sm.quality_rect(1).get_center(), 13)
		await frames(2)
		check(int(sm.settings["quality"]) == 1 and kwin.msaa_3d == Viewport.MSAA_2X and ksun.shadow_enabled and ksun.directional_shadow_max_distance <= 45.0, "Medium quality uses 2x MSAA and short sun shadows")
		touch_tap(sm.quality_rect(2).get_center(), 14)
		await frames(2)
		check(int(sm.settings["quality"]) == 2 and kwin.msaa_3d == Viewport.MSAA_4X and ksun.shadow_enabled, "High quality uses 4x MSAA and long sun shadows")
		# render scale slider (drag on touch)
		var ktr := sm.scale_track_rect()
		var k_from := Vector2(ktr.position.x + ktr.size.x * 0.9, ktr.position.y + ktr.size.y * 0.5)
		var k_to := Vector2(ktr.position.x + ktr.size.x * 0.2, ktr.position.y + ktr.size.y * 0.5)
		touch_drag(15, k_from, k_to)
		await frames(2)
		near(float(sm.settings["render_scale"]), 0.6, 0.001, "render scale slider sets 60 %")
		near(kwin.scaling_3d_scale, 0.6, 0.001, "render scale is applied to the 3D viewport")
		near(float(GameSettings.load_settings(sm.save_path)["render_scale"]), 0.6, 0.001, "render scale is saved")
		# render distance slider (drag on touch): camera far plane + fog + shadow clamp
		var kdt := sm.distance_track_rect()
		var kd_from := Vector2(kdt.position.x + kdt.size.x * 0.5, kdt.position.y + kdt.size.y * 0.5)
		var kd_to := Vector2(kdt.position.x + kdt.size.x * 0.1, kdt.position.y + kdt.size.y * 0.5)
		touch_drag(16, kd_from, kd_to)
		await frames(2)
		var k_rd := float(sm.settings["render_distance"])
		var k_rd_want := snappedf(lerpf(GameSettings.RENDER_DISTANCE_MIN, GameSettings.RENDER_DISTANCE_MAX, 0.1), GameSettings.RENDER_DISTANCE_STEP)
		near(k_rd, k_rd_want, 0.01, "render distance slider sets %.0f m" % k_rd_want)
		near(kcam.far, k_rd, 0.01, "render distance is applied to the camera far plane")
		near(kenv.fog_depth_end, k_rd * GameSettings.FOG_END_FRACTION, 0.05, "far fog fades objects out before the far plane")
		near(kenv.fog_depth_begin, k_rd * GameSettings.FOG_BEGIN_FRACTION, 0.05, "fog starts at the set part of the render distance")
		near(ksun.directional_shadow_max_distance, minf(90.0, k_rd), 0.01, "sun shadow distance follows the render distance")
		near(float(GameSettings.load_settings(sm.save_path)["render_distance"]), k_rd, 0.01, "render distance is saved")
		# a fresh menu (simulates a game restart) loads the same saved settings
		var k_reload := SettingsMenu.new()
		k_reload.name = "SettingsReloadTest"
		(ui_parent(sm)).add_child(k_reload)
		k_reload.setup(world, kcam, kwin, sm.save_path)
		check(int(k_reload.settings["quality"]) == 2 and is_equal_approx(float(k_reload.settings["render_scale"]), 0.6) and is_equal_approx(float(k_reload.settings["render_distance"]), k_rd), "a fresh menu loads the saved settings after a restart")
		near(kwin.scaling_3d_scale, 0.6, 0.001, "saved render scale is applied again at start")
		near(kcam.far, k_rd, 0.01, "saved render distance is applied again at start")
		check(not k_reload.is_open, "the settings panel starts closed")
		check(bool(k_reload.settings.get("distant_tree_lod", false)) == true, "the Distant Tree LOD setting is saved and loaded with the other settings")
		k_reload.get_parent().remove_child(k_reload)
		k_reload.queue_free()
		await frames(2)
		# Distant Tree LOD (new in World Visual Overhaul 001): trees only
		var k_veg: VegetationSystem = world.vegetation
		check(sm.lod_toggle_rect().size.x >= 44.0 and sm.lod_toggle_rect().size.y >= 44.0 and sm.lod_toggle_rect().end.x <= k_panel.end.x and sm.lod_toggle_rect().position.y > sm.distance_track_rect().end.y and sm.lod_toggle_rect().end.y <= sm.close_button_rect().position.y, "the Distant Tree LOD toggle fits inside the settings panel above Close and is finger sized")
		check(bool(sm.settings["distant_tree_lod"]) and world.distant_tree_lod and k_veg.distant_tree_lod, "Distant Tree LOD is ON by default")
		var k_tree0: TreeObject = k_veg.trees[0]
		var k_rk0: RockObject = world.env_objects.rocks[0]
		var k_tnear0: MeshInstance3D = k_tree0.near_node
		var k_tfar0: MeshInstance3D = k_tree0.far_lod
		var k_rfar0: MeshInstance3D = k_rk0.far_lod
		check(k_tnear0 != null and k_tfar0 != null and is_equal_approx(k_tnear0.visibility_range_end, k_veg.lod_distance) and k_tfar0.visible and is_equal_approx(k_tfar0.visibility_range_begin, k_veg.lod_distance), "with Distant Tree LOD ON, far trees use the reduced far model after the LOD distance")
		touch_tap(sm.lod_toggle_rect().get_center(), 31)
		await frames(2)
		check(not bool(sm.settings["distant_tree_lod"]) and not bool(GameSettings.load_settings(sm.save_path)["distant_tree_lod"]), "tapping Distant Tree LOD turns it OFF and saves it")
		check(not world.distant_tree_lod and not k_veg.distant_tree_lod, "Distant Tree LOD OFF reaches the tree system")
		check(k_tnear0.visibility_range_end == 0.0 and not k_tfar0.visible, "with Distant Tree LOD OFF, trees keep their full-detail model at every distance (no far LOD)")
		check(k_rfar0.visible and is_equal_approx(k_rfar0.visibility_range_begin, world.env_objects.lod_distance) and k_rfar0.visibility_range_end > 0.0, "Distant Tree LOD OFF does not disable rock LOD or other systems")
		var k_rd_far: float = kcam.far if kcam != null else 360.0
		var k_cam3 := root.get_camera_3d()
		var k_vis_d: float = k_cam3.far if k_cam3 != null else k_rd_far
		var k_off_vis := 0
		for key in k_veg.chunks:
			if (k_veg.chunks[key] as Node3D).visible:
				k_off_vis += 1
		check(k_off_vis >= 1, "trees are still drawn near the player with Distant Tree LOD OFF (%d tree chunks visible)" % k_off_vis)
		touch_tap(sm.lod_toggle_rect().get_center(), 32)
		await frames(2)
		check(bool(sm.settings["distant_tree_lod"]) and world.distant_tree_lod and k_veg.distant_tree_lod, "tapping Distant Tree LOD again turns it back ON")
		check(is_equal_approx(k_tnear0.visibility_range_end, k_veg.lod_distance) and k_tfar0.visible and is_equal_approx(k_tfar0.visibility_range_begin, k_veg.lod_distance), "turning Distant Tree LOD back ON restores the near/far tree LOD ranges")
		check(bool(GameSettings.load_settings(sm.save_path)["distant_tree_lod"]), "Distant Tree LOD ON is saved")
		# close button returns to gameplay and the joystick works again
		touch_tap(sm.close_button_rect().get_center(), 17)
		await frames(2)
		check(not sm.is_open and not tc3.blocked, "Close returns to gameplay (menu closed, controls free)")
		stick_push(tc3, 21, Vector2(0.0, -80.0))
		await frames(3)
		check(tc3.move.length() > 0.5, "the joystick works again after closing the settings")
		stick_release(tc3, 21, Vector2(0.0, -80.0))
		await frames(2)
		check(tc3.move == Vector2.ZERO, "releasing the stick stops the move input")
		tc3.visible = false
		# PC mouse: click opens, X closes
		mouse_click(k_btn.get_center())
		await frames(2)
		check(sm.is_open, "a mouse click on the settings button opens the menu (PC)")
		mouse_click(sm.close_x_rect().get_center())
		await frames(2)
		check(not sm.is_open, "the X button closes the menu")
		# put the settings back the way they were before the test
		sm.settings = k_before.duplicate()
		GameSettings.apply(sm.settings, kwin, world, kcam)
		GameSettings.save_settings(sm.settings, sm.save_path)
		sm.queue_redraw()

	# ---------- L. update 007: lower air speed and the two-storey villager house ----------
	Input.action_release("move_forward")
	Input.action_release("move_back")
	Input.action_release("move_right")
	Input.action_release("run")
	player.teleport(world.get_spawn_position())
	rig.yaw = 0.0
	await frames(30)
	# Air movement: lower top speed in the air, lower rates, ground speeds untouched.
	check(is_equal_approx(player.walk_speed, 2.2) and is_equal_approx(player.run_speed, 6.5), "update 7: ground walk and run speeds are unchanged (2.2 / 6.5)")
	check(player.air_walk_speed < player.walk_speed and player.air_run_speed < player.run_speed, "update 7: air top speeds are lower than ground speeds (air %.1f / %.1f, ground %.1f / %.1f)" % [player.air_walk_speed, player.air_run_speed, player.walk_speed, player.run_speed])
	check(player.air_acceleration < player.acceleration and player.air_deceleration < player.deceleration, "update 7: air rates are lower than ground rates (air %.1f / %.1f, ground %.1f / %.1f)" % [player.air_acceleration, player.air_deceleration, player.acceleration, player.deceleration])
	var l_jump := InputEventAction.new()
	l_jump.action = "jump"
	l_jump.pressed = true
	# (A) hold forward + RUN in the air: slower than running, settles at the air run speed
	Input.action_press("move_forward")
	Input.action_press("run")
	await frames(80)
	near(player.horizontal_speed, player.run_speed, 0.33, "update 7: full run speed on the ground before the jump")
	var l_p0 := player.global_position
	root.push_input(l_jump, true)
	await physics_frame
	check(player.state == &"air", "update 7: jump starts for the air speed check")
	await frames(26)
	var l_air_speed := player.horizontal_speed
	var l_air_pos := player.global_position
	check(player.state == &"air", "update 7: still in the air for the air speed check")
	check(l_air_speed < player.run_speed - 0.8, "update 7: holding forward + RUN in the air is slower than running (%.2f m/s vs %.2f)" % [l_air_speed, player.run_speed])
	near(l_air_speed, player.air_run_speed, 0.25, "update 7: holding forward in the air settles at the air run speed")
	var l_air_dist := Vector2(l_air_pos.x - l_p0.x, l_air_pos.z - l_p0.z).length()
	check(l_air_dist < 2.4, "update 7: a held direction in the air covers less ground (%.2f m in 0.45 s)" % l_air_dist)
	# release the stick in the air: loose momentum drops off
	Input.action_release("move_forward")
	var l_before_rel := player.horizontal_speed
	await frames(10)
	var l_after_rel := player.horizontal_speed
	check(l_after_rel < l_before_rel - 0.7, "update 7: releasing the stick in the air reduces horizontal momentum (%.2f -> %.2f m/s in 0.17 s)" % [l_before_rel, l_after_rel])
	Input.action_release("run")
	await frames(70)
	# (B) hold forward without RUN in the air: slower than walking, air control still works
	player.teleport(world.get_spawn_position())
	rig.yaw = 0.0
	await frames(30)
	Input.action_press("move_forward")
	await frames(50)
	near(player.horizontal_speed, player.walk_speed, 0.2, "update 7: ground walk speed before the walk jump")
	root.push_input(l_jump, true)
	await physics_frame
	await frames(24)
	check(player.state == &"air", "update 7: still in the air for the walk jump check")
	check(player.horizontal_speed < player.walk_speed - 0.25, "update 7: holding forward without RUN in the air is slower than walking (%.2f m/s vs %.2f)" % [player.horizontal_speed, player.walk_speed])
	near(player.horizontal_speed, player.air_walk_speed, 0.15, "update 7: held direction in the air settles at the air walk speed")
	var l_vx0 := player.velocity.x
	Input.action_press("move_right")
	await frames(8)
	check(player.velocity.x > l_vx0 + 0.2 and player.velocity.x < player.air_run_speed, "update 7: air control still steers sideways (vx %.2f -> %.2f)" % [l_vx0, player.velocity.x])
	Input.action_release("move_right")
	Input.action_release("move_forward")
	await frames(80)
	# landing gives the normal ground speeds back (walk, then RUN)
	Input.action_press("move_forward")
	await frames(50)
	near(player.horizontal_speed, player.walk_speed, 0.2, "update 7: ground walk speed is back after the air tests")
	Input.action_press("run")
	await frames(50)
	near(player.horizontal_speed, player.run_speed, 0.33, "update 7: ground run speed is back after the air tests")
	Input.action_release("move_forward")
	Input.action_release("run")
	await frames(40)
	check(player.is_on_floor() and player.state == &"idle", "update 7: player is idle on the floor after the air tests")

	# (C) two-storey villager house
	var l_scene: PackedScene = load("res://scenes/village/two_storey_house.tscn") if ResourceLoader.exists("res://scenes/village/two_storey_house.tscn") else null
	check(l_scene != null and village.two_storey_houses.size() == 1, "update 7: two-storey house scene exists and is placed in the village")
	var l_th: TwoStoreyHouse = village.two_storey_houses[0] if village.two_storey_houses.size() > 0 else null
	if l_th != null:
		# park the villagers while the player walks in and around the new house
		if vl_life != null and vl_life.built:
			vl_life.set_paused(true)
			for l_vi in vl_life.npcs.size():
				vl_life.npcs[l_vi].global_position = village.get_marker("road_north") + Vector3(1.2 + l_vi * 0.12, 0.3, 0.0)
			await frames(3)
		check(absf(l_th.global_position.y - world.ground_height(l_th.global_position.x, l_th.global_position.z)) < 0.06, "update 7: two-storey house sits on the village ground")
		check(l_th.width >= 9.0 and l_th.depth >= 7.0 and l_th.wall_height >= 6.0, "update 7: two-storey house is larger than the small houses (%.1f x %.1f m, %.1f m tall)" % [l_th.width, l_th.depth, l_th.wall_height])
		check(l_th.FLOOR2_TOP >= 3.0 and (l_th.FLOOR2_TOP - l_th.SLAB_T) >= 2.6 and (l_th.wall_height - l_th.FLOOR2_TOP) >= 2.6, "update 7: floor-to-floor clearance fits a person on both floors (ground %.2f m, upper %.2f m)" % [l_th.FLOOR2_TOP - l_th.SLAB_T, l_th.wall_height - l_th.FLOOR2_TOP])
		# structure and furniture are separate nodes; every furniture item is its own pivot
		var l_st := l_th.get_node_or_null("Structure") as Node3D
		var l_fu := l_th.get_node_or_null("Furniture") as Node3D
		check(l_st != null and l_fu != null and l_st != l_fu, "update 7: building structure and furniture live in separate nodes")
		var l_items_ok := l_th.furniture_items.size() >= 12
		for l_item in l_th.furniture_items:
			if l_item == null or l_item.get_parent() != l_fu or count_meshes(l_item) < 2 or l_st.is_ancestor_of(l_item):
				l_items_ok = false
		check(l_items_ok, "update 7: every furniture object is an independent pivot under Furniture (%d items)" % l_th.furniture_items.size())
		var l_st_meshes := count_meshes(l_st) if l_st != null else 0
		check(l_st_meshes >= 100, "update 7: the structure has its own walls, floors, ceiling, windows and roof meshes (%d meshes)" % l_st_meshes)
		# reusable furniture kinds requested: beds, chairs/tables, wardrobe, bathroom objects
		var l_need := ["BedA", "BedB", "Table", "TableUp", "Wardrobe", "Shower", "Toilet", "Sink"]
		var l_need_ok := true
		var l_chairs := 0
		for l_nm in l_need:
			if l_th.furniture_named(l_nm) == null:
				l_need_ok = false
				print("  missing reusable furniture: ", l_nm)
		for l_tb in ["Table", "TableUp"]:
			var l_tn := l_th.furniture_named(l_tb)
			if l_tn != null:
				for l_ch in l_tn.get_children():
					if String(l_ch.name).begins_with("Chair"):
						l_chairs += 1
		check(l_need_ok and l_chairs >= 4, "update 7: beds, tables with chairs, wardrobe and bathroom objects are separate reusable items")
		# furniture can be removed without touching the structure (fresh temporary house)
		if l_scene != null:
			var l_tmp := l_scene.instantiate() as TwoStoreyHouse
			var l_tx := village.position.x + 40.0
			var l_tz := village.position.z
			l_tmp.position = Vector3(l_tx, world.ground_height(l_tx, l_tz), l_tz)
			game.add_child(l_tmp)
			await frames(2)
			var l_tmp_st := l_tmp.get_node("Structure") as Node3D
			var l_tmp_before := count_meshes(l_tmp_st)
			var l_tmp_item := l_tmp.furniture_named("Table")
			var l_tmp_item_ok := l_tmp_item != null and count_meshes(l_tmp_item) > 3 and not l_tmp_st.is_ancestor_of(l_tmp_item)
			if l_tmp_item != null:
				l_tmp_item.queue_free()
			await frames(3)
			check(l_tmp_item_ok and not is_instance_valid(l_tmp_item) and count_meshes(l_tmp_st) == l_tmp_before, "update 7: removing one furniture item leaves the building structure unchanged (%d structure meshes)" % l_tmp_before)
			game.remove_child(l_tmp)
			l_tmp.queue_free()
			await frames(2)
		# floors: ground floor ceiling, upper floor slab and its stairwell opening
		var l_pq := PhysicsRayQueryParameters3D.create(l_th.to_global(Vector3(-1.0, 0.3, 1.8)), l_th.to_global(Vector3(-1.0, 6.0, 1.8)))
		l_pq.exclude = terrain_excl([player.get_rid()])
		var l_ph := pspace.intersect_ray(l_pq)
		var l_ceil_y := l_th.to_local(l_ph["position"] as Vector3).y if not l_ph.is_empty() else -1.0
		check(l_ceil_y > 2.9 and l_ceil_y < 3.4, "update 7: ground floor has a solid ceiling slab above head height (at %.2f m)" % l_ceil_y)
		var l_pq2 := PhysicsRayQueryParameters3D.create(l_th.to_global(Vector3(0.0, l_th.FLOOR2_TOP + 0.25, 0.5)), l_th.to_global(Vector3(0.0, 9.0, 0.5)))
		l_pq2.exclude = terrain_excl([player.get_rid()])
		var l_ph2 := pspace.intersect_ray(l_pq2)
		var l_roof_y := l_th.to_local(l_ph2["position"] as Vector3).y if not l_ph2.is_empty() else -1.0
		check(l_roof_y - l_th.FLOOR2_TOP >= 2.7, "update 7: upper floor has a clear ceiling and roof above it (%.2f m above the floor)" % (l_roof_y - l_th.FLOOR2_TOP))
		var l_open_z := (l_th.stair_top_z + l_th.OPEN_Z1) * 0.5
		var l_pq3 := PhysicsRayQueryParameters3D.create(l_th.to_global(Vector3(l_th.stair_cx, 5.0, l_open_z)), l_th.to_global(Vector3(l_th.stair_cx, 0.0, l_open_z)))
		l_pq3.exclude = terrain_excl([player.get_rid()])
		var l_ph3 := pspace.intersect_ray(l_pq3)
		var l_open_y := l_th.to_local(l_ph3["position"] as Vector3).y if not l_ph3.is_empty() else -1.0
		check(l_open_y > 0.5 and l_open_y < 3.1, "update 7: the upper floor has a stairwell opening over the stairs (hit at %.2f m, no slab)" % l_open_y)
		# windows on both floors (glass panes)
		var l_glass := VillageUtil.mat(TwoStoreyHouse.GLASS)
		var l_glass_low := 0
		var l_glass_up := 0
		if l_st != null:
			var l_stack: Array[Node] = [l_st]
			while not l_stack.is_empty():
				var l_cur: Node = l_stack.pop_back()
				if l_cur is MeshInstance3D and (l_cur as MeshInstance3D).material_override == l_glass:
					if l_th.to_local((l_cur as Node3D).global_position).y > l_th.FLOOR2_TOP - 0.5:
						l_glass_up += 1
					else:
						l_glass_low += 1
				for l_cc in l_cur.get_children():
					l_stack.append(l_cc)
		check(l_glass_low >= 5 and l_glass_up >= 5, "update 7: the house has windows on both floors (ground %d, upper %d panes)" % [l_glass_low, l_glass_up])
		# doors: front, back and bathroom door are real hinged VillageDoor scenes
		var l_doors_ok := l_th.door is VillageDoor and l_th.back_door is VillageDoor and l_th.bath_door is VillageDoor
		for l_dd in [l_th.door, l_th.back_door, l_th.bath_door]:
			var l_dc := l_dd as VillageDoor
			if l_dc == null or l_dc.get_parent() != l_th or not l_dc.is_in_group("interactable") or not l_dc.is_in_group("doors"):
				l_doors_ok = false
		check(l_doors_ok, "update 7: front door, back door and bathroom door are interactive hinged doors")
		# press E / USE at the front door, walk in and out, then close it again
		l_th.door.close_door()
		player.teleport(l_th.door_outside() + Vector3(0.0, 0.1, 0.0))
		var l_in_dir := -l_th.global_transform.basis.z
		var l_in_yaw := atan2(-l_in_dir.x, -l_in_dir.z)
		rig.yaw = l_in_yaw
		await frames(30)
		var l_use := InputEventAction.new()
		l_use.action = "interact"
		l_use.pressed = true
		root.push_input(l_use, true)
		await frames(45)
		check(l_th.door.is_open, "update 7: E/USE opens the front door of the two-storey house")
		Input.action_press("move_forward")
		await frames(110)
		Input.action_release("move_forward")
		await frames(10)
		var l_lp := l_th.to_local(player.global_position)
		check(l_lp.z < l_th.depth * 0.5 - 0.6 and absf(l_lp.x) < 0.7 and l_lp.y < 0.3, "update 7: player walks into the ground floor through the front door (local %s)" % l_lp)
		rig.yaw = atan2(l_in_dir.x, l_in_dir.z)
		await frames(20)
		Input.action_press("move_forward")
		await frames(100)
		Input.action_release("move_forward")
		await frames(20)
		l_lp = l_th.to_local(player.global_position)
		check(l_lp.z > l_th.depth * 0.5 + 0.5 and absf(l_lp.x) < 0.8, "update 7: player walks out of the house again (local %s)" % l_lp)
		var l_close := InputEventKey.new()
		l_close.physical_keycode = KEY_E
		l_close.keycode = KEY_E
		l_close.pressed = true
		root.push_input(l_close, true)
		await frames(45)
		check(not l_th.door.is_open and absf(wrapf(l_th.door.rotation.y, -PI, PI)) < 0.05, "update 7: pressing E/USE again closes the front door again")
		# back door: closed leaf blocks the back doorway, open gives a clear way
		l_th.back_door.close_door()
		await frames(40)
		var l_bq1 := PhysicsRayQueryParameters3D.create(l_th.to_global(Vector3(0.0, 1.1, -l_th.depth * 0.5 - 1.5)), l_th.to_global(Vector3(0.0, 1.1, -l_th.depth * 0.5 + 0.6)))
		l_bq1.exclude = terrain_excl([player.get_rid()])
		var l_bh1 := pspace.intersect_ray(l_bq1)
		l_th.back_door.open_door()
		await frames(40)
		var l_bq2 := PhysicsRayQueryParameters3D.create(l_th.to_global(Vector3(0.0, 1.1, -l_th.depth * 0.5 - 1.5)), l_th.to_global(Vector3(0.0, 1.1, -l_th.depth * 0.5 + 0.6)))
		l_bq2.exclude = terrain_excl([player.get_rid()])
		var l_bh2 := pspace.intersect_ray(l_bq2)
		check(not l_bh1.is_empty() and l_bh1.get("collider") == l_th.back_door and l_bh2.is_empty(), "update 7: the back door blocks when closed and is clear when open")
		l_th.back_door.close_door()
		await frames(40)
		# bathroom: compact room with partition walls, its own door, shower, toilet and sink
		var l_bath_ok := true
		for l_bn in ["Shower", "Toilet", "Sink"]:
			var l_bi := l_th.furniture_named(l_bn)
			if l_bi == null:
				l_bath_ok = false
				continue
			var l_bl := l_th.to_local(l_bi.global_position)
			if l_bl.x > l_th.bath_x + 0.03 or l_bl.z > l_th.bath_z + 0.03 or l_bl.x < -l_th.ix or l_bl.z < -l_th.iz:
				l_bath_ok = false
				print("  bathroom item outside the room: ", l_bn, " ", l_bl)
		check(l_bath_ok, "update 7: shower, toilet and sink sit inside the compact bathroom (%.1f x %.1f m)" % [TwoStoreyHouse.BATH_W, TwoStoreyHouse.BATH_D])
		check(is_equal_approx(l_th.bath_x, -l_th.ix + TwoStoreyHouse.BATH_W) and is_equal_approx(l_th.bath_z, -l_th.iz + TwoStoreyHouse.BATH_D), "update 7: bathroom is a compact corner room with structure partition walls")
		l_th.bath_door.open_door()
		player.teleport(l_th.to_global(Vector3(l_th.bath_door_x + 0.045, 0.0, l_th.bath_z + 0.9)) + Vector3(0.0, 0.1, 0.0))
		rig.yaw = l_in_yaw
		await frames(30)
		Input.action_press("move_forward")
		await frames(60)
		Input.action_release("move_forward")
		await frames(10)
		var l_blp := l_th.to_local(player.global_position)
		check(l_blp.z < l_th.bath_z - 0.25 and l_blp.x < l_th.bath_x and l_blp.x > -l_th.ix and l_blp.y < 0.3, "update 7: player walks through the bathroom door into the bathroom (local %s)" % l_blp)
		rig.yaw = atan2(l_in_dir.x, l_in_dir.z)
		await frames(20)
		Input.action_press("move_forward")
		await frames(70)
		Input.action_release("move_forward")
		await frames(10)
		l_th.bath_door.close_door()
		await frames(40)
		# warm interior lights, cheap settings (no shadows)
		var l_lights_ok := l_th.interior_lights.size() >= 2
		for l_ol in l_th.interior_lights:
			if l_ol.shadow_enabled or l_ol.omni_range > 5.5 or l_ol.light_energy < 0.5 or l_ol.light_energy > 1.5:
				l_lights_ok = false
		check(l_lights_ok, "update 7: both floors have warm interior lights with cheap settings (lights=%d)" % l_th.interior_lights.size())
		# staircase: the player walks up to the upper floor and back down, on the floor the whole way
		player.teleport(l_th.stair_base_point() + Vector3(0.0, 0.1, 0.0))
		var l_up_dir := l_th.to_global(Vector3(0.0, 0.0, -10.0)) - l_th.to_global(Vector3.ZERO)
		l_up_dir.y = 0.0
		var l_up_yaw := atan2(-l_up_dir.x, -l_up_dir.z)
		rig.yaw = l_up_yaw
		await frames(30)
		Input.action_press("move_forward")
		var l_max_y := 0.0
		var l_prev_y := l_th.to_local(player.global_position).y
		var l_max_rise := 0.0
		var l_stairs_grounded := true
		for l_sf in 280:
			await physics_frame
			var l_sl := l_th.to_local(player.global_position)
			l_max_y = maxf(l_max_y, l_sl.y)
			l_max_rise = maxf(l_max_rise, l_sl.y - l_prev_y)
			l_prev_y = l_sl.y
			if not player.is_on_floor():
				l_stairs_grounded = false
		Input.action_release("move_forward")
		await frames(15)
		var l_top_lp := l_th.to_local(player.global_position)
		check(l_top_lp.y >= l_th.FLOOR2_TOP - 0.05 and l_top_lp.z < l_th.stair_top_z - 0.1, "update 7: player walks up the staircase onto the upper floor (local %s)" % l_top_lp)
		check(l_stairs_grounded and l_max_rise < 0.11, "update 7: the stair walk is smooth and stays on the floor (largest height step %.3f m per frame)" % l_max_rise)
		rig.yaw = atan2(l_up_dir.x, l_up_dir.z)
		await frames(25)
		Input.action_press("move_forward")
		await frames(290)
		Input.action_release("move_forward")
		await frames(15)
		var l_down_lp := l_th.to_local(player.global_position)
		check(l_down_lp.y < 0.2 and l_down_lp.z > l_th.stair_bot_z and player.is_on_floor(), "update 7: player walks down the staircase back to the ground floor (local %s)" % l_down_lp)
		# upper floor is solid: standing there without falling through
		player.teleport(l_th.upstairs_center() + Vector3(0.0, 0.3, 0.0))
		await frames(40)
		var l_up_lp := l_th.to_local(player.global_position)
		check(player.is_on_floor() and absf(l_up_lp.y - l_th.FLOOR2_TOP) < 0.1 and absf(l_up_lp.z - 0.5) < 0.4, "update 7: the upper floor is solid under the player (local %s)" % l_up_lp)
		# village path graph: ground floor, stairs and upper floor are connected
		var l_nav: VillageNav = vl_life.nav if vl_life != null else null
		if l_nav != null:
			var l_keys := ["house_6_door", "house_6_back_door", "house_6_inside", "house_6_stair_front", "house_6_stair_base", "house_6_stair_top", "house_6_landing", "house_6_upstairs"]
			var l_keys_ok := true
			for l_k in l_keys:
				if not l_nav.has_named(l_k):
					l_keys_ok = false
					print("  missing nav node: ", l_k)
			check(l_keys_ok, "update 7: path graph has door, inside, stair and upstairs nodes for the two-storey house")
			var l_r1: PackedVector3Array = l_nav.route(l_nav.named_point("spawn"), l_nav.named_point("house_6_door"))
			var l_r2: PackedVector3Array = l_nav.route(l_nav.named_point("house_6_door"), l_nav.named_point("house_6_upstairs"))
			var l_r3: PackedVector3Array = l_nav.route(l_nav.named_point("house_6_upstairs"), l_nav.named_point("spawn"))
			var l_hi := 0
			for l_pt in l_r2:
				if l_pt.y > l_nav.named_point("house_6_door").y + 2.0:
					l_hi += 1
			check(l_r1.size() > 0 and l_r2.size() >= 3 and l_hi >= 1 and l_r3.size() > 0, "update 7: path graph routes from the plaza to the house and up the stairs to the upper floor (steps %d, upper points %d)" % [l_r2.size(), l_hi])
			var l_up_pt := l_nav.named_point("house_6_upstairs")
			near(l_up_pt.y, world.ground_height(l_up_pt.x, l_up_pt.z) + l_th.FLOOR2_TOP, 0.06, "update 7: upstairs nav node is at upper floor height")
			check(l_nav.segment_clear(l_nav.named_point("house_6_stair_base"), l_nav.named_point("house_6_stair_top")), "update 7: the staircase fits the villager body capsule (future villager navigation)")
		if vl_life != null and vl_life.built:
			vl_life.reset_day()
			await frames(3)
		# existing things keep working next to the new house
		check(village.houses.size() == 5 and vl_life.npcs.size() == 8, "update 7: the five small houses and eight villagers are unchanged")
		check(game.get_node_or_null("Player/CameraRig") != null and game.get_node_or_null("UI/TouchControls") != null, "update 7: camera rig and mobile controls are present")
	# ---------- M. update 008: camera modes, back door fix, modular staircase ----------
	var m_ui_tc: TouchControls = game.get_node("UI/TouchControls") as TouchControls
	var m_avatar := player.get_node_or_null("Avatar") as Node3D
	var m_cam := root.get_camera_3d()
	var m_hint: Label = game.get_node("UI/Hint") as Label
	# start clean: normal third person, on the spawn point
	Input.action_release("move_forward")
	Input.action_release("move_right")
	rig.set_mode(CameraRig.Mode.THIRD)
	rig.yaw = 0.0
	rig.pitch = -0.32
	player.teleport(world.get_spawn_position())
	await frames(60)
	await proc_frames(8)
	check(rig.mode == CameraRig.Mode.THIRD and not rig.is_first_person() and not rig.is_shift_lock(), "update 8: game is in normal third-person mode by default")
	check(m_avatar.visible and m_cam.global_position.distance_to(player.global_position) > 2.0, "update 8: third-person camera stays behind the player with the avatar visible")
	check(not m_hint.text.contains("FIRST PERSON") and not m_hint.text.contains("SHIFT LOCK ON"), "update 8: no camera mode text in normal third person")

	# temporary touch layer, bound the same way as on a phone (real signals)
	var m_tc := TouchControls.new()
	root.add_child(m_tc)
	m_tc.position = Vector2.ZERO
	m_tc.size = Vector2(1280.0, 720.0)
	pin.bind_touch(m_tc)
	await proc_frames(2)

	# first-person: V key switches, camera sits at eye level, avatar hidden
	var m_vkey := InputEventKey.new()
	m_vkey.physical_keycode = KEY_V
	m_vkey.keycode = KEY_V
	m_vkey.pressed = true
	root.push_input(m_vkey, true)
	await frames(2)
	check(rig.is_first_person() and not rig.is_shift_lock(), "update 8: V switches to first-person mode")
	await frames(30)
	await proc_frames(10)
	var m_eye := player.global_position + Vector3(0.0, rig.eye_height, 0.0)
	check(m_cam.global_position.distance_to(m_eye) < 0.08, "update 8: first-person camera sits at the character's eye level (%.3f m from the eye point)" % m_cam.global_position.distance_to(m_eye))
	check(not m_avatar.visible, "update 8: avatar is hidden in first person, so the head cannot clip into the camera")
	check(m_ui_tc.view_on and not m_ui_tc.lock_on and m_hint.text.contains("FIRST PERSON"), "update 8: first-person mode is shown on the touch button and the hint")
	var m_fwd := -m_cam.global_transform.basis.z
	check(Vector3(m_fwd.x, 0.0, m_fwd.z).normalized().dot(Vector3(-sin(rig.yaw), 0.0, -cos(rig.yaw))) > 0.95, "update 8: first-person camera looks along the camera yaw")
	check(absf(angle_difference(player.facing_yaw, rig.yaw + PI)) < 0.12, "update 8: character faces the camera's horizontal direction in first person")
	# camera-relative movement in first person (strafe right), character keeps facing the camera
	Input.action_press("move_right")
	await frames(45)
	Input.action_release("move_right")
	var m_md := player.global_position - m_eye
	check(Vector3(m_md.x, 0.0, m_md.z).length() > 0.8 and Vector3(m_md.x, 0.0, m_md.z).normalized().dot(Vector3(cos(rig.yaw), 0.0, -sin(rig.yaw))) > 0.95, "update 8: first-person movement is camera-relative (strafe right)")
	check(absf(angle_difference(player.facing_yaw, rig.yaw + PI)) < 0.15, "update 8: character keeps facing the camera while strafing in first person")
	await frames(30)
	# jumping still works in first person
	player.queue_jump()
	await frames(18)
	check(player.state == &"air", "update 8: jumping still works in first-person mode (state %s)" % player.state)
	await frames(110)
	check(player.is_on_floor() and player.state == &"idle", "update 8: player lands normally in first-person mode")
	# touch drag rotates the camera in first person
	var m_yaw_fp := rig.yaw
	touch_drag(31, Vector2(640.0, 320.0), Vector2(700.0, 320.0))
	await proc_frames(3)
	near(wrapf(rig.yaw - m_yaw_fp, -PI, PI), -60.0 * rig.look_sensitivity, 0.01, "update 8: touch drag rotates the camera in first-person mode")
	await frames(25)
	check(absf(angle_difference(player.facing_yaw, rig.yaw + PI)) < 0.15, "update 8: character turns with the touch-rotated camera in first person")

	# smooth first-person -> third-person transition using the on-screen 3P/1P button
	var m_cam_near_eye := m_cam.global_position.distance_to(player.global_position + Vector3(0.0, rig.eye_height, 0.0))
	touch_tap(m_tc.view_center(), 32)
	await frames(2)
	var m_cam_mid := m_cam.global_position.distance_to(player.global_position + Vector3(0.0, rig.eye_height, 0.0))
	check(rig.mode == CameraRig.Mode.THIRD, "update 8: the on-screen 3P/1P button switches back to third person")
	check(m_cam_near_eye < 0.1 and m_cam_mid > 0.15 and m_cam_mid < rig.distance * 0.75, "update 8: first-person to third-person camera move is smooth, not an instant jump (%.2f m after 2 frames)" % m_cam_mid)
	await frames(45)
	await proc_frames(6)
	check(m_cam.global_position.distance_to(player.global_position) > 2.0 and m_avatar.visible and not m_ui_tc.view_on, "update 8: normal third-person camera is restored after switching back")
	# normal third person: character turns to the move direction (not locked to camera)
	rig.yaw = 0.0
	player.teleport(world.get_spawn_position())
	await frames(30)
	Input.action_press("move_right")
	await frames(35)
	Input.action_release("move_right")
	check(absf(angle_difference(player.facing_yaw, PI * 0.5)) < 0.25 and absf(angle_difference(player.facing_yaw, rig.yaw + PI)) > 0.8, "update 8: normal third-person facing the move direction still works (not camera-locked)")
	await frames(30)

	# Shift Lock: on-screen LOCK button turns it on, camera behind the character, indicator shown
	rig.yaw = 0.0
	player.teleport(world.get_spawn_position())
	await frames(30)
	touch_tap(m_tc.lock_center(), 33)
	await frames(3)
	check(rig.is_shift_lock() and not rig.is_first_person(), "update 8: the on-screen LOCK button turns Shift Lock on")
	check(m_ui_tc.lock_on and not m_ui_tc.view_on and m_hint.text.contains("SHIFT LOCK ON"), "update 8: Shift Lock is clearly indicated (amber LOCK button, mode text and hint)")
	await frames(40)
	var m_to_cam := m_cam.global_position - player.global_position
	m_to_cam.y = 0.0
	var m_face := Vector3(sin(player.facing_yaw), 0.0, cos(player.facing_yaw))
	check(m_to_cam.length() > 1.5 and m_to_cam.normalized().dot(m_face) < -0.9, "update 8: Shift Lock camera sits behind the character")
	check(absf(angle_difference(player.facing_yaw, rig.yaw + PI)) < 0.12, "update 8: character faces the camera direction in Shift Lock while idle")
	# camera-relative movement in Shift Lock (strafe right), facing stays locked to the camera
	Input.action_press("move_right")
	await frames(45)
	Input.action_release("move_right")
	var m_sl_d := player.global_position - world.get_spawn_position()
	check(Vector3(m_sl_d.x, 0.0, m_sl_d.z).length() > 0.8 and Vector3(m_sl_d.x, 0.0, m_sl_d.z).normalized().dot(Vector3(cos(rig.yaw), 0.0, -sin(rig.yaw))) > 0.95, "update 8: Shift Lock movement follows the camera direction")
	check(absf(angle_difference(player.facing_yaw, rig.yaw + PI)) < 0.15, "update 8: character keeps facing the camera while strafing in Shift Lock")
	await frames(20)
	# touch drag rotates the camera in Shift Lock; character follows
	var m_yaw_sl := rig.yaw
	touch_drag(34, Vector2(640.0, 320.0), Vector2(580.0, 320.0))
	await proc_frames(3)
	near(wrapf(rig.yaw - m_yaw_sl, -PI, PI), 60.0 * rig.look_sensitivity, 0.01, "update 8: touch drag rotates the camera in Shift Lock")
	await frames(25)
	check(absf(angle_difference(player.facing_yaw, rig.yaw + PI)) < 0.15, "update 8: character turns with the camera after a Shift Lock touch drag")
	# camera is still behind the character after the turn
	var m_to_cam2 := m_cam.global_position - player.global_position
	m_to_cam2.y = 0.0
	check(m_to_cam2.normalized().dot(Vector3(sin(player.facing_yaw), 0.0, cos(player.facing_yaw))) < -0.9, "update 8: Shift Lock camera stays behind the character after turning")
	# disable: back to normal third person, indicator clears
	touch_tap(m_tc.lock_center(), 35)
	await frames(3)
	check(rig.mode == CameraRig.Mode.THIRD and not m_ui_tc.lock_on and not m_hint.text.contains("SHIFT LOCK ON"), "update 8: LOCK button again turns Shift Lock off and restores normal third person")

	# Shift Lock and first-person work together (no conflict)
	rig.set_mode(CameraRig.Mode.FIRST)
	await frames(35)
	touch_tap(m_tc.lock_center(), 36)
	await frames(3)
	check(rig.is_shift_lock() and not rig.is_first_person() and m_ui_tc.lock_on and not m_ui_tc.view_on, "update 8: LOCK from first person switches to Shift Lock without conflict")
	await frames(35)
	await proc_frames(6)
	check(m_avatar.visible and m_cam.global_position.distance_to(player.global_position) > 2.0, "update 8: Shift Lock from first person pulls the camera back behind the character and shows the avatar")
	touch_tap(m_tc.view_center(), 37)
	await frames(3)
	check(rig.is_first_person() and not rig.is_shift_lock() and m_ui_tc.view_on and not m_ui_tc.lock_on, "update 8: 3P/1P from Shift Lock switches to first person and turns Shift Lock off")
	await frames(35)
	await proc_frames(8)
	check(not m_avatar.visible and m_cam.global_position.distance_to(player.global_position + Vector3(0.0, rig.eye_height, 0.0)) < 0.08, "update 8: first-person camera goes back to eye level after Shift Lock")
	# back to normal third person for the rest of the checks
	touch_tap(m_tc.view_center(), 38)
	await frames(40)
	await proc_frames(6)
	check(rig.mode == CameraRig.Mode.THIRD and m_avatar.visible and not m_ui_tc.view_on and not m_ui_tc.lock_on, "update 8: gone back to normal third person after the camera mode checks")

	# camera buttons do not overlap the joystick, action buttons or the settings button
	var m_ui_ok := true
	for m_sz in [Vector2(1280.0, 720.0), Vector2(720.0, 1280.0), Vector2(800.0, 480.0), Vector2(2400.0, 1080.0)]:
		var m_pr := TouchControls.new()
		m_pr.size = m_sz
		var m_r := m_pr.button_radius()
		var m_pts := {
			"stick": m_pr.stick_home(), "jump": m_pr.jump_center(), "run": m_pr.run_center(),
			"use": m_pr.interact_center(), "view": m_pr.view_center(), "lock": m_pr.lock_center(),
			"fast": m_pr.fast_center(),
		}
		var m_names := m_pts.keys()
		for m_i in m_names.size():
			var m_p: Vector2 = m_pts[m_names[m_i]]
			# inside the screen (touch area = 1.25 * radius, stick grab = 1.5 * radius)
			var m_touch_r := (m_r * 1.5 if m_names[m_i] == "stick" else m_r * 1.25)
			if m_p.x - m_touch_r < 0.0 or m_p.x + m_touch_r > m_sz.x or m_p.y - m_touch_r < 0.0 or m_p.y + m_touch_r > m_sz.y:
				m_ui_ok = false
				print("  touch circle off screen: ", m_names[m_i], " at ", m_p, " size ", m_sz)
			for m_j in range(m_i + 1, m_names.size()):
				var m_q2: Vector2 = m_pts[m_names[m_j]]
				if m_p.distance_to(m_q2) < m_r * 2.5:
					m_ui_ok = false
					print("  touch buttons overlap: ", m_names[m_i], " / ", m_names[m_j], " size ", m_sz)
			# settings button rect (top-left)
			var m_near := Vector2(clampf(m_p.x, SettingsMenu.BTN_RECT.position.x, SettingsMenu.BTN_RECT.end.x),
				clampf(m_p.y, SettingsMenu.BTN_RECT.position.y, SettingsMenu.BTN_RECT.end.y))
			if m_p.distance_to(m_near) < m_touch_r + 8.0:
				m_ui_ok = false
				print("  touch button overlaps settings button: ", m_names[m_i], " size ", m_sz)
		m_pr.free()
	check(m_ui_ok, "update 8: 3P/1P, LOCK and FAST buttons do not overlap the joystick, RUN, JUMP, USE or settings button, and fit on phone screens")
	var m_ui_btn_dist := m_ui_tc.view_center().distance_to(m_ui_tc.lock_center())
	check(m_ui_tc.button_radius() < 80.0 and m_ui_btn_dist >= m_ui_tc.button_radius() * 2.5, "update 8: the two camera buttons are finger sized and separate on the real touch layer")

	# ---- back door bug: open and close without a full 360 spin ----
	if l_th != null:
		var m_bd: VillageDoor = l_th.back_door
		var m_bh := l_th.to_local(m_bd.global_position)
		m_bd.close_door()
		await frames(45)
		var m_v0 := l_th.to_local(m_bd.to_global(Vector3(m_bd.leaf_width, 0.5, 0.0))) - m_bh
		var m_prev := atan2(-m_v0.z, m_v0.x)
		check(absf(angle_difference(m_prev, PI)) < 0.03, "update 8: back door starts closed at its 180 degree closed angle")
		m_bd.open_door()
		var m_sweep := 0.0
		var m_max_step := 0.0
		var m_mono := true
		var m_count := 0
		for m_i in 45:
			await physics_frame
			var m_v1 := l_th.to_local(m_bd.to_global(Vector3(m_bd.leaf_width, 0.5, 0.0))) - m_bh
			var m_a := atan2(-m_v1.z, m_v1.x)
			var m_d := wrapf(m_a - m_prev, -PI, PI)
			m_sweep += absf(m_d)
			m_max_step = maxf(m_max_step, absf(m_d))
			if m_d < -0.001:
				m_mono = false
			if absf(m_d) > 0.0001:
				m_count += 1
			m_prev = m_a
		check(m_bd.is_open and m_sweep > deg_to_rad(95.0) and m_sweep < deg_to_rad(110.0), "update 8: back door opens through the intended 100 degrees only (swept %.1f deg, no 360 spin)" % rad_to_deg(m_sweep))
		check(m_count >= 15 and m_max_step < deg_to_rad(15.0), "update 8: back door opening is a smooth hinge turn (largest step %.1f deg per frame)" % rad_to_deg(m_max_step))
		check(m_mono, "update 8: back door turns one way only while opening")
		var m_vopen := l_th.to_local(m_bd.to_global(Vector3(m_bd.leaf_width, 0.5, 0.0))) - m_bh
		var m_open_dir := Vector3(cos(deg_to_rad(280.0)), 0.0, -sin(deg_to_rad(280.0)))
		check(Vector3(m_vopen.x, 0.0, m_vopen.z).normalized().dot(m_open_dir) > 0.995, "update 8: back door stops at the intended open angle (%.1f deg, want 280)" % rad_to_deg(atan2(-m_vopen.z, m_vopen.x)))
		var m_open_mid := l_th.to_local(m_bd.center_global())
		check(m_open_mid.z > -l_th.depth * 0.5 and m_open_mid.z < 0.0 and absf(m_open_mid.x) < l_th.depth, "update 8: open back door opens into the house, hinged on the correct side (local middle %s)" % m_open_mid)
		# closing goes the short way back and stops at the doorway
		m_bd.close_door()
		var m_csweep := 0.0
		var m_cmono := true
		var m_cmax := 0.0
		m_prev = atan2(-m_vopen.z, m_vopen.x)
		for m_i in 45:
			await physics_frame
			var m_v2 := l_th.to_local(m_bd.to_global(Vector3(m_bd.leaf_width, 0.5, 0.0))) - m_bh
			var m_a2 := atan2(-m_v2.z, m_v2.x)
			var m_d2 := wrapf(m_a2 - m_prev, -PI, PI)
			m_csweep += absf(m_d2)
			m_cmax = maxf(m_cmax, absf(m_d2))
			if m_d2 > 0.001:
				m_cmono = false
			m_prev = m_a2
		check(m_csweep > deg_to_rad(95.0) and m_csweep < deg_to_rad(110.0) and m_cmono and m_cmax < deg_to_rad(15.0), "update 8: back door closes the short way back to its doorway (swept %.1f deg)" % rad_to_deg(m_csweep))
		var m_vclosed := l_th.to_local(m_bd.to_global(Vector3(m_bd.leaf_width, 0.5, 0.0))) - m_bh
		check(not m_bd.is_open and Vector3(m_vclosed.x, 0.0, m_vclosed.z).normalized().dot(Vector3(-1.0, 0.0, 0.0)) > 0.995, "update 8: back door is closed at its closed angle again")
		# back door collision follows the fixed leaf: closed blocks the doorway, open is clear
		var m_qc := PhysicsRayQueryParameters3D.create(l_th.to_global(Vector3(0.0, 1.1, -l_th.depth * 0.5 - 1.5)), l_th.to_global(Vector3(0.0, 1.1, -l_th.depth * 0.5 + 0.6)))
		m_qc.exclude = terrain_excl([player.get_rid()])
		var m_hc := pspace.intersect_ray(m_qc)
		m_bd.open_door()
		await frames(45)
		var m_qo := PhysicsRayQueryParameters3D.create(l_th.to_global(Vector3(0.0, 1.1, -l_th.depth * 0.5 - 1.5)), l_th.to_global(Vector3(0.0, 1.1, -l_th.depth * 0.5 + 0.6)))
		m_qo.exclude = terrain_excl([player.get_rid()])
		var m_ho := pspace.intersect_ray(m_qo)
		check(not m_hc.is_empty() and m_hc.get("collider") == m_bd and m_ho.is_empty(), "update 8: back door blocks the doorway closed and gives a clear way open (collision follows the leaf)")
		m_bd.close_door()
		await frames(45)
		# other doors still open and close at their target angles
		var m_other_ok := true
		var m_checks := [[l_th.door, 100.0, 0.0], [l_th.bath_door, -100.0, 180.0], [village.houses[0].door, 100.0, 0.0]]
		for m_dc in m_checks:
			var m_dd: VillageDoor = m_dc[0]
			var m_target_closed: float = m_dc[1] + m_dc[2]
			m_dd.close_door()
			await frames(40)
			m_dd.open_door()
			await frames(40)
			var m_dv2 := m_dd.global_transform.basis.x
			var m_exp := (m_dd.get_parent() as Node3D).global_transform.basis * Vector3(cos(deg_to_rad(m_target_closed)), 0.0, -sin(deg_to_rad(m_target_closed)))
			if m_dd.is_open != true or m_dv2.normalized().dot(m_exp.normalized()) < 0.995:
				m_other_ok = false
				print("  door did not reach its open angle: ", m_dd.get_path())
			m_dd.close_door()
			await frames(40)
			var m_closed_exp := (m_dd.get_parent() as Node3D).global_transform.basis * Vector3(cos(deg_to_rad(float(m_dc[2]))), 0.0, -sin(deg_to_rad(float(m_dc[2]))))
			if m_dd.is_open or m_dd.global_transform.basis.x.normalized().dot(m_closed_exp.normalized()) < 0.995:
				m_other_ok = false
				print("  door did not return to its closed angle: ", m_dd.get_path())
		check(m_other_ok, "update 8: front door, bathroom door and a small house door still open and close correctly")

		# ---- staircase is an independent reusable object with its own collision ----
		check(ResourceLoader.exists("res://scenes/village/staircase.tscn") and l_th.staircase is VillageStaircase, "update 8: staircase is its own reusable scene (VillageStaircase)")
		var m_sc: VillageStaircase = l_th.staircase
		if m_sc != null:
			var m_shapes := 0
			for m_ch in m_sc.get_children():
				if m_ch is CollisionShape3D:
					m_shapes += 1
			check(m_sc.get_parent() == l_th and m_sc.get_node_or_null("Structure") == null and not l_th.structure.is_ancestor_of(m_sc) and not l_th.furniture.is_ancestor_of(m_sc), "update 8: staircase is separate from the building structure and furniture")
			check(m_sc is StaticBody3D and m_sc.get_rid() != l_th.get_rid() and m_shapes >= 4 and m_shapes >= m_sc.shape_count, "update 8: staircase has its own physics body and its own collision shapes (%d shapes)" % m_shapes)
			check(m_sc.position.is_equal_approx(Vector3(l_th.stair_cx, 0.0, l_th.stair_bot_z)) and is_equal_approx(m_sc.width, TwoStoreyHouse.STAIR_W) and is_equal_approx(m_sc.run, l_th.stair_bot_z - l_th.stair_top_z) and is_equal_approx(m_sc.rise, l_th.FLOOR2_TOP) and m_sc.with_upper_railings, "update 8: staircase position, size, rise and stairwell railings are unchanged")
			check(count_meshes(m_sc) == 26, "update 8: staircase appearance is unchanged (ramp, 15 tread strips, balustrade, newel, 4 rail parts, 3 posts = %d meshes)" % count_meshes(m_sc))
			var m_smid := l_th.to_global(Vector3(l_th.stair_cx, l_th.FLOOR2_TOP + 1.0, (l_th.stair_top_z + l_th.stair_bot_z) * 0.5))
			var m_sbase := l_th.to_global(Vector3(l_th.stair_cx, 0.2, (l_th.stair_top_z + l_th.stair_bot_z) * 0.5))
			var m_sq := PhysicsRayQueryParameters3D.create(m_smid, m_sbase)
			m_sq.exclude = terrain_excl([player.get_rid()])
			var m_sh := pspace.intersect_ray(m_sq)
			check(not m_sh.is_empty() and m_sh.get("collider") == m_sc and absf((m_sh["position"] as Vector3).y - (l_th.global_position.y + l_th.FLOOR2_TOP * 0.5)) < 0.35, "update 8: the stair ramp collider belongs to the staircase object and still gives a smooth surface")
		# the scene can be dropped into another building: instantiate it alone and check it builds and collides
		var m_st_scene := load("res://scenes/village/staircase.tscn") as PackedScene
		if m_st_scene != null:
			var m_tmp_sc := m_st_scene.instantiate() as VillageStaircase
			var m_tx2 := village.position.x + 44.0
			var m_tz2 := village.position.z
			m_tmp_sc.position = Vector3(m_tx2, world.ground_height(m_tx2, m_tz2), m_tz2)
			game.add_child(m_tmp_sc)
			await frames(3)
			var m_tmp_shapes := 0
			for m_ch2 in m_tmp_sc.get_children():
				if m_ch2 is CollisionShape3D:
					m_tmp_shapes += 1
			var m_tmid := m_tmp_sc.to_global(Vector3(0.0, m_tmp_sc.rise + 1.0, -m_tmp_sc.run * 0.5))
			var m_tbase := m_tmp_sc.to_global(Vector3(0.0, 0.15, -m_tmp_sc.run * 0.5))
			var m_tq := PhysicsRayQueryParameters3D.create(m_tmid, m_tbase)
			m_tq.exclude = terrain_excl([player.get_rid()])
			var m_thit := pspace.intersect_ray(m_tq)
			check(m_tmp_sc.built and m_tmp_shapes >= 4 and count_meshes(m_tmp_sc) == 26 and not m_thit.is_empty() and m_thit.get("collider") == m_tmp_sc, "update 8: staircase scene works alone (reusable in other buildings) with meshes and collision (%d shapes)" % m_tmp_shapes)
			game.remove_child(m_tmp_sc)
			m_tmp_sc.queue_free()
			await frames(2)

	# existing systems still present: small houses, two-storey house, villagers, graphics settings
	var m_sm: SettingsMenu = game.get_node_or_null("UI/SettingsMenu") as SettingsMenu
	check(village.houses.size() == 5 and village.two_storey_houses.size() == 1 and vl_life.npcs.size() == 8 and m_sm != null and m_sm.built, "update 8: existing houses, villagers and graphics settings are unchanged and still work")
	# clean up the temporary touch layer and leave the game in normal third person
	pin.touch = null
	root.remove_child(m_tc)
	m_tc.free()
	rig.set_mode(CameraRig.Mode.THIRD)
	rig.yaw = 0.0
	rig.pitch = -0.32
	player.teleport(world.get_spawn_position())
	await frames(30)

	# ---------- N. World Prototype 002: the great island expansion ----------
	var w_t := world.terrain
	var w_veg := world.vegetation
	var w_rocks := world.env_objects
	var w_sites := world.sites
	var w_streams := world.streams
	Input.action_release("move_forward")
	Input.action_release("run")
	rig.set_mode(CameraRig.Mode.THIRD)
	rig.yaw = 0.0
	rig.pitch = -0.32
	player.teleport(world.get_spawn_position())
	await frames(30)

	# --- world 1: 6.4 km island, organic terrain, climbable slopes, grass and rock materials ---
	check(is_equal_approx(w_t.size, WorldLayout.WORLD_SIZE) and w_t.size >= 6400.0, "world 1: great terrain square (%.0f m x %.0f m)" % [w_t.size, w_t.size])
	check(w_t.chunks.size() == 256 and w_t.chunks_per_side == 16 and w_t.chunks[0] is StaticBody3D, "world 1: terrain is chunked (%d x %d chunks of 400 m, each its own collision body)" % [w_t.chunks_per_side, w_t.chunks_per_side])
	var w_water_ok := true
	var w_land_r_min := 99999.0
	var w_land_r_max := 0.0
	for w_k in 24:
		var w_a := TAU * w_k / 24.0
		var w_dir := Vector2(cos(w_a), sin(w_a))
		var w_r := 0.0
		var w_last_dry := 0.0
		while w_r <= w_t.size * 0.5:
			if w_t.height_at(w_dir.x * w_r, w_dir.y * w_r) > w_t.sea_level:
				w_last_dry = w_r
			w_r += 16.0
		w_land_r_min = minf(w_land_r_min, w_last_dry)
		w_land_r_max = maxf(w_land_r_max, w_last_dry)
		for w_rr in [w_last_dry + 40.0, w_t.size * 0.5 - 16.0]:
			if w_t.height_at(w_dir.x * w_rr, w_dir.y * w_rr) >= w_t.sea_level:
				w_water_ok = false
	check(w_water_ok, "world 1: water surrounds the whole great island (24 directions, sea beyond the coast)")
	check(w_land_r_min > 1700.0 and w_land_r_max < 2800.0 and w_land_r_max - w_land_r_min > 250.0, "world 1: one enormous continuous landmass with an irregular coastline (coast radius %.0f .. %.0f m)" % [w_land_r_min, w_land_r_max])
	var w_wmesh: PlaneMesh = world.water.mesh as PlaneMesh
	check(world.water_system.get_parent() == world and is_equal_approx(world.water_system.position.y, WorldLayout.SEA_LEVEL) and w_wmesh != null and w_wmesh.size.x >= w_t.size * 2.0, "world 1: separate ocean plane covers the sea around the island at sea level")

	var w_dry := 0
	var w_wet := 0
	var w_flat := 0
	var w_mid := 0
	var w_steep := 0
	var w_cliff_steep := 0
	var w_hard_noncliff := 0
	var w_hmin := 99999.0
	var w_hmax := -99999.0
	for w_iz in 61:
		for w_ix in 61:
			var w_x := -3120.0 + w_ix * 104.0
			var w_z := -3120.0 + w_iz * 104.0
			var w_h := w_t.height_at(w_x, w_z)
			w_hmin = minf(w_hmin, w_h)
			w_hmax = maxf(w_hmax, w_h)
			if w_h > w_t.sea_level + 0.5:
				w_dry += 1
				var w_sl := w_t.slope_at(w_x, w_z)
				if w_sl < 0.06:
					w_flat += 1
				elif w_sl <= 0.62:
					w_mid += 1
				else:
					w_steep += 1
					if w_t.cliff_at(w_x, w_z) > 0.35:
						w_cliff_steep += 1
					else:
						w_hard_noncliff += 1
			else:
				w_wet += 1
	var w_area := float(w_dry) * (w_t.size * w_t.size) / 3721.0
	check(w_dry > 1200 and w_wet > 1200 and w_area > 8000000.0, "world 1: landmass is about 4 times larger than before (about %.0f m2 dry, %d%% of the map)" % [w_area, int(round(100.0 * float(w_dry) / 3721.0))])
	check(w_hmax - w_hmin > 90.0 and w_hmax > 80.0 and w_hmax < 200.0, "world 1: dramatic elevation range, not flat (heights %.1f .. %.1f m)" % [w_hmin, w_hmax])
	check(w_flat > 200 and w_mid > 800 and w_steep > 20, "world 1: open fields, rolling hills, valleys and steep cliffs all exist (flat=%d hills=%d steep=%d of %d dry samples)" % [w_flat, w_mid, w_steep, w_dry])
	check(w_cliff_steep >= 4 and w_hard_noncliff <= int(w_dry * 0.03) + 2, "world 1: steep ground is kept for real cliffs (cliff samples=%d, steep non-cliff samples=%d of %d)" % [w_cliff_steep, w_hard_noncliff, w_dry])

	var w_mat := w_t.chunks[0].mesh_instance.material_override as ShaderMaterial
	var w_mat_tex: Texture2D = w_mat.get_shader_parameter("detail_texture") as Texture2D if w_mat != null else null
	check(w_mat != null and w_mat.shader != null and w_mat.shader.resource_path.find("terrain_anime") >= 0 and w_mat_tex != null and w_mat_tex.resource_path.find("ground_detail") >= 0, "world 1: terrain uses the anime ground shader with painted vertex colours and the ground detail texture (not flat brown)")
	var w_grass_n := 0
	for w_iz in 21:
		for w_ix in 21:
			var w_gx := -2000.0 + w_ix * 200.0
			var w_gz := -2000.0 + w_iz * 200.0
			var w_gh := w_t.height_at(w_gx, w_gz)
			if w_gh > 4.0 and w_gh < 30.0 and w_t.slope_at(w_gx, w_gz) < 0.2 and w_t.stream_distance(w_gx, w_gz) > 40.0 and w_t.forest_amount(w_gx, w_gz) < 0.15:
				var w_gc := w_t.ground_color(w_gx, w_gz, w_gh, 0.99)
				if w_gc.g > w_gc.r * 1.12 and w_gc.g > w_gc.b * 1.05:
					w_grass_n += 1
	check(w_grass_n >= 30, "world 1: green grass covers valleys and fields (%d green lowland sample spots)" % w_grass_n)
	var w_variety := {}
	for w_iz in 24:
		for w_ix in 24:
			var w_vx := -2800.0 + w_ix * 230.0
			var w_vz := -2800.0 + w_iz * 230.0
			var w_vh := w_t.height_at(w_vx, w_vz)
			if w_vh > w_t.sea_level + 0.5:
				var w_vc := w_t.ground_color(w_vx, w_vz, w_vh, 0.95)
				w_variety[int(w_vc.r * 20.0) + int(w_vc.g * 20.0) * 100 + int(w_vc.b * 20.0) * 10000] = true
	check(w_variety.size() >= 12, "world 1: ground colours vary by region, height and slope (%d distinct ground colours)" % w_variety.size())
	var w_green := w_t.surface_color(8.0, 1.0)
	var w_alpine := w_t.surface_color(115.0, 1.0)
	var w_rocky := w_t.surface_color(30.0, 0.3)
	check(w_green.g > w_green.r and w_green.g > w_green.b and absf(w_alpine.r - w_alpine.g) < 0.06 and w_rocky.r > w_rocky.g - 0.03 and w_rocky.r > w_rocky.b, "world 1: grass, soil and rock colours blend naturally by height and steepness")

	# --- world 2: enlarged central tower placeholder (radius 100 m, exact centre, empty) ---
	var w_tc := w_sites.tower_center
	var w_tp := Vector2(w_tc.x, w_tc.z)
	check(w_tp.is_equal_approx(WorldLayout.TOWER_CENTER) and w_tp == Vector2.ZERO, "world 2: tower placeholder is at the exact map centre (0, 0) (got %s)" % str(w_tp))
	check(w_sites.tower_radius >= 90.0 and w_sites.tower_radius <= 120.0 and w_sites.tower_disc != null and w_sites.tower_disc.mesh is CylinderMesh and WorldLayout.TOWER_CLEAR_RADIUS >= w_sites.tower_radius, "world 2: central tower circle is enlarged (radius %.0f m, diameter %.0f m, reserved %.0f m)" % [w_sites.tower_radius, w_sites.tower_radius * 2.0, WorldLayout.TOWER_CLEAR_RADIUS])
	if w_sites.tower_disc != null and w_sites.tower_disc.mesh is CylinderMesh:
		var w_disc := w_sites.tower_disc.mesh as CylinderMesh
		var w_disc_mat := w_sites.tower_disc.material_override as StandardMaterial3D
		var w_black := w_disc_mat != null and w_disc_mat.albedo_color.r < 0.08 and w_disc_mat.albedo_color.g < 0.08 and w_disc_mat.albedo_color.b < 0.08
		check(w_disc.top_radius >= w_sites.tower_radius - 0.1 and w_disc.bottom_radius >= w_sites.tower_radius - 0.1 and w_black, "world 2: central circle is clearly black (unshaded near-black disc)")
		check(w_sites.tower_disc.global_position.distance_to(Vector3(0.0, w_t.pad_height("tower") + 0.02, 0.0)) < 0.05 and is_equal_approx(w_tc.y, w_t.pad_height("tower")), "world 2: central circle lies flat on the tower pad at the centre")
	var w_tower_flat := true
	for w_k in 16:
		var w_a := TAU * w_k / 16.0
		for w_rr in [0.0, 30.0, 60.0, 90.0, 99.0]:
			if absf(w_t.height_at(cos(w_a) * w_rr, sin(w_a) * w_rr) - w_t.pad_height("tower")) > 0.2:
				w_tower_flat = false
	check(w_tower_flat, "world 2: ground inside and under the enlarged central circle is completely level")
	var w_tower_empty := true
	for child in all_props():
		var w_pp := (child as Node3D).position
		if Vector2(w_pp.x, w_pp.z).length() < WorldLayout.TOWER_CLEAR_RADIUS:
			w_tower_empty = false
	for ch in w_sites.tower_site.get_children():
		if ch != w_sites.tower_disc:
			w_tower_empty = false
	for ch in world.village.get_children():
		var w_vn := ch as Node3D
		if w_vn != null and Vector2(w_vn.global_position.x, w_vn.global_position.z).length() < WorldLayout.TOWER_CLEAR_RADIUS:
			w_tower_empty = false
	for ch in w_sites.site_nodes:
		if Vector2(ch.position.x, ch.position.z).length() < WorldLayout.TOWER_CLEAR_RADIUS:
			w_tower_empty = false
	for ch in w_sites.get_children():
		if ch != w_sites.tower_site and ch is Node3D:
			var w_sn := ch as Node3D
			if Vector2(w_sn.position.x, w_sn.position.z).length() < WorldLayout.TOWER_CLEAR_RADIUS:
				w_tower_empty = false
	check(w_tower_empty, "world 2: the enlarged central circle is completely empty (no tower, buildings, trees, rocks, streams or objects)")
	var w_under := PhysicsShapeQueryParameters3D.new()
	var w_sphere := SphereShape3D.new()
	w_sphere.radius = 2.0
	w_under.shape = w_sphere
	w_under.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, w_tc.y + 1.0, 0.0))
	w_under.collision_mask = 1
	var w_hits := pspace.intersect_shape(w_under, 32)
	var w_only_terrain := not w_hits.is_empty()
	for w_hit in w_hits:
		if not (w_hit["collider"] is TerrainChunk):
			w_only_terrain = false
	check(w_only_terrain, "world 2: nothing solid stands on the central circle (only the level terrain pad)")

	# --- world 3: many separated future settlement sites across every region (not built) ---
	check(w_sites.sites.size() == 19 and WorldLayout.SITES.size() == 19, "world 3: 19 future settlement sites exist (3 original + 16 new)")
	var w_orig_ok := (w_sites.site_named("site_north")["pos"] as Vector2).is_equal_approx(Vector2(320.0, -340.0)) \
		and (w_sites.site_named("site_east")["pos"] as Vector2).is_equal_approx(Vector2(280.0, 380.0)) \
		and (w_sites.site_named("site_west")["pos"] as Vector2).is_equal_approx(Vector2(-260.0, -410.0))
	var w_vsite := Vector2(world.village.position.x, world.village.position.z)
	check(w_orig_ok and w_vsite.is_equal_approx(WorldLayout.VILLAGE_SITE), "world 3: the existing village site and the three original future sites are preserved at their exact coordinates")
	var w_site_ok := true
	var w_site_flat := true
	var w_site_dry := true
	var w_site_clear := true
	var w_min_sep := 99999.0
	var w_min_tower := 99999.0
	var w_quad := [0, 0, 0, 0]
	var w_central := 0
	var w_centers: Array[Vector2] = [w_vsite]
	for w_s in w_sites.sites:
		var w_pos: Vector2 = w_s["pos"]
		w_centers.append(w_pos)
		var w_ph := w_t.pad_height(str(w_s["id"]))
		if w_ph < w_t.sea_level + 5.0:
			w_site_dry = false
		if float(w_s["flat_radius"]) < 60.0 or float(w_s["reserve_radius"]) < 90.0 or float(w_s["reserve_radius"]) > 120.0 or float(w_s["reserve_radius"]) < float(w_s["flat_radius"]) + 25.0:
			w_site_ok = false
		for w_k in 16:
			var w_a := TAU * w_k / 16.0
			for w_rr in [0.0, 20.0, 40.0, float(w_s["flat_radius"]) - 12.0]:
				if absf(w_t.height_at(w_pos.x + cos(w_a) * w_rr, w_pos.y + sin(w_a) * w_rr) - w_ph) > 0.2:
					w_site_flat = false
		if w_t.slope_at(w_pos.x + 45.0, w_pos.y) > 0.05:
			w_site_flat = false
		w_min_tower = minf(w_min_tower, w_pos.length() - WorldLayout.TOWER_RADIUS)
		if w_pos.length() < 650.0:
			w_central += 1
		elif w_pos.x > 0.0 and w_pos.y < 0.0:
			w_quad[0] += 1
		elif w_pos.x > 0.0 and w_pos.y > 0.0:
			w_quad[1] += 1
		elif w_pos.x < 0.0 and w_pos.y > 0.0:
			w_quad[2] += 1
		else:
			w_quad[3] += 1
	for w_i in w_centers.size():
		for w_j in range(w_i + 1, w_centers.size()):
			w_min_sep = minf(w_min_sep, w_centers[w_i].distance_to(w_centers[w_j]))
	for child in all_props():
		var w_pp := (child as Node3D).position
		for w_s in w_sites.sites:
			var w_pos: Vector2 = w_s["pos"]
			if Vector2(w_pp.x, w_pp.z).distance_to(w_pos) < float(w_s["reserve_radius"]):
				w_site_clear = false
	for w_s in w_sites.sites:
		if (w_s["node"] as Node3D).get_child_count() != 0:
			w_site_clear = false
	check(w_site_ok, "world 3: each site has a large flat centre (66 m) and a 104 m reserved footprint")
	check(w_site_flat and w_site_dry, "world 3: every settlement site is level, dry, usable ground")
	check(w_min_sep > 300.0, "world 3: sites are separated by real wilderness (closest gap %.0f m between all settlement locations)" % w_min_sep)
	check(w_min_tower > 250.0, "world 3: sites stay clear of the central tower circle (closest edge %.0f m)" % w_min_tower)
	check(w_quad[0] >= 3 and w_quad[1] >= 3 and w_quad[2] >= 3 and w_quad[3] >= 2 and w_central >= 3, "world 3: sites are distributed across all regions (NE=%d SE=%d SW=%d NW=%d central=%d)" % [w_quad[0], w_quad[1], w_quad[2], w_quad[3], w_central])
	check(w_site_clear, "world 3: settlement sites are empty (no buildings, no trees or rocks inside the reserved ground)")
	check(world.village.houses.size() == 5 and world.village.two_storey_houses.size() == 1, "world 3: existing village prototype is kept and placed at the village site")

	# --- world 4: tree asset pack, independent trees and rocks, the Great Forest ---
	var w_tree_scene := load("res://scenes/vegetation/tree.tscn") as PackedScene
	var w_rock_scene := load("res://scenes/vegetation/rock.tscn") as PackedScene
	check(w_tree_scene != null and w_rock_scene != null, "world 4: reusable tree and rock scenes exist")
	check(w_veg.trees.size() >= 4500 and w_rocks.rocks.size() >= 800, "world 4: trees and rocks cover the great island (trees=%d rocks=%d)" % [w_veg.trees.size(), w_rocks.rocks.size()])
	var w_assets_ok := true
	for w_mi in [0, 4, 5, 9, 10, 11]:
		if not ResourceLoader.exists(TreeObject.MODEL_DIR + str(TreeObject.MODELS[w_mi]["file"])):
			w_assets_ok = false
	var w_pack_mesh := TreeObject._pack_mesh(0)
	check(w_assets_ok and w_pack_mesh != null and w_pack_mesh.get_surface_count() >= 1 and w_pack_mesh.surface_get_material(0) != null, "world 4: the provided high-quality tree asset pack is used (models and textured materials from Assets/nature_trees)")
	var w_tree_ok := true
	var w_tree_col_ok := true
	var w_tree_lod_ok := true
	var w_kinds := [false, false, false]
	var w_models := {}
	var w_tree_chunk_ids := {}
	var w_core_n := 0
	var w_path_ok := true
	for w_tr in w_veg.trees:
		if not (w_tr is TreeObject) or not (w_tr is StaticBody3D):
			w_tree_ok = false
			continue
		if w_tr.get_parent() == null or w_tr.get_parent().get_parent() != w_veg:
			w_tree_ok = false
		if w_t.is_ancestor_of(w_tr) or not w_veg.is_ancestor_of(w_tr):
			w_tree_ok = false
		if w_tr.is_processing() or w_tr.is_physics_processing() or not w_tr.is_in_group("vegetation"):
			w_tree_ok = false
		if w_tr.get_parent() != null:
			w_tree_chunk_ids[w_tr.get_parent().get_instance_id()] = true
		var w_shape_node: CollisionShape3D = null
		var w_far: MeshInstance3D = null
		var w_near: MeshInstance3D = null
		for ch in w_tr.get_children():
			if ch is CollisionShape3D:
				w_shape_node = ch as CollisionShape3D
			elif ch is MeshInstance3D:
				var w_mi_node := ch as MeshInstance3D
				if w_mi_node.name == "FarLOD":
					w_far = w_mi_node
				elif w_near == null:
					w_near = w_mi_node
		if w_shape_node == null or not (w_shape_node.shape is CylinderShape3D) or (w_shape_node.shape as CylinderShape3D).radius <= 0.0 or (w_shape_node.shape as CylinderShape3D).height < 1.0:
			w_tree_col_ok = false
		if w_near == null or w_near.mesh == null or w_near.mesh.get_surface_count() < 1 or w_near.mesh.surface_get_material(0) == null or w_tr.model_index < 0 or w_tr.model_index >= TreeObject.MODELS.size():
			w_tree_lod_ok = false
		elif not is_equal_approx(w_near.visibility_range_end, w_veg.lod_distance):
			w_tree_lod_ok = false
		if w_far == null or not is_equal_approx(w_far.visibility_range_begin, w_veg.lod_distance) or not is_equal_approx(w_far.visibility_range_end, w_veg.view_distance) or w_far.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			w_tree_lod_ok = false
		w_models[w_tr.model_index] = true
		if w_tr.variant >= 0 and w_tr.variant < 3:
			w_kinds[w_tr.variant] = true
		var w_cdist := Vector2(w_tr.position.x - WorldLayout.SE_FOREST_CENTER.x, w_tr.position.z - WorldLayout.SE_FOREST_CENTER.y).length()
		if w_cdist < WorldLayout.SE_FOREST_RADIUS - 160.0:
			w_core_n += 1
			if WorldLayout.forest_path_distance(Vector2(w_tr.position.x, w_tr.position.z)) < 4.0:
				w_path_ok = false
	check(w_tree_ok, "world 4: every tree is an independent StaticBody3D in a vegetation chunk, not in the terrain, with no per-frame processing")
	check(w_tree_col_ok, "world 4: every tree has its own trunk collision shape")
	check(w_tree_lod_ok, "world 4: every tree shows a textured tree-pack model near and a cheap far LOD mesh (LOD ranges set)")
	check(w_kinds[0] and w_kinds[1] and w_kinds[2] and w_models.size() >= 8, "world 4: many tree pack variations grow on the island (%d models, %d tree kinds)" % [w_models.size(), 3])
	check(w_tree_chunk_ids.size() >= 50, "world 4: trees are grouped in %d chunk containers for distance visibility" % w_tree_chunk_ids.size())
	var w_core_area := PI * pow(WorldLayout.SE_FOREST_RADIUS - 160.0, 2.0)
	var w_core_density := float(w_core_n) / w_core_area
	var w_avg_density := float(w_veg.trees.size()) / maxf(w_area, 1.0)
	check(w_core_n >= 800 and w_core_density > w_avg_density * 2.2, "world 4: the Great Forest in the south-east is a huge dense landmark (%d trees in its core, %.1f times the island average density)" % [w_core_n, w_core_density / maxf(w_avg_density, 1e-9)])
	check(w_path_ok and w_veg.forest_tree_count >= 1200, "world 4: the Great Forest has winding tree-free paths and natural clearings (%d forest trees)" % w_veg.forest_tree_count)
	var w_edge_min := 99999.0
	var w_edge_max := 0.0
	for w_k in 48:
		var w_a := TAU * w_k / 48.0
		var w_dir := Vector2(cos(w_a), sin(w_a))
		var w_edge_r := 400.0
		while w_edge_r < 1400.0:
			var w_ep := WorldLayout.SE_FOREST_CENTER + w_dir * w_edge_r
			if w_t.forest_amount(w_ep.x, w_ep.y) < 0.5:
				break
			w_edge_r += 20.0
		w_edge_min = minf(w_edge_min, w_edge_r)
		w_edge_max = maxf(w_edge_max, w_edge_r)
	check(w_edge_max - w_edge_min > 150.0 and w_edge_min < 800.0 and w_edge_max > 840.0, "world 4: the Great Forest boundary is irregular and natural, not a circle or rectangle (edge distance %.0f .. %.0f m from its centre)" % [w_edge_min, w_edge_max])

	# move and remove one tree: terrain and the other trees do not change
	var w_t0 := w_veg.trees[0]
	var w_t1 := w_veg.trees[w_veg.trees.size() - 1]
	var w_t0_new := Vector3(w_t0.position.x + 3.0, w_t0.position.y, w_t0.position.z)
	var w_h_before0 := w_t.height_at(w_t0_new.x, w_t0_new.z)
	var w_h_before1 := w_t.height_at(w_t1.position.x, w_t1.position.z)
	var w_rm_count := w_veg.trees.size()
	w_t0.move_to(w_t0_new, 0.7)
	check(w_t0.position.is_equal_approx(w_t0_new) and not w_t.is_ancestor_of(w_t0), "world 4: a single tree can be moved (own transform, terrain untouched)")
	w_veg.remove_tree(w_t0)
	await frames(2)
	check(not is_instance_valid(w_t0) and w_veg.trees.size() == w_rm_count - 1 and w_t.height_at(w_t0_new.x, w_t0_new.z) == w_h_before0 and w_t.height_at(w_t1.position.x, w_t1.position.z) == w_h_before1 and w_t.chunks.size() == 256, "world 4: removing one tree leaves the terrain and the other trees unchanged")
	var w_iso_tree := w_tree_scene.instantiate() as TreeObject
	w_iso_tree.model_index = 3
	w_iso_tree.size_scale = 1.2
	game.add_child(w_iso_tree)
	w_iso_tree.position = Vector3(0.0, w_t.pad_height("tower"), 25.0)
	await frames(2)
	var w_tq := PhysicsRayQueryParameters3D.create(Vector3(-3.0, w_iso_tree.position.y + 0.8, 25.0), Vector3(3.0, w_iso_tree.position.y + 0.8, 25.0))
	w_tq.exclude = terrain_excl([player.get_rid()])
	var w_thit := pspace.intersect_ray(w_tq)
	check(w_iso_tree.built and count_meshes(w_iso_tree) >= 2 and not w_thit.is_empty() and w_thit.get("collider") == w_iso_tree, "world 4: a fresh tree scene works alone (reusable, replaceable, solid trunk)")
	w_iso_tree.remove_object()
	await frames(2)
	check(not is_instance_valid(w_iso_tree), "world 4: a tree object can be removed again")

	var w_rock_ok := true
	var w_rock_col_ok := true
	var w_rock_lod_ok := true
	var w_rock_chunk_ids := {}
	for w_rk in w_rocks.rocks:
		if not (w_rk is RockObject) or not (w_rk is StaticBody3D):
			w_rock_ok = false
			continue
		if w_rk.get_parent() == null or w_rk.get_parent().get_parent() != w_rocks:
			w_rock_ok = false
		if w_t.is_ancestor_of(w_rk) or not w_rocks.is_ancestor_of(w_rk):
			w_rock_ok = false
		if w_rk.is_processing() or w_rk.is_physics_processing() or not w_rk.is_in_group("environment_objects"):
			w_rock_ok = false
		if w_rk.get_parent() != null:
			w_rock_chunk_ids[w_rk.get_parent().get_instance_id()] = true
		var w_rcol: CollisionShape3D = null
		var w_rfar: MeshInstance3D = null
		for ch in w_rk.get_children():
			if ch is CollisionShape3D:
				w_rcol = ch as CollisionShape3D
			elif ch is MeshInstance3D and (ch as MeshInstance3D).name == "FarLOD":
				w_rfar = ch as MeshInstance3D
		if w_rcol == null or not (w_rcol.shape is ConvexPolygonShape3D) or (w_rcol.shape as ConvexPolygonShape3D).points.size() < 8:
			w_rock_col_ok = false
		if w_rfar == null or not is_equal_approx(w_rfar.visibility_range_begin, w_rocks.lod_distance) or w_rfar.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			w_rock_lod_ok = false
	check(w_rock_ok, "world 4: every rock is an independent StaticBody3D in a rock chunk, not in the terrain, with no per-frame processing")
	check(w_rock_col_ok, "world 4: every rock has its own small convex-hull collision")
	check(w_rock_lod_ok, "world 4: rocks have a far low-detail mesh (LOD ranges set)")
	check(w_rock_chunk_ids.size() >= 40, "world 4: rocks are grouped in %d chunk containers for distance visibility" % w_rock_chunk_ids.size())
	var w_rk0 := w_rocks.rocks[0]
	var w_rk_pos := w_rk0.position
	var w_rk_h := w_t.height_at(w_rk_pos.x, w_rk_pos.z)
	var w_rk_count := w_rocks.rocks.size()
	w_rocks.remove_rock(w_rk0)
	await frames(2)
	check(not is_instance_valid(w_rk0) and w_rocks.rocks.size() == w_rk_count - 1 and w_t.height_at(w_rk_pos.x, w_rk_pos.z) == w_rk_h and w_t.chunks.size() == 256, "world 4: removing one rock leaves the terrain and the other rocks unchanged")
	var w_iso_rock := w_rock_scene.instantiate() as RockObject
	w_iso_rock.size_scale = 1.3
	game.add_child(w_iso_rock)
	w_iso_rock.position = Vector3(10.0, w_t.pad_height("tower"), 30.0)
	await frames(2)
	var w_rq := PhysicsRayQueryParameters3D.create(Vector3(10.0, w_iso_rock.position.y + 6.0, 30.0), Vector3(10.0, w_iso_rock.position.y - 0.5, 30.0))
	w_rq.exclude = terrain_excl([player.get_rid()])
	var w_rhit := pspace.intersect_ray(w_rq)
	check(w_iso_rock.built and w_iso_rock.is_in_group("environment_objects") and not w_rhit.is_empty() and w_rhit.get("collider") == w_iso_rock, "world 4: a fresh rock scene works alone with its own collision (replaceable)")
	w_iso_rock.remove_object()
	await frames(2)
	check(not is_instance_valid(w_iso_rock), "world 4: a rock object can be removed again")

	# --- world 5: system separation ---
	var w_arch_ok := w_veg.get_parent() == world and w_rocks.get_parent() == world and w_sites.get_parent() == world and w_streams.get_parent() == world
	w_arch_ok = w_arch_ok and world.water_system.get_parent() == world and world.village.get_parent() == world
	for ch in w_t.get_children():
		if not (ch is TerrainChunk):
			w_arch_ok = false
	check(w_arch_ok, "world 5: terrain, sea, streams, vegetation, rocks, village and reserved sites are separate systems (terrain holds only terrain chunks)")
	check(not w_t.is_ancestor_of(world.village) and not w_t.is_ancestor_of(w_veg) and not w_t.is_ancestor_of(w_rocks) and not w_t.is_ancestor_of(w_sites) and not w_t.is_ancestor_of(w_streams), "world 5: terrain contains no trees, rocks, buildings, stream water or site markers")
	check(w_streams.stream_count() == 5 and w_streams.streams.size() == 5, "world 5: stream water is its own system with 5 separate stream meshes")

	# --- world 6: phone performance techniques ---
	player.teleport(world.get_spawn_position())
	rig.set_mode(CameraRig.Mode.THIRD)
	rig.yaw = 0.0
	await frames(20)
	var w_cam := root.get_camera_3d()
	var w_far: float = w_cam.far if w_cam != null else 180.0
	w_t.update_visibility(w_cam.global_position, w_far)
	w_veg.update_visibility(w_cam.global_position)
	w_rocks.update_visibility(w_cam.global_position)
	var w_t_vis := 0
	for c in w_t.chunks:
		if c.mesh_instance.visible:
			w_t_vis += 1
	var w_v_vis := 0
	var w_v_meshes := 0
	# Dungeon Run Update 001 collision rule: a tree trunk is solid only within
	# physics_distance of the viewpoint (far trees cost no physics work), independent
	# from what the camera looks at.
	var w_hidden_tree_col_ok := true
	var w_hidden_tree_seen := false
	var w_visible_tree_col_ok := true
	var w_visible_tree_seen := false
	var w_near_tree_seen := false
	var w_far_visible_tree_seen := false
	var w_cam_pos: Vector3 = w_cam.global_position
	for key in w_veg.chunks:
		var w_chunk_node: Node3D = w_veg.chunks[key]
		if w_chunk_node.visible:
			w_v_vis += 1
			w_v_meshes += count_meshes(w_chunk_node)
			for ch in w_chunk_node.get_children():
				if ch is TreeObject:
					var wt := ch as TreeObject
					w_visible_tree_seen = true
					var wd := Vector2(wt.position.x - w_cam_pos.x, wt.position.z - w_cam_pos.z).length()
					if wd <= w_veg.physics_distance:
						w_near_tree_seen = true
						if wt.collision_layer == 0:
							w_visible_tree_col_ok = false
					elif wd > w_veg.physics_distance + 1.0:
						w_far_visible_tree_seen = true
						if wt.collision_layer != 0:
							w_visible_tree_col_ok = false
		else:
			for ch in w_chunk_node.get_children():
				if ch is TreeObject:
					w_hidden_tree_seen = true
					if (ch as TreeObject).collision_layer != 0:
						w_hidden_tree_col_ok = false
	var w_r_vis := 0
	for key in w_rocks.chunks:
		if (w_rocks.chunks[key] as Node3D).visible:
			w_r_vis += 1
	check(w_t_vis > 0 and w_t_vis < w_t.chunks.size(), "world 6: far terrain chunks are hidden (distance-based visibility: %d of %d visible at spawn)" % [w_t_vis, w_t.chunks.size()])
	check(w_veg.chunks.size() >= 50 and w_v_vis > 0 and w_v_vis < w_veg.chunks.size(), "world 6: far tree chunks are hidden (distance-based visibility: %d of %d visible at spawn)" % [w_v_vis, w_veg.chunks.size()])
	check(w_rocks.chunks.size() >= 40 and w_r_vis > 0 and w_r_vis < w_rocks.chunks.size(), "world 6: far rock chunks are hidden (distance-based visibility: %d of %d visible at spawn)" % [w_r_vis, w_rocks.chunks.size()])
	check(w_hidden_tree_seen and w_hidden_tree_col_ok, "world 6: trees in hidden (far) chunks switch their collision off (no distant physics work)")
	check(w_visible_tree_seen and w_visible_tree_col_ok and (w_near_tree_seen or not w_far_visible_tree_seen), "world 6: collision follows distance: near trees stay solid, far drawn trees have no collision (%s near solid, %s far drawn without collision)" % [str(w_near_tree_seen), str(w_far_visible_tree_seen)])
	var w_chunk_mesh: Mesh = w_t.chunks[0].mesh_instance.mesh
	var w_chunk_verts: PackedVector3Array = w_chunk_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(w_chunk_verts.size() == 1681 and w_chunk_mesh.get_surface_count() == 1, "world 6: terrain chunk meshes stay light (41 x 41 vertices per 400 m chunk)")
	var w_total_meshes := count_meshes(world)
	var w_total_shapes := 0
	var w_pend: Array[Node] = [world]
	while not w_pend.is_empty():
		var w_nd: Node = w_pend.pop_back()
		if w_nd is CollisionShape3D:
			w_total_shapes += 1
		for ch in w_nd.get_children():
			w_pend.append(ch)
	var w_visible_meshes := count_meshes(world.village) + w_v_meshes
	for c in w_t.chunks:
		if c.mesh_instance.visible:
			w_visible_meshes += 1
	for key in w_rocks.chunks:
		if (w_rocks.chunks[key] as Node3D).visible:
			w_visible_meshes += count_meshes(w_rocks.chunks[key])
	print("  world: chunks=%d trees=%d forest=%d rocks=%d streams=%d falls=%d meshes_total=%d meshes_visible_at_spawn~%d shapes=%d terrain_visible=%d tree_chunks_visible=%d" % [w_t.chunks.size(), w_veg.trees.size() + 1, w_veg.forest_tree_count, w_rocks.rocks.size() + 1, w_streams.stream_count(), w_streams.waterfall_count, w_total_meshes, w_visible_meshes, w_total_shapes, w_t_vis, w_v_vis])
	check(w_total_shapes < 9500, "world 6: collision shapes stay in a phone budget for the whole 6.4 km island (%d shapes)" % w_total_shapes)
	check(w_visible_meshes < w_total_meshes * 0.5, "world 6: most world meshes are not drawn at once (about %d of %d meshes near the player at spawn)" % [w_visible_meshes, w_total_meshes])

	# --- world 8: streams, natural banks, waterfalls ---
	check(w_t.stream_samples.size() == 5 and w_streams.stream_count() == 5, "world 8: five natural streams run across the island")
	var w_stream_ok := true
	var w_center_ok := true
	var w_bank_n := 0
	var w_bank_ok := 0
	var w_forest_samples := 0
	var w_open_samples := 0
	for w_st in w_t.stream_samples:
		var w_sm: PackedVector3Array = w_st["samples"]
		if w_sm.size() < 50:
			w_stream_ok = false
			continue
		if w_sm[0].y < 15.0:
			w_stream_ok = false
		if w_sm[w_sm.size() - 1].y > w_t.sea_level + 0.05:
			w_stream_ok = false
		var w_len := 0.0
		for w_i in w_sm.size():
			if w_i > 0:
				w_len += Vector2(w_sm[w_i].x - w_sm[w_i - 1].x, w_sm[w_i].z - w_sm[w_i - 1].z).length()
				if w_sm[w_i].y > w_sm[w_i - 1].y + 0.02:
					w_stream_ok = false
			if w_i % 12 == 0 and w_sm[w_i].y > w_t.sea_level + 1.0:
				var w_q := w_sm[w_i]
				var w_gh := w_t.height_at(w_q.x, w_q.z)
				if w_gh > w_q.y - 0.4:
					w_center_ok = false
				var w_f := w_t.forest_amount(w_q.x, w_q.z)
				if w_f > 0.5:
					w_forest_samples += 1
				elif w_f < 0.1:
					w_open_samples += 1
				var w_a := w_sm[maxi(w_i - 1, 0)]
				var w_b := w_sm[mini(w_i + 1, w_sm.size() - 1)]
				var w_dir := Vector2(w_b.x - w_a.x, w_b.z - w_a.z)
				if w_dir.length() > 0.01:
					w_dir = w_dir.normalized()
					var w_side := Vector2(-w_dir.y, w_dir.x) * (float(w_st["width"]) + 9.0)
					var w_bh := w_t.height_at(w_q.x + w_side.x, w_q.z + w_side.y)
					w_bank_n += 1
					if w_bh >= w_q.y - 0.5:
						w_bank_ok += 1
		if w_len < 500.0:
			w_stream_ok = false
	check(w_stream_ok, "world 8: every stream starts in high ground and runs all the way down to the sea without ever rising")
	check(w_center_ok, "world 8: every stream sits in its own carved channel (channel ground below the water surface)")
	check(w_bank_n > 50 and float(w_bank_ok) / float(maxi(w_bank_n, 1)) > 0.75, "world 8: natural banks rise beside the streams (bank at or above the water at %d of %d checked points)" % [w_bank_ok, w_bank_n])
	check(w_forest_samples >= 10 and w_open_samples >= 10, "world 8: streams flow through the Great Forest and green open fields (forest=%d open=%d samples)" % [w_forest_samples, w_open_samples])
	check(w_streams.waterfall_count >= 3, "world 8: small waterfalls appear where streams drop steeply (%d fall drops)" % w_streams.waterfall_count)
	var w_foam := false
	for w_ws in w_streams.streams:
		var w_smi := w_ws["mesh_instance"] as MeshInstance3D
		if w_smi != null and w_smi.mesh != null:
			var w_cols: PackedColorArray = w_smi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			for w_c in w_cols:
				if w_c.r > 0.85 and w_c.g > 0.9 and w_c.b > 0.9:
					w_foam = true
					break
	check(w_foam, "world 8: waterfalls show white foam water")
	var w_near_stream := 0
	for w_s in w_sites.sites:
		var w_p2: Vector2 = w_s["pos"]
		var w_sd := 99999.0
		for w_st in w_t.stream_samples:
			for w_q in (w_st["samples"] as PackedVector3Array):
				w_sd = minf(w_sd, Vector2(w_q.x - w_p2.x, w_q.z - w_p2.y).length())
		if w_sd > float(w_s["reserve_radius"]) + 2.0 and w_sd < 300.0:
			w_near_stream += 1
	check(w_near_stream >= 3, "world 8: some settlement sites sit near rivers but stay clear of the water (%d sites)" % w_near_stream)

	# --- world 9: navigability - most land and every site reachable on foot ---
	var w_bn := 200
	var w_cs := w_t.size / float(w_bn)
	var w_ok_cell := PackedByteArray()
	w_ok_cell.resize(w_bn * w_bn)
	var w_hcell := PackedFloat32Array()
	w_hcell.resize(w_bn * w_bn)
	for w_iz in w_bn:
		for w_ix in w_bn:
			var w_gx := -w_t.half_size + (w_ix + 0.5) * w_cs
			var w_gz := -w_t.half_size + (w_iz + 0.5) * w_cs
			var w_hh := w_t.height_at(w_gx, w_gz)
			w_hcell[w_iz * w_bn + w_ix] = w_hh
			if w_hh > w_t.sea_level + 0.4 and w_t.cliff_at(w_gx, w_gz) < 0.35:
				w_ok_cell[w_iz * w_bn + w_ix] = 1
	var w_sx := clampi(int((WorldLayout.VILLAGE_SITE.x + w_t.half_size) / w_cs), 0, w_bn - 1)
	var w_sz := clampi(int((WorldLayout.VILLAGE_SITE.y + w_t.half_size) / w_cs), 0, w_bn - 1)
	var w_start := w_sz * w_bn + w_sx
	if w_ok_cell[w_start] == 0:
		for w_dz in range(-1, 2):
			for w_dx in range(-1, 2):
				var w_ni := (w_sz + w_dz) * w_bn + (w_sx + w_dx)
				if w_ok_cell[w_ni] == 1:
					w_start = w_ni
	var w_seen := PackedByteArray()
	w_seen.resize(w_bn * w_bn)
	w_seen[w_start] = 1
	var w_queue := PackedInt32Array([w_start])
	var w_head := 0
	while w_head < w_queue.size():
		var w_cur := w_queue[w_head]
		w_head += 1
		var w_cx := w_cur % w_bn
		var w_cz := w_cur / w_bn
		for w_dz in [-1, 0, 1]:
			for w_dx in [-1, 0, 1]:
				if w_dx == 0 and w_dz == 0:
					continue
				var w_nx: int = w_cx + w_dx
				var w_nz: int = w_cz + w_dz
				if w_nx < 0 or w_nz < 0 or w_nx >= w_bn or w_nz >= w_bn:
					continue
				var w_ni := w_nz * w_bn + w_nx
				if w_seen[w_ni] != 0 or w_ok_cell[w_ni] == 0:
					continue
				var w_step := w_cs * (1.41421356 if (w_dx != 0 and w_dz != 0) else 1.0)
				if absf(w_hcell[w_ni] - w_hcell[w_cur]) / w_step > 0.62:
					continue
				w_seen[w_ni] = 1
				w_queue.append(w_ni)
	var w_reach_dry := 0
	var w_total_dry := 0
	var w_high_reach := 0
	for w_i in w_bn * w_bn:
		if w_ok_cell[w_i] == 1:
			w_total_dry += 1
			if w_seen[w_i] == 1:
				w_reach_dry += 1
				if w_hcell[w_i] > 85.0:
					w_high_reach += 1
	var w_reach_frac := float(w_reach_dry) / float(maxi(w_total_dry, 1))
	check(w_reach_frac > 0.80, "world 9: most ordinary land can be reached on foot from the village on climbable slopes (%d of %d cells, %.0f%%)" % [w_reach_dry, w_total_dry, 100.0 * w_reach_frac])
	var w_all_reach := true
	for w_s in w_sites.sites:
		var w_p2: Vector2 = w_s["pos"]
		var w_cx := clampi(int((w_p2.x + w_t.half_size) / w_cs), 0, w_bn - 1)
		var w_cz := clampi(int((w_p2.y + w_t.half_size) / w_cs), 0, w_bn - 1)
		var w_ok := false
		for w_dz in range(-2, 3):
			for w_dx in range(-2, 3):
				var w_nx: int = w_cx + w_dx
				var w_nz: int = w_cz + w_dz
				if w_nx < 0 or w_nz < 0 or w_nx >= w_bn or w_nz >= w_bn:
					continue
				if w_seen[w_nz * w_bn + w_nx] == 1:
					var w_cell_p := Vector2(-w_t.half_size + (w_nx + 0.5) * w_cs, -w_t.half_size + (w_nz + 0.5) * w_cs)
					if w_cell_p.distance_to(w_p2) < 110.0:
						w_ok = true
		if not w_ok:
			w_all_reach = false
			print("  site not reachable on foot: ", w_s["name"], " at ", w_p2)
	check(w_all_reach, "world 9: every future settlement site can be reached on foot from the village")
	check(w_high_reach >= 5, "world 9: high mountain ground is accessible on believable slopes (%d reachable coarse cells above 85 m)" % w_high_reach)

	# --- world 10: World Visual Overhaul 001 (anime fantasy art direction) ---
	check(AnimeStyle.shader(AnimeStyle.SHADER_ANIME) != null and AnimeStyle.shader(AnimeStyle.SHADER_OUTLINE) != null and AnimeStyle.shader(AnimeStyle.SHADER_FOLIAGE) != null and AnimeStyle.shader(AnimeStyle.SHADER_GRASS) != null and AnimeStyle.shader(AnimeStyle.SHADER_TERRAIN) != null and AnimeStyle.shader(AnimeStyle.SHADER_WATER) != null and AnimeStyle.shader(AnimeStyle.SHADER_SKY) != null, "visual 1: the anime shader set is present (Anime Toon Shader free pack + project world shaders)")
	var w_tmat := w_t.chunks[0].mesh_instance.material_override as ShaderMaterial
	check(w_tmat != null and w_tmat.shader.resource_path.find("terrain_anime") >= 0, "visual 1: terrain uses the stylized anime ground shader (painterly colour, detail daubs, soft cel sun)")
	var w_sky := world.world_environment.environment.sky
	check(w_sky != null and w_sky.sky_material is ShaderMaterial and (w_sky.sky_material as ShaderMaterial).shader.resource_path.find("sky_anime") >= 0, "visual 1: the world uses the painted anime sky shader")
	check(world.fill_light != null and world.fill_light.get_parent() == world and not world.fill_light.shadow_enabled and world.fill_light.light_energy < world.sun.light_energy and world.sun.shadow_enabled, "visual 1: warm sun with shadows plus a soft cool fill light")
	var w_sea_mat := world.water.material_override as ShaderMaterial
	var w_str_mat: ShaderMaterial = null
	if w_streams.streams.size() > 0:
		w_str_mat = (w_streams.streams[0]["mesh_instance"] as MeshInstance3D).material_override as ShaderMaterial
	check(w_sea_mat != null and w_sea_mat.shader.resource_path.find("water_anime") >= 0 and w_str_mat != null and w_str_mat.shader.resource_path.find("water_anime") >= 0, "visual 1: sea and streams use the stylized anime water shader")
	# trees: anime cel materials on every surface (bark + wind-swept leaf + ink outline)
	var w_leaf_tex := "res://Assets/nature_trees/Leaves_NormalTree_C.png"
	var w_tree_anime := true
	var w_tree_outline := false
	var w_leaf_wind := false
	for w_midx in [0, 5, 12]:
		var w_tm := TreeObject._pack_mesh(w_midx, 0)
		if w_tm == null or w_tm.get_surface_count() < 2:
			w_tree_anime = false
			continue
		for w_si in w_tm.get_surface_count():
			var w_sm := w_tm.surface_get_material(w_si) as ShaderMaterial
			if w_sm == null or w_sm.shader == null:
				w_tree_anime = false
				continue
			if w_sm.shader.resource_path.find("anime.gdshader") >= 0 or w_sm.shader.resource_path.find("anime_outline.gdshader") >= 0 or w_sm.shader.resource_path.find("outline_alpha.gdshader") >= 0:
				if w_sm.next_pass is ShaderMaterial:
					w_tree_outline = true
			elif w_sm.shader.resource_path.find("foliage_wind") >= 0:
				w_leaf_wind = float(w_sm.get_shader_parameter("wind_strength")) > 0.0 and w_sm.get_shader_parameter("albedo_texture") != null
			else:
				w_tree_anime = false
	check(w_tree_anime and w_tree_outline and w_leaf_wind, "visual 2: trees use anime cel materials with wind-swept leaf canopies, alpha cut-out ink outlines and textured bark")
	# more tree variety: 15 models (broadleaf, pine, 5 ancient twisted) and 3 leaf tints
	var w_kind_n := [0, 0, 0]
	var w_tint_seen := {}
	for w_tr2 in w_veg.trees:
		if w_tr2.variant >= 0 and w_tr2.variant < 3:
			w_kind_n[w_tr2.variant] += 1
		w_tint_seen[w_tr2.tint_index] = true
	var w_model_seen := {}
	for w_tr3 in w_veg.trees:
		w_model_seen[w_tr3.model_index] = true
	check(w_model_seen.size() >= 12 and w_tint_seen.size() >= 3 and w_kind_n[0] > 200 and w_kind_n[1] > 100 and w_kind_n[2] > 50, "visual 2: trees vary in species, size and colour (%d models used, %d leaf tints, broadleaf=%d pine=%d ancient=%d)" % [w_model_seen.size(), w_tint_seen.size(), w_kind_n[0], w_kind_n[1], w_kind_n[2]])
	# rocks: pack models + anime material + outline, rounded boulders and large formations
	var w_rock_anime := true
	for w_rmidx in [0, 3]:
		var w_rm := RockObject._rock_mesh(w_rmidx, 0)
		if w_rm == null or w_rm.get_surface_count() < 1:
			w_rock_anime = false
			continue
		var w_rsm := w_rm.surface_get_material(0) as ShaderMaterial
		if w_rsm == null or w_rsm.shader == null or w_rsm.shader.resource_path.find("anime.gdshader") < 0 or not (w_rsm.next_pass is ShaderMaterial):
			w_rock_anime = false
	var w_rock_models := {}
	var w_rock_big := 0
	for w_rk2 in w_rocks.rocks:
		w_rock_models[w_rk2.model_index] = true
		if w_rk2.size_scale >= 2.5:
			w_rock_big += 1
	check(w_rock_anime and w_rock_models.size() >= 6 and w_rock_big >= 20, "visual 3: rocks are rounded pack boulders, slabs and large formations with anime cel shading and ink outlines (%d rock models, %d large formations)" % [w_rock_models.size(), w_rock_big])
	# grass + ground cover systems (separate from terrain and vegetation)
	check(world.grass != null and world.grass.get_parent() == world and world.ground_cover != null and world.ground_cover.get_parent() == world and not w_t.is_ancestor_of(world.grass) and not w_t.is_ancestor_of(world.ground_cover), "visual 4: grass and ground cover are separate systems, not baked into the terrain")
	player.teleport(world.get_spawn_position())
	await frames(10)
	var w_gcam := root.get_camera_3d()
	if w_gcam != null:
		world.grass.draw_distance = 30.0
		world.grass.max_tiles_per_update = 999
		world.grass.refresh()
		world.ground_cover.max_tiles_per_update = 999
		world.ground_cover.refresh()
	var w_grass_tiles := 0
	var w_grass_inst := 0
	var w_grass_mesh_ok := false
	for key in world.grass.tiles:
		var node = world.grass.tiles[key]
		if node is MultiMeshInstance3D:
			w_grass_tiles += 1
			var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
			w_grass_inst += mm.instance_count
			if mm.mesh != null and mm.mesh.surface_get_material(0) is ShaderMaterial and (mm.mesh.surface_get_material(0) as ShaderMaterial).shader.resource_path.find("grass_anime") >= 0:
				w_grass_mesh_ok = true
	check(w_grass_tiles >= 3 and w_grass_inst >= 500 and w_grass_mesh_ok, "visual 4: dense curved-blade grass grows around the player in MultiMesh tiles (%d tiles, %d grass tufts)" % [w_grass_tiles, w_grass_inst])
	var w_cover_types := {}
	var w_cover_inst := 0
	for key in world.ground_cover.tiles:
		var cnode = world.ground_cover.tiles[key]
		if cnode is Node3D:
			for ch in (cnode as Node3D).get_children():
				if ch is MultiMeshInstance3D:
					w_cover_types[(ch as MultiMeshInstance3D).name] = true
					w_cover_inst += (ch as MultiMeshInstance3D).multimesh.instance_count
	check(w_cover_types.size() >= 4 and w_cover_inst >= 20, "visual 4: flowers, ferns, bushes, clovers, mushrooms and tall grass are scattered around the player (%d cover species, %d plants)" % [w_cover_types.size(), w_cover_inst])
	check(world.grass.get_parent() == world and w_veg.get_parent() == world and world.env_objects.get_parent() == world and w_rocks.get_parent() == world, "visual 4: trees and rocks stay independent objects; grass and cover are their own systems")
	world.grass.max_tiles_per_update = 2
	world.ground_cover.max_tiles_per_update = 1

	# --- world 7: temporary FAST travel button ---
	var w_touch := TouchControls.new()
	root.add_child(w_touch)
	w_touch.position = Vector2.ZERO
	w_touch.size = Vector2(1280.0, 720.0)
	pin.bind_touch(w_touch)
	await proc_frames(2)
	var w_br := w_touch.button_radius()
	check(w_touch.fast_center().distance_to(w_touch.interact_center()) >= w_br * 2.5 and w_touch.fast_center().distance_to(w_touch.jump_center()) >= w_br * 2.5 and w_touch.fast_center().distance_to(w_touch.run_center()) >= w_br * 2.5 and w_touch.fast_center().distance_to(w_touch.stick_home()) > w_br * 3.0, "world 7: FAST button does not overlap the joystick, RUN, JUMP or USE")
	check(not w_touch.fast_held and not pin.fast_wanted(), "world 7: FAST is off by default")
	player.teleport(world.get_spawn_position())
	rig.yaw = PI
	await frames(35)
	rig.yaw = PI
	Input.action_press("move_forward")
	await frames(40)
	near(player.horizontal_speed, player.walk_speed, 0.25, "world 7: normal walk speed is unchanged before FAST (%.2f m/s)" % player.walk_speed)
	var w_ft := InputEventScreenTouch.new()
	w_ft.index = 41
	w_ft.position = w_touch.fast_center()
	w_ft.pressed = true
	root.push_input(w_ft, true)
	await proc_frames(2)
	check(w_touch.fast_held and pin.fast_wanted(), "world 7: holding the FAST button turns fast travel on")
	await frames(45)
	var w_fast_walk := player.horizontal_speed
	check(w_fast_walk > player.walk_speed * 4.0 and w_fast_walk <= player.walk_speed * player.fast_speed_multiplier + 0.5, "world 7: FAST makes walking much faster while held (%.1f m/s vs %.1f m/s)" % [w_fast_walk, player.walk_speed])
	var w_ft_up := InputEventScreenTouch.new()
	w_ft_up.index = 41
	w_ft_up.position = w_touch.fast_center()
	w_ft_up.pressed = false
	root.push_input(w_ft_up, true)
	await frames(3)
	check(not w_touch.fast_held and player.horizontal_speed <= player.walk_speed + 0.3, "world 7: releasing FAST restores the normal walk speed at once (%.2f m/s)" % player.horizontal_speed)
	Input.action_release("move_forward")
	await frames(30)
	Input.action_release("run")
	player.teleport(Vector3(0.0, w_t.pad_height("tower") + 0.1, 30.0))
	rig.yaw = PI
	await frames(30)
	rig.yaw = PI
	Input.action_press("move_forward")
	Input.action_press("run")
	var w_ft2 := InputEventScreenTouch.new()
	w_ft2.index = 42
	w_ft2.position = w_touch.fast_center()
	w_ft2.pressed = true
	root.push_input(w_ft2, true)
	await proc_frames(2)
	await frames(75)
	var w_fast_run := player.horizontal_speed
	check(w_fast_run > player.run_speed * 4.0, "world 7: FAST with RUN is far faster than normal running (%.1f m/s vs %.1f m/s)" % [w_fast_run, player.run_speed])
	var w_ft2_up := InputEventScreenTouch.new()
	w_ft2_up.index = 42
	w_ft2_up.position = w_touch.fast_center()
	w_ft2_up.pressed = false
	root.push_input(w_ft2_up, true)
	await frames(3)
	check(player.horizontal_speed <= player.run_speed + 0.3, "world 7: releasing FAST restores the normal run speed (%.2f m/s)" % player.horizontal_speed)
	Input.action_release("move_forward")
	Input.action_release("run")
	await frames(30)
	player.teleport(world.get_spawn_position())
	rig.yaw = 0.0
	await frames(35)
	var w_ft3 := InputEventScreenTouch.new()
	w_ft3.index = 43
	w_ft3.position = w_touch.fast_center()
	w_ft3.pressed = true
	root.push_input(w_ft3, true)
	await proc_frames(2)
	player.queue_jump()
	await frames(12)
	check(player.state == &"air", "world 7: jumping still works while FAST is held")
	await frames(100)
	check(player.is_on_floor() and player.state == &"idle", "world 7: player lands normally with FAST held")
	var w_ft3_up := InputEventScreenTouch.new()
	w_ft3_up.index = 43
	w_ft3_up.position = w_touch.fast_center()
	w_ft3_up.pressed = false
	root.push_input(w_ft3_up, true)
	await proc_frames(2)
	near(player.walk_speed, 2.2, 0.001, "world 7: normal walk speed is not changed permanently")
	near(player.run_speed, 6.5, 0.001, "world 7: normal run speed is not changed permanently")
	pin.touch = null
	root.remove_child(w_touch)
	w_touch.free()
	rig.set_mode(CameraRig.Mode.THIRD)
	rig.yaw = 0.0
	rig.pitch = -0.32
	player.teleport(world.get_spawn_position())
	await frames(30)

	finish()

# The CanvasLayer that holds the settings menu (UI).
func ui_parent(n: Node) -> Node:
	return n.get_parent()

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
