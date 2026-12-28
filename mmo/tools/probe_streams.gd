extends SceneTree
# Dev tool: prints stream paths and a coarse height map for tuning.

func _initialize() -> void:
	var t := Terrain.new()
	root.add_child(t)
	await process_frame
	for s in t.stream_samples:
		var sm: PackedVector3Array = s["samples"]
		var falls := 0
		var max_drop := 0.0
		var dist := 0.0
		var line := ""
		for i in sm.size():
			if i > 0:
				dist += Vector2(sm[i].x - sm[i - 1].x, sm[i].z - sm[i - 1].z).length()
				var dr := sm[i - 1].y - sm[i].y
				max_drop = maxf(max_drop, dr)
				if dr >= 1.25:
					falls += 1
			if i % 45 == 0:
				line += "(%d,%d,%.0f) " % [int(sm[i].x), int(sm[i].z), sm[i].y]
		print(str(s["id"]).rpad(14), " n=", sm.size(), " len=", int(dist), " src_y=", snappedf(sm[0].y, 0.1), " mouth_y=", snappedf(sm[sm.size() - 1].y, 0.1), " falls=", falls, " max_drop=", snappedf(max_drop, 0.1))
		print("   ", line)
	print("world streams=", t.stream_samples.size(), " waterfall quads=", world_falls(t))
	for cp in [Vector2(-1100, 900), Vector2(-900, 1100), Vector2(-800, 600), Vector2(-1350, 1100), Vector2(-900, 250), Vector2(900, 900), Vector2(900, 400), Vector2(600, 1100)]:
		print("candidate ", cp, " h=", snappedf(t.height_at(cp.x, cp.y), 0.1), " streamdist=", snappedf(t.stream_distance(cp.x, cp.y), 1.0))
	for iz in 40:
		var line := ""
		for ix in 40:
			var x := -3120.0 + ix * 160.0
			var z := -3120.0 + iz * 160.0
			var h := t.height_at(x, z)
			if h < 0.0:
				line += "  ."
			else:
				line += "%3d" % int(round(h))
			if ix < 39:
				line += " "
		print(line)
	root.remove_child(t)
	t.free()
	quit(0)

func world_falls(t: Terrain) -> int:
	var c := 0
	for s in t.stream_samples:
		var sm: PackedVector3Array = s["samples"]
		for i in sm.size() - 1:
			if sm[i].y - sm[i + 1].y >= 1.25:
				c += 1
	return c
