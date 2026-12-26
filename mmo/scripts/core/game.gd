extends Node3D
# Root of the prototype world. Wires the world, the player, input and the UI together.
# This is the only script that knows about every system.

@onready var world: World = $World
@onready var player: Player = $Player
@onready var player_input: PlayerInput = $PlayerInput
@onready var camera_rig: CameraRig = $Player/CameraRig
@onready var touch_controls: TouchControls = $UI/TouchControls
@onready var hint: Label = $UI/Hint

const INTERACT_RANGE := 2.2		# metres from the middle of a door

var _spawn := Vector3.ZERO
var _use_touch := false
var _interactables: Array[Node] = []	# doors and later other usable things (group "interactable")
var _target: Node = null			# usable thing in reach of the player

func _ready() -> void:
	_spawn = world.get_spawn_position()
	player.teleport(_spawn)
	player.input = player_input
	player.camera_rig = camera_rig
	camera_rig.input = player_input
	_interactables = get_tree().get_nodes_in_group("interactable")

	_use_touch = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or "--touch" in OS.get_cmdline_user_args()
	if _use_touch:
		player_input.bind_touch(touch_controls)
		hint.text = "Left stick: move    RUN: run    JUMP: jump    USE: door    Drag: look"
	else:
		touch_controls.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hint.text = "WASD: move    Shift: run    Space: jump    E: door    Mouse: look    Esc: free mouse"
	print("ISEKAI_READY spawn=", _spawn, " touch=", _use_touch)

func _physics_process(_delta: float) -> void:
	# Safety net: a player who falls out of the world goes back to the spawn point.
	if player.global_position.y < world.kill_y:
		player.teleport(_spawn)
	_update_target()
	if _use_touch:
		touch_controls.interact_active = _target != null
	if player_input.consume_interact() and _target != null:
		_target.interact(player)

# Find the nearest usable thing (doors now, more things later) in reach of the player.
func _update_target() -> void:
	var best: Node = null
	var best_d := INTERACT_RANGE
	for n in _interactables:
		if not is_instance_valid(n) or not (n as Node3D).is_inside_tree():
			continue
		if n.has_method("can_interact") and not n.can_interact(player):
			continue
		var p: Vector3 = n.center_global() if n.has_method("center_global") else (n as Node3D).global_position
		var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
		if d < best_d and absf(p.y - player.global_position.y) < 2.0:
			best_d = d
			best = n
	_target = best

func get_interact_target() -> Node:
	return _target

func _unhandled_input(event: InputEvent) -> void:
	if _use_touch:
		return
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
