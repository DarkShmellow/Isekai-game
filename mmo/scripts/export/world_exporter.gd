class_name WorldExporter
extends RefCounted
# Export Entire World / Export Building for the island world (World Export, update 16).
#
#   WorldExporter.export_entire_world(world, dest_id) -> Dictionary
#   WorldExporter.export_building(world, building, dest_id) -> Dictionary
#
# Both build a complete package with WorldExportBuilder, zip it with ZIPPacker, keep a
# copy in the app folder (user://exports) and copy the zip to the chosen accessible
# destination (Downloads / app external folder / custom folder). A clear error is
# returned when anything fails; success is reported only when the zip exists.
# Nothing is ever uploaded to GitHub automatically, and the live world is not changed.

const FORMAT := "isekai_world_export"
const BUILDING_FORMAT := "isekai_building_template"
const FORMAT_VERSION := 1
const EXPORTS_DIR := "user://exports"
const ANDROID_PACKAGE := "com.anotherworld.mmo"

# ----------------------------------------------------------- destinations ----

static func _is_android() -> bool:
	return OS.get_name() == "Android"

static func _user_dir(p: String) -> String:
	return ProjectSettings.globalize_path(p)

static func _path_display(p: String) -> String:
	if p.begins_with("user://") or p.begins_with("res://"):
		return ProjectSettings.globalize_path(p)
	return p

# Destination choices. Android: shared Downloads, app external folder (visible over USB
# / file transfer, no permission), app private folder (always works). Desktop: Downloads
# and the app folder.
static func destination_options() -> Array:
	var out: Array = []
	var dl := ""
	if _is_android():
		dl = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS, true)
		if dl == "":
			dl = "/storage/emulated/0/Download"
		out.append({"id": "downloads", "name": "Downloads folder", "dir": dl,
			"note": "Shared Downloads folder. Android may ask for file access; if the write is blocked, choose another destination."})
		var ext := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS, false)
		if ext == "":
			ext = "/storage/emulated/0/Android/data/%s/files/exports" % ANDROID_PACKAGE
		out.append({"id": "external", "name": "App shared folder (USB / file transfer)", "dir": ext,
			"note": "App folder on shared storage. No permission needed. Reach it with a file manager or USB."})
	else:
		dl = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		if dl == "":
			var home := OS.get_environment("HOME")
			if home != "":
				dl = home.path_join("Downloads")
		if dl == "":
			dl = _user_dir(EXPORTS_DIR)
		out.append({"id": "downloads", "name": "Downloads folder", "dir": dl, "note": "Your normal Downloads folder."})
	out.append({"id": "private", "name": "App folder (always works)", "dir": EXPORTS_DIR,
		"note": "Inside the app storage (user://exports). Always writable. Use the other folders to share the file easily."})
	for o in out:
		o["display"] = _path_display(str(o["dir"]))
	return out

static func resolve_destination(dest_id: String) -> Dictionary:
	var options := destination_options()
	for o in options:
		if str(o["id"]) == dest_id:
			return o
	if options.size() > 0:
		return options[0]
	return {"id": "private", "name": "App folder", "dir": EXPORTS_DIR, "display": _path_display(EXPORTS_DIR), "note": ""}

static func _write_failure_hint(dest: Dictionary) -> String:
	if _is_android() and (str(dest["id"]) == "downloads"):
		return "Android blocked writing to the shared Downloads folder. Choose the app shared folder or the app folder."
	return "Check the folder and storage space."

# -------------------------------------------------------- small utilities ----

static func _stamp() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d_%02d%02d%02d" % [int(d["year"]), int(d["month"]), int(d["day"]), int(d["hour"]), int(d["minute"]), int(d["second"])]

static func _sha256_file(path: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	while not f.eof_reached():
		var buf := f.get_buffer(1 << 20)
		if buf.size() > 0:
			ctx.update(buf)
	f.close()
	return ctx.finish().hex_encode()

static func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	var n := f.get_length()
	f.close()
	return n

static func _walk_files(abs_dir: String, rel_base: String) -> Array:
	var out: Array = []
	var stack: Array = [[abs_dir, rel_base]]
	while not stack.is_empty():
		var cur: Array = stack.pop_back()
		var dpath: String = str(cur[0])
		var rel: String = str(cur[1])
		var dir := DirAccess.open(dpath)
		if dir == null:
			continue
		var dirs := dir.get_directories()
		var files := dir.get_files()
		for fn in files:
			var r := fn if rel == "" else rel + "/" + fn
			out.append(r)
		for dn in dirs:
			stack.append([dpath.path_join(dn), dn if rel == "" else rel + "/" + dn])
	out.sort()
	return out

static func _remove_tree(path: String) -> void:
	var abs := WorldExportBuilder.abs_path(path)
	var dir := DirAccess.open(abs)
	if dir == null:
		return
	var dirs := dir.get_directories()
	var files := dir.get_files()
	for fn in files:
		DirAccess.remove_absolute(abs.path_join(fn))
	for dn in dirs:
		_remove_tree(abs.path_join(dn))
	DirAccess.remove_absolute(abs)

static func _zip_dir(zip_path: String, stage_dir: String, root_name: String) -> Dictionary:
	var stamp := _stamp()
	var files := _walk_files(WorldExportBuilder.abs_path(stage_dir.path_join(root_name)), root_name)
	var z := ZIPPacker.new()
	z.set_compression_level(6)
	var err := z.open(WorldExportBuilder.abs_path(zip_path))
	if err != OK:
		return {"ok": false, "error": "Cannot create the zip file (error %d)." % err, "file_count": 0}
	for rel in files:
		var src_abs := WorldExportBuilder.abs_path(stage_dir).path_join(str(rel))
		var bytes := FileAccess.get_file_as_bytes(src_abs)
		if bytes.is_empty() and _file_size(src_abs) > 0:
			z.close()
			return {"ok": false, "error": "Cannot read export file: " + str(rel), "file_count": 0}
		if z.start_file(str(rel)) != OK:
			z.close()
			return {"ok": false, "error": "Cannot add file to the zip: " + str(rel), "file_count": 0}
		z.write_file(bytes)
		z.close_file()
	z.close()
	if not FileAccess.file_exists(zip_path):
		return {"ok": false, "error": "The zip file was not created.", "file_count": 0}
	return {"ok": true, "error": "", "file_count": files.size()}

static func _copy_to_dir(src: String, dir_path: String, file_name: String) -> Dictionary:
	var dir_abs := WorldExportBuilder.abs_path(dir_path)
	if not WorldExportBuilder.ensure_dir(dir_abs):
		return {"ok": false, "error": "Cannot open or create the folder: " + dir_abs}
	var dst := dir_abs.path_join(file_name)
	var bytes := FileAccess.get_file_as_bytes(src)
	if bytes.is_empty():
		return {"ok": false, "error": "Cannot read the zip to copy it."}
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "Cannot write the file in this folder (error %d)." % FileAccess.get_open_error()}
	f.store_buffer(bytes)
	f.close()
	if not FileAccess.file_exists(dst) or _file_size(dst) != bytes.size():
		return {"ok": false, "error": "The copied file is missing or incomplete."}
	return {"ok": true, "error": "", "path": dst, "size": bytes.size()}

static func _base_result(kind: String) -> Dictionary:
	return {
		"ok": false, "kind": kind, "error": "", "zip_path": "", "display_path": "",
		"private_zip": "", "zip_name": "", "zip_size": 0, "zip_sha256": "", "file_count": 0,
		"dest_id": "", "dest_name": "", "counts": {}, "checks": [], "missing_assets": [],
		"warnings": [], "elapsed_ms": 0, "uploaded_to_github": false,
	}

# ------------------------------------------------------------- validation ----

static func validate_world(world) -> Dictionary:
	if world == null or not is_instance_valid(world):
		return {"ok": false, "error": "There is no island world to export. Open the island (not the dungeon) and try again."}
	if not (world is World):
		return {"ok": false, "error": "The current place is not the island world. Open the island and try again."}
	var w := world as World
	if w.terrain == null:
		return {"ok": false, "error": "World data is missing: the terrain system is not built."}
	var t := w.terrain
	if t.cells <= 0:
		return {"ok": false, "error": "World data is missing: terrain size is invalid."}
	var n := t.cells + 1
	var grid: PackedFloat32Array = t.get("_grid")
	if grid.size() != n * n:
		return {"ok": false, "error": "World data is incomplete: the terrain height grid has %d of %d points." % [grid.size(), n * n]}
	if t.chunks.size() == 0:
		return {"ok": false, "error": "World data is incomplete: the terrain chunks are not built yet."}
	if w.vegetation == null or w.env_objects == null:
		return {"ok": false, "error": "World data is missing: vegetation or rocks are not built."}
	if w.village == null or w.city == null:
		return {"ok": false, "error": "World data is missing: the village or the city is not built."}
	if w.water_system == null or w.streams == null or w.sites == null:
		return {"ok": false, "error": "World data is missing: water, streams or sites are not built."}
	if w.portal == null:
		return {"ok": false, "error": "World data is missing: the portal is not built."}
	return {"ok": true, "error": ""}

# ---------------------------------------------------------- export helpers ----

static func _finalize(res: Dictionary, stage_dir: String, root_name: String, zip_name: String, dest_id: String, opts: Dictionary) -> Dictionary:
	var exports_dir := EXPORTS_DIR
	if not WorldExportBuilder.ensure_dir(exports_dir):
		res["error"] = "Cannot create the app export folder (user://exports)."
		_remove_tree(stage_dir)
		return res
	var private_zip := exports_dir.path_join(zip_name)
	if FileAccess.file_exists(private_zip):
		DirAccess.remove_absolute(WorldExportBuilder.abs_path(private_zip))
	var zres := _zip_dir(private_zip, stage_dir, root_name)
	if not zres["ok"]:
		res["error"] = str(zres["error"])
		_remove_tree(stage_dir)
		return res
	var private_abs := WorldExportBuilder.abs_path(private_zip)
	res["private_zip"] = private_abs
	res["zip_name"] = zip_name
	res["file_count"] = int(zres["file_count"])
	if not bool(opts.get("keep_stage", false)):
		_remove_tree(stage_dir)
	# Choose the destination.
	var custom_dir := str(opts.get("custom_dir", ""))
	var final_abs := private_abs
	var chosen := {"id": "private", "name": "App folder", "dir": EXPORTS_DIR, "display": _path_display(EXPORTS_DIR)}
	if custom_dir != "":
		chosen = {"id": "custom", "name": "Chosen folder", "dir": custom_dir, "display": _path_display(custom_dir)}
		var cp := _copy_to_dir(private_abs, custom_dir, zip_name)
		if not cp["ok"]:
			res["zip_path"] = private_abs
			res["display_path"] = _path_display(EXPORTS_DIR) + "/" + zip_name
			res["dest_id"] = "custom"
			res["dest_name"] = "Chosen folder"
			res["error"] = "Export FAILED: could not save to %s. %s The package was kept in the app folder: %s" % [str(chosen["display"]), str(cp["error"]), res["display_path"]]
			return res
		final_abs = str(cp["path"])
	elif dest_id == "auto" or dest_id == "":
		# Try the accessible folders in order, then fall back to the always-writable app folder.
		var order: Array = []
		for o in destination_options():
			if str(o["id"]) != "private":
				order.append(o)
		order.append(resolve_destination("private"))
		var saved := false
		for o in order:
			if str(o["id"]) == "private":
				chosen = o
				final_abs = private_abs
				saved = true
				break
			var cp2 := _copy_to_dir(private_abs, str(o["dir"]), zip_name)
			if cp2["ok"]:
				chosen = o
				final_abs = str(cp2["path"])
				saved = true
				break
		if not saved:
			res["error"] = "Export FAILED: no folder was writable."
			return res
	else:
		chosen = resolve_destination(dest_id)
		if str(chosen["id"]) == "private":
			final_abs = private_abs
		else:
			var cp3 := _copy_to_dir(private_abs, str(chosen["dir"]), zip_name)
			if not cp3["ok"]:
				res["zip_path"] = private_abs
				res["display_path"] = _path_display(EXPORTS_DIR) + "/" + zip_name
				res["dest_id"] = str(chosen["id"])
				res["dest_name"] = str(chosen["name"])
				res["error"] = "Export FAILED: could not save to %s (%s). %s The package was kept in the app folder: %s" % [str(chosen["name"]), str(chosen["display"]), str(cp3["error"]), res["display_path"]]
				return res
			final_abs = str(cp3["path"])
	res["ok"] = true
	res["error"] = ""
	res["zip_path"] = final_abs
	if final_abs == private_abs:
		res["display_path"] = _path_display(EXPORTS_DIR) + "/" + zip_name
	else:
		res["display_path"] = final_abs
	res["dest_id"] = str(chosen["id"])
	res["dest_name"] = str(chosen["name"])
	res["zip_size"] = _file_size(final_abs)
	res["zip_sha256"] = _sha256_file(final_abs)
	return res

static func _manifest_entry(rel: String, abs_file: String) -> Dictionary:
	return {"path": rel, "size": _file_size(abs_file), "sha256": _sha256_file(abs_file)}

# ----------------------------------------------------- export entire world ----

static func export_entire_world(world, dest_id := "auto", opts := {}) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var res := _base_result("world")
	var v := validate_world(world)
	if not v["ok"]:
		res["error"] = str(v["error"])
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	var w := world as World
	var stamp := _stamp()
	var zip_name := "IsekaiWorldExport_" + stamp + ".zip"
	var stage := EXPORTS_DIR.path_join("_stage_world_" + stamp)
	if not WorldExportBuilder.ensure_dir(stage):
		res["error"] = "Cannot create the export staging folder."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	_remove_tree(stage)
	WorldExportBuilder.ensure_dir(stage)
	var built := WorldExportBuilder.write_world_package(stage, w)
	if not bool(built.get("ok", false)):
		_remove_tree(stage)
		res["error"] = "Export FAILED: " + str(built.get("error", "unknown error"))
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	var world_dir := stage.path_join("World")
	# File list with sizes and hashes for the manifest (manifest itself excluded).
	var files: Array = []
	for rel in _walk_files(WorldExportBuilder.abs_path(world_dir), "World"):
		if str(rel) == "World/WorldConfiguration/manifest.json":
			continue
		files.append(_manifest_entry(str(rel), WorldExportBuilder.abs_path(stage).path_join(str(rel))))
	var version := ""
	if FileAccess.file_exists("res://version.json"):
		var vt := FileAccess.get_file_as_string("res://version.json")
		var parsed = JSON.parse_string(vt)
		if parsed is Dictionary:
			version = str((parsed as Dictionary).get("version", ""))
	var manifest := {
		"format": FORMAT, "format_version": FORMAT_VERSION,
		"kind": "world", "zip_name": zip_name,
		"created_utc": Time.get_datetime_string_from_system(true),
		"created_local": Time.get_datetime_string_from_system(false),
		"game_version": version,
		"project": "Isekai MMO",
		"world_seed": w.world_seed,
		"counts": built.get("counts", {}),
		"checks": built.get("checks", []),
		"missing_assets": built.get("missing_assets", []),
		"warnings": built.get("warnings", []),
		"files": files,
		"uploaded_to_github": false,
		"note": "Saved on this device only. Upload the zip to GitHub yourself. Nothing was uploaded automatically.",
	}
	if not WorldExportBuilder.save_json(world_dir.path_join("WorldConfiguration"), "manifest.json", manifest):
		_remove_tree(stage)
		res["error"] = "Export FAILED: cannot write manifest.json."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	res["counts"] = built.get("counts", {})
	res["checks"] = built.get("checks", [])
	res["missing_assets"] = built.get("missing_assets", [])
	res["warnings"] = built.get("warnings", [])
	res = _finalize(res, stage, "World", zip_name, dest_id, opts)
	if res["ok"] and not (res["missing_assets"] as Array).is_empty():
		res["warnings"].append("Some asset references are missing: " + ", ".join(PackedStringArray(res["missing_assets"])))
	res["elapsed_ms"] = Time.get_ticks_msec() - t0
	return res

# ----------------------------------------------------------- export building ----

static func is_building(node) -> bool:
	if node == null or not is_instance_valid(node) or not (node is Node3D):
		return false
	if node is CityBuilding:
		return true
	var path := (node as Node3D).scene_file_path
	if path == "":
		return false
	return WorldExportBuilder.BUILDING_KINDS.has(path.get_file()) and WorldExportBuilder.TEMPLATE_BUILDING_KINDS.has(str(WorldExportBuilder.BUILDING_KINDS[path.get_file()]))

static func nearest_building(world, pos: Vector3) -> Node3D:
	if world == null or not (world is World):
		return null
	var w := world as World
	var cands: Array = []
	if w.city != null:
		for b in w.city.buildings:
			if is_instance_valid(b):
				cands.append(b)
	if w.village != null:
		for h in w.village.houses:
			cands.append(h)
		for h in w.village.two_storey_houses:
			cands.append(h)
		if w.village.blacksmith != null:
			cands.append(w.village.blacksmith)
		for s in w.village.market_stalls:
			cands.append(s)
	var best: Node3D = null
	var best_d := 1e20
	for c in cands:
		if not is_instance_valid(c):
			continue
		var n3 := c as Node3D
		var gp := n3.global_position if n3.is_inside_tree() else n3.position
		var d := Vector2(gp.x - pos.x, gp.z - pos.z).length()
		if d < best_d:
			best_d = d
			best = n3
	return best

static func export_building(world, building, dest_id := "auto", opts := {}) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var res := _base_result("building")
	if world == null or not is_instance_valid(world) or not (world is World):
		res["error"] = "Export FAILED: there is no island world to export from. Open the island and try again."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	if not is_building(building):
		res["error"] = "Export FAILED: no building is selected for export."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	var w := world as World
	var b := building as Node3D
	if not (w == b or w.is_ancestor_of(b)):
		res["error"] = "Export FAILED: that building is not part of the current world."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	var stamp := _stamp()
	var id := WorldExportBuilder.template_key_for(b)
	var kind := WorldExportBuilder.building_kind_of(b)
	var zip_name := "IsekaiBuildingExport_" + id + "_" + stamp + ".zip"
	var stage := EXPORTS_DIR.path_join("_stage_building_" + stamp)
	_remove_tree(stage)
	if not WorldExportBuilder.ensure_dir(stage.path_join("Building")):
		res["error"] = "Export FAILED: cannot create the export staging folder."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	var dir := stage.path_join("Building")
	var rec: Dictionary = {}
	if b is CityBuilding:
		rec = WorldExportBuilder.city_building_record(b as CityBuilding, id)
	else:
		rec = WorldExportBuilder.building_record(b, kind, id)
		rec["record_kind"] = rec.get("kind", "building")
		rec["kind"] = kind
		rec["parameters"] = rec.get("properties", {})
	rec["format"] = BUILDING_FORMAT
	rec["format_version"] = FORMAT_VERSION
	rec["template_id"] = id
	rec["exported_from"] = {"world_seed": w.world_seed, "game_version": _version_string()}
	rec["note"] = "Reusable building template. template.tscn is a Godot scene; it references the existing project scene/script (res://) and rebuilds the building and its interior furniture when added to a scene tree. No project file is overwritten."
	if not WorldExportBuilder.save_json(dir, "template.json", rec):
		_remove_tree(stage)
		res["error"] = "Export FAILED: cannot write template.json."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	if not WorldExportBuilder.save_template_scene(dir, "template.tscn", b, id):
		_remove_tree(stage)
		res["error"] = "Export FAILED: cannot save the building template scene."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	# asset references of this template
	var assets: Array = []
	var missing: Array = []
	var add_asset := func(p: String, use: String) -> void:
		if p == "":
			return
		for a in assets:
			if str(a["path"]) == p:
				return
		var ex := ResourceLoader.exists(p) or FileAccess.file_exists(p)
		assets.append({"path": p, "exists": ex, "used_for": use})
		if not ex:
			missing.append(p)
	if str(rec.get("scene", "")) != "":
		add_asset.call(str(rec["scene"]), "building scene")
	if str(rec.get("script", "")) != "":
		add_asset.call(str(rec["script"]), "building script")
	for comp in rec.get("components", []):
		if str(comp.get("scene", "")) != "":
			add_asset.call(str(comp["scene"]), "component scene")
		if str(comp.get("script", "")) != "":
			add_asset.call(str(comp["script"]), "component script")
	var readme := PackedStringArray()
	readme.append("# Isekai MMO - Building Export (Export Building)")
	readme.append("")
	readme.append("Reusable template of one building: **%s** (%s)" % [str(rec.get("name", "")), id])
	readme.append("- Building kind: %s" % kind)
	readme.append("- Source scene: %s" % str(rec.get("scene", "")))
	readme.append("- Source script: %s" % str(rec.get("script", "")))
	readme.append("- Saved on the device by Settings > Export Building. It was NOT uploaded to GitHub automatically.")
	readme.append("")
	readme.append("## Files")
	readme.append("- `Building/template.tscn`: reusable Godot scene (one building at the origin).")
	readme.append("- `Building/template.json`: all parameters, components, interior furniture, collision and markers.")
	readme.append("- `Building/manifest.json`: file list with sha256, counts and missing asset references.")
	readme.append("")
	readme.append("## Use")
	readme.append("Copy the `Building` folder into the Godot project (for example `res://imported_buildings/<name>/`) and instance `template.tscn`. Existing project files are not overwritten.")
	readme.append("")
	readme.append("This is separate from Export Entire World, which saves the whole island.")
	if not WorldExportBuilder.save_text(dir, "README.md", "\n".join(readme)):
		_remove_tree(stage)
		res["error"] = "Export FAILED: cannot write README.md."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	var files: Array = []
	for rel in _walk_files(WorldExportBuilder.abs_path(dir), "Building"):
		if str(rel) == "Building/manifest.json":
			continue
		files.append(_manifest_entry(str(rel), WorldExportBuilder.abs_path(stage).path_join(str(rel))))
	var counts := {
		"kind": kind, "template_id": id, "meshes": int(rec.get("component_counts", {}).get("meshes", 0)),
		"nodes": int(rec.get("component_counts", {}).get("nodes", 0)),
		"collision_shapes": int(rec.get("collision", {}).get("shape_count", 0)),
		"components": (rec.get("components", []) as Array).size(),
		"furniture": (rec.get("furniture", []) as Array).size(),
		"width": float(rec.get("parameters", {}).get("width", 0.0)),
		"depth": float(rec.get("parameters", {}).get("depth", 0.0)),
	}
	var manifest := {
		"format": BUILDING_FORMAT, "format_version": FORMAT_VERSION, "kind": "building",
		"zip_name": zip_name, "created_utc": Time.get_datetime_string_from_system(true),
		"game_version": _version_string(), "template_id": id,
		"counts": counts, "missing_assets": missing, "uploaded_to_github": false,
		"files": files,
		"note": "Saved on this device only. Upload the zip to GitHub yourself.",
	}
	if not WorldExportBuilder.save_json(dir, "manifest.json", manifest):
		_remove_tree(stage)
		res["error"] = "Export FAILED: cannot write manifest.json."
		res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return res
	res["counts"] = counts
	res["missing_assets"] = missing
	res["checks"] = [{"check": "template scene saved", "ok": true}, {"check": "no missing asset references", "ok": missing.is_empty()}]
	res["warnings"] = []
	if not missing.is_empty():
		res["warnings"].append("Missing asset references: " + ", ".join(PackedStringArray(missing)))
	res = _finalize(res, stage, "Building", zip_name, dest_id, opts)
	res["elapsed_ms"] = Time.get_ticks_msec() - t0
	return res

static func _version_string() -> String:
	if FileAccess.file_exists("res://version.json"):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://version.json"))
		if parsed is Dictionary:
			return str((parsed as Dictionary).get("version", ""))
	return ""
