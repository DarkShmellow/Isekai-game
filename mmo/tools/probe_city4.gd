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
	for nm in ["ring_out_76", "ring_out_164", "ring_out_284", "avenue_3_138", "castle_gate"]:
		var p: Vector3 = nav.named_point(nm)
		var q := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new(); cap.radius = 0.36; cap.height = 1.6
		q.shape = cap; q.collision_mask = 1; q.collide_with_bodies = true; q.collide_with_areas = false
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.9, 0))
		var hits := space.intersect_shape(q, 8)
		var hnames := []
		for h in hits:
			hnames.append((h["collider"] as Node).get_parent().name + "/" + (h["collider"] as Node).name)
		print(nm, " pos=", p, " blocked=", not hits.is_empty(), " hits=", hnames)
	print("castle_gate->avenue_3_122 clear=", nav.segment_clear(nav.named_point("castle_gate"), nav.named_point("avenue_3_122")), " dist=", nav.named_point("castle_gate").distance_to(nav.named_point("avenue_3_122")))
	print("castle_gate->avenue_3_138 clear=", nav.segment_clear(nav.named_point("castle_gate"), nav.named_point("avenue_3_138")))
	# why gate north comp isolated: inspect edges around gate_inside_north
	for nm in ["gate_inside_north", "avenue_3_184", "avenue_3_170", "ring_out_276", "ring_out_284", "ring_out_268"]:
		print(nm, " -> gate_north clear=", nav.segment_clear(nav.named_point(nm), nav.named_point("gate_inside_north")), " dist=", nav.named_point(nm).distance_to(nav.named_point("gate_inside_north")))
		# list nearest links
	quit(0)
