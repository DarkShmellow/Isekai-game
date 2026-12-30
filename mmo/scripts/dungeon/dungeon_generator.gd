class_name DungeonGenerator
extends RefCounted
# Room generation system for the dungeon run (Dungeon Run Update 001).
# Pure data: no nodes, no drawing. A dungeon layout is built from one of the predefined
# PATTERNS (an ordered chain of cells: room, hallway, room, ... boss room).
#   - The seed picks the pattern, the rotation (0..3 x 90 degrees) and the mirror flag.
#     Different seeds therefore give different room arrangements.
#   - Every cell is placed from the chain step: horizontal steps are 15 m, vertical
#     steps are 18 m. Rooms are 18 x 24 m, hallways are 12 m long and 10 m wide, so
#     every hallway exactly bridges the 12 m gap between two rooms.
#   - Each section lists its wall sides and its openings (10 m wide passages that line
#     up with the hallway or the next room). Nothing overlaps, and the chain is always
#     connected from the entrance to the boss room.
# To add a pattern later: add one entry to PATTERNS and one name to PATTERN_ORDER.
# The chain rule: room, hallway, room, hallway ... boss. A hallway sits between two
# rooms on opposite sides; bends happen at rooms, never inside a hallway.

const ROOM_SIZE := Vector2(18.0, 24.0)
const ROOM_HEIGHT := 6.0
const HALL_WIDTH := 10.0
const HALL_LENGTH := 12.0
const HALL_HEIGHT := 6.0
const OPENING_WIDTH := 10.0
const STEP_X := 15.0		# room half (9) + hallway half (6)
const STEP_Z := 18.0		# room half (12) + hallway half (6)
const ENEMY_Y := 0.08
const ENTRANCE_SPAWN := Vector3(0.0, ENEMY_Y, 7.5)

# Each cell: [role, col, row]. Roles: "entrance", "hallway", "encounter", "boss".
const PATTERN_ORDER: Array[String] = ["straight_gauntlet", "double_hall", "bent_run", "zigzag"]
const PATTERNS := {
	"straight_gauntlet": [
		["entrance", 0, 0], ["hallway", 1, 0], ["encounter", 2, 0], ["hallway", 3, 0], ["boss", 4, 0],
	],
	"double_hall": [
		["entrance", 0, 0], ["hallway", 1, 0], ["encounter", 2, 0], ["hallway", 3, 0],
		["encounter", 4, 0], ["hallway", 5, 0], ["boss", 6, 0],
	],
	"bent_run": [
		["entrance", 0, 0], ["hallway", 1, 0], ["encounter", 2, 0], ["hallway", 2, 1], ["boss", 2, 2],
	],
	"zigzag": [
		["entrance", 0, 0], ["hallway", 1, 0], ["encounter", 2, 0], ["hallway", 2, 1],
		["encounter", 2, 2], ["hallway", 3, 2], ["boss", 4, 2],
	],
}

const ALL_SIDES: Array[String] = ["north", "south", "east", "west"]
const OPPOSITE := {"north": "south", "south": "north", "east": "west", "west": "east"}
const DIR_VEC := {
	"north": Vector2i(0, -1), "south": Vector2i(0, 1), "east": Vector2i(1, 0), "west": Vector2i(-1, 0),
}

static func pattern_names() -> Array[String]:
	return PATTERN_ORDER.duplicate()

# Cell (col, row) after the mirror flag and a rotation of `rot` times 90 degrees.
static func _transform_cell(col: int, row: int, rot: int, mirror: bool) -> Vector2i:
	var c := -col if mirror else col
	var r := row
	for i in rot:
		var nc := -r
		r = c
		c = nc
	return Vector2i(c, r)

static func _dir_between(from: Vector2i, to: Vector2i) -> String:
	var d := to - from
	for name in ALL_SIDES:
		if DIR_VEC[name] == d:
			return name
	return ""

# Build a full layout for one seed. Deterministic: the same seed gives the same dungeon.
static func generate(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pi := rng.randi() % PATTERN_ORDER.size()
	var pattern_id := PATTERN_ORDER[pi]
	var rot := rng.randi() % 4
	var mirror := (rng.randi() % 2) == 1
	var cells: Array = []
	for entry in PATTERNS[pattern_id]:
		cells.append(_transform_cell(int(entry[1]), int(entry[2]), rot, mirror))
	var roles: Array = []
	for entry in PATTERNS[pattern_id]:
		roles.append(str(entry[0]))
	# Positions along the chain: start at the entrance (0, 0).
	var positions: Array = [Vector2.ZERO]
	for i in range(1, cells.size()):
		var d: Vector2i = cells[i] - cells[i - 1]
		var prev: Vector2 = positions[i - 1]
		positions.append(prev + Vector2(float(d.x) * STEP_X, float(d.y) * STEP_Z))

	var sections: Array = []
	var hall_n := 0
	var enc_n := 0
	for i in cells.size():
		var role: String = roles[i]
		var center: Vector2 = positions[i]
		var kind := "hallway" if role == "hallway" else "room"
		var size := ROOM_SIZE
		var height := ROOM_HEIGHT
		if kind == "hallway":
			var horizontal := false
			if i > 0:
				horizontal = cells[i - 1].y == cells[i].y
			elif i + 1 < cells.size():
				horizontal = cells[i + 1].y == cells[i].y
			size = Vector2(HALL_LENGTH, HALL_WIDTH) if horizontal else Vector2(HALL_WIDTH, HALL_LENGTH)
			height = HALL_HEIGHT
		# Opening directions: toward the previous and the next section in the chain.
		var open_dirs: Array[String] = []
		if i > 0:
			open_dirs.append(_dir_between(cells[i], cells[i - 1]))
		if i + 1 < cells.size():
			open_dirs.append(_dir_between(cells[i], cells[i + 1]))
		var sides: Array[String] = []
		var openings := {}
		for s in ALL_SIDES:
			if open_dirs.has(s):
				openings[s] = OPENING_WIDTH
			else:
				sides.append(s)
		var id := "entrance"
		var display := "Collapsed Gate Hall"
		if role == "hallway":
			hall_n += 1
			id = "hall_%d" % hall_n
			display = "Drowned Passage %d" % hall_n
		elif role == "encounter":
			enc_n += 1
			id = "enc_%d" % enc_n
			display = "Slime Hall %d" % enc_n
		elif role == "boss":
			id = "boss"
			display = "Throne of the Slime King"
		var sec := {
			"id": id, "index": i, "role": role, "kind": kind, "name": display,
			"center": center, "size": size, "height": height,
			"sides": sides, "openings": openings, "open_dirs": open_dirs,
			"bounds": Rect2(center - size * 0.5, size),
			"has_encounter": role == "hallway" or role == "encounter" or role == "boss",
			"enemy_spawns": [], "boss_spawn": Vector3.ZERO, "gate": null,
		}
		sections.append(sec)

	# Enemies, boss spawn and gates (the gate of a section guards its exit to the next one).
	for i in sections.size():
		var sec: Dictionary = sections[i]
		var center: Vector2 = sec["center"]
		var role: String = sec["role"]
		if role == "encounter":
			sec["enemy_spawns"] = [
				Vector3(center.x - 4.0, ENEMY_Y, center.y - 5.0),
				Vector3(center.x + 4.0, ENEMY_Y, center.y + 0.5),
				Vector3(center.x - 2.0, ENEMY_Y, center.y + 5.0),
			]
		elif role == "hallway":
			var dirs: Array = sec["open_dirs"]
			if dirs.has("east") or dirs.has("west"):
				sec["enemy_spawns"] = [
					Vector3(center.x - 2.5, ENEMY_Y, center.y - 1.5),
					Vector3(center.x + 2.5, ENEMY_Y, center.y + 1.5),
				]
			else:
				sec["enemy_spawns"] = [
					Vector3(center.x - 1.5, ENEMY_Y, center.y - 2.5),
					Vector3(center.x + 1.5, ENEMY_Y, center.y + 2.5),
				]
		elif role == "boss":
			# Boss starts a little away from the entry side, in the middle of the room.
			var entry_dir := "west"
			for d in ALL_SIDES:
				if sec["open_dirs"].has(d):
					entry_dir = d
					break
			var away: Vector2i = DIR_VEC[OPPOSITE[entry_dir]]
			sec["boss_spawn"] = Vector3(center.x + float(away.x) * 2.0, ENEMY_Y, center.y + float(away.y) * 2.0)
		if i + 1 < sections.size() and bool(sec["has_encounter"]):
			var nxt: Dictionary = sections[i + 1]
			var exit_dir := _dir_between(cells[i], cells[i + 1])
			var sz: Vector2 = sec["size"]
			var inset := 0.3
			var gpos := Vector3.ZERO
			var yaw := 0.0
			match exit_dir:
				"east":
					gpos = Vector3(center.x + sz.x * 0.5 - inset, ROOM_HEIGHT * 0.5, center.y)
					yaw = PI * 0.5
				"west":
					gpos = Vector3(center.x - sz.x * 0.5 + inset, ROOM_HEIGHT * 0.5, center.y)
					yaw = PI * 0.5
				"south":
					gpos = Vector3(center.x, ROOM_HEIGHT * 0.5, center.y + sz.y * 0.5 - inset)
				"north":
					gpos = Vector3(center.x, ROOM_HEIGHT * 0.5, center.y - sz.y * 0.5 + inset)
			sec["gate"] = {
				"id": "gate_" + str(sec["id"]), "section": sec["id"], "to": str(nxt["id"]),
				"pos": gpos, "yaw": yaw, "width": OPENING_WIDTH, "height": ROOM_HEIGHT, "thickness": 0.6,
			}

	var layout := {
		"seed": seed_value, "pattern": pattern_id, "pattern_index": pi,
		"rotation": rot, "mirror": mirror,
		"sections": sections,
		"spawns": {"entrance": ENTRANCE_SPAWN},
	}
	var report := validate(layout)
	layout["valid"] = bool(report["ok"])
	layout["errors"] = report["errors"]
	return layout

# ---------- layout checks ----------

# Opening rectangle of a section on one side (a thin strip on the boundary plane).
static func opening_rect(sec: Dictionary, side: String) -> Rect2:
	var c: Vector2 = sec["center"]
	var sz: Vector2 = sec["size"]
	var w := OPENING_WIDTH
	match side:
		"east":
			return Rect2(c.x + sz.x * 0.5 - 0.05, c.y - w * 0.5, 0.1, w)
		"west":
			return Rect2(c.x - sz.x * 0.5 - 0.05, c.y - w * 0.5, 0.1, w)
		"south":
			return Rect2(c.x - w * 0.5, c.y + sz.y * 0.5 - 0.05, w, 0.1)
		_:
			return Rect2(c.x - w * 0.5, c.y - sz.y * 0.5 - 0.05, w, 0.1)

# Check a layout: chain order, no overlaps, aligned openings, full connectivity and
# enemy / boss spawns inside their own section. Returns {ok, errors}.
static func validate(layout: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var sections: Array = layout.get("sections", [])
	if sections.size() < 3:
		errors.append("too few sections")
		return {"ok": false, "errors": errors}
	if str(sections[0]["role"]) != "entrance":
		errors.append("first section is not the entrance")
	if str(sections[sections.size() - 1]["role"]) != "boss":
		errors.append("last section is not the boss room")
	var boss_count := 0
	for sec in sections:
		if str(sec["role"]) == "boss":
			boss_count += 1
	if boss_count != 1:
		errors.append("boss room count is %d (must be 1)" % boss_count)
	# No overlapping sections (rectangles may touch on the shared opening edge).
	for i in sections.size():
		var ra: Rect2 = (sections[i]["bounds"] as Rect2).grow(-0.02)
		for j in range(i + 1, sections.size()):
			var rb: Rect2 = (sections[j]["bounds"] as Rect2).grow(-0.02)
			if ra.intersects(rb):
				errors.append("sections overlap: %s / %s" % [str(sections[i]["id"]), str(sections[j]["id"])])
	# Chain: every step goes to the next section through an aligned opening.
	for i in range(sections.size() - 1):
		var a: Dictionary = sections[i]
		var b: Dictionary = sections[i + 1]
		var edge := _shared_opening(a, b)
		if edge == "":
			errors.append("no aligned opening between %s and %s" % [str(a["id"]), str(b["id"])])
	# Connectivity from the entrance: every section must be reachable.
	var visited := {0: true}
	var queue: Array = [0]
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		for other in sections.size():
			if visited.has(other) or other == cur:
				continue
			if _shared_opening(sections[cur], sections[other]) != "":
				visited[other] = true
				queue.append(other)
	if visited.size() != sections.size():
		errors.append("not all sections are connected (%d of %d)" % [visited.size(), sections.size()])
	# Enemy and boss spawns must sit inside their own section, away from the walls.
	for sec in sections:
		var inner: Rect2 = (sec["bounds"] as Rect2).grow(-1.2)
		for p in sec.get("enemy_spawns", []):
			if not inner.has_point(Vector2((p as Vector3).x, (p as Vector3).z)):
				errors.append("enemy spawn outside %s" % str(sec["id"]))
		if str(sec["role"]) == "boss":
			var bp: Vector3 = sec["boss_spawn"]
			if not inner.has_point(Vector2(bp.x, bp.z)):
				errors.append("boss spawn outside the boss room")
	# Every hallway must have exactly two opposite openings (a straight corridor).
	for sec in sections:
		if str(sec["role"]) == "hallway":
			var dirs: Array = sec["open_dirs"]
			if dirs.size() != 2 or OPPOSITE.get(dirs[0], "") != dirs[1]:
				errors.append("hallway %s is not a straight corridor" % str(sec["id"]))
	return {"ok": errors.is_empty(), "errors": errors}

# Side name of the aligned opening between two sections ("" when they do not join).
static func _shared_opening(a: Dictionary, b: Dictionary) -> String:
	for side in ALL_SIDES:
		if not (a.get("open_dirs", []) as Array).has(side):
			continue
		var other: String = OPPOSITE[side]
		if not (b.get("open_dirs", []) as Array).has(other):
			continue
		var ra := opening_rect(a, side)
		var rb := opening_rect(b, other)
		if absf(ra.get_center().x - rb.get_center().x) < 0.01 and absf(ra.get_center().y - rb.get_center().y) < 0.01:
			return side
	return ""

static func shared_opening(a: Dictionary, b: Dictionary) -> String:
	return _shared_opening(a, b)
