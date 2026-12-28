class_name TerrainChunk
extends StaticBody3D
# One square piece of the island terrain: its own mesh and its own trimesh collision.
# The terrain system builds the chunks and can hide far chunks without touching the
# height data, the vegetation or the village.

var coord := Vector2i.ZERO			# chunk grid coordinate (x, z)
var mesh_instance: MeshInstance3D
var shape_node: CollisionShape3D
var aabb := AABB()					# world-space box of the chunk (for distance culling)
