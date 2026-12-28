extends SceneTree
# Dev tool: checks terrain smoothness and suggests gentle spots near the planned sites.

func _initialize() -> void:
	var t := Terrain.new()
	root.add_child(t)
	await process_frame
	# steep non-cliff diagnostics
	var shown := 0
	var reasons := {"cliff": 0, "pad": 0, "stream": 0, "other": 0}
	for iz in 160:
		for ix in 160:
			var x := -t.half_size + ix * 40.0 + 20.0
			var z := -t.half_size + iz * 40.0 + 20.0
			if t.height_at(x, z) <= 1.0:
				continue
			var s := t.slope_at(x, z)
			if s <= 0.62:
				continue
			var why := "other"
			if t.cliff_at(x, z) >= 0.1:
				why = "cliff"
			else:
				for pad in t.pads:
					var pc: Vector2 = pad["center"]
					if Vector2(x, z).distance_to(pc) < float(pad["flat_radius"]) + float(pad["blend"]) + 40.0:
						why = "pad"
						break
				if why == "other" and t.stream_distance(x, z) < 40.0:
					why = "stream"
			reasons[why] += 1
			if why == "other" and shown < 25:
				shown += 1
				print("steep at ", Vector2(x, z), " h=", snappedf(t.height_at(x, z), 0.1), " slope=", snappedf(s, 0.01))
	print("steep reasons: ", reasons)
	# candidate spots near current planned sites
	for s in WorldLayout.SITES:
		var p0: Vector2 = s["pos"]
		var best := Vector2.ZERO
		var best_score := 1e9
		var best_info := ""
		for dz in range(-400, 401, 80):
			for dx in range(-400, 401, 80):
				var p := p0 + Vector2(dx, dz)
				if p.length() < 300.0 or p.length() > 1950.0:
					continue
				var h := t.height_at(p.x, p.y)
				if h < 6.0 or h > 70.0:
					continue
				var mn := 1e9
				var mx := -1e9
				var maxs := 0.0
				for k in 12:
					var a := TAU * k / 12.0
					var q := p + Vector2(cos(a), sin(a)) * 120.0
					var hq := t.height_at(q.x, q.y)
					mn = minf(mn, hq)
					mx = maxf(mx, hq)
					maxs = maxf(maxs, t.slope_at(q.x, q.y))
				var score := (mx - mn) + maxs * 12.0 + (p.distance_to(p0) * 0.05) + (10.0 if h < 8.0 else 0.0)
				if score < best_score:
					best_score = score
					best = p
					best_info = "h=%.1f ring120 %.1f..%.1f maxslope=%.2f d=%.0f" % [h, mn, mx, maxs, p.distance_to(p0)]
		print(str(s["id"]).rpad(18), " cur=", p0, " -> best=", best, " ", best_info)
	root.remove_child(t)
	t.free()
	quit(0)
