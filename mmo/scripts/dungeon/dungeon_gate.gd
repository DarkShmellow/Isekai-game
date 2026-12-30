class_name DungeonGate
extends StaticBody3D
# Progression gate between dungeon sections (Dungeon Run Update 001).
# It fills the whole 10 m opening (width) and the full room height (6 m), so the player
# cannot walk around it and cannot jump over it (the jump height is 1.5 m).
# Closed: solid collision on the world layer (1) + dark iron slab with red hot bars.
# Open: collision shape disabled and the slab hidden. The walls, floor and ceil stay.
# The gate only opens when the encounter tracker says its section is cleared.

signal opened(gate: DungeonGate)
signal closed(gate: DungeonGate)

const LOCK_COLOR := Color(0.42, 0.10, 0.10)
const BAR_COLOR := Color(0.95, 0.32, 0.18)
const FRAME_COLOR := Color(0.20, 0.20, 0.26)

var gate_id := ""
var section_id := ""
var to_section := ""
var width := 10.0
var height := 6.0
var thickness := 0.6
var is_open := false
var visual: Node3D
var shape_node: CollisionShape3D

func build(p_id: String, p_section: String, p_to: String, p_width: float, p_height: float, p_thickness: float) -> void:
	gate_id = p_id
	section_id = p_section
	to_section = p_to
	width = p_width
	height = p_height
	thickness = p_thickness
	name = p_id
	collision_layer = 1
	collision_mask = 0
	add_to_group("dungeon_gates")
	shape_node = CollisionShape3D.new()
	shape_node.name = "GateShape"
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, thickness)
	shape_node.shape = box
	add_child(shape_node)
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	# Solid dark slab in the middle, plus bright hot bars on both faces (temporary look).
	VillageUtil.box(visual, Vector3(width, height, thickness * 0.6), Vector3.ZERO, LOCK_COLOR, false)
	var bar_w := 0.28
	var count := 5
	for i in count:
		var x := -width * 0.5 + width * float(i + 1) / float(count + 1)
		for z in [-thickness * 0.5 - 0.04, thickness * 0.5 + 0.04]:
			VillageUtil.box(visual, Vector3(bar_w, height, 0.08), Vector3(x, 0.0, float(z)), BAR_COLOR, false, Vector3.ZERO, 2.2)
	# Top and bottom frame beams.
	for y in [-height * 0.5 + 0.25, height * 0.5 - 0.25]:
		VillageUtil.box(visual, Vector3(width, 0.5, thickness + 0.16), Vector3(0.0, float(y), 0.0), FRAME_COLOR, false)
	set_closed_visual()

func set_closed_visual() -> void:
	if visual != null:
		visual.visible = true

# Open the gate: collision off, slab hidden. Safe to call more than once.
func open_gate() -> bool:
	if is_open:
		return false
	is_open = true
	if shape_node != null:
		shape_node.set_deferred("disabled", true)
	if visual != null:
		visual.visible = false
	opened.emit(self)
	return true

func close_gate() -> bool:
	if not is_open:
		return false
	is_open = false
	if shape_node != null:
		shape_node.set_deferred("disabled", false)
	set_closed_visual()
	closed.emit(self)
	return true

# True while the gate blocks the passage.
func is_blocking() -> bool:
	return not is_open
