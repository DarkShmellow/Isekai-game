extends SceneTree
# Dev tool: prints terrain/site/stream facts for tuning. Not part of the game.

func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var world := World.new()
	root.add_child(world)
	await process_frame
	var t := world.terrain
	print("build ms: ", Time.get_ticks_msec() - t0, " chunks=", t.chunks.size(), " sites=", world.sites.sites.size())
	# coast radii + land area + height range + slope stats
	var land_min := 99999.0
	var land_max := 0.0
	for k in 48:
		var a := TAU * k / 48.0
		var dir := Vector2(cos(a), sin(a))
		var last := 0.0
		var r := 0.0
		while r <= t.half_size:
			if t.height_at(dir.x * r, dir.y * r) > t.sea_level:
				last = r
			r += 12.0
		land_min = minf(land_min, last)
		land_max = maxf(land_max, last)
	print("coast radius: ", snappedf(land_min, 1.0), " .. ", snappedf(land_max, 1.0))
	var dry := 0
	var wet := 0
	var hmin := 999.0
	var hmax := -999.0
	var flat_n := 0
	var mid_n := 0
	var steep_n := 0
	var cliff_n := 0
	var hard_n := 0
	var hard_noncliff := 0
	var pos_peak := Vector2.ZERO
	var g := 80
	for iz in g:
		for ix in g:
			var x := -t.half_size + 40.0 + ix * (t.size - 80.0) / float(g - 1)
			var z := -t.half_size + 40.0 + iz * (t.size - 80.0) / float(g - 1)
			var h := t.height_at(x, z)
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
			if h > t.sea_level + 0.5:
				dry += 1
				var s := t.slope_at(x, z)
				if s < 0.05: flat_n += 1
				elif s <= 0.6: mid_n += 1
				else:
					steep_n += 1
					if t.cliff_at(x, z) > 0.2: cliff_n += 1
					else: hard_noncliff += 1
			else:
				wet += 1
	print("samples dry=", dry, " wet=", wet, " h ", snappedf(hmin, 0.1), " .. ", snappedf(hmax, 0.1), " flat=", flat_n, " mid=", mid_n, " steep=", steep_n, " cliff=", cliff_n, " hard_noncliff=", hard_noncliff)
	for s in world.sites.sites:
		var pos: Vector2 = s["pos"]
		var ph := t.pad_height(str(s["id"]))
		var d0 := pos.length()
		var slope_out := 0.0
		var hs := []
		for k in 12:
			var a := TAU * k / 12.0
			hs.append(t.height_at(pos.x + cos(a) * 170.0, pos.y + sin(a) * 170.0))
		var mn: float = hs.min()
		var mx: float = hs.max()
		print("site ", str(s["id"]).rpad(18), str(s["name"]).rpad(18), " pos=", pos, " r=", int(d0), " pad_h=", snappedf(ph, 0.1), " ring170 ", snappedf(mn, 0.1), "..", snappedf(mx, 0.1), " slope_pad=", snappedf(t.slope_at(pos.x + 85.0, pos.y), 0.2))
	for st in t.stream_samples:
		var sm: PackedVector3Array = st["samples"]
		var falls := 0
		for i in sm.size() - 1:
			if sm[i].y - sm[i + 1].y >= 1.25: falls += 1
		print("stream ", str(st["id"]).rpad(14), " n=", sm.size(), " src=", sm[0], " mid=", sm[sm.size() / 2], " mouth=", sm[sm.size() - 1], " falls=", falls, " streams_falls=", world.streams.waterfall_count)
	# slope limiter check: scan fine grid for steep non-cliff
	var bad := 0
	var tot := 0
	for iz in 160:
		for ix in 160:
			var x := -t.half_size + ix * 40.0 + 20.0
			var z := -t.half_size + iz * 40.0 + 20.0
			if t.height_at(x, z) > 1.0:
				tot += 1
				if t.slope_at(x, z) > 0.68 and t.cliff_at(x, z) < 0.2:
					bad += 1
	print("steep non-cliff cells: ", bad, " of ", tot)
	print("forest core (600,1000)-(1700,1800) count tree target; trees=", world.vegetation.trees.size(), " rocks=", world.env_objects.rocks.size())
	root.remove_child(world)
	world.free()
	quit(0)
