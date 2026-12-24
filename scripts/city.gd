class_name City
extends RefCounted
# The city opening: street, school, buildings, truck.

var group := Node3D.new()
var boxes: Array = []  # [Rect2(minX, minZ, sizeX, sizeZ), bottom, top]
var truck := Node3D.new()
var truck_x := 0.0

func _init() -> void:
	_build()

func _build() -> void:
	var g := group

	# sidewalk ground
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(130, 60)
	ground.mesh = plane
	ground.material_override = W.mat(0xa8adb3)
	g.add_child(ground)

	# road
	g.add_child(W.box(130, 0.06, 7, 0x3d4046, 0, 0.02, 0))
	var x := -60.0
	while x <= 60.0:
		g.add_child(W.box(2.6, 0.07, 0.22, 0xf2c94c, x, 0.04, 0))
		x += 6.0
	g.add_child(W.box(130, 0.1, 0.25, 0xdcdcdc, 0, 0.03, -3.55))
	g.add_child(W.box(130, 0.1, 0.25, 0xdcdcdc, 0, 0.03, 3.55))
	var z := -2.8
	while z <= 2.8:
		g.add_child(W.box(2.6, 0.07, 0.55, 0xeeeeee, 2, 0.045, z))
		z += 1.1

	var palette := [0x9aa4b2, 0xc9b8a3, 0xb4a08c, 0xa9b6c4, 0xc6c0b2, 0x8f9aa8]

	# south buildings
	var sx := -52.0
	var i := 0
	while sx < -4.0:
		var w := 8.0 + float((i * 3) % 5)
		var h := 5.0 + float((i * 5) % 7)
		g.add_child(W.box(w, h, 7, palette[i % palette.size()], sx + w / 2.0, h / 2.0, -12))
		for r in range(2):
			for c in range(3):
				g.add_child(W.box(1.1, 1.2, 0.1, 0x7fb6d9, sx + 1.4 + c * (w - 2.8) / 2.2, 2.0 + r * 2.1, -8.46))
		boxes.append([Rect2(sx, -15.5, w, 7.0), 0.0, h])
		sx += w + 1.0
		i += 1

	# north buildings (left of school)
	var nx := -52.0
	i = 0
	while nx < -5.0:
		var w2 := 9.0 + float((i * 4) % 5)
		var h2 := 4.5 + float((i * 3) % 6)
		g.add_child(W.box(w2, h2, 8, palette[(i + 2) % palette.size()], nx + w2 / 2.0, h2 / 2.0, 14))
		for c in range(3):
			g.add_child(W.box(1.1, 1.2, 0.1, 0x7fb6d9, nx + 1.5 + c * (w2 - 3.0) / 2.2, 2.2, 9.96))
		boxes.append([Rect2(nx, 10.0, w2, 8.0), 0.0, h2])
		nx += w2 + 1.0
		i += 1

	# north buildings (right of school)
	var rx := 16.0
	while rx < 56.0:
		var h3 := 5.0 + float((i * 2) % 5)
		g.add_child(W.box(9, h3, 8, palette[i % palette.size()], rx + 4.5, h3 / 2.0, 14))
		for c in range(3):
			g.add_child(W.box(1.1, 1.2, 0.1, 0x7fb6d9, rx + 1.5 + c * 2.6, 2.2, 9.96))
		boxes.append([Rect2(rx, 10.0, 9.0, 8.0), 0.0, h3])
		rx += 10.0
		i += 1

	# school
	g.add_child(W.box(16, 9, 8, 0xf0e2c8, 6, 4.5, 16))
	g.add_child(W.box(16.8, 0.5, 8.8, 0x7a5a44, 6, 9.2, 16))
	g.add_child(W.box(2.4, 3.1, 0.2, 0x5a3a22, 6, 1.55, 11.9))
	for r in range(3):
		for c in range(7):
			if r == 0 and (c == 2 or c == 3 or c == 4):
				continue
			g.add_child(W.box(1.3, 1.3, 0.12, 0x86bde0, 0.3 + c * 2.1, 2.4 + r * 2.3, 11.93))
	# sign
	g.add_child(W.box(9.2, 1.25, 0.05, 0x213a78, 6, 7.4, 11.9))
	var label := Label3D.new()
	label.text = "SAKURA HIGH SCHOOL"
	label.font_size = 96
	label.pixel_size = 0.0085
	label.modulate = Color.WHITE
	label.outline_size = 0
	label.position = Vector3(6, 7.4, 11.86)
	label.rotation.y = PI
	g.add_child(label)
	boxes.append([Rect2(-2.2, 11.8, 16.4, 8.4), 0.0, 9.4])

	# walkway to school
	g.add_child(W.box(4, 0.03, 4.5, 0xc9c5bc, 6, 0.02, 9.7))

	# trees + lamps
	for tp in [[-20, -7.5], [-9, -7.6], [10, -7.4], [22, -7.6], [-12, 6.2], [18, 6.2]]:
		g.add_child(W.box(0.35, 2.2, 0.35, 0x6b4a2a, tp[0], 1.1, tp[1]))
		g.add_child(W.sphere(1.4, 0x4e8a3f, tp[0], 3.0, tp[1], 6, 4))
	for lx in [-24, -10, 8, 24]:
		g.add_child(W.box(0.16, 4, 0.16, 0x555a60, lx, 2, -4.2))
		g.add_child(W.box(0.7, 0.2, 0.35, 0xfff2b0, lx, 4.0, -4.0))

	# truck
	var t := truck
	t.add_child(W.box(2.4, 2.5, 2.5, 0xe8e8e8, 2.8, 1.65, 0))
	t.add_child(W.box(2.3, 1.0, 2.3, 0x86bde0, 2.85, 2.35, 0))
	t.add_child(W.box(5.4, 3.0, 2.7, 0xf7f7f7, -1.1, 1.95, 0))
	t.add_child(W.box(5.5, 0.35, 2.75, 0xc23b2e, -1.1, 0.55, 0))
	for wx in [2.9, -2.8]:
		for wz in [-1.3, 1.3]:
			var wheel := W.cyl(0.55, 0.55, 0.4, 0x1b1b1b, wx, 0.55, wz, 14)
			wheel.rotation.x = PI / 2.0
			t.add_child(wheel)
	t.visible = false
	t.position = Vector3(0, 0, 0.2)
	g.add_child(t)

func start_truck(x: float) -> void:
	truck_x = x
	truck.position.x = x
	truck.visible = true

func reset_truck() -> void:
	truck.visible = false
	truck_x = -100.0

func update_truck(dt: float, speed: float) -> float:
	truck_x += speed * dt
	truck.position.x = truck_x
	return truck_x + 4.0  # front bumper
