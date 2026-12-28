class_name WorldWater
extends Node3D
# Water system, separate from the terrain: one large transparent plane at sea level
# that surrounds the island. It has no collision, so the player walks on the sea bed
# under it and the terrain height decides where water is.

var mesh_instance: MeshInstance3D
var level := 0.0

func build(plane_size: float, water_level: float) -> void:
	level = water_level
	position.y = water_level
	var plane := PlaneMesh.new()
	plane.size = Vector2(plane_size, plane_size)
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "WaterMesh"
	mesh_instance.mesh = plane
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.44, 0.66, 0.78)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic = 0.15
	mat.metallic_specular = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_instance.material_override = mat
	add_child(mesh_instance)
