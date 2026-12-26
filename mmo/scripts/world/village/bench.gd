class_name VillageBench
extends StaticBody3D
# A simple wooden bench for the plaza. Front (+Z) is the sitting side.
# Seat, back and side frames each have a collision shape of the same size.

@export var wood_color := Color(0.48, 0.34, 0.21)

func _ready() -> void:
	VillageUtil.box(self, Vector3(1.6, 0.09, 0.46), Vector3(0.0, 0.45, 0.0), wood_color, true)
	VillageUtil.box(self, Vector3(1.6, 0.48, 0.08), Vector3(0.0, 0.75, -0.22), wood_color, true)
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.09, 0.42, 0.42), Vector3(s * 0.68, 0.21, 0.0), Color(0.36, 0.25, 0.15), true)
