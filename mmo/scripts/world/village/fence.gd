class_name VillageFence
extends StaticBody3D
# One wooden fence segment (along the local X axis). Every post and rail is a solid
# box with a collision shape of the same size, so there are no oversized blockers.

@export var length := 2.0
@export var wood_color := Color(0.45, 0.32, 0.20)
@export var wood_dark := Color(0.36, 0.25, 0.16)

func _ready() -> void:
	var half := length * 0.5
	for s in [-1.0, 1.0]:
		VillageUtil.box(self, Vector3(0.14, 1.05, 0.14), Vector3(s * (half - 0.07), 0.525, 0.0), wood_dark, true)
	VillageUtil.box(self, Vector3(length - 0.14, 0.11, 0.06), Vector3(0.0, 0.44, 0.0), wood_color, true)
	VillageUtil.box(self, Vector3(length - 0.14, 0.11, 0.06), Vector3(0.0, 0.80, 0.0), wood_color, true)
