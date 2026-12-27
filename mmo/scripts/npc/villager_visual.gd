class_name VillagerVisual
extends Node3D
# Look of one villager: the anime character (Mazat parts, same as the player), a small
# name tag above the head and a speech bubble that shows the last line for a few seconds.
# The character files exist only for one look, so villagers differ by body scale, name
# and lines. If the character files are missing, a blue capsule is shown.

const MAZAT_FACE_PATH := "res://Assets/mazat/face_boy_1.glb"

var char: MazatCharacter = null		# null when the character files are missing
var name_label: Label3D
var bubble_label: Label3D
var bubble_text := ""			# "" means the bubble is hidden
var last_line := ""

var _say_t := 0.0
var _is_setup := false

func setup(display_name: String, look: Dictionary) -> void:
	if _is_setup:
		return
	_is_setup = true
	if ResourceLoader.exists(MAZAT_FACE_PATH):
		char = MazatCharacter.new(look)
		add_child(char)
	else:
		var body := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.3
		capsule.height = 1.7
		body.mesh = capsule
		body.position = Vector3(0.0, 0.85, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.35, 0.55, 0.95)
		body.material_override = mat
		add_child(body)

	name_label = Label3D.new()
	name_label.name = "NameTag"
	name_label.text = display_name
	name_label.position = Vector3(0.0, 2.12, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.font_size = 44
	name_label.pixel_size = 0.0026
	name_label.outline_size = 10
	name_label.modulate = Color(1.0, 1.0, 1.0)
	name_label.outline_modulate = Color(0.08, 0.06, 0.05, 0.9)
	name_label.no_depth_test = true
	name_label.shaded = false
	add_child(name_label)

	bubble_label = Label3D.new()
	bubble_label.name = "Bubble"
	bubble_label.text = ""
	bubble_label.position = Vector3(0.0, 2.62, 0.0)
	bubble_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble_label.font_size = 34
	bubble_label.pixel_size = 0.0022
	bubble_label.width = 420.0
	bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble_label.outline_size = 10
	bubble_label.modulate = Color(1.0, 0.97, 0.85)
	bubble_label.outline_modulate = Color(0.08, 0.06, 0.05, 0.95)
	bubble_label.no_depth_test = true
	bubble_label.shaded = false
	bubble_label.visible = false
	add_child(bubble_label)

func play(delta: float, mode: String, speed: float = 0.0) -> void:
	if char != null:
		char.mode = mode
		char.animate(delta, speed)

func say(text: String, seconds: float = 4.0) -> void:
	last_line = text
	bubble_text = text
	if bubble_label != null:
		bubble_label.text = text
		bubble_label.visible = text != ""
	_say_t = seconds

func _process(delta: float) -> void:
	if _say_t <= 0.0:
		return
	_say_t -= delta
	if _say_t <= 0.0:
		_say_t = 0.0
		bubble_text = ""
		if bubble_label != null:
			bubble_label.text = ""
			bubble_label.visible = false
