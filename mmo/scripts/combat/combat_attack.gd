class_name CombatAttack
extends RefCounted
# Shared combat definitions and calculations for the M1 basic attack chain.
# No nodes, no input, no drawing: input timing lives in CombatCombo, health in
# CombatHealth, animation and visuals in the owner node. The same functions work for
# the player, enemies and future players in PvP, and can run on a server (all results
# come from the arguments, not from hidden state).
#
# Hit detection is a SMALL box directly in front of the attacker. The box follows the
# attacker's facing direction and starts at the attacker's body, so it never reaches
# behind the attacker. It uses a real physics shape query against combat hurtboxes
# (Area3D nodes on physics layer 2), not a radius scan of enemy lists.

const INPUT_WINDOW := 0.4		# seconds after a hit's hit moment to press M1 for the next hit
const RECOVERY_TIME := 1.5		# forced pause after the third hit (no M1 allowed)
const HURTBOX_LAYER := 2		# physics layer of combat hurtboxes
const HURTBOX_MASK := 1 << (HURTBOX_LAYER - 1)

# The three-hit M1 chain. Each hit has its own animation id, timing, reach, damage
# and effect:
#   hit_time   = when the hitbox is tested (seconds from the start of this hit)
#   chain_time = earliest moment the next hit can start (follow-up feels fast)
#   end_time   = when this hit's attack animation is finished
#   stun       = seconds the target loses its normal behaviour (third hit only)
#   knockback  = small controlled push in metres (third hit only, kept short)
const COMBO: Array[Dictionary] = [
	{
		"index": 1, "id": "m1_slash_1", "anim": "slash_1",
		"damage": 12.0, "hit_time": 0.08, "chain_time": 0.18, "end_time": 0.30,
		"reach": 1.9, "half_width": 0.70, "height": 1.7, "stun": 0.0, "knockback": 0.0,
	},
	{
		"index": 2, "id": "m1_slash_2", "anim": "slash_2",
		"damage": 14.0, "hit_time": 0.09, "chain_time": 0.20, "end_time": 0.32,
		"reach": 2.0, "half_width": 0.75, "height": 1.7, "stun": 0.0, "knockback": 0.0,
	},
	{
		"index": 3, "id": "m1_smash_3", "anim": "smash_3",
		"damage": 20.0, "hit_time": 0.14, "chain_time": 0.44, "end_time": 0.44,
		"reach": 2.2, "half_width": 0.85, "height": 1.9, "stun": 0.8, "knockback": 0.35,
	},
]

static func count() -> int:
	return COMBO.size()

# 1-based hit index -> a copy of that hit's data. Out-of-range indexes are clamped.
static func attack_for(index: int) -> Dictionary:
	return COMBO[clampi(index, 1, COMBO.size()) - 1].duplicate()

# Horizontal forward direction for a facing yaw (same convention as Player/Node3D.rotation.y).
static func forward(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))

static func hitbox_size(def: Dictionary) -> Vector3:
	return Vector3(float(def["half_width"]) * 2.0, float(def["height"]), float(def["reach"]))

# Box in front of the attacker: starts at the attacker's position and goes forward by
# `reach`, so nothing behind the attacker is inside it.
static func hitbox_transform(origin: Vector3, yaw: float, def: Dictionary) -> Transform3D:
	var size := hitbox_size(def)
	var center := origin + forward(yaw) * (float(def["reach"]) * 0.5) + Vector3(0.0, size.y * 0.5, 0.0)
	return Transform3D(Basis(Vector3.UP, yaw), center)

# Real hit detection: shape query in the physics space. Returns the unique combatant
# nodes (owners of the hurtbox Area3D) that are inside the small forward box.
# `exclude` holds physics RIDs to ignore (normally the attacker's own body).
static func hit_test(space: PhysicsDirectSpaceState3D, origin: Vector3, yaw: float, def: Dictionary, exclude: Array = []) -> Array:
	var out: Array = []
	if space == null:
		return out
	var shape := BoxShape3D.new()
	shape.size = hitbox_size(def)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = hitbox_transform(origin, yaw, def)
	q.collision_mask = HURTBOX_MASK
	q.collide_with_bodies = false
	q.collide_with_areas = true
	# Build the exclude list first and assign it once: changing q.exclude in place
	# through the property does not write back.
	var excl: Array[RID] = []
	for r in exclude:
		if r is RID:
			excl.append(r)
	q.exclude = excl
	var f := forward(yaw)
	var seen := {}
	for hit in space.intersect_shape(q, 32):
		var col: Object = hit.get("collider")
		if col == null or not (col is Area3D):
			continue
		var target: Node = (col as Area3D).get_parent()
		if target == null or not (target is Node3D):
			continue
		if seen.has(target.get_instance_id()):
			continue
		if not target.has_method("receive_hit"):
			continue
		# Safety check: only things in front of the attacker can be hit.
		var to_t: Vector3 = (target as Node3D).global_position - origin
		if to_t.x * f.x + to_t.z * f.z <= 0.0:
			continue
		seen[target.get_instance_id()] = true
		out.append(target)
	return out

# Give one hit to one target through the common combatant entry point. Every combatant
# (slime, player, future enemy or PvP player) implements receive_hit(attack, attacker,
# hit_pos) and applies its own health, stun and knockback rules there.
static func deliver_hit(target: Node, def: Dictionary, attacker: Node, hit_pos: Vector3) -> float:
	if target == null or not is_instance_valid(target) or target == attacker:
		return 0.0
	if not target.has_method("receive_hit"):
		return 0.0
	return float(target.receive_hit(def, attacker, hit_pos))
