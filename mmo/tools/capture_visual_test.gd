extends SceneTree
# Dev tool: screenshots of the Visual Quality Test Area (res://scenes/visual_test/visual_test.tscn)
# into docs/screenshots/. Not part of the game or the tests.
#   godot --path . --rendering-method mobile --script res://tools/capture_visual_test.gd

const OUT_DIR := "res://docs/screenshots/"

func _initialize() -> void:
	await run()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var area := (load("res://scenes/visual_test/visual_test.tscn") as PackedScene).instantiate()
	root.add_child(area)
	for i in 3:
		await process_frame
	var cam_hero: Camera3D = area.cam
	var cam_close: Camera3D = area.close_cam
	var shots := [["00_visual_test_area", cam_hero], ["00_visual_test_closeup", cam_close]]
	for s in shots:
		var c: Camera3D = s[1]
		c.current = true
		area.grass.refresh()
		area.cover.refresh()
		for i in 3:
			await process_frame
		c.current = true
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var path := OUT_DIR + str(s[0]) + ".png"
		var err := img.save_png(ProjectSettings.globalize_path(path))
		print("shot ", s[0], " -> ", path, " err=", err)
	quit(0)
