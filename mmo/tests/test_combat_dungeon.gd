extends SceneTree
# Headless checks for Dungeon Update (update 14), kept working after update 15:
# generated dungeon, blue slimes,
# slime jump behaviour, player health + defeat state, enemy health bars, the three-hit
# M1 combo (window, reset, recovery), third-hit stun and the small forward hitbox.
# Run: godot --headless --path . --fixed-fps 60 --script res://tests/test_combat_dungeon.gd
# Exit code 0 = all checks passed, 1 = some check failed.

const FPS := 60.0

var passed := 0
var failed := 0
var game: Node3D
var player: Player
var dungeon: Dungeon

# Generic combat target used to prove the M1 system is not tied to slimes.
class DummyTarget extends Node3D:
	var hits := 0
	var total := 0.0
	func receive_hit(attack: Dictionary, _attacker: Node, _hit_pos: Vector3) -> float:
		hits += 1
		var d := float(attack.get("damage", 0.0))
		total += d
		return d

func _initialize() -> void:
	await run()

func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

func pframes(n: int) -> void:
	for i in n:
		await physics_frame

func proc_frames(n: int) -> void:
	for i in n:
		await process_frame

func tap_attack() -> void:
	var ev := InputEventAction.new()
	ev.action = "attack"
	ev.pressed = true
	Input.parse_input_event(ev)

# ---------- pure combat foundation tests (no scene, exact timing) ----------

func test_foundation_pure() -> void:
	print("--- pure combat foundation ---")
	# attack definitions: three distinct hits
	var d1 := CombatAttack.attack_for(1)
	var d2 := CombatAttack.attack_for(2)
	var d3 := CombatAttack.attack_for(3)
	check(CombatAttack.count() == 3, "m1: there are exactly three basic attacks")
	check(str(d1["anim"]) != str(d2["anim"]) and str(d2["anim"]) != str(d3["anim"]) and str(d1["anim"]) != str(d3["anim"]), "m1: each hit has its own attack animation id (%s, %s, %s)" % [d1["anim"], d2["anim"], d3["anim"]])
	check(not is_equal_approx(float(d1["hit_time"]), float(d3["hit_time"])) and not is_equal_approx(float(d1["chain_time"]), float(d2["chain_time"])) and not is_equal_approx(float(d2["chain_time"]), float(d3["chain_time"])), "m1: each hit has its own attack timing (hit %.2f/%.2f/%.2f, chain %.2f/%.2f/%.2f)" % [d1["hit_time"], d2["hit_time"], d3["hit_time"], d1["chain_time"], d2["chain_time"], d3["chain_time"]])
	check(float(d3["damage"]) > float(d2["damage"]) and float(d2["damage"]) > float(d1["damage"]) and float(d3["stun"]) > 0.0 and float(d1["stun"]) == 0.0 and float(d2["stun"]) == 0.0, "m1: damage rises per hit and only the third hit stuns")
	check(CombatAttack.INPUT_WINDOW == 0.4 and CombatAttack.RECOVERY_TIME >= 1.0 and CombatAttack.RECOVERY_TIME <= 2.0, "m1: follow-up window is 0.4 s and recovery is 1.5 s (1-2 s)")

	# sequence 1 -> 2 -> 3, cannot skip
	var c := CombatCombo.new()
	var started: Array = []
	var hits: Array = []
	c.attack_started.connect(func(i, _d): started.append(i))
	c.attack_hit.connect(func(i, _d): hits.append(i))
	var ok_press: bool = c.press()
	check(ok_press and c.state == CombatCombo.State.ATTACK and c.index == 1 and started == [1], "combo: first M1 press starts hit 1")
	c.tick(0.05)
	check(started == [1] and c.index == 1 and hits.is_empty(), "combo: no hit yet before the first hit time, still hit 1")
	c.tick(0.04)
	check(hits == [1], "combo: hit 1 lands once at its own hit time")
	c.tick(0.05)
	check(c.press() and c.buffered and c.index == 1, "combo: an early M1 inside the window is buffered for the next hit")
	c.tick(0.05)
	check(c.index == 2 and started == [1, 2], "combo: the buffered M1 starts hit 2 at the hit's chain time (no dead time)")
	c.tick(0.09)
	check(hits == [1, 2], "combo: hit 2 lands once at its own hit time")
	c.tick(0.05)
	check(c.press() and c.buffered and c.index == 2, "combo: M1 inside the window chains toward hit 3")
	c.tick(0.07)
	check(c.index == 3 and started == [1, 2, 3], "combo: hit 3 starts after hit 2")
	c.tick(0.14)
	check(hits == [1, 2, 3], "combo: hit 3 lands once at its own hit time")
	check(not c.press(), "combo: a press on hit 3 is not accepted (no hit 4, no skipping)")
	c.tick(0.31)
	check(c.state == CombatCombo.State.RECOVERY, "combo: hit 3 enters the forced recovery period")
	# recovery lockout
	var lock_start := c.time
	var lock_ok := true
	for i in 80:
		c.tick(0.01)
		if c.press():
			lock_ok = false
	c.tick(0.60)
	check(lock_ok and c.state == CombatCombo.State.RECOVERY, "combo: M1 is refused during the whole recovery period (1.4 s in)")
	c.tick(0.11)
	check(c.state == CombatCombo.State.IDLE and c.index == 0, "combo: recovery ends after about 1.5 s and the combo is idle (%.2f s)" % (lock_start + 1.51))
	check(c.press() and c.index == 1, "combo: after recovery the next M1 starts again at hit 1")

	# cannot skip directly to hit 3
	var c_skip := CombatCombo.new()
	c_skip.press()
	c_skip.tick(0.20)
	check(c_skip.index == 1, "combo: one M1 press plus waiting never jumps ahead to hit 2 or 3")
	c_skip.press()
	c_skip.tick(0.15)
	check(c_skip.index == 2, "combo: even with fast presses, hit 2 comes before hit 3")
	check(c_skip.index != 3, "combo: the third hit cannot be reached without the second hit")

	# 0.4 s follow-up window: inside accepted, outside resets
	var c_in := CombatCombo.new()
	c_in.press()
	c_in.tick(float(d1["hit_time"]))				# hit 1 lands
	c_in.tick(0.40)								# exactly 0.40 s after the hit
	check(c_in.in_window() and absf(c_in.window_left()) < 0.0001, "window: follow-up is still open at exactly 0.40 s after the hit")
	check(c_in.press() and c_in.index == 2, "window: a press at 0.40 s after the hit starts hit 2")
	var c_late := CombatCombo.new()
	var late_started: Array = []
	c_late.attack_started.connect(func(i, _d): late_started.append(i))
	c_late.press()
	c_late.tick(float(d1["hit_time"]))
	c_late.tick(0.41)
	check(not c_late.in_window() and c_late.state == CombatCombo.State.IDLE and c_late.index == 0, "window: after 0.40 s the follow-up window is closed and the combo resets")
	check(c_late.press() and c_late.index == 1 and late_started == [1, 1], "window: the next press after a missed window starts from hit 1")

	# CombatHealth: clamping, signals, no damage when dead
	var h := CombatHealth.new()
	h.configure(60.0)
	var changes: Array = []
	var died_n := [0]
	h.changed.connect(func(cur, mx): changes.append([cur, mx]))
	h.died.connect(func(_hit): died_n[0] += 1)
	var lost := h.apply_damage(25.0)
	check(is_equal_approx(lost, 25.0) and is_equal_approx(h.current, 35.0) and changes.size() == 1 and is_equal_approx(float(changes[0][0]), 35.0) and is_equal_approx(float(changes[0][1]), 60.0), "health: damage lowers health and emits changed(current, max)")
	h.apply_damage(999.0)
	check(is_equal_approx(h.current, 0.0) and h.is_dead and died_n[0] == 1, "health: health stops at zero (never negative) and emits died")
	check(is_equal_approx(h.apply_damage(10.0), 0.0) and is_equal_approx(h.current, 0.0), "health: a dead target takes no more damage")
	h.restore()
	check(is_equal_approx(h.current, 60.0) and not h.is_dead, "health: restore() fills health and clears the dead state")
	h.free()

# ---------- live game tests ----------

func enter_dungeon() -> void:
	var packed := load("res://main.tscn") as PackedScene
	game = packed.instantiate()
	root.add_child(game)
	await proc_frames(6)
	player = game.player
	var world: World = game.get_node("World") as World
	world.portal.interact(player)
	await proc_frames(5)
	await pframes(20)
	dungeon = game.dungeon as Dungeon

func park_all() -> void:
	for s in dungeon.slimes:
		if is_instance_valid(s):
			reset_slime(s, s.global_position)
			s.player = null
	if player.combat != null:
		player.combat.combo.cancel()
	game.player_input.reset_pending()

func reset_slime(s: BlueSlime, pos: Vector3) -> void:
	s.set_active(true)
	s.global_position = pos
	s.velocity = Vector3.ZERO
	s.state = BlueSlime.State.IDLE
	s.wait_left = 0.0
	s.stun_left = 0.0
	s._stuck_jumps = 0
	s._knock = Vector3.ZERO
	s._was_airborne = false
	s._air_t = 0.0
	s._squash_t = 0.0
	s.last_land_blocked = false
	s.rotation.y = 0.0

func place_player(pos: Vector3, yaw := 0.0) -> void:
	if player.is_defeated:
		player.revive()
	player.health.restore()
	player.teleport(pos)
	player.facing_yaw = yaw
	player.velocity = Vector3.ZERO
	if player.combat != null:
		player.combat.combo.cancel()
	game.player_input.reset_pending()
	await pframes(20)

func sphere_hit(space: PhysicsDirectSpaceState3D, pos: Vector3, r: float, mask: int, excl: Array = []) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, pos)
	q.collision_mask = mask
	q.exclude = excl
	return not space.intersect_shape(q, 1).is_empty()

func test_rooms() -> void:
	print("--- 1. dungeon rooms ---")
	# Update 15: the rooms now come from the room generator (patterns + seed).
	check(dungeon.layout["valid"] and dungeon.rooms_built == dungeon.sections.size() and dungeon.sections.size() >= 4, "dungeon: a valid generated dungeon is built (%d sections, pattern %s)" % [dungeon.sections.size(), str(dungeon.layout["pattern"])])
	var chain_ok := true
	var secs: Array = dungeon.sections
	for i in range(secs.size() - 1):
		if DungeonGenerator.shared_opening(secs[i], secs[i + 1]) == "":
			chain_ok = false
	check(chain_ok, "dungeon: every section is connected to the next one through an aligned opening")
	check(str(secs[0]["role"]) == "entrance" and str(secs[secs.size() - 1]["role"]) == "boss", "dungeon: entrance first, boss room last")
	var space := dungeon.get_world_3d().direct_space_state
	# every section has a solid floor at y = 0
	var floors_ok := true
	for sec in secs:
		var c: Vector2 = sec["center"]
		var ray := PhysicsRayQueryParameters3D.create(Vector3(c.x, 2.0, c.y), Vector3(c.x, -1.0, c.y), 1)
		ray.exclude = [player.get_rid()]
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or absf((hit["position"] as Vector3).y) > 0.05:
			floors_ok = false
	check(floors_ok, "dungeon: every room and hallway has a solid floor at y = 0")
	# walls beside an opening are solid: probe the entrance wall on a side that has a wall
	var esec: Dictionary = secs[0]
	var ec: Vector2 = esec["center"]
	var esz: Vector2 = esec["size"]
	var wall_ok := true
	for side in esec["sides"]:
		var n := _outward(side)
		var half := esz.x * 0.5 if n.x != 0.0 else esz.y * 0.5
		if not sphere_hit(space, Vector3(ec.x + n.x * (half + 0.4), 1.2, ec.y + n.y * (half + 0.4)), 0.3, 1):
			wall_ok = false
	check(wall_ok, "dungeon: outer walls are solid (%d wall sides of the entrance room)" % (esec["sides"] as Array).size())
	# the passage from a section centre up to its closed gate is clear of walls
	var passage_ok := true
	for i in range(secs.size() - 1):
		var gate: DungeonGate = dungeon.gate_for(str(secs[i]["id"]))
		if gate == null:
			continue
		var a: Vector2 = secs[i]["center"]
		var b: Vector2 = secs[i + 1]["center"]
		var d := (b - a).normalized()
		var stop := (gate.global_position - Vector3(a.x, gate.global_position.y, a.y)).dot(Vector3(d.x, 0.0, d.y)) - 0.8
		var t := 0.0
		while t < stop:
			if sphere_hit(space, Vector3(a.x + d.x * t, 1.0, a.y + d.y * t), 0.3, 1, [player.get_rid()]):
				passage_ok = false
			t += 0.5
	check(passage_ok, "dungeon: the passages from every section centre to its gate are open (no wall blocks the way)")
	# ceilings: one visual slab per section
	var ceilings := 0
	for ch in dungeon.structure.get_children():
		pass
	for sec in secs:
		for ch in (sec["visual"] as Node).get_children():
			if ch is MeshInstance3D and (ch as MeshInstance3D).mesh is BoxMesh:
				var bm := (ch as MeshInstance3D).mesh as BoxMesh
				if absf(bm.size.y - DungeonLayout.CEILING_THICKNESS) < 0.01 and (ch as MeshInstance3D).position.y > 5.5:
					ceilings += 1
	check(ceilings == secs.size(), "dungeon: every section has a ceiling (%d ceiling slabs for %d sections)" % [ceilings, secs.size()])
	check(dungeon.spawns.has("entrance") and dungeon.get_spawn_position("entrance").distance_to(DungeonLayout.SPAWNS["entrance"]) < 0.01, "dungeon: entrance spawn point is unchanged")

func _outward(side: String) -> Vector2:
	match side:
		"west": return Vector2(-1, 0)
		"east": return Vector2(1, 0)
		"north": return Vector2(0, -1)
		_: return Vector2(0, 1)

func test_slimes_spawn() -> void:
	print("--- 2. blue slimes ---")
	# Update 15: slimes are spread over the encounter rooms and hallways of the run.
	check(dungeon.slimes.size() >= 4 and dungeon.slimes_root != null and dungeon.slimes_root.get_child_count() == dungeon.slimes.size(), "slimes: all encounter slimes are spawned under the slimes root (%d)" % dungeon.slimes.size())
	var group_enemies := get_nodes_in_group("enemies")
	check(group_enemies.size() == dungeon.slimes.size() + (1 if dungeon.boss != null else 0), "enemies: slimes plus the one boss exist in the enemies group (%d)" % group_enemies.size())
	var same_type := true
	var all_blue_alpha := true
	var all_round := true
	var all_bars := true
	var inside_section := true
	var on_floor := true
	var idx := 0
	for s in dungeon.slimes:
		if not (s is BlueSlime):
			same_type = false
			continue
		if s.get_script() != dungeon.slimes[0].get_script():
			same_type = false
		# each slime stands inside the section that registered it
		var sec_idx := -1
		for i in dungeon.sections.size():
			if dungeon.sections[i]["enemies"].has(s):
				sec_idx = i
		if sec_idx < 0 or not (dungeon.sections[sec_idx]["bounds"] as Rect2).grow(-0.4).has_point(Vector2(s.global_position.x, s.global_position.z)):
			inside_section = false
			print("  slime not inside its section: ", s.global_position)
		if absf(s.global_position.y) > 0.4:
			on_floor = false
		var body: MeshInstance3D = s.visual.get_node_or_null("Body") as MeshInstance3D
		if body == null or not (body.mesh is SphereMesh):
			all_round = false
		else:
			var m := body.material_override as StandardMaterial3D
			if m == null or m.albedo_color.b < 0.6 or m.albedo_color.b < m.albedo_color.r + 0.25 or m.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA or m.albedo_color.a >= 0.99 or m.albedo_color.a < 0.3:
				all_blue_alpha = false
		if s.health_bar == null or s.health_bar.get_parent() != s or s.health_bar.position.y < 1.0:
			all_bars = false
		else:
			var bm2 := s.health_bar.back.material_override as StandardMaterial3D
			var fm := s.health_bar.fill.material_override as StandardMaterial3D
			if bm2 == null or fm == null or bm2.billboard_mode != BaseMaterial3D.BILLBOARD_ENABLED or fm.billboard_mode != BaseMaterial3D.BILLBOARD_ENABLED:
				all_bars = false
		idx += 1
	check(same_type, "slimes: all ordinary enemies are the same type (BlueSlime)")
	check(inside_section, "slimes: every slime stands inside its own encounter section")
	check(all_round, "slimes: each has a simple rounded slime body (squashed sphere)")
	check(all_blue_alpha, "slimes: each is blue and slightly transparent (alpha 0.72)")
	check(all_bars, "slimes: each has a small billboard health bar above it")
	var waits_ok := true
	for i in dungeon.sections.size():
		var n := 0
		for e in dungeon.sections[i]["enemies"]:
			if e is BlueSlime:
				if (e as BlueSlime).wait_time < 2.0 or (e as BlueSlime).wait_time > 3.0:
					waits_ok = false
				n += 1
	check(waits_ok, "slimes: wait times are inside 2-3 s")
	await pframes(6)
	var bars_hidden := true
	for s in dungeon.slimes:
		if (s.health_bar.visible and not s.active):
			bars_hidden = false
	check(bars_hidden, "slimes: health bars are hidden while their encounter has not started")

func test_slime_jumps() -> void:
	print("--- 3-6. slime jumps, waits, shorter jumps, contact damage ---")
	var s: BlueSlime = dungeon.slimes[0]
	park_all()
	# --- full jump at the fixed distance (inside the 18 x 24 m entrance room) ---
	await place_player(Vector3(0.0, 0.08, -8.0))		# 6 m away > 4 m jump distance
	reset_slime(s, Vector3(0.0, 0.08, -2.0))
	s.player = player
	var guard := 0
	while s.state != BlueSlime.State.JUMP and guard < 120:
		await physics_frame
		guard += 1
	check(s.state == BlueSlime.State.JUMP and s.jumps_started == 1, "slimes: detect the player inside detection range and start a jump (after %d frames)" % guard)
	check(is_equal_approx(s.last_jump_distance, BlueSlime.JUMP_DISTANCE), "slimes: far player -> fixed jump distance %.1f m" % s.last_jump_distance)
	# air time of a full jump
	var air_frames := 0
	guard = 0
	while s.state == BlueSlime.State.JUMP and guard < 240:
		await physics_frame
		air_frames += 1
		guard += 1
	check(s.state == BlueSlime.State.WAIT, "slimes: the jump ends with a landing (%d frames in the air)" % air_frames)
	var disp := Vector2(s.global_position.x - s._jump_from.x, s.global_position.z - s._jump_from.z)
	check(absf(disp.length() - BlueSlime.JUMP_DISTANCE) < 0.45, "slimes: the full jump covers about 4.0 m (%.2f m)" % disp.length())
	check(s.global_position.z < s._jump_from.z - 3.0, "slimes: the jump goes toward the player")
	check(absf(s.global_position.y) < 0.4, "slimes: the slime lands back on the dungeon floor")
	# --- wait 2-3 s after landing, then jump again ---
	var wait_frames := 0
	guard = 0
	while s.state == BlueSlime.State.WAIT and guard < 400:
		await physics_frame
		guard += 1
		if s.state == BlueSlime.State.WAIT:
			wait_frames += 1
	var waited := float(wait_frames) / FPS
	check(s.state == BlueSlime.State.JUMP and s.jumps_started == 2, "slimes: after the wait the slime jumps again")
	check(waited >= s.wait_time - 0.07 and waited <= s.wait_time + 0.12, "slimes: it waited about %.1f s on the ground (2-3 s rule, measured %.2f s)" % [s.wait_time, waited])
	# player is now about 2 m away -> shorter jump that lands on the player and hurts
	check(s.last_jump_distance < BlueSlime.JUMP_DISTANCE and absf(s.last_jump_distance - 2.0) < 0.8, "slimes: closer player -> the jump is shortened (%.2f m)" % s.last_jump_distance)
	guard = 0
	while s.state != BlueSlime.State.WAIT and guard < 240:	# wait for the short jump to land
		await physics_frame
		guard += 1
	check(is_equal_approx(player.health.current, 90.0), "contact: landing on the player deals 10 contact damage (health 100 -> %.0f)" % player.health.current)
	check(s.jumps_landed == 2, "slimes: two jumps and two landings so far")
	# no continuous damage while standing on the player: waiting does not hurt more
	await pframes(40)
	check(is_equal_approx(player.health.current, 90.0), "contact: damage is applied on the landing hit only, not every frame")
	# --- a very close jump: short hop directly onto the player ---
	park_all()
	await place_player(Vector3(0.0, 0.08, -8.0))
	reset_slime(s, Vector3(0.0, 0.08, -7.0))		# 1.0 m away
	s.player = player
	guard = 0
	while s.state != BlueSlime.State.JUMP and guard < 120:
		await physics_frame
		guard += 1
	check(s.state == BlueSlime.State.JUMP and s.last_jump_distance >= 0.9 and s.last_jump_distance <= 1.08, "slimes: very close player -> short jump directly at the player (%.2f m)" % s.last_jump_distance)
	var close_frames := 0
	guard = 0
	while s.state == BlueSlime.State.JUMP and guard < 240:
		await physics_frame
		close_frames += 1
		guard += 1
	check(close_frames < air_frames - 8, "slimes: the close jump is a short hop (%d frames vs %d for a full jump)" % [close_frames, air_frames])
	check(is_equal_approx(player.health.current, 90.0), "contact: the short hop also deals contact damage on landing (health 100 -> %.0f)" % player.health.current)
	# --- second slime also jumps the fixed 4 m distance ---
	var s2: BlueSlime = dungeon.slimes[1]
	park_all()
	await place_player(Vector3(0.0, 0.08, -2.0))		# 8 m from the slime start position
	reset_slime(s2, Vector3(0.0, 0.08, 6.0))
	s2.player = player
	guard = 0
	while s2.state != BlueSlime.State.JUMP and guard < 120:
		await physics_frame
		guard += 1
	guard = 0
	while s2.state == BlueSlime.State.JUMP and guard < 240:
		await physics_frame
		guard += 1
	var disp2 := Vector2(s2.global_position.x - s2._jump_from.x, s2.global_position.z - s2._jump_from.z).length()
	check(s2.jumps_started == 1 and absf(disp2 - BlueSlime.JUMP_DISTANCE) < 0.45, "slimes: a second slime jumps the same fixed distance (%.2f m)" % disp2)
	# --- a wall hides the player: no jump at an unreachable position ---
	# Pick a wall side of the entrance room that has no opening (the pattern can rotate
	# the entrance, so the open side is different between runs).
	park_all()
	await place_player(Vector3(0.0, 0.08, 7.5))
	var esec: Dictionary = dungeon.section_by_id("entrance")
	var ec: Vector2 = esec["center"]
	var esz: Vector2 = esec["size"]
	var side: String = str((esec["sides"] as Array)[0])
	var n := _outward(side)
	var half := esz.x * 0.5 if n.x != 0.0 else esz.y * 0.5
	var inside_d := half - 1.0
	reset_slime(s, Vector3(ec.x + n.x * inside_d, 0.08, ec.y + n.y * inside_d))	# next to the outer wall
	s.player = player
	player.teleport(Vector3(ec.x + n.x * (half + 2.2), 6.0, ec.y + n.y * (half + 2.2)))	# outside, behind the wall
	var before_jumps := s.jumps_started
	await pframes(60)
	check(s.jumps_started == before_jumps and s.state == BlueSlime.State.IDLE, "slimes: a wall blocks detection, so the slime does not jump at a player it cannot reach (%s wall)" % side)
	# the slime stays on the floor and never passes through the wall on its own
	var stay_d := (s.global_position.x - ec.x) * n.x + (s.global_position.z - ec.y) * n.y
	check(stay_d < half - 0.2 and absf(s.global_position.y) < 0.4, "slimes: the slime stays inside the room and on the floor next to the wall (%.2f m from the centre, y %.2f)" % [stay_d, s.global_position.y])
	# the blocked / stuck guards exist in the enemy code (no endless hopping at a wall)
	var slime_src := FileAccess.get_file_as_string("res://scripts/dungeon/blue_slime.gd")
	check(slime_src.contains("_stuck_jumps >= 2") and slime_src.contains("last_land_blocked") and slime_src.contains("_clear_line"), "slimes: a blocked jump line is refused and repeated stuck jumps hold the turn until the player moves")
	park_all()

func test_enemy_bars() -> void:
	print("--- 8. enemy health bars ---")
	var s: BlueSlime = dungeon.slimes[0]
	park_all()
	reset_slime(s, Vector3(-2.0, 0.08, 0.0))
	await pframes(10)
	var bar := s.health_bar
	var full_w := bar.fill_width()
	check(bar.visible and absf(full_w - EnemyHealthBar.BAR_WIDTH) < 0.01, "bars: full health shows a full bar (%.2f m)" % full_w)
	var above := bar.global_position.y - s.global_position.y
	check(above > 1.0 and absf(bar.global_position.x - s.global_position.x) < 0.01 and absf(bar.global_position.z - s.global_position.z) < 0.01, "bars: the bar stays above the enemy (%.2f m up)" % above)
	s.health.apply_damage(30.0, null, {"id": "test"})
	var half_w := bar.fill_width()
	check(bar.visible and absf(half_w - full_w * 0.5) < 0.02, "bars: the bar updates at once when the enemy takes damage (%.2f -> %.2f m)" % [full_w, half_w])
	check(absf(s.health.current - 30.0) < 0.01 and absf(bar.fill.scale.x - 0.5) < 0.02, "bars: it shows the remaining health (30 of 60)")
	s.global_position = Vector3(2.0, 0.08, 1.0)
	await pframes(2)
	check(absf(bar.global_position.y - s.global_position.y - above) < 0.01 and absf(bar.global_position.x - s.global_position.x) < 0.01, "bars: the bar follows the enemy when it moves (always above it)")
	s.health.restore()
	await pframes(2)
	check(bar.visible and absf(bar.fill_width() - EnemyHealthBar.BAR_WIDTH) < 0.01, "bars: healing shows a full bar again")

func test_m1_integration() -> void:
	print("--- 9-11, 13. M1 combo with real input ---")
	park_all()
	await place_player(Vector3(0.0, 0.08, 0.0))
	var combat: PlayerCombat = player.combat
	var combo: CombatCombo = combat.combo
	var started: Array = []
	var hits: Array = []
	var on_started := func(i, _d): started.append(i)
	var on_hit := func(i, _d): hits.append(i)
	combo.attack_started.connect(on_started)
	combo.attack_hit.connect(on_hit)
	check(InputMap.has_action("attack"), "input: the M1 attack action exists (left mouse button)")
	check(game.player_input != null and player.get_node_or_null("Combat") == combat, "input: the player has the shared combat component")
	# --- hit 1 ---
	tap_attack()
	await pframes(2)
	check(combo.state == CombatCombo.State.ATTACK and combo.index == 1 and started == [1], "m1: M1 press starts the first attack (index 1)")
	await proc_frames(1)
	var avatar := player.get_node_or_null("Avatar") as PlayerAvatar
	var mazat: MazatCharacter = avatar._char if avatar != null else null
	check(mazat != null and mazat.mode == "attack" and mazat.attack_kind == 1, "m1: the first attack plays its own animation (attack pose 1)")
	# wait until hit 1 landed and the chain is open
	await wait_combo_time(combo, 0.20)
	check(combo.index == 1 and hits == [1], "m1: hit 1 landed once on its own timing")
	# --- hit 2 (press in the 0.4 s window) ---
	tap_attack()
	await pframes(2)
	check(combo.index == 2 and started == [1, 2], "m1: a second M1 inside the window performs hit 2 as a follow-up")
	await proc_frames(1)
	check(mazat.mode == "attack" and mazat.attack_kind == 2, "m1: the second attack plays a different animation (attack pose 2)")
	await wait_combo_time(combo, 0.20)
	check(hits == [1, 2], "m1: hit 2 landed once on its own timing")
	# --- hit 3 ---
	tap_attack()
	await pframes(2)
	check(combo.index == 3 and started == [1, 2, 3], "m1: a third M1 inside the window performs hit 3")
	await proc_frames(1)
	check(mazat.mode == "attack" and mazat.attack_kind == 3, "m1: the third attack plays a different animation (attack pose 3)")
	# distinct placeholder poses in code
	if mazat != null:
		mazat.attack_phase = 0.35
		mazat.attack_kind = 1
		var p1: Dictionary = mazat._attack_pose()
		mazat.attack_kind = 2
		var p2: Dictionary = mazat._attack_pose()
		mazat.attack_kind = 3
		var p3: Dictionary = mazat._attack_pose()
		var arm_l: String = "J_Bip_L_UpperArm"
		var arm_r: String = "J_Bip_R_UpperArm"
		check(p1[arm_r] != p2[arm_r] and p2[arm_l] != p3[arm_l] and p1[arm_r] != p3[arm_r], "m1: the three attack poses move different arms (distinct poses)")
	# wait for hit 3 and the recovery
	await wait_combo_time(combo, 0.20)
	check(hits == [1, 2, 3], "m1: hit 3 landed once at its own timing")
	await wait_combo_state(combo, CombatCombo.State.RECOVERY, 40)
	check(combo.state == CombatCombo.State.RECOVERY, "m1: after the third hit the player is forced into recovery")
	# --- 13: no attacks during recovery ---
	var started_before := started.size()
	var recovery_frames := 0
	var pressed_during := 0
	var still_recovery_while_pressing := true
	while combo.state == CombatCombo.State.RECOVERY and recovery_frames < 200:
		if recovery_frames % 12 == 0:
			tap_attack()
			pressed_during += 1
		await physics_frame
		recovery_frames += 1
		if combo.state == CombatCombo.State.RECOVERY and started.size() != started_before:
			still_recovery_while_pressing = false
	check(still_recovery_while_pressing and started.size() == started_before and pressed_during >= 5, "recovery: M1 presses during recovery never start an attack (%d presses ignored)" % pressed_during)
	var recovery_s := float(recovery_frames) / FPS
	check(recovery_s >= 1.35 and recovery_s <= 1.65, "recovery: recovery lasts about 1.5 s (measured %.2f s)" % recovery_s)
	check(combo.state == CombatCombo.State.IDLE and combo.index == 0, "recovery: after recovery the combo is idle")
	# --- after recovery, hit 1 again ---
	tap_attack()
	await pframes(2)
	check(combo.state == CombatCombo.State.ATTACK and combo.index == 1 and started.size() == started_before + 1 and started[-1] == 1, "recovery: after recovery the next M1 starts again from hit 1")
	combat.combo.cancel()
	# --- 11: waiting too long resets the combo ---
	started.clear()
	await pframes(2)
	tap_attack()
	await pframes(2)
	check(combo.index == 1 and started == [1], "reset: hit 1 started")
	var reset_frames := 0
	while combo.state != CombatCombo.State.IDLE and reset_frames < 90:
		await physics_frame
		reset_frames += 1
	check(combo.state == CombatCombo.State.IDLE and combo.index == 0 and started == [1], "reset: without a follow-up press inside the 0.4 s window the combo resets (after %.2f s)" % (float(reset_frames) / FPS))
	tap_attack()
	await pframes(2)
	check(combo.index == 1 and started == [1, 1], "reset: the next M1 after the reset starts from hit 1 again")
	combat.combo.cancel()
	combo.attack_started.disconnect(on_started)
	combo.attack_hit.disconnect(on_hit)
	await pframes(2)

func wait_combo_time(combo: CombatCombo, t: float) -> void:
	var guard := 0
	while combo.state == CombatCombo.State.ATTACK and combo.time < t and guard < 120:
		await physics_frame
		guard += 1

func wait_combo_state(combo: CombatCombo, want: CombatCombo.State, max_frames: int) -> void:
	var guard := 0
	while combo.state != want and guard < max_frames:
		await physics_frame
		guard += 1

func test_stun_and_hitbox() -> void:
	print("--- 7, 12, 14. hitbox, stun and damage ---")
	var s: BlueSlime = dungeon.slimes[0]
	var s_b: BlueSlime = dungeon.slimes[1]
	var s_c: BlueSlime = dungeon.slimes[2]
	park_all()
	# put other slimes out of the way first (back row of the entrance room, behind the player)
	for i in dungeon.slimes.size():
		if dungeon.slimes[i] != s:
			reset_slime(dungeon.slimes[i], Vector3(-8.0 + 1.3 * float(i), 0.08, -9.6))
	dungeon.slimes[0].global_position = Vector3(0.0, 0.08, 1.4)
	# --- 12: full combo on a slime in front: damage 12 + 14 + 20, third hit stuns ---
	await place_player(Vector3(0.0, 0.08, 0.0), 0.0)		# facing +Z
	reset_slime(s, Vector3(0.0, 0.08, 1.4))			# slime 1.4 m in front
	for i in dungeon.slimes.size():
		if dungeon.slimes[i] != s and dungeon.slimes[i] != s_b and dungeon.slimes[i] != s_c:
			reset_slime(dungeon.slimes[i], Vector3(-8.0 + 1.3 * float(i), 0.08, -9.6))
	s.health.restore()
	# keep the slime still for the test (it is waiting on the ground, player in sight)
	s.state = BlueSlime.State.WAIT
	s.wait_left = 20.0
	s.player = player
	await pframes(2)
	var hp0 := s.health.current
	# hit 1
	tap_attack()
	await pframes(2)
	await wait_combo_time(player.combat.combo, 0.20)
	check(is_equal_approx(s.health.current, hp0 - 12.0), "damage: first M1 hit deals 12 damage once (%.0f -> %.0f)" % [hp0, s.health.current])
	# hit 2
	tap_attack()
	await pframes(2)
	await wait_combo_time(player.combat.combo, 0.20)
	check(is_equal_approx(s.health.current, hp0 - 26.0), "damage: second M1 hit deals 14 more damage once (%.0f)" % s.health.current)
	# hit 3
	tap_attack()
	await pframes(2)
	await wait_combo_time(player.combat.combo, 0.20)
	check(is_equal_approx(s.health.current, hp0 - 46.0), "damage: third M1 hit deals 20 more damage once (%.0f left of %.0f)" % [s.health.current, hp0])
	check(s.health_bar.fill_width() < EnemyHealthBar.BAR_WIDTH * 0.3 and s.health_bar.fill_width() > 0.0, "bars: the slime health bar shows the new lower health at once (%.2f m wide)" % s.health_bar.fill_width())
	check(s.state == BlueSlime.State.STUN and s.stun_left > 0.0, "stun: the third hit stuns the slime it hit (stun %.2f s left)" % s.stun_left)
	var stun_start_pos := s.global_position
	# during the stun the slime cannot start a jump or behave normally
	var stun_jumps_before := s.jumps_started
	var stun_frames := 0
	while s.state == BlueSlime.State.STUN and stun_frames < 120:
		await physics_frame
		stun_frames += 1
	check(s.jumps_started == stun_jumps_before, "stun: a stunned slime does not jump or act normally while stunned")
	var stun_move := Vector2(s.global_position.x - stun_start_pos.x, s.global_position.z - stun_start_pos.z).length()
	check(stun_move < 0.7, "stun: the third hit does not launch the slime far (moved %.2f m)" % stun_move)
	var stun_s := float(stun_frames) / FPS
	check(stun_s >= 0.55 and stun_s <= 1.05, "stun: the stun is short (about 0.8 s, measured %.2f s)" % stun_s)
	check(s.state == BlueSlime.State.WAIT and is_equal_approx(s.wait_left, s.wait_time), "stun: after the stun the slime recovers and waits again (normal behaviour back)")
	check(not s.health.is_dead and s.state != BlueSlime.State.DEAD, "damage: the slime survived the full combo (60 health, 46 damage)")
	# let the combo finish and recover
	await wait_combo_state(player.combat.combo, CombatCombo.State.IDLE, 160)
	# --- 14: small forward-facing hitbox ---
	park_all()
	await place_player(Vector3(0.0, 0.08, 0.0), 0.0)		# facing +Z
	reset_slime(s, Vector3(0.0, 0.08, 1.5))			# in front, inside reach
	reset_slime(s_b, Vector3(0.0, 0.08, -0.6))		# directly behind the player
	reset_slime(s_c, Vector3(2.4, 0.08, 0.8))		# front-right, out of the small box
	s.health.restore()
	s_b.health.restore()
	s_c.health.restore()
	# box size is small and sits directly in front of the player
	var def1 := CombatAttack.attack_for(1)
	var box := CombatAttack.hitbox_size(def1)
	check(box.x <= 1.5 and box.z <= 2.0 and box.y <= 1.8, "hitbox: small box in front of the player (%.2f x %.2f x %.2f m)" % [box.x, box.z, box.y])
	var xf := CombatAttack.hitbox_transform(player.global_position, 0.0, def1)
	var fwd := CombatAttack.forward(0.0)
	check(is_equal_approx(xf.origin.z - player.global_position.z, float(def1["reach"]) * 0.5) and xf.origin.x == player.global_position.x and absf(fwd.z - 1.0) < 0.001, "hitbox: the box is centred directly in front, along the facing direction")
	# one M1: hits the slime in front only
	tap_attack()
	await pframes(2)
	await wait_combo_time(player.combat.combo, 0.12)
	check(is_equal_approx(s.health.current, 48.0), "hitbox: the slime in front takes the hit (60 -> %.0f)" % s.health.current)
	check(is_equal_approx(s_b.health.current, 60.0), "hitbox: the slime behind the player is not hit")
	check(is_equal_approx(s_c.health.current, 60.0), "hitbox: the slime to the side and out of reach is not hit")
	check(is_equal_approx(s.health.current, 48.0) and player.combat.hits_landed >= 1, "hitbox: one attack deals damage once per target")
	await pframes(40)
	check(is_equal_approx(s.health.current, 48.0), "hitbox: the same swing never damages the same enemy a second time")
	# hitbox follows the facing direction: face +X, slime in front along +X is hit; old front is not
	player.combat.combo.cancel()
	park_all()
	await place_player(Vector3(0.0, 0.08, 0.0), PI * 0.5)	# facing +X
	reset_slime(s, Vector3(1.5, 0.08, 0.0))			# in front along +X
	reset_slime(s_b, Vector3(-2.5, 0.08, 0.0))		# behind along -X
	s.health.restore()
	s_b.health.restore()
	check(absf(CombatAttack.forward(PI * 0.5).x - 1.0) < 0.001, "hitbox: facing yaw turns the forward direction (yaw 90 deg -> +X)")
	tap_attack()
	await pframes(2)
	await wait_combo_time(player.combat.combo, 0.12)
	check(is_equal_approx(s.health.current, 48.0) and is_equal_approx(s_b.health.current, 60.0), "hitbox: after turning, only the enemy in the new facing direction is hit (front %.0f, behind %.0f)" % [s.health.current, s_b.health.current])
	player.combat.combo.cancel()
	# out of reach: an enemy in front but farther than the small box is not hit
	park_all()
	await place_player(Vector3(0.0, 0.08, 0.0), PI * 0.5)
	reset_slime(s, Vector3(3.2, 0.08, 0.0))
	s.health.restore()
	tap_attack()
	await pframes(2)
	await wait_combo_time(player.combat.combo, 0.12)
	check(is_equal_approx(s.health.current, 60.0), "hitbox: an enemy 3.2 m in front is outside the short attack range and is not hit")
	player.combat.combo.cancel()
	# --- generic target: the M1 system is not hard-coded for slimes ---
	park_all()
	await place_player(Vector3(0.0, 0.08, 0.0), 0.0)
	for i in dungeon.slimes.size():
		reset_slime(dungeon.slimes[i], Vector3(-8.0 + 1.3 * float(i), 0.08, -9.6))
	var dummy := DummyTarget.new()
	dummy.name = "DummyTarget"
	dummy.position = Vector3(0.0, 0.0, 1.2)
	var area := Area3D.new()
	area.collision_layer = 1 << (CombatAttack.HURTBOX_LAYER - 1)
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.5
	cs.shape = sph
	cs.position = Vector3(0.0, 0.6, 0.0)
	area.add_child(cs)
	dummy.add_child(area)
	dungeon.add_child(dummy)
	await pframes(2)
	tap_attack()
	await pframes(2)
	await wait_combo_time(player.combat.combo, 0.12)
	check(dummy.hits == 1 and is_equal_approx(dummy.total, 12.0), "architecture: any combatant with a hurtbox and receive_hit() can be hit, not only slimes (%d hit, %.0f damage)" % [dummy.hits, dummy.total])
	player.combat.combo.cancel()
	dummy.queue_free()
	await pframes(2)

func test_player_health_and_defeat() -> void:
	print("--- 7. player health, defeat state and health UI ---")
	park_all()
	await place_player(Vector3(0.0, 0.08, 0.0))
	var h: CombatHealth = player.health
	check(h != null and h.get_parent() == player and is_equal_approx(h.max_health, 100.0) and is_equal_approx(h.current, 100.0), "player health: maximum health is 100 and the player starts full")
	var changes: Array = []
	var def_n := [0]
	var on_changed := func(cur, mx): changes.append([cur, mx])
	var on_def := func(): def_n[0] += 1
	h.changed.connect(on_changed)
	player.defeated.connect(on_def)
	# the UI bar is on screen and bound to the player health
	var bar := game.get_node_or_null("UI/PlayerHealthBar") as PlayerHealthBar
	check(bar != null and bar.player == player and bar.health == h and bar.bar_rect().size.x > 100.0 and bar.bar_rect().position.y > SettingsMenu.BTN_RECT.end.y, "player health UI: a clear health bar is shown under the settings button")
	# a slime contact hit lowers health through the shared health system
	var s: BlueSlime = dungeon.slimes[0]
	h.apply_damage(20.0, null, {"id": "test"})
	check(is_equal_approx(h.current, 80.0) and changes.size() == 1 and is_equal_approx(float(changes[0][0]), 80.0), "player health: damage lowers health correctly (100 -> %.0f) and the UI gets the change" % h.current)
	# real slime contact hit (jump landing on the player)
	reset_slime(s, Vector3(0.0, 0.08, 1.0))
	s.player = player
	await pframes(1)
	var guard := 0
	while s.state != BlueSlime.State.JUMP and guard < 120:
		await physics_frame
		guard += 1
	guard = 0
	while s.state != BlueSlime.State.WAIT and guard < 240:
		await physics_frame
		guard += 1
	check(is_equal_approx(h.current, 70.0), "player health: a slime contact attack reduces player health (80 -> %.0f)" % h.current)
	park_all()
	# death / defeat state
	player.receive_hit({"id": "test_big", "damage": 999.0}, null, player.global_position)
	check(is_equal_approx(h.current, 0.0) and h.is_dead and player.is_defeated, "defeat: health stops at zero (not below) and the player enters the defeat state")
	check(def_n[0] == 1 and player.is_defeated, "defeat: the defeated signal fires once and the player stays defeated at zero health")
	# no movement and no attacks while defeated
	var pos0 := player.global_position
	Input.action_press("move_forward")
	tap_attack()
	await pframes(30)
	Input.action_release("move_forward")
	await pframes(2)
	var moved := Vector2(player.global_position.x - pos0.x, player.global_position.z - pos0.z).length()
	check(moved < 0.05, "defeat: a defeated player cannot move (moved %.3f m)" % moved)
	check(player.combat.combo.state == CombatCombo.State.IDLE, "defeat: a defeated player cannot start an M1 attack")
	check(h.apply_damage(10.0) == 0.0 and is_equal_approx(h.current, 0.0), "defeat: health cannot go below zero")
	# revive (for future respawn / healing) makes the player usable again
	game.player_input.reset_pending()
	player.revive()
	check(not player.is_defeated and is_equal_approx(h.current, 100.0) and not h.is_dead, "defeat: revive() restores full health and clears the defeat state")
	h.changed.disconnect(on_changed)
	player.defeated.disconnect(on_def)
	await pframes(10)

func test_slime_defeat() -> void:
	print("--- 8. enemy defeated ---")
	park_all()
	var s: BlueSlime = dungeon.slimes[0]
	park_all()
	reset_slime(s, Vector3(0.0, 0.08, 1.4))
	s.health.restore()
	await place_player(Vector3(0.0, 0.08, 0.0), 0.0)
	var enemies_before := get_nodes_in_group("enemies").size()
	var was_defeated: Array = []
	s.defeated.connect(func(sl): was_defeated.append(sl))
	# two hits leave it alive, the third one defeats it
	s.health.apply_damage(48.0, null, {"id": "test"})
	check(is_equal_approx(s.health.current, 12.0) and s.health_bar.visible, "defeat: a badly hurt slime still shows its health bar")
	tap_attack()
	await pframes(2)
	await wait_combo_time(player.combat.combo, 0.12)
	check(s.health.is_dead and s.state == BlueSlime.State.DEAD and was_defeated.size() == 1, "defeat: the slime is defeated when its health reaches zero (signal once)")
	check(not s.health_bar.visible and not s.visual.visible, "defeat: its health bar and body disappear at once")
	await proc_frames(2)
	check(not enemy_still_hittable(s), "defeat: a defeated slime is no longer a valid hit target")
	await pframes(25)
	check(not is_instance_valid(s), "defeat: the defeated slime is removed from the scene")
	check(get_nodes_in_group("enemies").size() == enemies_before - 1, "defeat: exactly one enemy is gone after one slime is defeated (%d left)" % get_nodes_in_group("enemies").size())
	player.combat.combo.cancel()

func enemy_still_hittable(s: BlueSlime) -> bool:
	var space := dungeon.get_world_3d().direct_space_state
	var def3 := CombatAttack.attack_for(3)
	var found := CombatAttack.hit_test(space, Vector3(0.0, 0.08, 0.0), 0.0, def3, [player.get_rid()])
	for t in found:
		if t == s:
			return true
	return false

func test_touch_and_architecture() -> void:
	print("--- touch controls, settings gate and architecture ---")
	# ATTACK button fits and does not overlap the other touch controls on phone sizes
	var ui_ok := true
	for sz in [Vector2(1280.0, 720.0), Vector2(720.0, 1280.0), Vector2(800.0, 480.0), Vector2(2400.0, 1080.0)]:
		var tc := TouchControls.new()
		tc.size = sz
		var r := tc.button_radius()
		var pts := {
			"stick": tc.stick_home(), "jump": tc.jump_center(), "run": tc.run_center(),
			"use": tc.interact_center(), "view": tc.view_center(), "lock": tc.lock_center(),
			"fast": tc.fast_center(), "attack": tc.attack_center(),
		}
		var names := pts.keys()
		for i in names.size():
			var p: Vector2 = pts[names[i]]
			var tr := (r * 1.5 if names[i] == "stick" else r * 1.25)
			if p.x - tr < 0.0 or p.x + tr > sz.x or p.y - tr < 0.0 or p.y + tr > sz.y:
				ui_ok = false
				print("  touch circle off screen: ", names[i], " at ", p, " size ", sz)
			for j in range(i + 1, names.size()):
				var q: Vector2 = pts[names[j]]
				if p.distance_to(q) < r * 2.5:
					ui_ok = false
					print("  touch buttons overlap: ", names[i], " / ", names[j], " size ", sz)
		tc.free()
	check(ui_ok, "touch: the ATTACK button fits on phone screens and does not overlap the other controls")
	# ATTACK touch button sends the same M1 attack input
	var tc2 := TouchControls.new()
	root.add_child(tc2)
	tc2.position = Vector2.ZERO
	tc2.size = Vector2(1280.0, 720.0)
	var got_attack := [0]
	tc2.attack.connect(func(): got_attack[0] += 1)
	var t := InputEventScreenTouch.new()
	t.index = 77
	t.position = tc2.attack_center()
	t.pressed = true
	root.push_input(t, true)
	await proc_frames(2)
	check(got_attack[0] == 1, "touch: tapping the ATTACK button emits the attack input")
	var tu := InputEventScreenTouch.new()
	tu.index = 77
	tu.position = tc2.attack_center()
	tu.pressed = false
	root.push_input(tu, true)
	tc2.queue_free()
	await proc_frames(1)
	# architecture: shared foundation, no slime code in combo / input / hit test / player combat
	var combo_src := FileAccess.get_file_as_string("res://scripts/combat/combat_combo.gd")
	var attack_src := FileAccess.get_file_as_string("res://scripts/combat/combat_attack.gd")
	var health_src := FileAccess.get_file_as_string("res://scripts/combat/combat_health.gd")
	var pc_src := FileAccess.get_file_as_string("res://scripts/player/player_combat.gd")
	var slime_src := FileAccess.get_file_as_string("res://scripts/dungeon/blue_slime.gd")
	check(combo_src.length() > 100 and not combo_src.contains("Slime") and not combo_src.contains("Player") and not combo_src.contains("Node3D"), "architecture: attack timing (CombatCombo) is separate from the player and from slime code")
	check(attack_src.contains("hit_test") and attack_src.contains("PhysicsDirectSpaceState3D") and not attack_src.contains("Slime"), "architecture: hit detection and attack data (CombatAttack) are pure space queries, not slime code")
	check(health_src.contains("apply_damage") and health_src.contains("died") and not health_src.contains("Slime") and not health_src.contains("Player"), "architecture: health (CombatHealth) is a shared component with no slime or player code")
	check(not pc_src.contains("Slime") and pc_src.contains("CombatAttack.hit_test") and pc_src.contains("deliver_hit"), "architecture: player M1 combat only uses the shared attack and combo code")
	check(slime_src.contains("func receive_hit") and slime_src.contains("CombatHealth") and slime_src.contains("apply_stun") and not slime_src.contains("CombatCombo") and not slime_src.contains("AttackHitbox"), "architecture: the slime only implements receive_hit and its own movement; it has no M1 combo code of its own")
	check(player.has_method("receive_hit") and dungeon.slimes[1].has_method("receive_hit"), "architecture: the player and enemies share the same receive_hit combatant entry point (ready for PvP)")
	var dim_src := FileAccess.get_file_as_string("res://scripts/dungeon/dungeon.gd")
	check(dim_src.contains("bind_player") and dim_src.contains("DungeonGenerator.generate") and dim_src.contains("BlueSlime.new()"), "architecture: the dungeon spawns its enemies from the generated layout and gives them the persistent player")
	# settings menu still works in the dungeon and blocks attack input while open
	var sm: SettingsMenu = game.settings_menu
	check(sm != null and sm.world == dungeon, "preserved: the graphics settings stay bound to the loaded dungeon dimension")
	sm.set_open(true)
	await proc_frames(2)
	check(game.player_input.blocked, "preserved: the open settings menu blocks game input (attack too)")
	sm.set_open(false)
	await proc_frames(2)
	check(not game.player_input.blocked, "preserved: closing the settings menu gives input back")

func run() -> void:
	await test_foundation_pure()
	var cfg_path := "user://settings.cfg"
	var had_cfg := FileAccess.file_exists(cfg_path)
	var cfg_text := FileAccess.get_file_as_string(cfg_path) if had_cfg else ""
	await enter_dungeon()
	check(dungeon != null and game.dimension == dungeon and game.world == null, "setup: the existing portal still leads to the dungeon scene")
	check(player.combat != null and player.health != null, "setup: the persistent player has its health and combat components in the dungeon")
	await test_rooms()
	await test_slimes_spawn()
	await test_slime_jumps()
	await test_enemy_bars()
	await test_m1_integration()
	await test_stun_and_hitbox()
	await test_touch_and_architecture()
	await test_player_health_and_defeat()
	await test_slime_defeat()
	# restore saved settings
	if had_cfg:
		var f := FileAccess.open(cfg_path, FileAccess.WRITE)
		if f != null:
			f.store_string(cfg_text)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
