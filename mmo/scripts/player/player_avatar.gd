class_name PlayerAvatar
extends Node3D
# Presentation for the player: the anime character from Another World (Mazat parts)
# with the idle / walk / run clips in res://anim/loco.res.
# If the character files are missing, a simple capsule is shown instead.

const LOOK := {"female": false, "skin": 1, "eye_color": 1, "outfit": 0, "hair": 0, "hair_color": 0}

var _player: Player
var _char: MazatCharacter

func _ready() -> void:
	_player = get_parent() as Player
	if ResourceLoader.exists("res://Assets/mazat/face_boy_1.glb"):
		_char = MazatCharacter.new(LOOK)
		add_child(_char)
	else:
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.35
		mesh.height = 1.8
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position.y = 0.9
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.50, 0.85)
		mi.material_override = mat
		add_child(mi)

func _process(delta: float) -> void:
	if _player == null:
		return
	rotation.y = _player.facing_yaw
	if _char == null:
		return
	var s := _player.state
	if s == &"air":
		_char.mode = "idle"	# no jump clip yet
		_char.animate(delta, 0.0)
	elif s == &"run":
		_char.mode = "run"
		_char.animate(delta, _player.horizontal_speed)
	elif s == &"walk":
		_char.mode = "walk"
		_char.animate(delta, _player.horizontal_speed)
	else:
		_char.mode = "idle"
		_char.animate(delta, 0.0)
