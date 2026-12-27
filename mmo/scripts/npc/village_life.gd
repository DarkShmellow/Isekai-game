class_name VillageLife
extends Node3D
# Puts the villagers in the village. It builds the path planner (VillageNav) from the
# village layout, spawns one Villager per roster entry and gives each one the house doors
# and the player. Game adds this node and calls setup(); no other system needs to know
# about villagers, because each Villager is in the group "interactable".
# Day loop: work spot -> walk home (opens the door, walks in, closes it) -> stay ->
# walk to work (opens the door from inside, walks out, closes it) -> stay -> repeat.

const ROSTER := [
	{"name": "Mira", "role": "innkeeper", "home": "house_4_inside", "work": "market_2",
		"stay_work": 30.0, "stay_home": 14.0, "scale": 1.02,
		"lines": ["Welcome to the inn!", "A warm bed and a hot meal.", "Rest well, traveler."]},
	{"name": "Toma", "role": "baker", "home": "house_1_inside", "work": "market_1",
		"stay_work": 26.0, "stay_home": 12.0, "scale": 0.97,
		"lines": ["Fresh bread, still warm!", "One loaf for a copper coin.", "Come back in the morning."]},
	{"name": "Sena", "role": "herb seller", "home": "house_2_inside", "work": "market_3",
		"stay_work": 24.0, "stay_home": 16.0, "scale": 0.94,
		"lines": ["Herbs for tea and for bruises.", "Mind the nettles, they bite.", "Good day to you."]},
	{"name": "Bran", "role": "blacksmith", "home": "house_3_inside", "work": "blacksmith_inside",
		"stay_work": 34.0, "stay_home": 12.0, "scale": 1.05,
		"lines": ["The forge is hot today.", "Bring me iron and I give it shape.", "Do not touch the anvil, it is warm."]},
	{"name": "Lina", "role": "farmer", "home": "house_5_inside", "work": "farm_inside",
		"stay_work": 32.0, "stay_home": 15.0, "scale": 0.99,
		"lines": ["The wheat is coming in well.", "Rain would be welcome.", "Mind the scarecrow, he is shy."]},
	{"name": "Pell", "role": "elder", "home": "house_2_inside", "work": "house_2_door",
		"stay_work": 22.0, "stay_home": 20.0, "scale": 1.0,
		"lines": ["This village is older than its name.", "I saw the tower once, long ago.", "Slow steps still go far."]},
	{"name": "Nia", "role": "water carrier", "home": "house_1_inside", "work": "well",
		"stay_work": 20.0, "stay_home": 13.0, "scale": 0.95,
		"lines": ["Cold water from the well!", "Two buckets, one trip.", "The well never runs dry."]},
	{"name": "Kito", "role": "traveler", "home": "house_3_inside", "work": "road_south",
		"stay_work": 36.0, "stay_home": 16.0, "scale": 1.0,
		"lines": ["I came by the south road.", "More lands lie past the hills.", "Maybe I will stay a while."]},
]

signal npcs_ready		# the villagers are in the tree (Game refreshes its interactable list)

var nav: VillageNav
var npcs: Array[Villager] = []
var built := false

var _pending_world: World
var _pending_player: Node3D
var _wait_frames := 0

# Ask for the villagers to be built. Call once, after the world is ready.
# `player` is excluded from the path rays and is the person the villagers face and talk to.
# The build itself runs a little later in _physics_process, because the path rays need
# the physics space (colliders are registered after the first physics step).
func setup(world: World, player: Node3D) -> void:
	if built or _pending_world != null or world == null or world.village == null:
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

func _build_now() -> void:
	var world := _pending_world
	var player := _pending_player
	_pending_world = null
	_pending_player = null
	var village := world.village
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
	nav.build(village, exclude)
	built = true
	var i := 0
	for entry in ROSTER:
		var v := Villager.new()
		v.name = "Villager_" + str(entry["name"])
		v.setup(entry["name"], entry["role"], entry["lines"], entry["home"], entry["work"],
			float(entry["stay_work"]), float(entry["stay_home"]), float(entry["scale"]),
			nav, doors, player)
		add_child(v)
		# small side offset, so two people with the same spot do not stand in one point
		var side := Vector3(0.35 * ((i % 3) - 1), 0.0, 0.25 * (i % 2))
		v.global_position = nav.named_point(str(entry["work"])) + side + Vector3(0.0, 0.06, 0.0)
		v.begin_at(str(entry["work"]), float(entry["stay_work"]) + 2.0 + i * 3.5)
		npcs.append(v)
		i += 1
	# every villager can see the others for soft avoidance
	for v2 in npcs:
		v2.others = npcs
	built = true
	npcs_ready.emit()

func villager_named(who: String) -> Villager:
	for v in npcs:
		if v.display_name == who:
			return v
	return null

# Stop or restart every villager (used by tests, or a future "pause" option).
func set_paused(paused: bool) -> void:
	for v in npcs:
		v.set_physics_process(not paused)

# Put every villager back at its work spot with a short fresh wait (start of a new day).
func reset_day() -> void:
	for i in npcs.size():
		var v := npcs[i]
		var spot := nav.named_point(v.work_marker)
		v.global_position = spot + Vector3(0.0, 0.08, 0.0)
		v.velocity = Vector3.ZERO
		v.visible = true
		v.begin_at(v.work_marker, minf(v.stay_at_work, 3.0 + i * 2.5))
		v.set_physics_process(true)

func walking_count() -> int:
	var n := 0
	for v in npcs:
		if v.is_walking:
			n += 1
	return n
