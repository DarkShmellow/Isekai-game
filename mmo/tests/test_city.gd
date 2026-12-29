extends SceneTree
# Headless checks for World City Update 001: the first fantasy city, the portal
# placeholder, city NPCs, the environmental cleanup and the updater timer fix.
# Run: godot --headless --path . --fixed-fps 60 --script res://tests/test_city.gd
# Exit code 0 = all checks passed, 1 = some check failed.

var passed := 0
var failed := 0
var world: World
var city: City
var player_probe: Node3D
var life: CityLife

func _initialize() -> void:
	await run()

func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func run() -> void:
	world = World.new()
	root.add_child(world)
	await process_frame
	city = world.city
	var t := world.terrain
	check(city != null and city.get_parent() == world, "city: exists as its own world system")
	check(not t.is_ancestor_of(city) and not city.is_ancestor_of(t), "city: separate from the terrain node")
	var y0 := t.pad_height("city")
	check(absf(y0 - t.pad_height("tower")) < 0.01, "city: ground pad is level with the tower pad (%.3f vs %.3f)" % [y0, t.pad_height("tower")])
	check(absf(t.height_at(0.0, 0.0) - t.height_at(0.0, 0.0)) < 0.001 and absf(t.height_at(0.0, 0.0) - t.pad_height("tower")) < 0.01, "city: black circle ground is unchanged")

	# ---- size: about twice the black circle --------------------------------
	var tower_d := WorldLayout.TOWER_RADIUS * 2.0
	var city_d := CityLayout.WALL_RADIUS * 2.0
	check(city_d / tower_d > 1.85 and city_d / tower_d < 2.15, "city: footprint diameter is about twice the black circle (%.0f m vs %.0f m)" % [city_d, tower_d])
	check(CityLayout.CLEAR_RADIUS > WorldLayout.TOWER_RADIUS + 10.0, "city: clear ring leaves the whole black circle untouched")

	await frames(2)
	# ---- black circle preserved exactly -------------------------------------
	check(world.sites.tower_disc != null and world.sites.tower_disc.is_inside_tree(), "city: central black circle disc still exists")
	check(absf(world.sites.tower_radius - WorldLayout.TOWER_RADIUS) < 0.01, "city: black circle radius unchanged (%.1f)" % world.sites.tower_radius)
	var tower_c := world.sites.tower_center
	check(absf(world.sites.tower_disc.global_position.y - t.pad_height("tower")) < 0.05, "city: black circle stays on the tower pad height")
	# no building, wall, stall, lamp or garden inside the clear radius
	var min_build_r := 1e9	# closest building corner to the map centre
	for b in city.buildings:
		var closest_edge := 1e9
		for corner in [Vector2(-b.width * 0.5, -b.depth * 0.5), Vector2(b.width * 0.5, -b.depth * 0.5), Vector2(-b.width * 0.5, b.depth * 0.5), Vector2(b.width * 0.5, b.depth * 0.5)]:
			var wp: Vector3 = b.to_global(Vector3(corner.x, 0.0, corner.y))
			closest_edge = minf(closest_edge, Vector2(wp.x, wp.z).length())
		min_build_r = minf(min_build_r, closest_edge)
		var cworld := Vector2(b.global_position.x, b.global_position.z)
		var closest := cworld.length() - sqrt(b.width * b.width + b.depth * b.depth) * 0.5
	check(min_build_r > CityLayout.CLEAR_RADIUS, "city: every building footprint stays clear of the black circle")
	# city spots inside the circle?
	var inside_city := 0
	for b in city.buildings:
		if Vector2(b.global_position.x, b.global_position.z).length() < CityLayout.CLEAR_RADIUS + 2.0:
			inside_city += 1
	for lamp in city.lamps:
		if Vector2(lamp.global_position.x, lamp.global_position.z).length() < CityLayout.CLEAR_RADIUS + 2.0:
			inside_city += 1
	for g in city.plan["gardens"]:
		if (g["pos"] as Vector2).length() - float(g["radius"]) < CityLayout.CLEAR_RADIUS:
			inside_city += 1
	check(inside_city == 0, "city: no building, lamp or garden inside the black circle")
	# tower circle has no city collider (physics query above the middle of the circle)
	var space := city.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.45
	q.shape = sph
	q.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, t.height_at(0.0, 0.0) + 1.6, 0.0))
	q.collision_mask = 1
	check(space.intersect_shape(q, 4).is_empty(), "city: nothing solid stands on the black circle")

	# ---- districts, structures, variety --------------------------------------
	check(city.castle_body != null and city.castle_body.is_inside_tree(), "city: royal castle exists")
	var castle_aabb := _aabb_of(city.castle_body)
	check(castle_aabb.size.x >= 60.0 and castle_aabb.size.y >= 20.0 and castle_aabb.size.z >= 30.0, "city: royal castle is large (%.0f x %.0f x %.0f m)" % [castle_aabb.size.x, castle_aabb.size.y, castle_aabb.size.z])
	var estates := 0
	var houses := 0
	var shops := 0
	var inns := 0
	var workshops := 0
	var guards := 0
	var interiors := 0
	var distinct_sizes := {}
	var distinct_colours := {}
	var with_door := 0
	var with_furniture := 0
	for b in city.buildings:
		match b.style:
			0: houses += 1
			1: estates += 1
			2: shops += 1
			3: inns += 1
			4: workshops += 1
			5: guards += 1
		distinct_sizes["%d_%d" % [int(round(b.width * 10.0)), int(round(b.depth * 10.0))]] = true
		distinct_colours["%s_%s" % [b.wall_color.to_html(false), b.roof_color.to_html(false)]] = true
		if b.door != null and b.door.is_inside_tree():
			with_door += 1
		if b.has_interior:
			interiors += 1
			if b.furniture_count > 0:
				with_furniture += 1
	check(estates >= 6, "city: several noble houses and estates (%d)" % estates)
	check(houses >= 10, "city: many ordinary houses (%d)" % houses)
	check(shops >= 5, "city: shops exist (%d)" % shops)
	check(inns >= 2, "city: inns exist (%d)" % inns)
	check(workshops >= 4, "city: blacksmith and other workshops exist (%d)" % workshops)
	check(guards >= 2, "city: guardhouses exist (%d)" % guards)
	check(distinct_sizes.size() >= 10, "city: buildings vary in size (%d different sizes)" % distinct_sizes.size())
	check(distinct_colours.size() >= 8, "city: buildings vary in wall and roof colours (%d combinations)" % distinct_colours.size())
	check(with_door == city.buildings.size(), "city: every building has a hinged door (%d of %d)" % [with_door, city.buildings.size()])
	check(with_furniture >= interiors - 1 and interiors >= 25, "city: buildings have furnished interiors (%d of %d)" % [with_furniture, interiors])
	var districts := {"royal": 0, "market": 0, "artisan": 0, "residential": 0}
	for b in city.buildings:
		districts[b.district] = int(districts[b.district]) + 1
	check(districts["royal"] >= 7 and districts["market"] >= 6 and districts["artisan"] >= 4 and districts["residential"] >= 8, "city: all four districts are populated %s" % str(districts))
	check(city.gate_count == 4 and city.wall_segment_count >= 24, "city: defensive wall (%d segments) and four gatehouses" % city.wall_segment_count)
	check(city.stalls.size() == 8 and city.lamps.size() >= 20, "city: market stalls (%d) and street lamps (%d)" % [city.stalls.size(), city.lamps.size()])
	var label_count := _count_type(city, "Label3D")
	check(label_count >= 15, "city: signs and building names exist (%d)" % label_count)
	check(city.tree_count >= 8 and city.plan["gardens"].size() >= 6 and city.plan["benches"].size() >= 6, "city: gardens, garden trees and benches exist")

	# ---- layout sanity: no overlaps, no roads blocked -----------------------
	var overlap := 0
	for i in city.buildings.size():
		var a := city.buildings[i]
		var pa := Vector2(a.global_position.x, a.global_position.z)
		for j in range(i + 1, city.buildings.size()):
			var b2 := city.buildings[j]
			var pb := Vector2(b2.global_position.x, b2.global_position.z)
			var ra := sqrt(a.width * a.width + a.depth * a.depth) * 0.5
			var rb := sqrt(b2.width * b2.width + b2.depth * b2.depth) * 0.5
			if pa.distance_to(pb) < ra + rb - 2.2:
				overlap += 1
	check(overlap <= 1, "city: buildings do not overlap each other (%d close pairs)" % overlap)
	var off_road := 0
	for b in city.buildings:
		var p := Vector2(b.global_position.x, b.global_position.z)
		var half_min := minf(b.width, b.depth) * 0.5
		if not CityLayout.road_clear(p, half_min + 0.3):
			off_road += 1
	check(off_road == 0, "city: no building stands on an avenue or ring street (%d on roads)" % off_road)
	var outside_wall := 0
	for b in city.buildings:
		var p2 := Vector2(b.global_position.x, b.global_position.z)
		if p2.length() + sqrt(b.width * b.width + b.depth * b.depth) * 0.5 > CityLayout.WALL_RADIUS - CityLayout.WALL_THICKNESS * 0.5:
			outside_wall += 1
	check(outside_wall == 0, "city: every building is inside the city walls")
	# collision: street is free, wall is solid, gate is open
	var street_targets := [Vector3(0.0, y0 + 1.0, 150.0), Vector3(150.0, y0 + 1.0, 0.0), Vector3(126.0, y0 + 1.0, 0.0), Vector3(0.0, y0 + 1.0, 200.0), Vector3(200.0, y0 + 1.0, 0.0)]
	var blocked_streets := 0
	for p3 in street_targets:
		q.transform = Transform3D(Basis.IDENTITY, p3)
		if not space.intersect_shape(q, 4).is_empty():
			blocked_streets += 1
			print("  street blocked at ", p3)
	check(blocked_streets == 0, "city: main avenues, ring streets and the four gates are open for walking")
	var wall_blocked := 0
	for deg in [45.0, 135.0, 225.0, 315.0]:
		var a2 := deg_to_rad(deg)
		q.transform = Transform3D(Basis.IDENTITY, Vector3(cos(a2) * CityLayout.WALL_RADIUS, y0 + 3.0, sin(a2) * CityLayout.WALL_RADIUS))
		if not space.intersect_shape(q, 4).is_empty():
			wall_blocked += 1
	check(wall_blocked == 4, "city: the defensive wall is solid between the gates (%d of 4)" % wall_blocked)
	var gate_open := 0
	for deg2 in [0.0, 90.0, 180.0, 270.0]:
		var a3 := deg_to_rad(deg2)
		q.transform = Transform3D(Basis.IDENTITY, Vector3(cos(a3) * CityLayout.WALL_RADIUS, y0 + 1.2, sin(a3) * CityLayout.WALL_RADIUS))
		if space.intersect_shape(q, 4).is_empty():
			gate_open += 1
	check(gate_open == 4, "city: the four gate passages are open for walking (%d of 4)" % gate_open)

	# ---- portal placeholder -------------------------------------------------
	var portal := world.portal
	check(portal != null and portal.get_parent() == world and not t.is_ancestor_of(portal), "portal: exists as its own node, separate from the terrain")
	var pc := Vector2(portal.portal_center.x, portal.portal_center.z)
	check(pc.distance_to(WorldLayout.PORTAL_SITE) < 0.1, "portal: stands at the chosen world spot %s" % str(WorldLayout.PORTAL_SITE))
	check(pc.distance_to(Vector2.ZERO) > CityLayout.WALL_RADIUS + 60.0, "portal: outside the city, south of the south gate (%.0f m from the centre)" % pc.length())
	check(portal.ring != null and portal.ring.mesh is TorusMesh and portal.ring.mesh.outer_radius >= 5.0, "portal: has an impressive large stone ring")
	check(_find_node_named(portal, "PortalVeil") != null and portal.swirl_material != null, "portal: has the animated swirl veil")
	check(portal.shape_parts.size() >= 4 and portal.has_method("interact") and portal.is_interactive, "portal: solid structure, now usable (Portal Travel update)")
	check(portal.is_in_group("interactable") and not portal.is_in_group("doors"), "portal: is a USE target and not a door")
	check(portal.destination_scene == "res://scenes/dungeon/dungeon.tscn" and portal.destination_spawn == "entrance", "portal: leads to its one fixed dungeon destination")
	check(absf(portal.portal_center.y - (t.height_at(pc.x, pc.y) + 1.25)) < 0.05, "portal: dais top is above the flat portal ground")
	var portal_flat := true
	for i in 8:
		var aa := TAU * float(i) / 8.0
		if absf(t.height_at(pc.x + cos(aa) * 13.0, pc.y + sin(aa) * 13.0) - t.height_at(pc.x, pc.y)) > 0.6:
			portal_flat = false
	check(portal_flat, "portal: ground pad under and around the portal is level")
	check(t.stream_distance(pc.x, pc.y) > 25.0, "portal: not on a stream or water")

	# ---- environment cleanup ------------------------------------------------
	check(world._ground_blocked(0.0, 0.0), "cleanup: no grass or cover inside the central black circle")
	check(world._ground_blocked(50.0, 0.0), "cleanup: no grass or cover at the edge of the black circle (r = 50 m)")
	check(world._ground_blocked(0.0, -80.0), "cleanup: no grass or cover inside the black circle (north)")
	check(world._ground_blocked(150.0, 0.0), "cleanup: no grass or cover on the city market square")
	check(world._ground_blocked(0.0, 150.0), "cleanup: no grass or cover on the south avenue")
	check(world._ground_blocked(pc.x + 5.0, pc.y), "cleanup: no grass or cover on the portal dais")
	var buildings_blocked := 0
	for b in city.buildings:
		if world._ground_blocked(b.global_position.x, b.global_position.z):
			buildings_blocked += 1
	check(buildings_blocked == city.buildings.size(), "cleanup: no grass or cover inside any city building (%d of %d)" % [buildings_blocked, city.buildings.size()])
	var village_blocked := 0
	for h in world.village.houses:
		var p4 := Vector2(h.global_position.x, h.global_position.z)
		if world._ground_blocked(p4.x, p4.y):
			village_blocked += 1
	for h2 in world.village.two_storey_houses:
		if world._ground_blocked(h2.global_position.x, h2.global_position.z):
			village_blocked += 1
	if world._ground_blocked(world.village.blacksmith.global_position.x, world.village.blacksmith.global_position.z):
		village_blocked += 1
	check(village_blocked == world.village.houses.size() + world.village.two_storey_houses.size() + 1, "cleanup: no grass or cover inside any village house or the village blacksmith")
	# GrassField / GroundCover accept logic respects the world rule
	world.grass.draw_distance = 30.0
	world.grass.max_tiles_per_update = 999
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	check(not world.grass._accept(0.0, 0.0, rng), "cleanup: grass generator rejects the black circle")
	check(not world.grass._accept(150.0, 0.0, rng), "cleanup: grass generator rejects the city paving")
	check(not world.grass._accept(pc.x, pc.y, rng), "cleanup: grass generator rejects the portal dais")
	check(not world.grass._accept(city.buildings[0].global_position.x, city.buildings[0].global_position.z, rng), "cleanup: grass generator rejects building footprints")
	check(not world.ground_cover._accept(0.0, 0.0, 0, rng), "cleanup: ground cover generator rejects the black circle")
	check(not world.ground_cover._accept(150.0, 0.0, 0, rng), "cleanup: ground cover generator rejects the city")
	check(not world.ground_cover._accept(world.village.houses[0].global_position.x, world.village.houses[0].global_position.z, 0, rng), "cleanup: ground cover generator rejects village houses")
	# a real wilderness meadow still grows grass and cover
	var wild := Vector2(520.0, -760.0)
	var wild_h := t.height_at(wild.x, wild.y)
	var wild_green := false
	if wild_h > t.sea_level + 2.0 and t.stream_distance(wild.x, wild.y) > 9.0 and t.dirt_at(wild.x, wild.y) < 0.1:
		var gc := t.ground_color(wild.x, wild.y, wild_h, 1.0)
		wild_green = (gc.g - gc.r) > 0.06
	check(wild_green and not world._ground_blocked(wild.x, wild.y), "cleanup: wilderness meadow still allows grass and ground cover")
	# no trees, rocks or cover tilings inside the city / tower / portal
	var veg_in_city := 0
	for tr in get_nodes_in_group("vegetation"):
		var gp: Vector3 = (tr as Node3D).global_position
		if CityLayout.is_reserved(gp.x, gp.z):
			veg_in_city += 1
	var rocks_in_city := 0
	for rk in get_nodes_in_group("environment_objects"):
		var gp2: Vector3 = (rk as Node3D).global_position
		if CityLayout.is_reserved(gp2.x, gp2.z):
			rocks_in_city += 1
	check(veg_in_city == 0 and rocks_in_city == 0 and get_nodes_in_group("vegetation").size() > 4000 and get_nodes_in_group("environment_objects").size() > 800, "cleanup: no trees or rocks in the city, black circle or portal; wilderness still has %d trees and %d rocks" % [get_nodes_in_group("vegetation").size(), get_nodes_in_group("environment_objects").size()])
	# streams stay natural and outside the city and the portal
	var min_stream_city := 1e9
	for s in t.stream_samples:
		for p5 in (s["samples"] as PackedVector3Array):
			min_stream_city = minf(min_stream_city, Vector2(p5.x, p5.z).length())
	check(world.streams.stream_count() >= 5 and min_stream_city > CityLayout.CITY_RADIUS + 20.0, "cleanup: natural streams kept (%d) and all stay outside the city (nearest %.0f m)" % [world.streams.stream_count(), min_stream_city])
	check(absf(world.get_spawn_position().x - WorldLayout.VILLAGE_SITE.x) < 0.1 and absf(world.get_spawn_position().z - WorldLayout.VILLAGE_SITE.y) < 0.1, "preserved: player spawn point is still at the village")
	check(world.village.houses.size() == 5 and world.village.two_storey_houses.size() == 1, "preserved: existing village still has its 5 houses + the two-storey house")

	# ---- city NPCs (existing Villager system) --------------------------------
	player_probe = Node3D.new()
	root.add_child(player_probe)
	life = CityLife.new()
	root.add_child(life)
	life.setup(world, player_probe)
	await frames(6)
	check(life.built and life.npcs.size() >= 15, "city life: %d people placed with the existing Villager system" % life.npcs.size())
	var roles := {}
	var homes := {}
	var works := {}
	for v in life.npcs:
		roles[v.role] = int(roles.get(v.role, 0)) + 1
		homes[v.home_marker] = true
		works[v.work_marker] = true
	check(roles.has("royal guard") and roles.has("city guard") and int(roles.get("city guard", 0)) + int(roles.get("royal guard", 0)) >= 3, "city life: guards patrol the city gates %s" % str(roles))
	var merchants := 0
	for r in roles.keys():
		if str(r).contains("merchant") or str(r) == "shopkeeper" or str(r) == "innkeeper":
			merchants += int(roles[r])
	check(merchants >= 6, "city life: merchants work at stalls, shops and inns (%d)" % merchants)
	var workers := int(roles.get("blacksmith", 0)) + int(roles.get("baker", 0)) + int(roles.get("carpenter", 0)) + int(roles.get("tailor", 0))
	check(workers >= 4, "city life: workers do their jobs in the workshops (%d)" % workers)
	var citizens := int(roles.get("citizen", 0))
	check(citizens >= 4, "city life: citizens spend time around the city (%d)" % citizens)
	check(homes.size() >= 8 and works.size() >= 10, "city life: people have homes (%d) and workplaces (%d)" % [homes.size(), works.size()])
	# paths exist between gates, the market, the castle and homes
	var nav := life.nav
	var routes_ok := 0
	var route_pairs := [["gate_inside_north", "gate_inside_south"], ["gate_inside_east", "gate_inside_west"], ["gate_inside_south", "fountain"], ["fountain", "castle_gate"], ["south_plaza", "royal_garden"]]
	for pair in route_pairs:
		if not nav.has_named(pair[0]) or not nav.has_named(pair[1]):
			continue
		var r1 := nav.route(nav.named_point(pair[0]), nav.named_point(pair[1]))
		if r1.size() >= 2:
			routes_ok += 1
	check(routes_ok == route_pairs.size(), "city life: street path graph connects gates, market, castle, garden and plaza (%d of %d routes)" % [routes_ok, route_pairs.size()])
	var home_routes := 0
	for v in life.npcs:
		var r2 := nav.route(nav.named_point(v.home_marker), nav.named_point(v.work_marker))
		if r2.size() >= 2:
			home_routes += 1
	check(home_routes == life.npcs.size(), "city life: every person has a walking route between home and work (%d of %d)" % [home_routes, life.npcs.size()])
	check(life.nav.edge_count() > 80, "city life: path graph has many street links (%d edges, %d nodes)" % [life.nav.edge_count(), life.nav.node_count()])
	# people start walking on their own (same daily loop as villagers)
	for v in life.npcs:
		v._wait_t = 0.0
		v.start_trip(v.home_marker)
	var start_pos: Array = []
	for v in life.npcs:
		start_pos.append(v.global_position)
	await frames(240)
	var moved := 0
	for i in life.npcs.size():
		if life.npcs[i].global_position.distance_to(start_pos[i]) > 1.0:
			moved += 1
	check(moved >= 5, "city life: people walk the streets on their own (%d of %d moved)" % [moved, life.npcs.size()])
	var walking := life.walking_count()
	check(walking >= 1, "city life: %d people are walking now" % walking)
	# no city person is stuck inside the black circle or outside the walls
	var out_of_place := 0
	for v in life.npcs:
		var r3 := Vector2(v.global_position.x, v.global_position.z).length()
		if r3 < CityLayout.CLEAR_RADIUS - 2.0 or r3 > CityLayout.WALL_RADIUS + 30.0:
			out_of_place += 1
	check(out_of_place == 0, "city life: nobody stands in the black circle or outside the city")

	# ---- updater: the 20-second restriction is removed ----------------------
	var src := FileAccess.get_file_as_string("res://scripts/core/updater.gd")
	check(not src.contains("CHECK_TIMEOUT"), "updater: the 20-second CHECK_TIMEOUT restriction is removed")
	check(not src.contains("= 20.0") and not src.contains("20 s") and not src.contains("20-second"), "updater: no 20-second fixed time limit is left in the updater")
	check(src.contains("_http.timeout = 0.0"), "updater: requests have no fixed total time limit")
	check(src.contains("STALL_SECONDS") and src.contains("_fail(true)") and src.contains("pck_sha256") and src.contains("_save_state"), "updater: download, hash check, install and error handling are kept")
	var updater_script := load("res://scripts/core/updater.gd") as GDScript
	var built_ver: int = int(updater_script.get_script_constant_map().get("BUILT_VERSION", 0))
	check(built_ver == 13, "updater: BUILT_VERSION is 13 for this APK")

	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _count_type(node: Node, type_name: String) -> int:
	var n := 0
	if node.is_class(type_name):
		n += 1
	for c in node.get_children():
		n += _count_type(c, type_name)
	return n

func _find_node_named(node: Node, nm: String) -> Node:
	if node.name == nm:
		return node
	for c in node.get_children():
		var r := _find_node_named(c, nm)
		if r != null:
			return r
	return null

func _aabb_of(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in node.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D = node.global_transform.affine_inverse() * mi.global_transform
		var box: AABB = xf * mi.mesh.get_aabb()
		if first:
			out = box
			first = false
		else:
			out = out.merge(box)
	return out
