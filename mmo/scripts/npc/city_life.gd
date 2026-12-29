class_name CityLife
extends Node3D
# Populates the first fantasy city with people (World City Update 001).
# Reuses the existing systems with NO new NPC AI: every citizen is a Villager from
# the village (same walking, door opening, talk bubble and daily loop), driven by the
# same VillageNav path planner, only built from the city's markers.
#   - guards at the four gates (home = guardhouse, work = gate post)
#   - merchants at the market stalls and shops
#   - workers at the smithy, bakery, carpenter, tailor and inns
#   - citizens at home, in the royal garden, at the fountain and on the south plaza
# Game adds this node and calls setup(); it needs world.city to be built.

signal npcs_ready

const MAX_CITIZENS := 20

var nav: VillageNav
var npcs: Array[Villager] = []
var built := false
var roster: Array = []			# the built roster (for tests): name, role, home, work

var _pending_world: World
var _pending_player: Node3D
var _wait_frames := 0
var _home_i := 0
var _homes_pool: Array = []

func setup(world: World, player: Node3D) -> void:
	if built or _pending_world != null or world == null or world.city == null:
		return
	_pending_world = world
	_pending_player = player
	_wait_frames = 0

func _physics_process(_delta: float) -> void:
	if built or _pending_world == null:
		return
	_wait_frames += 1
	if _wait_frames < 2:
		return
	_build_now()

# Roster rules: pick houses from the city plan, then fill all jobs. Deterministic.
func make_roster(city: City) -> Array:
	var homes: Array = []
	var shops: Array = []
	var inns: Array = []
	var workshops: Array = []
	var guards: Array = []
	for spec in city.plan["buildings"]:
		var id := "house_" + str(spec["id"])
		match int(spec["style"]):
			0: homes.append(id + "_inside")
			1: homes.append(id + "_inside")		# estates and townhouses are homes too
			2: shops.append(id + "_inside")
			3: inns.append(id + "_inside")
			4: workshops.append(id + "_inside")
			5: guards.append(id + "_inside")
	if homes.is_empty():
		return []
	var out: Array = []
	_home_i = 0
	_homes_pool = homes
	# 1. Royal guards at the four gates
	var gate_guard := [
		["Sir Garrett", "gate captain", "gate_inside_north", "Keep your weapons sheathed in the royal district."],
		["Dame Elara", "royal guard", "gate_inside_south", "Move along, citizen. The gate stays open till dusk."],
		["Watchman Orin", "city guard", "gate_inside_east", "The market is lively today. Keep your purse close."],
		["Watchman Bram", "city guard", "gate_inside_west", "Quiet street, this one. I like it."],
	]
	var guard_home: String = guards[0] if not guards.is_empty() else str(homes[0])
	for g in gate_guard:
		out.append({"name": g[0], "role": g[1], "work": g[2], "home": guard_home,
			"stay_work": 40.0, "stay_home": 20.0, "scale": 1.08,
			"lines": [g[3], "Aurelia welcomes honest travelers.", "The castle guard watches over us all."]})
	# 2. Market merchants at four stalls
	var stall_work: Array = []
	for i in mini(4, city.stall_records.size()):
		stall_work.append(str(city.stall_records[i]["id"]))
	var merchant_names := [
		["Marta", "fruit merchant", ["Apples from Dawnhill, sweet as honey!", "Two for a copper, fresh this morning."]],
		["Doran", "spice seller", ["Spices from the eastern ships.", "A pinch of this warms any stew."]],
		["Yvette", "cloth merchant", ["Silk from the capital, feel it!", "That color suits you well."]],
		["Pietro", "potion seller", ["Herbs and tonics, all brewed in the city.", "Careful with the blue bottle."]],
	]
	for i in stall_work.size():
		out.append({"name": merchant_names[i][0], "role": merchant_names[i][1], "work": stall_work[i],
			"home": _take_home(), "stay_work": 34.0, "stay_home": 16.0, "scale": 0.97 + 0.03 * float(i % 3),
			"lines": merchant_names[i][2] + ["Come, look at my wares!"]})
	# 3. Shopkeepers in the shops (if any)
	for i in mini(2, shops.size()):
		out.append({"name": ["Lucien", "Celine"][i], "role": ["shopkeeper", "shopkeeper"][i], "work": shops[i],
			"home": _take_home(), "stay_work": 36.0, "stay_home": 18.0, "scale": 0.98,
			"lines": ["Welcome to my shop.", "The finest goods in Aurelia.", "Ask if you need anything."]})
	# 4. Innkeepers
	for i in mini(2, inns.size()):
		out.append({"name": ["Mother Hilda", "Brutus"][i], "role": "innkeeper", "work": inns[i],
			"home": _take_home(), "stay_work": 38.0, "stay_home": 16.0, "scale": 1.02,
			"lines": ["A warm bed and a hot meal.", "Rest well, traveler.", "The stew is ready at sundown."]})
	# 5. Artisans in the workshops
	var artisan_jobs := [
		["Garrick", "blacksmith", "smith", ["The forge burns hot all day.", "Bring me iron and I give it shape."]],
		["Odile", "baker", "bakery", ["Fresh bread, still warm!", "The whole street smells of it."]],
		["Tobias", "carpenter", "carpenter", ["Every beam in this city passed my hands.", "Oak and cedar, the best wood."]],
		["Rosa", "tailor", "tailor", ["Noble cloaks are my specialty.", "Stand still and let me measure."]],
	]
	for j in artisan_jobs:
		var wid := ""
		for w in workshops:
			if str(w).contains(str(j[2])):
				wid = w
				break
		if wid == "":
			continue
		out.append({"name": j[0], "role": j[1], "work": wid, "home": _take_home(),
			"stay_work": 40.0, "stay_home": 14.0, "scale": 1.03,
			"lines": j[3] + ["Hard work makes a fine city."]})
	# 6. Citizens: at the royal garden, the market fountain, the south plaza, the castle gate
	var spots := ["royal_garden", "fountain", "south_plaza", "castle_gate", "market_square", "royal_garden"]
	var citizens := [
		["Nerissa", "citizen", ["The royal garden is lovely this time of year.", "Have you seen the new fountain?"]],
		["Alaric", "citizen", ["I meet my friends at the fountain.", "The market is the heart of the city."]],
		["Junia", "citizen", ["The south plaza is quiet and calm.", "A good day for a walk."]],
		["Cassian", "citizen", ["I came to see the castle.", "The banners are new, I hear."]],
		["Elowen", "citizen", ["Aurelia is growing every season.", "So many new faces at the market!"]],
		["Bastian", "citizen", ["The castle guard let me through the gate.", "Long live the royal house."]],
	]
	for i in citizens.size():
		if out.size() >= MAX_CITIZENS:
			break
		out.append({"name": citizens[i][0], "role": citizens[i][1], "work": spots[i % spots.size()],
			"home": _take_home(), "stay_work": 24.0 + float(i * 2), "stay_home": 16.0, "scale": 0.95 + 0.02 * float(i % 4),
			"lines": citizens[i][2]})
	return out

func _add_path_node(city: City, anchors: PackedStringArray, nm: String, p: Vector2) -> void:
	if not city.markers.has(nm):
		city.markers[nm] = Vector3(p.x, city.ground_y, p.y)
	if anchors.find(nm) == -1:
		anchors.append(nm)

func _take_home() -> String:
	var h: String = _homes_pool[_home_i % _homes_pool.size()]
	_home_i += 1
	return h

func _build_now() -> void:
	var world := _pending_world
	var player := _pending_player
	_pending_world = null
	_pending_player = null
	var city := world.city
	roster = make_roster(city)
	# Every roster marker must exist in the city; drop bad entries (keeps it safe).
	var clean: Array = []
	for e in roster:
		if city.markers.has(str(e["home"])) and city.markers.has(str(e["work"])):
			# an inside marker needs the matching door marker for the door logic
			var ok := true
			for key in [str(e["home"]), str(e["work"])]:
				if key.ends_with("_inside"):
					var dkey: String = String(key).trim_suffix("_inside") + "_door"
					if not city.markers.has(dkey):
						ok = false
			if ok:
				clean.append(e)
	roster = clean
	# Path graph: the city street nodes, market spots, and the markers this roster uses.
	var anchors := PackedStringArray()
	for n in city.nav_names:
		anchors.append(n)
	for e in roster:
		for key in [str(e["home"]), str(e["work"])]:
			if anchors.find(key) == -1:
				anchors.append(key)
			if key.ends_with("_inside"):
				var dkey2: String = String(key).trim_suffix("_inside") + "_door"
				if anchors.find(dkey2) == -1:
					anchors.append(dkey2)
	# Door approach paths: each used building gets a chain of helper points from its
	# door toward the nearest street (inner ring or the market square), so every home
	# and workplace connects to the street graph even in the middle of a block.
	var done_buildings := {}
	for e in roster:
		for key in [str(e["home"]), str(e["work"])]:
			var ks := String(key)
			if not ks.begins_with("house_"):
				continue
			var bid := ks.substr(6).trim_suffix("_inside").trim_suffix("_door")
			if done_buildings.has(bid) or not city.buildings_by_id.has(bid):
				continue
			done_buildings[bid] = true
			var b: CityBuilding = city.buildings_by_id[bid]
			var dir := Vector2(sin(b.rotation.y), cos(b.rotation.y))
			var door_p := Vector2(b.door_outside().x, b.door_outside().z)
			var p := door_p
			var is_market := b.district == "market"
			for k in 10:
				p += dir * 12.0
				if is_market and p.distance_to(CityLayout.MARKET_CENTER) < 10.8:
					# stop on a ring 10.8 m around the fountain, clear of the basin and stalls
					var off := p - CityLayout.MARKET_CENTER
					if off.length() > 0.01:
						p = CityLayout.MARKET_CENTER + off.normalized() * 10.8
					_add_path_node(city, anchors, "path_%s_%d" % [bid, k], p)
					break
				if p.length() <= 127.6:
					# stop on the inner ring street (radius 126)
					if p.length() > 0.01:
						p = p.normalized() * 127.8
					_add_path_node(city, anchors, "path_%s_%d" % [bid, k], p)
					break
				if p.length() >= 195.0:
					break
				_add_path_node(city, anchors, "path_%s_%d" % [bid, k], p)
	nav = VillageNav.new()
	var exclude: Array[RID] = []
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())
	var doors: Array[VillageDoor] = []
	for d in get_tree().get_nodes_in_group("doors"):
		var door := d as VillageDoor
		if door == null:
			continue
		doors.append(door)
		if not exclude.has(door.get_rid()):
			exclude.append(door.get_rid())
	nav.build(city, exclude, anchors, false)
	built = true
	var i := 0
	for entry in roster:
		var v := Villager.new()
		v.name = "CityNpc_" + str(entry["name"])
		v.setup(entry["name"], entry["role"], entry["lines"], entry["home"], entry["work"],
			float(entry["stay_work"]), float(entry["stay_home"]), float(entry["scale"]),
			nav, doors, player)
		add_child(v)
		var side := Vector3(0.3 * ((i % 3) - 1), 0.0, 0.2 * (i % 2))
		v.global_position = nav.named_point(str(entry["work"])) + side + Vector3(0.0, 0.06, 0.0)
		v.begin_at(str(entry["work"]), float(entry["stay_work"]) + 2.0 + i * 2.7)
		npcs.append(v)
		i += 1
	for v2 in npcs:
		v2.others = npcs
	built = true
	npcs_ready.emit()

func villager_named(who: String) -> Villager:
	for v in npcs:
		if v.display_name == who:
			return v
	return null

func set_paused(paused: bool) -> void:
	for v in npcs:
		v.set_physics_process(not paused)

func reset_day() -> void:
	for i in npcs.size():
		var v := npcs[i]
		var spot := nav.named_point(v.work_marker)
		v.global_position = spot + Vector3(0.0, 0.08, 0.0)
		v.velocity = Vector3.ZERO
		v.visible = true
		v.begin_at(v.work_marker, minf(v.stay_at_work, 3.0 + i * 2.0))
		v.set_physics_process(true)

func walking_count() -> int:
	var n := 0
	for v in npcs:
		if v.is_walking:
			n += 1
	return n
