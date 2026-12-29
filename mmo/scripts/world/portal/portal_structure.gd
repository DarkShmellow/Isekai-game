class_name PortalStructure
extends Node3D
# Reusable fantasy portal (World City Update 001, made functional in Portal Travel).
# The portal is still its own structure, separate from the terrain (its own node, its
# own stone dais). Its destination comes from PortalLink (portal_link.gd): ONE fixed
# scene and ONE fixed spawn point for each portal ID. Use / interact on it asks Game to
# load that destination dimension; the portal itself does not load or move anything.
# Reuse: add it anywhere, call build(terrain, center_xz, yaw_deg), then set_link(id).

const SWIRL_SHADER := "res://shaders/world/portal_swirl.gdshader"
const RING_RADIUS := 5.2
const RING_TUBE := 0.72
const DAIS_RADIUS := 10.0
const DAIS_STEPS := 4
const RESERVE_RADIUS := 15.0		# no grass/cover under the dais and steps

const STONE := Color(0.62, 0.61, 0.66)
const STONE_DARK := Color(0.42, 0.41, 0.48)
const STONE_LIGHT := Color(0.78, 0.77, 0.82)
const RUNE_GLOW := Color(0.48, 0.72, 1.0)
const CRYSTAL := Color(0.55, 0.42, 1.0)
const GOLD := Color(0.80, 0.64, 0.28)

signal used(portal_id: String, scene_path: String, spawn_id: String)

var terrain: Terrain
var portal_center := Vector3.ZERO
var swirl_material: ShaderMaterial
var ring: MeshInstance3D
var shape_parts: Array[StaticBody3D] = []	# solid parts (ring pillars, obelisks, dais)
var is_interactive := false				# true when a valid PortalLink is set
var portal_id := ""
var destination_scene := ""				# fixed scene this portal leads to
var destination_spawn := ""				# fixed spawn marker inside that scene
var top_height := 0.0
var _used := false

func build(t: Terrain, center_xz: Vector2, yaw_deg: float = 0.0) -> void:
	terrain = t
	name = "PortalPlaceholder"
	# The portal has its own flat ground pad (WorldLayout pad "portal"), so the dais
	# sits 1.25 m above that flat ground and the ring steps reach down into it.
	var pad_h: float = t.height_at(center_xz.x, center_xz.y)
	portal_center = Vector3(center_xz.x, pad_h + 1.25, center_xz.y)
	position = portal_center
	rotation.y = deg_to_rad(yaw_deg)
	top_height = 1.25
	add_to_group("interactable")
	_build_dais()
	_build_steps()
	_build_ring()
	_build_veil()
	_build_obelisks()
	_build_braziers()
	_build_light()

func _build_dais() -> void:
	var body := StaticBody3D.new()
	body.name = "Dais"
	add_child(body)
	shape_parts.append(body)
	# flat top at local y = 0 (portal_center sits on the dais surface)
	VillageUtil.cyl(body, DAIS_RADIUS, 0.45, Vector3(0.0, -0.225, 0.0), STONE_LIGHT, true, Vector3.ZERO, -1.0, 0.0, 32)
	VillageUtil.cyl(body, DAIS_RADIUS + 0.35, 0.28, Vector3(0.0, -0.58, 0.0), STONE, true, Vector3.ZERO, -1.0, 0.0, 32)

func _build_steps() -> void:
	var body := StaticBody3D.new()
	body.name = "Steps"
	add_child(body)
	shape_parts.append(body)
	# three ring steps around the dais, each a little lower and wider
	for i in 4:
		var r := DAIS_RADIUS + 0.9 + float(i) * 1.22
		var h := 0.42
		var y := -0.80 - float(i) * 0.40 - h * 0.5
		VillageUtil.cyl(body, r, h, Vector3(0.0, y, 0.0), STONE if i % 2 == 0 else STONE_DARK, true, Vector3.ZERO, -1.0, 0.0, 32)

func _build_ring() -> void:
	var body := StaticBody3D.new()
	body.name = "PortalRing"
	add_child(body)
	shape_parts.append(body)
	# two side pillars holding the giant magic ring
	for s in [-1.0, 1.0]:
		VillageUtil.box(body, Vector3(1.7, 2.2, 2.2), Vector3(s * 3.9, 1.1, 0.0), STONE_DARK, true)
		VillageUtil.box(body, Vector3(2.0, 0.35, 2.5), Vector3(s * 3.9, 2.25, 0.0), STONE_LIGHT)
		VillageUtil.box(body, Vector3(1.1, 0.5, 1.1), Vector3(s * 3.9, 2.65, 0.0), GOLD)
	# the ring itself: a big torus, standing upright, facing local +Z
	var torus := TorusMesh.new()
	torus.inner_radius = RING_RADIUS - RING_TUBE * 0.5
	torus.outer_radius = RING_RADIUS + RING_TUBE * 0.5
	torus.rings = 48
	torus.ring_segments = 12
	ring = MeshInstance3D.new()
	ring.name = "PortalRingMesh"
	ring.mesh = torus
	ring.position = Vector3(0.0, 6.4, 0.0)
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = STONE_DARK
	m.metallic = 0.35
	m.roughness = 0.55
	m.rim_enabled = true
	m.rim = 0.35
	m.emission_enabled = true
	m.emission = RUNE_GLOW
	m.emission_energy_multiplier = 0.22
	ring.material_override = m
	add_child(ring)
	# glowing rune studs around the ring
	for i in 12:
		var a := TAU * float(i) / 12.0
		VillageUtil.box(body, Vector3(0.34, 0.34, 0.34),
			Vector3(cos(a) * (RING_RADIUS + RING_TUBE * 0.55), 6.4 + sin(a) * (RING_RADIUS + RING_TUBE * 0.55), 0.0),
			RUNE_GLOW, false, Vector3(0.0, 0.0, 45.0), 2.2)

func _build_veil() -> void:
	# flat energy veil inside the ring (visual only, no collision, no portal logic)
	var quad := QuadMesh.new()
	quad.size = Vector2(RING_RADIUS * 2.0 - 0.25, RING_RADIUS * 2.0 - 0.25)
	var mi := MeshInstance3D.new()
	mi.name = "PortalVeil"
	mi.mesh = quad
	mi.position = Vector3(0.0, 6.4, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	swirl_material = ShaderMaterial.new()
	swirl_material.shader = load(SWIRL_SHADER) as Shader
	mi.material_override = swirl_material
	add_child(mi)
	# a soft disc of light on the dais under the ring
	var glow := CylinderMesh.new()
	glow.top_radius = 3.6
	glow.bottom_radius = 3.6
	glow.height = 0.03
	var gi := MeshInstance3D.new()
	gi.name = "PortalDaisGlow"
	gi.mesh = glow
	gi.position = Vector3(0.0, 0.03, 0.0)
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.36, 0.85, 0.55)
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.emission_enabled = true
	gm.emission = Color(0.42, 0.36, 0.85)
	gm.emission_energy_multiplier = 1.2
	gi.material_override = gm
	add_child(gi)

func _build_obelisks() -> void:
	var body := StaticBody3D.new()
	body.name = "Obelisks"
	add_child(body)
	shape_parts.append(body)
	# four slender rune obelisks around the dais, with glowing crystal tips
	for i in 4:
		var a := deg_to_rad(45.0 + float(i) * 90.0)
		var p := Vector3(cos(a) * 8.2, 0.0, sin(a) * 8.2)
		VillageUtil.box(body, Vector3(1.2, 0.4, 1.2), p + Vector3(0.0, 0.2, 0.0), STONE_DARK, true)
		VillageUtil.cyl(body, 0.46, 4.6, p + Vector3(0.0, 2.7, 0.0), STONE, true, Vector3.ZERO, 0.26, 0.0, 4)
		VillageUtil.box(body, Vector3(0.66, 0.14, 0.66), p + Vector3(0.0, 4.98, 0.0), GOLD)
		# crystal (visual, glowing)
		var prism := PrismMesh.new()
		prism.size = Vector3(0.52, 0.95, 0.52)
		var ci := MeshInstance3D.new()
		ci.mesh = prism
		ci.position = p + Vector3(0.0, 5.5, 0.0)
		ci.material_override = VillageUtil.mat(CRYSTAL, 2.0)
		add_child(ci)
		# vertical rune strip on the front face
		VillageUtil.box(body, Vector3(0.12, 2.2, 0.06), p + Vector3(0.0, 2.7, 0.36), RUNE_GLOW, false, Vector3.ZERO, 1.8)

func _build_braziers() -> void:
	var body := StaticBody3D.new()
	body.name = "Braziers"
	add_child(body)
	shape_parts.append(body)
	for s in [-1.0, 1.0]:
		var p := Vector3(s * 5.6, 0.0, 3.4)
		VillageUtil.cyl(body, 0.34, 0.8, p + Vector3(0.0, 0.4, 0.0), STONE_DARK, true, Vector3.ZERO, 0.5, 0.0, 8)
		VillageUtil.cyl(body, 0.16, 1.0, p + Vector3(0.0, 1.3, 0.0), STONE_DARK, true)
		VillageUtil.cyl(body, 0.6, 0.36, p + Vector3(0.0, 1.95, 0.0), GOLD, true, Vector3.ZERO, 0.82, 0.0, 10)
		VillageUtil.cyl(body, 0.38, 0.7, p + Vector3(0.0, 2.45, 0.0), Color(1.0, 0.55, 0.18), false, Vector3.ZERO, 0.04, 2.4, 8)

func _build_light() -> void:
	var l := OmniLight3D.new()
	l.name = "PortalLight"
	l.position = Vector3(0.0, 6.0, 1.5)
	l.light_color = Color(0.55, 0.55, 1.0)
	l.light_energy = 1.6
	l.omni_range = 16.0
	l.shadow_enabled = false
	add_child(l)

# Point this portal at a fixed destination from the PortalLink registry.
# An unknown ID leaves the portal as a solid, non-usable structure.
func set_link(id: String) -> void:
	var link := PortalLink.link_for(id)
	if link.is_empty():
		portal_id = ""
		destination_scene = ""
		destination_spawn = ""
		is_interactive = false
		return
	portal_id = id
	destination_scene = str(link["scene"])
	destination_spawn = str(link["spawn"])
	is_interactive = true

# Middle of the portal opening (where the player stands to enter).
func center_global() -> Vector3:
	return portal_center + Vector3(0.0, 1.0, 0.0)

# The portal can be used when it has a valid link and has not been used yet.
func can_interact(_who: Node = null) -> bool:
	return is_interactive and destination_scene != "" and not _used

func interact_hint() -> String:
	return "enter the portal"

# USE on the portal: report the fixed destination. Game loads the dimension.
func interact(_who: Node = null) -> bool:
	if not can_interact(_who):
		return false
	_used = true
	used.emit(portal_id, destination_scene, destination_spawn)
	return true
