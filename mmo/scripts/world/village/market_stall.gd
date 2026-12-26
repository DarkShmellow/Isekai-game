class_name VillageMarketStall
extends StaticBody3D
# A wooden market stall with a cloth awning. Front (+Z) is the customer side with the
# counter. Posts, counter and awning have collision shapes of the same size.

@export var stall_width := 2.6
@export var stall_depth := 1.5
@export var post_height := 2.25
@export var cloth_color := Color(0.66, 0.22, 0.18)
@export var wood_color := Color(0.42, 0.29, 0.18)
@export var wood_light := Color(0.58, 0.44, 0.28)

func _ready() -> void:
	var hw := stall_width * 0.5
	var hd := stall_depth * 0.5
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			VillageUtil.box(self, Vector3(0.1, post_height, 0.1), Vector3(sx * (hw - 0.08), post_height * 0.5, sz * (hd - 0.08)), wood_color, true)
	# counter across the front
	VillageUtil.box(self, Vector3(stall_width - 0.2, 0.82, 0.62), Vector3(0.0, 0.41, 0.35), wood_color, true)
	VillageUtil.box(self, Vector3(stall_width - 0.1, 0.08, 0.74), Vector3(0.0, 0.86, 0.35), wood_light)
	# awning: sloped cloth roof, lower at the front, with a matching rotated box collider
	VillageUtil.box(self, Vector3(stall_width + 0.5, 0.07, stall_depth + 0.6), Vector3(0.0, post_height + 0.05, 0.02), cloth_color, true, Vector3(16.0, 0.0, 0.0))
	# hanging back cloth (visual)
	VillageUtil.box(self, Vector3(stall_width - 0.2, 0.7, 0.05), Vector3(0.0, post_height - 0.5, -hd + 0.08), cloth_color.darkened(0.15))
	# goods on the counter (small visual boxes)
	var goods: Array[Color] = [Color(0.82, 0.66, 0.36), Color(0.70, 0.30, 0.22), Color(0.40, 0.62, 0.32), Color(0.86, 0.80, 0.66)]
	var spots: Array[Vector3] = [Vector3(-0.75, 1.0, 0.35), Vector3(-0.25, 0.98, 0.32), Vector3(0.3, 1.0, 0.36), Vector3(0.8, 0.98, 0.33)]
	for i in 4:
		VillageUtil.box(self, Vector3(0.32, 0.2, 0.3), spots[i], goods[i])
