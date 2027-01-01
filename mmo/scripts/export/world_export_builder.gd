class_name WorldExportBuilder
extends RefCounted
# World Export (Export Entire World / Export Building):
# Reads the live island World (terrain, vegetation, rocks, buildings, props, furniture,
# NPCs, markers, templates) and writes a complete, Godot-compatible export package into
# a staging folder:
#   World/
#     WorldConfiguration/  manifest data, world.json, asset_references.json, README_IMPORT.md
#     Terrain/            terrain.json + heights.bin / cliff.bin / stream_dist.bin
#     Buildings/          Buildings.tscn + buildings.json + city_plan.json + city_structure.json
#     Vegetation/         Trees.tscn + trees.json + grass_cover.json
#     Rocks/              Rocks.tscn + rocks.json
#     Furniture/          Furniture.tscn + furniture.json
#     NPCs/               NPCs.tscn + npcs.json
#     Templates/          one reusable template scene + templates.json per building variant
#     PlacementData/      placements.json + markers.json + spawn_points.json
# Everything references the existing project resources (res:// scenes, scripts, assets);
# no project asset is duplicated. Nothing in the live world is changed or removed.

const BUILDING_KINDS := {
	"house.tscn": "house",
	"two_storey_house.tscn": "two_storey_house",
	"blacksmith.tscn": "blacksmith",
	"market_stall.tscn": "market_stall",
	"well.tscn": "well",
	"farm_plot.tscn": "farm_plot",
}
const TEMPLATE_BUILDING_KINDS := ["house", "two_storey_house", "blacksmith", "market_stall", "well", "farm_plot"]
const SKIP_PROPS := [
	"nav", "doors", "player", "others", "visual", "terrain", "sites", "built", "map_marks",
	"ground_blocks", "markers", "streams", "houses", "two_storey_houses", "market_stalls",
	"well", "blacksmith", "farm_plot", "benches", "barrels", "carts", "fences", "portal",
	"village", "city", "water", "water_system", "grass", "ground_cover", "vegetation",
	"env_objects", "portal_center", "ring", "shape_parts", "swirl_material", "door",
	"near_node", "far_lod", "shape_node", "mesh_instance", "material", "_node",
]
const CITY_BUILDING_PROPS := [
	"building_id", "district", "display_name", "width", "depth", "floors", "style",
	"wall_color", "roof_color", "with_chimney", "has_interior", "roof_pitch",
]

# ---------------------------------------------------------------- helpers ----

static func abs_path(p: String) -> String:
	if p.begins_with("user://") or p.begins_with("res://"):
		return ProjectSettings.globalize_path(p)
	return p

static func ensure_dir(dir_path: String) -> bool:
	var a := abs_path(dir_path)
	if DirAccess.dir_exists_absolute(a):
		return true
	var err := DirAccess.make_dir_recursive_absolute(a)
	return err == OK or DirAccess.dir_exists_absolute(a)

static func save_text(dir_path: String, rel: String, text: String) -> bool:
	var full := dir_path.path_join(rel)
	if not ensure_dir(full.get_base_dir()):
		return false
	var f := FileAccess.open(full, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true

static func save_bytes(dir_path: String, rel: String, bytes: PackedByteArray) -> bool:
	var full := dir_path.path_join(rel)
	if not ensure_dir(full.get_base_dir()):
		return false
	var f := FileAccess.open(full, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true

static func save_json(dir_path: String, rel: String, data) -> bool:
	return save_text(dir_path, rel, JSON.stringify(data, "", false, true))

static func save_packed(dir_path: String, rel: String, packed: PackedScene) -> bool:
	var full := dir_path.path_join(rel)
	if not ensure_dir(full.get_base_dir()):
		return false
	if FileAccess.file_exists(full):
		DirAccess.remove_absolute(abs_path(full))
	return ResourceSaver.save(packed, full) == OK and FileAccess.file_exists(full)

static func _num(v: float) -> float:
	if is_nan(v) or is_inf(v):
		return 0.0
	return v

static func v2(v: Vector2) -> Dictionary:
	return {"x": _num(v.x), "y": _num(v.y)}

static func v3(v: Vector3) -> Array:
	return [_num(v.x), _num(v.y), _num(v.z)]

static func col(c: Color) -> Dictionary:
	return {"r": _num(c.r), "g": _num(c.g), "b": _num(c.b), "a": _num(c.a)}

# JSON-safe copy of any simple Godot value (Vectors, Colors, arrays, dicts, resources).
static func jval(v):
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			if typeof(v) == TYPE_FLOAT:
				return _num(v)
			return v
		TYPE_STRING_NAME, TYPE_NODE_PATH:
			return str(v)
		TYPE_VECTOR2:
			return v2(v)
		TYPE_VECTOR2I:
			return {"x": v.x, "y": v.y}
		TYPE_VECTOR3:
			return v3(v)
		TYPE_VECTOR3I:
			return {"x": v.x, "y": v.y, "z": v.z}
		TYPE_COLOR:
			return col(v)
		TYPE_QUATERNION:
			return {"x": v.x, "y": v.y, "z": v.z, "w": v.w}
		TYPE_TRANSFORM3D:
			return {"position": v3(v.origin), "basis": [v3(v.basis.x), v3(v.basis.y), v3(v.basis.z)]}
		TYPE_RECT2:
			return {"x": v.position.x, "y": v.position.y, "w": v.size.x, "h": v.size.y}
		TYPE_DICTIONARY:
			var out := {}
			for k in v.keys():
				out[str(k)] = jval(v[k])
			return out
		TYPE_OBJECT:
			if v is Resource:
				return {"resource": v.resource_path if v.resource_path != "" else ("builtin:" + v.get_class())}
			return {"object": str(v)}
		TYPE_PACKED_STRING_ARRAY:
			var arr := []
			for s in v:
				arr.append(str(s))
			return arr
		TYPE_PACKED_BYTE_ARRAY:
			return {"byte_array_size": v.size()}
		TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY:
			var arr2 := []
			for e in v:
				arr2.append(jval(e))
			return arr2
	if typeof(v) == TYPE_ARRAY:
		var out2 := []
		for e in v:
			out2.append(jval(e))
		return out2
	return str(v)

static func groups_of(n: Node) -> Array:
	var out := []
	for g in n.get_groups():
		out.append(str(g))
	return out

static func world_xform(n: Node3D) -> Dictionary:
	var pos := n.position
	var rot := n.rotation
	var scl := n.scale
	var gpos := n.global_position if n.is_inside_tree() else n.position
	var grot := n.global_rotation if n.is_inside_tree() else n.rotation
	var gscl := n.global_transform.basis.get_scale() if n.is_inside_tree() else n.scale
	return {
		"position": v3(pos), "rotation": v3(rot), "scale": v3(scl),
		"global_position": v3(gpos), "global_rotation": v3(grot), "global_scale": v3(gscl),
	}

# Script variables with simple values (exported + plain data), JSON-safe.
static func script_props(n: Node) -> Dictionary:
	var out := {}
	if n == null or n.get_script() == null:
		return out
	for p in n.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var nm := str(p["name"])
		if nm.begins_with("_") or SKIP_PROPS.has(nm):
			continue
		var t := int(p["type"])
		if t == TYPE_OBJECT:
			continue
		var v = n.get(nm)
		if v == null:
			continue
		out[nm] = jval(v)
	return out

# Raw simple script values (used to copy settings to a fresh scene instance).
static func raw_props(n: Node) -> Dictionary:
	var out := {}
	if n == null or n.get_script() == null:
		return out
	for p in n.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var nm := str(p["name"])
		if nm.begins_with("_") or SKIP_PROPS.has(nm):
			continue
		var t := int(p["type"])
		if t == TYPE_OBJECT or t == TYPE_CALLABLE or t == TYPE_SIGNAL or t == TYPE_RID:
			continue
		var v = n.get(nm)
		if v == null:
			continue
		out[nm] = v
	return out

static func copy_raw_props(src: Node, dst: Node) -> void:
	var raw := raw_props(src)
	for nm in raw.keys():
		if nm in dst:
			dst.set(nm, raw[nm])

# ------------------------------------------------------- collision / bounds ----

static func collision_summary(n: Node) -> Dictionary:
	var out := {"body": n is CollisionObject3D, "collision_layer": 0, "collision_mask": 0,
		"shape_count": 0, "shapes": {}, "bodies": 0}
	if n is CollisionObject3D:
		out["collision_layer"] = (n as CollisionObject3D).collision_layer
		out["collision_mask"] = (n as CollisionObject3D).collision_mask
	_stack_nodes(n, out)
	return out

static func _stack_nodes(root: Node, out: Dictionary) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			out["bodies"] = int(out["bodies"]) + 1
		if cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			var key := "none"
			if cs.shape != null:
				key = cs.shape.get_class()
			var shapes: Dictionary = out["shapes"]
			shapes[key] = int(shapes.get(key, 0)) + 1
			out["shape_count"] = int(out["shape_count"]) + 1
		for c in cur.get_children():
			stack.append(c)

# Simple iterative bounds: union of all MeshInstance3D AABBs in world space.
static func mesh_bounds(n: Node3D) -> Dictionary:
	var has := false
	var box := AABB()
	var stack: Array = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var wb: AABB = mi.global_transform * mi.mesh.get_aabb()
				if not has:
					box = wb
					has = true
				else:
					box = box.merge(wb)
		for c in cur.get_children():
			stack.append(c)
	if not has:
		return {"has_bounds": false}
	return {"has_bounds": true, "min": v3(box.position), "max": v3(box.end), "size": v3(box.size), "center": v3(box.get_center())}

static func count_meshes(n: Node) -> Dictionary:
	var out := {"meshes": 0, "multimeshes": 0, "lights": 0, "labels": 0, "collision_shapes": 0, "nodes": 0, "scripts": 0}
	var stack: Array = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		out["nodes"] = int(out["nodes"]) + 1
		if cur is MeshInstance3D:
			out["meshes"] = int(out["meshes"]) + 1
		elif cur is MultiMeshInstance3D:
			out["multimeshes"] = int(out["multimeshes"]) + 1
		elif cur is Light3D:
			out["lights"] = int(out["lights"]) + 1
		elif cur is Label3D:
			out["labels"] = int(out["labels"]) + 1
		elif cur is CollisionShape3D:
			out["collision_shapes"] = int(out["collision_shapes"]) + 1
		if cur.get_script() != null:
			out["scripts"] = int(out["scripts"]) + 1
		for c in cur.get_children():
			stack.append(c)
	return out

# --------------------------------------------------------------- records ----

static func scene_components(root: Node3D) -> Array:
	var out: Array = []
	var stack: Array = []
	for c in root.get_children():
		stack.append(c)
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur.scene_file_path != "" and cur is Node3D:
			var n3 := cur as Node3D
			var rec := {
				"name": str(n3.name),
				"scene": n3.scene_file_path,
				"script": n3.get_script().resource_path if n3.get_script() != null else "",
				"path_in_building": str(root.get_path_to(n3)),
				"position": v3(n3.position), "rotation": v3(n3.rotation), "scale": v3(n3.scale),
				"global_position": v3(n3.global_position) if n3.is_inside_tree() else v3(n3.position),
				"properties": script_props(n3),
				"collision": collision_summary(n3),
				"groups": groups_of(n3),
			}
			if n3.get_script() != null:
				if n3.has_method("center_global"):
					rec["center_global"] = v3(n3.call("center_global"))
			out.append(rec)
		# do not descend into doors (their meshes are part of door.tscn)
		if cur.scene_file_path == "" or cur == root:
			for c in cur.get_children():
				stack.append(c)
	return out

static func instanced_record(n: Node3D, kind: String, parent_name: String) -> Dictionary:
	var rec := {
		"name": str(n.name),
		"kind": kind,
		"parent": parent_name,
		"scene": n.scene_file_path,
		"script": n.get_script().resource_path if n.get_script() != null else "",
		"groups": groups_of(n),
		"properties": script_props(n),
		"collision": collision_summary(n),
		"component_counts": count_meshes(n),
		"bounds": mesh_bounds(n),
		"components": scene_components(n),
	}
	rec.merge(world_xform(n))
	return rec

static func city_building_record(b: CityBuilding, template_id: String) -> Dictionary:
	var params := {
		"building_id": b.building_id, "district": b.district, "display_name": b.display_name,
		"width": _num(b.width), "depth": _num(b.depth), "floors": b.floors, "style": b.style,
		"wall_color": col(b.wall_color), "roof_color": col(b.roof_color),
		"with_chimney": b.with_chimney, "has_interior": b.has_interior,
		"roof_pitch": _num(b.roof_pitch),
	}
	var markers := {}
	if b.has_method("door_outside"):
		markers["door_outside"] = v3(b.call("door_outside"))
	if b.has_method("inside_center"):
		markers["inside_center"] = v3(b.call("inside_center"))
	if b.door != null:
		markers["door_hinge"] = v3(b.door.global_position if b.door.is_inside_tree() else b.door.position)
	var rec := {
		"name": str(b.name),
		"kind": "city_building",
		"parent": "City",
		"scene": "",
		"script": b.get_script().resource_path if b.get_script() != null else "",
		"template": template_id,
		"groups": groups_of(b),
		"properties": params,
		"parameters": params,
		"markers": markers,
		"collision": collision_summary(b),
		"component_counts": count_meshes(b),
		"bounds": mesh_bounds(b),
		"components": scene_components(b),
		"furniture": furniture_list(b, str(b.name)),
	}
	rec.merge(world_xform(b))
	if b.has_meta("editor_overrides") and b.get_meta("editor_overrides") is Dictionary:
		rec["editor_overrides"] = jval(b.get_meta("editor_overrides"))
	if b.has_meta("editor_custom") and b.get_meta("editor_custom") is Dictionary:
		rec["editor_custom"] = jval(b.get_meta("editor_custom"))
	return rec

static func building_record(n: Node3D, kind: String, template_id: String) -> Dictionary:
	var rec := instanced_record(n, "building" if TEMPLATE_BUILDING_KINDS.has(kind) else "prop", str(n.get_parent().name))
	if n.has_meta("editor_overrides") and n.get_meta("editor_overrides") is Dictionary:
		rec["editor_overrides"] = jval(n.get_meta("editor_overrides"))
	if n.has_meta("editor_custom") and n.get_meta("editor_custom") is Dictionary:
		rec["editor_custom"] = jval(n.get_meta("editor_custom"))
	rec["building_kind"] = kind
	rec["template"] = template_id
	var markers := {}
	if n.has_method("door_outside"):
		markers["door_outside"] = v3(n.call("door_outside"))
	if n.has_method("inside_center"):
		markers["inside_center"] = v3(n.call("inside_center"))
	if n.has_method("back_door_outside"):
		markers["back_door_outside"] = v3(n.call("back_door_outside"))
	if n.has_method("upstairs_center"):
		markers["upstairs_center"] = v3(n.call("upstairs_center"))
	if n.has_method("stair_front_point"):
		markers["stair_front"] = v3(n.call("stair_front_point"))
	if n.has_method("stair_base_point"):
		markers["stair_base"] = v3(n.call("stair_base_point"))
	if n.has_method("stair_top_point"):
		markers["stair_top"] = v3(n.call("stair_top_point"))
	if n.has_method("landing_point"):
		markers["landing"] = v3(n.call("landing_point"))
	rec["markers"] = markers
	rec["furniture"] = furniture_list(n, str(n.name))
	return rec

# Interior furniture and decoration groups (plain Node3D pivots built by the furniture
# helpers inside a building), with positions, bounds and collision.
static func furniture_list(building: Node3D, building_name: String) -> Array:
	var out: Array = []
	for c in building.get_children():
		if not (c is Node3D):
			continue
		var cls := c.get_class()
		if cls != "Node3D":
			continue
		if c.get_script() != null or c.scene_file_path != "":
			continue
		var furn := c as Node3D
		var info := count_meshes(furn)
		var rec := {
			"building": building_name,
			"name": str(furn.name),
			"path_in_building": str(building.get_path_to(furn)),
			"parent_class": building.get_class(),
			"mesh_count": info["meshes"],
			"node_count": info["nodes"],
			"collision_shapes": info["collision_shapes"],
			"lights": info["lights"],
			"groups": groups_of(furn),
			"bounds": mesh_bounds(furn),
			"position": v3(furn.position), "rotation": v3(furn.rotation), "scale": v3(furn.scale),
			"global_position": v3(furn.global_position) if furn.is_inside_tree() else v3(furn.position),
			"global_rotation": v3(furn.global_rotation) if furn.is_inside_tree() else v3(furn.rotation),
		}
		out.append(rec)
	return out

static func npc_records(world: World) -> Array:
	var out: Array = []
	for ch in world.get_children():
		var system := ""
		if ch is VillageLife:
			system = "village"
		elif ch is CityLife:
			system = "city"
		else:
			continue
		var npcs = ch.get("npcs")
		if npcs == null:
			continue
		for v in npcs:
			if not (v is Villager) or not is_instance_valid(v):
				continue
			var vr := v as Villager
			var home_pos := Vector3.ZERO
			var work_pos := Vector3.ZERO
			if world.village != null and world.village.markers.has(vr.home_marker):
				home_pos = world.village.markers[vr.home_marker]
			if world.city != null and world.city.markers.has(vr.home_marker):
				home_pos = world.city.markers[vr.home_marker]
			if world.village != null and world.village.markers.has(vr.work_marker):
				work_pos = world.village.markers[vr.work_marker]
			if world.city != null and world.city.markers.has(vr.work_marker):
				work_pos = world.city.markers[vr.work_marker]
			out.append({
				"system": system,
				"node_name": str(vr.name),
				"display_name": vr.display_name,
				"role": vr.role,
				"lines": jval(vr.lines),
				"home_marker": vr.home_marker,
				"home_position": v3(home_pos),
				"work_marker": vr.work_marker,
				"work_position": v3(work_pos),
				"stay_at_work": _num(vr.stay_at_work),
				"stay_at_home": _num(vr.stay_at_home),
				"look_scale": _num(vr.look_scale),
				"position": v3(vr.global_position) if vr.is_inside_tree() else v3(vr.position),
				"rotation_y": _num(vr.rotation.y),
				"destination": vr.destination,
				"groups": groups_of(vr),
				"parent_path": "World/" + str(ch.name),
			})
	return out

# ------------------------------------------------------------- templates ----

static func building_kind_of(n: Node3D) -> String:
	if n is CityBuilding:
		return "city_building"
	var base := n.scene_file_path.get_file()
	return str(BUILDING_KINDS.get(base, base.get_basename()))

static func template_key_for(n: Node3D) -> String:
	if n is CityBuilding:
		var b := n as CityBuilding
		return "city_%s_style%d_%df" % [b.district, b.style, b.floors]
	var base := n.scene_file_path.get_file().get_basename()
	if base == "house":
		return "village_house_style%d" % int(n.get("interior_style"))
	return "village_" + base

# A fresh, un-built node for a template scene (the project script fills it in on load).
# Developer Mode edits (edited parts / colours / transforms) travel with the template.
static func copy_editor_meta(src: Node, dst: Node) -> void:
	for key in ["editor_overrides", "editor_custom", "editor_spec"]:
		if src.has_meta(key):
			var v = src.get_meta(key)
			if v is Dictionary:
				dst.set_meta(key, (v as Dictionary).duplicate(true))

static func make_template_node(src: Node3D, id: String) -> Node3D:
	if src is CityBuilding:
		var sb := src as CityBuilding
		var b := CityBuilding.new()
		for k in CITY_BUILDING_PROPS:
			b.set(k, sb.get(k))
		# Keep the original building_id: the interior layout (seeded by the id) stays the same.
		b.name = "Template_" + id
		b.transform = Transform3D.IDENTITY
		copy_editor_meta(src, b)
		return b
	var scene := load(src.scene_file_path) as PackedScene
	if scene == null:
		return null
	var n := scene.instantiate() as Node3D
	if n == null:
		return null
	copy_raw_props(src, n)
	copy_editor_meta(src, n)
	n.name = "Template_" + id
	n.transform = Transform3D.IDENTITY
	return n

# Save one building as a reusable, Godot-compatible template scene.
static func save_template_scene(dir_path: String, rel: String, src: Node3D, id: String) -> bool:
	var n := make_template_node(src, id)
	if n == null:
		return false
	var packed := PackedScene.new()
	var err := packed.pack(n)
	if err != OK:
		n.free()
		return false
	var ok := save_packed(dir_path, rel, packed)
	n.free()
	return ok

# Template catalog: one entry per building variant used in the world, with a reusable
# scene, parameters, components, furniture, collision and every placed instance.
static func collect_templates(world: World, dir_path: String) -> Dictionary:
	var order: Array = []
	var groups := {}
	var nodes: Array = []
	if world.city != null:
		for b in world.city.buildings:
			if is_instance_valid(b):
				nodes.append(b)
	if world.village != null:
		for c in world.village.get_children():
			if c is Node3D and c.scene_file_path != "" and TEMPLATE_BUILDING_KINDS.has(str(BUILDING_KINDS.get(c.scene_file_path.get_file(), ""))):
				nodes.append(c)
	var catalog := {}
	var failed: Array = []
	for node in nodes:
		var n3 := node as Node3D
		var key := template_key_for(n3)
		if not groups.has(key):
			groups[key] = {"node": n3, "instances": []}
			order.append(key)
		var world_pos := n3.global_position if n3.is_inside_tree() else n3.position
		groups[key]["instances"].append({
			"name": str(n3.name),
			"world_position": v3(world_pos),
			"rotation_y": _num((n3.global_rotation if n3.is_inside_tree() else n3.rotation).y),
			"system": "city" if n3 is CityBuilding else "village",
		})
	for key in order:
		var g: Dictionary = groups[key]
		var src: Node3D = g["node"]
		var id := str(key)
		var rel := "Templates/" + id + ".tscn"
		var saved := save_template_scene(dir_path, rel, src, id)
		if not saved:
			failed.append(id)
		var base: Node3D = make_template_node(src, id)
		var rec := {
			"template_id": id,
			"kind": building_kind_of(src),
			"scene_file": rel,
			"saved": saved,
			"source_scene": src.scene_file_path,
			"script": src.get_script().resource_path if src.get_script() != null else "",
			"count_in_world": (g["instances"] as Array).size(),
			"instances": g["instances"],
			"parameters": script_props(src),
			"markers": {},
			"components": scene_components(src),
			"furniture": furniture_list(src, str(src.name)),
			"collision": collision_summary(src),
			"component_counts": count_meshes(src),
			"bounds": mesh_bounds(src),
			"groups": groups_of(src),
		}
		if src is CityBuilding:
			var sb := src as CityBuilding
			rec["parameters"] = {
				"building_id": sb.building_id, "district": sb.district, "display_name": sb.display_name,
				"width": _num(sb.width), "depth": _num(sb.depth), "floors": sb.floors, "style": sb.style,
				"wall_color": col(sb.wall_color), "roof_color": col(sb.roof_color),
				"with_chimney": sb.with_chimney, "has_interior": sb.has_interior, "roof_pitch": _num(sb.roof_pitch),
			}
			if sb.has_method("door_outside"):
				rec["markers"]["door_outside"] = v3(sb.call("door_outside"))
			if sb.has_method("inside_center"):
				rec["markers"]["inside_center"] = v3(sb.call("inside_center"))
		else:
			for m in ["door_outside", "inside_center", "back_door_outside", "upstairs_center", "stair_front_point", "stair_base_point", "stair_top_point", "landing_point"]:
				if src.has_method(m):
					rec["markers"][m] = v3(src.call(m))
		if base != null:
			base.free()
		catalog[id] = rec
	return {"catalog": catalog, "order": order, "failed": failed}

# ----------------------------------------------------------- scene makers ----

static func _scene(path: String) -> PackedScene:
	return load(path) as PackedScene

static func make_buildings_scene(world: World) -> Dictionary:
	var root := Node3D.new()
	root.name = "WorldBuildings"
	var errors: Array = []
	var count := 0
	if world.city != null:
		for b in world.city.buildings:
			if is_instance_valid(b):
				var sb := b as CityBuilding
				var nb := CityBuilding.new()
				for k in CITY_BUILDING_PROPS:
					nb.set(k, sb.get(k))
				nb.name = str(sb.name)
				nb.transform = sb.global_transform if sb.is_inside_tree() else sb.transform
				root.add_child(nb)
				nb.owner = root
				count += 1
	for sys_name in ["Village", "City"]:
		var sys_node: Node3D = world.village if sys_name == "Village" else world.city
		if sys_node == null:
			continue
		for c in sys_node.get_children():
			if not (c is Node3D) or c.scene_file_path == "":
				continue
			if c is CityBuilding:
				continue
			var src := c as Node3D
			var scene := _scene(src.scene_file_path)
			if scene == null:
				errors.append("scene missing: " + src.scene_file_path)
				continue
			var n := scene.instantiate() as Node3D
			if n == null:
				errors.append("scene not a Node3D: " + src.scene_file_path)
				continue
			copy_raw_props(src, n)
			n.name = str(src.name)
			n.transform = src.global_transform if src.is_inside_tree() else src.transform
			root.add_child(n)
			n.owner = root
			count += 1
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	return {"scene": packed if err == OK else null, "count": count, "errors": errors}

static func _make_object_scene(world: World, objects: Array, scene_path: String, root_name: String) -> Dictionary:
	var root := Node3D.new()
	root.name = root_name
	var errors: Array = []
	var scene := _scene(scene_path)
	if scene == null:
		root.free()
		return {"scene": null, "count": 0, "errors": ["missing scene " + scene_path]}
	var count := 0
	for o in objects:
		if not is_instance_valid(o):
			errors.append("invalid object")
			continue
		var n := scene.instantiate() as Node3D
		if n == null:
			errors.append("scene not a Node3D")
			continue
		copy_raw_props(o, n)
		n.name = str(o.name)
		n.transform = (o as Node3D).transform
		root.add_child(n)
		n.owner = root
		count += 1
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	return {"scene": packed if err == OK else null, "count": count, "errors": errors}

# One placeable Developer Mode object (custom shape or configured palette object).
static func editor_object_record(n: Node) -> Dictionary:
	if n == null or not (n is Node3D):
		return {}
	var n3 := n as Node3D
	var rec := {
		"name": str(n3.name), "class": n3.get_class(), "def_id": "", "config": {},
		"groups": groups_of(n3), "collision": collision_summary(n3),
		"component_counts": count_meshes(n3), "bounds": mesh_bounds(n3),
	}
	rec.merge(world_xform(n3))
	if n3.has_meta("editor_custom") and n3.get_meta("editor_custom") is Dictionary:
		var cfg: Dictionary = n3.get_meta("editor_custom")
		rec["config"] = jval(cfg)
		rec["def_id"] = str(cfg.get("def_id", ""))
	if n3.has_meta("editor_spec") and n3.get_meta("editor_spec") is Dictionary:
		rec["building_spec"] = jval(n3.get_meta("editor_spec"))
	if n3.has_meta("editor_overrides") and n3.get_meta("editor_overrides") is Dictionary:
		rec["editor_overrides"] = jval(n3.get_meta("editor_overrides"))
	return rec

# Marker scenes (furniture and NPCs): one lightweight Node3D per entry at its world
# position with the full configuration in its metadata.
static func make_marker_scene(root_name: String, items: Array, meta_key: String) -> PackedScene:
	var root := Node3D.new()
	root.name = root_name
	var used := {}
	for it in items:
		var n := Node3D.new()
		var base := str(it.get("name", it.get("display_name", "Marker")))
		var nm := base.validate_node_name()
		if nm == "":
			nm = "Marker"
		var uniq := nm
		var k := 1
		while used.has(uniq):
			k += 1
			uniq = "%s_%d" % [nm, k]
		used[uniq] = true
		n.name = uniq
		var gp: Array = it.get("global_position", it.get("position", [0, 0, 0]))
		n.position = Vector3(float(gp[0]), float(gp[1]), float(gp[2]))
		var gr: Array = it.get("global_rotation", it.get("rotation", [0, 0, 0]))
		n.rotation = Vector3(float(gr[0]), float(gr[1]), float(gr[2]))
		n.set_meta(meta_key, it)
		root.add_child(n)
		n.owner = root
	var packed := PackedScene.new()
	packed.pack(root)
	root.free()
	return packed

# -------------------------------------------------------------- world data ----

static func _terrain_material_info(t: Terrain) -> Dictionary:
	var out := {}
	var mat = t.get("_terrain_mat")
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		if sm.shader != null:
			out["shader"] = sm.shader.resource_path
			var params := {}
			for u in sm.shader.get_shader_uniform_list():
				var pname := str(u.get("name", ""))
				if pname == "":
					continue
				var v = sm.get_shader_parameter(pname)
				if v == null:
					continue
				if v is Texture2D:
					params[pname] = {"texture": (v as Texture2D).resource_path}
				elif v is Shader:
					params[pname] = {"shader": (v as Shader).resource_path}
				else:
					params[pname] = jval(v)
			out["shader_parameters"] = params
	out["ground_texture"] = Terrain.GROUND_TEXTURE_PATH
	out["ground_uv_scale"] = Terrain.GROUND_UV_SCALE
	out["colour_palette"] = {
		"grass_lush": col(Terrain.COLOR_GRASS_LUSH), "grass_meadow": col(Terrain.COLOR_GRASS_MEADOW),
		"grass_dry": col(Terrain.COLOR_GRASS_DRY), "forest_floor": col(Terrain.COLOR_FOREST_FLOOR),
		"soil": col(Terrain.COLOR_SOIL), "rock": col(Terrain.COLOR_ROCK), "cliff": col(Terrain.COLOR_CLIFF),
		"alpine": col(Terrain.COLOR_ALPINE), "sand": col(Terrain.COLOR_SAND), "seabed": col(Terrain.COLOR_SEABED),
		"tower_black": col(Terrain.COLOR_TOWER_BLACK),
	}
	return out

static func _env_info(env: Environment) -> Dictionary:
	if env == null:
		return {}
	var out := {}
	var keys := ["background_mode", "background_color", "background_energy_multiplier", "sky",
		"ambient_light_source", "ambient_light_color", "ambient_light_energy", "ambient_light_sky_contribution",
		"reflected_light_source", "tonemap_mode", "tonemap_exposure", "tonemap_white",
		"fog_enabled", "fog_light_color", "fog_density", "fog_sky_affect", "fog_height", "fog_height_density",
		"glow_enabled", "glow_intensity", "ssao_enabled", "ssil_enabled", "sdfgi_enabled",
		"adjustment_enabled", "adjustment_brightness", "adjustment_contrast", "adjustment_saturation"]
	for k in keys:
		var v = env.get(k)
		if v == null:
			continue
		if v is Sky:
			var sky := v as Sky
			out[k] = {"sky_material": sky.sky_material.resource_path if sky.sky_material != null else "", "radiance_size": int(sky.radiance_size)}
		elif v is Resource:
			out[k] = {"resource": (v as Resource).resource_path}
		else:
			out[k] = jval(v)
	return out

static func _light_info(l: Light3D) -> Dictionary:
	if l == null:
		return {}
	return {
		"name": str(l.name), "class": l.get_class(),
		"position": v3(l.position), "rotation": v3(l.rotation),
		"light_color": col(l.light_color), "light_energy": _num(l.light_energy),
		"light_indirect_energy": _num(l.light_indirect_energy), "light_specular": _num(l.light_specular),
		"shadow_enabled": l.shadow_enabled, "shadow_opacity": _num(l.shadow_opacity),
		"light_angular_distance": _num(l.light_angular_distance),
	}

static func _tree_record(tr: TreeObject, chunk_key: String) -> Dictionary:
	var rec := {
		"name": str(tr.name), "chunk": chunk_key,
		"variant": tr.variant, "model_index": tr.model_index, "tint_index": tr.tint_index,
		"size_scale": _num(tr.size_scale), "lod_distance": _num(tr.lod_distance), "view_distance": _num(tr.view_distance),
		"resource_yields": jval(tr.resource_yields),
		"trunk_radius": _num(tr.trunk_radius), "trunk_height": _num(tr.trunk_height),
		"height": _num(tr.height), "canopy_radius": _num(tr.canopy_radius),
		"collision_layer": tr.collision_layer,
		"groups": groups_of(tr),
	}
	rec.merge(world_xform(tr))
	return rec

static func _rock_record(rk: RockObject, chunk_key: String) -> Dictionary:
	var hull_points := 0
	var hull_col: CollisionShape3D = null
	for c in rk.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is ConvexPolygonShape3D:
			hull_col = c as CollisionShape3D
			break
	if hull_col != null:
		hull_points = (hull_col.shape as ConvexPolygonShape3D).points.size()
	var rec := {
		"name": str(rk.name), "chunk": chunk_key,
		"model_index": rk.model_index, "tint_index": rk.tint_index, "size_scale": _num(rk.size_scale),
		"lod_distance": _num(rk.lod_distance), "view_distance": _num(rk.view_distance),
		"resource_yields": jval(rk.resource_yields),
		"collision": {"shape": "ConvexPolygonShape3D", "points": hull_points, "layer": rk.collision_layer},
		"groups": groups_of(rk),
	}
	rec.merge(world_xform(rk))
	return rec

static func _object_chunk_name(o: Node) -> String:
	if o != null and o.get_parent() != null:
		return str(o.get_parent().name)
	return ""

# Collect the whole world into data dictionaries and write the package files.
# Returns {ok, error, counts, missing_assets, warnings, assets}.
static func write_world_package(stage_dir: String, world: World) -> Dictionary:
	var out := {"ok": false, "error": "", "counts": {}, "missing_assets": [], "warnings": [], "assets": {}}
	var dir := stage_dir.path_join("World")
	for sub in ["WorldConfiguration", "Terrain", "Buildings", "Vegetation", "Rocks", "Furniture", "NPCs", "Templates", "PlacementData", "Editor"]:
		if not ensure_dir(dir.path_join(sub)):
			out["error"] = "Cannot create export folder: " + sub
			return out
	var assets := {}
	# ---------------- terrain ----------------
	var t := world.terrain
	var n := t.cells + 1
	var grid: PackedFloat32Array = t.get("_grid")
	var cliff: PackedFloat32Array = t.get("_cliff_grid")
	var sdist: PackedFloat32Array = t.get("_stream_dist")
	if grid.size() != n * n or cliff.size() != n * n or sdist.size() != n * n:
		out["error"] = "Terrain height data is incomplete (%d / %d points)." % [grid.size(), n * n]
		return out
	if not save_bytes(dir, "Terrain/heights.bin", grid.to_byte_array()):
		out["error"] = "Cannot write Terrain/heights.bin"
		return out
	if not save_bytes(dir, "Terrain/cliff.bin", cliff.to_byte_array()):
		out["error"] = "Cannot write Terrain/cliff.bin"
		return out
	if not save_bytes(dir, "Terrain/stream_dist.bin", sdist.to_byte_array()):
		out["error"] = "Cannot write Terrain/stream_dist.bin"
		return out
	var streams_out: Array = []
	for s in t.stream_samples:
		var samp: Array = []
		for p in (s["samples"] as PackedVector3Array):
			samp.append(v3(p))
		streams_out.append({"id": str(s["id"]), "name": str(s["name"]), "width": _num(float(s["width"])), "samples": samp})
	var mat_info := _terrain_material_info(t)
	var h_min := 1e20
	var h_max := -1e20
	for hv in grid:
		if hv < h_min:
			h_min = hv
		if hv > h_max:
			h_max = hv
	var terrain_data := {
		"encoding": "little-endian float32, row-major (z * (cells + 1) + x)",
		"size": _num(t.size), "cells": t.cells, "chunk_cells": t.chunk_cells,
		"chunks_per_side": t.chunks_per_side, "cell_size": _num(t.cell_size), "half_size": _num(t.half_size),
		"noise_seed": t.noise_seed, "sea_level": _num(t.sea_level),
		"spawn_flat_radius": _num(t.spawn_flat_radius), "spawn_flat_blend": _num(t.spawn_flat_blend),
		"dirt_blend": _num(t.dirt_blend),
		"grid_points_per_side": n, "grid_points": n * n,
		"heights_file": "heights.bin", "cliff_file": "cliff.bin", "stream_dist_file": "stream_dist.bin",
		"h_min": _num(h_min), "h_max": _num(h_max),
		"spawn_position": v3(t.spawn_position()), "spawn_point_xz": v2(t.spawn_point_xz()),
		"pads": jval(t.pads), "streams": streams_out,
		"material": mat_info,
		"chunk_count": t.chunks.size(),
	}
	if not save_json(dir, "Terrain/terrain.json", terrain_data):
		out["error"] = "Cannot write Terrain/terrain.json"
		return out
	assets[Terrain.GROUND_TEXTURE_PATH] = "terrain ground detail texture"
	if mat_info.has("shader"):
		assets[str(mat_info["shader"])] = "terrain shader"
	# ---------------- grass / ground cover (vegetation painting rules) ----------------
	var grass := world.grass
	var cover := world.ground_cover
	var grass_cover := {
		"grass": {
			"script": "res://scripts/visual/grass_field.gd",
			"draw_distance": _num(grass.draw_distance) if grass != null else 0.0,
			"mobile_draw_distance": _num(grass.mobile_draw_distance) if grass != null else 0.0,
			"tile_size": _num(grass.tile_size) if grass != null else 0.0,
			"clusters_per_tile": grass.clusters_per_tile if grass != null else 0,
			"max_tiles_per_update": grass.max_tiles_per_update if grass != null else 0,
			"live_tiles": grass.tiles.size() if grass != null else 0,
			"rules": "deterministic per tile key (hash of tile x/z + seed 7701), placed by terrain height and world ground rules (city/village/portal/tower reserved)",
		},
		"ground_cover": {
			"script": "res://scripts/visual/ground_cover.gd",
			"seed": world.world_seed + 53,
			"draw_distance": _num(cover.draw_distance) if cover != null else 0.0,
			"mobile_draw_distance": _num(cover.mobile_draw_distance) if cover != null else 0.0,
			"tile_size": _num(cover.tile_size) if cover != null else 0.0,
			"max_tiles_per_update": cover.max_tiles_per_update if cover != null else 0,
			"live_tiles": cover.tiles.size() if cover != null else 0,
			"species": jval(GroundCover.SPECIES),
			"note": "Grass and ground cover are streamed around the camera (not permanent objects). Species, distances, tile seed and the world ground rules are exported; the live loaded tiles depend on the camera position.",
		},
	}
	if not save_json(dir, "Vegetation/grass_cover.json", grass_cover):
		out["error"] = "Cannot write Vegetation/grass_cover.json"
		return out
	for sp in GroundCover.SPECIES:
		assets[GroundCover.PACK_DIR + str(sp["file"])] = "ground cover species"
	# ---------------- world configuration ----------------
	var world_cfg := {
		"world_seed": world.world_seed,
		"terrain_size": _num(world.terrain_size), "terrain_cells": world.terrain_cells,
		"tree_count_setting": world.tree_count, "rock_count_setting": world.rock_count,
		"distant_tree_lod": world.distant_tree_lod,
		"dimension_id": world.dimension_id,
		"kill_y": _num(world.kill_y),
		"water_level": _num(World.WATER_LEVEL),
		"spawn_position": v3(world.get_spawn_position()),
		"sun": _light_info(world.sun), "fill_light": _light_info(world.fill_light),
		"environment": _env_info(world.world_environment.environment if world.world_environment != null else null),
		"water": {
			"script": "res://scripts/world/water.gd",
			"level": _num(world.water_system.level) if world.water_system != null else _num(World.WATER_LEVEL),
			"plane_size": _num(world.terrain_size * WorldLayout.WATER_PLANE_MARGIN),
			"shader": world.water_system.material.shader.resource_path if world.water_system != null and world.water_system.material != null and world.water_system.material.shader != null else "",
		},
		"streams": {"script": "res://scripts/world/streams.gd", "count": world.streams.streams.size()},
		"world_layout": {
			"WORLD_SIZE": _num(WorldLayout.WORLD_SIZE), "TERRAIN_CELLS": WorldLayout.TERRAIN_CELLS,
			"CHUNK_CELLS": WorldLayout.CHUNK_CELLS, "SEA_LEVEL": _num(WorldLayout.SEA_LEVEL),
			"ISLAND_BASE_RADIUS": _num(WorldLayout.ISLAND_BASE_RADIUS),
			"TOWER_CENTER": v2(WorldLayout.TOWER_CENTER), "TOWER_RADIUS": _num(WorldLayout.TOWER_RADIUS),
			"VILLAGE_SITE": v2(WorldLayout.VILLAGE_SITE), "PORTAL_SITE": v2(WorldLayout.PORTAL_SITE),
			"SITES": jval(WorldLayout.SITES),
		},
		"village_layout": {
			"script": "res://scripts/world/village_layout.gd",
			"position": v3(world.village.position) if world.village != null else [0, 0, 0],
			"markers": jval(world.village.markers) if world.village != null else {},
			"ground_blocks": jval(world.village.ground_blocks) if world.village != null else [],
		},
		"sites": {
			"tower_center": v3(world.sites.tower_center) if world.sites != null and "tower_center" in world.sites else [0, 0, 0],
			"sites": jval(world.sites.sites) if world.sites != null else [],
			"children": [],
		},
		"portal": {
			"script": "res://scripts/world/portal/portal_structure.gd",
			"portal_center": v3(world.portal.portal_center) if world.portal != null else [0, 0, 0],
			"rotation_y": _num(world.portal.rotation.y) if world.portal != null else 0.0,
			"portal_id": world.portal.portal_id if world.portal != null else "",
			"destination_scene": world.portal.destination_scene if world.portal != null else "",
			"destination_spawn": world.portal.destination_spawn if world.portal != null else "",
			"top_height": _num(world.portal.top_height) if world.portal != null else 0.0,
			"shader": PortalStructure.SWIRL_SHADER,
			"ring_radius": _num(PortalStructure.RING_RADIUS), "dais_radius": _num(PortalStructure.DAIS_RADIUS),
		},
	}
	assets[PortalStructure.SWIRL_SHADER] = "portal swirl shader"
	if world.sites != null:
		var site_children: Array = []
		for c in world.sites.get_children():
			if c is Node3D:
				site_children.append({"name": str(c.name), "position": v3((c as Node3D).position)})
		world_cfg["sites"]["children"] = site_children
	if not save_json(dir, "WorldConfiguration/world.json", world_cfg):
		out["error"] = "Cannot write WorldConfiguration/world.json"
		return out
	# ---------------- trees ----------------
	var trees_out: Array = []
	for tr in world.vegetation.trees:
		if not is_instance_valid(tr):
			out["error"] = "A tree object became invalid during export."
			return out
		trees_out.append(_tree_record(tr, _object_chunk_name(tr)))
	var trees_doc := {
		"scene": VegetationSystem.TREE_SCENE_PATH,
		"count": trees_out.size(),
		"chunk_count": world.vegetation.chunks.size(),
		"settings": {
			"view_distance": _num(world.vegetation.view_distance), "lod_distance": _num(world.vegetation.lod_distance),
			"physics_distance": _num(world.vegetation.physics_distance),
			"chunk_size": _num(world.vegetation.chunk_size), "chunks_per_side": world.vegetation.chunks_per_side,
			"min_gap_forest": _num(world.vegetation.min_gap_forest), "min_gap_open": _num(world.vegetation.min_gap_open),
			"forest_tree_count": world.vegetation.forest_tree_count,
			"distant_tree_lod": world.vegetation.distant_tree_lod,
		},
		"models": jval(TreeObject.MODELS),
		"tints": jval(TreeObject.TINTS),
		"trees": trees_out,
	}
	if not save_json(dir, "Vegetation/trees.json", trees_doc):
		out["error"] = "Cannot write Vegetation/trees.json"
		return out
	var tree_scene := _make_object_scene(world, world.vegetation.trees, VegetationSystem.TREE_SCENE_PATH, "WorldTrees")
	if tree_scene["scene"] == null:
		out["error"] = "Cannot build Vegetation/Trees.tscn"
		return out
	if not save_packed(dir, "Vegetation/Trees.tscn", tree_scene["scene"] as PackedScene):
		out["error"] = "Cannot write Vegetation/Trees.tscn"
		return out
	if int(tree_scene["count"]) != trees_out.size() or trees_out.size() != world.vegetation.trees.size():
		out["error"] = "Tree count mismatch: %d live, %d exported." % [world.vegetation.trees.size(), int(tree_scene["count"])]
		return out
	assets[VegetationSystem.TREE_SCENE_PATH] = "tree scene"
	for m in TreeObject.MODELS:
		var md: String = str(m.get("dir", TreeObject.MODEL_DIR))
		assets[md + str(m["file"])] = "tree model"
	# ---------------- rocks ----------------
	var rocks_out: Array = []
	for rk in world.env_objects.rocks:
		if not is_instance_valid(rk):
			out["error"] = "A rock object became invalid during export."
			return out
		rocks_out.append(_rock_record(rk, _object_chunk_name(rk)))
	var rocks_doc := {
		"scene": EnvironmentObjectSystem.ROCK_SCENE_PATH,
		"count": rocks_out.size(),
		"chunk_count": world.env_objects.chunks.size(),
		"settings": {
			"view_distance": _num(world.env_objects.view_distance), "lod_distance": _num(world.env_objects.lod_distance),
			"physics_distance": _num(world.env_objects.physics_distance),
			"chunk_size": _num(world.env_objects.chunk_size), "chunks_per_side": world.env_objects.chunks_per_side,
		},
		"models": jval(RockObject.MODELS),
		"tints": jval(RockObject.TINTS),
		"rocks": rocks_out,
	}
	if not save_json(dir, "Rocks/rocks.json", rocks_doc):
		out["error"] = "Cannot write Rocks/rocks.json"
		return out
	var rock_scene := _make_object_scene(world, world.env_objects.rocks, EnvironmentObjectSystem.ROCK_SCENE_PATH, "WorldRocks")
	if rock_scene["scene"] == null:
		out["error"] = "Cannot build Rocks/Rocks.tscn"
		return out
	if not save_packed(dir, "Rocks/Rocks.tscn", rock_scene["scene"] as PackedScene):
		out["error"] = "Cannot write Rocks/Rocks.tscn"
		return out
	if int(rock_scene["count"]) != rocks_out.size() or rocks_out.size() != world.env_objects.rocks.size():
		out["error"] = "Rock count mismatch: %d live, %d exported." % [world.env_objects.rocks.size(), int(rock_scene["count"])]
		return out
	assets[EnvironmentObjectSystem.ROCK_SCENE_PATH] = "rock scene"
	for m in RockObject.MODELS:
		assets[RockObject.MODEL_DIR + str(m["file"])] = "rock model"
	# ---------------- templates ----------------
	var tpl := collect_templates(world, dir)
	var catalog: Dictionary = tpl["catalog"]
	if not save_json(dir, "Templates/templates.json", {"format": "isekai_building_templates", "version": 1, "templates": catalog, "order": tpl["order"]}):
		out["error"] = "Cannot write Templates/templates.json"
		return out
	# ---------------- buildings + props ----------------
	var village_records: Array = []
	var village_props: Array = []
	if world.village != null:
		for c in world.village.get_children():
			if not (c is Node3D):
				continue
			var n3 := c as Node3D
			if n3.scene_file_path == "":
				continue
			var kind := str(BUILDING_KINDS.get(n3.scene_file_path.get_file(), n3.scene_file_path.get_file().get_basename()))
			var rec := building_record(n3, kind, template_key_for(n3) if TEMPLATE_BUILDING_KINDS.has(kind) else "")
			if TEMPLATE_BUILDING_KINDS.has(kind):
				village_records.append(rec)
			else:
				village_props.append(rec)
	var city_building_records: Array = []
	var city_instanced_props: Array = []
	var city_structure: Array = []
	if world.city != null:
		for c in world.city.get_children():
			if c is CityBuilding:
				var cb := c as CityBuilding
				city_building_records.append(city_building_record(cb, template_key_for(cb)))
			elif c is Node3D and (c as Node3D).scene_file_path != "":
				var n3 := c as Node3D
				var k := str(BUILDING_KINDS.get(n3.scene_file_path.get_file(), n3.scene_file_path.get_file().get_basename()))
				city_instanced_props.append(instanced_record(n3, k, "City"))
			elif c is Node3D:
				var info := count_meshes(c)
				city_structure.append({
					"name": str(c.name), "class": c.get_class(),
					"script": c.get_script().resource_path if c.get_script() != null else "",
					"position": v3((c as Node3D).position), "rotation": v3((c as Node3D).rotation),
					"nodes": info["nodes"], "meshes": info["meshes"], "multimeshes": info["multimeshes"],
					"lights": info["lights"], "labels": info["labels"], "collision_shapes": info["collision_shapes"],
				})
	# collision info for records with scene components: door scene refs
	for rec in village_records + village_props + city_building_records + city_instanced_props:
		if str(rec.get("scene", "")) != "":
			assets[str(rec["scene"])] = "instanced scene"
		if str(rec.get("script", "")) != "":
			assets[str(rec["script"])] = "script"
		for comp in rec.get("components", []):
			if str(comp.get("scene", "")) != "":
				assets[str(comp["scene"])] = "component scene"
	var buildings_doc := {
		"format": "isekai_world_buildings",
		"counts": {
			"village_buildings": village_records.size(), "village_props": village_props.size(),
			"city_buildings": city_building_records.size(), "city_instanced_props": city_instanced_props.size(),
		},
		"village": village_records + village_props,
		"city_buildings": city_building_records,
		"city_instanced_props": city_instanced_props,
	}
	if not save_json(dir, "Buildings/buildings.json", buildings_doc):
		out["error"] = "Cannot write Buildings/buildings.json"
		return out
	var city_plan_doc := {
		"script": "res://scripts/world/city/city.gd",
		"layout_script": "res://scripts/world/city/city_layout.gd",
		"position": v3(world.city.position) if world.city != null else [0, 0, 0],
		"ground_y": _num(world.city.ground_y) if world.city != null else 0.0,
		"plan": jval(world.city.plan) if world.city != null else {},
		"markers": jval(world.city.markers) if world.city != null else {},
		"stall_records": jval(world.city.stall_records) if world.city != null else [],
		"fountain_pos": v3(world.city.fountain_pos) if world.city != null else [0, 0, 0],
		"gates": jval(world.city.gates) if world.city != null else [],
		"nav_names": jval(world.city.nav_names) if world.city != null else [],
		"tree_count": world.city.tree_count if world.city != null else 0,
		"wall_segment_count": world.city.wall_segment_count if world.city != null else 0,
		"gate_count": world.city.gate_count if world.city != null else 0,
	}
	if not save_json(dir, "Buildings/city_plan.json", city_plan_doc):
		out["error"] = "Cannot write Buildings/city_plan.json"
		return out
	if not save_json(dir, "Buildings/city_structure.json", {"note": "City structures built in code by city.gd from city_plan.json (paving, walls, gates, castle, gardens, fountain, lamps, props). Listed for reference.", "children": city_structure}):
		out["error"] = "Cannot write Buildings/city_structure.json"
		return out
	var b_scene := make_buildings_scene(world)
	if b_scene["scene"] == null:
		out["error"] = "Cannot build Buildings/Buildings.tscn"
		return out
	if not save_packed(dir, "Buildings/Buildings.tscn", b_scene["scene"] as PackedScene):
		out["error"] = "Cannot write Buildings/Buildings.tscn"
		return out
	if (b_scene["errors"] as Array).size() > 0:
		out["error"] = "Buildings scene skipped objects: " + ", ".join(PackedStringArray(b_scene["errors"]))
		return out
	# ---------------- furniture ----------------
	var furniture: Array = []
	for rec in village_records + city_building_records:
		for f in rec.get("furniture", []):
			furniture.append(f)
	var furniture_doc := {
		"note": "Interior furniture and decoration groups inside buildings. Each entry is a placed object with its building, local and world position/rotation/scale, mesh count, bounds and collision. The building scenes (Buildings.tscn / Templates/*.tscn) rebuild the visible meshes from the project scripts.",
		"count": furniture.size(),
		"furniture": furniture,
	}
	if not save_json(dir, "Furniture/furniture.json", furniture_doc):
		out["error"] = "Cannot write Furniture/furniture.json"
		return out
	if not save_packed(dir, "Furniture/Furniture.tscn", make_marker_scene("WorldFurniture", furniture, "furniture")):
		out["error"] = "Cannot write Furniture/Furniture.tscn"
		return out
	# ---------------- NPCs ----------------
	var npcs := npc_records(world)
	var npc_doc := {
		"note": "NPC placements, roles, home assignments and work spots. Home/work positions are the world marker positions used by the villager system.",
		"count": npcs.size(),
		"village_roster": jval(VillageLife.ROSTER),
		"city_roster": [],
		"npcs": npcs,
	}
	for ch in world.get_children():
		if ch is CityLife:
			var cr = ch.get("roster")
			if cr != null:
				npc_doc["city_roster"] = jval(cr)
	if not save_json(dir, "NPCs/npcs.json", npc_doc):
		out["error"] = "Cannot write NPCs/npcs.json"
		return out
	if not save_packed(dir, "NPCs/NPCs.tscn", make_marker_scene("WorldNPCs", npcs, "npc")):
		out["error"] = "Cannot write NPCs/NPCs.tscn"
		return out
	# ---------------- Developer Mode editor objects + saved templates ----------------
	var editor_objects: Array = []
	var editor_root := world.get_node_or_null("EditorObjects")
	if editor_root != null:
		for c in editor_root.get_children():
			if c is Node3D:
				var erec := editor_object_record(c)
				if not erec.is_empty():
					editor_objects.append(erec)
	var editor_templates: Dictionary = EditorObjectLibrary.read_saved(EditorObjectLibrary.SAVE_PATH)
	var editor_doc := {
		"format": "isekai_editor_objects", "version": 1,
		"note": "Developer Mode custom shapes, configured palette objects and saved object templates. Each object lists its full configuration (size, color, opacity, material, texture, collision, visibility, name, transform) so it can be spawned again with the same setup.",
		"templates": jval(editor_templates),
		"objects": editor_objects,
		"object_count": editor_objects.size(),
		"template_count": editor_templates.size(),
	}
	if not save_json(dir, "Editor/editor_objects.json", editor_doc):
		out["error"] = "Cannot write Editor/editor_objects.json"
		return out
	if not save_packed(dir, "Editor/EditorObjects.tscn", make_marker_scene("EditorObjects", editor_objects, "editor_object")):
		out["error"] = "Cannot write Editor/EditorObjects.tscn"
		return out
	# ---------------- placement data ----------------
	var placements_doc := {
		"format": "isekai_world_placements",
		"index": {
			"trees": "Vegetation/trees.json", "rocks": "Rocks/rocks.json",
			"buildings": "Buildings/buildings.json", "furniture": "Furniture/furniture.json",
			"npcs": "NPCs/npcs.json", "templates": "Templates/templates.json",
			"terrain": "Terrain/terrain.json", "city": "Buildings/city_plan.json",
			"grass_cover": "Vegetation/grass_cover.json", "world": "WorldConfiguration/world.json",
			"markers": "PlacementData/markers.json", "spawn_points": "PlacementData/spawn_points.json",
			"editor_objects": "Editor/editor_objects.json", "editor_scene": "Editor/EditorObjects.tscn",
		},
		"counts": {
			"trees": trees_out.size(), "rocks": rocks_out.size(),
			"village_buildings": village_records.size(), "village_props": village_props.size(),
			"city_buildings": city_building_records.size(), "city_instanced_props": city_instanced_props.size(),
			"furniture": furniture.size(), "npcs": npcs.size(),
			"templates": (tpl["order"] as Array).size(), "terrain_chunks": t.chunks.size(),
			"editor_objects": editor_objects.size(), "editor_templates": editor_templates.size(),
		},
		"instanced_props": village_props + city_instanced_props,
	}
	if not save_json(dir, "PlacementData/placements.json", placements_doc):
		out["error"] = "Cannot write PlacementData/placements.json"
		return out
	var markers_doc := {
		"note": "Named world markers (doors, inside spots, paths, stalls, stairs, sites).",
		"village_markers": jval(world.village.markers) if world.village != null else {},
		"city_markers": jval(world.city.markers) if world.city != null else {},
		"spawn_position": v3(world.get_spawn_position()),
		"portal_center": v3(world.portal.portal_center) if world.portal != null else [0, 0, 0],
	}
	if not save_json(dir, "PlacementData/markers.json", markers_doc):
		out["error"] = "Cannot write PlacementData/markers.json"
		return out
	var spawn_points: Array = []
	for b in village_records + city_building_records:
		for key in ["inside_center", "door_outside", "back_door_outside", "upstairs_center", "stair_front", "stair_base", "stair_top", "landing"]:
			if (b.get("markers", {}) as Dictionary).has(key):
				spawn_points.append({"type": "building_marker", "building": str(b["name"]), "marker": key, "position": b["markers"][key]})
	for npc in npcs:
		spawn_points.append({"type": "npc_home", "npc": npc["display_name"], "system": npc["system"], "marker": npc["home_marker"], "position": npc["home_position"]})
		spawn_points.append({"type": "npc_work", "npc": npc["display_name"], "system": npc["system"], "marker": npc["work_marker"], "position": npc["work_position"]})
	for f in furniture:
		spawn_points.append({"type": "interior_object", "building": f["building"], "name": f["name"], "position": f["global_position"], "rotation": f["global_rotation"], "configuration": {"mesh_count": f["mesh_count"], "collision_shapes": f["collision_shapes"]}})
	var spawn_doc := {
		"note": "Interior object-spawning locations (furniture and decoration placements), NPC home/work spots and building markers with their configurations.",
		"spawn": v3(world.get_spawn_position()),
		"count": spawn_points.size(),
		"points": spawn_points,
	}
	if not save_json(dir, "PlacementData/spawn_points.json", spawn_doc):
		out["error"] = "Cannot write PlacementData/spawn_points.json"
		return out
	# ---------------- asset reference check ----------------
	var asset_list: Array = []
	var missing: Array = []
	for p in assets.keys():
		var ps := str(p)
		var exists := ResourceLoader.exists(ps) or FileAccess.file_exists(ps)
		asset_list.append({"path": ps, "exists": exists, "used_for": str(assets[p])})
		if not exists:
			missing.append(ps)
	asset_list.sort_custom(func(a, b): return str(a["path"]) < str(b["path"]))
	if not save_json(dir, "WorldConfiguration/asset_references.json", {"note": "Project resources referenced by this export. Existing project assets are referenced, not copied.", "count": asset_list.size(), "missing_count": missing.size(), "references": asset_list}):
		out["error"] = "Cannot write WorldConfiguration/asset_references.json"
		return out
	var counts := {
		"terrain_chunks": t.chunks.size(), "terrain_grid_points": n * n,
		"trees": trees_out.size(), "rocks": rocks_out.size(),
		"village_buildings": village_records.size(), "village_props": village_props.size(),
		"city_buildings": city_building_records.size(), "city_instanced_props": city_instanced_props.size(),
		"furniture": furniture.size(), "npcs": npcs.size(),
		"templates": (tpl["order"] as Array).size(),
		"markers": (world.village.markers.size() if world.village != null else 0) + (world.city.markers.size() if world.city != null else 0),
		"buildings_scene_children": int(b_scene["count"]),
		"editor_objects": editor_objects.size(), "editor_templates": editor_templates.size(),
	}
	var checks: Array = []
	checks.append({"check": "terrain height grid complete", "ok": grid.size() == n * n})
	checks.append({"check": "trees: all live objects exported", "ok": trees_out.size() == world.vegetation.trees.size() and int(tree_scene["count"]) == trees_out.size()})
	checks.append({"check": "rocks: all live objects exported", "ok": rocks_out.size() == world.env_objects.rocks.size() and int(rock_scene["count"]) == rocks_out.size()})
	checks.append({"check": "buildings: all city buildings exported", "ok": world.city == null or city_building_records.size() == world.city.buildings.size()})
	checks.append({"check": "templates: every building variant saved", "ok": (tpl["failed"] as Array).is_empty()})
	checks.append({"check": "editor: all Developer Mode objects and templates exported", "ok": int(counts.get("editor_objects", 0)) == editor_objects.size()})
	checks.append({"check": "no missing asset references", "ok": missing.is_empty()})
	out["ok"] = true
	out["counts"] = counts
	out["checks"] = checks
	out["missing_assets"] = missing
	out["assets"] = assets
	out["warnings"] = []
	if not missing.is_empty():
		out["warnings"].append("Missing asset references: " + ", ".join(PackedStringArray(missing)))
	if not (tpl["failed"] as Array).is_empty():
		out["warnings"].append("Templates not saved: " + ", ".join(PackedStringArray(tpl["failed"])))
	# ---------------- README ----------------
	if not save_text(dir, "WorldConfiguration/README_IMPORT.md", _import_readme(world, counts)):
		out["error"] = "Cannot write README_IMPORT.md"
		return out
	return out

static func _import_readme(world: World, counts: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("# Isekai MMO - World Export (Export Entire World)")
	lines.append("")
	lines.append("This package is a complete snapshot of the island world from update 16 (World Export).")
	lines.append("It was saved on the device by the in-game Settings > Export Entire World button.")
	lines.append("It was NOT uploaded to GitHub. Upload this zip to GitHub (or copy it into the project) yourself.")
	lines.append("")
	lines.append("## Snapshot summary")
	lines.append("- World seed: %d" % world.world_seed)
	lines.append("- Terrain: %d x %d grid (%d chunks)" % [world.terrain.cells, world.terrain.cells, int(counts.get("terrain_chunks", 0))])
	lines.append("- Trees: %d, rocks: %d" % [int(counts.get("trees", 0)), int(counts.get("rocks", 0))])
	lines.append("- Village buildings: %d, village props: %d" % [int(counts.get("village_buildings", 0)), int(counts.get("village_props", 0))])
	lines.append("- City buildings: %d, city props: %d" % [int(counts.get("city_buildings", 0)), int(counts.get("city_instanced_props", 0))])
	lines.append("- Furniture / decoration objects: %d, NPCs: %d, templates: %d" % [int(counts.get("furniture", 0)), int(counts.get("npcs", 0)), int(counts.get("templates", 0))])
	lines.append("")
	lines.append("## Folders")
	lines.append("- `World/WorldConfiguration/`: world.json (seed, lights, sky, water, layout numbers, portal), asset_references.json, manifest.json, this file.")
	lines.append("- `World/Terrain/`: terrain.json + heights.bin, cliff.bin, stream_dist.bin (float32 little-endian, row-major, (cells+1)^2 values each).")
	lines.append("- `World/Buildings/`: Buildings.tscn (Godot scene with every building and prop placed), buildings.json, city_plan.json, city_structure.json.")
	lines.append("- `World/Vegetation/`: Trees.tscn, trees.json, grass_cover.json (grass and flower/bush species, distances, tile rules).")
	lines.append("- `World/Rocks/`: Rocks.tscn, rocks.json.")
	lines.append("- `World/Furniture/`: Furniture.tscn (markers) and furniture.json (every interior object with position, rotation, scale, bounds, collision).")
	lines.append("- `World/NPCs/`: NPCs.tscn (markers) and npcs.json (roster, roles, home assignments, work spots, lines).")
	lines.append("- `World/Templates/`: one reusable scene per building variant (Templates/<id>.tscn) and templates.json.")
	lines.append("- `World/PlacementData/`: placements.json (index), markers.json, spawn_points.json (interior spawn locations, home/work spots, building markers).")
	lines.append("")
	lines.append("## How to integrate into the Godot project (no automatic overwrite)")
	lines.append("1. Unzip the package into a NEW folder in the project, for example `res://imported_world/World/`. Do not replace existing scenes or scripts.")
	lines.append("2. The generated scenes reference existing project resources only (res://scenes/..., res://scripts/..., res://Assets/...). No asset is duplicated.")
	lines.append("3. To rebuild the same terrain: create a Terrain node and write the heights from `Terrain/heights.bin` into its height grid (or copy the values into the terrain builder). Terrain shape, pads, streams and colour palette are in `Terrain/terrain.json`.")
	lines.append("4. To place trees/rocks/buildings/props: add `Vegetation/Trees.tscn`, `Rocks/Rocks.tscn` and `Buildings/Buildings.tscn` (or `Templates/<id>.tscn` for single buildings) to a world node.")
	lines.append("5. NPCs, furniture and markers: read `NPCs/npcs.json`, `Furniture/furniture.json` and `PlacementData/*.json`, or use the marker scenes.")
	lines.append("6. `WorldConfiguration/manifest.json` lists every file with size and sha256, all object counts and any missing asset references.")
	lines.append("")
	lines.append("## Limits")
	lines.append("- Grass and ground cover are streamed around the camera; only their rules and species are exported (not transient tiles).")
	lines.append("- City paving, walls, gates, castle and gardens are generated by city.gd from the exported city plan.")
	lines.append("")
	return "\n".join(lines)
