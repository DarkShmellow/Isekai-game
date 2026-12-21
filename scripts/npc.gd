class_name Npc
extends RefCounted
# Villagers: family records, daily life (work by day, home at night).

const MALE_NAMES := ["Kenji", "Haruto", "Ren", "Daiki", "Takeshi", "Hiro", "Sora", "Kaito", "Riku", "Akira", "Taro", "Bren", "Aldric", "Cedric", "Tomas", "Marek", "Dain", "Orin", "Lucan", "Rolf", "Owen", "Finn", "Bram", "Garrick", "Ansel", "Hugo", "Elias", "Milo"]
const FEMALE_NAMES := ["Yui", "Aoi", "Hana", "Mei", "Sakura", "Rin", "Mio", "Emi", "Noa", "Yuna", "Lina", "Mara", "Elsie", "Tessa", "Anya", "Cora", "Mira", "Nell", "Rosa", "Wren", "Freya", "Ida", "June", "Selene", "Ivy", "Clara", "Nora", "Lily"]
const SKIN := [0xf2c9a0, 0xe8b98c, 0xd9a273, 0xc68a5e, 0xf5d5b5]
const HAIR := [0x2b1d1a, 0x3d2a1c, 0x1a1a1a, 0x5a3a22, 0x7a5a3a]
const SHIRTS_M := [0x4a6fa5, 0x3f7a5a, 0x8a5a3a, 0x6a5a8a, 0x9a8a4a, 0x5a6a7a, 0x7a3a3a]
const SHIRTS_F := [0xb55a7a, 0x7a8ab5, 0xd9a0a0, 0x6aa08a, 0xc9a05a, 0x9a6ab0, 0xd0d0e0]
const PANTS_M := [0x3a3a4a, 0x4a3a2a, 0x2f3a2f, 0x3a2f2f]
const PANTS_F := [0x6a4a5a, 0x4a5a6a, 0x7a6a4a, 0x5a4a6a]

const SLEEP_START := 20.5
const SLEEP_END := 6.5

class Person extends RefCounted:
	var id := 0
	var name := ""
	var gender := "m"
	var age := 20
	var job := "farmer"
	var house := 0
	var spouse := -1
	var parent := -1
	var children: Array = []
	var rig  # Human or Hero
	var pos := Vector3.ZERO
	var home := Vector3.ZERO
	var work := Vector3.ZERO
	var facing := 0.0
	var speed := 1.35
	var in_interior := false
	var busy := false
	var route: Array = []
	var route_i := 0
	var goal_key := ""

static func _pick(arr: Array, r: RandomNumberGenerator):
	return arr[r.randi() % arr.size()]

static func _pick_job_m(r: RandomNumberGenerator) -> String:
	var v := r.randf()
	if v < 0.3:
		return "farmer"
	if v < 0.5:
		return "builder"
	if v < 0.66:
		return "gardener"
	if v < 0.82:
		return "shop worker"
	return "blacksmith"

static func _pick_job_f(r: RandomNumberGenerator) -> String:
	var v := r.randf()
	if v < 0.62:
		return "homemaker"
	if v < 0.78:
		return "gardener"
	if v < 0.9:
		return "shop worker"
	return "seamstress"

static func build_people(v: Village, r: RandomNumberGenerator) -> Dictionary:
	var people: Array = []
	var used: Dictionary = {}

	var make := func(gender: String, age: int, house: int, job: String) -> Person:
		var female := gender == "f"
		var rig: Human = Human.new({
			"skin": _pick(SKIN, r),
			"hair": _pick(HAIR, r),
			"female": female,
			"shirt": _pick(SHIRTS_F if female else SHIRTS_M, r),
			"pants": _pick(PANTS_F if female else PANTS_M, r),
		})
		rig.set_scale(Player.scale_for_age(float(age)))
		v.group.add_child(rig.root)
		var h: Dictionary = v.houses[house]
		var p := Person.new()
		p.id = people.size()
		# name
		var list: Array = MALE_NAMES if gender == "m" else FEMALE_NAMES
		var nm := ""
		for _i in range(60):
			nm = _pick(list, r)
			if not used.has(nm):
				break
		used[nm] = true
		p.name = nm if not used.has("dup_" + nm) else ("%s%d" % [nm, people.size()])
		used["dup_" + nm] = true
		p.gender = gender
		p.age = age
		p.job = job
		p.house = house
		p.rig = rig
		p.pos = h["home"]
		p.home = h["home"]
		p.work = h["home"]
		p.facing = PI
		p.speed = 1.7 if age < 16 else 1.35
		rig.root.position = p.pos
		rig.root.rotation.y = p.facing
		people.append(p)
		return p

	# house 0: player family
	var father: Person = make.call("m", 34, 0, _pick_job_m(r))
	var mother: Person = make.call("f", 31, 0, "homemaker")
	father.spouse = mother.id
	mother.spouse = father.id

	for h in range(1, v.houses.size()):
		var roll := r.randf()
		var type := "couple" if roll < 0.42 else ("single" if roll < 0.78 else ("singleParent" if roll < 0.94 else "shared"))
		if type == "couple":
			var m_age := 23 + r.randi() % 30
			var f_age := 21 + r.randi() % 28
			var man: Person = make.call("m", m_age, h, _pick_job_m(r))
			var woman: Person = make.call("f", f_age, h, _pick_job_f(r))
			man.spouse = woman.id
			woman.spouse = man.id
			var max_kid: int = min(14, min(m_age, f_age) - 19)
			if max_kid >= 1:
				var roll2 := r.randf()
				var count := 0 if roll2 < 0.35 else (1 if roll2 < 0.95 else 2)
				for _k in range(count):
					var kid: Person = make.call("m" if r.randf() < 0.5 else "f", 1 + r.randi() % max_kid, h, "child")
					kid.parent = man.id
					man.children.append(kid.id)
					woman.children.append(kid.id)
		elif type == "single":
			var g := "m" if r.randf() < 0.6 else "f"
			make.call(g, 20 + r.randi() % 26, h, _pick_job_m(r) if g == "m" else _pick_job_f(r))
		elif type == "singleParent":
			var g2 := "m" if r.randf() < 0.5 else "f"
			var p_age := 25 + r.randi() % 22
			var par: Person = make.call(g2, p_age, h, _pick_job_m(r) if g2 == "m" else _pick_job_f(r))
			var max_kid2: int = min(12, p_age - 19)
			if max_kid2 >= 1:
				var count2 := 2 if r.randf() < 0.35 else 1
				for _k2 in range(count2):
					var kid2: Person = make.call("m" if r.randf() < 0.5 else "f", 1 + r.randi() % max_kid2, h, "child")
					kid2.parent = par.id
					par.children.append(kid2.id)
		else:
			var g3 := "m" if r.randf() < 0.5 else "f"
			make.call(g3, 20 + r.randi() % 20, h, _pick_job_m(r) if g3 == "m" else _pick_job_f(r))
			var g4 := "m" if r.randf() < 0.5 else "f"
			make.call(g4, 20 + r.randi() % 20, h, _pick_job_m(r) if g4 == "m" else _pick_job_f(r))

	# guards: 5-6 random adult men, never the father
	var men: Array = []
	for p in people:
		if p.gender == "m" and p.age >= 18 and p.id != father.id:
			men.append(p)
	# shuffle
	for i in range(men.size() - 1, 0, -1):
		var j := r.randi() % (i + 1)
		var tmp = men[i]
		men[i] = men[j]
		men[j] = tmp
	var guard_count := 5 if r.randf() < 0.5 else 6
	var guards := 0
	for m in men:
		if guards >= guard_count:
			break
		m.job = "guard"
		guards += 1

	# mayor
	var mayor_c: Array = []
	for p in people:
		if p.gender == "m" and p.age >= 28 and p.job != "guard" and p.id != father.id:
			mayor_c.append(p)
	if mayor_c.size() > 0:
		(mayor_c[r.randi() % mayor_c.size()] as Person).job = "mayor"

	# healer
	var heal_c: Array = []
	var heal_w: Array = []
	for p in people:
		if p.age >= 18 and p.id != father.id and p.id != mother.id and p.job != "guard" and p.job != "mayor":
			heal_c.append(p)
			if p.gender == "f":
				heal_w.append(p)
	var heal_pool: Array = heal_w if heal_w.size() > 0 else heal_c
	if heal_pool.size() > 0:
		(heal_pool[r.randi() % heal_pool.size()] as Person).job = "healer"

	# home spots spread in front of each house
	var by_house: Dictionary = {}
	for p in people:
		if not by_house.has(p.house):
			by_house[p.house] = []
		by_house[p.house].append(p)
	for h_idx in by_house:
		var hs: Dictionary = v.houses[h_idx]
		var members: Array = by_house[h_idx]
		for i in range(members.size()):
			var p: Person = members[i]
			var off: float = (i - (members.size() - 1) / 2.0) * 0.85
			p.home = Vector3(hs["home"].x + hs["tangent"].x * off, 0, hs["home"].z + hs["tangent"].z * off)
			p.pos = p.home
			p.work = p.home

	# work spots
	var counters: Dictionary = {}
	var next := func(k: String) -> int:
		counters[k] = int(counters.get(k, 0)) + 1
		return int(counters[k]) - 1
	for p in people:
		if p.age < 16 or p.job == "child":
			continue
		var base = null
		match p.job:
			"farmer":
				base = v.farms[next.call("farmer") % v.farms.size()]
			"builder":
				var n: int = next.call("builder")
				base = v.builder_spot + Vector3((n % 3) * 1.7 - 1.7, 0, floori(n / 3.0) * 1.6)
			"gardener":
				base = v.gardener_spots[next.call("gardener") % v.gardener_spots.size()]
			"shop worker":
				base = v.stalls[next.call("shop") % 2] + Vector3(0, 0, 1.75)
			"guard":
				base = v.gate_spots[next.call("guard") % v.gate_spots.size()]
			"healer":
				base = v.healer_spot
			"mayor":
				base = v.mayor_spot
			"blacksmith":
				base = Vector3(-4.6, 0, -6.6)
		if base != null:
			p.work = Vector3(base.x + (r.randf() - 0.5) * 0.7, 0, base.z + (r.randf() - 0.5) * 0.7)

	return {"people": people, "father": father, "mother": mother}

static func update_people(people: Array, v: Village, hour: float, dt: float, freeze: bool) -> void:
	var night: bool = hour >= SLEEP_START or hour < SLEEP_END
	for p in people:
		if p.busy:
			continue
		if p.in_interior:
			if night:
				continue
			p.in_interior = false
			p.rig.root.visible = true
			var door: Vector3 = v.houses[p.house]["door"]
			p.pos = Vector3(door.x, 0, door.z)
			p.goal_key = ""
		var has_work: bool = p.age >= 16 and p.job != "homemaker" and p.job != "child" and p.job != "seamstress"
		var at_work: bool = has_work and hour >= 7.0 and hour < 19.0
		var goal_key := "sleep" if night else ("work" if at_work else "home")
		if p.goal_key != goal_key:
			p.goal_key = goal_key
			var target: Vector3 = v.houses[p.house]["door"] if night else (p.work if at_work else p.home)
			p.route = v.route(p.pos, target)
			p.route_i = 0
		var moving := false
		if not freeze:
			var budget: float = p.speed * dt
			while budget > 1e-5 and p.route_i < p.route.size():
				var w: Vector3 = p.route[p.route_i]
				var dx: float = w.x - p.pos.x
				var dz: float = w.z - p.pos.z
				var d: float = sqrt(dx * dx + dz * dz)
				if d < 0.04:
					p.route_i += 1
					continue
				p.facing = atan2(dx, dz)
				moving = true
				if d <= budget:
					p.pos.x = w.x
					p.pos.z = w.z
					budget -= d
					p.route_i += 1
				else:
					p.pos.x += (dx / d) * budget
					p.pos.z += (dz / d) * budget
					budget = 0.0
			if p.route_i >= p.route.size() and night:
				p.in_interior = true
				p.rig.root.visible = false
				p.goal_key = ""
				p.route = []
				p.route_i = 0
				continue
		p.rig.root.position = Vector3(p.pos.x, 0, p.pos.z)
		p.rig.root.rotation.y = p.facing
		if freeze:
			p.rig.mode = "idle"
			p.rig.animate(dt, 0.0)
		else:
			p.rig.mode = "walk" if moving else "idle"
			p.rig.animate(dt, p.speed if moving else 0.0)
