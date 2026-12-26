class_name MazatCharacter
extends Node3D
# Anime character built from the Mazat parts in Assets/mazat (face, hair, clothes).
# Same simple interface as Human: root, mode, animate(dt, speed), set_scale(s).
# Idle, walk and run play clips retargeted from the Quaternius Universal Animation
# Library (CC0) and saved in res://anim/loco.res. The girl walk uses the formal walk
# with small catwalk changes. Sneak, crawl, carry and held poses are made in code.

const DIR := "res://Assets/mazat/"
const LOCO_PATH := "res://anim/loco.res"
const X_AXIS := Vector3.RIGHT
const Y_AXIS := Vector3.UP
const Z_AXIS := Vector3.BACK

var root: Node3D
var mode := "idle"
var female := false
var look: Dictionary = {}

var _model: Node3D
var _skeleton: Skeleton3D
var _norm := 1.0
var _extra := 1.0
var _base_y := 0.0
var _leg_len := 0.88
var _phase := 0.0
var _idle_t := 0.0
var _amp := 0.0
var _run := 0.0
var _sneak := 0.0
var _crawl := 0.0
var _carry := 0.0
var _held := 0.0
var _loco := 0.0
var _walk_t := 0.0
var _run_t := 0.0
var _bones: Dictionary = {}
var _rest: Dictionary = {}
# clip playback state
var _clip_ok := false
var _clip_names := PackedStringArray()
var _clip_idx := PackedInt32Array()
var _pose_idle: Array = []
var _pose_walk: Array = []
var _pose_run: Array = []
var _clip_pose: Array = []
static var _loco_res: LocoClips = null
static var _loco_tried := false

const BONE_LIST: Array[String] = [
	"J_Bip_C_Hips", "J_Bip_C_Spine", "J_Bip_C_Chest", "J_Bip_C_UpperChest", "J_Bip_C_Neck", "J_Bip_C_Head",
	"J_Bip_L_Shoulder", "J_Bip_R_Shoulder", "J_Bip_L_UpperArm", "J_Bip_R_UpperArm",
	"J_Bip_L_LowerArm", "J_Bip_R_LowerArm", "J_Bip_L_Hand", "J_Bip_R_Hand",
	"J_Bip_L_UpperLeg", "J_Bip_R_UpperLeg", "J_Bip_L_LowerLeg", "J_Bip_R_LowerLeg",
	"J_Bip_L_Foot", "J_Bip_R_Foot",
]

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

	# cache bone indexes and rest rotations for the animation
	for bn in BONE_LIST:
		var bi := _skeleton.find_bone(bn)
		_bones[bn] = bi
		if bi >= 0:
			_rest[bn] = _skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()

	# make the model about 1.68 m (girl) or 1.78 m (boy) tall at scale 1 and stand on the ground
	var bb := _model_box()
	var target := 1.68 if female else 1.78
	var h := bb.end.y - bb.position.y
	if h > 0.05:
		_norm = target / h
	_leg_len = target * 0.5  # hip to sole, used for the code-made step rate
	_extra = float(look.get("scale", 1.0))
	_model.scale = Vector3.ONE * _norm * _extra
	_model.position.y = -bb.position.y * _norm * _extra
	_base_y = _model.position.y
	_setup_clips()

func _setup_clips() -> void:
	if not _loco_tried:
		_loco_tried = true
		if ResourceLoader.exists(LOCO_PATH):
			_loco_res = load(LOCO_PATH) as LocoClips
	if _loco_res == null:
		return
	if not (_loco_res.has_clip("idle") and _loco_res.has_clip("walk") and _loco_res.has_clip("run")):
		return
	_clip_names = _loco_res.bone_names("idle")
	if _clip_names.size() == 0:
		return
	_clip_idx.clear()
	for bn in _clip_names:
		var bi := _skeleton.find_bone(bn)
		if bi < 0:
			return
		_clip_idx.append(bi)
	var n := _clip_names.size()
	_pose_idle.resize(n)
	_pose_walk.resize(n)
	_pose_run.resize(n)
	_clip_pose.resize(n)
	_clip_ok = true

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

# Code-made bone rotations, on top of the rest rotation, in the character's axes.
# Positive pitch (X) leans the upper body forward and swings the thigh back.
# Positive yaw (Y) turns the chest / swings the left arm back. Roll (Z) lowers the arms.
func _q_pose(bone: String, pitch := 0.0, yaw := 0.0, roll := 0.0) -> Quaternion:
	var rest: Quaternion = _rest.get(bone, Quaternion.IDENTITY)
	return rest * Quaternion(Z_AXIS, roll) * Quaternion(X_AXIS, pitch) * Quaternion(Y_AXIS, yaw)

# Upper arm: first roll it down to the side of the body, then swing it forward / back.
# Negative pitch swings the hanging arm forward.
func _q_arm(bone: String, roll: float, pitch: float) -> Quaternion:
	var rest: Quaternion = _rest.get(bone, Quaternion.IDENTITY)
	return rest * Quaternion(X_AXIS, pitch) * Quaternion(Z_AXIS, roll)

func animate(dt: float, speed := 0.0) -> void:
	if _skeleton == null:
		return
	var moving: bool = speed > 0.05 and (mode == "walk" or mode == "run" or mode == "sneak" or mode == "carry" or mode == "crawl")
	# smooth mode weights so changes blend instead of popping
	_run = move_toward(_run, 1.0 if mode == "run" else 0.0, dt * 5.0)
	_sneak = move_toward(_sneak, 1.0 if mode == "sneak" else 0.0, dt * 5.0)
	_crawl = move_toward(_crawl, 1.0 if mode == "crawl" else 0.0, dt * 4.0)
	_carry = move_toward(_carry, 1.0 if mode == "carry" else 0.0, dt * 5.0)
	_held = move_toward(_held, 1.0 if mode == "held" else 0.0, dt * 5.0)
	_loco = move_toward(_loco, 1.0 if moving else 0.0, dt * 7.0)
	var target_amp := clampf(speed * 0.2, 0.34, 0.68) if moving else 0.0
	_amp = move_toward(_amp, target_amp, dt * 4.0)
	if moving:
		# One owner for the step timing of the code-made poses: the rate follows the stride
		# the legs can reach at this speed, so the feet do not slide on the ground.
		var swing := clampf(speed * 0.2, 0.34, 0.68) * (1.0 + 0.45 * _run) * (1.0 - 0.60 * _sneak) * (1.0 - 0.75 * _carry)
		var leg_w := _leg_len * _extra * scale.x
		var stride := 4.0 * leg_w * maxf(sin(swing), 0.08)
		stride = lerpf(stride, 1.4 * leg_w, _crawl)  # a crawl cycle covers less ground than a step
		_phase += dt * clampf(TAU * speed / maxf(stride, 0.1), 3.0, 14.0)
	_idle_t += dt

	var sn := sin(_phase)
	var idle := _idle_t
	var br := sin(idle * 1.8)
	var amp := _amp
	var run := _run
	var sneak := _sneak
	var crawl := _crawl
	var carry := _carry
	var held := _held

	# Wear the clip pose (idle -> walk -> run) by the moving weight. When clips are
	# missing the code pose below does all the work, like before.
	var proc_w := 0.0
	if _clip_ok:
		proc_w = clampf(maxf(maxf(sneak, crawl), maxf(carry, held)), 0.0, 1.0)
		var wclip := "walk"
		if female and _loco_res.has_clip("girl_walk"):
			wclip = "girl_walk"
		var wr := 1.0
		var rr := 1.0
		if moving:
			# Play the clip faster or slower so its steps cover the ground at this speed.
			wr = clampf(speed / maxf(_loco_res.speed_of(wclip), 0.2), 0.7, 2.0)
			rr = clampf(speed / maxf(_loco_res.speed_of("run"), 0.2), 0.7, 2.0)
		_walk_t += dt * wr
		_run_t += dt * rr
		_loco_res.sample_into("idle", _idle_t, _pose_idle)
		_loco_res.sample_into(wclip, _walk_t, _pose_walk)
		_loco_res.sample_into("run", _run_t, _pose_run)
		for i in _clip_names.size():
			var qi: Quaternion = _pose_idle[i]
			var qw: Quaternion = _pose_walk[i]
			var qr: Quaternion = _pose_run[i]
			_clip_pose[i] = qi.slerp(qw.slerp(qr, run), _loco)
	else:
		proc_w = 1.0

	if proc_w > 0.0001:
		# code-made poses: sneak, crawl, carry, held (and the fallback for everything)
		var leg_amp := amp * (1.0 + 0.45 * run) * (1.0 - 0.60 * sneak) * (1.0 - 0.75 * carry)
		var arm_amp := amp * (0.55 + 0.35 * run) * (1.0 - 0.40 * sneak) * (1.0 - 0.90 * carry) * (1.0 - held) * (1.0 - 0.40 * crawl)

		# torso lean (radians, positive = forward)
		var hips_pitch := 0.04 * amp + 0.10 * run * amp + 0.30 * sneak + 1.02 * crawl + 0.05 * carry + 0.22 * held
		var spine_pitch := 0.03 * amp + 0.10 * run * amp - 0.06 * sneak - 0.34 * crawl + 0.02 * carry + br * 0.012
		var chest_pitch := 0.02 * amp + 0.06 * run * amp - 0.04 * sneak - 0.22 * crawl + br * 0.010
		var calm := 1.0 - amp
		var hip_yaw := -sn * amp * 0.08 + sin(idle * 0.5) * 0.035 * calm
		var chest_yaw := sn * amp * (0.20 + 0.14 * run) + sin(idle * 0.5) * 0.025 * calm
		var head_pitch := -(hips_pitch + spine_pitch + chest_pitch) * 0.60 + 0.03 * sin(idle * 1.3)
		var head_yaw := -chest_yaw * 0.55 + sin(idle * 0.42) * 0.14 * calm

		# legs: a negative pitch swings the thigh forward, a positive knee bend folds the shin back
		var lw_l := -sn * leg_amp - 0.38 * sneak - 0.85 * crawl
		var lw_r := sn * leg_amp - 0.38 * sneak - 0.45 * crawl
		var kn_l := maxf(0.0, sin(_phase - 0.95)) * leg_amp * (1.25 + 0.95 * run) + 0.55 * sneak + 1.30 * crawl + 0.08
		var kn_r := maxf(0.0, -sin(_phase - 0.95)) * leg_amp * (1.25 + 0.95 * run) + 0.55 * sneak + 0.90 * crawl + 0.08
		var ft_l := clampf(-(lw_l + kn_l) * 0.35, -0.5, 0.5)
		var ft_r := clampf(-(lw_r + kn_r) * 0.35, -0.5, 0.5)

		# arms: hang close to the body, swing forward and back against the legs,
		# bend the elbow on a run, and reach forward for carry and crawl
		var arm_roll := 1.42 - 0.06 * run - 0.05 * carry + 0.10 * crawl - 0.16 * held - 0.02 * br * calm
		var swing_l := sn * arm_amp - 1.05 * carry - 0.95 * crawl
		var swing_r := -sn * arm_amp - 1.05 * carry - 0.95 * crawl
		var bend := 0.18 + 1.05 * run + 0.15 * sneak + 0.60 * carry + 0.25 * crawl
		var bend_l := bend + 0.25 * run * maxf(0.0, -sn)
		var bend_r := bend + 0.25 * run * maxf(0.0, sn)

		# small head / shoulder breathing roll while standing
		var idle_sway := sin(idle * 1.8) * 0.02 * calm
		var proc_y := absf(sin(_phase)) * amp * (0.022 + 0.030 * run) + br * 0.004 - 0.10 * sneak - 0.44 * crawl

		var pq := {
			"J_Bip_C_Hips": _q_pose("J_Bip_C_Hips", hips_pitch, hip_yaw, 0.0),
			"J_Bip_C_Spine": _q_pose("J_Bip_C_Spine", spine_pitch, 0.0, 0.0),
			"J_Bip_C_Chest": _q_pose("J_Bip_C_Chest", chest_pitch, chest_yaw * 0.6, idle_sway * 0.5),
			"J_Bip_C_UpperChest": _q_pose("J_Bip_C_UpperChest", chest_pitch * 0.5, chest_yaw * 0.4, idle_sway * 0.5),
			"J_Bip_C_Neck": _q_pose("J_Bip_C_Neck", head_pitch * 0.35, head_yaw * 0.35, 0.0),
			"J_Bip_C_Head": _q_pose("J_Bip_C_Head", head_pitch * 0.65, head_yaw * 0.65, 0.0),
			"J_Bip_L_UpperLeg": _q_pose("J_Bip_L_UpperLeg", lw_l - hips_pitch, 0.0, 0.0),
			"J_Bip_R_UpperLeg": _q_pose("J_Bip_R_UpperLeg", lw_r - hips_pitch, 0.0, 0.0),
			"J_Bip_L_LowerLeg": _q_pose("J_Bip_L_LowerLeg", kn_l, 0.0, 0.0),
			"J_Bip_R_LowerLeg": _q_pose("J_Bip_R_LowerLeg", kn_r, 0.0, 0.0),
			"J_Bip_L_Foot": _q_pose("J_Bip_L_Foot", ft_l, 0.0, 0.0),
			"J_Bip_R_Foot": _q_pose("J_Bip_R_Foot", ft_r, 0.0, 0.0),
			"J_Bip_L_UpperArm": _q_arm("J_Bip_L_UpperArm", -arm_roll, swing_l),
			"J_Bip_R_UpperArm": _q_arm("J_Bip_R_UpperArm", arm_roll, swing_r),
			"J_Bip_L_LowerArm": _q_pose("J_Bip_L_LowerArm", 0.0, -bend_l, 0.0),
			"J_Bip_R_LowerArm": _q_pose("J_Bip_R_LowerArm", 0.0, bend_r, 0.0),
		}
		if _clip_ok:
			for i in _clip_names.size():
				var bn: String = _clip_names[i]
				var qc: Quaternion = _clip_pose[i]
				var qp: Quaternion = pq.get(bn, _rest.get(bn, Quaternion.IDENTITY))
				_clip_pose[i] = qc.slerp(qp, proc_w)
			_model.position.y = _base_y + proc_y * proc_w
		else:
			for bn in BONE_LIST:
				var bi: int = _bones.get(bn, -1)
				if bi >= 0:
					var qf: Quaternion = pq.get(bn, _rest.get(bn, Quaternion.IDENTITY))
					_skeleton.set_bone_pose_rotation(bi, qf)
			_model.position.y = _base_y + proc_y
			return
	else:
		_model.position.y = _base_y

	if _clip_ok:
		for i in _clip_names.size():
			_skeleton.set_bone_pose_rotation(_clip_idx[i], _clip_pose[i])
