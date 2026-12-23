class_name MazatCharacter
extends Node3D
# Anime character built from the Mazat parts in Assets/mazat (face, hair, clothes).
# Same simple interface as Human: root, mode, animate(dt, speed), set_scale(s).

const DIR := "res://Assets/mazat/"

var root: Node3D
var mode := "idle"
var female := false
var look: Dictionary = {}

var _model: Node3D
var _skeleton: Skeleton3D
var _norm := 1.0
var _extra := 1.0
var _phase := 0.0
var _amp := 0.0
var _bones: Dictionary = {}

func _init(o: Dictionary = {}) -> void:
	root = self
	look = o.duplicate()
	_build()

func _build() -> void:
	female = bool(look.get("female", false))
	var g := "girl" if female else "boy"
	_model = Node3D.new()
	add_child(_model)

	# base: face, eyes, skin and the bare body
	var face_inst: Node3D = load(DIR + "face_%s_%d.glb" % [g, clampi(int(look.get("skin", 1)), 0, 4)]).instantiate()
	_model.add_child(face_inst)
	_skeleton = face_inst.find_child("Skeleton3D", true, false)
	if _skeleton == null:
		return
	_apply_tex("MazatIris", DIR + "eye_color_%d.png" % clampi(int(look.get("eye_color", 1)), 0, 5))

	# clothes and hair are extra meshes on the same skeleton
	_add_part(DIR + "outfit_%s_%d.glb" % [g, clampi(int(look.get("outfit", 0)), 0, 2)], false)
	_add_part(DIR + "hair_%s_%d.glb" % [g, clampi(int(look.get("hair", 0)), 0, 5)], true)

	# cache bone indexes for the simple walk cycle
	for bn in ["J_Bip_L_UpperLeg", "J_Bip_R_UpperLeg", "J_Bip_L_LowerLeg", "J_Bip_R_LowerLeg", "J_Bip_L_UpperArm", "J_Bip_R_UpperArm", "J_Bip_L_LowerArm", "J_Bip_R_LowerArm"]:
		_bones[bn] = _skeleton.find_bone(bn)

	# make the model about 1.68 m (girl) or 1.78 m (boy) tall at scale 1 and stand on the ground
	var bb := _model_box()
	var target := 1.68 if female else 1.78
	var h := bb.end.y - bb.position.y
	if h > 0.05:
		_norm = target / h
	_extra = float(look.get("scale", 1.0))
	_model.scale = Vector3.ONE * _norm * _extra
	_model.position.y = -bb.position.y * _norm * _extra

func _model_box() -> AABB:
	var box := AABB()
	var first := true
	for mi in _skeleton.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (mi as MeshInstance3D).get_aabb()
		if first:
			box = a
			first = false
		else:
			box = box.merge(a)
	return box

func _add_part(path: String, is_hair: bool) -> void:
	var ps: PackedScene = load(path)
	if ps == null:
		return
	var inst: Node3D = ps.instantiate()
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		mi.get_parent().remove_child(mi)
		mi.owner = null
		_skeleton.add_child(mi)
		mi.transform = Transform3D.IDENTITY
		mi.skeleton = NodePath("..")
		if is_hair:
			_apply_tex_on(mi, "MazatHair", DIR + "hair_color_%d_strand.png" % clampi(int(look.get("hair_color", 0)), 0, 7))
			_apply_tex_on(mi, "MazatScalp", DIR + "hair_color_%d_scalp.png" % clampi(int(look.get("hair_color", 0)), 0, 7))
	inst.queue_free()

func _apply_tex(mat_name: String, tex_path: String) -> void:
	for node in _skeleton.find_children("*", "MeshInstance3D", true, false):
		_apply_tex_on(node, mat_name, tex_path)

func _apply_tex_on(mi: MeshInstance3D, mat_name: String, tex_path: String) -> void:
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return
	var tex: Texture2D = load(tex_path)
	for s in range(mesh.get_surface_count()):
		var src: Material = mesh.surface_get_material(s)
		if src != null and src.resource_name == mat_name:
			var m: StandardMaterial3D = src.duplicate()
			m.albedo_texture = tex
			mi.set_surface_override_material(s, m)

func set_body_scale(s: float) -> void:
	_extra = s
	if _model != null:
		_model.scale = Vector3.ONE * _norm * _extra

func _pose_x(bone: String, ang: float) -> void:
	var idx: int = _bones.get(bone, -1)
	if idx < 0:
		return
	var rest: Quaternion = _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(idx, rest * Quaternion(Vector3.RIGHT, ang))

func _pose_arm(bone: String, lower: float, swing: float) -> void:
	var idx: int = _bones.get(bone, -1)
	if idx < 0:
		return
	var rest: Quaternion = _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(idx, rest * Quaternion(Vector3.BACK, lower) * Quaternion(Vector3.UP, swing))

func animate(dt: float, speed := 0.0) -> void:
	if _skeleton == null:
		return
	var moving: bool = speed > 0.05 and mode != "held" and mode != "idle" and mode != "crawl"
	var target := clampf(speed * 0.2, 0.3, 0.66) if moving else 0.0
	_amp = move_toward(_amp, target, dt * 3.5)
	if mode == "crawl" or mode == "held":
		_amp = move_toward(_amp, 0.0, dt * 4.0)
	_phase += dt * (6.5 + speed * 1.7) if moving else dt * 1.6
	var s := sin(_phase) * _amp
	# legs: forward is a negative X turn on the thigh, the knee bends backward
	_pose_x("J_Bip_L_UpperLeg", -s)
	_pose_x("J_Bip_R_UpperLeg", s)
	_pose_x("J_Bip_L_LowerLeg", maxf(0.0, sin(_phase - 0.9)) * _amp * 1.3)
	_pose_x("J_Bip_R_LowerLeg", maxf(0.0, -sin(_phase - 0.9)) * _amp * 1.3)
	# arms hang at the sides and swing against the legs
	var lower := 1.0 if mode == "held" else 1.08
	var swing := clampf(s * 0.55, -0.5, 0.5)
	_pose_arm("J_Bip_L_UpperArm", -lower, swing)
	_pose_arm("J_Bip_R_UpperArm", lower, swing)
