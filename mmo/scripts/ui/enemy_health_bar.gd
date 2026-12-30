class_name EnemyHealthBar
extends Node3D
# Small health bar that floats above an enemy. Two billboard quads drawn in code
# (no textures): dark back and coloured fill. The bar is a child of the enemy, so it
# is always above it, faces the camera, updates at once on health changes and hides
# itself when the enemy is defeated.

const BAR_WIDTH := 0.85
const BAR_HEIGHT := 0.10
const COLOR_BACK := Color(0.05, 0.06, 0.10, 0.82)
const COLOR_FILL := Color(0.92, 0.22, 0.22, 0.96)

var health: CombatHealth
var back: MeshInstance3D
var fill: MeshInstance3D
var _built := false

func _ready() -> void:
	_build()

func _build() -> void:
	if _built:
		return
	_built = true
	back = _quad(BAR_WIDTH, BAR_HEIGHT, COLOR_BACK, 0.0, false)
	fill = _quad(BAR_WIDTH, BAR_HEIGHT, COLOR_FILL, 0.01, true)
	if health != null:
		bind(health)

func _quad(w: float, h: float, color: Color, z: float, left_anchored: bool) -> MeshInstance3D:
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	if left_anchored:
		# Origin at the left edge, so scale.x shrinks the fill to the left.
		qm.center_offset = Vector3(-w * 0.5, 0.0, 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = qm
	mi.position = Vector3(0.0, 0.0, z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = m
	add_child(mi)
	return mi

func bind(h: CombatHealth) -> void:
	health = h
	if health != null:
		if not health.changed.is_connected(_on_health_changed):
			health.changed.connect(_on_health_changed)
		if not health.died.is_connected(_on_died):
			health.died.connect(_on_died)
	update_bar()

func _on_health_changed(_current: float, _maximum: float) -> void:
	update_bar()

func _on_died(_hit: Dictionary) -> void:
	hide_bar()

# Update the fill at once. Hidden when the enemy has no health left.
func update_bar() -> void:
	if not _built:
		_build()
	if health == null or fill == null:
		return
	if health.is_dead or health.current <= 0.0:
		visible = false
		return
	visible = true
	fill.scale = Vector3(maxf(health.frac(), 0.001), 1.0, 1.0)

func hide_bar() -> void:
	visible = false

# Width of the coloured fill in metres (0..BAR_WIDTH) for checks and future UI.
func fill_width() -> float:
	if not visible or fill == null:
		return 0.0
	return BAR_WIDTH * fill.scale.x
