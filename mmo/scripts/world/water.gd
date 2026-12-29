class_name WorldWater
extends Node3D
# Water system, separate from the terrain: one large transparent plane at sea level
# that surrounds the island. It has no collision, so the player walks on the sea bed
# under it and the terrain height decides where water is.
# Visual style (World Visual Overhaul 001): stylized anime sea (water_anime.gdshader) -
# turquoise shallows fading to deep azure, animated shore foam, drifting sun glints.

var mesh_instance: MeshInstance3D
var material: ShaderMaterial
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
	material = AnimeStyle.water_material("sea_water", false, true)
	mesh_instance.material_override = material
	add_child(mesh_instance)
