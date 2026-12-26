class_name VillageLayout
extends RefCounted
# The shared village plan: one place for the numbers that Terrain and Village both need.
# Local coordinates: origin = village center (the player spawn point), x = east, z = south.
# Units are metres.
# Terrain uses this for the flat village ground, the dirt roads and the clearing.
# Village uses it to place the houses, stalls, fences and props.

const FLAT_RADIUS := 34.0		# village ground is level inside this radius
const FLAT_BLEND := 14.0		# ... then blends gently back into the hills
const CLEAR_RADIUS := 42.0		# no trees or rocks inside this radius
const PLAZA_CENTER := Vector2(0.0, 0.0)
const PLAZA_RADIUS := 7.0
const DIRT_COLOR := Color(0.57, 0.44, 0.30)
const PLAZA_COLOR := Color(0.61, 0.50, 0.36)

# Dirt roads and paths: [ax, az, bx, bz, half_width].
const ROADS := [
	[0.0, 6.0, 0.0, 36.0, 2.0],			# south road out of the village
	[-30.0, 0.0, -6.5, 0.0, 1.8],		# west road
	[6.5, 0.0, 24.0, 2.5, 1.8],			# east road
	[0.0, -6.0, -2.0, -30.0, 1.8],		# north road
	[-6.5, -1.5, -13.5, -8.2, 1.2],		# path to house_1
	[-6.8, 2.2, -13.6, 6.7, 1.2],		# path to house_2
	[6.2, -4.6, 12.8, -10.4, 1.2],		# path to house_3
	[7.0, 3.2, 15.0, 8.0, 1.2],			# path to the inn (house_4)
	[-1.9, -16.5, -6.0, -17.2, 1.2],	# path to house_5
	[-1.2, 10.5, -9.5, 12.4, 1.3],		# path to the blacksmith
	[0.0, 18.0, 5.2, 22.0, 1.5],		# path to the farm gate
]

# Dirt strength 0..1 at a local village point (plaza and roads with soft edges).
static func dirt_strength(local: Vector2) -> float:
	var best := 0.0
	var dp := PLAZA_CENTER.distance_to(local)
	if dp <= PLAZA_RADIUS + 1.0:
		best = 1.0 - smoothstep(PLAZA_RADIUS - 0.6, PLAZA_RADIUS + 1.0, dp)
	for r in ROADS:
		var a := Vector2(r[0], r[1])
		var b := Vector2(r[2], r[3])
		var hw: float = r[4]
		var d := _seg_dist(local, a, b)
		if d <= hw + 0.9:
			best = maxf(best, 1.0 - smoothstep(hw - 0.3, hw + 0.9, d))
	return best

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)
