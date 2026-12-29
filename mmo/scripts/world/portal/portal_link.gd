class_name PortalLink
extends RefCounted
# Portal destination registry (Portal Travel update).
# ONE place that says where each portal leads. Every portal ID maps to ONE fixed
# destination scene and ONE fixed spawn point in that scene. A portal never picks a
# random destination. To add a portal later, add an entry here and give that portal
# the matching portal ID; the portal and the transition code stay unchanged.

const PORTAL_AURELIA_SOUTH := "aurelia_south"	# the existing portal south of the city
const DUNGEON_FIRST_SCENE := "res://scenes/dungeon/dungeon.tscn"

const LINKS := {
	PORTAL_AURELIA_SOUTH: {
		"id": PORTAL_AURELIA_SOUTH,
		"name": "Aurelia South Portal",
		"scene": DUNGEON_FIRST_SCENE,
		"spawn": "entrance",
		"dimension": "dungeon_first",
	},
}

# The link of one portal ID, or an empty dictionary when the ID is unknown.
static func link_for(portal_id: String) -> Dictionary:
	if LINKS.has(portal_id):
		return LINKS[portal_id]
	return {}

static func has_link(portal_id: String) -> bool:
	return LINKS.has(portal_id)
