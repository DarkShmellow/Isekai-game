class_name DungeonLayout
extends RefCounted
# Plan of the first (temporary placeholder) dungeon dimension.
# Nothing here draws or spawns anything. To grow the dungeon later, add rooms to ROOMS
# and spawn points to SPAWNS; Dungeon builds whatever is listed here.
# Coordinates: x = east, z = south, y = up. Floor height is y = 0.

const DUNGEON_ID := "dungeon_first"
const DISPLAY_NAME := "Sunken Gate Hall"
const DEFAULT_SPAWN := "entrance"
const WALL_THICKNESS := 0.8
const CEILING_THICKNESS := 0.4

# Each room: id, name, centre (x, z), inner size (w, d), wall height, sides with a wall.
# A future room that joins another room on one side just leaves that side out.
const ROOMS := [
	{
		"id": "entrance_hall", "name": "Collapsed Gate Hall",
		"center": Vector2(0.0, 0.0), "size": Vector2(18.0, 24.0),
		"height": 6.0, "sides": ["north", "south", "east", "west"],
	},
]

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
