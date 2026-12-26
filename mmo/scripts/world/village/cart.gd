class_name VillageCart
extends StaticBody3D
# A two-axle wooden cart. Front (+X) has the pull handles. The bed/boards, wheels and
# handle shafts each have their own exact collision shape.

@export var wood_color := Color(0.48, 0.33, 0.20)
@export var wood_dark := Color(0.36, 0.25, 0.15)

const WHEEL_R := 0.34

func _ready() -> void:
	# bed and side boards (visual)
	VillageUtil.box(self, Vector3(1.9, 0.12, 1.0), Vector3(0.0, 0.52, 0.0), wood_dark)
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(1.9, 0.34, 0.08), Vector3(0.0, 0.75, s * 0.46), wood_color)
		VillageUtil.box(self, Vector3(0.08, 0.34, 1.0), Vector3(s * 0.91, 0.75, 0.0), wood_color)
	# one solid box for the bed and boards together
	VillageUtil.collider_box(self, Vector3(1.9, 0.5, 1.0), Vector3(0.0, 0.68, 0.0))
	# four wheels (cylinder axis along X) with matching cylinder colliders
	for sx in [-0.55, 0.55]:
		for sz in [-0.58, 0.58]:
			VillageUtil.cyl(self, WHEEL_R, 0.09, Vector3(sx, WHEEL_R, sz), wood_dark, true, Vector3(0.0, 0.0, 90.0), -1.0, 0.0, 10)
	# handle shafts
	for sz in [-0.3, 0.3]:
		VillageUtil.box(self, Vector3(1.1, 0.09, 0.09), Vector3(1.45, 0.62, sz), wood_dark, true)
	# load: two sacks (visual)
	VillageUtil.box(self, Vector3(0.5, 0.34, 0.42), Vector3(-0.35, 0.87, 0.05), Color(0.74, 0.64, 0.44))
	VillageUtil.box(self, Vector3(0.42, 0.3, 0.38), Vector3(0.25, 0.85, -0.08), Color(0.68, 0.58, 0.40))
