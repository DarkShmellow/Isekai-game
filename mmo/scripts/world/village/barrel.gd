class_name VillageBarrel
extends StaticBody3D
# A wooden barrel: cylinder mesh with a cylinder collider of the same radius and height.

@export var wood_color := Color(0.46, 0.31, 0.18)
@export var band_color := Color(0.25, 0.25, 0.27)

const RADIUS := 0.32
const HEIGHT := 0.85

func _ready() -> void:
	VillageUtil.cyl(self, RADIUS, HEIGHT, Vector3(0.0, HEIGHT * 0.5, 0.0), wood_color, true, Vector3.ZERO, -1.0, 0.0, 10)
	VillageUtil.cyl(self, RADIUS + 0.015, 0.07, Vector3(0.0, 0.2, 0.0), band_color, false, Vector3.ZERO, -1.0, 0.0, 10)
	VillageUtil.cyl(self, RADIUS + 0.015, 0.07, Vector3(0.0, 0.65, 0.0), band_color, false, Vector3.ZERO, -1.0, 0.0, 10)
