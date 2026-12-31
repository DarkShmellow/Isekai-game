class_name WorldEditor
extends Control
# In-game World Editor (Developer Mode). Works on the live island world: the same
# World, Terrain, City, CityBuilding, VegetationSystem, EnvironmentObjectSystem and
# VillageFurniture systems the game uses. Nothing is copied into a test scene.
#
# What it can do:
#   - Build: place new buildings (CityBuilding styles: house, shop, inn, workshop,
#     guardhouse, estate), props (barrel, bench, cart, well, fence, market stall),
#     furniture (table, bed, cabinet, shelf, lantern, rug, hearth, anvil, wardrobe,
#     crate), trees (broadleaf, pine, ancient) and rocks (boulder, flat stone).
#   - Terrain: raise, lower or level the ground at a tapped point. The terrain height
#     grid and the touched chunk mesh + collision are rebuilt in the live world.
#   - Select: tap any existing object or structure (including the city buildings,
#     village houses, island trees and rocks).
#   - Modify: move the selection to a tapped ground point, rotate it, resize it,
#     recolor it, or delete it.
#   - Buildings: change width, depth, floors, style, wall colour and roof colour; the
#     building is rebuilt in place with the same transform (CityBuilding.configure).
#   - Individual building parts: pick a part of the selected building, cycle parts,
#     then move / rotate / resize / recolor / delete that single part.
# Touch and mouse are handled by hand (same style as SettingsMenu), so it works on
# Android touch screens and on PC.

signal active_changed(active: bool)

const MOUSE_ID := 100000
const TERRAIN_RADIUS := 12.0
const TERRAIN_AMOUNT := 2.0

const TAB_ORDER: Array[String] = ["BUILD", "PROPS", "FURN", "VEG", "LAND"]
const TAB_LABELS := {"BUILD": "BUILD", "PROPS": "PROPS", "FURN": "FURN", "VEG": "PLANTS", "LAND": "TERRAIN"}
const PALETTE := {
	"BUILD": [
		{"id": "bld_house", "label": "House", "type": "building", "style": 0},
		{"id": "bld_shop", "label": "Shop", "type": "building", "style": 2},
		{"id": "bld_inn", "label": "Inn", "type": "building", "style": 3},
		{"id": "bld_workshop", "label": "Workshop", "type": "building", "style": 4},
		{"id": "bld_guard", "label": "Guardhouse", "type": "building", "style": 5},
		{"id": "bld_estate", "label": "Estate", "type": "building", "style": 1},
	],
	"PROPS": [
		{"id": "prop_barrel", "label": "Barrel", "type": "prop", "scene": "res://scenes/village/barrel.tscn"},
		{"id": "prop_bench", "label": "Bench", "type": "prop", "scene": "res://scenes/village/bench.tscn"},
		{"id": "prop_cart", "label": "Cart", "type": "prop", "scene": "res://scenes/village/cart.tscn"},
		{"id": "prop_well", "label": "Well", "type": "prop", "scene": "res://scenes/village/well.tscn"},
		{"id": "prop_fence", "label": "Fence", "type": "prop", "scene": "res://scenes/village/fence.tscn"},
		{"id": "prop_stall", "label": "Market Stall", "type": "prop", "scene": "res://scenes/village/market_stall.tscn"},
	],
	"FURN": [
		{"id": "furn_table", "label": "Table", "type": "furniture", "kind": "table"},
		{"id": "furn_bed", "label": "Bed", "type": "furniture", "kind": "bed"},
		{"id": "furn_cabinet", "label": "Cabinet", "type": "furniture", "kind": "cabinet"},
		{"id": "furn_chair", "label": "Chair", "type": "furniture", "kind": "chair"},
		{"id": "furn_shelf", "label": "Shelf", "type": "furniture", "kind": "shelf"},
		{"id": "furn_lantern", "label": "Lantern", "type": "furniture", "kind": "lantern"},
		{"id": "furn_rug", "label": "Rug", "type": "furniture", "kind": "rug"},
		{"id": "furn_hearth", "label": "Hearth", "type": "furniture", "kind": "hearth"},
		{"id": "furn_anvil", "label": "Anvil", "type": "furniture", "kind": "anvil"},
		{"id": "furn_wardrobe", "label": "Wardrobe", "type": "furniture", "kind": "wardrobe"},
	],
	"VEG": [
		{"id": "veg_tree", "label": "Tree", "type": "tree", "variant": 0},
		{"id": "veg_pine", "label": "Pine", "type": "tree", "variant": 1},
		{"id": "veg_ancient", "label": "Ancient Tree", "type": "tree", "variant": 2},
		{"id": "veg_boulder", "label": "Boulder", "type": "rock", "model": 0},
		{"id": "veg_stone", "label": "Flat Stone", "type": "rock", "model": 3},
	],
	"LAND": [
		{"id": "land_raise", "label": "Raise", "type": "land", "land": "raise"},
		{"id": "land_lower", "label": "Lower", "type": "land", "land": "lower"},
		{"id": "land_level", "label": "Level", "type": "land", "land": "level"},
	],
}
# Colours for the COLOR button (cycled in order).
const EDIT_COLORS: Array[Color] = [
	Color(0.92, 0.30, 0.28), Color(0.95, 0.78, 0.30), Color(0.32, 0.62, 0.90), Color(0.35, 0.78, 0.45),
	Color(0.80, 0.52, 0.86), Color(0.94, 0.90, 0.82), Color(0.42, 0.30, 0.20), Color(0.56, 0.56, 0.60),
]
const FURNITURE_Y := {"lantern": 2.2, "shelf": 1.4}
const ACTION_LABELS := {
	"select": "SELECT", "move": "MOVE", "rot_minus": "ROT -15", "rot_plus": "ROT +15",
	"size_minus": "SIZE -", "size_plus": "SIZE +", "color": "COLOR", "delete": "DELETE",
	"part_back": "BACK TO BUILDING",
}

var world: World
var player: Node3D
var camera: Camera3D
var built := false
var active := false

var tab := "BUILD"
var place_id := ""
var move_mode := false
var selected: Node3D
var sel_building: CityBuilding			# selected CityBuilding (selected itself or owner of the part)
var sel_component: Node3D				# selected single part of sel_building (null = whole building)
var sel_component_index := -1
var editor_root: Node3D				# node under World that holds everything placed by the editor
var placed: Array[Node3D] = []
var counter := 0
var status_message := ""

var _pointer := -1
var _last_handled := false
var _hover := ""
var _buttons: Array = []				# [{id, label, rect, on}]
var _button_map: Dictionary = {}		# id -> Rect2
var _sb_panel: StyleBoxFlat
var _sb_btn: StyleBoxFlat
var _sb_btn_on: StyleBoxFlat
var _sb_top: StyleBoxFlat

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_styles()

func _build_styles() -> void:
	if _sb_panel != null:
		return
	_sb_panel = StyleBoxFlat.new()
	_sb_panel.bg_color = Color(0.11, 0.10, 0.09, 0.94)
	_sb_panel.border_color = Color(0.93, 0.78, 0.45, 0.9)
	_sb_panel.set_border_width_all(3)
	_sb_panel.set_corner_radius_all(16)
	_sb_btn = StyleBoxFlat.new()
	_sb_btn.bg_color = Color(1, 1, 1, 0.14)
	_sb_btn.border_color = Color(1, 1, 1, 0.5)
	_sb_btn.set_border_width_all(2)
	_sb_btn.set_corner_radius_all(10)
	_sb_btn_on = StyleBoxFlat.new()
	_sb_btn_on.bg_color = Color(0.95, 0.78, 0.36, 0.88)
	_sb_btn_on.border_color = Color(1, 0.95, 0.75, 0.95)
	_sb_btn_on.set_border_width_all(2)
	_sb_btn_on.set_corner_radius_all(10)
	_sb_top = StyleBoxFlat.new()
	_sb_top.bg_color = Color(0.09, 0.08, 0.07, 0.94)
	_sb_top.border_color = Color(0.93, 0.78, 0.45, 0.8)
	_sb_top.border_width_bottom = 2
	_sb_top.border_width_top = 0
	_sb_top.border_width_left = 0
	_sb_top.border_width_right = 0

# Connect the editor to the game world, the player and the camera.
func setup(p_world: World, p_player: Node3D, p_camera: Camera3D) -> void:
	_build_styles()
	world = p_world
	player = p_player
	camera = p_camera
	built = true
	visible = false
	queue_redraw()

# A dimension transition happened. The editor only edits the island World.
func bind_dimension(dim: Dimension, p_camera: Camera3D) -> void:
	if active:
		exit_editor()
	world = dim as World if dim is World else null
	camera = p_camera
	editor_root = null
	placed.clear()
	selected = null
	sel_building = null
	_clear_component()
	place_id = ""
	move_mode = false
	pointer_reset()
	queue_redraw()

func _touch_device() -> bool:
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")

# ---------- entering and leaving Developer Mode / World Editor ----------

func enter_editor() -> bool:
	if active:
		return true
	if not built or world == null or not is_instance_valid(world):
		return false
	active = true
	visible = true
	pointer_reset()
	place_id = ""
	move_mode = false
	_ensure_editor_root()
	status_message = "Tap an object to select it, or pick something to place on the right."
	queue_redraw()
	active_changed.emit(true)
	return true

func exit_editor() -> void:
	if not active:
		return
	active = false
	visible = false
	pointer_reset()
	place_id = ""
	move_mode = false
	_deselect_all()
	status_message = ""
	queue_redraw()
	active_changed.emit(false)

func toggle() -> void:
	if active:
		exit_editor()
	else:
		enter_editor()

func pointer_reset() -> void:
	_pointer = -1
	_last_handled = false

# ---------- editor objects and selection ----------

func _ensure_editor_root() -> Node3D:
	if editor_root != null and is_instance_valid(editor_root) and editor_root.is_inside_tree():
		return editor_root
	editor_root = Node3D.new()
	editor_root.name = "EditorObjects"
	if world != null and is_instance_valid(world):
		world.add_child(editor_root)
	placed.clear()
	return editor_root

func _ground_y(x: float, z: float) -> float:
	if world != null and is_instance_valid(world) and world.terrain != null:
		return world.ground_height(x, z)
	return 0.0

func find_building_ancestor(node: Node) -> CityBuilding:
	var n: Node = node
	while n != null:
		if n is CityBuilding:
			return n as CityBuilding
		n = n.get_parent()
	return null

func _resolve_selectable(col: Node) -> Node3D:
	if col == null or col is TerrainChunk:
		return null
	if col is CityBuilding:
		return col as CityBuilding
	var b := find_building_ancestor(col)
	if b != null:
		return b
	if col is TreeObject or col is RockObject:
		return col as Node3D
	var n: Node = col
	var root_node := get_tree().root if is_inside_tree() else null
	while n != null and n != root_node and n != self:
		if n is Node3D and (n.is_in_group("editor_object") or placed.has(n)):
			return n as Node3D
		n = n.get_parent()
	if col is Node3D and not (col is Player):
		return col as Node3D
	return null

# Select an object or structure (a building, a tree, a rock, a prop, a placed item).
# Selecting any part inside a CityBuilding selects the whole building.
func select_node(node: Node3D) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var pick := _resolve_selectable(node)
	if pick == null:
		return false
	selected = pick
	sel_building = find_building_ancestor(pick)
	_clear_component()
	place_id = ""
	move_mode = false
	queue_redraw()
	return true

func deselect() -> void:
	_deselect_all()
	queue_redraw()

func _deselect_all() -> void:
	selected = null
	sel_building = null
	_clear_component()
	move_mode = false

func _clear_component() -> void:
	sel_component = null
	sel_component_index = -1

func _transform_target() -> Node3D:
	if sel_component != null and is_instance_valid(sel_component):
		return sel_component
	if selected != null and is_instance_valid(selected):
		return selected
	return null

# All direct parts of a building that can be edited one by one (meshes, door,
# windows, furniture pivots, sign ...; collision shapes are skipped).
func building_components(b: Node3D) -> Array:
	var out: Array = []
	if b == null or not is_instance_valid(b):
		return out
	for ch in b.get_children():
		if ch is Node3D and not (ch is CollisionShape3D):
			out.append(ch)
	return out

func select_component_index(i: int) -> bool:
	if sel_building == null or not is_instance_valid(sel_building):
		return false
	var comps := building_components(sel_building)
	if comps.is_empty():
		return false
	sel_component_index = posmod(i, comps.size())
	sel_component = comps[sel_component_index] as Node3D
	move_mode = false
	place_id = ""
	queue_redraw()
	return true

func component_next(dir: int) -> bool:
	if sel_building == null:
		return false
	if sel_component == null:
		return select_component_index(0)
	return select_component_index(sel_component_index + dir)

# Leave part editing: the whole building stays selected.
func component_back() -> void:
	if sel_building != null and is_instance_valid(sel_building):
		selected = sel_building
	_clear_component()
	move_mode = false
	queue_redraw()

# ---------- placing: buildings, props, furniture, plants, rocks, terrain ----------

func palette_items(tab_name: String) -> Array:
	return PALETTE.get(tab_name, [])

func item_info(item_id: String) -> Dictionary:
	for key in TAB_ORDER:
		for it in PALETTE[key]:
			if str((it as Dictionary)["id"]) == item_id:
				return it as Dictionary
	return {}

# Place the item of the current palette button at a world position (ground height is
# applied). Returns the new node, or null for terrain tools / unknown items.
func place_item(item_id: String, pos: Vector3) -> Node3D:
	var info := item_info(item_id)
	if info.is_empty():
		return null
	var gpos := Vector3(pos.x, _ground_y(pos.x, pos.z), pos.z)
	match str(info.get("type", "")):
		"building":
			return place_building(int(info["style"]), gpos)
		"prop":
			return place_prop(str(info["scene"]), gpos)
		"furniture":
			return place_furniture(str(info["kind"]), gpos)
		"tree":
			return place_tree(int(info["variant"]), gpos)
		"rock":
			return place_rock(int(info["model"]), gpos)
		"land":
			terrain_tool(str(info["land"]), gpos)
	return null

func _building_label(style: int) -> String:
	for key in PALETTE["BUILD"]:
		if int((key as Dictionary).get("style", -1)) == style:
			return str((key as Dictionary)["label"])
	return "Building"

# Add a new reusable CityBuilding (same class the city uses) to the live world.
func place_building(style: int, pos: Vector3) -> CityBuilding:
	counter += 1
	var gpos := Vector3(pos.x, _ground_y(pos.x, pos.z), pos.z)
	var label := _building_label(style)
	var spec := {
		"id": "editor_building_%d" % counter, "district": "editor", "name": label,
		"width": 8.0, "depth": 6.5, "floors": 1, "style": style,
		"wall": counter % CityLayout.WALL_COLORS.size(), "roof": counter % CityLayout.ROOF_COLORS.size(),
		"chimney": style == 0 or style == 3, "interior": true,
	}
	var b := CityBuilding.new()
	b.configure(spec)
	b.name = "EditorBuilding_%s_%d" % [label, counter]
	b.position = gpos
	b.set_meta("editor_spec", spec.duplicate(true))
	_ensure_editor_root().add_child(b)
	b.add_to_group("editor_object")
	placed.append(b)
	return b

func place_prop(scene_path: String, pos: Vector3) -> Node3D:
	var ps := load(scene_path) as PackedScene
	if ps == null:
		return null
	counter += 1
	var n := ps.instantiate() as Node3D
	if n == null:
		return null
	n.name = "EditorProp_%d" % counter
	n.position = Vector3(pos.x, _ground_y(pos.x, pos.z), pos.z)
	_ensure_editor_root().add_child(n)
	n.add_to_group("editor_object")
	placed.append(n)
	return n

# Furniture made with the shared VillageFurniture builders, inside a StaticBody3D so
# its colliders work.
func place_furniture(kind: String, pos: Vector3) -> Node3D:
	counter += 1
	var root := StaticBody3D.new()
	root.name = "EditorFurniture_%s_%d" % [kind.capitalize(), counter]
	var y_off := float(FURNITURE_Y.get(kind, 0.0))
	root.position = Vector3(pos.x, _ground_y(pos.x, pos.z) + y_off, pos.z)
	_ensure_editor_root().add_child(root)
	var ok := true
	match kind:
		"table":
			VillageFurniture.table(root, Vector3.ZERO, 0.0, 2, 0, "Table")
		"bed":
			VillageFurniture.bed(root, Vector3.ZERO, 0.0)
		"cabinet":
			VillageFurniture.cabinet(root, Vector3.ZERO, 0.0)
		"chair":
			VillageFurniture.chair(root, Vector3.ZERO, 0.0)
		"shelf":
			VillageFurniture.shelf(root, Vector3.ZERO, 0.0, 0, "Shelf")
		"lantern":
			VillageFurniture.lantern(root, Vector3.ZERO, 0.0)
		"rug":
			VillageFurniture.rug(root, Vector3.ZERO, 0.0, VillageFurniture.RUG_RED)
		"hearth":
			VillageFurniture.hearth(root, Vector3.ZERO, 0.0)
		"anvil":
			VillageFurniture.anvil(root, Vector3.ZERO, 0.0)
		"wardrobe":
			VillageFurniture.wardrobe(root, Vector3.ZERO, 0.0)
		_:
			ok = false
	if not ok:
		root.queue_free()
		return null
	root.add_to_group("editor_object")
	placed.append(root)
	return root

func place_tree(variant: int, pos: Vector3, model_index: int = -1) -> TreeObject:
	var ps := load("res://scenes/vegetation/tree.tscn") as PackedScene
	if ps == null:
		return null
	counter += 1
	var tree := ps.instantiate() as TreeObject
	if tree == null:
		return null
	tree.name = "EditorTree_%d" % counter
	tree.variant = clampi(variant, 0, 2)
	var mi := model_index
	if mi < 0:
		mi = tree.variant * 5 + (counter % 5)
	tree.model_index = clampi(mi, 0, TreeObject.MODELS.size() - 1)
	tree.size_scale = 1.1
	tree.tint_index = counter % TreeObject.TINTS.size()
	tree.position = Vector3(pos.x, _ground_y(pos.x, pos.z), pos.z)
	tree.rotation.y = float((counter * 47) % 360) * 0.01
	_ensure_editor_root().add_child(tree)
	tree.add_to_group("editor_object")
	placed.append(tree)
	return tree

func place_rock(model_index: int, pos: Vector3) -> RockObject:
	var ps := load("res://scenes/vegetation/rock.tscn") as PackedScene
	if ps == null:
		return null
	counter += 1
	var rock := ps.instantiate() as RockObject
	if rock == null:
		return null
	rock.name = "EditorRock_%d" % counter
	rock.model_index = clampi(model_index, 0, RockObject.MODELS.size() - 1)
	rock.size_scale = 1.2
	rock.tint_index = counter % RockObject.TINTS.size()
	rock.position = Vector3(pos.x, _ground_y(pos.x, pos.z), pos.z)
	rock.rotation.y = float((counter * 73) % 360) * 0.01
	_ensure_editor_root().add_child(rock)
	rock.add_to_group("editor_object")
	placed.append(rock)
	return rock

# Terrain tool: "raise", "lower" or "level" the ground at a point. Rebuilds the live
# chunk mesh + collision. Returns the number of changed height-grid points.
func terrain_tool(mode: String, pos: Vector3, amount: float = TERRAIN_AMOUNT) -> int:
	if world == null or not is_instance_valid(world) or world.terrain == null:
		return 0
	var t := world.terrain
	match mode:
		"raise":
			return t.edit_height(pos.x, pos.z, amount, TERRAIN_RADIUS)
		"lower":
			return t.edit_height(pos.x, pos.z, -amount, TERRAIN_RADIUS)
		"level":
			return t.edit_height(pos.x, pos.z, 0.0, TERRAIN_RADIUS, t.height_at(pos.x, pos.z))
	return 0

# ---------- modify, transform and delete ----------

func move_selected_to(pos: Vector3) -> bool:
	if sel_component != null and is_instance_valid(sel_component) and sel_building != null and is_instance_valid(sel_building):
		var local := sel_building.to_local(pos)
		sel_component.position = Vector3(local.x, sel_component.position.y, local.z)
		status_message = "Moved part %s." % sel_component.name
		queue_redraw()
		return true
	if selected == null or not is_instance_valid(selected):
		return false
	selected.global_position = Vector3(pos.x, _ground_y(pos.x, pos.z), pos.z)
	status_message = "Moved %s to %.1f, %.1f." % [selected.name, pos.x, pos.z]
	queue_redraw()
	return true

func rotate_selected(deg: float) -> bool:
	var target := _transform_target()
	if target == null:
		return false
	target.rotation.y += deg_to_rad(deg)
	status_message = "Rotated %s by %+.0f degrees." % [target.name, deg]
	queue_redraw()
	return true

func scale_selected(factor: float) -> bool:
	var target := _transform_target()
	if target == null:
		return false
	var s := target.scale
	target.scale = Vector3(
		clampf(s.x * factor, 0.1, 10.0), clampf(s.y * factor, 0.1, 10.0), clampf(s.z * factor, 0.1, 10.0))
	status_message = "Resized %s (x%.2f)." % [target.name, target.scale.x]
	queue_redraw()
	return true

func _collect_meshes(n: Node, out: Array) -> void:
	for ch in n.get_children():
		if ch is MeshInstance3D:
			out.append(ch)
		if ch.get_child_count() > 0:
			_collect_meshes(ch, out)

# Recolor the selected object (or the selected part): every mesh under it gets one
# shared material of that colour.
func modify_selected_color(color: Color) -> bool:
	var target := _transform_target()
	if target == null:
		return false
	var meshes: Array = []
	if target is MeshInstance3D:
		meshes.append(target)
	else:
		_collect_meshes(target, meshes)
	if meshes.is_empty():
		return false
	var mat := VillageUtil.mat(color)
	for m in meshes:
		(m as MeshInstance3D).material_override = mat
	status_message = "Recolored %s." % target.name
	queue_redraw()
	return true

# Cycle the COLOR button through EDIT_COLORS.
func cycle_selected_color() -> bool:
	var target := _transform_target()
	if target == null:
		return false
	var i := (int(target.get_meta("editor_color_i", -1)) + 1) % EDIT_COLORS.size()
	target.set_meta("editor_color_i", i)
	return modify_selected_color(EDIT_COLORS[i])

# Delete the selected object or structure (works for placed items AND existing world
# objects: city buildings, island trees, rocks, village props).
func delete_selected() -> bool:
	if sel_component != null and is_instance_valid(sel_component):
		var cname := str(sel_component.name)
		var parent := sel_component.get_parent()
		if parent != null:
			parent.remove_child(sel_component)
		sel_component.queue_free()
		_clear_component()
		status_message = "Deleted part %s." % cname
		queue_redraw()
		return true
	if selected == null or not is_instance_valid(selected):
		return false
	var n := selected
	var nname := str(n.name)
	selected = null
	sel_building = null
	_clear_component()
	placed.erase(n)
	if n is TreeObject and world != null and is_instance_valid(world) and world.vegetation != null:
		world.vegetation.remove_tree(n as TreeObject)
	elif n is RockObject and world != null and is_instance_valid(world) and world.env_objects != null:
		world.env_objects.remove_rock(n as RockObject)
	else:
		var cb := n as CityBuilding
		if cb != null and world != null and is_instance_valid(world) and world.city != null:
			var ci := world.city.buildings.find(cb)
			if ci >= 0:
				world.city.buildings.remove_at(ci)
			if world.city.buildings_by_id.get(cb.building_id) == cb:
				world.city.buildings_by_id.erase(cb.building_id)
		if is_instance_valid(n) and n.get_parent() != null:
			n.get_parent().remove_child(n)
		if is_instance_valid(n):
			n.queue_free()
	status_message = "Deleted %s." % nname
	move_mode = false
	queue_redraw()
	return true

# ---------- building editing ----------

func _color_index(col: Color, arr: Array) -> int:
	var best := 0
	var best_d := INF
	for i in arr.size():
		var c: Color = arr[i]
		var d := pow(c.r - col.r, 2.0) + pow(c.g - col.g, 2.0) + pow(c.b - col.b, 2.0)
		if d < best_d:
			best_d = d
			best = i
	return best

func _building_spec(b: CityBuilding) -> Dictionary:
	if b.has_meta("editor_spec"):
		var m = b.get_meta("editor_spec")
		if m is Dictionary:
			return (m as Dictionary).duplicate(true)
	return {
		"id": b.building_id, "district": b.district, "name": b.display_name,
		"width": b.width, "depth": b.depth, "floors": b.floors, "style": b.style,
		"wall": _color_index(b.wall_color, CityLayout.WALL_COLORS),
		"roof": _color_index(b.roof_color, CityLayout.ROOF_COLORS),
		"chimney": b.with_chimney, "interior": b.has_interior,
	}

# Change one building setting: width / depth (+/- metres), floors (+/- 1), style,
# wall or roof colour (next / previous index). The building is rebuilt in place with
# configure() and keeps its position, rotation and scale.
func building_adjust(key: String, delta: float) -> bool:
	if sel_building == null or not is_instance_valid(sel_building):
		return false
	var spec := _building_spec(sel_building)
	match key:
		"width":
			spec["width"] = clampf(float(spec.get("width", 8.0)) + delta, 4.0, 24.0)
		"depth":
			spec["depth"] = clampf(float(spec.get("depth", 6.5)) + delta, 4.0, 20.0)
		"floors":
			spec["floors"] = clampi(int(spec.get("floors", 1)) + int(delta), 1, 3)
		"style":
			spec["style"] = posmod(int(spec.get("style", 0)) + int(delta), 6)
		"wall":
			spec["wall"] = posmod(int(spec.get("wall", 0)) + int(delta), CityLayout.WALL_COLORS.size())
		"roof":
			spec["roof"] = posmod(int(spec.get("roof", 0)) + int(delta), CityLayout.ROOF_COLORS.size())
		_:
			return false
	var nb := rebuild_building(spec)
	if nb == null:
		return false
	status_message = "Building: %.1f x %.1f m, %d floor(s), style %d." % [nb.width, nb.depth, nb.floors, nb.style]
	return true

# Rebuild the selected building with a new spec, keeping its place in the world (and
# in city.buildings for city buildings). Only this one building is touched.
func rebuild_building(spec: Dictionary) -> CityBuilding:
	var old := sel_building
	if old == null or not is_instance_valid(old):
		return null
	var parent := old.get_parent()
	if parent == null:
		return null
	var old_index := old.get_index()
	var old_pos := old.position
	var old_rot := old.rotation
	var old_scale := old.scale
	var old_name := old.name
	var in_city := world != null and is_instance_valid(world) and world.city != null and world.city.buildings.has(old)
	var city_idx := world.city.buildings.find(old) if in_city else -1
	var was_placed := placed.has(old)
	var new_b := CityBuilding.new()
	new_b.configure(spec)
	new_b.name = old_name
	new_b.position = old_pos
	new_b.rotation = old_rot
	new_b.scale = old_scale
	new_b.set_meta("editor_spec", spec.duplicate(true))
	parent.remove_child(old)
	old.queue_free()
	parent.add_child(new_b)
	parent.move_child(new_b, mini(old_index, parent.get_child_count() - 1))
	if was_placed:
		var pi := placed.find(old)
		if pi >= 0:
			placed[pi] = new_b
		else:
			placed.append(new_b)
		new_b.add_to_group("editor_object")
	if in_city:
		world.city.buildings[city_idx] = new_b
		world.city.buildings_by_id[new_b.building_id] = new_b
	selected = new_b
	sel_building = new_b
	_clear_component()
	move_mode = false
	place_id = ""
	queue_redraw()
	return new_b

# ---------- world tapping (raycast) ----------

func _camera() -> Camera3D:
	if camera != null and is_instance_valid(camera):
		return camera
	if is_inside_tree():
		return get_viewport().get_camera_3d()
	return null

func raycast_from_screen(screen_pos: Vector2) -> Dictionary:
	var cam := _camera()
	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		return {}
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var world3d := cam.get_world_3d()
	if world3d == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 900.0, 1)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	return world3d.direct_space_state.intersect_ray(q)

func _handle_world_tap(pos: Vector2) -> void:
	var hit := raycast_from_screen(pos)
	if hit.is_empty():
		status_message = "Nothing there. Tap the ground or an object."
		queue_redraw()
		return
	var hp: Vector3 = hit.get("position", Vector3.ZERO)
	if place_id != "":
		var info := item_info(place_id)
		if str(info.get("type", "")) == "land":
			var n := terrain_tool(str(info["land"]), hp)
			status_message = "Terrain %s: %d height points changed." % [str(info["land"]), n]
			queue_redraw()
			return
		var node := place_item(place_id, hp)
		if node != null:
			selected = node
			sel_building = find_building_ancestor(node)
			_clear_component()
			status_message = "Placed %s. Tap the ground to place another, or SELECT." % str(node.name)
		else:
			status_message = "Could not place that item."
		queue_redraw()
		return
	if move_mode and _transform_target() != null:
		move_selected_to(hp)
		move_mode = false
		queue_redraw()
		return
	var col = hit.get("collider")
	var pick: Node3D = null
	if col is Node:
		pick = _resolve_selectable(col as Node)
	if pick != null:
		select_node(pick)
		status_message = "Selected %s." % str(pick.name)
	else:
		_deselect_all()
		status_message = "Nothing to select there."
	queue_redraw()

# ---------- layout (canvas pixels, worked out from the control size) ----------

func exit_rect() -> Rect2:
	return Rect2(size.x - 236.0, 6.0, 224.0, 48.0)

func panel_rect() -> Rect2:
	return Rect2(size.x - 308.0, 68.0, 296.0, maxf(360.0, size.y - 80.0))

func tab_rect(i: int) -> Rect2:
	var p := panel_rect()
	var n := TAB_ORDER.size()
	var gap := 4.0
	var w := (p.size.x - 16.0 - gap * float(n - 1)) / float(n)
	return Rect2(p.position.x + 8.0 + float(i) * (w + gap), p.position.y + 40.0, w, 42.0)

func palette_rect(i: int) -> Rect2:
	var p := panel_rect()
	var col := i % 2
	var row := i / 2
	var w := (p.size.x - 16.0 - 8.0) * 0.5
	return Rect2(p.position.x + 8.0 + float(col) * (w + 8.0), p.position.y + 92.0 + float(row) * 56.0, w, 48.0)

func _row_rects(count: int, y: float) -> Array:
	var gap := 6.0
	var total_w := maxf(320.0, size.x - 16.0 - 324.0)
	var w := (total_w - gap * float(maxi(count, 1) - 1)) / float(maxi(count, 1))
	var out: Array = []
	for i in count:
		out.append(Rect2(16.0 + float(i) * (w + gap), y, w, 48.0))
	return out

func action_row_rects(count: int) -> Array:
	return _row_rects(count, size.y - 60.0)

func building_row_rects(count: int) -> Array:
	return _row_rects(count, size.y - 116.0)

func _add_btn(id: String, label: String, rect: Rect2, on: bool) -> void:
	_buttons.append({"id": id, "label": label, "rect": rect, "on": on})
	_button_map[id] = rect

func _rebuild_buttons() -> void:
	_buttons.clear()
	_button_map.clear()
	_add_btn("exit", "EXIT DEV MODE", exit_rect(), false)
	for i in TAB_ORDER.size():
		var key := TAB_ORDER[i]
		_add_btn("tab_" + key, str(TAB_LABELS[key]), tab_rect(i), tab == key)
	var items := palette_items(tab)
	for i in items.size():
		var it: Dictionary = items[i]
		var iid := str(it["id"])
		_add_btn("pal_" + iid, str(it["label"]), palette_rect(i), place_id == iid)
	var has_sel := (selected != null and is_instance_valid(selected)) or (sel_component != null and is_instance_valid(sel_component))
	if sel_component != null and is_instance_valid(sel_component):
		var rb := building_row_rects(2)
		_add_btn("part_prev", "PART <", rb[0], false)
		_add_btn("part_next", "PART >", rb[1], false)
	elif sel_building != null and is_instance_valid(sel_building):
		var defs := [
			["b_width_m", "WIDTH -"], ["b_width_p", "WIDTH +"],
			["b_depth_m", "DEPTH -"], ["b_depth_p", "DEPTH +"],
			["b_floors_m", "FLOOR -"], ["b_floors_p", "FLOOR +"],
			["b_style", "STYLE"], ["b_wall", "WALL"], ["b_roof", "ROOF"],
			["part_pick", "EDIT PART"],
		]
		var rb2 := building_row_rects(defs.size())
		for i in defs.size():
			_add_btn(str(defs[i][0]), str(defs[i][1]), rb2[i], false)
	var ids: Array = ["select"]
	if sel_component != null and is_instance_valid(sel_component):
		ids.append_array(["part_back", "move", "rot_minus", "rot_plus", "size_minus", "size_plus", "color", "delete"])
	elif has_sel:
		ids.append_array(["move", "rot_minus", "rot_plus", "size_minus", "size_plus", "color", "delete"])
	var row := action_row_rects(ids.size())
	for i in ids.size():
		var bid := str(ids[i])
		var lab := str(ACTION_LABELS.get(bid, bid))
		var on := (bid == "select" and place_id == "" and not move_mode) or (bid == "move" and move_mode)
		_add_btn(bid, lab, row[i], on)

func button_rect(id: String) -> Rect2:
	_rebuild_buttons()
	return _button_map.get(id, Rect2())

# ---------- input: touch and mouse handled the same way ----------

func _input(event: InputEvent) -> void:
	if not built or not active or not visible or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_pointer_down(t.index, t.position)
		else:
			_pointer_up(t.index, t.position)
		if _last_handled and get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pointer_down(MOUSE_ID, mb.position)
			else:
				_pointer_up(MOUSE_ID, mb.position)
			if _last_handled and get_viewport() != null:
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		_update_hover((event as InputEventMouseMotion).position)

func _in_world_area(pos: Vector2) -> bool:
	if pos.y <= 60.0:
		return false
	if panel_rect().has_point(pos):
		return false
	if pos.y >= size.y - 128.0:
		return false
	return true

func _pointer_down(index: int, pos: Vector2) -> void:
	if not active:
		return
	# The Developer Mode button (on top of this overlay) handles its own taps.
	if DeveloperHud.BTN_RECT.has_point(pos):
		_last_handled = false
		return
	if _pointer >= 0:
		_last_handled = true
		return
	_pointer = index
	_last_handled = true
	_rebuild_buttons()
	for b in _buttons:
		if (b["rect"] as Rect2).has_point(pos):
			_on_button(str(b["id"]))
			return
	if _in_world_area(pos):
		_handle_world_tap(pos)

func _pointer_up(index: int, pos: Vector2) -> void:
	_last_handled = active and not DeveloperHud.BTN_RECT.has_point(pos)
	if index == _pointer:
		_pointer = -1

func _update_hover(pos: Vector2) -> void:
	var h := ""
	if DeveloperHud.BTN_RECT.has_point(pos):
		h = ""
	else:
		_rebuild_buttons()
		for b in _buttons:
			if (b["rect"] as Rect2).has_point(pos):
				h = str(b["id"])
				break
	if h != _hover:
		_hover = h
		queue_redraw()

func _on_button(id: String) -> void:
	if id == "exit":
		exit_editor()
		return
	if id == "select":
		place_id = ""
		move_mode = false
		status_message = "Selection mode. Tap an object, or pick something to place on the right."
	elif id.begins_with("tab_"):
		tab = id.substr(4)
		place_id = ""
		move_mode = false
	elif id.begins_with("pal_"):
		var iid := id.substr(4)
		var info := item_info(iid)
		place_id = iid
		move_mode = false
		if str(info.get("type", "")) == "land":
			status_message = "Terrain tool: %s. Tap the ground." % str(info.get("label", ""))
		else:
			status_message = "Tap the ground to place %s." % str(info.get("label", ""))
	elif id == "move":
		if _transform_target() != null:
			place_id = ""
			move_mode = true
			status_message = "Move mode: tap the ground where it should go."
	elif id == "rot_minus":
		rotate_selected(-15.0)
	elif id == "rot_plus":
		rotate_selected(15.0)
	elif id == "size_minus":
		scale_selected(0.9)
	elif id == "size_plus":
		scale_selected(1.1)
	elif id == "color":
		cycle_selected_color()
	elif id == "delete":
		delete_selected()
	elif id == "part_pick":
		if select_component_index(0):
			status_message = "Editing one part. Use PART < / PART > to pick, or BACK TO BUILDING."
	elif id == "part_prev":
		component_next(-1)
	elif id == "part_next":
		component_next(1)
	elif id == "part_back":
		component_back()
		status_message = "Editing the whole building."
	elif id == "b_width_m":
		building_adjust("width", -2.0)
	elif id == "b_width_p":
		building_adjust("width", 2.0)
	elif id == "b_depth_m":
		building_adjust("depth", -1.0)
	elif id == "b_depth_p":
		building_adjust("depth", 1.0)
	elif id == "b_floors_m":
		building_adjust("floors", -1.0)
	elif id == "b_floors_p":
		building_adjust("floors", 1.0)
	elif id == "b_style":
		building_adjust("style", 1.0)
	elif id == "b_wall":
		building_adjust("wall", 1.0)
	elif id == "b_roof":
		building_adjust("roof", 1.0)
	_rebuild_buttons()
	queue_redraw()

# ---------- drawing ----------

func _fit_font(font: Font, text: String, max_w: float, base_size: int, min_size: int = 10) -> int:
	var fs := base_size
	while fs > min_size and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 1
	return fs

func _draw() -> void:
	if not active:
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return
	_rebuild_buttons()
	# Selection ring around the selected object / part in the 3D view.
	_draw_selection_marker()
	# Soft dim over the game (the world stays visible and playable through tools).
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.18), true)
	# Top bar.
	draw_style_box(_sb_top, Rect2(0.0, 0.0, size.x, 60.0))
	draw_string(font, Vector2(16.0, 39.0), "WORLD EDITOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color(1.0, 0.90, 0.62))
	var sub_x := 16.0 + font.get_string_size("WORLD EDITOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x + 14.0
	draw_string(font, Vector2(sub_x, 38.0), "Developer Mode", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.70, 0.95, 0.72))
	if status_message != "":
		var avail_w := maxf(80.0, size.x - 530.0)
		var fs := _fit_font(font, status_message, avail_w, 16, 11)
		draw_string(font, Vector2(260.0, 38.0), _shorten(font, status_message, avail_w, fs), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.88))
	# Right panel: tabs + palette.
	var p := panel_rect()
	draw_style_box(_sb_panel, p)
	draw_string(font, Vector2(p.position.x + 12.0, p.position.y + 27.0), "PLACE / TOOLS", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.95, 0.82, 0.52))
	var items := palette_items(tab)
	for i in items.size():
		var r := palette_rect(i)
		var hov := _hover == "pal_" + str((items[i] as Dictionary)["id"])
		# Button style is drawn in the shared button loop below.
		if hov and place_id != str((items[i] as Dictionary)["id"]):
			draw_style_box(_sb_btn, r)
	# Context info line above the bottom rows.
	_draw_context_info(font)
	# All buttons (top exit, tabs, palette, building row, action row).
	for b in _buttons:
		var r2: Rect2 = b["rect"]
		var on := bool(b["on"])
		var hov2 := _hover == str(b["id"])
		draw_style_box(_sb_btn_on if (on or hov2) else _sb_btn, r2)
		var txt := str(b["label"])
		var fs2 := _fit_font(font, txt, r2.size.x - 10.0, 17, 10)
		var col := Color(0.12, 0.09, 0.05) if (on or hov2) else Color(1, 1, 1, 0.94)
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2)
		draw_string(font, Vector2(r2.position.x + (r2.size.x - ts.x) * 0.5, r2.position.y + r2.size.y * 0.5 + fs2 * 0.36),
			txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, col)

func _draw_context_info(font: Font) -> void:
	var text := ""
	if sel_component != null and is_instance_valid(sel_component) and sel_building != null and is_instance_valid(sel_building):
		var comps := building_components(sel_building)
		var nm := str(sel_component.name)
		if nm == "":
			nm = sel_component.get_class()
		text = "PART %d / %d: %s   (building %s)" % [sel_component_index + 1, comps.size(), nm, str(sel_building.display_name)]
	elif sel_building != null and is_instance_valid(sel_building):
		var b := sel_building
		text = "BUILDING %s: %.1f x %.1f m, %d floor(s), style %d, %d parts" % [
			str(b.display_name), b.width, b.depth, b.floors, b.style, building_components(b).size()]
	elif selected != null and is_instance_valid(selected):
		text = "SELECTED: %s" % str(selected.name)
	elif place_id != "":
		var info := item_info(place_id)
		text = "TOOL: %s" % str(info.get("label", place_id))
	if text == "":
		return
	var max_w := maxf(200.0, size.x - 340.0)
	var fs := _fit_font(font, text, max_w, 16, 11)
	var y := size.y - 124.0
	draw_string_outline(font, Vector2(18.0, y), _shorten(font, text, max_w, fs), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.75))
	draw_string(font, Vector2(18.0, y), _shorten(font, text, max_w, fs), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.94, 0.78))

func _draw_selection_marker() -> void:
	var cam := _camera()
	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		return
	var target := _transform_target()
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return
	var wp := target.global_position + Vector3(0.0, 0.7, 0.0)
	if cam.is_position_behind(wp):
		return
	var sp := cam.unproject_position(wp)
	draw_arc(sp, 26.0, 0.0, TAU, 36, Color(0.10, 0.08, 0.05, 0.85), 6.0, true)
	draw_arc(sp, 26.0, 0.0, TAU, 36, Color(1.0, 0.85, 0.30, 0.98), 3.5, true)

func _shorten(font: Font, text: String, max_w: float, font_size: int) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_w:
		return text
	var t := text
	while t.length() > 4 and font.get_string_size(t + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_w:
		t = t.substr(0, t.length() - 2)
	return t + "..."
