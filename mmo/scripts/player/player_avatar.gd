class_name PlayerAvatar
extends Node3D
# Presentation for the player: the anime character from Another World (Mazat parts)
# with the idle / walk / run clips in res://anim/loco.res.
# The character has no jump clip, so the jump pose is made in code (MazatCharacter._jump_pose):
# takeoff pose right after the jump, airborne pose in the air, landing pose after touch-down.
# If the character files are missing, a simple capsule is shown instead.

const LOOK := {"female": false, "skin": 1, "eye_color": 1, "outfit": 0, "hair": 0, "hair_color": 0}
const TAKEOFF_TIME := 0.16	# seconds of the takeoff pose after the jump starts
const LAND_TIME := 0.24		# seconds of the landing pose after touch-down

var _player: Player
var _char: MazatCharacter
var _takeoff_t := 0.0
var _land_t := 0.0

func _ready() -> void:
	_player = get_parent() as Player
	if _player != null:
		_player.jumped.connect(_on_jumped)
		_player.landed.connect(_on_landed)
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

func _on_jumped() -> void:
	_takeoff_t = TAKEOFF_TIME

func _on_landed() -> void:
	_land_t = LAND_TIME

func _process(delta: float) -> void:
	if _player == null:
		return
	rotation.y = _player.facing_yaw
	if _player.is_defeated:
		# Defeat pose (placeholder): fall forward and stay down.
		rotation.x = move_toward(rotation.x, -1.45, delta * 5.0)
		if _char != null:
			_char.mode = "idle"
			_char.animate(delta, 0.0)
		return
	rotation.x = move_toward(rotation.x, 0.0, delta * 7.0)
	_takeoff_t = maxf(_takeoff_t - delta, 0.0)
	_land_t = maxf(_land_t - delta, 0.0)
	if _char == null:
		return
	# M1 basic attack animation (three distinct placeholder poses made in code).
	if _player.combat != null and _player.combat.current_attack_index() > 0:
		_char.mode = "attack"
		_char.attack_kind = _player.combat.current_attack_index()
		_char.attack_phase = _player.combat.current_attack_phase()
		_char.animate(delta, 0.0)
		return
	var s := _player.state
	if s == &"air":
		_char.mode = "jump"
		if _takeoff_t > 0.0:
			_char.jump_kind = "takeoff"
			_char.jump_phase = 1.0 - _takeoff_t / TAKEOFF_TIME
		else:
			_char.jump_kind = "air"
			_char.jump_phase = 1.0
			_char.jump_vy = _player.velocity.y
		_char.animate(delta, 0.0)
	elif _land_t > 0.0:
		_char.mode = "jump"
		_char.jump_kind = "land"
		_char.jump_phase = 1.0 - _land_t / LAND_TIME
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
