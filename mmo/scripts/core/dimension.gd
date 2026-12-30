class_name Dimension
extends Node3D
# Base class for a loaded game environment: the main island (World) or a dungeon (Dungeon).
# Game loads exactly ONE Dimension at a time. The Player, input, UI and graphics settings
# live in the Game root and stay alive across a dimension transition, so the character
# and its current state are kept when the world scene is unloaded and another is loaded.
# A new portal destination is a new scene that extends Dimension (or World).

var dimension_id := ""
var sun: DirectionalLight3D
var fill_light: DirectionalLight3D
var world_environment: WorldEnvironment
var kill_y := -25.0		# players below this height go back to the current spawn point

# Where the player appears when entering this dimension. `spawn_id` comes from the portal
# link (or is empty for the default spawn). The island world overrides this.
func get_spawn_position(_spawn_id := "") -> Vector3:
	return Vector3.ZERO

# Graphics setting "Distant Tree LOD". Only the island world has trees.
func set_distant_tree_lod(_enabled: bool) -> void:
	pass

# Called by Game after the dimension is in the tree: gives the dimension the persistent
# Player node (a dungeon passes it to its enemies). Dimensions without enemies ignore it.
func bind_player(_player: Player) -> void:
	pass

# Called by GameSettings.apply after the common settings (render scale, MSAA, camera far,
# sun shadows, fog) are applied. A dimension uses it to sync its own culling.
func apply_graphics_settings(_settings: Dictionary, _camera: Camera3D) -> void:
	pass
