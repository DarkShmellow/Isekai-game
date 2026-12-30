class_name PlayerCombat
extends Node
# Connects the player's M1 input to the shared combat foundation:
#   PlayerInput (attack press) -> CombatCombo (timing) -> CombatAttack (hitbox + damage)
# Nothing here is slime-specific: any node with receive_hit(attack, attacker, hit_pos)
# and a hurtbox Area3D on physics layer 2 can be hit (enemies now, players later).
# One attack can hit each target only once. The hitbox follows the player's facing.

signal hit_landed(attack_index: int, target: Node, damage: float)

var player: Player
var combo := CombatCombo.new()
var hits_landed := 0
var _hit_ids: Dictionary = {}		# target instance ids already hit by the current swing

func _ready() -> void:
	combo.attack_started.connect(_on_attack_started)
	combo.attack_hit.connect(_on_attack_hit)
	combo.combo_finished.connect(_on_combo_finished)

func _physics_process(delta: float) -> void:
	if player == null:
		return
	if player.is_defeated:
		if not combo.is_idle():
			combo.cancel()
		if player.input != null:
			player.input.consume_attack()	# drop M1 presses while defeated
		return
	if player.input != null and not player.input.blocked:
		if player.input.consume_attack():
			combo.press()
	combo.tick(delta)

# 1..3 while an attack animation is playing, 0 otherwise (read by PlayerAvatar).
func current_attack_index() -> int:
	return combo.index if combo.anim_active() else 0

func current_attack_phase() -> float:
	return combo.anim_phase()

func _on_attack_started(_index: int, _def: Dictionary) -> void:
	_hit_ids.clear()

func _on_combo_finished() -> void:
	_hit_ids.clear()

func _on_attack_hit(attack_index: int, def: Dictionary) -> void:
	if player == null or not player.is_inside_tree():
		return
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return
	var targets := CombatAttack.hit_test(space, player.global_position, player.facing_yaw, def, [player.get_rid()])
	for t in targets:
		var target := t as Node
		if target == null or _hit_ids.has(target.get_instance_id()):
			continue
		_hit_ids[target.get_instance_id()] = true
		var pos: Vector3 = (target as Node3D).global_position if target is Node3D else player.global_position
		var dmg := CombatAttack.deliver_hit(target, def, player, pos)
		hits_landed += 1
		hit_landed.emit(attack_index, target, dmg)
