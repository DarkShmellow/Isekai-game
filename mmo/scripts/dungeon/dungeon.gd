class_name Dungeon
extends Dimension
# First dungeon dimension: its own scene (scenes/dungeon/dungeon.tscn) and its own
# environment, fully separate from the island World. When Game enters this scene the
# whole World scene is removed and freed; nothing from the island runs here.
# Placeholder halls only (plain stone floor, walls, ceiling, pillars, torches).
# Dungeon Update (update 14): TWO rooms (entrance hall + slime hall east of it, joined by
# an open side) and the first enemies: three blue slimes in the second room. No bosses,
# rewards, generation or progression exist here.
# Scene layout (suitable for growth):
#   Dungeon (this node, Dimension)   - environment + build
#     Sky/         WorldEnvironment, dim sun, torch lights
#     Structure/   StaticBody3D rooms built from DungeonLayout.ROOMS (boxes + collision)
#     Slimes/      the three BlueSlime enemies (DungeonLayout.SLIME_SPAWNS)
#     Markers/     spawn points (Marker3D "Spawn_<id>"); future rooms add more markers
# To add a room later: add it to DungeonLayout.ROOMS. To add a spawn: DungeonLayout.SPAWNS.

const STONE_FLOOR := Color(0.24, 0.24, 0.30)
const STONE_WALL := Color(0.15, 0.16, 0.21)
const STONE_TRIM := Color(0.31, 0.32, 0.40)
const STONE_DARK := Color(0.10, 0.10, 0.14)
const TORCH_GLOW := Color(1.0, 0.58, 0.24)
const AMBIENT_COLOR := Color(0.22, 0.24, 0.34)

var spawns: Dictionary = {}			# spawn id -> Vector3
var sky_root: Node3D
var structure: StaticBody3D
var markers_root: Node3D
var rooms_built := 0
var torch_lights: Array[OmniLight3D] = []
var slimes_root: Node3D
var slimes: Array[BlueSlime] = []	# the three blue slimes (first dungeon enemies)
var _player: Player = null				# set by Game with bind_player() after the scene loads

func _ready() -> void:
	dimension_id = DungeonLayout.DUNGEON_ID
	kill_y = -25.0
	_build()

func get_spawn_position(spawn_id := "") -> Vector3:
	if spawns.has(spawn_id):
		return spawns[spawn_id] as Vector3
	return DungeonLayout.spawn_position(spawn_id)

func _build() -> void:
	_build_sky()
	markers_root = Node3D.new()
	markers_root.name = "Markers"
	add_child(markers_root)
	structure = StaticBody3D.new()
	structure.name = "Structure"
	structure.collision_layer = 1
	structure.collision_mask = 0
	add_child(structure)
	for room in DungeonLayout.ROOMS:
		_build_room(room)
	_build_spawns()
	_build_slimes()

# Game calls this after loading the dungeon: the slimes now know who to attack.
func bind_player(p_player: Player) -> void:
	_player = p_player
	for s in slimes:
		if is_instance_valid(s):
			s.player = p_player

# ---------- environment (placeholder) ----------

func _build_sky() -> void:
	sky_root = Node3D.new()
	sky_root.name = "Sky"
	add_child(sky_root)
	# Dim directional light so the hall is readable; the torch lights do the rest.
	sun = DirectionalLight3D.new()
	sun.name = "DungeonLight"
	sun.rotation_degrees = Vector3(-62.0, 24.0, 0.0)
	sun.light_color = Color(0.58, 0.64, 0.90)
	sun.light_energy = 0.40
	sun.shadow_enabled = false
	sky_root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.018, 0.030)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT_COLOR
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.05, 0.06, 0.10)
	env.fog_depth_begin = 22.0
	env.fog_depth_end = 70.0
	env.fog_density = 0.7
	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = env
	sky_root.add_child(world_environment)

# ---------- rooms ----------

func _build_room(room: Dictionary) -> void:
	var c: Vector2 = room["center"]
	var sz: Vector2 = room["size"]
	var h: float = float(room["height"])
	var w := sz.x
	var d := sz.y
	var t := DungeonLayout.WALL_THICKNESS
	var ct := DungeonLayout.CEILING_THICKNESS
	# Floor slab: top surface at y = 0, thick enough to stand on solidly.
	VillageUtil.box(structure, Vector3(w + t * 2.0, 0.6, d + t * 2.0), Vector3(c.x, -0.3, c.y), STONE_FLOOR, true)
	# Ceiling slab (visual, keeps the hall closed above).
	VillageUtil.box(structure, Vector3(w + t * 2.0, ct, d + t * 2.0), Vector3(c.x, h + ct * 0.5, c.y), STONE_DARK, false)
	# Stone edge trim around the floor.
	VillageUtil.box(structure, Vector3(w, 0.06, 0.5), Vector3(c.x, 0.03, c.y - d * 0.5 + 0.5), STONE_TRIM, false)
	VillageUtil.box(structure, Vector3(w, 0.06, 0.5), Vector3(c.x, 0.03, c.y + d * 0.5 - 0.5), STONE_TRIM, false)
	# Walls on the listed sides (solid).
	var sides: Array = room["sides"]
	if sides.has("north"):
		VillageUtil.box(structure, Vector3(w + t * 2.0, h, t), Vector3(c.x, h * 0.5, c.y - d * 0.5 - t * 0.5), STONE_WALL, true)
	if sides.has("south"):
		VillageUtil.box(structure, Vector3(w + t * 2.0, h, t), Vector3(c.x, h * 0.5, c.y + d * 0.5 + t * 0.5), STONE_WALL, true)
	if sides.has("east"):
		VillageUtil.box(structure, Vector3(t, h, d), Vector3(c.x + w * 0.5 + t * 0.5, h * 0.5, c.y), STONE_WALL, true)
	if sides.has("west"):
		VillageUtil.box(structure, Vector3(t, h, d), Vector3(c.x - w * 0.5 - t * 0.5, h * 0.5, c.y), STONE_WALL, true)
	# Four corner pillars and two wall torches (placeholder detail, still cheap).
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	for cr in corners:
		var px: float = c.x + cr.x * (w * 0.5 - 1.0)
		var pz: float = c.y + cr.y * (d * 0.5 - 1.0)
		VillageUtil.box(structure, Vector3(1.2, h, 1.2), Vector3(px, h * 0.5, pz), STONE_TRIM, true)
	var mid_z_a: float = c.y - d * 0.5 + t + 0.15
	var mid_z_b: float = c.y + d * 0.5 - t - 0.15
	# Torches only on walls that exist (an open side between two rooms has no wall).
	if sides.has("north"):
		_add_torch(Vector3(c.x - w * 0.25, 3.0, mid_z_a), 1)
	if sides.has("south"):
		_add_torch(Vector3(c.x + w * 0.25, 3.0, mid_z_b), -1)
	if sides.has("east"):
		_add_torch(Vector3(c.x + w * 0.5 - t - 0.15, 3.0, c.y), 1, true)
	if sides.has("west"):
		_add_torch(Vector3(c.x - w * 0.5 + t + 0.15, 3.0, c.y), -1, true)
	# A cold shaft of pale light from the ceiling in the middle of the hall.
	VillageUtil.cyl(structure, 2.2, 0.05, Vector3(c.x, 0.035, c.y), Color(0.46, 0.56, 0.85), false, Vector3.ZERO, -1.0, 0.7, 24)
	rooms_built += 1

func _add_torch(pos: Vector3, side: int, along_x := false) -> void:
	var wall := Vector3(0.35, 0.35, 0.35)
	var bracket := Vector3(0.16, 0.16, 0.5) if not along_x else Vector3(0.5, 0.16, 0.16)
	VillageUtil.box(structure, bracket, pos + Vector3(0.0, -0.1, 0.28 * float(side)) if not along_x else pos + Vector3(0.28 * float(side), -0.1, 0.0), STONE_DARK, false)
	VillageUtil.box(structure, wall, pos, TORCH_GLOW, false, Vector3(0.0, 0.0, 45.0), 3.0)
	var l := OmniLight3D.new()
	l.position = pos + Vector3(0.0, 0.1, 0.25 * float(side)) if not along_x else pos + Vector3(0.25 * float(side), 0.1, 0.0)
	l.light_color = TORCH_GLOW
	l.light_energy = 2.4
	l.omni_range = 15.0
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	sky_root.add_child(l)
	torch_lights.append(l)

# ---------- enemies ----------

func _build_slimes() -> void:
	slimes_root = Node3D.new()
	slimes_root.name = "Slimes"
	add_child(slimes_root)
	slimes.clear()
	for i in DungeonLayout.SLIME_SPAWNS.size():
		var p: Vector3 = DungeonLayout.SLIME_SPAWNS[i]
		var s := BlueSlime.new()
		s.name = "Slime_%d" % (i + 1)
		s.position = p
		s.set_index(i)
		slimes_root.add_child(s)
		slimes.append(s)
	if _player != null:
		bind_player(_player)

# ---------- spawn markers ----------

func _build_spawns() -> void:
	spawns.clear()
	for id in DungeonLayout.SPAWNS.keys():
		var p: Vector3 = DungeonLayout.spawn_position(str(id))
		var m := Marker3D.new()
		m.name = "Spawn_" + str(id)
		m.position = p
		markers_root.add_child(m)
		spawns[str(id)] = p
