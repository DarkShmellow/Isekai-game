class_name DungeonLayout
extends RefCounted
# Plan of the first (temporary placeholder) dungeon dimension.
# Nothing here draws or spawns anything. To grow the dungeon later, add rooms to ROOMS,
# spawns to SPAWNS or enemies to SLIME_SPAWNS; Dungeon builds whatever is listed here.
# Coordinates: x = east, z = south, y = up. Floor height is y = 0.
# Two rooms now (Dungeon Update): the entrance hall in the middle and one room to the
# east. They share an open side (no wall between them), so they are connected.

const DUNGEON_ID := "dungeon_first"
const DISPLAY_NAME := "Sunken Gate Hall"
const DEFAULT_SPAWN := "entrance"
const WALL_THICKNESS := 0.8
const CEILING_THICKNESS := 0.4

# Each room: id, name, centre (x, z), inner size (w, d), wall height, sides with a wall.
# A room that joins another room on one side simply leaves that side out.
const ROOMS := [
	{
		"id": "entrance_hall", "name": "Collapsed Gate Hall",
		"center": Vector2(0.0, 0.0), "size": Vector2(18.0, 24.0),
		"height": 6.0, "sides": ["north", "south", "west"],
	},
	{
		"id": "slime_hall", "name": "Drowned Slime Hall",
		"center": Vector2(18.0, 0.0), "size": Vector2(18.0, 24.0),
		"height": 6.0, "sides": ["north", "south", "east"],
	},
]

# Spawn points in the dungeon. Portal links name a spawn ID from this table.
const SPAWNS := {
	"entrance": Vector3(0.0, 0.08, 7.5),
}

# The three blue slimes wait in the second room (east hall).
const SLIME_SPAWNS := [
	Vector3(19.0, 0.08, -5.0),
	Vector3(23.0, 0.08, 1.0),
	Vector3(20.5, 0.08, 6.0),
]

static func spawn_position(spawn_id: String) -> Vector3:
	if SPAWNS.has(spawn_id):
		return SPAWNS[spawn_id] as Vector3
	return SPAWNS[DEFAULT_SPAWN] as Vector3

static func has_spawn(spawn_id: String) -> bool:
	return SPAWNS.has(spawn_id)

# True when room `a` and room `b` touch on one side and both leave that side open
# (no wall), so there is a walk-through opening between them.
static func rooms_connected(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	var ca: Vector2 = a["center"]
	var sa: Vector2 = a["size"]
	var cb: Vector2 = b["center"]
	var sb: Vector2 = b["size"]
	var sides_a: Array = a["sides"]
	var sides_b: Array = b["sides"]
	# b directly east of a
	if absf(ca.x + sa.x * 0.5 - (cb.x - sb.x * 0.5)) < 0.01 and absf(ca.y - cb.y) < 0.01 \
			and absf(sa.y - sb.y) < 0.01:
		return not sides_a.has("east") and not sides_b.has("west")
	# b directly west of a
	if absf(cb.x + sb.x * 0.5 - (ca.x - sa.x * 0.5)) < 0.01 and absf(ca.y - cb.y) < 0.01 \
			and absf(sa.y - sb.y) < 0.01:
		return not sides_a.has("west") and not sides_b.has("east")
	# b directly south of a
	if absf(ca.y + sa.y * 0.5 - (cb.y - sb.y * 0.5)) < 0.01 and absf(ca.x - cb.x) < 0.01 \
			and absf(sa.x - sb.x) < 0.01:
		return not sides_a.has("south") and not sides_b.has("north")
	# b directly north of a
	if absf(cb.y + sb.y * 0.5 - (ca.y - sa.y * 0.5)) < 0.01 and absf(ca.x - cb.x) < 0.01 \
			and absf(sa.x - sb.x) < 0.01:
		return not sides_a.has("north") and not sides_b.has("south")
	return false
