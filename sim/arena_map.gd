class_name ArenaMap
extends RefCounted
## The shape of the arena as the match rules see it: a round floor with round
## pillars. The visible arena is built from these same numbers.

const RADIUS := 23.0
const PILLAR_RADIUS := 1.9
const PILLARS: Array[Vector3] = [
	Vector3(-7.5, 0, -7), Vector3(7.5, 0, -7), Vector3(-7.5, 0, 7), Vector3(7.5, 0, 7),
]
const SPAWNS: Array[Vector3] = [Vector3(-18, 0, 0), Vector3(18, 0, 0)]
const BODY_RADIUS := 0.5


## Pushes a position out of pillars and back inside the outer wall.
static func resolve(pos: Vector3) -> Vector3:
	var flat := Vector3(pos.x, 0, pos.z)
	for pillar in PILLARS:
		var away := flat - pillar
		var gap := PILLAR_RADIUS + BODY_RADIUS
		if away.length() < gap:
			flat = pillar + (away.normalized() if away.length() > 0.001 else Vector3.RIGHT) * gap
	flat = flat.limit_length(RADIUS - BODY_RADIUS)
	return Vector3(flat.x, pos.y, flat.z)


## The first pillar that a straight line touches, or -1.
static func blocking_pillar(from: Vector3, to: Vector3, margin := 0.0) -> int:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var best := -1
	var best_distance := INF
	for i in PILLARS.size():
		var center := Vector2(PILLARS[i].x, PILLARS[i].z)
		var nearest := Geometry2D.get_closest_point_to_segment(center, a, b)
		if nearest.distance_to(center) < PILLAR_RADIUS + margin and a.distance_to(center) < best_distance:
			best = i
			best_distance = a.distance_to(center)
	return best


static func can_see(from: Vector3, to: Vector3) -> bool:
	return blocking_pillar(from, to) == -1
