class_name Human
extends RefCounted
# Anime-style character built in code (no outside files or websites needed).
# Made of smooth parts: slim body, big anime eyes, hair made of strands, toon shading.
# Parts can be swapped by the character maker (body, hair style, eye shape, colours, outfit, height).

var root := Node3D.new()
var hips := Node3D.new()
var head := Node3D.new()
var arm_l := Node3D.new()
var arm_r := Node3D.new()
var leg_l := Node3D.new()
var leg_r := Node3D.new()
var phase := 0.0
var mode := "idle"
var base_hips_y := 0.90
var female := false

static var _mats: Dictionary = {}
static var _sphere_mesh: SphereMesh

# ---------------- materials ----------------

static func _toon(hex: int) -> StandardMaterial3D:
	var key := "t%d" % hex
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		var c := W.col(hex)
		# The world light is strong, so the base colour is lowered to keep the true colour
		# in the light and a soft, bright shadow (the anime two-tone look).
		m.albedo_color = c * 0.60
		m.roughness = 0.95
		m.metallic = 0.0
		m.metallic_specular = 0.05
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.rim_enabled = true
		m.rim = 0.18
		m.rim_tint = 0.5
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.06
		_mats[key] = m
	return _mats[key]

static func _flat(hex: int, alpha := 1.0) -> StandardMaterial3D:
	var key := "f%d_%d" % [hex, int(round(alpha * 100.0))]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		var c := W.col(hex)
		c.a = alpha
		m.albedo_color = c
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if alpha < 0.999:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats[key] = m
	return _mats[key]

static func _tone(hex: int, amount: float) -> int:
	# lighten (amount > 0) or darken (amount < 0) a hex colour
	var c := W.col(hex)
	c = c.lightened(amount) if amount >= 0.0 else c.darkened(-amount)
	return c.to_html(false).hex_to_int()

# ---------------- mesh helpers ----------------

func _ell(parent: Node3D, mat: Material, pos: Vector3, rad: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 1.0
		_sphere_mesh.height = 2.0
		_sphere_mesh.radial_segments = 14
		_sphere_mesh.rings = 8
	var mi := MeshInstance3D.new()
	mi.mesh = _sphere_mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = rad
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _lathe(parent: Node3D, mat: Material, rings: Array, segs := 20, y_off := 0.0) -> MeshInstance3D:
	# rings: [y, rx, rz, cz] from top to bottom. y_off is added to every y.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := rings.size()
	for i in range(n):
		var r: Array = rings[i]
		for j in range(segs + 1):
			var a := TAU * float(j) / float(segs)
			st.set_uv(Vector2(float(j) / float(segs), float(i) / float(maxi(n - 1, 1))))
			st.add_vertex(Vector3(r[1] * sin(a), r[0] + y_off, r[3] + r[2] * cos(a)))
	for i in range(n - 1):
		for j in range(segs):
			var a0 := i * (segs + 1) + j
			var a1 := a0 + 1
			var b0 := a0 + (segs + 1)
			var b1 := b0 + 1
			st.add_index(a0)
			st.add_index(a1)
			st.add_index(b1)
			st.add_index(a0)
			st.add_index(b1)
			st.add_index(b0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _tube(parent: Node3D, mat: Material, pts: Array, rxs: Array, rzs: Array, sides := 8) -> MeshInstance3D:
	# Smooth tapered tube along points. rxs goes along the side axis, rzs along the front axis.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for i in range(n):
		var t: Vector3
		if i == 0:
			t = pts[1] - pts[0]
		elif i == n - 1:
			t = pts[n - 1] - pts[n - 2]
		else:
			t = pts[i + 1] - pts[i - 1]
		if t.length_squared() < 1e-12:
			t = Vector3(0, -1, 0)
		t = t.normalized()
		var ref := Vector3(0, 0, 1)
		if absf(t.dot(ref)) > 0.95:
			ref = Vector3(0, 1, 0)
		var s1 := t.cross(ref).normalized()
		var s2 := s1.cross(t).normalized()
		for j in range(sides + 1):
			var a := TAU * float(j) / float(sides)
			st.set_uv(Vector2(float(j) / float(sides), float(i) / float(maxi(n - 1, 1))))
			st.add_vertex(pts[i] + s1 * (cos(a) * rxs[i]) + s2 * (sin(a) * rzs[i]))
	for i in range(n - 1):
		for j in range(sides):
			var a0 := i * (sides + 1) + j
			var a1 := a0 + 1
			var b0 := a0 + (sides + 1)
			var b1 := b0 + 1
			st.add_index(a0)
			st.add_index(a1)
			st.add_index(b1)
			st.add_index(a0)
			st.add_index(b1)
			st.add_index(b0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _limb(parent: Node3D, mat: Material, a: Vector3, b: Vector3, ra: float, rb: float, bulge := 0.0, sides := 10) -> MeshInstance3D:
	# Simple two-point tapered limb, with a soft middle ring.
	var mid := (a + b) * 0.5 + Vector3(0, 0, -bulge)
	var rm := (ra + rb) * 0.5 + bulge * 0.8
	return _tube(parent, mat, [a, mid, b], [ra, rm, rb], [ra * 1.04, rm * 1.06, rb * 1.04], sides)

func _strand(parent: Node3D, mat: Material, base: Vector3, length: float, rx: float, rz: float, bend: Vector3, sides := 7, segs := 6) -> void:
	# Hair lock: hangs down from base, tapers to a point, bends toward 'bend' at the tip.
	var pts: Array = []
	var rxs: Array = []
	var rzs: Array = []
	for k in range(segs + 1):
		var t := float(k) / float(segs)
		pts.append(base + Vector3(bend.x * t * t, bend.y * t * t - length * t, bend.z * t * t))
		var prof := pow(1.0 - t, 0.62) * (0.30 + 0.70 * clampf(t * 5.0, 0.0, 1.0))
		rxs.append(maxf(rx * prof, 0.0025))
		rzs.append(maxf(rz * prof, 0.0025))
	pts.append(base + bend + Vector3(0, -length * 1.06, 0))
	rxs.append(0.0012)
	rzs.append(0.0012)
	_tube(parent, mat, pts, rxs, rzs, sides)

func _tuft(parent: Node3D, mat: Material, base: Vector3, dir: Vector3, length: float, r: float, sides := 7, segs := 5) -> void:
	# Short pointed hair spike in any direction.
	var d := dir.normalized()
	var pts: Array = []
	var rad: Array = []
	for k in range(segs + 1):
		var t := float(k) / float(segs)
		pts.append(base + d * (length * t))
		var prof := pow(1.0 - t, 0.6) * (0.35 + 0.65 * clampf(t * 5.0, 0.0, 1.0))
		rad.append(maxf(r * prof, 0.0025))
	pts.append(base + d * (length * 1.08))
	rad.append(0.0012)
	_tube(parent, mat, pts, rad, rad, sides)

# ---------------- build ----------------

func _init(o: Dictionary = {}) -> void:
	female = o.get("female", false)
	var skin_hex: int = o.get("skin", 0xf2c9a0)
	var hair_hex: int = o.get("hair", 0x2b1d1a)
	var eye_hex: int = o.get("eye", 0x1a1a1a)
	var shirt_hex: int = o.get("shirt", 0x4a6fa5)
	var bottom_hex: int = o.get("pants", 0x3a3a4a)
	var style: String = o.get("hair_style", "long" if female else "short")
	var eye_style: String = o.get("eye_style", "round")
	var outfit: String = o.get("outfit", "skirt" if female else "pants")

	hips.position.y = base_hips_y
	root.add_child(hips)

	_build_body(hips, skin_hex, shirt_hex, bottom_hex, outfit, eye_hex)

	head.position = Vector3(0, 1.60 - base_hips_y, 0)
	hips.add_child(head)
	_build_head(skin_hex, hair_hex, eye_hex, shirt_hex, style, eye_style)

	if o.has("scale"):
		set_scale(o["scale"])

func _build_body(parent: Node3D, skin_hex: int, shirt_hex: int, bottom_hex: int, outfit: String, accent_hex: int) -> void:
	var skin := _toon(skin_hex)
	var shirt := _toon(shirt_hex)
	var bottom := _toon(bottom_hex)
	var shoe := _toon(0x3a2a24)
	var sock := _toon(0xf4f4f8)
	var accent := _toon(accent_hex)
	var long_sleeve: bool = outfit != "skirt"
	var aw := 0.92 if female else 1.0

	# --- torso: shirt (top) ---
	var shoulder_rx := 0.138 if female else 0.158
	var shirt_rings := [
		[1.452, 0.056, 0.050, 0.0],
		[1.438, 0.084, 0.066, 0.0],
		[1.410, shoulder_rx * 0.94, 0.080, 0.0],
		[1.370, shoulder_rx, 0.094, 0.0],
		[1.300, shoulder_rx + 0.004, 0.102, 0.0],
		[1.225, (0.134 if female else 0.150), (0.112 if female else 0.104), (0.008 if female else 0.0)],
		[1.140, (0.104 if female else 0.120), 0.086, 0.0],
		[1.070, (0.112 if female else 0.128), 0.090, 0.0],
		[1.005, (0.142 if female else 0.152), 0.104, 0.0],
	]
	_lathe(parent, shirt, shirt_rings, 22, -base_hips_y)

	# --- pelvis (bottom colour / skirt colour) ---
	var hip_rx := 0.156 if female else 0.146
	var pelvis_rings := [
		[1.060, 0.116, 0.090, 0.0],
		[1.020, 0.146, 0.100, 0.0],
		[0.960, hip_rx, 0.104, -0.004],
		[0.900, hip_rx - 0.016, 0.098, -0.004],
		[0.860, 0.095, 0.080, 0.0],
		[0.830, 0.040, 0.050, 0.0],
		[0.820, 0.012, 0.020, 0.0],
	]
	_lathe(parent, bottom, pelvis_rings, 22, -base_hips_y)

	if outfit == "skirt":
		var skirt_rings := [
			[1.062, 0.122, 0.094, 0.0],
			[1.000, 0.155, 0.120, 0.0],
			[0.900, 0.192, 0.148, 0.0],
			[0.780, 0.228, 0.176, 0.0],
			[0.680, 0.250, 0.194, 0.0],
			[0.640, 0.255, 0.198, 0.0],
		]
		_lathe(parent, bottom, skirt_rings, 26, -base_hips_y)
		# small waist band
		_lathe(parent, _toon(_tone(bottom_hex, -0.18)), [[1.070, 0.118, 0.092, 0.0], [1.048, 0.128, 0.099, 0.0]], 22, -base_hips_y)

	# --- chest ribbon (girls in a skirt outfit) ---
	if outfit == "skirt":
		var by := 1.305 - base_hips_y
		_ell(parent, accent, Vector3(-0.026, by, 0.107), Vector3(0.030, 0.017, 0.010), Vector3(0, 0, 0.35))
		_ell(parent, accent, Vector3(0.026, by, 0.107), Vector3(0.030, 0.017, 0.010), Vector3(0, 0, -0.35))
		_ell(parent, accent, Vector3(0.0, by, 0.112), Vector3(0.011, 0.013, 0.009))
		_strand(parent, accent, Vector3(-0.008, by - 0.006, 0.110), 0.075, 0.012, 0.006, Vector3(-0.022, 0, 0.0), 6, 4)
		_strand(parent, accent, Vector3(0.008, by - 0.006, 0.110), 0.075, 0.012, 0.006, Vector3(0.022, 0, 0.0), 6, 4)

	# --- collar trim for a blouse look ---
	if outfit == "skirt":
		var collar := _toon(0xf6f6fa)
		_ell(parent, collar, Vector3(-0.030, 1.415 - base_hips_y, 0.056), Vector3(0.036, 0.010, 0.024), Vector3(0.35, 0, 0.35))
		_ell(parent, collar, Vector3(0.030, 1.415 - base_hips_y, 0.056), Vector3(0.036, 0.010, 0.024), Vector3(0.35, 0, -0.35))

	# --- neck ---
	_limb(parent, skin, Vector3(0, 1.415 - base_hips_y, -0.004), Vector3(0, 1.505 - base_hips_y, -0.008), 0.043, 0.038, 0.0, 10)

	# --- legs ---
	leg_l.position = Vector3(-(0.070 if female else 0.076), 0, 0)
	leg_r.position = Vector3((0.070 if female else 0.076), 0, 0)
	parent.add_child(leg_l)
	parent.add_child(leg_r)
	for leg in [leg_l, leg_r]:
		var leg_upper_mat: Material = skin if outfit == "skirt" else bottom
		var leg_lower_mat: Material = bottom if outfit == "pants" else skin
		if outfit == "shorts":
			_limb(leg, bottom, Vector3(0, 0.005, 0), Vector3(0, -0.275, 0), 0.088, 0.077, 0.0, 12)
		_ell(leg, leg_upper_mat, Vector3(0, 0.0, 0), Vector3(0.079, 0.085, 0.086))
		_limb(leg, leg_upper_mat, Vector3(0, 0.0, 0), Vector3(0, -0.42, 0), 0.080, 0.056, 0.004, 12)
		_ell(leg, leg_lower_mat, Vector3(0, -0.43, 0.004), Vector3(0.056, 0.060, 0.061))
		_limb(leg, leg_lower_mat, Vector3(0, -0.43, 0), Vector3(0, -0.80, 0), 0.054, 0.032, 0.006, 12)
		if outfit == "skirt":
			# white knee-high socks
			_limb(leg, sock, Vector3(0, -0.48, 0), Vector3(0, -0.805, 0), 0.064, 0.042, 0.0, 12)
			_ell(leg, sock, Vector3(0, -0.48, 0), Vector3(0.060, 0.012, 0.062))
		elif outfit == "shorts":
			# short white socks
			_limb(leg, sock, Vector3(0, -0.705, 0), Vector3(0, -0.805, 0), 0.052, 0.044, 0.0, 12)
			_ell(leg, sock, Vector3(0, -0.705, 0), Vector3(0.049, 0.010, 0.051))
		# shoe with a slightly rounded toe
		_ell(leg, shoe, Vector3(0, -0.860, 0.030), Vector3(0.050, 0.043, 0.106))
		_ell(leg, shoe, Vector3(0, -0.845, -0.030), Vector3(0.046, 0.050, 0.060))

	# --- arms ---
	var arm_x := shoulder_rx + 0.004
	arm_l.position = Vector3(-arm_x, 1.365 - base_hips_y, 0)
	arm_r.position = Vector3(arm_x, 1.365 - base_hips_y, 0)
	parent.add_child(arm_l)
	parent.add_child(arm_r)
	for arm in [arm_l, arm_r]:
		if long_sleeve:
			_ell(arm, shirt, Vector3(0, 0.004, 0), Vector3(0.056 * aw, 0.050 * aw, 0.058 * aw))
			_limb(arm, shirt, Vector3(0, 0, 0), Vector3(0, -0.27, 0), 0.049 * aw, 0.040 * aw, 0.0, 10)
			_ell(arm, shirt, Vector3(0, -0.27, 0), Vector3(0.041 * aw, 0.043 * aw, 0.043 * aw))
			_limb(arm, shirt, Vector3(0, -0.27, 0), Vector3(0, -0.52, 0), 0.039 * aw, 0.030 * aw, 0.0, 10)
			# cuff
			_limb(arm, _toon(_tone(shirt_hex, -0.12)), Vector3(0, -0.495, 0), Vector3(0, -0.522, 0), 0.034 * aw, 0.033 * aw, 0.0, 10)
			_ell(arm, skin, Vector3(0, -0.565, 0.006), Vector3(0.026 * aw, 0.050, 0.032 * aw))
		else:
			# puffed short sleeve and bare arm
			_ell(arm, shirt, Vector3(0, 0.0, 0), Vector3(0.052 * aw, 0.054 * aw, 0.054 * aw))
			_limb(arm, shirt, Vector3(0, 0.01, 0), Vector3(0, -0.105, 0), 0.055 * aw, 0.048 * aw, 0.0, 10)
			_ell(arm, shirt, Vector3(0, -0.105, 0), Vector3(0.043 * aw, 0.020, 0.043 * aw))
			_limb(arm, skin, Vector3(0, 0, 0), Vector3(0, -0.27, 0), 0.044 * aw, 0.036 * aw, 0.0, 10)
			_ell(arm, skin, Vector3(0, -0.27, 0), Vector3(0.038 * aw, 0.040 * aw, 0.040 * aw))
			_limb(arm, skin, Vector3(0, -0.27, 0), Vector3(0, -0.52, 0), 0.036 * aw, 0.027 * aw, 0.0, 10)
			_ell(arm, skin, Vector3(0, -0.565, 0.006), Vector3(0.026 * aw, 0.050, 0.031 * aw))

func _build_head(skin_hex: int, hair_hex: int, eye_hex: int, shirt_hex: int, style: String, eye_style: String) -> void:
	var skin := _toon(skin_hex)
	var hair := _toon(hair_hex)
	var white := _flat(0xfdfdff)
	var iris := _flat(_tone(eye_hex, 0.05))
	var iris_light := _flat(_tone(eye_hex, 0.42))
	var dark := _flat(0x1b1420)
	var lash := _toon(_tone(hair_hex, -0.35))
	var brow := _toon(_tone(hair_hex, -0.15))

	# --- head shape: wide cheeks, small chin ---
	var head_rings := [
		[0.130, 0.020, 0.020, 0.0],
		[0.122, 0.062, 0.066, 0.0],
		[0.100, 0.092, 0.100, 0.0],
		[0.060, 0.107, 0.114, 0.0],
		[0.010, 0.110, 0.118, 0.0],
		[-0.035, 0.104, 0.116, 0.002],
		[-0.070, 0.088, 0.106, 0.008],
		[-0.098, 0.060, 0.086, 0.018],
		[-0.120, 0.034, 0.058, 0.030],
		[-0.135, 0.010, 0.020, 0.040],
	]
	_lathe(head, skin, head_rings, 24, 0.0)

	# ears
	_ell(head, skin, Vector3(-0.108, -0.012, -0.004), Vector3(0.014, 0.032, 0.022))
	_ell(head, skin, Vector3(0.108, -0.012, -0.004), Vector3(0.014, 0.032, 0.022))

	# --- anime eyes ---
	for s in [-1.0, 1.0]:
		_add_eye(s, eye_style, white, iris, iris_light, dark, lash, brow)

	# --- nose, mouth, blush ---
	_ell(head, skin, Vector3(0, -0.045, 0.114), Vector3(0.005, 0.007, 0.006))
	var mouth_mat := _flat(0x9a4650)
	var mpts: Array = []
	var mrad: Array = []
	for k in range(7):
		var t := float(k) / 6.0
		var mx := lerpf(-0.017, 0.017, t)
		mpts.append(Vector3(mx, -0.076 - 0.006 * sin(t * PI), 0.111))
		mrad.append(0.0026 + 0.0008 * sin(t * PI))
	_tube(head, mouth_mat, mpts, mrad, mrad, 6)
	var blush := _flat(0xf58a8a, 0.30)
	_ell(head, blush, Vector3(-0.064, -0.048, 0.078), Vector3(0.020, 0.009, 0.006))
	_ell(head, blush, Vector3(0.064, -0.048, 0.078), Vector3(0.020, 0.009, 0.006))

	# --- hair cap (covers top, sides and back of the head) ---
	_ell(head, hair, Vector3(0, 0.035, -0.030), Vector3(0.121, 0.121, 0.126))
	_ell(head, hair, Vector3(0, -0.010, -0.045), Vector3(0.113, 0.110, 0.106))
	# hairline base across the forehead, so the fringe has no gaps
	_ell(head, hair, Vector3(0, 0.082, 0.040), Vector3(0.101, 0.046, 0.070))
	_build_hair(style, hair, hair_hex, shirt_hex, eye_hex)

func _add_eye(s: float, style: String, white: Material, iris: Material, iris_light: Material, dark: Material, lash: Material, brow: Material) -> void:
	var x := 0.046 * s
	var ey := -0.008
	var z0 := 0.098
	var ew := 0.027
	var eh := 0.035
	var tilt := -0.08 * s
	var lash_w := 1.15
	if style == "sharp":
		ew = 0.029
		eh = 0.027
		tilt = -0.20 * s
		lash_w = 1.28
	elif style == "soft":
		ew = 0.028
		eh = 0.031
		tilt = 0.05 * s
	var rot := Vector3(0, 0, tilt)
	# eye white
	_ell(head, white, Vector3(x, ey, z0), Vector3(ew, eh, 0.012), rot)
	# iris and its bright lower half
	var iw := ew * 0.64
	var ih := eh * 0.80
	_ell(head, iris, Vector3(x, ey, z0 + 0.006), Vector3(iw, ih, 0.010), rot)
	_ell(head, iris_light, Vector3(x, ey - ih * 0.34, z0 + 0.009), Vector3(iw * 0.70, ih * 0.40, 0.007), rot)
	# pupil
	_ell(head, dark, Vector3(x, ey + 0.001, z0 + 0.013), Vector3(iw * 0.42, ih * 0.42, 0.006), rot)
	# white highlights (same side on both eyes, like anime art)
	_ell(head, white, Vector3(x - iw * 0.33, ey + ih * 0.38, z0 + 0.017), Vector3(iw * 0.34, iw * 0.34, 0.005))
	_ell(head, white, Vector3(x + iw * 0.33, ey - ih * 0.36, z0 + 0.017), Vector3(iw * 0.17, iw * 0.17, 0.004))
	# upper lash line and outer flick
	_ell(head, lash, Vector3(x, ey + eh * 0.90, z0 + 0.004), Vector3(ew * lash_w, 0.0075, 0.010), rot)
	_ell(head, lash, Vector3(x + s * ew * 1.02, ey + eh * 0.80, z0 + 0.004), Vector3(ew * 0.30, 0.0055, 0.008), Vector3(0, 0, tilt - s * 0.45))
	# eyebrow
	_ell(head, brow, Vector3(x + s * 0.002, ey + 0.058, 0.102), Vector3(0.026, 0.0048, 0.004), Vector3(0, 0, -s * 0.10))

func _build_hair(style: String, hair: Material, hair_hex: int, shirt_hex: int, eye_hex: int) -> void:
	var tie := _toon(eye_hex)

	# front fringe (bangs) shared by most styles
	if style == "spiky":
		_bangs_spiky(hair)
	else:
		_bangs(hair, style)

	match style:
		"short":
			_side_locks(hair, 0.150, 0.022, 0.032, 0.010)
			_back_short(hair, 0.105, 0.030, 0.022)
		"long":
			_side_locks(hair, 0.340, 0.026, 0.034, 0.014)
			_back_curtain(hair, 0.540, 0.420, 0.042, 0.022, -0.040)
			# two locks falling over the chest
			for sx in [-1.0, 1.0]:
				_strand(head, hair, Vector3(sx * 0.086, 0.030, 0.075), 0.360, 0.026, 0.022, Vector3(sx * -0.014, 0, 0.020))
		"bob":
			_side_locks(hair, 0.175, 0.030, 0.034, 0.020)
			for k in range(11):
				var a := deg_to_rad(84.0 + 19.2 * k)
				var bx := 0.112 * sin(a)
				var bz := -0.030 + 0.118 * cos(a)
				_strand(head, hair, Vector3(bx, 0.035, bz), 0.190, 0.040, 0.024, Vector3(-bx * 0.10, 0, 0.052))
		"ponytail":
			_side_locks(hair, 0.200, 0.020, 0.026, 0.006)
			_back_short(hair, 0.090, 0.030, 0.022)
			# hair tie and tail at the back of the head
			_ell(head, hair, Vector3(0, 0.090, -0.115), Vector3(0.050, 0.050, 0.046))
			_ell(head, tie, Vector3(0, 0.080, -0.140), Vector3(0.032, 0.026, 0.024))
			_strand(head, hair, Vector3(0, 0.080, -0.145), 0.430, 0.044, 0.040, Vector3(0, 0.02, -0.070), 9, 8)
			_strand(head, hair, Vector3(-0.030, 0.085, -0.140), 0.380, 0.030, 0.028, Vector3(-0.030, 0.0, -0.060), 8, 7)
			_strand(head, hair, Vector3(0.030, 0.085, -0.140), 0.380, 0.030, 0.028, Vector3(0.030, 0.0, -0.060), 8, 7)
		"twin":
			_side_locks(hair, 0.210, 0.022, 0.028, 0.008)
			_back_short(hair, 0.100, 0.030, 0.022)
			for sx in [-1.0, 1.0]:
				_ell(head, hair, Vector3(sx * 0.112, 0.060, -0.042), Vector3(0.042, 0.042, 0.040))
				_ell(head, tie, Vector3(sx * 0.128, 0.060, -0.042), Vector3(0.026, 0.030, 0.028))
				_strand(head, hair, Vector3(sx * 0.132, 0.055, -0.044), 0.420, 0.044, 0.040, Vector3(sx * 0.105, 0.0, 0.030), 9, 8)
				_strand(head, hair, Vector3(sx * 0.128, 0.070, -0.060), 0.340, 0.028, 0.026, Vector3(sx * 0.070, 0.0, -0.010), 8, 7)
		"bun":
			_side_locks(hair, 0.160, 0.022, 0.030, 0.010)
			_back_short(hair, 0.085, 0.030, 0.022)
			_ell(head, hair, Vector3(0, 0.118, -0.090), Vector3(0.064, 0.064, 0.064))
			_ell(head, tie, Vector3(0, 0.070, -0.120), Vector3(0.040, 0.018, 0.030))
		"spiky":
			# messy spikes on top and at the back
			_tuft(head, hair, Vector3(0, 0.130, 0.020), Vector3(0, 0.85, 0.45), 0.105, 0.034)
			_tuft(head, hair, Vector3(-0.050, 0.125, 0.005), Vector3(-0.42, 0.85, 0.25), 0.100, 0.032)
			_tuft(head, hair, Vector3(0.050, 0.125, 0.005), Vector3(0.42, 0.85, 0.25), 0.100, 0.032)
			_tuft(head, hair, Vector3(-0.040, 0.130, -0.050), Vector3(-0.35, 0.75, -0.45), 0.105, 0.034)
			_tuft(head, hair, Vector3(0.040, 0.130, -0.050), Vector3(0.35, 0.75, -0.45), 0.105, 0.034)
			_tuft(head, hair, Vector3(0, 0.120, -0.080), Vector3(0, 0.55, -0.75), 0.100, 0.034)
			_tuft(head, hair, Vector3(-0.090, 0.090, -0.020), Vector3(-0.75, 0.45, -0.25), 0.080, 0.028)
			_tuft(head, hair, Vector3(0.090, 0.090, -0.020), Vector3(0.75, 0.45, -0.25), 0.080, 0.028)
			for k in range(7):
				var a := deg_to_rad(110.0 + 23.0 * k)
				var bx := 0.108 * sin(a)
				var bz := -0.030 + 0.112 * cos(a)
				_strand(head, hair, Vector3(bx, 0.040, bz), 0.085, 0.032, 0.024, Vector3(0, 0, -0.030))
			_side_locks(hair, 0.085, 0.020, 0.030, 0.0)

func _bangs(hair: Material, style: String) -> void:
	# soft fringe across the forehead
	var xs := [-0.082, -0.055, -0.028, 0.0, 0.028, 0.055, 0.082]
	var lens := [0.062, 0.070, 0.076, 0.066, 0.076, 0.070, 0.062]
	if style == "bob":
		lens = [0.070, 0.080, 0.086, 0.080, 0.086, 0.080, 0.070]
	elif style == "long":
		lens = [0.066, 0.074, 0.080, 0.068, 0.080, 0.074, 0.066]
	for i in range(xs.size()):
		var x: float = xs[i]
		var root_z := 0.064 - absf(x) * 0.18
		_strand(head, hair, Vector3(x, 0.096, root_z), lens[i] + 0.006, 0.034, 0.016, Vector3(x * 0.22, 0.0, 0.050), 7, 5)

func _bangs_spiky(hair: Material) -> void:
	var xs := [-0.076, -0.048, -0.022, 0.006, 0.032, 0.058, 0.080]
	var lens := [0.070, 0.082, 0.074, 0.088, 0.072, 0.084, 0.068]
	for i in range(xs.size()):
		var x: float = xs[i]
		_strand(head, hair, Vector3(x, 0.098, 0.060 - absf(x) * 0.18), lens[i], 0.034, 0.018, Vector3(x * 0.35, 0.0, 0.046), 7, 5)

func _side_locks(hair: Material, length: float, rx: float, rz: float, flare: float) -> void:
	for sx in [-1.0, 1.0]:
		_strand(head, hair, Vector3(sx * 0.100, 0.048, 0.034), length, rx, rz, Vector3(sx * flare, 0, 0.012), 7, 6)

func _back_short(hair: Material, length: float, rx: float, rz: float) -> void:
	# short hair at the back of the head, down to the nape
	for k in range(9):
		var a := deg_to_rad(98.0 + 20.5 * k)
		var bx := 0.110 * sin(a)
		var bz := -0.030 + 0.118 * cos(a)
		var l := length + 0.02 * sin(a)
		_strand(head, hair, Vector3(bx, 0.035, bz), l, rx, rz, Vector3(bx * 0.08, 0, 0.022), 7, 5)

func _back_curtain(hair: Material, center_len: float, side_len: float, rx: float, rz: float, flare: float) -> void:
	# long hair hanging down the back
	for k in range(13):
		var a := deg_to_rad(66.0 + 19.0 * k)
		var bx := 0.112 * sin(a)
		var bz := -0.030 + 0.118 * cos(a)
		var back := (1.0 - cos(a)) * 0.5  # 1 at the very back, 0 at the sides
		var l := lerpf(side_len, center_len, back) + (0.025 if k % 2 == 0 else -0.02)
		_strand(head, hair, Vector3(bx, 0.035, bz), l, rx, rz, Vector3(bx * 0.10, 0, flare), 8, 7)

# ---------------- animation ----------------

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
		arm_out = 0.07 + sin(t * 1.3) * 0.01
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
	head.rotation.z = sin(t * 0.9) * 0.02
