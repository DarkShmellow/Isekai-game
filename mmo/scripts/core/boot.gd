extends Node
# Entry scene. It loads the real game scene (main.tscn) only after the updater
# autoload has loaded any downloaded patch, so a patch can replace game scripts.
# Keep this file small and stable: a patch cannot change it.

func _ready() -> void:
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")
