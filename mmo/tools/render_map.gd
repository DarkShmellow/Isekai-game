extends SceneTree
# Dev tool: saves a top-down preview image of the generated great island.
# Run:  godot --headless --path . --script res://tools/render_map.gd -- [output.png] [half_size_m]
# Default: res://docs/world_map_preview.png (whole island, 6400 m square).
# With half_size_m (for example 42): a zoomed picture around the village center.
# This draws with Image (CPU), so it works headless without a GPU.

func _initialize() -> void:
	await process_frame
	var world := World.new()
	root.add_child(world)
	await process_frame
	var t := world.terrain
	var out := "res://docs/world_map_preview.png"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var zoomed := args.size() > 1
	var half_span := t.size * 0.5
	var center := Vector2.ZERO
	if zoomed:
		half_span = float(args[1])
		center = Vector2(world.village.position.x, world.village.position.z)

	var img_size := 800
	var cell := (half_span * 2.0) / float(img_size - 1)
	var ppm := float(img_size) / (half_span * 2.0)
	var img := Image.create(img_size, img_size, false, Image.FORMAT_RGB8)
	var light := Vector3(-0.45, 0.75, 0.48).normalized()

	for py in img_size:
		var z := center.y - half_span + py * cell
		for px in img_size:
			var x := center.x - half_span + px * cell
			var h := t.height_at(x, z)
			var color: Color
			if h < t.sea_level:
				var d := clampf((t.sea_level - h) / Terrain.DEPTH_UNDER_WATER, 0.0, 1.0)
				color = Color(0.42, 0.68, 0.80).lerp(Color(0.05, 0.22, 0.48), d)
			else:
				var nx := t.height_at(x - 2.0, z) - t.height_at(x + 2.0, z)
				var nz := t.height_at(x, z - 2.0) - t.height_at(x, z + 2.0)
				var n := Vector3(nx, 4.0, nz).normalized()
				color = t.ground_color(x, z, h, n.y)
				var shade := clampf(n.dot(light) * 0.75 + 0.35, 0.35, 1.15)
				color = Color(color.r * shade, color.g * shade, color.b * shade)
			img.set_pixel(px, py, color)

	# streams (blue water ribbons)
	for s in t.stream_samples:
		var sm: PackedVector3Array = s["samples"]
		var w := maxi(1, int(round(float(s["width"]) * ppm)))
		for i in sm.size():
			_mark(img, img_size, center, half_span, cell, sm[i], Color(0.22, 0.56, 0.85), w)
	# Great Forest boundary hint (dotted dark green ring, irregular)
	if not zoomed:
		_forest_outline(img, img_size, center, half_span, cell, t)
	# trees: drawn as small dark green dots (forests look dense)
	for tree in world.vegetation.trees:
		_mark(img, img_size, center, half_span, cell, tree.position, Color(0.08, 0.24, 0.10), 0 if zoomed else 1)
	for rock in world.env_objects.rocks:
		_mark(img, img_size, center, half_span, cell, rock.position, Color(0.32, 0.32, 0.34), 0)

	# reserved sites: central black tower circle and the future settlement rings
	if not zoomed:
		_disc(img, img_size, center, half_span, cell, WorldLayout.TOWER_CENTER, WorldLayout.TOWER_RADIUS, Color(0.02, 0.02, 0.025))
		for s in WorldLayout.SITES:
			_ring(img, img_size, center, half_span, cell, s["pos"], WorldLayout.SITE_FLAT_RADIUS, Color(0.98, 0.86, 0.25))
			_ring(img, img_size, center, half_span, cell, s["pos"], WorldLayout.SITE_RESERVE_RADIUS, Color(0.75, 0.63, 0.15))
		_ring(img, img_size, center, half_span, cell, WorldLayout.VILLAGE_SITE, VillageLayout.CLEAR_RADIUS, Color(0.95, 0.95, 0.95))

	# village objects: filled squares sized by kind (bigger when zoomed in)
	if world.village != null:
		var vc: Dictionary = {
			"house": Color(0.60, 0.27, 0.15), "stall": Color(0.86, 0.72, 0.22),
			"well": Color(0.20, 0.50, 0.80), "smith": Color(0.24, 0.21, 0.21),
			"farm": Color(0.60, 0.48, 0.22), "fence": Color(0.36, 0.24, 0.14),
			"bench": Color(0.50, 0.36, 0.20), "barrel": Color(0.45, 0.30, 0.17),
			"cart": Color(0.52, 0.36, 0.20),
		}
		var kind_m: Dictionary = {"house": 2.6, "stall": 1.2, "well": 1.1, "smith": 2.8, "farm": 0.6, "fence": 0.3, "bench": 0.7, "barrel": 0.35, "cart": 0.9}
		for m in world.village.map_marks:
			var lp: Vector2 = m[0]
			var kind := str(m[1])
			var col: Color = vc.get(kind, Color(0.5, 0.3, 0.2))
			var wx := world.village.position.x + lp.x
			var wz := world.village.position.z + lp.y
			var mx := int(round((wx - center.x + half_span) / cell))
			var my := int(round((wz - center.y + half_span) / cell))
			var rad2 := maxi(1, int(round(float(kind_m.get(kind, 0.5)) * ppm)))
			if kind == "fence":
				rad2 = 1
			if kind == "farm":
				var fx0 := int(round((wx - 6.7 - center.x + half_span) / cell))
				var fx1 := int(round((wx + 6.7 - center.x + half_span) / cell))
				var fy0 := int(round((wz - 4.7 - center.y + half_span) / cell))
				var fy1 := int(round((wz + 4.7 - center.y + half_span) / cell))
				for oy in range(fy0, fy1 + 1):
					for ox in range(fx0, fx1 + 1):
						_put(img, img_size, ox, oy, col.darkened(0.28))
				for o in range(fx0, fx1 + 1):
					_put(img, img_size, o, fy0, col)
					_put(img, img_size, o, fy1, col)
				for o in range(fy0, fy1 + 1):
					_put(img, img_size, fx0, o, col)
					_put(img, img_size, fx1, o, col)
				continue
			for oy in range(-rad2, rad2 + 1):
				for ox in range(-rad2, rad2 + 1):
					_put(img, img_size, mx + ox, my + oy, col)

	# spawn marker: white cross
	var sp := t.spawn_position()
	var sx := int(round((sp.x - center.x + half_span) / cell))
	var sy := int(round((sp.z - center.y + half_span) / cell))
	var cross := 5 if not zoomed else 4
	for o in range(-cross, cross + 1):
		_put(img, img_size, sx + o, sy, Color(1, 1, 1))
		_put(img, img_size, sx, sy + o, Color(0.1, 0.1, 0.1))

	var err := img.save_png(out)
	print("map saved: ", out, " err=", err, " trees=", world.vegetation.trees.size(), " forest_trees=", world.vegetation.forest_tree_count, " rocks=", world.env_objects.rocks.size(), " streams=", world.streams.stream_count(), " falls=", world.streams.waterfall_count, " spawn=", sp, " half_span=", half_span)
	root.remove_child(world)
	world.free()
	quit(0 if err == OK else 1)

func _forest_outline(img: Image, n: int, center: Vector2, half_span: float, cell: float, t: Terrain) -> void:
	# Soft dark outline where the Great Forest floor starts (uses the terrain colour mask).
	for py in n:
		var z := center.y - half_span + py * cell
		for px in n:
			if px % 2 != 0 or py % 2 != 0:
				continue
			var x := center.x - half_span + px * cell
			var f := t.forest_amount(x, z)
			if f > 0.48 and f < 0.58:
				_put(img, n, px, py, Color(0.10, 0.26, 0.10))

func _mark(img: Image, n: int, center: Vector2, half_span: float, cell: float, pos: Vector3, c: Color, rad: int) -> void:
	var mx := int(round((pos.x - center.x + half_span) / cell))
	var my := int(round((pos.z - center.y + half_span) / cell))
	for oy in range(-rad, rad + 1):
		for ox in range(-rad, rad + 1):
			_put(img, n, mx + ox, my + oy, c)

func _disc(img: Image, n: int, center: Vector2, half_span: float, cell: float, at: Vector2, radius: float, c: Color) -> void:
	var cx := int(round((at.x - center.x + half_span) / cell))
	var cy := int(round((at.y - center.y + half_span) / cell))
	var pr := int(ceil(radius / cell))
	for oy in range(-pr, pr + 1):
		for ox in range(-pr, pr + 1):
			if Vector2(ox, oy).length() * cell <= radius:
				_put(img, n, cx + ox, cy + oy, c)

func _ring(img: Image, n: int, center: Vector2, half_span: float, cell: float, at: Vector2, radius: float, c: Color) -> void:
	var cx := int(round((at.x - center.x + half_span) / cell))
	var cy := int(round((at.y - center.y + half_span) / cell))
	var pr := int(ceil(radius / cell))
	var steps := maxi(48, pr * 8)
	for k in steps:
		var a := TAU * float(k) / float(steps)
		_put(img, n, cx + int(round(cos(a) * radius / cell)), cy + int(round(sin(a) * radius / cell)), c)

func _put(img: Image, n: int, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < n and y < n:
		img.set_pixel(x, y, c)
