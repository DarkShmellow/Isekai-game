extends SceneTree
# Headless checks for World Export (update 16): Export Entire World + Export Building.
# Run: godot --headless --path . --fixed-fps 60 --script res://tests/test_world_export.gd
# Covers: Settings buttons (separate Export Building / Export Entire World), destination
# choice, clear confirmation and failure messages, complete world package (terrain,
# trees, rocks, grass/cover rules, buildings, props, furniture, NPCs, markers, templates),
# generated Godot scenes that load again, template extraction, world left unchanged,
# missing asset detection, no duplicate project assets, no automatic GitHub upload claims.

const FPS := 60.0
var passed := 0
var failed := 0
var game: Node3D
var world: World
var sm: SettingsMenu
var tmp_root := ""
var stamp := ""

func _initialize() -> void:
	await run()

func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

func near(a: float, b: float, tol: float, label: String) -> void:
	check(absf(a - b) <= tol, "%s (%.4f vs %.4f)" % [label, a, b])

func v3_near(a: Array, b: Vector3, tol: float, label: String) -> bool:
	var ok: bool = absf(float(a[0]) - b.x) <= tol and absf(float(a[1]) - b.y) <= tol and absf(float(a[2]) - b.z) <= tol
	check(ok, "%s (%s vs %s)" % [label, str(a), str(b)])
	return ok

func live_furniture_count(b: Node3D) -> int:
	# Interior furniture pivots: plain Node3D children with no script and no instanced scene.
	var c := 0
	for ch in b.get_children():
		if ch is Node3D and ch.get_class() == "Node3D" and ch.get_script() == null and (ch as Node3D).scene_file_path == "":
			c += 1
	return c

func pframes(n: int) -> void:
	for i in n:
		await physics_frame

func proc_frames(n: int) -> void:
	for i in n:
		await process_frame

func touch_tap(pos: Vector2, index: int = 7) -> void:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.position = pos
	t.pressed = true
	root.push_input(t, true)
	var u := InputEventScreenTouch.new()
	u.index = index
	u.position = pos
	u.pressed = false
	root.push_input(u, true)

func zip_text(z: ZIPReader, entry: String) -> String:
	if not z.file_exists(entry):
		return ""
	return z.read_file(entry).get_string_from_utf8()

func zip_json(z: ZIPReader, entry: String):
	var t := zip_text(z, entry)
	if t == "":
		return null
	return JSON.parse_string(t)

func extract_zip(zip_path: String, dest: String) -> int:
	var z := ZIPReader.new()
	if z.open(zip_path) != OK:
		return -1
	var count := 0
	for entry in z.get_files():
		var full := dest.path_join(str(entry))
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(full.get_base_dir()))
		var f := FileAccess.open(full, FileAccess.WRITE)
		if f == null:
			continue
		f.store_buffer(z.read_file(str(entry)))
		f.close()
		count += 1
	z.close()
	return count

func wait_export(max_frames := 1200) -> void:
	var n := 0
	while sm.exporting and n < max_frames:
		await process_frame
		n += 1

func run() -> void:
	stamp = Time.get_datetime_string_from_system(true).replace(":", "").replace("-", "").replace(" ", "_").replace("T", "_")
	tmp_root = OS.get_temp_dir().path_join("isekai_world_export_test_" + stamp)
	DirAccess.make_dir_recursive_absolute(tmp_root)
	var cfg_path := "user://settings.cfg"
	var had_cfg := FileAccess.file_exists(cfg_path)
	var cfg_text := FileAccess.get_file_as_string(cfg_path) if had_cfg else ""
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await proc_frames(8)
	await pframes(20)
	world = game.world as World
	sm = game.settings_menu as SettingsMenu
	check(world != null and sm != null, "setup: game started on the island with the settings menu")
	if world != null and sm != null:
		await test_ui_flow()
		await test_validate_and_errors()
		await test_world_export()
		await test_building_export()
	finish(cfg_path, had_cfg, cfg_text)

func finish(cfg_path: String, had_cfg: bool, cfg_text: String) -> void:
	if game != null and is_instance_valid(game):
		root.remove_child(game)
		game.queue_free()
		await proc_frames(3)
	if had_cfg:
		var f := FileAccess.open(cfg_path, FileAccess.WRITE)
		if f != null:
			f.store_string(cfg_text)
			f.close()
	WorldExportBuilder_cleanup.call_deferred()
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func WorldExportBuilder_cleanup() -> void:
	WorldExportBuilder_cleanup_dir(tmp_root)
	WorldExportBuilder_cleanup_dir("user://export_verify_" + stamp)

func WorldExportBuilder_cleanup_dir(p: String) -> void:
	var abs := WorldExportBuilder.abs_path(p)
	var dir := DirAccess.open(abs)
	if dir == null:
		return
	for fn in dir.get_files():
		DirAccess.remove_absolute(abs.path_join(fn))
	for dn in dir.get_directories():
		var sub := abs.path_join(dn)
		var sd := DirAccess.open(sub)
		if sd != null:
			for fn2 in sd.get_files():
				DirAccess.remove_absolute(sub.path_join(fn2))
			for dn2 in sd.get_directories():
				var sub2 := sub.path_join(dn2)
				var sd2 := DirAccess.open(sub2)
				if sd2 != null:
					for fn3 in sd2.get_files():
						DirAccess.remove_absolute(sub2.path_join(fn3))
					for dn3 in sd2.get_directories():
						_rm_leaf(sub2.path_join(dn3))
					DirAccess.remove_absolute(sub2)
			DirAccess.remove_absolute(sub)
	DirAccess.remove_absolute(abs)

func _rm_leaf(abs: String) -> void:
	var d := DirAccess.open(abs)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(abs.path_join(f))
	for dn in d.get_directories():
		_rm_leaf(abs.path_join(dn))
	DirAccess.remove_absolute(abs)

# --------------------------------------------------------------- UI flow ----

func test_ui_flow() -> void:
	print("--- UI: Settings buttons, destination, export, confirmation ---")
	sm.set_open(true)
	await proc_frames(2)
	check(sm.is_open and sm.page == "settings", "settings menu opens on the settings page")
	var p := sm.panel_rect()
	check(p.position.x >= 0.0 and p.position.y >= 0.0 and p.end.x <= sm.size.x and p.end.y <= sm.size.y, "the taller settings panel still fits on the screen (%s in %s)" % [p, sm.size])
	var eb := sm.export_building_rect()
	var ew := sm.export_world_rect()
	var lod := sm.lod_toggle_rect()
	var close := sm.close_button_rect()
	check(eb.size.y >= 44.0 and ew.size.y >= 44.0 and eb.size.x >= 100.0 and ew.size.x >= 100.0, "Export Building and Export Entire World buttons are finger sized")
	check(eb.position.x >= p.position.x and ew.end.x <= p.end.x and eb.end.x <= ew.position.x, "the two export buttons sit inside the panel, side by side, separate")
	check(eb.position.y > lod.end.y and ew.position.y > lod.end.y and eb.end.y <= close.position.y and ew.end.y <= close.position.y, "export buttons sit below Distant Tree LOD and above Close")
	# Export Building opens its own page (separate from Export Entire World)
	touch_tap(eb.get_center(), 41)
	await proc_frames(2)
	check(sm.page == "export" and sm.export_kind == "building", "tapping Export Building opens the building export page")
	check(sm.export_result.is_empty() and not sm.exporting, "opening the page does not export anything by itself")
	check(sm.export_dest_options().size() >= 2, "the export page offers a destination choice (%d folders)" % sm.export_dest_options().size())
	touch_tap(close.get_center(), 42)
	await proc_frames(2)
	check(sm.page == "settings" and sm.is_open, "the bottom button is Back on the export page (returns to settings, menu stays open)")
	# Export Entire World flow with a chosen destination folder (test override)
	var tmp_ui := tmp_root.path_join("ui")
	DirAccess.make_dir_recursive_absolute(tmp_ui)
	sm.export_dir_override = tmp_ui
	touch_tap(ew.get_center(), 43)
	await proc_frames(2)
	check(sm.page == "export" and sm.export_kind == "world", "tapping Export Entire World opens the world export page")
	var opts := sm.export_dest_options()
	var chosen_i := 0
	for i in opts.size():
		if str((opts[i] as Dictionary)["id"]) == "downloads":
			chosen_i = i
	touch_tap(sm.export_dest_rect(chosen_i).get_center(), 44)
	await proc_frames(2)
	check(sm.export_dest == "downloads", "tapping a destination folder selects it")
	var ar := sm.export_action_rect()
	check(ar.size.y >= 44.0 and ar.end.x <= p.end.x and ar.position.y > sm.export_dest_rect(opts.size() - 1).end.y and ar.end.y < close.position.y, "the big export button fits between the destinations and Back")
	touch_tap(ar.get_center(), 45)
	await proc_frames(3)
	check(sm.exporting or not sm.export_result.is_empty(), "tapping Export Entire World starts the export")
	await wait_export()
	var r: Dictionary = sm.export_result
	check(not sm.exporting and bool(r.get("ok", false)), "the UI export finishes and reports success (%s)" % str(r.get("error", "")))
	check(str(r.get("zip_path", "")).begins_with(tmp_ui), "the zip is saved in the chosen destination folder (%s)" % str(r.get("zip_path", "")))
	check(FileAccess.file_exists(str(r.get("zip_path", ""))), "the exported zip file exists")
	check(str(r.get("zip_name", "")).begins_with("IsekaiWorldExport_") and str(r.get("zip_name", "")).ends_with(".zip"), "the world package has a clear name: %s" % str(r.get("zip_name", "")))
	check(int(r.get("zip_size", 0)) > 100000 and str(r.get("zip_sha256", "")).length() == 64, "the zip is not empty and has a sha256 hash")
	check(bool(r.get("uploaded_to_github", true)) == false, "the result says the file was NOT uploaded to GitHub automatically")
	var head := str(sm.export_status_lines[0]) if sm.export_status_lines.size() > 0 else ""
	check(head.begins_with("EXPORT COMPLETE"), "the menu shows a clear completion message: '%s'" % head)
	var all_status := "\n".join(sm.export_status_lines)
	check(all_status.find("Saved to:") >= 0 and all_status.find(str(r.get("zip_name", ""))) >= 0, "the completion message shows the file name and the folder")
	check(all_status.find("not uploaded") >= 0 or all_status.find("Nothing was uploaded") >= 0, "the message tells the user to upload the zip to GitHub themselves")
	# Export Building flow (same page, separate package)
	touch_tap(close.get_center(), 46)
	await proc_frames(2)
	check(sm.page == "settings" and sm.is_open, "Back returns to the settings page after the export")
	touch_tap(sm.export_building_rect().get_center(), 47)
	await proc_frames(2)
	check(sm.page == "export" and sm.export_kind == "building", "Export Building opens the building page again")
	var tmp_b := tmp_root.path_join("ui_building")
	DirAccess.make_dir_recursive_absolute(tmp_b)
	sm.export_dir_override = tmp_b
	touch_tap(sm.export_action_rect().get_center(), 48)
	await proc_frames(3)
	await wait_export()
	var rb: Dictionary = sm.export_result
	check(not sm.exporting and bool(rb.get("ok", false)), "Export Building finishes and reports success (%s)" % str(rb.get("error", "")))
	check(str(rb.get("kind", "")) == "building" and str(rb.get("zip_name", "")).begins_with("IsekaiBuildingExport_"), "Export Building makes its own separate package: %s" % str(rb.get("zip_name", "")))
	check(FileAccess.file_exists(str(rb.get("zip_path", ""))) and str(rb.get("zip_path", "")).begins_with(tmp_b), "the building template zip is saved in the chosen folder")
	var head2 := str(sm.export_status_lines[0]) if sm.export_status_lines.size() > 0 else ""
	check(head2.find("EXPORT COMPLETE") >= 0 and head2.find("Building") >= 0, "the building export shows its own completion message: '%s'" % head2)
	check(sm.export_status_lines.size() > 2 and "\n".join(sm.export_status_lines).find("(village_house") >= 0 or "\n".join(sm.export_status_lines).find("(city_") >= 0 or "\n".join(sm.export_status_lines).find("(market_stall") >= 0 or "\n".join(sm.export_status_lines).find("(blacksmith") >= 0 or "\n".join(sm.export_status_lines).find("(two_storey_house") >= 0 or "\n".join(sm.export_status_lines).find("(well") >= 0 or "\n".join(sm.export_status_lines).find("(farm_plot") >= 0, "the message names the exported building type")
	# working world must still be active after export
	check(world.is_inside_tree() and game.world == world and world.vegetation.trees.size() == 5200, "the working world is still loaded and unchanged after exporting")
	# Back, then close the settings menu
	touch_tap(sm.close_button_rect().get_center(), 49)
	await proc_frames(2)
	sm.export_dir_override = ""
	touch_tap(sm.close_button_rect().get_center(), 50)
	await proc_frames(2)
	check(not sm.is_open, "Close returns to gameplay")
	# Both buttons stay available after reopening
	sm.set_open(true)
	await proc_frames(2)
	check(sm.export_building_rect().size.x > 0.0 and sm.export_world_rect().size.x > 0.0 and sm.page == "settings", "Export Building and Export Entire World are both available whenever the menu opens")
	sm.set_open(false)
	await proc_frames(2)

# --------------------------------------------------- validation / errors ----

func test_validate_and_errors() -> void:
	print("--- validation and clear failure messages ---")
	var v0 := WorldExporter.validate_world(null)
	check(not bool(v0["ok"]) and str(v0["error"]).length() > 5, "no island world (for example in the dungeon) gives a clear error: %s" % str(v0["error"]))
	var v1 := WorldExporter.validate_world(Node3D.new())
	check(not bool(v1["ok"]) and str(v1["error"]).find("not the island") >= 0, "a non-world node is rejected with a clear error")
	var v2 := WorldExporter.validate_world(world)
	check(bool(v2["ok"]) and str(v2["error"]) == "", "the live island world passes validation")
	var d0 := WorldExporter.export_entire_world(null, "private")
	check(not bool(d0["ok"]) and str(d0["error"]).find("no island world") >= 0 and str(d0.get("zip_path", "")) == "", "exporting without a world fails clearly and reports no file")
	var b0 := WorldExporter.export_building(world, null, "private")
	check(not bool(b0["ok"]) and str(b0["error"]).find("Export FAILED") == 0 and str(b0["error"]).find("no building") >= 0, "exporting building with no building fails clearly")
	var b1 := WorldExporter.export_building(world, world.portal, "private")
	check(not bool(b1["ok"]) and str(b1["error"]).find("Export FAILED") == 0, "exporting a non-building node fails clearly")
	var b2 := WorldExporter.export_building(world, world.village.houses[0], "private", {"custom_dir": "/dev/null/not_a_folder"})
	check(not bool(b2["ok"]) and str(b2["error"]).find("Export FAILED") == 0 and str(b2["error"]).find("app folder") >= 0, "a destination that cannot be written fails clearly and does not report success: %s" % str(b2["error"]).substr(0, 90))
	check(FileAccess.file_exists(str(b2.get("private_zip", ""))) and str(b2.get("zip_path", "")) == str(b2.get("private_zip", "")), "on destination failure the zip is kept in the app folder and the reported path is not the broken folder")
	check(bool(b2.get("ok", true)) == false, "no success flag is set when the chosen destination failed")

# ------------------------------------------------------ Export Entire World ----

func test_world_export() -> void:
	print("--- Export Entire World: package contents ---")
	var tmp_w := tmp_root.path_join("world")
	DirAccess.make_dir_recursive_absolute(tmp_w)
	# snapshot live state before export to prove it is not changed
	var before_trees := world.vegetation.trees.size()
	var before_rocks := world.env_objects.rocks.size()
	var before_city_b := world.city.buildings.size()
	var before_village_markers := world.village.markers.size()
	var before_city_markers := world.city.markers.size()
	var before_h := world.terrain.height_at(123.0, -456.0)
	var before_h2 := world.terrain.height_at(-1234.0, 2222.0)
	var tree0: TreeObject = world.vegetation.trees[123]
	var rock0: RockObject = world.env_objects.rocks[77]
	var house0: VillageHouse = world.village.houses[0]
	var cb0: CityBuilding = world.city.buildings[0]
	var city_life: CityLife = null
	var village_life: VillageLife = null
	for ch in world.get_children():
		if ch is VillageLife:
			village_life = ch as VillageLife
		elif ch is CityLife:
			city_life = ch as CityLife
	var live_npcs := (village_life.npcs.size() if village_life != null else 0) + (city_life.npcs.size() if city_life != null else 0)
	var res := WorldExporter.export_entire_world(world, "private", {"custom_dir": tmp_w})
	check(bool(res.get("ok", false)), "Export Entire World succeeds (%s)" % str(res.get("error", "")))
	var zip_path := str(res.get("zip_path", ""))
	check(zip_path.begins_with(tmp_w) and FileAccess.file_exists(zip_path), "the world zip is written to the chosen folder")
	check(str(res.get("display_path", "")) == zip_path, "the result shows the accessible path: %s" % zip_path)
	check(int(res.get("zip_size", 0)) > 100000 and int(res.get("file_count", 0)) >= 35, "the package is complete (%d files, %.2f MB)" % [int(res.get("file_count", 0)), float(res.get("zip_size", 0)) / 1048576.0])
	check((res.get("missing_assets", []) as Array).is_empty(), "no asset reference is missing")
	check((res.get("checks", []) as Array).size() >= 6, "the manifest lists the export checks")
	var all_checks_ok := true
	for c in res.get("checks", []):
		if not bool((c as Dictionary).get("ok", false)):
			all_checks_ok = false
	check(all_checks_ok, "every export check passed")
	check(bool(res.get("uploaded_to_github", true)) == false, "the export result says it was not uploaded to GitHub")
	# inspect zip
	var z := ZIPReader.new()
	check(z.open(str(res.get("private_zip", ""))) == OK, "the zip can be opened again with ZIPReader")
	var entries := z.get_files() if z.open(str(res.get("private_zip", ""))) == OK else PackedStringArray()
	if entries.is_empty():
		z.open(str(res.get("private_zip", "")))
		entries = z.get_files()
	var required := [
		"World/WorldConfiguration/manifest.json", "World/WorldConfiguration/world.json",
		"World/WorldConfiguration/asset_references.json", "World/WorldConfiguration/README_IMPORT.md",
		"World/Terrain/terrain.json", "World/Terrain/heights.bin", "World/Terrain/cliff.bin", "World/Terrain/stream_dist.bin",
		"World/Buildings/Buildings.tscn", "World/Buildings/buildings.json", "World/Buildings/city_plan.json", "World/Buildings/city_structure.json",
		"World/Vegetation/Trees.tscn", "World/Vegetation/trees.json", "World/Vegetation/grass_cover.json",
		"World/Rocks/Rocks.tscn", "World/Rocks/rocks.json",
		"World/Furniture/Furniture.tscn", "World/Furniture/furniture.json",
		"World/NPCs/NPCs.tscn", "World/NPCs/npcs.json",
		"World/Templates/templates.json",
		"World/PlacementData/placements.json", "World/PlacementData/markers.json", "World/PlacementData/spawn_points.json",
	]
	var missing_entries: Array = []
	for rq in required:
		if not z.file_exists(rq):
			missing_entries.append(rq)
	check(missing_entries.is_empty(), "all required folders and files exist in the zip (%s)" % str(missing_entries))
	# no duplicated project assets
	var asset_dupes := 0
	for e in entries:
		var es := str(e)
		if es.begins_with("World/Assets/") or es.ends_with(".gltf") or es.ends_with(".png") or es.ends_with(".jpg"):
			asset_dupes += 1
	check(asset_dupes == 0, "no project asset is copied into the package (existing resources are referenced only)")
	# manifest
	var manifest: Dictionary = zip_json(z, "World/WorldConfiguration/manifest.json")
	check(manifest != null and str(manifest.get("format", "")) == "isekai_world_export" and int(manifest.get("format_version", 0)) == 1, "manifest.json has the export format and version")
	check(manifest != null and bool(manifest.get("uploaded_to_github", true)) == false and str(manifest.get("note", "")).find("GitHub") >= 0, "manifest.json states the zip was not uploaded to GitHub")
	var mcounts: Dictionary = manifest.get("counts", {}) if manifest != null else {}
	check(int(mcounts.get("trees", 0)) == before_trees and int(mcounts.get("rocks", 0)) == before_rocks, "manifest counts match the live world: %d trees, %d rocks" % [int(mcounts.get("trees", 0)), int(mcounts.get("rocks", 0))])
	check(int(mcounts.get("city_buildings", 0)) == before_city_b, "manifest count matches all %d city buildings" % int(mcounts.get("city_buildings", 0)))
	check(int(mcounts.get("village_buildings", 0)) == 12, "manifest lists all village buildings (%d)" % int(mcounts.get("village_buildings", 0)))
	check(int(mcounts.get("furniture", 0)) > 100, "manifest lists interior furniture objects (%d)" % int(mcounts.get("furniture", 0)))
	check(int(mcounts.get("npcs", 0)) == live_npcs and live_npcs == 28, "manifest lists all %d live NPCs" % int(mcounts.get("npcs", 0)))
	check(int(mcounts.get("templates", 0)) >= 10, "manifest lists reusable building templates (%d)" % int(mcounts.get("templates", 0)))
	# manifest file hashes
	var files_list: Array = manifest.get("files", []) if manifest != null else []
	check(files_list.size() >= 30, "manifest lists every exported file (%d)" % files_list.size())
	var hashes_ok := true
	var sample_checked := 0
	for fe in files_list:
		if sample_checked >= 6:
			break
		var rel := str((fe as Dictionary).get("path", ""))
		if rel == "World/Terrain/heights.bin" or rel == "World/Terrain/terrain.json" or rel == "World/Vegetation/trees.tscn" or rel == "World/Buildings/Buildings.tscn" or rel == "World/NPCs/npcs.json":
			if not z.file_exists(rel):
				hashes_ok = false
				continue
			var ctx := HashingContext.new()
			ctx.start(HashingContext.HASH_SHA256)
			ctx.update(z.read_file(rel))
			var h := ctx.finish().hex_encode()
			if h != str((fe as Dictionary).get("sha256", "")):
				hashes_ok = false
			sample_checked += 1
	check(hashes_ok and sample_checked >= 4, "manifest sha256 hashes match the files inside the zip (%d checked)" % sample_checked)
	# ---------------- terrain ----------------
	var tjson: Dictionary = zip_json(z, "World/Terrain/terrain.json")
	var cells := world.terrain.cells
	check(tjson != null and int(tjson.get("cells", 0)) == cells and int(tjson.get("grid_points", 0)) == (cells + 1) * (cells + 1), "terrain.json keeps the terrain grid size")
	var hbytes := z.read_file("World/Terrain/heights.bin")
	check(hbytes.size() == (cells + 1) * (cells + 1) * 4, "heights.bin holds every height point (%d bytes)" % hbytes.size())
	var n1 := cells + 1
	var grid_i := 0
	var spot_ok := 0
	for spot in [[0, 0], [n1 / 2, n1 / 2], [n1 - 1, n1 - 1], [137, 555], [640, 12]]:
		var ix := int(spot[0])
		var iz := int(spot[1])
		var off := (iz * n1 + ix) * 4
		var hv := hbytes.decode_float(off)
		var wx := -world.terrain.half_size + float(ix) * world.terrain.cell_size
		var wz := -world.terrain.half_size + float(iz) * world.terrain.cell_size
		if absf(hv - world.terrain.height_at(wx, wz)) < 0.01:
			spot_ok += 1
		grid_i += 1
	check(spot_ok == grid_i and grid_i == 5, "terrain heights match the live terrain at sample points (%d of %d)" % [spot_ok, grid_i])
	check(z.read_file("World/Terrain/cliff.bin").size() == (cells + 1) * (cells + 1) * 4 and z.read_file("World/Terrain/stream_dist.bin").size() == (cells + 1) * (cells + 1) * 4, "cliff and stream distance layers are exported too")
	check(tjson != null and (tjson.get("pads", []) as Array).size() == world.terrain.pads.size() and (tjson.get("streams", []) as Array).size() == world.terrain.stream_samples.size(), "terrain pads and streams are exported")
	check(tjson != null and str((tjson.get("material", {}) as Dictionary).get("ground_texture", "")) == Terrain.GROUND_TEXTURE_PATH, "terrain material keeps the existing project texture reference")
	check(tjson != null and (tjson.get("material", {}) as Dictionary).has("shader") and (tjson.get("material", {}) as Dictionary).has("shader_parameters"), "terrain shader and parameters are exported")
	check(v3_near(tjson.get("spawn_position", [0, 0, 0]), world.get_spawn_position(), 0.01, "terrain spawn point is preserved") if tjson != null else false, "")
	# ---------------- grass / cover ----------------
	var gc: Dictionary = zip_json(z, "World/Vegetation/grass_cover.json")
	check(gc != null and (gc.get("grass", {}) as Dictionary).has("tile_size") and (gc.get("grass", {}) as Dictionary).has("clusters_per_tile"), "grass painting configuration is exported")
	check(gc != null and (gc.get("ground_cover", {}) as Dictionary).has("species") and ((gc.get("ground_cover", {}) as Dictionary).get("species", []) as Array).size() == GroundCover.SPECIES.size(), "flower/bush/grass species list is exported (%d species)" % GroundCover.SPECIES.size())
	check(gc != null and int((gc.get("ground_cover", {}) as Dictionary).get("seed", 0)) == world.world_seed + 53, "ground cover seed is preserved")
	# ---------------- world configuration ----------------
	var wcfg: Dictionary = zip_json(z, "World/WorldConfiguration/world.json")
	check(wcfg != null and int(wcfg.get("world_seed", 0)) == world.world_seed and str(wcfg.get("dimension_id", "")) == world.dimension_id, "world configuration keeps the seed and dimension")
	check(wcfg != null and (wcfg.get("sun", {}) as Dictionary).has("light_energy") and (wcfg.get("environment", {}) as Dictionary).size() > 3, "sun, fill light and sky environment are exported")
	check(wcfg != null and v3_near((wcfg.get("portal", {}) as Dictionary).get("portal_center", [0, 0, 0]), world.portal.portal_center, 0.01, "portal placement is preserved") if wcfg != null else false, "")
	var vl: Dictionary = (wcfg.get("world_layout", {}) as Dictionary) if wcfg != null else {}
	check(vl.has("VILLAGE_SITE") and vl.has("PORTAL_SITE") and (vl.get("VILLAGE_SITE", {}) as Dictionary).has("x") and (vl.get("VILLAGE_SITE", {}) as Dictionary).has("y"), "world layout numbers are exported")
	# ---------------- trees ----------------
	var tj: Dictionary = zip_json(z, "World/Vegetation/trees.json")
	var tlist: Array = tj.get("trees", []) if tj != null else []
	check(tj != null and tlist.size() == before_trees, "trees.json contains every tree (%d)" % tlist.size())
	var t_by_name := {}
	for tr in tlist:
		t_by_name[str((tr as Dictionary).get("name", ""))] = tr
	var t0: Dictionary = t_by_name.get(str(tree0.name), {})
	check(not t0.is_empty() and str(t0.get("name", "")) == str(tree0.name), "tree entries keep their object names")
	check(not t0.is_empty() and int(t0.get("model_index", -1)) == tree0.model_index and int(t0.get("variant", -1)) == tree0.variant and int(t0.get("tint_index", -1)) == tree0.tint_index, "tree model, variant and tint are preserved")
	check(not t0.is_empty() and absf(float(t0.get("size_scale", 0.0)) - tree0.size_scale) < 0.0001, "tree scale is preserved")
	check(not t0.is_empty() and v3_near(t0.get("position", [0, 0, 0]), tree0.position, 0.001, "tree position is preserved") if not t0.is_empty() else false, "")
	check(not t0.is_empty() and absf(float((t0.get("rotation", [0, 0, 0]) as Array)[1]) - tree0.rotation.y) < 0.0001, "tree rotation is preserved")
	check(not t0.is_empty() and (t0.get("resource_yields", {}) as Dictionary).has("wood") and int(t0.get("collision_layer", -1)) == tree0.collision_layer, "tree data (yields, collision layer) is preserved")
	# ---------------- rocks ----------------
	var rj: Dictionary = zip_json(z, "World/Rocks/rocks.json")
	var rlist: Array = rj.get("rocks", []) if rj != null else []
	check(rj != null and rlist.size() == before_rocks, "rocks.json contains every rock (%d)" % rlist.size())
	var r_by_name := {}
	for rr in rlist:
		r_by_name[str((rr as Dictionary).get("name", ""))] = rr
	var r0: Dictionary = r_by_name.get(str(rock0.name), {})
	check(not r0.is_empty() and int(r0.get("model_index", -1)) == rock0.model_index and int(r0.get("tint_index", -1)) == rock0.tint_index and absf(float(r0.get("size_scale", 0.0)) - rock0.size_scale) < 0.0001, "rock model, tint and scale are preserved")
	check(not r0.is_empty() and v3_near(r0.get("position", [0, 0, 0]), rock0.position, 0.001, "rock position is preserved") if not r0.is_empty() else false, "")
	check(not r0.is_empty() and absf(float((r0.get("rotation", [0, 0, 0]) as Array)[1]) - rock0.rotation.y) < 0.0001, "rock rotation is preserved")
	var hull_pts := 0
	var rock0_col := rock0.get_node_or_null("RockShape") as CollisionShape3D
	if rock0_col != null and rock0_col.shape is ConvexPolygonShape3D:
		hull_pts = (rock0_col.shape as ConvexPolygonShape3D).points.size()
	check(not r0.is_empty() and hull_pts >= 8 and int((r0.get("collision", {}) as Dictionary).get("points", 0)) == hull_pts, "rock collision hull is recorded (%d points)" % hull_pts)
	# ---------------- buildings ----------------
	var bj: Dictionary = zip_json(z, "World/Buildings/buildings.json")
	check(bj != null and (bj.get("village", []) as Array).size() == 44, "buildings.json lists all village buildings and props (%d)" % ((bj.get("village", []) as Array).size() if bj != null else 0))
	check(bj != null and (bj.get("city_buildings", []) as Array).size() == before_city_b, "buildings.json lists all city buildings (%d)" % ((bj.get("city_buildings", []) as Array).size() if bj != null else 0))
	var h_rec: Dictionary = {}
	for rec in (bj.get("village", []) if bj != null else []):
		if str((rec as Dictionary).get("name", "")) == str(house0.name):
			h_rec = rec
	check(not h_rec.is_empty() and str(h_rec.get("scene", "")) == house0.scene_file_path, "the village house keeps its scene reference")
	check(not h_rec.is_empty() and v3_near(h_rec.get("position", [0, 0, 0]), house0.position, 0.001, "village house position is preserved") if not h_rec.is_empty() else false, "")
	check(not h_rec.is_empty() and absf(float((h_rec.get("properties", {}) as Dictionary).get("width", 0.0)) - house0.width) < 0.001 and absf(float((h_rec.get("properties", {}) as Dictionary).get("depth", 0.0)) - house0.depth) < 0.001, "village house dimensions are preserved")
	check(not h_rec.is_empty() and (h_rec.get("properties", {}) as Dictionary).get("wall_color", {}) is Dictionary and absf(float((h_rec.get("properties", {}) as Dictionary).get("wall_color", {}).get("r", 0.0)) - house0.wall_color.r) < 0.001, "village house colours are preserved")
	check(not h_rec.is_empty() and int((h_rec.get("collision", {}) as Dictionary).get("shape_count", 0)) > 0, "village house collision information is recorded")
	var has_door_comp := false
	for comp in (h_rec.get("components", []) if not h_rec.is_empty() else []):
		if str((comp as Dictionary).get("scene", "")).find("door.tscn") >= 0:
			has_door_comp = true
	check(has_door_comp, "village house components list the door scene (reusable component reference)")
	var cb_rec: Dictionary = {}
	for rec in (bj.get("city_buildings", []) if bj != null else []):
		if str((rec as Dictionary).get("name", "")) == str(cb0.name):
			cb_rec = rec
	check(not cb_rec.is_empty() and str(cb_rec.get("kind", "")) == "city_building" and str((cb_rec.get("parameters", {}) as Dictionary).get("building_id", "")) == cb0.building_id, "city building keeps its id and configuration")
	check(not cb_rec.is_empty() and absf(float((cb_rec.get("parameters", {}) as Dictionary).get("width", 0.0)) - cb0.width) < 0.001 and int((cb_rec.get("parameters", {}) as Dictionary).get("floors", 0)) == cb0.floors and int((cb_rec.get("parameters", {}) as Dictionary).get("style", -1)) == cb0.style, "city building size, floors and style are preserved")
	check(not cb_rec.is_empty() and v3_near(cb_rec.get("position", [0, 0, 0]), cb0.position, 0.001, "city building position is preserved") if not cb_rec.is_empty() else false, "")
	check(not cb_rec.is_empty() and absf(float((cb_rec.get("rotation", [0, 0, 0]) as Array)[1]) - cb0.rotation.y) < 0.0001, "city building rotation is preserved")
	check(not cb_rec.is_empty() and absf(float((cb_rec.get("parameters", {}) as Dictionary).get("wall_color", {}).get("g", 0.0)) - cb0.wall_color.g) < 0.001 and absf(float((cb_rec.get("parameters", {}) as Dictionary).get("roof_color", {}).get("b", 0.0)) - cb0.roof_color.b) < 0.001, "city building wall and roof colours are preserved")
	check(not cb_rec.is_empty() and int((cb_rec.get("collision", {}) as Dictionary).get("shape_count", 0)) > 0 and int((cb_rec.get("component_counts", {}) as Dictionary).get("meshes", 0)) > 30, "city building collision and component counts are recorded")
	check(not cb_rec.is_empty() and (cb_rec.get("markers", {}) as Dictionary).has("inside_center") and (cb_rec.get("markers", {}) as Dictionary).has("door_outside"), "city building markers (inside center, door) are preserved")
	check(not cb_rec.is_empty() and (cb_rec.get("furniture", []) as Array).size() == live_furniture_count(cb0) and live_furniture_count(cb0) >= 1, "city building furniture count matches the live building (%d)" % ((cb_rec.get("furniture", []) as Array).size() if not cb_rec.is_empty() else -1))
	check(bj != null and (bj.get("city_instanced_props", []) as Array).size() >= 4, "city stalls and props are listed (%d)" % ((bj.get("city_instanced_props", []) as Array).size() if bj != null else 0))
	# ---------------- furniture ----------------
	var fj: Dictionary = zip_json(z, "World/Furniture/furniture.json")
	var flist: Array = fj.get("furniture", []) if fj != null else []
	check(fj != null and flist.size() == int(mcounts.get("furniture", -1)) and flist.size() > 100, "furniture.json lists every interior object (%d)" % flist.size())
	var furn_ok := 0
	var furn_bad := 0
	for fr in flist:
		var f: Dictionary = fr
		if int(f.get("mesh_count", 0)) >= 1 and (f.get("bounds", {}) as Dictionary).get("has_bounds", false) and str(f.get("building", "")) != "" and (f.get("position", []) as Array).size() == 3 and (f.get("global_position", []) as Array).size() == 3:
			furn_ok += 1
		else:
			furn_bad += 1
	check(furn_ok == flist.size() and furn_bad == 0, "every furniture entry has a building, position, mesh and bounds (%d ok, %d bad)" % [furn_ok, furn_bad])
	var interiors := 0
	for fr in flist:
		if str((fr as Dictionary).get("building", "")) == str(house0.name):
			interiors += 1
	check(interiors >= 2, "village house interior furniture is listed (%d objects in %s)" % [interiors, house0.name])
	# ---------------- NPCs ----------------
	var nj: Dictionary = zip_json(z, "World/NPCs/npcs.json")
	var nlist: Array = nj.get("npcs", []) if nj != null else []
	check(nj != null and nlist.size() == live_npcs and live_npcs == 28, "npcs.json lists all %d NPCs" % nlist.size())
	check(nj != null and (nj.get("village_roster", []) as Array).size() == 8 and (nj.get("city_roster", []) as Array).size() == 20, "village and city rosters are exported")
	var npc_named := {}
	for nrec in nlist:
		npc_named[str((nrec as Dictionary).get("display_name", ""))] = nrec
	var mira: Dictionary = npc_named.get("Mira", {})
	check(not mira.is_empty() and str(mira.get("role", "")) == "innkeeper" and str(mira.get("home_marker", "")) == "house_4_inside" and str(mira.get("work_marker", "")) == "market_2", "NPC role, home assignment and work spot are preserved (Mira)")
	check(not mira.is_empty() and (mira.get("lines", []) as Array).size() == 3, "NPC dialogue lines are preserved")
	check(not mira.is_empty() and v3_near(mira.get("home_position", [0, 0, 0]), world.village.markers["house_4_inside"], 0.001, "NPC home position is preserved") if not mira.is_empty() else false, "")
	check(not mira.is_empty() and absf(float(mira.get("stay_at_work", 0.0)) - 30.0) < 0.001 and (mira.get("position", []) as Array).size() == 3, "NPC wait times and placement are preserved")
	var city_npcs := 0
	for nrec in nlist:
		if str((nrec as Dictionary).get("system", "")) == "city" and (nrec as Dictionary).get("home_marker", "") != "":
			city_npcs += 1
	check(city_npcs == 20, "all 20 city NPCs keep a home assignment (%d)" % city_npcs)
	# ---------------- markers / placements ----------------
	var mk: Dictionary = zip_json(z, "World/PlacementData/markers.json")
	check(mk != null and (mk.get("village_markers", {}) as Dictionary).size() == before_village_markers and (mk.get("city_markers", {}) as Dictionary).size() == before_city_markers, "markers.json keeps every village and city marker (%d + %d)" % [(mk.get("village_markers", {}) as Dictionary).size() if mk != null else 0, (mk.get("city_markers", {}) as Dictionary).size() if mk != null else 0])
	check(mk != null and v3_near(mk.get("spawn_position", [0, 0, 0]), world.get_spawn_position(), 0.001, "world spawn point is preserved") if mk != null else false, "")
	var pl: Dictionary = zip_json(z, "World/PlacementData/placements.json")
	check(pl != null and str(pl.get("format", "")) == "isekai_world_placements" and int((pl.get("counts", {}) as Dictionary).get("trees", 0)) == before_trees, "placements.json indexes all placement data")
	var sp: Dictionary = zip_json(z, "World/PlacementData/spawn_points.json")
	var splist: Array = sp.get("points", []) if sp != null else []
	var sp_types := {"building_marker": 0, "npc_home": 0, "npc_work": 0, "interior_object": 0}
	for s in splist:
		var tp := str((s as Dictionary).get("type", ""))
		if sp_types.has(tp):
			sp_types[tp] = int(sp_types[tp]) + 1
	check(sp != null and int(sp_types["interior_object"]) == flist.size(), "spawn_points.json has an interior object-spawning location for every furniture object (%d)" % int(sp_types["interior_object"]))
	check(int(sp_types["npc_home"]) == live_npcs and int(sp_types["npc_work"]) == live_npcs, "spawn_points.json has home and work spots for every NPC")
	check(int(sp_types["building_marker"]) >= 40, "spawn_points.json has building markers (inside, doors, stairs) (%d)" % int(sp_types["building_marker"]))
	# ---------------- asset references ----------------
	var ar: Dictionary = zip_json(z, "World/WorldConfiguration/asset_references.json")
	check(ar != null and int(ar.get("missing_count", -1)) == 0 and (ar.get("references", []) as Array).size() >= 30, "asset_references.json lists existing project resources (%d)" % ((ar.get("references", []) as Array).size() if ar != null else 0))
	var refs_ok := true
	for r in (ar.get("references", []) if ar != null else []):
		var pth := str((r as Dictionary).get("path", ""))
		var ex := ResourceLoader.exists(pth) or FileAccess.file_exists(pth)
		if ex != bool((r as Dictionary).get("exists", false)):
			refs_ok = false
	check(refs_ok, "every asset reference exists flag matches the project (missing references are detected)")
	z.close()
	# ---------------- generated scenes load again ----------------
	var verify := "user://export_verify_" + stamp
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(verify))
	var extracted := extract_zip(str(res.get("private_zip", "")), verify)
	check(extracted >= 35, "the zip extracts again (%d files)" % extracted)
	var wdir := verify.path_join("World")
	await verify_world_scenes(wdir, before_trees, before_rocks, before_city_b, house0, cb0, live_npcs, int(mcounts.get("furniture", 0)))
	# ---------------- world unchanged ----------------
	check(world.vegetation.trees.size() == before_trees and world.env_objects.rocks.size() == before_rocks and world.city.buildings.size() == before_city_b, "the live world keeps all trees, rocks and buildings after export")
	check(world.village.markers.size() == before_village_markers and world.city.markers.size() == before_city_markers, "the live world keeps all markers after export")
	check(absf(world.terrain.height_at(123.0, -456.0) - before_h) < 0.00001 and absf(world.terrain.height_at(-1234.0, 2222.0) - before_h2) < 0.00001, "the live terrain heights are not changed by export")
	check(world.is_inside_tree() and world.vegetation.trees.has(tree0) and is_instance_valid(tree0) and is_instance_valid(rock0), "live objects are still valid and active after export")
	check((village_life.npcs.size() if village_life != null else -1) == 8 and (city_life.npcs.size() if city_life != null else -1) == 20, "NPCs stay in the live world after export")

func verify_world_scenes(wdir: String, n_trees: int, n_rocks: int, n_city: int, house0: VillageHouse, cb0: CityBuilding, n_npcs: int, n_furniture: int) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	# Trees scene
	var tp := await load_scene_from(wdir.path_join("Vegetation/Trees.tscn"))
	check(tp != null, "Vegetation/Trees.tscn is a valid Godot scene")
	if tp != null:
		var tn := tp.instantiate()
		holder.add_child(tn)
		await process_frame
		check(tn.get_child_count() == n_trees, "Trees.tscn places all %d trees" % tn.get_child_count())
		var t0 := tn.get_child(123) as TreeObject
		check(t0 != null and t0 is TreeObject and t0.model_index == world.vegetation.trees[123].model_index and absf(t0.size_scale - world.vegetation.trees[123].size_scale) < 0.0001, "Trees.tscn keeps tree model and scale")
		check(t0 != null and t0.position.distance_to(world.vegetation.trees[123].position) < 0.001 and absf(t0.rotation.y - world.vegetation.trees[123].rotation.y) < 0.0001, "Trees.tscn keeps tree position and rotation")
		check(t0 != null and t0.near_node != null and t0.shape_node != null, "instanced trees rebuild their model and trunk collision")
		tn.queue_free()
		await process_frame
	# Rocks scene
	var rp := await load_scene_from(wdir.path_join("Rocks/Rocks.tscn"))
	check(rp != null, "Rocks/Rocks.tscn is a valid Godot scene")
	if rp != null:
		var rn := rp.instantiate()
		holder.add_child(rn)
		await process_frame
		check(rn.get_child_count() == n_rocks, "Rocks.tscn places all %d rocks" % rn.get_child_count())
		var r0 := rn.get_child(77) as RockObject
		var r0_col := r0.get_node_or_null("RockShape") as CollisionShape3D if r0 != null else null
		check(r0 != null and r0 is RockObject and r0.model_index == world.env_objects.rocks[77].model_index and r0_col != null and r0_col.shape is ConvexPolygonShape3D and (r0_col.shape as ConvexPolygonShape3D).points.size() >= 8, "Rocks.tscn keeps model and rebuilds convex collision")
		check(r0 != null and r0.position.distance_to(world.env_objects.rocks[77].position) < 0.001, "Rocks.tscn keeps rock position")
		rn.queue_free()
		await process_frame
	# Buildings scene
	var bp := await load_scene_from(wdir.path_join("Buildings/Buildings.tscn"))
	check(bp != null, "Buildings/Buildings.tscn is a valid Godot scene")
	if bp != null:
		var bn := bp.instantiate()
		holder.add_child(bn)
		await process_frame
		check(bn.get_child_count() == n_city + 44 + 12 - 12 + 12, "Buildings.tscn places all buildings and props (%d)" % bn.get_child_count())
		var built_bad := 0
		var city_count := 0
		var house_rebuilt: VillageHouse = null
		var cb_rebuilt: CityBuilding = null
		for c in bn.get_children():
			if c is CityBuilding:
				city_count += 1
				var cbb := c as CityBuilding
				if cbb.door == null or cbb.get_child_count() < 20 or cbb.furniture_count < 1:
					built_bad += 1
				if str(cbb.name) == str(cb0.name):
					cb_rebuilt = cbb
			elif c.get_child_count() == 0:
				built_bad += 1
			else:
				if str(c.name) == str(house0.name):
					house_rebuilt = c as VillageHouse
		check(city_count == n_city, "Buildings.tscn has all %d city buildings" % city_count)
		check(built_bad == 0, "every building in Buildings.tscn rebuilds its parts (%d bad)" % built_bad)
		check(cb_rebuilt != null and cb_rebuilt.building_id == cb0.building_id and absf(cb_rebuilt.width - cb0.width) < 0.001 and cb_rebuilt.get_child_count() == cb0.get_child_count(), "a city building rebuilds with the same size and parts (%d vs %d children)" % [cb_rebuilt.get_child_count() if cb_rebuilt != null else -1, cb0.get_child_count()])
		check(cb_rebuilt != null and cb_rebuilt.furniture_count == cb0.furniture_count and absf(cb_rebuilt.rotation.y - cb0.rotation.y) < 0.0001, "a city building rebuilds the same furniture and rotation")
		check(house_rebuilt != null and absf(house_rebuilt.width - house0.width) < 0.001 and absf(house_rebuilt.depth - house0.depth) < 0.001 and house_rebuilt.get_child_count() == house0.get_child_count(), "a village house rebuilds with the same size and parts")
		check(house_rebuilt != null and house_rebuilt.door != null and house_rebuilt.door.is_inside_tree(), "the village house door component is rebuilt")
		bn.queue_free()
		await process_frame
	# marker scenes
	var fp := await load_scene_from(wdir.path_join("Furniture/Furniture.tscn"))
	check(fp != null, "Furniture/Furniture.tscn is a valid Godot scene")
	if fp != null:
		var fn := fp.instantiate()
		holder.add_child(fn)
		await process_frame
		check(fn.get_child_count() == n_furniture, "Furniture.tscn has one marker per furniture object (%d)" % fn.get_child_count())
		var first := fn.get_child(0)
		check(first.has_meta("furniture") and (first.get_meta("furniture") as Dictionary).has("global_position"), "furniture markers carry the full configuration in metadata")
		fn.queue_free()
		await process_frame
	var np := await load_scene_from(wdir.path_join("NPCs/NPCs.tscn"))
	check(np != null, "NPCs/NPCs.tscn is a valid Godot scene")
	if np != null:
		var nn := np.instantiate()
		holder.add_child(nn)
		await process_frame
		check(nn.get_child_count() == n_npcs, "NPCs.tscn has one marker per NPC (%d)" % nn.get_child_count())
		var found_mira := false
		for c in nn.get_children():
			if c.has_meta("npc") and str((c.get_meta("npc") as Dictionary).get("display_name", "")) == "Mira":
				found_mira = true
		check(found_mira, "NPC markers carry the NPC configuration (Mira found)")
		nn.queue_free()
		await process_frame
	# templates
	var tsc := DirAccess.open(ProjectSettings.globalize_path(wdir.path_join("Templates")))
	var tscn_files: Array = []
	if tsc != null:
		for f in tsc.get_files():
			if f.ends_with(".tscn"):
				tscn_files.append(f)
	check(tscn_files.size() >= 10, "Templates folder holds reusable template scenes (%d)" % tscn_files.size())
	var tjson: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(wdir.path_join("Templates/templates.json")))
	check(tjson != null and (tjson.get("templates", {}) as Dictionary).size() >= 10 and (tjson.get("templates", {}) as Dictionary).size() == tscn_files.size(), "templates.json matches the saved template scenes")
	var saved_good := 0
	if tjson != null:
		for k in (tjson.get("templates", {}) as Dictionary).keys():
			var tr: Dictionary = tjson["templates"][k]
			if bool(tr.get("saved", false)) and (tr.get("instances", []) as Array).size() >= 1 and (tr.get("parameters", {}) as Dictionary).size() >= 1 and (tr.get("collision", {}) as Dictionary).has("shape_count"):
				saved_good += 1
	check(saved_good == tscn_files.size(), "every template has its scene, parameters, instances and collision (%d)" % saved_good)
	# load a city template and a village template
	var city_tpl := ""
	var village_tpl := ""
	if tjson != null:
		for k in (tjson.get("templates", {}) as Dictionary).keys():
			var tr2: Dictionary = tjson["templates"][k]
			if str(tr2.get("kind", "")) == "city_building" and city_tpl == "":
				city_tpl = str(tr2.get("scene_file", ""))
			if str(tr2.get("kind", "")) == "house" and village_tpl == "":
				village_tpl = str(tr2.get("scene_file", ""))
	if city_tpl != "":
		var ctp := await load_scene_from(wdir.path_join(city_tpl))
		check(ctp != null, "a city building template scene loads (%s)" % city_tpl)
		if ctp != null:
			var ctn := ctp.instantiate()
			holder.add_child(ctn)
			await process_frame
			var cbb2 := ctn as CityBuilding
			check(cbb2 != null and cbb2.door != null and cbb2.get_child_count() > 20 and cbb2.furniture_count >= 1, "the city building template rebuilds the complete building with door and furniture")
			ctn.queue_free()
			await process_frame
	if village_tpl != "":
		var vtp := await load_scene_from(wdir.path_join(village_tpl))
		check(vtp != null, "a village house template scene loads (%s)" % village_tpl)
		if vtp != null:
			var vtn := vtp.instantiate()
			holder.add_child(vtn)
			await process_frame
			check(vtn is VillageHouse and vtn.get_child_count() > 40 and (vtn as VillageHouse).door != null, "the village house template rebuilds the complete house")
			vtn.queue_free()
			await process_frame
	holder.queue_free()
	await process_frame

func load_scene_from(abs_user_path: String) -> PackedScene:
	if not FileAccess.file_exists(abs_user_path):
		return null
	return ResourceLoader.load(abs_user_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene

# ---------------------------------------------------------- Export Building ----

func test_building_export() -> void:
	print("--- Export Building: separate reusable template package ---")
	var tmp_b := tmp_root.path_join("building")
	DirAccess.make_dir_recursive_absolute(tmp_b)
	# 1) a village house
	var house: VillageHouse = world.village.houses[1]
	var res := WorldExporter.export_building(world, house, "private", {"custom_dir": tmp_b})
	check(bool(res.get("ok", false)), "Export Building succeeds for a village house (%s)" % str(res.get("error", "")))
	check(str(res.get("kind", "")) == "building" and str(res.get("zip_name", "")).begins_with("IsekaiBuildingExport_village_house"), "building package name and kind are clear (%s)" % str(res.get("zip_name", "")))
	var zp := str(res.get("zip_path", ""))
	check(zp.begins_with(tmp_b) and FileAccess.file_exists(zp), "building template zip is saved in the chosen folder")
	var z := ZIPReader.new()
	check(z.open(str(res.get("private_zip", ""))) == OK, "building template zip opens again")
	var b_req := ["Building/template.tscn", "Building/template.json", "Building/manifest.json", "Building/README.md"]
	var b_missing := 0
	for e in b_req:
		if not z.file_exists(e):
			b_missing += 1
	check(b_missing == 0, "building package has template scene, template data, manifest and README")
	var tj = zip_json(z, "Building/template.json")
	check(tj is Dictionary and str((tj as Dictionary).get("format", "")) == "isekai_building_template" and str((tj as Dictionary).get("kind", "")) == "house", "template.json has the building template format and kind")
	check(tj is Dictionary and str((tj as Dictionary).get("template_id", "")) == "village_house_style%d" % house.interior_style, "template id matches the building variant (%s)" % str((tj as Dictionary).get("template_id", "")))
	check(tj is Dictionary and v3_near((tj as Dictionary).get("position", [0, 0, 0]), house.position, 0.001, "template keeps the source building position") if tj is Dictionary else false, "")
	check(tj is Dictionary and absf(float(((tj as Dictionary).get("parameters", {}) as Dictionary).get("width", 0.0)) - house.width) < 0.001 and absf(float(((tj as Dictionary).get("parameters", {}) as Dictionary).get("depth", 0.0)) - house.depth) < 0.001, "template keeps width and depth")
	check(tj is Dictionary and absf(float(((tj as Dictionary).get("parameters", {}) as Dictionary).get("wall_color", {}).get("r", 0.0)) - house.wall_color.r) < 0.001 and absf(float(((tj as Dictionary).get("parameters", {}) as Dictionary).get("roof_color", {}).get("g", 0.0)) - house.roof_color.g) < 0.001, "template keeps colours")
	var hrec: Dictionary = tj if tj is Dictionary else {}
	check(int(hrec.get("component_counts", {}).get("meshes", 0)) > 10 and int(hrec.get("collision", {}).get("shape_count", 0)) > 0, "template records meshes and collision")
	check((hrec.get("furniture", []) as Array).size() >= 1 and int(hrec.get("component_counts", {}).get("meshes", 0)) > 10, "template records interior furniture")
	var b_manifest = zip_json(z, "Building/manifest.json")
	check(b_manifest is Dictionary and str((b_manifest as Dictionary).get("format", "")) == "isekai_building_template" and (b_manifest as Dictionary).get("files", []) is Array and ((b_manifest as Dictionary).get("files", []) as Array).size() >= 3, "building manifest lists the packaged files")
	check(b_manifest is Dictionary and bool((b_manifest as Dictionary).get("uploaded_to_github", true)) == false, "building manifest says it was not uploaded to GitHub")
	var b_assets = zip_json(z, "Building/asset_references.json") if z.file_exists("Building/asset_references.json") else null
	# no copied assets inside the building package
	var b_dupes := 0
	for e in z.get_files():
		var es := str(e)
		if es.ends_with(".gltf") or es.ends_with(".png") or es.ends_with(".jpg"):
			b_dupes += 1
	check(b_dupes == 0, "the building template references the existing project scene, it does not copy assets")
	z.close()
	# extract and load template.tscn
	var vdir := "user://export_verify_building_" + stamp
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(vdir))
	extract_zip(str(res.get("private_zip", "")), vdir)
	var tpack := await load_scene_from(vdir.path_join("Building/template.tscn"))
	check(tpack != null, "template.tscn is a valid Godot scene")
	if tpack != null:
		var holder := Node3D.new()
		root.add_child(holder)
		var tn := tpack.instantiate()
		holder.add_child(tn)
		await process_frame
		var th := tn as VillageHouse
		check(th != null and absf(th.width - house.width) < 0.001 and absf(th.depth - house.depth) < 0.001, "template.tscn rebuilds the house with the same size")
		check(th != null and absf(th.wall_color.r - house.wall_color.r) < 0.001 and th.get_child_count() == house.get_child_count(), "template.tscn rebuilds the same walls and parts (%d vs %d children)" % [th.get_child_count() if th != null else -1, house.get_child_count()])
		check(th != null and th.door != null and tn.position.length() < 0.001, "template.tscn rebuilds the door and sits at the origin")
		holder.queue_free()
		await process_frame
	# 2) a city building
	var cb: CityBuilding = world.city.buildings[3]
	var rb := WorldExporter.export_building(world, cb, "private", {"custom_dir": tmp_b})
	check(bool(rb.get("ok", false)), "Export Building succeeds for a city building (%s)" % str(rb.get("error", "")))
	var z2 := ZIPReader.new()
	check(z2.open(str(rb.get("private_zip", ""))) == OK, "city building template zip opens again")
	var ctj = zip_json(z2, "Building/template.json")
	check(ctj is Dictionary and str((ctj as Dictionary).get("kind", "")) == "city_building" and str(((ctj as Dictionary).get("parameters", {}) as Dictionary).get("building_id", "")) == cb.building_id, "city template keeps the building id and configuration")
	check(ctj is Dictionary and absf(float(((ctj as Dictionary).get("parameters", {}) as Dictionary).get("width", 0.0)) - cb.width) < 0.001 and int(((ctj as Dictionary).get("parameters", {}) as Dictionary).get("floors", 0)) == cb.floors and int(((ctj as Dictionary).get("parameters", {}) as Dictionary).get("style", -1)) == cb.style, "city template keeps size, floors and style")
	check(ctj is Dictionary and (ctj as Dictionary).get("furniture", []) is Array and ((ctj as Dictionary).get("furniture", []) as Array).size() == live_furniture_count(cb) and live_furniture_count(cb) >= 1, "city template keeps every furniture object (%d)" % ((ctj.get("furniture", []) as Array).size() if ctj is Dictionary else -1))
	z2.close()
	var vdir2 := "user://export_verify_building2_" + stamp
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(vdir2))
	extract_zip(str(rb.get("private_zip", "")), vdir2)
	var cpack := await load_scene_from(vdir2.path_join("Building/template.tscn"))
	check(cpack != null, "city template.tscn is a valid Godot scene")
	if cpack != null:
		var holder2 := Node3D.new()
		root.add_child(holder2)
		var ctn := cpack.instantiate()
		holder2.add_child(ctn)
		await process_frame
		var cbb := ctn as CityBuilding
		check(cbb != null and cbb.building_id == cb.building_id and absf(cbb.width - cb.width) < 0.001 and absf(cbb.rotation.y) < 0.001 and ctn.position.length() < 0.001, "city template.tscn rebuilds the building and sits at the origin")
		check(cbb != null and cbb.door != null and live_furniture_count(cbb) == live_furniture_count(cb) and cbb.get_child_count() == cb.get_child_count(), "city template.tscn rebuilds door, furniture and all parts (%d vs %d children)" % [cbb.get_child_count() if cbb != null else -1, cb.get_child_count()])
		holder2.queue_free()
		await process_frame
	check(world.city.buildings.has(cb) and world.village.houses.has(house) and world.city.buildings.size() == 34, "the live buildings stay in the world after Export Building")
	# nearest building helper
	var near_b := WorldExporter.nearest_building(world, house.global_position)
	check(near_b != null and (near_b == house or near_b is Node3D), "nearest_building finds a building at a building position")
	var near_house := WorldExporter.nearest_building(world, house.global_position + Vector3(0.2, 0.0, 0.1))
	check(near_house == house, "nearest_building picks the building the player stands at")
