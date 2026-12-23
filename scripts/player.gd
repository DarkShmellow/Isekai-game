class_name Player
extends RefCounted
# The player character: movement, aging stages, collisions and the follow camera.

const SCALE_TABLE := [[1.0, 0.36], [3.0, 0.44], [5.0, 0.54], [8.0, 0.66], [11.0, 0.76], [14.0, 0.86], [17.0, 0.95], [999.0, 1.0]]

var rig: Human
var pos := Vector3.ZERO
var yaw := 0.0
var vy := 0.0
var grounded := true
var cam_yaw := 0.0
var cam_pitch := 0.3
var cam_zoom := 1.0
var cam_bounds = null  # Dictionary {min_x, max_x, min_z, max_z, max_y} or null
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

func _init(r: Human) -> void:
	rig = r

func set_rig(r: Human) -> void:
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

func update(dt: float, input: Dictionary, boxes: Array, circles: Array, boundary) -> void:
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

	if fly and speed == 9.0:
		var up: float = (1.0 if space else 0.0) - (1.0 if shift else 0.0)
		pos.y += up * 6.0 * dt
		if pos.y < 0.0:
			pos.y = 0.0
		vy = 0.0
		grounded = true
	else:
		if not _prev_space and space and grounded and (st == "kid" or st == "adult") and not sneak and not is_crawling:
			vy = 5.6
			grounded = false
		vy -= 20.0 * dt
		pos.y += vy * dt
		if pos.y <= 0.0:
			pos.y = 0.0
			vy = 0.0
			grounded = true
	_prev_space = space

	var radius := 0.3 * s + 0.08
	pos = W.box_clamp(pos, radius, boxes, circles)
	if boundary != null:
		if boundary is Dictionary:
			# two walk areas: the village circle and the showcase rectangle to the north
			var bd: Dictionary = boundary
			var circ: Vector3 = bd["circle"]  # x, z, radius
			var rect: Rect2 = bd["rect"]      # x, z, width, depth
			var dx0 := pos.x - circ.x
			var dz0 := pos.z - circ.y
			var dd0 := sqrt(dx0 * dx0 + dz0 * dz0)
			var in_c := dd0 <= circ.z
			var in_r := rect.has_point(Vector2(pos.x, pos.z))
			if not in_c and not in_r:
				var cx := circ.x + (dx0 / dd0) * circ.z if dd0 > 1e-6 else circ.x + circ.z
				var cz := circ.y + (dz0 / dd0) * circ.z if dd0 > 1e-6 else circ.y
				var rx := clampf(pos.x, rect.position.x, rect.end.x)
				var rz := clampf(pos.z, rect.position.y, rect.end.y)
				if Vector2(pos.x - rx, pos.z - rz).length_squared() <= Vector2(pos.x - cx, pos.z - cz).length_squared():
					pos.x = rx
					pos.z = rz
				else:
					pos.x = cx
					pos.z = cz
		else:
			var bv: Vector3 = boundary  # x, z, radius
			var dx := pos.x - bv.x
			var dz := pos.z - bv.y
			var dd := sqrt(dx * dx + dz * dz)
			if dd > bv.z:
				pos.x = bv.x + (dx / dd) * bv.z
				pos.z = bv.y + (dz / dd) * bv.z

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
		# inside a room the camera looks down from above, so the walls do not block the view
		var in_room: bool = cam_bounds != null
		var pitch := maxf(cam_pitch, 1.02) if in_room else cam_pitch
		var cp2 := cos(pitch)
		var sp2 := sin(pitch)
		var dist := 6.0 if in_room else (2.2 + 3.4 * s) * cam_zoom
		var cx := pos.x + sin(cam_yaw) * cp2 * dist
		var cy := maxf(0.3, target_y + sp2 * dist)
		var cz := pos.z + cos(cam_yaw) * cp2 * dist
		if in_room:
			var b: Dictionary = cam_bounds
			cx = clampf(cx, b["min_x"], b["max_x"])
			cz = clampf(cz, b["min_z"], b["max_z"])
			cy = minf(b["max_y"], cy)
		cam.position = Vector3(cx, cy, cz)
		cam.look_at(Vector3(pos.x, target_y, pos.z), Vector3.UP)
