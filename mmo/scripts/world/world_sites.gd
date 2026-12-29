class_name WorldSites
extends Node3D
# Reserved world locations system (World Prototype 002), separate from the terrain:
#   - the central tower placeholder: a large flat black circle at the exact map centre
#     (0, 0), radius 100 m. It marks where the future central tower will stand. It is
#     EMPTY: no tower, no buildings, no trees, no rocks, no decorations.
#   - the future village settlement sites: empty, flat, dry, tree-free ground with a
#     104 m reserved footprint (the three original sites plus 16 new ones).
# Other systems ask is_reserved(x, z) so vegetation and rocks never spawn on them.

const TOWER_PLACEHOLDER_NAME := "TowerSite"

var terrain: Terrain
var tower_site: Node3D
var tower_disc: MeshInstance3D
var tower_center := Vector3.ZERO		# world centre of the black circle (on the ground)
var tower_radius := WorldLayout.TOWER_RADIUS
var sites: Array[Dictionary] = []		# [{id, name, pos (Vector2), center (Vector3), flat_radius, blend, reserve_radius}]
var site_nodes: Array[Node3D] = []

func build(t: Terrain) -> void:
	terrain = t
	_build_tower_placeholder()
	_build_sites()

func _build_tower_placeholder() -> void:
	var c := WorldLayout.TOWER_CENTER
	var pad_y := terrain.pad_height("tower")
	tower_center = Vector3(c.x, pad_y, c.y)
	tower_site = Node3D.new()
	tower_site.name = TOWER_PLACEHOLDER_NAME
	tower_site.position = tower_center
	add_child(tower_site)

	# A thin flat black disc. No collision: the player walks on the flat terrain pad.
	var disc := CylinderMesh.new()
	disc.top_radius = WorldLayout.TOWER_RADIUS
	disc.bottom_radius = WorldLayout.TOWER_RADIUS
	disc.height = 0.04
	disc.radial_segments = 64
	disc.rings = 1
	tower_disc = MeshInstance3D.new()
	tower_disc.name = "TowerFootprint"
	tower_disc.mesh = disc
	tower_disc.position.y = 0.02
	tower_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.02, 0.02, 0.025)
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tower_disc.material_override = mat
	tower_site.add_child(tower_disc)

func _build_sites() -> void:
	for s in WorldLayout.SITES:
		var pos: Vector2 = s["pos"]
		var node := Node3D.new()
		node.name = "Settlement_" + str(s["id"])
		node.position = Vector3(pos.x, terrain.pad_height(str(s["id"])), pos.y)
		add_child(node)
		site_nodes.append(node)
		sites.append({
			"id": s["id"], "name": s["name"], "region": str(s.get("region", "")), "pos": pos, "center": node.position,
			"flat_radius": WorldLayout.SITE_FLAT_RADIUS, "blend": WorldLayout.SITE_BLEND,
			"reserve_radius": WorldLayout.SITE_RESERVE_RADIUS, "node": node,
		})

# True inside the empty central circle (plus its safety margin).
func is_tower_reserved(x: float, z: float) -> bool:
	return Vector2(x - WorldLayout.TOWER_CENTER.x, z - WorldLayout.TOWER_CENTER.y).length() <= WorldLayout.TOWER_CLEAR_RADIUS

# True inside any future settlement site (flat ground plus a safety margin).
func is_settlement_reserved(x: float, z: float) -> bool:
	for s in sites:
		var p: Vector2 = s["pos"]
		if Vector2(x - p.x, z - p.y).length() <= float(s["reserve_radius"]):
			return true
	return false

# True where trees, rocks and other objects must not spawn.
# Also true in the first fantasy city ring and in the portal clearing.
func is_reserved(x: float, z: float) -> bool:
	if CityLayout.is_reserved(x, z):
		return true
	return is_tower_reserved(x, z) or is_settlement_reserved(x, z)

func site_named(site_id: String) -> Dictionary:
	for s in sites:
		if str(s["id"]) == site_id:
			return s
	return {}

func site_names() -> PackedStringArray:
	var names := PackedStringArray()
	for s in sites:
		names.append(str(s["name"]))
	return names
