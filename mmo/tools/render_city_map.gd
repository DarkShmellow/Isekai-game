extends SceneTree
# Dev tool: saves a top-down preview of the first fantasy city "Aurelia" and the
# portal placeholder (CPU drawing with Image, works headless).
# Run: godot --headless --path . --script res://tools/render_city_map.gd

func _initialize() -> void:
	await process_frame
	var world := World.new()
	root.add_child(world)
	await process_frame
	var city := world.city
	var t := world.terrain
	var n := 1000
	var half := 360.0
	var ppm := float(n) / (half * 2.0)
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var light := Vector3(-0.45, 0.75, 0.48).normalized()
	for py in n:
		var z := -half + (float(py) + 0.5) / ppm
		for px in n:
			var x := -half + (float(px) + 0.5) / ppm
			var h := t.height_at(x, z)
			var col: Color
			if h < t.sea_level:
				col = Color(0.12, 0.32, 0.52)
			else:
				var nx := t.height_at(x - 2.0, z) - t.height_at(x + 2.0, z)
				var nz := t.height_at(x, z - 2.0) - t.height_at(x, z + 2.0)
				var nn := Vector3(nx, 4.0, nz).normalized()
				col = t.ground_color(x, z, h, nn.y)
				col = col.darkened(0.12)
			img.set_pixel(px, py, col)
	# city paving annulus
	_fill_circle(img, half, ppm, Vector2.ZERO, CityLayout.CITY_RADIUS, City.PAVE_MID.darkened(0.08), CityLayout.CLEAR_RADIUS)
	# roads
	for k in 4:
		var dir: Vector2 = CityLayout.AVENUE_DIRS[k]
		var side := Vector2(-dir.y, dir.x)
		var a := dir * CityLayout.CLEAR_RADIUS
		var b := dir * CityLayout.WALL_RADIUS
		var c: Vector2 = (a + b) * 0.5
		_draw_rot_rect(img, half, ppm, c, Vector2(CityLayout.AVENUE_HALF_WIDTH, (b - a).length() * 0.5), atan2(dir.x, dir.y), City.ROAD_STONE)
	_ring(img, half, ppm, CityLayout.RING_INNER_RADIUS, 3.0, City.ROAD_STONE)
	_ring(img, half, ppm, CityLayout.RING_OUTER_RADIUS, 3.0, City.ROAD_STONE)
	_fill_circle(img, half, ppm, CityLayout.MARKET_CENTER, CityLayout.MARKET_RADIUS, City.PAVE_LIGHT, -1.0)
	# gardens
	for g in city.plan["gardens"]:
		_fill_circle(img, half, ppm, g["pos"] as Vector2, float(g["radius"]), Color(0.30, 0.56, 0.26), -1.0)
	# buildings
	for b in city.buildings:
		var pc := Vector2(b.global_position.x, b.global_position.z)
		var col: Color = [Color(0.86, 0.76, 0.58), Color(0.84, 0.70, 0.40), Color(0.38, 0.62, 0.78), Color(0.72, 0.36, 0.34), Color(0.55, 0.55, 0.60), Color(0.42, 0.46, 0.62)][b.style % 6]
		_draw_rot_rect(img, half, ppm, pc, Vector2(b.width, b.depth) * 0.5, b.rotation.y, col)
		img.set_pixel(clampi(int((pc.x + half) * ppm), 0, n - 1), clampi(int((pc.y + half) * ppm), 0, n - 1), Color(0.15, 0.10, 0.06))
	# castle footprint in royal blue
	var cs: Dictionary = city.plan["castle"]
	var cpos: Vector2 = cs["pos"]
	_draw_rot_rect(img, half, ppm, cpos, Vector2(CityLayout.CASTLE_WIDTH, CityLayout.CASTLE_DEPTH) * 0.5, 0.0, Color(0.24, 0.32, 0.62))
	_draw_rot_rect(img, half, ppm, cpos, Vector2(13.0, 12.0) * 0.5, 0.0, Color(0.30, 0.40, 0.76))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_fill_circle(img, half, ppm, cpos + Vector2(sx * (CityLayout.CASTLE_WIDTH * 0.5 - 1.2), sz * (CityLayout.CASTLE_DEPTH * 0.5 - 1.2)), 4.6, Color(0.36, 0.46, 0.84), -1.0)
	# stalls and fountain
	for s in city.plan["stalls"]:
		_fill_circle(img, half, ppm, s["pos"] as Vector2, 1.9, CityLayout.STALL_COLORS[int(s["cloth"]) % CityLayout.STALL_COLORS.size()], -1.0)
	_fill_circle(img, half, ppm, CityLayout.MARKET_CENTER, 3.2, Color(0.28, 0.62, 0.86), -1.0)
	# lamps
	for l in city.plan["lamps"]:
		_fill_circle(img, half, ppm, l["pos"] as Vector2, 0.9, Color(1.0, 0.84, 0.40), -1.0)
	# defensive wall ring with the four gate gaps
	var seg := 360
	var gate_deg := rad_to_deg(CityLayout.GATE_HALF_WIDTH / CityLayout.WALL_RADIUS)
	for i in seg:
		var deg := float(i)
		var near_gate := false
		for ga in CityLayout.GATE_ANGLES:
			var dd := absf(fposmod(deg - ga + 180.0, 360.0) - 180.0)
			if dd < gate_deg:
				near_gate = true
		if near_gate:
			continue
		var a2 := deg_to_rad(deg)
		var p := Vector2(cos(a2), sin(a2)) * CityLayout.WALL_RADIUS
		_fill_circle(img, half, ppm, p, 2.2, Color(0.42, 0.42, 0.44), -1.0)
	for g in city.plan["gates"]:
		_fill_circle(img, half, ppm, g["pos"] as Vector2, 6.2, Color(0.30, 0.36, 0.60), -1.0)
	# central black tower circle (unchanged)
	_fill_circle(img, half, ppm, Vector2.ZERO, WorldLayout.TOWER_RADIUS, Color(0.02, 0.02, 0.03), -1.0)
	# portal placeholder
	var pp := WorldLayout.PORTAL_SITE
	_fill_circle(img, half, ppm, pp, 12.5, Color(0.58, 0.56, 0.62), -1.0)
	_fill_circle(img, half, ppm, pp, 8.0, Color(0.36, 0.42, 0.82), -1.0)
	_fill_circle(img, half, ppm, pp, 5.6, Color(0.62, 0.84, 1.0), -1.0)
	_fill_circle(img, half, ppm, pp, 3.4, Color(0.30, 0.26, 0.76), -1.0)
	var out := "res://docs/city_map_preview.png"
	img.save_png(ProjectSettings.globalize_path(out))
	print("saved ", out, " buildings=", city.buildings.size(), " size=", img.get_size())
	quit(0)

func _fill_circle(img: Image, half: float, ppm: float, c: Vector2, r: float, col: Color, hole: float) -> void:
	var n := img.get_width()
	var x0 := clampi(int((c.x - r + half) * ppm), 0, n - 1)
	var x1 := clampi(int((c.x + r + half) * ppm), 0, n - 1)
	var y0 := clampi(int((c.y - r + half) * ppm), 0, n - 1)
	var y1 := clampi(int((c.y + r + half) * ppm), 0, n - 1)
	for py in range(y0, y1 + 1):
		var z := -half + (float(py) + 0.5) / ppm
		for px in range(x0, x1 + 1):
			var x := -half + (float(px) + 0.5) / ppm
			var d := Vector2(x - c.x, z - c.y).length()
			if d <= r and (hole < 0.0 or d >= hole):
				img.set_pixel(px, py, col)

func _ring(img: Image, half: float, ppm: float, radius: float, width: float, col: Color) -> void:
	var n := img.get_width()
	var c := Vector2.ZERO
	var r := radius + width
	var x0 := clampi(int((c.x - r + half) * ppm), 0, n - 1)
	var x1 := clampi(int((c.x + r + half) * ppm), 0, n - 1)
	var y0 := clampi(int((c.y - r + half) * ppm), 0, n - 1)
	var y1 := clampi(int((c.y + r + half) * ppm), 0, n - 1)
	for py in range(y0, y1 + 1):
		var z := -half + (float(py) + 0.5) / ppm
		for px in range(x0, x1 + 1):
			var x := -half + (float(px) + 0.5) / ppm
			var d := Vector2(x, z).length()
			if absf(d - radius) <= width:
				img.set_pixel(px, py, col)

func _draw_rot_rect(img: Image, half: float, ppm: float, c: Vector2, h: Vector2, yaw: float, col: Color) -> void:
	var n := img.get_width()
	var rad := h.length()
	var x0 := clampi(int((c.x - rad + half) * ppm), 0, n - 1)
	var x1 := clampi(int((c.x + rad + half) * ppm), 0, n - 1)
	var y0 := clampi(int((c.y - rad + half) * ppm), 0, n - 1)
	var y1 := clampi(int((c.y + rad + half) * ppm), 0, n - 1)
	var cs := cos(yaw)
	var sn := sin(yaw)
	for py in range(y0, y1 + 1):
		var z := -half + (float(py) + 0.5) / ppm
		for px in range(x0, x1 + 1):
			var x := -half + (float(px) + 0.5) / ppm
			var dx := x - c.x
			var dz := z - c.y
			var lx := dx * cs + dz * sn
			var lz := -dx * sn + dz * cs
			if absf(lx) <= h.x and absf(lz) <= h.y:
				img.set_pixel(px, py, col)
