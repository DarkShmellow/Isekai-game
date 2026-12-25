class_name LocoClips
extends Resource
# Idle / walk / run loops for MazatCharacter, retargeted from the Quaternius
# Universal Animation Library (CC0, quaternius.com) onto the anime J_Bip skeleton.
# Each clip holds one local bone rotation per frame at 30 fps. Loops by wrapping.

@export var clips: Dictionary = {}

func has_clip(n: String) -> bool:
	return clips.has(n)

func speed_of(n: String) -> float:
	if not clips.has(n):
		return 1.0
	var c: Dictionary = clips[n]
	return float(c.get("speed", 1.0))

func bone_names(n: String) -> PackedStringArray:
	if not clips.has(n):
		return PackedStringArray()
	var c: Dictionary = clips[n]
	var b: PackedStringArray = c.get("bones", PackedStringArray())
	return b

# Fill out with one local Quaternion per bone at time t (seconds). Loops.
func sample_into(n: String, t: float, out: Array) -> void:
	if not clips.has(n):
		return
	var c: Dictionary = clips[n]
	var fps: float = float(c["fps"])
	var frames: int = int(c["frames"])
	var quats: PackedVector4Array = c["quats"]
	var cb: PackedStringArray = c["bones"]
	var nb := cb.size()
	if out.size() != nb:
		out.resize(nb)
	var pos := fposmod(t, float(frames) / fps) * fps
	var f0 := int(floorf(pos)) % frames
	var f1 := (f0 + 1) % frames
	var a := pos - floorf(pos)
	var base0 := f0 * nb
	var base1 := f1 * nb
	for i in nb:
		var v0 := quats[base0 + i]
		var v1 := quats[base1 + i]
		var q0 := Quaternion(v0.x, v0.y, v0.z, v0.w)
		var q1 := Quaternion(v1.x, v1.y, v1.z, v1.w)
		out[i] = q0.slerp(q1, a)
