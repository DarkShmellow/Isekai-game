class_name Player
extends RefCounted
# The player character: movement, aging stages, collisions and the follow camera.

const SCALE_TABLE := [[1.0, 0.36], [3.0, 0.44], [5.0, 0.54], [8.0, 0.66], [11.0, 0.76], [14.0, 0.86], [17.0, 0.95], [999.0, 1.0]]
const STEP_UP := 0.4
const JUMP_SPEED := 7.0

var rig
var pos := Vector3.ZERO
var yaw := 0.0
var vy := 0.0
var grounded := true
var cam_yaw := 0.0
var cam_pitch := 0.3
var cam_zoom := 1.0
var first_person := false
var village := false
var age := 0.0
var held := false
var fly := false
var sneak := false
var crawl := false
var control_enabled := true
var city_scale := 0.95
var height_mult := 1.0
var _prev_space := false

static func scale_for_age(a: float) -> float:
	for entry in SCALE_TABLE:
		if a < entry[0]:
			return entry[1]
	return 1.0

func _init(r) -> void:
	rig = r

func set_rig(r) -> void:
	rig = r

func stage() -> String:
	if held:
		return "held"
	if not village:
		return "adult"
	if age < 1.0:
		return "baby"
	if age < 3.0:
		return "crawl"
	if age < 16.0:
		return "kid"
	return "adult"

func scale() -> float:
	return (scale_for_age(age) if village else city_scale) * height_mult

# True when the player is on hands and knees: the baby stage or the Crawl toggle.
func crawling() -> bool:
	var st := stage()
	return st == "crawl" or (crawl and st != "baby" and st != "held")

# Push the player out of solid boxes and cylinders, but only where they are too tall to step on.
# Box format: [Rect2(x, z, w, d), y0, y1]. Cylinder format: [x, z, radius, y0, y1].
func _resolve(p: Vector3, radius: float, body_h: float, boxes: Array, circles: Array) -> Vector3:
	for _it in range(2):
		for b in boxes:
			var rect: Rect2 = b[0]
			var y0: float = b[1]
			var y1: float = b[2]
			if y1 <= p.y + STEP_UP or y0 >= p.y + body_h:
				continue
			var cx: float = clampf(p.x, rect.position.x, rect.end.x)
			var cz: float = clampf(p.z, rect.position.y, rect.end.y)
			var dx: float = p.x - cx
			var dz: float = p.z - cz
			var d2: float = dx * dx + dz * dz
			if d2 < radius * radius:
				if d2 > 1e-6:
					var d: float = sqrt(d2)
					var push: float = radius - d
					p.x += (dx / d) * push
					p.z += (dz / d) * push
				else:
					var pl: float = p.x - rect.position.x
					var pr: float = rect.end.x - p.x
					var pt: float = p.z - rect.position.y
					var pb: float = rect.end.y - p.z
					var mn: float = min(min(pl, pr), min(pt, pb))
					if mn == pl:
						p.x = rect.position.x - radius
					elif mn == pr:
						p.x = rect.end.x + radius
					elif mn == pt:
						p.z = rect.position.y - radius
					else:
						p.z = rect.end.y + radius
		for c in circles:
			var cx2: float = c[0]
			var cz2: float = c[1]
			var cr: float = c[2]
			var cy0: float = c[3]
			var cy1: float = c[4]
			if cy1 <= p.y + STEP_UP or cy0 >= p.y + body_h:
				continue
			var dx2: float = p.x - cx2
			var dz2: float = p.z - cz2
			var d3: float = sqrt(dx2 * dx2 + dz2 * dz2)
			var mn2: float = radius + cr
			if d3 < mn2:
				if d3 > 1e-5:
					p.x = cx2 + (dx2 / d3) * mn2
					p.z = cz2 + (dz2 / d3) * mn2
				else:
					p.x = cx2 + mn2
	return p

# Highest surface under the player feet that can be stood on: ground, terrain or a box/cylinder top.
func _support(p: Vector3, radius: float, boxes: Array, circles: Array, ground_fn) -> float:
	var sup := 0.0
	if ground_fn != null and ground_fn.is_valid():
		sup = maxf(sup, float(ground_fn.call(p.x, p.z)))
	var sr := radius * 0.75
	for b in boxes:
		var rect: Rect2 = b[0]
		var y1: float = b[2]
		if y1 <= sup or y1 > p.y + STEP_UP:
			continue
		var cx: float = clampf(p.x, rect.position.x, rect.end.x)
		var cz: float = clampf(p.z, rect.position.y, rect.end.y)
		var dx: float = p.x - cx
		var dz: float = p.z - cz
		if dx * dx + dz * dz <= sr * sr:
			sup = y1
	for c in circles:
		var y1c: float = c[4]
		if y1c <= sup or y1c > p.y + STEP_UP:
			continue
		var dx2: float = p.x - c[0]
		var dz2: float = p.z - c[1]
		var rr: float = maxf(0.0, c[2] + sr)
		if dx2 * dx2 + dz2 * dz2 <= rr * rr:
			sup = y1c
	return sup

func update(dt: float, input: Dictionary, boxes: Array, circles: Array, ground_fn) -> void:
	var st := stage()
	var s := scale()
	var is_crawling := crawling()
	rig.root.scale = Vector3(s, s, s)
	rig.root.visible = not first_person
	rig.root.position = pos
	rig.root.rotation.y = yaw

	if held or not control_enabled:
		rig.mode = "held" if st == "held" else "idle"
		rig.animate(dt, 0.0)
		return

	var cy := cam_yaw
	var fwd := Vector3(-sin(cy), 0, -cos(cy))
	var right := Vector3(cos(cy), 0, -sin(cy))
	var mz: float = (1.0 if input.get("w", false) else 0.0) - (1.0 if input.get("s", false) else 0.0)
	var mx: float = (1.0 if input.get("d", false) else 0.0) - (1.0 if input.get("a", false) else 0.0)
	var dir := fwd * mz + right * mx
	var moving := dir.length_squared() > 0.001
	if moving:
		dir = dir.normalized()

	var shift: bool = input.get("shift", false)
	var space: bool = input.get("space", false)
	var speed := 0.0
	if fly:
		speed = 9.0
	elif is_crawling:
		speed = 1.15
	elif st == "kid":
		speed = 1.1 if sneak else (4.6 if shift else 2.5)
	elif st == "adult":
		speed = 1.3 if sneak else (5.4 if shift else 3.1)
	else:
		speed = 0.0

	if moving and speed > 0.0:
		pos.x += dir.x * speed * dt
		pos.z += dir.z * speed * dt
		var target_yaw := atan2(dir.x, dir.z)
		var d := target_yaw - yaw
		d = atan2(sin(d), cos(d))
		yaw += d * minf(1.0, dt * 14.0)

	var radius := 0.3 * s + 0.08
	var body_h := 1.8 * s
	pos = _resolve(pos, radius, body_h, boxes, circles)

	if fly and speed == 9.0:
		var up: float = (1.0 if space else 0.0) - (1.0 if shift else 0.0)
		pos.y += up * 6.0 * dt
		if pos.y < 0.0:
			pos.y = 0.0
		vy = 0.0
		grounded = true
	else:
		if not _prev_space and space and grounded and (st == "kid" or st == "adult") and not sneak and not is_crawling:
			vy = JUMP_SPEED
			grounded = false
		var support := _support(pos, radius, boxes, circles, ground_fn)
		if grounded and vy <= 0.0:
			var rise := support - pos.y
			if rise >= -0.5 and rise <= STEP_UP:
				pos.y = support
				vy = 0.0
			elif rise < -0.5:
				grounded = false
		if not grounded:
			vy -= 20.0 * dt
			pos.y += vy * dt
			if vy <= 0.0 and pos.y <= support:
				pos.y = support
				vy = 0.0
				grounded = true
			elif pos.y < 0.0:
				pos.y = 0.0
				vy = 0.0
				grounded = true
	_prev_space = space

	if is_crawling:
		rig.mode = "crawl"
	elif st == "baby":
		rig.mode = "idle"
	elif sneak and moving and not fly:
		rig.mode = "sneak"
	elif moving and not fly and speed > 3.4:
		rig.mode = "run"
	elif moving:
		rig.mode = "walk"
	else:
		rig.mode = "idle"
	rig.animate(dt, speed if moving else 0.0)
	rig.root.position = pos
	rig.root.rotation.y = yaw

func update_camera(cam: Camera3D) -> void:
	var s := scale()
	var h := 1.8 * s
	var cp := cos(cam_pitch)
	var sp := sin(cam_pitch)
	if first_person:
		var eye_y := pos.y + h * 0.92
		var dir := Vector3(-sin(cam_yaw) * cp, -sp, -cos(cam_yaw) * cp)
		cam.position = Vector3(pos.x, eye_y, pos.z)
		cam.look_at(Vector3(pos.x + dir.x, eye_y + dir.y, pos.z + dir.z), Vector3.UP)
	else:
		var target_y := pos.y + h * 0.75
		var dist := (2.2 + 3.4 * s) * cam_zoom
		var cx := pos.x + sin(cam_yaw) * cp * dist
		var cy := maxf(pos.y + 0.3, target_y + sp * dist)
		var cz := pos.z + cos(cam_yaw) * cp * dist
		cam.position = Vector3(cx, cy, cz)
		cam.look_at(Vector3(pos.x, target_y, pos.z), Vector3.UP)
