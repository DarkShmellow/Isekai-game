class_name CityBuilding
extends StaticBody3D
# One reusable fantasy city building (World City Update 001).
# Modular parts: stone base, timber/plaster walls with a real doorway, hinged door,
# windows, floor slab, gable roof, chimney, shop sign and simple furniture inside.
# Set the parameters from the city plan, then add it to the tree: _ready() builds it.
# Styles: 0 house, 1 estate / townhouse, 2 shop, 3 inn, 4 workshop, 5 guardhouse.
# The door is on the local +Z side. Every solid part gets an exact box collider.

const DOOR_SCENE := preload("res://scenes/village/door.tscn")
const WALL_T := 0.34
const FLOOR_H := 3.2
const DOOR_HALF := 0.78			# half width of the door opening (1.56 m wide)
const DOOR_HEIGHT := 2.22
const ROOF_T := 0.2
const ROOF_OVERHANG := 0.55
const PLINTH_H := 0.22

const WOOD_FLOOR := Color(0.55, 0.40, 0.25)
const TRIM_WOOD := Color(0.36, 0.25, 0.16)
const STONE_BASE := Color(0.56, 0.54, 0.50)
const STONE_DARK := Color(0.40, 0.39, 0.38)
const GLASS := Color(0.55, 0.74, 0.86)
const GOLD := Color(0.82, 0.66, 0.30)

# Exported, so a saved building template (World Export) keeps its configuration.
@export var building_id := ""
@export var district := ""
@export var display_name := ""
@export var width := 8.0
@export var depth := 6.5
@export var floors := 1
@export var style := 0
@export var wall_color := Color(0.93, 0.88, 0.78)
@export var roof_color := Color(0.45, 0.28, 0.22)
@export var with_chimney := false
@export var has_interior := true
@export var roof_pitch := 0.82		# roof rise per metre of half span

var wall_height := 3.2
var roof_height := 2.6
var door: VillageDoor
var furniture_count := 0
var _trim_color := TRIM_WOOD

func configure(spec: Dictionary) -> void:
	building_id = str(spec.get("id", ""))
	district = str(spec.get("district", ""))
	display_name = str(spec.get("name", ""))
	width = float(spec.get("width", 8.0))
	depth = float(spec.get("depth", 6.5))
	floors = maxi(1, int(spec.get("floors", 1)))
	style = int(spec.get("style", 0))
	var wc: Array = CityLayout.WALL_COLORS
	var rc: Array = CityLayout.ROOF_COLORS
	wall_color = wc[int(spec.get("wall", 0)) % wc.size()]
	roof_color = rc[int(spec.get("roof", 0)) % rc.size()]
	with_chimney = bool(spec.get("chimney", false))
	has_interior = bool(spec.get("interior", true))
	roof_pitch = 0.72 + 0.05 * float(int(spec.get("roof", 0)) % 4)
	if style == 1:
		roof_pitch = 1.05
	elif style == 4:
		roof_pitch = 0.62
	elif style == 5:
		roof_pitch = 0.55

func _ready() -> void:
	wall_height = FLOOR_H * float(floors)
	roof_height = (depth * 0.5 + ROOF_OVERHANG * 0.6) * roof_pitch
	if style == 1:
		_trim_color = CityLayout.STONE_COLOR if district == "royal" else TRIM_WOOD
	_build_base()
	_build_walls()
	_build_door()
	_build_windows()
	_build_floor_and_inside()
	_build_roof()
	_build_extras()
	_build_furniture()
	# Developer Mode edits saved on this building (exported templates and rebuilds keep
	# their edited parts and properties).
	if has_meta("editor_overrides"):
		var ov = get_meta("editor_overrides")
		if ov is Dictionary and not (ov as Dictionary).is_empty():
			EditorProps.apply_overrides(self, ov)

func door_outside() -> Vector3:
	return to_global(Vector3(0.0, 0.0, depth * 0.5 + 1.0))

func inside_center() -> Vector3:
	return to_global(Vector3(0.0, 0.0, depth * 0.25))

# True when a local point is inside the building footprint (for tests and markers).
func footprint_contains_local(p: Vector3) -> bool:
	return absf(p.x) <= width * 0.5 and absf(p.z) <= depth * 0.5

func _build_base() -> void:
	# thin stone plinth (visual, flush enough to walk over)
	VillageUtil.box(self, Vector3(width + 0.5, PLINTH_H, depth + 0.5), Vector3(0.0, PLINTH_H * 0.5 - 0.06, 0.0), STONE_BASE)
	# corner stones
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(0.5, PLINTH_H + 0.1, 0.5),
				Vector3(sx * (width * 0.5 + 0.06), PLINTH_H * 0.5 - 0.01, sz * (depth * 0.5 + 0.06)), STONE_BASE)

func _build_walls() -> void:
	var h := wall_height
	var hw := width * 0.5
	var hd := depth * 0.5
	var wt := WALL_T
	# side walls
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(wt, h, depth), Vector3(s * (hw - wt * 0.5), h * 0.5, 0.0), wall_color, true)
	# back wall
	VillageUtil.box(self, Vector3(width, h, wt), Vector3(0.0, h * 0.5, -(hd - wt * 0.5)), wall_color, true)
	# front wall with the door opening
	var front_z := hd - wt * 0.5
	var seg := hw - DOOR_HALF
	if seg > 0.05:
		for s in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(seg, h, wt), Vector3(s * (DOOR_HALF + seg * 0.5), h * 0.5, front_z), wall_color, true)
	var lintel_h := h - DOOR_HEIGHT
	if lintel_h > 0.02:
		VillageUtil.box(self, Vector3(DOOR_HALF * 2.0, lintel_h, wt), Vector3(0.0, DOOR_HEIGHT + lintel_h * 0.5, front_z), wall_color, true)
	# timber frame around the door (visual)
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.14, DOOR_HEIGHT + 0.12, 0.1), Vector3(s * (DOOR_HALF + 0.07), (DOOR_HEIGHT + 0.12) * 0.5, hd + 0.02), _trim_color)
	VillageUtil.box(self, Vector3(DOOR_HALF * 2.0 + 0.36, 0.16, 0.12), Vector3(0.0, DOOR_HEIGHT + 0.08, hd + 0.02), _trim_color)
	# floor-line timber band on upper floors (visual) and corner posts
	for f in range(1, floors):
		var y := FLOOR_H * float(f)
		VillageUtil.box(self, Vector3(width + 0.08, 0.16, 0.1), Vector3(0.0, y, hd + 0.01), _trim_color)
		VillageUtil.box(self, Vector3(width + 0.08, 0.16, 0.1), Vector3(0.0, y, -hd - 0.01), _trim_color)
		for s in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(0.1, 0.16, depth + 0.08), Vector3(s * (hw + 0.01), y, 0.0), _trim_color)
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.18, h, 0.18), Vector3(s * (hw - 0.02), h * 0.5, hd - 0.02), _trim_color if style != 1 else _trim_color)
		VillageUtil.box(self, Vector3(0.18, h, 0.18), Vector3(s * (hw - 0.02), h * 0.5, -(hd - 0.02)), _trim_color)

func _build_door() -> void:
	door = DOOR_SCENE.instantiate() as VillageDoor
	door.name = "Door"
	door.leaf_width = 1.46
	door.leaf_height = 2.12
	door.position = Vector3(-DOOR_HALF + 0.04, 0.02, depth * 0.5 - WALL_T * 0.5)
	door.wood_color = Color(0.45, 0.31, 0.19) if style != 1 else Color(0.34, 0.23, 0.16)
	add_child(door)
	# door step (visual)
	VillageUtil.box(self, Vector3(DOOR_HALF * 2.0 + 0.6, 0.06, 0.8), Vector3(0.0, 0.03, depth * 0.5 + 0.42), CityLayout.STONE_COLOR)

func _build_windows() -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	for f in floors:
		var y := 1.62 + float(f) * FLOOR_H
		# front: either side of the door (upper floors: more windows)
		if f > 0 or hw - DOOR_HALF > 1.4:
			var n := clampi(int(floor((width - 1.6) / 2.7)), 1, 3)
			for i in n:
				if f == 0:
					for s in [-1.0, 1.0]:
						var x: float = float(s) * (DOOR_HALF + 0.45 + (hw - DOOR_HALF - 0.75) * (float(i) + 0.5) / float(n))
						_window(Vector3(x, y, hd + 0.03), Vector3(0.78, 1.05 if style == 1 else 0.86, 0.07), Vector3.ZERO)
				else:
					var x2 := -hw + 1.2 + (width - 2.4) * (float(i) + 0.5) / float(n)
					_window(Vector3(x2, y, hd + 0.03), Vector3(0.78, 0.95, 0.07), Vector3.ZERO)
		# sides
		var nd := clampi(int(floor((depth - 1.0) / 2.8)), 1, 2)
		for i in nd:
			var z := -hd + 1.2 + (depth - 2.4) * (float(i) + 0.5) / float(nd)
			for s in [-1.0, 1.0]:
				_window(Vector3(s * (hw + 0.03), y, z), Vector3(0.07, 0.9, 0.8), Vector3.ZERO)
		# back
		for s in [-1.0, 1.0]:
			_window(Vector3(s * hw * 0.45, y, -hd - 0.03), Vector3(0.75, 0.85, 0.07), Vector3.ZERO)
	# a soft warm glow behind the ground-floor windows (emissive panes look lived-in)
	if style == 2 or style == 3:
		VillageUtil.box(self, Vector3(width * 0.7, 0.12, 0.08), Vector3(0.0, 2.55, hd + 0.08), GOLD, false, Vector3.ZERO, 0.4)

func _window(pos: Vector3, size: Vector3, _rot: Vector3) -> void:
	var along_x := size.x > size.z
	var fw := size.x + (0.18 if along_x else 0.0)
	var fh := size.y + 0.18
	var fd := size.z + (0.0 if along_x else 0.18)
	VillageUtil.box(self, Vector3(fw, fh, 0.05 if along_x else fd), pos, _trim_color)
	var pane_t := 0.07
	var pane_pos := pos + (Vector3(0.0, 0.0, 0.025) if along_x else Vector3((1.0 if pos.x > 0.0 else -1.0) * 0.03, 0.0, 0.0))
	VillageUtil.box(self, Vector3(size.x if along_x else pane_t, size.y, pane_t if along_x else size.z), pane_pos, GLASS, false, Vector3.ZERO, 0.18)
	var mull := Vector3(0.05, size.y, 0.1) if along_x else Vector3(0.1, size.y, 0.05)
	VillageUtil.box(self, mull, pos, _trim_color)
	var cross := Vector3(size.x, 0.05, 0.1) if along_x else Vector3(0.1, 0.05, size.z)
	VillageUtil.box(self, cross, pos, _trim_color)
	# shutters for warm styles
	if style == 0 or style == 1 or style == 3:
		var sc := Color(0.30, 0.42, 0.38) if style != 1 else Color(0.28, 0.34, 0.52)
		if along_x:
			for s in [-1.0, 1.0]:
				VillageUtil.box(self, Vector3(0.22, size.y + 0.1, 0.06), pos + Vector3(s * (size.x * 0.5 + 0.2), 0.0, 0.01), sc)
		else:
			for s in [-1.0, 1.0]:
				VillageUtil.box(self, Vector3(0.06, size.y + 0.1, 0.22), pos + Vector3((1.0 if pos.x > 0.0 else -1.0) * 0.03, 0.0, s * (size.z * 0.5 + 0.2)), sc)

func _build_floor_and_inside() -> void:
	var iw := width - WALL_T * 2.0
	var idp := depth - WALL_T * 2.0
	# wood floor, flat visual (the player walks on the flat city ground)
	VillageUtil.box(self, Vector3(iw, 0.05, idp), Vector3(0.0, 0.025, 0.0), WOOD_FLOOR)
	# upper floor slab (solid), with a dark ceiling look
	for f in range(1, floors):
		var y := float(f) * FLOOR_H
		VillageUtil.box(self, Vector3(iw, 0.24, idp), Vector3(0.0, y - 0.12, 0.0), Color(0.42, 0.31, 0.21), true)
	# ceiling under the roof on the top floor
	VillageUtil.box(self, Vector3(iw, 0.06, idp), Vector3(0.0, wall_height - 0.03, 0.0), Color(0.34, 0.26, 0.19))

func _build_roof() -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	var half_span := hd + ROOF_OVERHANG
	var top := wall_height + roof_height
	var bottom := wall_height - 0.15
	var rise := top - bottom
	var angle := atan2(rise, half_span)
	var slope_len := sqrt(half_span * half_span + rise * rise) + 0.15
	var roof_w := width + ROOF_OVERHANG * 1.9
	for s in [1.0, -1.0]:
		VillageUtil.box(self, Vector3(roof_w, ROOF_T, slope_len),
			Vector3(0.0, (top + bottom) * 0.5 + ROOF_T * 0.5, s * half_span * 0.5),
			roof_color, true, Vector3(s * rad_to_deg(angle), 0.0, 0.0))
	VillageUtil.box(self, Vector3(roof_w + 0.1, 0.18, 0.28), Vector3(0.0, top + 0.08, 0.0), roof_color.darkened(0.18))
	# gable ends
	for s in [-1.0, 1.0]:
		var prism := PrismMesh.new()
		prism.size = Vector3(depth, roof_height, 0.22)
		var mi := MeshInstance3D.new()
		mi.mesh = prism
		mi.rotation_degrees.y = 90.0
		mi.position = Vector3(s * (hw - 0.04), wall_height + roof_height * 0.5, 0.0)
		mi.material_override = VillageUtil.mat(wall_color)
		add_child(mi)
		# gable trim board
		VillageUtil.box(self, Vector3(0.1, 0.16, roof_height * 1.1), Vector3(s * (hw - 0.12), wall_height + roof_height * 0.45, 0.0), _trim_color)
	# eaves fascia
	for s in [1.0, -1.0]:
		VillageUtil.box(self, Vector3(roof_w + 0.05, 0.12, 0.12), Vector3(0.0, wall_height - 0.2, s * (hd + ROOF_OVERHANG)), _trim_color)
	if with_chimney:
		var ch_x := width * 0.27
		var ch_z := -depth * 0.2
		var surface := top - (absf(ch_z) / half_span) * rise
		var ch_h := 2.1
		var cy := surface - 0.4 + ch_h * 0.5
		VillageUtil.box(self, Vector3(0.68, ch_h, 0.68), Vector3(ch_x, cy, ch_z), STONE_BASE, true)
		VillageUtil.box(self, Vector3(0.84, 0.16, 0.84), Vector3(ch_x, cy + ch_h * 0.5 + 0.06, ch_z), STONE_DARK)
		# sweet smoke puff placeholder? no particles: a warm cap
	# roof ornaments by style
	if style == 1:
		_village_style_turret()
	if style == 5:
		_guard_turret()

func _village_style_turret() -> void:
	# a small round corner tower on the front-left corner for noble houses
	var px: float = -(width * 0.5) + 0.6
	var pz: float = depth * 0.5 - 0.6
	var th := wall_height + 1.6
	VillageUtil.cyl(self, 1.25, th, Vector3(px, th * 0.5, pz), CityLayout.STONE_COLOR, true, Vector3.ZERO, -1.0, 0.0, 10)
	VillageUtil.cyl(self, 1.55, 0.28, Vector3(px, th + 0.1, pz), CityLayout.STONE_DARK, false, Vector3.ZERO, -1.0, 0.0, 10)
	VillageUtil.cyl(self, 1.45, 2.6, Vector3(px, th + 1.4, pz), roof_color, false, Vector3.ZERO, 0.02, 0.0, 10)
	VillageUtil.box(self, Vector3(0.34, 0.34, 0.34), Vector3(px, th + 3.15, pz), GOLD, false, Vector3(0.0, 0.0, 45.0))
	_window(Vector3(px, 2.0, pz + 1.24), Vector3(0.55, 0.8, 0.07), Vector3.ZERO)
	if floors > 1:
		_window(Vector3(px, FLOOR_H + 2.0, pz + 1.24), Vector3(0.55, 0.8, 0.07), Vector3.ZERO)

func _guard_turret() -> void:
	var px: float = width * 0.5 - 1.5
	var pz: float = -depth * 0.5 + 1.5
	var th := 5.6
	VillageUtil.box(self, Vector3(2.6, th, 2.6), Vector3(px, th * 0.5, pz), CityLayout.STONE_COLOR, true)
	VillageUtil.box(self, Vector3(3.0, 0.3, 3.0), Vector3(px, th + 0.1, pz), CityLayout.STONE_DARK)
	VillageUtil.cyl(self, 1.8, 2.2, Vector3(px, th + 1.2, pz), roof_color, false, Vector3.ZERO, 0.05, 0.0, 8)
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.5, 0.6, 0.5), Vector3(px + s * 1.1, th + 0.55, pz + 1.1), CityLayout.STONE_COLOR)

func _build_extras() -> void:
	var hd := depth * 0.5
	# shop / inn / workshop sign above the door
	if display_name != "" and (style == 1 or style == 2 or style == 3 or style == 4 or style == 5):
		var sw := minf(width * 0.7, 4.6)
		VillageUtil.box(self, Vector3(sw, 0.62, 0.1), Vector3(0.0, 2.85, hd + 0.11), TRIM_WOOD)
		VillageUtil.box(self, Vector3(sw - 0.12, 0.48, 0.04), Vector3(0.0, 2.85, hd + 0.17), Color(0.90, 0.82, 0.62))
		var lbl := Label3D.new()
		lbl.name = "Sign"
		lbl.text = display_name
		lbl.font_size = 48
		lbl.pixel_size = 0.0038 if display_name.length() > 14 else 0.0045
		lbl.modulate = Color(0.22, 0.14, 0.08)
		lbl.outline_size = 0
		lbl.position = Vector3(0.0, 2.84, hd + 0.2)
		lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		add_child(lbl)
		# small bracket arms
		for s in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(0.08, 0.08, 0.4), Vector3(s * sw * 0.4, 3.2, hd + 0.1), TRIM_WOOD)
	# awning for shops
	if style == 2:
		VillageUtil.box(self, Vector3(minf(width - 1.2, 5.6), 0.08, 1.5), Vector3(0.0, 2.45, hd + 0.75), CityLayout.STALL_COLORS[abs(building_id.hash()) % CityLayout.STALL_COLORS.size()], false, Vector3(18.0, 0.0, 0.0))
	# estate entrance: four columns and a small pediment
	if style == 1:
		for s in [-1.0, 1.0]:
			for k in [-1.0, 1.0]:
				VillageUtil.cyl(self, 0.22, 3.0, Vector3(s * (DOOR_HALF + 0.9 + (0.5 if k > 0.0 else 0.0)), 1.5, hd + 0.9 + (0.5 if k > 0.0 else 0.0)), CityLayout.STONE_COLOR, true, Vector3.ZERO, -1.0, 0.0, 10)
		VillageUtil.box(self, Vector3(4.4, 0.34, 2.3), Vector3(0.0, 3.15, hd + 1.0), CityLayout.STONE_COLOR, false)
		var ped := PrismMesh.new()
		ped.size = Vector3(4.4, 0.8, 2.3)
		var pi := MeshInstance3D.new()
		pi.mesh = ped
		pi.position = Vector3(0.0, 3.7, hd + 1.0)
		pi.material_override = VillageUtil.mat(CityLayout.STONE_COLOR)
		add_child(pi)
	# flower boxes under the ground-floor front windows for houses
	if style == 0 or style == 3:
		var fc: Color = [Color(0.82, 0.32, 0.34), Color(0.86, 0.68, 0.26), Color(0.72, 0.44, 0.78), Color(0.92, 0.88, 0.86)][abs(building_id.hash()) % 4]
		for s in [-1.0, 1.0]:
			if width * 0.5 - DOOR_HALF > 1.4:
				var x: float = float(s) * (width * 0.5 - 1.15)
				VillageUtil.box(self, Vector3(1.0, 0.24, 0.28), Vector3(x, 0.95, hd + 0.2), TRIM_WOOD)
				VillageUtil.box(self, Vector3(0.88, 0.2, 0.2), Vector3(x, 1.14, hd + 0.22), fc)
	# workshop: glowing forge opening at the back wall
	if style == 4:
		VillageUtil.box(self, Vector3(1.6, 1.4, 0.3), Vector3(-(width * 0.5 - 1.5), 0.0 + 0.7, -depth * 0.5 + 0.6), Color(0.32, 0.30, 0.30), true)
		VillageUtil.box(self, Vector3(1.0, 0.9, 0.1), Vector3(-(width * 0.5 - 1.5), 0.75, -depth * 0.5 + 0.78), Color(1.0, 0.45, 0.12), false, Vector3.ZERO, 2.0)

func _build_furniture() -> void:
	if not has_interior:
		return
	var ix := width * 0.5 - WALL_T - 0.15
	var iz := depth * 0.5 - WALL_T - 0.15
	var floor_y := 0.05
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(building_id)
	var blanket := Color(0.48, 0.24, 0.20)
	match style:
		0:
			_furn(VillageFurniture.bed(self, Vector3(-ix + 0.85, floor_y, -iz + 1.35), 0.0, blanket, "Bed"))
			if ix > 2.9:
				_furn(VillageFurniture.table(self, Vector3(ix - 1.1, floor_y, -iz + 1.2), 0.0, 2, rng.randi(), "Table"))
				_furn(VillageFurniture.cabinet(self, Vector3(ix - 0.45, floor_y, 0.8), -90.0, "Cabinet"))
			VillageFurniture.hearth(self, Vector3(0.9, floor_y, -iz + 0.35), 0.0, "Hearth")
			VillageFurniture.lantern(self, Vector3(0.0, 2.2, 0.2), 0.0, "Lantern")
			VillageFurniture.rug(self, Vector3(0.0, floor_y, 0.6), 0.0, Color(0.55, 0.32, 0.26), "Rug")
			if rng.randf() < 0.5:
				_furn(VillageFurniture.shelf(self, Vector3(-ix + 0.4, floor_y, 0.9), 90.0, rng.randi(), "Shelf"))
		1:
			_furn(VillageFurniture.table(self, Vector3(0.0, floor_y, -iz + 1.7), 0.0, 4, rng.randi(), "Table"))
			_furn(VillageFurniture.cabinet(self, Vector3(ix - 0.45, floor_y, 0.6), -90.0, "Cabinet"))
			_furn(VillageFurniture.shelf(self, Vector3(-ix + 0.4, floor_y, 0.6), 90.0, rng.randi(), "Shelf"))
			_furn(VillageFurniture.wardrobe(self, Vector3(-ix + 0.55, floor_y, -iz + 1.5), 0.0, "Wardrobe"))
			_furn(VillageFurniture.bed(self, Vector3(ix - 1.1, floor_y, -iz + 1.35), 0.0, Color(0.30, 0.34, 0.56), "Bed"))
			VillageFurniture.hearth(self, Vector3(0.0, floor_y, -iz + 0.35), 0.0, "Hearth")
			VillageFurniture.rug(self, Vector3(0.0, floor_y, 0.5), 0.0, Color(0.32, 0.36, 0.58), "Rug")
			for sx in [-2.2, 2.2]:
				VillageFurniture.lantern(self, Vector3(sx, 2.3, 0.3), 0.0, "Lantern")
		2:
			# shop: L-shaped sales counter on the left, shelves on the right wall, crates in the back
			VillageUtil.box(self, Vector3(minf(2.8, ix + 0.4), 0.95, 0.55), Vector3(-ix + minf(2.8, ix + 0.4) * 0.5, floor_y + 0.48, -0.4), TRIM_WOOD, true)
			VillageUtil.box(self, Vector3(minf(2.8, ix + 0.4) + 0.1, 0.08, 0.68), Vector3(-ix + minf(2.8, ix + 0.4) * 0.5, floor_y + 0.99, -0.4), Color(0.62, 0.46, 0.28))
			_furn(VillageFurniture.shelf(self, Vector3(ix - 0.4, floor_y, -0.8), -90.0, rng.randi(), "Shelf"))
			_furn(VillageFurniture.crate(self, Vector3(-ix + 0.6, floor_y, -iz + 0.8), 0.0, 0.56, "Crate"))
			_furn(VillageFurniture.sack(self, Vector3(-ix + 0.5, floor_y, -iz + 1.8), 0.0, 1.0, "Sack"))
			VillageFurniture.lantern(self, Vector3(0.0, 2.2, 0.2), 0.0, "Lantern")
		3:
			# inn: two tables, a long counter, barrels and shelves
			_furn(VillageFurniture.table(self, Vector3(ix - 1.5, floor_y, -iz + 1.6), 0.0, 2, rng.randi(), "Table"))
			_furn(VillageFurniture.table(self, Vector3(-ix + 1.4, floor_y, 0.5), 0.0, 2, rng.randi(), "Table"))
			VillageUtil.box(self, Vector3(2.6, 0.95, 0.55), Vector3(-ix + 1.3, floor_y + 0.48, -iz + 0.75), TRIM_WOOD, true)
			VillageUtil.box(self, Vector3(2.7, 0.08, 0.68), Vector3(-ix + 1.3, floor_y + 0.99, -iz + 0.75), Color(0.60, 0.44, 0.27))
			_furn(VillageFurniture.shelf(self, Vector3(ix - 0.4, floor_y, 0.4), -90.0, rng.randi(), "Shelf"))
			_furn(VillageFurniture.barrel(self, Vector3(-ix + 0.5, floor_y, -iz + 1.9), "Barrel"))
			_furn(VillageFurniture.barrel(self, Vector3(ix - 0.6, floor_y, -iz + 0.7), "Barrel"))
			VillageFurniture.lantern(self, Vector3(0.0, 2.3, 0.2), 0.0, "Lantern")
			VillageFurniture.rug(self, Vector3(0.0, floor_y, 0.4), 0.0, Color(0.50, 0.26, 0.20), "Rug")
		4:
			# workshop: workbench on the right wall, shelves and crates on the left
			VillageUtil.box(self, Vector3(minf(2.8, ix - 0.4), 0.9, 0.62), Vector3(ix - minf(2.8, ix - 0.4) * 0.5 - 0.2, floor_y + 0.45, -iz + 1.0), Color(0.50, 0.35, 0.21), true)
			VillageUtil.box(self, Vector3(minf(2.8, ix - 0.4) + 0.1, 0.08, 0.74), Vector3(ix - minf(2.8, ix - 0.4) * 0.5 - 0.2, floor_y + 0.94, -iz + 1.0), Color(0.64, 0.48, 0.29))
			_furn(VillageFurniture.tool_board(self, Vector3(ix - 0.02, floor_y + 1.7, -0.8), -90.0, "Tools"))
			_furn(VillageFurniture.crate(self, Vector3(-ix + 0.6, floor_y, -iz + 0.7), 0.0, 0.6, "Crate"))
			_furn(VillageFurniture.sack(self, Vector3(-ix + 0.5, floor_y, -iz + 1.6), 0.0, 1.0, "Sack"))
			if building_id.contains("smith"):
				_furn(VillageFurniture.anvil(self, Vector3(-ix + 1.3, floor_y, -iz + 1.4), 20.0, "Anvil"))
			VillageFurniture.lantern(self, Vector3(0.0, 2.2, 0.2), 0.0, "Lantern")
		5:
			# guardhouse: weapon rack, table and crates
			_furn(VillageFurniture.weapon_rack_wall(self, Vector3(-ix + 0.05, floor_y + 1.2, -0.4), 90.0, "Weapons"))
			_furn(VillageFurniture.table(self, Vector3(ix - 1.2, floor_y, -iz + 1.2), 0.0, 2, rng.randi(), "Table"))
			_furn(VillageFurniture.crate(self, Vector3(-ix + 0.6, floor_y, -iz + 0.8), 0.0, 0.6, "Crate"))
			VillageFurniture.lantern(self, Vector3(0.0, 2.2, 0.2), 0.0, "Lantern")

func _furn(n: Node3D) -> void:
	if n != null:
		furniture_count += 1
