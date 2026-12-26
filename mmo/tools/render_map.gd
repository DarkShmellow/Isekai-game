extends SceneTree
# Dev tool: saves a top-down preview image of the generated island.
# Run:  godot --headless --path . --script res://tools/render_map.gd -- [output.png]
# Default output: res://docs/world_map_preview.png
# This draws with Image (CPU), so it works headless without a GPU.

var passed := 0
var failed := 0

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

	var img_size := 640
	var half := t.size * 0.5
	var cell := t.size / float(img_size - 1)
	var img := Image.create(img_size, img_size, false, Image.FORMAT_RGB8)
	var light := Vector3(-0.45, 0.75, 0.48).normalized()

	for py in img_size:
		var z := -half + py * cell
		for px in img_size:
			var x := -half + px * cell
			var h := t.height_at(x, z)
			var color: Color
			if h < t.sea_level:
				var d := clampf((t.sea_level - h) / Terrain.DEPTH_UNDER_WATER, 0.0, 1.0)
				color = Color(0.42, 0.68, 0.80).lerp(Color(0.05, 0.22, 0.48), d)
			else:
				var nx := t.height_at(x - 0.75, z) - t.height_at(x + 0.75, z)
				var nz := t.height_at(x, z - 0.75) - t.height_at(x, z + 0.75)
				var n := Vector3(nx, 1.5, nz).normalized()
				color = t.surface_color(h, n.y)
				var shade := n.dot(light) * 0.55 + 0.45
				color = Color(color.r * shade, color.g * shade, color.b * shade)
			img.set_pixel(px, py, color)

	# props: dark green dots for trees, grey dots for rocks
	for child in world.props.get_children():
		var p := child as Node3D
		if p == null:
			continue
		var px := int(round((p.position.x + half) / cell))
		var py := int(round((p.position.z + half) / cell))
		var is_tree := p.name.begins_with("Tree")
		var dot := Color(0.10, 0.30, 0.12) if is_tree else Color(0.30, 0.30, 0.32)
		var rad := 1 if is_tree else 1
		for oy in range(-rad, rad + 1):
			for ox in range(-rad, rad + 1):
				_put(img, img_size, px + ox, py + oy, dot)

	# spawn marker: white cross
	var sp := t.spawn_position()
	var sx := int(round((sp.x + half) / cell))
	var sy := int(round((sp.z + half) / cell))
	for o in range(-5, 6):
		_put(img, img_size, sx + o, sy, Color(1, 1, 1))
		_put(img, img_size, sx, sy + o, Color(1, 1, 1))

	var err := img.save_png(out)
	print("map saved: ", out, " err=", err, " trees=", world.tree_count, " rocks=", world.rock_count, " spawn=", sp)
	root.remove_child(world)
	world.free()
	quit(0 if err == OK else 1)

func _put(img: Image, n: int, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < n and y < n:
		img.set_pixel(x, y, c)
