class_name Hero
extends RefCounted
# Detailed male anime-style character (same part layout as the web version).

var root := Node3D.new()
var phase := 0.0
var mode := "idle"

var hips := Node3D.new()
var torso := Node3D.new()
var head := Node3D.new()
var arm_l := Node3D.new()
var arm_r := Node3D.new()
var fore_l := Node3D.new()
var fore_r := Node3D.new()
var leg_l := Node3D.new()
var leg_r := Node3D.new()
var shin_l := Node3D.new()
var shin_r := Node3D.new()
var base_y := 0.82

func _init() -> void:
	var skin := W.sm(0xf6cfa8, 0.75)
	var skin_shade := W.sm(0xe9b890, 0.8)
	var hair := W.sm(0x4b2e1b, 0.7)
	var hair_hi := W.sm(0x6a4326, 0.65)
	var shirt := W.sm(0xf2eee4, 0.85)
	var vest := W.sm(0x3f6b9e, 0.8)
	var vest_d := W.sm(0x31557f, 0.8)
	var pants := W.sm(0x4a4038, 0.9)
	var boots := W.sm(0x5a3a22, 0.75)
	var sole := W.sm(0x2a1c14, 0.9)
	var belt := W.sm(0x3a2a1e, 0.8)
	var gold := W.sm(0xe0b84a, 0.35, 0.35)
	var white := W.sm(0xffffff, 0.4)
	var iris := W.sm(0x2f6fa8, 0.3)
	var pupil := W.sm(0x14202e, 0.3)
	var mouth := W.sm(0xa8564e, 0.7)

	# ----- hips and legs -----
	hips.position.y = base_y
	root.add_child(hips)
	for side in [-1, 1]:
		var leg: Node3D = leg_l if side < 0 else leg_r
		var shin: Node3D = shin_l if side < 0 else shin_r
		leg.position = Vector3(side * 0.115, 0, 0)
		hips.add_child(leg)
		leg.add_child(W.capsule(0.088, 0.19, pants, 0, -0.185, 0))
		shin.position = Vector3(0, -0.37, 0)
		leg.add_child(shin)
		shin.add_child(W.capsule(0.072, 0.23, pants, 0, -0.185, 0))
		shin.add_child(W.box(0.19, 0.07, 0.21, boots, 0, -0.33, 0))
		shin.add_child(W.box(0.17, 0.15, 0.3, boots, 0, -0.365, 0.05))
		shin.add_child(W.box(0.185, 0.04, 0.32, sole, 0, -0.435, 0.05))
	hips.add_child(W.box(0.38, 0.2, 0.24, pants, 0, 0.05, 0))

	# ----- torso -----
	torso.position = Vector3(0, 0.03, 0)
	hips.add_child(torso)
	torso.add_child(W.box(0.375, 0.075, 0.25, belt, 0, 0.17, 0))
	torso.add_child(W.box(0.09, 0.085, 0.03, gold, 0, 0.17, 0.125))
	torso.add_child(W.box(0.42, 0.44, 0.25, shirt, 0, 0.45, 0))
	torso.add_child(W.box(0.135, 0.44, 0.262, vest, -0.152, 0.45, 0))
	torso.add_child(W.box(0.135, 0.44, 0.262, vest, 0.152, 0.45, 0))
	torso.add_child(W.box(0.44, 0.44, 0.035, vest_d, 0, 0.45, -0.128))
	torso.add_child(W.box(0.2, 0.07, 0.22, shirt, 0, 0.675, 0))
	var strap := W.box(0.055, 0.55, 0.022, belt, 0, 0.45, 0.138)
	strap.rotation.z = 0.62
	torso.add_child(strap)
	torso.add_child(W.box(0.09, 0.09, 0.03, gold, -0.072, 0.56, 0.142))
	torso.add_child(W.cyl(0.06, 0.07, 0.12, skin, 0, 0.71, 0, 10))

	# ----- head -----
	head.position = Vector3(0, 0.75, 0)
	torso.add_child(head)
	var skull := W.sphere(0.19, skin, 0, 0.185, 0, 18, 16)
	skull.scale = Vector3(1.0, 1.04, 0.96)
	head.add_child(skull)
	var jaw := W.sphere(0.125, skin, 0, 0.085, 0.045, 14, 12)
	jaw.scale = Vector3(1.0, 0.9, 0.95)
	head.add_child(jaw)
	for side in [-1, 1]:
		var ear := W.sphere(0.045, skin_shade, side * 0.185, 0.17, -0.005, 8, 6)
		ear.scale = Vector3(0.5, 0.85, 0.65)
		head.add_child(ear)
	var nose_m := W.cone(0.022, 0.06, skin_shade, 0, 0.155, 0.19, 6)
	nose_m.rotation.x = PI / 2.0
	head.add_child(nose_m)
	for side in [-1, 1]:
		var sx: float = side * 0.078
		var sclera := W.sphere(0.056, white, sx, 0.215, 0.142, 12, 10)
		sclera.scale = Vector3(0.86, 1.18, 0.5)
		head.add_child(sclera)
		var ir := W.sphere(0.034, iris, sx - side * 0.006, 0.21, 0.172, 12, 10)
		ir.scale = Vector3(0.9, 1.25, 0.45)
		head.add_child(ir)
		var pu := W.sphere(0.017, pupil, sx - side * 0.006, 0.208, 0.186, 8, 6)
		pu.scale = Vector3(0.9, 1.2, 0.4)
		head.add_child(pu)
		head.add_child(W.sphere(0.011, white, sx - side * 0.006 - 0.012, 0.228, 0.194, 6, 5))
		var brow := W.box(0.09, 0.02, 0.022, hair, sx, 0.297, 0.152)
		brow.rotation.z = -side * 0.14
		head.add_child(brow)
	head.add_child(W.box(0.075, 0.014, 0.02, mouth, 0, 0.085, 0.172))

	# hair: cap, back volume and spiky tufts / bangs
	var cap := W.sphere(0.207, hair, 0, 0.2, -0.008, 18, 12)
	cap.scale = Vector3(1.0, 0.72, 1.0)
	head.add_child(cap)
	var back_hair := W.sphere(0.175, hair, 0, 0.16, -0.085, 14, 12)
	back_hair.scale = Vector3(1.06, 1.0, 0.9)
	head.add_child(back_hair)
	# [x, y, z, rotX, rotZ, len, radius, highlight]
	var tufts := [
		[0.03, 0.39, 0.02, -0.15, 0.2, 0.22, 0.07, true],
		[-0.09, 0.37, 0.03, -0.25, -0.5, 0.2, 0.062, false],
		[0.11, 0.37, -0.03, -0.15, 0.55, 0.2, 0.062, false],
		[0.0, 0.35, -0.12, -0.75, 0.0, 0.22, 0.075, true],
		[-0.13, 0.31, -0.1, -0.55, -0.7, 0.18, 0.062, false],
		[0.15, 0.3, -0.08, -0.55, 0.75, 0.18, 0.062, false],
		[0.02, 0.24, -0.21, -1.25, 0.05, 0.17, 0.07, false],
		[-0.09, 0.2, -0.19, -1.35, -0.3, 0.15, 0.055, false],
		[0.1, 0.19, -0.19, -1.35, 0.35, 0.15, 0.055, false],
		[-0.115, 0.305, 0.115, 2.35, 0.25, 0.17, 0.052, false],
		[-0.035, 0.315, 0.145, 2.5, -0.08, 0.18, 0.056, true],
		[0.055, 0.315, 0.145, 2.5, 0.12, 0.18, 0.056, false],
		[0.125, 0.305, 0.105, 2.3, -0.25, 0.16, 0.05, false],
		[-0.18, 0.22, 0.045, PI, -0.12, 0.13, 0.035, false],
		[0.18, 0.22, 0.045, PI, 0.12, 0.13, 0.035, false],
	]
	for tf in tufts:
		var spike := W.cone(tf[6], tf[5], hair_hi if tf[7] else hair, tf[0], tf[1], tf[2], 7)
		spike.rotation.x = tf[3]
		spike.rotation.z = tf[4]
		head.add_child(spike)

	# ----- arms -----
	for side in [-1, 1]:
		var arm: Node3D = arm_l if side < 0 else arm_r
		var fore: Node3D = fore_l if side < 0 else fore_r
		arm.position = Vector3(side * 0.275, 0.59, 0)
		torso.add_child(arm)
		var pad := W.sphere(0.095, vest, 0, 0.0, 0, 12, 10)
		pad.scale = Vector3(1.0, 0.85, 1.0)
		arm.add_child(pad)
		arm.add_child(W.capsule(0.062, 0.2, shirt, 0, -0.17, 0))
		fore.position = Vector3(0, -0.33, 0)
		arm.add_child(fore)
		fore.add_child(W.capsule(0.052, 0.18, shirt, 0, -0.14, 0))
		fore.add_child(W.box(0.115, 0.07, 0.125, vest_d, 0, -0.265, 0))
		var hand := W.sphere(0.062, skin, 0, -0.345, 0, 10, 8)
		hand.scale = Vector3(0.9, 1.1, 0.85)
		fore.add_child(hand)

func set_scale(s: float) -> void:
	root.scale = Vector3(s, s, s)

func animate(dt: float, _speed := 0.0) -> void:
	phase += dt
	var t := phase
	var moving := mode == "walk" or mode == "run"
	var hips_y := base_y
	var torso_x := 0.0
	var torso_y := 0.0
	var hips_yaw := 0.0
	var head_x := 0.0
	var head_yaw := 0.0
	var leg_swing := 0.0
	var leg_r_swing := 0.0
	var arm_swing := 0.0
	var arm_out := 0.1
	var fore := -0.16

	if moving:
		var run := mode == "run"
		var amp := 0.98 if run else 0.58
		var p := t * (11.0 if run else 7.6)
		var s := sin(p)
		leg_swing = -s * amp
		leg_r_swing = s * amp
		shin_l.rotation.x = maxf(0.0, sin(p + 1.5)) * (1.25 if run else 0.9)
		shin_r.rotation.x = maxf(0.0, sin(p + 1.5 + PI)) * (1.25 if run else 0.9)
		arm_swing = s * amp * 0.85
		arm_out = 0.13 + (0.06 if run else 0.0)
		fore = -1.15 if run else -0.55
		hips_y = base_y + absf(s) * (0.05 if run else 0.022)
		torso_x = 0.2 if run else 0.05
		torso_y = s * 0.09
		hips_yaw = -s * 0.07
		head_x = -0.14 if run else -0.035
		head_yaw = -torso_y * 0.6
	else:
		var b := sin(t * 1.7)
		hips_y = base_y + sin(t * 1.8) * 0.007
		torso_x = b * 0.02
		torso_y = sin(t * 0.6) * 0.05
		head_yaw = sin(t * 0.55) * 0.16
		head_x = sin(t * 1.3) * 0.02
		arm_swing = sin(t * 1.5) * 0.05
		arm_out = 0.11
		fore = -0.2
		shin_l.rotation.x = 0.0
		shin_r.rotation.x = 0.0

	hips.position.y = hips_y
	hips.rotation.y = hips_yaw
	torso.rotation.x = torso_x
	torso.rotation.y = torso_y
	head.rotation.x = head_x
	head.rotation.y = head_yaw
	leg_l.rotation.x = leg_swing
	leg_r.rotation.x = leg_r_swing
	arm_l.rotation.x = -arm_swing - 0.04
	arm_r.rotation.x = arm_swing - 0.04
	arm_l.rotation.z = arm_out
	arm_r.rotation.z = -arm_out
	fore_l.rotation.x = fore
	fore_r.rotation.x = fore
