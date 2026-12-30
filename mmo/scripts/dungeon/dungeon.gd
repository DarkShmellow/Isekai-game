class_name Dungeon
extends Dimension
# Dungeon run dimension (Dungeon Run Update 001).
# Its own scene (scenes/dungeon/dungeon.tscn) and its own environment, fully separate
# from the island World: when Game enters this scene the whole World scene is removed
# and freed, so no island node, physics body, NPC or script runs here.
#
# One run is built from DungeonGenerator: a chain of sections
#   entrance room -> hallway -> encounter room -> ... -> boss room
# picked from predefined patterns by the run seed. Each section is connected through a
# 10 m wide opening (hallways are 12 m long, 10 m wide corridors with enemies).
#
# Progression (DungeonEncounter, pure logic):
#   - Entering an encounter section starts it and wakes its enemies.
#   - The section's gate stays closed while enemies live.
#   - When the last enemy of the section is defeated, the gate opens.
#   - Later sections stay locked until every earlier section is cleared. A locked gate
#     is 10 m wide and full room height (6 m); walls and ceiling close the rest, so the
#     player cannot walk or jump around it. A safety check also pushes the player back
#     if a locked section is ever reached another way.
#   - Entering the boss room starts the boss encounter. Defeating the boss marks the
#     run as completed (the run grants no items, currency or permanent progress).
#
# Node layout:
#   Dungeon (this node, Dimension)
#     Sky/          WorldEnvironment, dim sun; torch lights are under each section
#     Structure/    StaticBody3D: all solid parts (collision always active)
#     Sections/     Node3D per section: temporary visual meshes + torch lights
#     Gates/        DungeonGate nodes (one per encounter section with an exit)
#     Slimes/       BlueSlime enemies of all ordinary encounters
#     Boss/         the DungeonBoss (inactive until the boss encounter starts)
#     Markers/      spawn points (Marker3D "Spawn_<id>")
#
# Visibility (performance): sections outside the camera view, beyond the visibility
# range, or hidden behind walls / closed gates are not drawn (visual node hidden,
# lights off) and drawn again as soon as the camera sees them. Collision and gameplay
# stay active; enemies of sections whose encounter has not started are inactive.

signal section_changed(section_id: String)
signal encounter_started(section_id: String)
signal encounter_cleared(section_id: String)
signal gate_opened(gate_id: String)
signal progression_blocked(section_id: String)
signal boss_started
signal boss_defeated
signal dungeon_completed

const STONE_FLOOR := Color(0.24, 0.24, 0.30)
const STONE_WALL := Color(0.15, 0.16, 0.21)
const STONE_TRIM := Color(0.31, 0.32, 0.40)
const STONE_DARK := Color(0.10, 0.10, 0.14)
const TORCH_GLOW := Color(1.0, 0.58, 0.24)
const AMBIENT_COLOR := Color(0.22, 0.24, 0.34)
const VIS_INTERVAL := 0.15			# seconds between visibility checks
const VIS_RANGE_MAX := 60.0			# metres: farthest section that is still drawn
const VIS_RANGE_MIN := 25.0
const VISIBLE_SAMPLE_INSET := 1.6

# 0 = pick a random seed for every run. Tests and tools can set a fixed seed.
@export var dungeon_seed := 0

var run_seed := 0
var layout: Dictionary = {}
var tracker := DungeonEncounter.new()
var sections: Array = []			# runtime copies of layout sections (+ visual, enemies, gate)
var spawns: Dictionary = {}
var sky_root: Node3D
var structure: StaticBody3D
var sections_root: Node3D
var gates_root: Node3D
var markers_root: Node3D
var slimes_root: Node3D
var boss_root: Node3D
var rooms_built := 0
var torch_lights: Array[OmniLight3D] = []
var slimes: Array[BlueSlime] = []
var boss: DungeonBoss = null
var gates: Array[DungeonGate] = []
var current_section_index := 0
var run_completed := false
var blocked_entries := 0
var visibility_checks := 0
var last_visibility: Dictionary = {"visible": 0, "hidden": 0, "range": 0.0}
var _player: Player = null
var _vis_timer := 0.0

func _ready() -> void:
	dimension_id = DungeonLayout.DUNGEON_ID
	kill_y = -25.0
	_build()

func get_spawn_position(spawn_id := "") -> Vector3:
	if spawns.has(spawn_id):
		return spawns[spawn_id] as Vector3
	return DungeonLayout.spawn_position(spawn_id)

# Game calls this after loading the dungeon: enemies now know who to fight.
func bind_player(p_player: Player) -> void:
	_player = p_player
	for s in slimes:
		if is_instance_valid(s):
			s.player = p_player
	if boss != null and is_instance_valid(boss):
		boss.player = p_player

# ---------- build ----------

func _build() -> void:
	if dungeon_seed != 0:
		run_seed = dungeon_seed
	else:
		run_seed = (Time.get_ticks_usec() + randi() * 7919) & 0x7fffffff
	if run_seed == 0:
		run_seed = 1
	layout = DungeonGenerator.generate(run_seed)
	tracker.setup(layout["sections"])
	_build_sky()
	markers_root = Node3D.new()
	markers_root.name = "Markers"
	add_child(markers_root)
	structure = StaticBody3D.new()
	structure.name = "Structure"
	structure.collision_layer = 1
	structure.collision_mask = 0
	add_child(structure)
	sections_root = Node3D.new()
	sections_root.name = "Sections"
	add_child(sections_root)
	gates_root = Node3D.new()
	gates_root.name = "Gates"
	add_child(gates_root)
	slimes_root = Node3D.new()
	slimes_root.name = "Slimes"
	add_child(slimes_root)
	boss_root = Node3D.new()
	boss_root.name = "Boss"
	add_child(boss_root)
	sections.clear()
	slimes.clear()
	gates.clear()
	torch_lights.clear()
	boss = null
	rooms_built = 0
	for raw in layout["sections"]:
		_build_section(raw)
	_build_spawns()
	if _player != null:
		bind_player(_player)
	current_section_index = 0

func _build_section(raw: Dictionary) -> void:
	var sec: Dictionary = raw.duplicate(true)
	var index: int = int(sec["index"])
	var sid := str(sec["id"])
	var center: Vector2 = sec["center"]
	var sz: Vector2 = sec["size"]
	var height: float = float(sec["height"])
	var visual := Node3D.new()
	visual.name = "Section_" + sid
	sections_root.add_child(visual)
	sec["visual"] = visual
	sec["lights"] = []
	sec["enemies"] = []
	sec["cleared"] = false
	sec["visible"] = true
	sec["gate_node"] = null
	_build_section_structure(sec, visual)
	# Gate (guards the exit of this section toward the next section).
	if sec["gate"] != null:
		var g: Dictionary = sec["gate"]
		var gate := DungeonGate.new()
		gates_root.add_child(gate)
		gate.build(str(g["id"]), sid, str(g["to"]), float(g["width"]), float(g["height"]), float(g["thickness"]))
		gate.position = g["pos"] as Vector3
		gate.rotation.y = float(g["yaw"])
		gates.append(gate)
		sec["gate_node"] = gate
	sections.append(sec)
	# Enemies of this section (ordinary slimes or the boss), inactive until the fight.
	var role := str(sec["role"])
	if role == "boss":
		var spawn: Vector3 = sec["boss_spawn"]
		var b := DungeonBoss.new()
		b.name = "Boss_SlimeKing"
		b.position = spawn
		boss_root.add_child(b)
		b.set_active(false)
		boss = b
		(sec["enemies"] as Array).append(b)
		tracker.register_enemy(index, b.get_instance_id())
		b.defeated.connect(_on_enemy_defeated.bind(index))
	else:
		var n := 0
		for spawn_v in sec["enemy_spawns"]:
			var s := BlueSlime.new()
			s.name = "%s_Slime_%d" % [sid, n + 1]
			s.position = spawn_v as Vector3
			s.set_index(n)
			slimes_root.add_child(s)
			s.set_active(false)
			slimes.append(s)
			(sec["enemies"] as Array).append(s)
			tracker.register_enemy(index, s.get_instance_id())
			s.defeated.connect(_on_enemy_defeated.bind(index))
			n += 1
	rooms_built += 1

# Temporary stone blocks: visual meshes go under the section visual node (hidden when
# out of view); collision shapes go under Structure (always active).
func _build_section_structure(sec: Dictionary, visual: Node3D) -> void:
	var c: Vector2 = sec["center"]
	var sz: Vector2 = sec["size"]
	var h: float = float(sec["height"])
	var w := sz.x
	var d := sz.y
	var t := DungeonLayout.WALL_THICKNESS
	var ct := DungeonLayout.CEILING_THICKNESS
	var openings: Dictionary = sec["openings"]
	var sides: Array = sec["sides"]
	var is_room := str(sec["kind"]) == "room"
	# Floor slab: top surface at y = 0. Visual + solid collision.
	_part(visual, Vector3(w + t * 2.0, 0.6, d + t * 2.0), Vector3(c.x, -0.3, c.y), STONE_FLOOR, true)
	# Ceiling slab (visual only, keeps the hall closed above).
	VillageUtil.box(visual, Vector3(w + t * 2.0, ct, d + t * 2.0), Vector3(c.x, h + ct * 0.5, c.y), STONE_DARK, false)
	# Walls. A room side with an opening gets two wall parts beside the 10 m gap.
	for side in ["north", "south", "east", "west"]:
		var has_wall: bool = sides.has(side)
		var has_open: bool = openings.has(side)
		if not has_wall and not has_open:
			continue
		if has_open and not is_room:
			continue			# hallway ends are fully open to the room opening
		var gap := float(openings.get(side, 0.0))
		if side == "north" or side == "south":
			var wz := c.y - d * 0.5 - t * 0.5 if side == "north" else c.y + d * 0.5 + t * 0.5
			if has_wall:
				_part(visual, Vector3(w + t * 2.0, h, t), Vector3(c.x, h * 0.5, wz), STONE_WALL, true)
			else:
				var x0 := c.x - w * 0.5 - t
				var x1 := c.x - gap * 0.5
				_part(visual, Vector3(x1 - x0, h, t), Vector3((x0 + x1) * 0.5, h * 0.5, wz), STONE_WALL, true)
				var x2 := c.x + gap * 0.5
				var x3 := c.x + w * 0.5 + t
				_part(visual, Vector3(x3 - x2, h, t), Vector3((x2 + x3) * 0.5, h * 0.5, wz), STONE_WALL, true)
		else:
			var wx := c.x - w * 0.5 - t * 0.5 if side == "west" else c.x + w * 0.5 + t * 0.5
			if has_wall:
				_part(visual, Vector3(t, h, d + t * 2.0), Vector3(wx, h * 0.5, c.y), STONE_WALL, true)
			else:
				var z0 := c.y - d * 0.5 - t
				var z1 := c.y - gap * 0.5
				_part(visual, Vector3(t, h, z1 - z0), Vector3(wx, h * 0.5, (z0 + z1) * 0.5), STONE_WALL, true)
				var z2 := c.y + gap * 0.5
				var z3 := c.y + d * 0.5 + t
				_part(visual, Vector3(t, h, z3 - z2), Vector3(wx, h * 0.5, (z2 + z3) * 0.5), STONE_WALL, true)
	# Floor edge trim on the solid wall sides (visual only).
	for side in sides:
		match side:
			"north":
				VillageUtil.box(visual, Vector3(w, 0.06, 0.5), Vector3(c.x, 0.03, c.y - d * 0.5 + 0.5), STONE_TRIM, false)
			"south":
				VillageUtil.box(visual, Vector3(w, 0.06, 0.5), Vector3(c.x, 0.03, c.y + d * 0.5 - 0.5), STONE_TRIM, false)
			"west":
				VillageUtil.box(visual, Vector3(0.5, 0.06, d), Vector3(c.x - w * 0.5 + 0.5, 0.03, c.y), STONE_TRIM, false)
			"east":
				VillageUtil.box(visual, Vector3(0.5, 0.06, d), Vector3(c.x + w * 0.5 - 0.5, 0.03, c.y), STONE_TRIM, false)
	if is_room:
		# Four corner pillars and wall torches (temporary details).
		for cr in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var px: float = c.x + cr.x * (w * 0.5 - 1.0)
			var pz: float = c.y + cr.y * (d * 0.5 - 1.0)
			_part(visual, Vector3(1.2, h, 1.2), Vector3(px, h * 0.5, pz), STONE_TRIM, true)
		if sides.has("north"):
			_add_torch(sec, visual, Vector3(c.x - w * 0.25, 3.0, c.y - d * 0.5 + t + 0.15), 1)
		if sides.has("south"):
			_add_torch(sec, visual, Vector3(c.x + w * 0.25, 3.0, c.y + d * 0.5 - t - 0.15), -1)
		if sides.has("east"):
			_add_torch(sec, visual, Vector3(c.x + w * 0.5 - t - 0.15, 3.0, c.y), 1, true)
		if sides.has("west"):
			_add_torch(sec, visual, Vector3(c.x - w * 0.5 + t + 0.15, 3.0, c.y), -1, true)
		VillageUtil.cyl(visual, 2.2, 0.05, Vector3(c.x, 0.035, c.y), Color(0.46, 0.56, 0.85), false, Vector3.ZERO, -1.0, 0.7, 24)
	else:
		# Hallway: one torch on each side wall.
		var dirs: Array = sec["open_dirs"]
		if dirs.has("east") or dirs.has("west"):
			_add_torch(sec, visual, Vector3(c.x, 3.0, c.y - d * 0.5 + t + 0.15), 1)
			_add_torch(sec, visual, Vector3(c.x, 3.0, c.y + d * 0.5 - t - 0.15), -1)
		else:
			_add_torch(sec, visual, Vector3(c.x - w * 0.5 + t + 0.15, 3.0, c.y), -1, true)
			_add_torch(sec, visual, Vector3(c.x + w * 0.5 - t - 0.15, 3.0, c.y), 1, true)

# One box part: visual mesh under `visual`; a matching collision box under Structure.
func _part(visual: Node3D, size: Vector3, pos: Vector3, color: Color, solid: bool) -> void:
	VillageUtil.box(visual, size, pos, color, false)
	if solid:
		VillageUtil.collider_box(structure, size, pos)

func _add_torch(sec: Dictionary, visual: Node3D, pos: Vector3, side: int, along_x := false) -> void:
	var wall := Vector3(0.35, 0.35, 0.35)
	var bracket := Vector3(0.16, 0.16, 0.5) if not along_x else Vector3(0.5, 0.16, 0.16)
	VillageUtil.box(visual, bracket, pos + Vector3(0.0, -0.1, 0.28 * float(side)) if not along_x else pos + Vector3(0.28 * float(side), -0.1, 0.0), STONE_DARK, false)
	VillageUtil.box(visual, wall, pos, TORCH_GLOW, false, Vector3(0.0, 0.0, 45.0), 3.0)
	var l := OmniLight3D.new()
	l.position = pos + Vector3(0.0, 0.1, 0.25 * float(side)) if not along_x else pos + Vector3(0.25 * float(side), 0.1, 0.0)
	l.light_color = TORCH_GLOW
	l.light_energy = 2.4
	l.omni_range = 15.0
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	visual.add_child(l)
	torch_lights.append(l)
	(sec["lights"] as Array).append(l)

func _build_sky() -> void:
	sky_root = Node3D.new()
	sky_root.name = "Sky"
	add_child(sky_root)
	sun = DirectionalLight3D.new()
	sun.name = "DungeonLight"
	sun.rotation_degrees = Vector3(-62.0, 24.0, 0.0)
	sun.light_color = Color(0.58, 0.64, 0.90)
	sun.light_energy = 0.40
	sun.shadow_enabled = false
	sky_root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.018, 0.030)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT_COLOR
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.05, 0.06, 0.10)
	env.fog_depth_begin = 22.0
	env.fog_depth_end = 70.0
	env.fog_density = 0.7
	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = env
	sky_root.add_child(world_environment)

func _build_spawns() -> void:
	spawns.clear()
	var table: Dictionary = layout.get("spawns", {})
	for id in table.keys():
		var p: Vector3 = table[id]
		var m := Marker3D.new()
		m.name = "Spawn_" + str(id)
		m.position = p
		markers_root.add_child(m)
		spawns[str(id)] = p
	for id in DungeonLayout.SPAWNS.keys():
		if not spawns.has(str(id)):
			spawns[str(id)] = DungeonLayout.SPAWNS[id]

# ---------- encounters and progression ----------

func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if not run_completed:
		_update_player_section()
	_vis_timer -= delta
	if _vis_timer <= 0.0:
		_vis_timer = VIS_INTERVAL
		update_visibility()

func _update_player_section() -> void:
	var idx := section_at(_player.global_position)
	if idx < 0 or idx == current_section_index:
		return
	if idx > tracker.frontier():
		# Locked section reached another way (for example a cheat teleport): send the
		# player back to the farthest section that is open right now.
		var back := clampi(tracker.frontier(), 0, sections.size() - 1)
		var c: Vector2 = sections[back]["center"]
		_player.teleport(Vector3(c.x, DungeonGenerator.ENEMY_Y, c.y))
		blocked_entries += 1
		progression_blocked.emit(str(sections[idx]["id"]))
		return
	current_section_index = idx
	var sec: Dictionary = sections[idx]
	section_changed.emit(str(sec["id"]))
	if bool(sec["has_encounter"]) and not tracker.is_started(idx):
		if tracker.start(idx):
			_activate_section(idx)
			encounter_started.emit(str(sec["id"]))
			if str(sec["role"]) == "boss":
				boss_started.emit()

func _activate_section(idx: int) -> void:
	if idx < 0 or idx >= sections.size():
		return
	for e in sections[idx]["enemies"]:
		if not is_instance_valid(e):
			continue
		if e is DungeonBoss:
			(e as DungeonBoss).set_active(true)
		elif e is BlueSlime:
			(e as BlueSlime).player = _player
			(e as BlueSlime).set_active(true)

# True when the player position is inside the inner area of a section.
func section_at(pos: Vector3) -> int:
	for i in sections.size():
		var b: Rect2 = sections[i]["bounds"]
		if b.grow(0.05).has_point(Vector2(pos.x, pos.z)):
			return i
	return -1

func section_by_id(id: String) -> Dictionary:
	for sec in sections:
		if str(sec["id"]) == id:
			return sec
	return {}

func gate_for(section_id: String) -> DungeonGate:
	var sec := section_by_id(section_id)
	if sec.is_empty():
		return null
	return sec["gate_node"] as DungeonGate

func section_id(index: int) -> String:
	if index < 0 or index >= sections.size():
		return ""
	return str(sections[index]["id"])

func _on_enemy_defeated(enemy: Node, section_index: int) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var key := enemy.get_instance_id()
	var cleared := tracker.on_enemy_defeated(key)
	if not cleared:
		return
	var sec: Dictionary = sections[section_index]
	sec["cleared"] = true
	var gate: DungeonGate = sec["gate_node"] as DungeonGate
	# A gate opens only when the tracker says the started encounter is fully cleared.
	if gate != null and gate.is_blocking():
		gate.open_gate()
		gate_opened.emit(gate.gate_id)
	encounter_cleared.emit(str(sec["id"]))
	if str(sec["role"]) == "boss":
		run_completed = true
		boss_defeated.emit()
		dungeon_completed.emit()

# ---------- visibility (client performance) ----------

# Update which sections are drawn. Called a few times per second (not every frame) and
# right away when graphics settings change. Returns a small report for tests/tools.
func update_visibility(camera: Camera3D = null) -> Dictionary:
	visibility_checks += 1
	var cam := camera
	if cam == null and is_inside_tree():
		cam = get_viewport().get_camera_3d()
	if cam == null:
		return {"visible": 0, "hidden": 0}
	var cam_pos := cam.global_position
	var space: PhysicsDirectSpaceState3D = null
	if is_inside_tree():
		space = get_world_3d().direct_space_state
	var shown := 0
	var hidden := 0
	var reach_used := clampf(cam.far, VIS_RANGE_MIN, VIS_RANGE_MAX)
	for sec in sections:
		var vis: Node3D = sec["visual"] as Node3D
		if vis == null:
			continue
		var on := _section_in_view(sec, cam, cam_pos, space, reach_used)
		if vis.visible != on:
			vis.visible = on
		for l in sec["lights"]:
			if l != null and is_instance_valid(l) and (l as OmniLight3D).visible != on:
				(l as OmniLight3D).visible = on
		sec["visible"] = on
		if on:
			shown += 1
		else:
			hidden += 1
	last_visibility = {"visible": shown, "hidden": hidden, "range": reach_used}
	return last_visibility

func is_section_drawn(section_id: String) -> bool:
	var sec := section_by_id(section_id)
	return not sec.is_empty() and bool(sec["visible"])

func _section_in_view(sec: Dictionary, cam: Camera3D, cam_pos: Vector3, space: PhysicsDirectSpaceState3D, reach: float) -> bool:
	var bounds: Rect2 = sec["bounds"]
	# The section the player stands in and the section the camera itself is in are
	# always drawn (the player must never stand in a hidden room).
	if _player != null and is_instance_valid(_player) and bounds.has_point(Vector2(_player.global_position.x, _player.global_position.z)):
		return true
	if bounds.has_point(Vector2(cam_pos.x, cam_pos.z)):
		return true
	var dx := maxf(maxf(bounds.position.x - cam_pos.x, cam_pos.x - bounds.end.x), 0.0)
	var dz := maxf(maxf(bounds.position.y - cam_pos.z, cam_pos.z - bounds.end.y), 0.0)
	if Vector2(dx, dz).length() > reach:
		return false
	if not cam.is_inside_tree():
		return true
	var points := _view_samples(sec)
	# View frustum: at least one sample point of the section must be inside the view.
	var in_frustum := false
	for p in points:
		if cam.is_position_in_frustum(p):
			in_frustum = true
			break
	if not in_frustum:
		return false
	if space == null:
		return true
	# Occlusion: a section is hidden only when the camera has no clear line to any of
	# its sample points (walls and closed gates block the rays on physics layer 1).
	for p in points:
		if _line_clear(space, cam_pos, p):
			return true
	return false

# Sample points inside a section: centre, inner corners and the inside of each opening.
func _view_samples(sec: Dictionary) -> Array[Vector3]:
	var c: Vector2 = sec["center"]
	var b: Rect2 = sec["bounds"]
	var out: Array[Vector3] = [Vector3(c.x, 1.5, c.y)]
	var ins := VISIBLE_SAMPLE_INSET
	for corner in [Vector2(b.position.x + ins, b.position.y + ins), Vector2(b.end.x - ins, b.position.y + ins),
			Vector2(b.position.x + ins, b.end.y - ins), Vector2(b.end.x - ins, b.end.y - ins)]:
		out.append(Vector3(corner.x, 1.5, corner.y))
	for side in sec["open_dirs"]:
		var d: Vector2i = DungeonGenerator.DIR_VEC[side]
		var px := c.x + float(d.x) * ((b.size.x if d.x != 0 else b.size.y) * 0.5 - 0.8)
		var pz := c.y + float(d.y) * ((b.size.y if d.y != 0 else b.size.x) * 0.5 - 0.8)
		out.append(Vector3(px, 1.5, pz))
	return out

func _line_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var excl: Array[RID] = []
	if _player != null and is_instance_valid(_player):
		excl.append(_player.get_rid())
	q.exclude = excl
	return space.intersect_ray(q).is_empty()

# Graphics settings hook: the dungeon follows the new camera range at once.
func apply_graphics_settings(_settings: Dictionary, camera: Camera3D) -> void:
	update_visibility(camera)
