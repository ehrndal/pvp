class_name ArenaUnit
extends RefCounted
## Everything the match knows about one fighter.

var id := 0
var name := ""
var team := 0
var hero: HeroData

var position := Vector3.ZERO
var yaw := 0.0
var fall_speed := 0.0
var velocity := Vector3.ZERO

var health := 0
var grit := 0
var target_id := 0

# What the player or bot is asking for.
var move := Vector2.ZERO  # x is right, y is forward
var wants_jump := false
var auto_attack := false
var queued_ability := -1
var queue_left := 0.0

var cooldowns: Array[float] = []
var global_cooldown := 0.0
var swing_left := 0.0

var cast_ability := -1
var cast_left := 0.0
var cast_target := 0
var cast_lock := 0.0

var rush_ability := -1
var rush_left := 0.0
var rush_target := 0

var stun_left := 0.0
var stun_total := 0.0
var slow_left := 0.0
var slow_total := 0.0
var slow_percent := 0

# Repeated stuns get shorter: full, half, quarter, then immune.
var stuns_taken := 0
var stun_memory := 0.0


func _init(p_id: int, p_name: String, p_team: int, p_hero: HeroData) -> void:
	id = p_id
	name = p_name
	team = p_team
	hero = p_hero
	health = hero.max_health
	cooldowns.resize(hero.abilities.size())
	cooldowns.fill(0.0)


func is_alive() -> bool:
	return health > 0


func is_stunned() -> bool:
	return stun_left > 0.0


func is_casting() -> bool:
	return cast_ability >= 0


func forward() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, yaw)


func distance_to(other: ArenaUnit) -> float:
	return Vector2(position.x - other.position.x, position.z - other.position.z).length()


func is_facing(other: ArenaUnit) -> bool:
	var to := other.position - position
	to.y = 0
	return to.length() < 1.0 or forward().dot(to.normalized()) > 0.0
