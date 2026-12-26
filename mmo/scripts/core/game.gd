extends Node3D
# Root of the prototype world. Wires the world, the player, input and the UI together.
# This is the only script that knows about every system.

@onready var world: World = $World
@onready var player: Player = $Player
@onready var player_input: PlayerInput = $PlayerInput
@onready var camera_rig: CameraRig = $Player/CameraRig
@onready var touch_controls: TouchControls = $UI/TouchControls
@onready var hint: Label = $UI/Hint

var _spawn := Vector3.ZERO
var _use_touch := false

func _ready() -> void:
	_spawn = world.get_spawn_position()
	player.teleport(_spawn)
	player.input = player_input
	player.camera_rig = camera_rig
	camera_rig.input = player_input

	_use_touch = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or "--touch" in OS.get_cmdline_user_args()
	if _use_touch:
		player_input.bind_touch(touch_controls)
		hint.text = "Left stick: move    RUN: tap to toggle    JUMP: tap    Drag: look"
	else:
		touch_controls.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hint.text = "WASD: move    Shift: run    Space: jump    Mouse: look    Esc: free mouse"
	print("ISEKAI_READY spawn=", _spawn, " touch=", _use_touch)

func _physics_process(_delta: float) -> void:
	# Safety net: a player who falls out of the world goes back to the spawn point.
	if player.global_position.y < world.kill_y:
		player.teleport(_spawn)

func _unhandled_input(event: InputEvent) -> void:
	if _use_touch:
		return
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
