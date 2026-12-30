class_name DungeonLayout
extends RefCounted
# Shared constants and the entrance spawn point of the first dungeon dimension.
# Dungeon Run Update 001: the rooms are no longer a fixed table here. Each run builds
# its layout from DungeonGenerator (patterns + seed), which picks the room sequence,
# rotation and mirror. The entrance spawn point stays the same in every layout.

const DUNGEON_ID := "dungeon_first"
const DISPLAY_NAME := "Sunken Gate Hall"
const DEFAULT_SPAWN := "entrance"
const WALL_THICKNESS := 0.8
const CEILING_THICKNESS := 0.4

# Spawn points in the dungeon. Portal links name a spawn ID from this table.
const SPAWNS := {
	"entrance": Vector3(0.0, 0.08, 7.5),
}

static func spawn_position(spawn_id: String) -> Vector3:
	if SPAWNS.has(spawn_id):
		return SPAWNS[spawn_id] as Vector3
	return SPAWNS[DEFAULT_SPAWN] as Vector3

static func has_spawn(spawn_id: String) -> bool:
	return SPAWNS.has(spawn_id)

# True when two sections join through one aligned opening (see DungeonGenerator).
static func rooms_connected(a: Dictionary, b: Dictionary) -> bool:
	return DungeonGenerator.shared_opening(a, b) != ""
