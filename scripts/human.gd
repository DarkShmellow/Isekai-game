class_name Human
extends RefCounted
# Blocky villager / family character (same shapes as the web version).

var root := Node3D.new()
var hips := Node3D.new()
var head := Node3D.new()
var arm_l := Node3D.new()
var arm_r := Node3D.new()
var leg_l := Node3D.new()
var leg_r := Node3D.new()
var phase := 0.0
var mode := "idle"
var base_hips_y := 0.9

func _init(o: Dictionary = {}) -> void:
	var skin: int = o.get("skin", 0xf2c9a0)
	var hair: int = o.get("hair", 0x2b1d1a)
	var eye: int = o.get("eye", 0x1a1a1a)
	var shirt: int = o.get("shirt", 0x4a6fa5)
	var pants: int = o.get("pants", 0x3a3a4a)
	var female: bool = o.get("female", false)
	var hs: String = o.get("hair_style", "long" if female else "short")

	hips.position.y = base_hips_y
	root.add_child(hips)

	var leg_w := 0.15 if female else 0.17
	leg_l.position = Vector3(-0.11, 0, 0)
	leg_r.position = Vector3(0.11, 0, 0)
	leg_l.add_child(W.box(leg_w, 0.88, 0.18, pants, 0, -0.44, 0))
	leg_r.add_child(W.box(leg_w, 0.88, 0.18, pants, 0, -0.44, 0))
	leg_l.add_child(W.box(leg_w + 0.02, 0.1, 0.26, 0x2a2220, 0, -0.87, 0.03))
	leg_r.add_child(W.box(leg_w + 0.02, 0.1, 0.26, 0x2a2220, 0, -0.87, 0.03))
	hips.add_child(leg_l)
	hips.add_child(leg_r)

	var tw := 0.4 if female else 0.46
	hips.add_child(W.box(tw, 0.62, 0.22 if female else 0.24, shirt, 0, 0.31, 0))
	if female:
		hips.add_child(W.box(0.34, 0.2, 0.14, shirt, 0, 0.44, 0.14))
		hips.add_child(W.box(0.4, 0.24, 0.26, pants, 0, -0.02, 0))

	head.position = Vector3(0, 0.64, 0)
	hips.add_child(head)
	head.add_child(W.box(0.12, 0.08, 0.12, skin, 0, 0.03, 0))
	var hm := W.sphere(0.17, skin, 0, 0.22, 0)
	hm.scale = Vector3(0.95, 1.05, 0.95)
	head.add_child(hm)
	for sx in [-0.06, 0.06]:
		head.add_child(W.box(0.035, 0.05, 0.02, eye, sx, 0.23, 0.16))
	var hc := W.sphere(0.185, hair, 0, 0.23, -0.01)
	hc.scale = Vector3(1, 1, 1)
	head.add_child(hc)
	# flatten the hair cap so the face stays clear
	hc.position.y = 0.25
	hc.scale = Vector3(1.0, 0.8, 1.0)
	match hs:
		"long":
			head.add_child(W.box(0.36, 0.42, 0.1, hair, 0, 0.02, -0.13))
			head.add_child(W.box(0.08, 0.34, 0.14, hair, -0.16, 0.06, 0))
			head.add_child(W.box(0.08, 0.34, 0.14, hair, 0.16, 0.06, 0))
		"ponytail":
			head.add_child(W.box(0.12, 0.46, 0.1, hair, 0, 0.02, -0.21))
			head.add_child(W.box(0.18, 0.08, 0.12, hair, 0, 0.24, -0.18))
		"bun":
			head.add_child(W.sphere(0.11, hair, 0, 0.43, -0.05))
		"spiky":
			for sx in [-0.09, 0.09]:
				var sp := W.box(0.09, 0.2, 0.09, hair, sx, 0.42, 0)
				sp.rotation.z = -0.5 * signf(sx)
				head.add_child(sp)
			var sp0 := W.box(0.1, 0.22, 0.1, hair, 0, 0.44, 0.02)
			sp0.rotation.x = -0.25
			head.add_child(sp0)

	var arm_w := 0.11 if female else 0.13
	arm_l.position = Vector3(-(tw / 2.0 + 0.05), 0.58, 0)
	arm_r.position = Vector3(tw / 2.0 + 0.05, 0.58, 0)
	arm_l.add_child(W.box(arm_w, 0.56, 0.14, shirt, 0, -0.28, 0))
	arm_r.add_child(W.box(arm_w, 0.56, 0.14, shirt, 0, -0.28, 0))
	arm_l.add_child(W.box(arm_w, 0.12, 0.13, skin, 0, -0.62, 0))
	arm_r.add_child(W.box(arm_w, 0.12, 0.13, skin, 0, -0.62, 0))
	hips.add_child(arm_l)
	hips.add_child(arm_r)

	if o.has("scale"):
		set_scale(o["scale"])

func set_scale(s: float) -> void:
	root.scale = Vector3(s, s, s)

func animate(dt: float, _speed := 0.0) -> void:
	phase += dt
	var t := phase
	var p := t * (12.0 if mode == "run" else 9.0 if mode == "crawl" else 6.0 if mode == "sneak" else 7.0)
	var hips_y := base_hips_y
	var hips_rx := 0.0
	var leg_swing := 0.0
	var a_l := 0.0
	var a_r := 0.0
	var arm_out := 0.07
	var bob := 0.0
	var head_rx := 0.0

	if mode == "walk" or mode == "run":
		var amp := 0.95 if mode == "run" else 0.55
		leg_swing = sin(p) * amp
		a_l = -sin(p) * amp * 0.85
		a_r = sin(p) * amp * 0.85
		bob = absf(sin(p)) * (0.055 if mode == "run" else 0.028)
		hips_rx = 0.16 if mode == "run" else 0.03
		head_rx = -hips_rx * 0.6
	elif mode == "sneak":
		hips_rx = 0.55
		hips_y = base_hips_y - 0.1
		leg_swing = sin(p) * 0.32
		a_l = -sin(p) * 0.28
		a_r = sin(p) * 0.28
		head_rx = -0.5
	elif mode == "crawl":
		hips_rx = 1.25
		hips_y = 0.38
		leg_swing = sin(p) * 0.45
		a_l = -1.05 + sin(p) * 0.45
		a_r = -1.05 - sin(p) * 0.45
		arm_out = 0.12
		bob = absf(sin(p)) * 0.015
		head_rx = -0.95
	elif mode == "held":
		hips_rx = 0.35
		a_l = -2.1
		a_r = -2.1
		leg_swing = 0.35
		bob = sin(t * 2.5) * 0.012
		head_rx = -0.2
	elif mode == "carry":
		a_l = -1.9
		a_r = -1.9
		arm_out = 0.3
		bob = sin(t * 2.0) * 0.008
	else:
		a_l = sin(t * 1.6) * 0.04
		a_r = -sin(t * 1.6) * 0.04
		bob = sin(t * 1.8) * 0.006

	hips.position.y = hips_y + bob
	hips.rotation.x = hips_rx
	leg_l.rotation.x = leg_swing
	leg_r.rotation.x = -leg_swing
	arm_l.rotation.x = a_l
	arm_r.rotation.x = a_r
	arm_l.rotation.z = arm_out
	arm_r.rotation.z = -arm_out
	head.rotation.x = head_rx
