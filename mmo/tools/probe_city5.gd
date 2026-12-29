extends SceneTree
func _initialize() -> void:
	var world := World.new()
	root.add_child(world)
	await process_frame
	for i in 2:
		await physics_frame
	var city := world.city
	var life := CityLife.new()
	root.add_child(life)
	var pp := Node3D.new()
	root.add_child(pp)
	life.setup(world, pp)
	for i in 4:
		await physics_frame
	var nav: VillageNav = life.nav
	var space := city.get_world_3d().direct_space_state
	for nm in ["ring_out_76", "ring_out_164", "ring_out_284"]:
		var a: Vector3 = nav.named_point(nm)
		for other in ["ring_out_68", "ring_out_84", "ring_out_156", "ring_out_172", "ring_out_276", "ring_out_292"]:
			if not nav.has_named(other):
				continue
			var b: Vector3 = nav.named_point(other)
			var d := Vector2(a.x - b.x, a.z - b.z).length()
			if d > 30.0:
				continue
			var clear := nav.segment_clear(a, b)
			print(nm, " -> ", other, " dist=", d, " clear=", clear)
			if not clear:
				for k in range(1, 10):
					var p := a.lerp(b, float(k) / 10.0)
					var q := PhysicsShapeQueryParameters3D.new()
					var cap := CapsuleShape3D.new(); cap.radius = 0.36; cap.height = 1.6
					q.shape = cap; q.collision_mask = 1; q.collide_with_bodies = true; q.collide_with_areas = false
					q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.9, 0))
					var hits := space.intersect_shape(q, 4)
					if not hits.is_empty():
						print("   at ", p, " hits ", (hits[0]["collider"] as Node).get_parent().name, "/", (hits[0]["collider"] as Node).name, " localpos=", (hits[0]["collider"] as Node3D).global_position if hits[0]["collider"] is Node3D else "")
	quit(0)
