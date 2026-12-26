class_name VillageWell
extends StaticBody3D
# The village well: stone ring, two posts and a small roof. The ring is a cylinder
# collider of the same size as the visible stone ring; the posts and roof are boxes.

@export var stone_color := Color(0.56, 0.55, 0.52)
@export var wood_color := Color(0.34, 0.23, 0.14)
@export var roof_color := Color(0.42, 0.26, 0.18)
@export var water_color := Color(0.16, 0.36, 0.50)

const RADIUS := 1.1
const RING_H := 0.95
const POST_H := 2.4

func _ready() -> void:
	# stone ring (solid) and the water surface on top (visual)
	VillageUtil.cyl(self, RADIUS, RING_H, Vector3(0.0, RING_H * 0.5, 0.0), stone_color, true, Vector3.ZERO, -1.0, 0.0, 12)
	VillageUtil.cyl(self, RADIUS - 0.16, 0.04, Vector3(0.0, RING_H + 0.005, 0.0), water_color, false, Vector3.ZERO, -1.0, 0.0, 12)
	# rim stones around the edge (visual)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var p := Vector3(cos(a), RING_H + 0.06, sin(a)) * Vector3(RADIUS - 0.1, 1.0, RADIUS - 0.1)
		VillageUtil.box(self, Vector3(0.5, 0.14, 0.3), Vector3(p.x, RING_H + 0.06, p.z), stone_color.darkened(0.06), false, Vector3(0.0, -rad_to_deg(a) + 90.0, 0.0))
	# posts and crossbar
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.14, POST_H, 0.14), Vector3(s * 0.95, POST_H * 0.5, 0.0), wood_color, true)
	VillageUtil.box(self, Vector3(2.1, 0.12, 0.14), Vector3(0.0, 2.05, 0.0), wood_color)
	# little roof, two sloped slabs with matching box colliders
	var half_span := 0.65
	var top := 2.95
	var bottom := 2.35
	var rise := top - bottom
	var angle := atan2(rise, half_span)
	var slope_len := sqrt(half_span * half_span + rise * rise) + 0.1
	for s in [1.0, -1.0]:
		VillageUtil.box(self, Vector3(2.5, 0.09, slope_len), Vector3(0.0, (top + bottom) * 0.5 + 0.05, s * half_span * 0.5), roof_color, true, Vector3(s * rad_to_deg(angle), 0.0, 0.0))
	VillageUtil.box(self, Vector3(2.56, 0.12, 0.18), Vector3(0.0, top + 0.05, 0.0), wood_color)
	# rope and bucket (visual)
	VillageUtil.cyl(self, 0.025, 1.0, Vector3(0.25, 1.55, 0.0), Color(0.72, 0.64, 0.48), false, Vector3.ZERO, -1.0, 0.0, 5)
	VillageUtil.cyl(self, 0.17, 0.28, Vector3(0.25, 0.98, 0.0), wood_color.lightened(0.1), false, Vector3.ZERO, -1.0, 0.0, 8)
