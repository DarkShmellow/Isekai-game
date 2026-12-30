class_name DungeonEncounter
extends RefCounted
# Encounter and progression tracker for one dungeon run. Pure logic, no nodes:
#   - Every section (entrance, hallway, encounter room, boss room) has a slot.
#   - Enemies are registered to their section. Living enemies are counted from the
#     registered enemy list, so a gate never opens early.
#   - A section with enemies starts when the player enters it (start()).
#   - A section is cleared only after it started AND every registered enemy is gone.
#   - The next section can be entered only when all earlier sections are cleared.
#   - The boss room is the last slot and needs every earlier section cleared.
# The tracker is plain data with ids, not node references, so a server can run the same
# rules for future multiplayer dungeon instances.

var slots: Array = []			# index -> slot dictionary
var _enemy_slot: Dictionary = {}	# enemy instance id -> slot index

func setup(layout_sections: Array) -> void:
	slots.clear()
	_enemy_slot.clear()
	for i in layout_sections.size():
		var sec: Dictionary = layout_sections[i]
		slots.append({
			"index": i, "id": str(sec["id"]), "role": str(sec["role"]),
			"has_encounter": bool(sec["has_encounter"]),
			"enemies": [],			# enemy keys (instance ids once spawned)
			"alive": 0,
			"started": not bool(sec["has_encounter"]),	# entrance needs no fight
			"cleared": not bool(sec["has_encounter"]),
			"gate_open": false,
		})

func section_count() -> int:
	return slots.size()

# Register one living enemy in a section (call before or right after spawning it).
func register_enemy(section_index: int, enemy_key: int) -> void:
	if section_index < 0 or section_index >= slots.size():
		return
	if _enemy_slot.has(enemy_key):
		return
	var slot: Dictionary = slots[section_index]
	_enemy_slot[enemy_key] = section_index
	(slot["enemies"] as Array).append(enemy_key)
	slot["alive"] = int(slot["alive"]) + 1

# Start the encounter in a section. Returns true when it started now.
# A section cannot start before all earlier sections are cleared.
func start(section_index: int) -> bool:
	if section_index < 0 or section_index >= slots.size():
		return false
	var slot: Dictionary = slots[section_index]
	if not bool(slot["has_encounter"]) or bool(slot["started"]):
		return false
	if not all_cleared_before(section_index):
		return false
	slot["started"] = true
	# A section with no living enemies left is cleared at once.
	return true

# Tell the tracker that one enemy was defeated. Returns true only on the single call
# that clears the section (it was started and the living count reached zero).
func on_enemy_defeated(enemy_key: int) -> bool:
	if not _enemy_slot.has(enemy_key):
		return false
	var idx: int = _enemy_slot[enemy_key]
	_enemy_slot.erase(enemy_key)
	var slot: Dictionary = slots[idx]
	slot["alive"] = maxi(int(slot["alive"]) - 1, 0)
	if not bool(slot["started"]) or bool(slot["cleared"]):
		return false
	if int(slot["alive"]) <= 0:
		slot["cleared"] = true
		return true
	return false

func alive(section_index: int) -> int:
	if section_index < 0 or section_index >= slots.size():
		return 0
	return int(slots[section_index]["alive"])

func is_started(section_index: int) -> bool:
	if section_index < 0 or section_index >= slots.size():
		return false
	return bool(slots[section_index]["started"])

func is_cleared(section_index: int) -> bool:
	if section_index < 0 or section_index >= slots.size():
		return false
	return bool(slots[section_index]["cleared"])

func all_cleared_before(section_index: int) -> bool:
	for i in mini(section_index, slots.size()):
		if not bool(slots[i]["cleared"]):
			return false
	return true

# The player may enter this section when every earlier section is cleared.
func can_enter(section_index: int) -> bool:
	if section_index < 0 or section_index >= slots.size():
		return false
	return all_cleared_before(section_index)

# First section that is not cleared yet: the farthest section the player may enter.
func frontier() -> int:
	for i in slots.size():
		if not bool(slots[i]["cleared"]):
			return i
	return slots.size() - 1

# True when every normal (not boss) encounter before the boss room is cleared.
func all_before_boss_cleared() -> bool:
	for i in slots.size():
		if str(slots[i]["role"]) == "boss":
			return all_cleared_before(i)
	return false

func boss_cleared() -> bool:
	for slot in slots:
		if str(slot["role"]) == "boss":
			return bool(slot["cleared"])
	return false
