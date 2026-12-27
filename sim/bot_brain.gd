class_name BotBrain
extends RefCounted
## The computer opponent. It plays through the same requests as a person, and
## picks abilities by what they do, so changed numbers or new classes still work.

enum Level { EASY, NORMAL, HARD }

const TURN_SPEED := 7.0

var unit_id := 0
var reaction := 0.5       # seconds before it notices something
var interrupt_chance := 0.7
var idle_chance := 0.1    # how often it wastes a chance to act
var saves_stun := true    # keeps its stun for healing safely

var _think_left := 0.0
var _seen_cast := false
var _cast_seen_for := 0.0
var _will_interrupt := false
var _interrupt_at := 0.0
var _stunned_for := 0.0
var _retreat_left := 0.0
var _retreat_rest := 0.0
var _strafe := 1.0
var _strafe_left := 0.0


func _init(id: int, level: Level) -> void:
	unit_id = id
	match level:
		Level.EASY:
			reaction = 0.9
			interrupt_chance = 0.3
			idle_chance = 0.5
			saves_stun = false
		Level.HARD:
			reaction = 0.25
			interrupt_chance = 0.95
			idle_chance = 0.0


func think(sim: ArenaSim) -> void:
	var me: ArenaUnit = sim.units[unit_id]
	var enemy := _nearest_enemy(sim, me)
	if enemy == null or not me.is_alive() or sim.phase != ArenaSim.Phase.FIGHT:
		sim.set_movement(unit_id, Vector2.ZERO, me.yaw)
		return
	if me.target_id != enemy.id or not me.auto_attack:
		sim.set_target(unit_id, enemy.id, true)

	_watch_enemy_cast(sim, me, enemy)
	_escape_stun(sim, me)
	if me.is_stunned():
		return

	_retreat_left -= ArenaSim.TICK
	_retreat_rest -= ArenaSim.TICK
	if not me.is_casting():
		_think_left -= ArenaSim.TICK
		if _think_left <= 0.0:
			_think_left = reaction * sim.rng.randf_range(0.5, 1.0)
			if sim.rng.randf() >= idle_chance:
				_choose_ability(sim, me, enemy)
	_move(sim, me, enemy)


func _choose_ability(sim: ArenaSim, me: ArenaUnit, enemy: ArenaUnit) -> void:
	var heal := _find(me, func(a: AbilityData) -> bool: return a.heal > 0)
	var stun := _find(me, func(a: AbilityData) -> bool: return a.stun_seconds > 0 and not a.rush)
	var slow := _find(me, func(a: AbilityData) -> bool: return a.slow_percent > 0)
	var rush := _find(me, func(a: AbilityData) -> bool: return a.rush)
	var hit := _find(me, func(a: AbilityData) -> bool:
		return a.damage > 0 and a.stun_seconds == 0 and a.slow_percent == 0 and a.interrupt_seconds == 0)
	var health := float(me.health) / me.hero.max_health
	var can_heal := heal >= 0 and me.cooldowns[heal] == 0.0 and me.cast_lock == 0.0 \
			and me.grit >= me.hero.abilities[heal].grit_cost

	if health < 0.55 and can_heal:
		var safe := enemy.stun_left > 1.0 or me.distance_to(enemy) > 7.0 \
				or not ArenaMap.can_see(me.position, enemy.position)
		if safe:
			sim.set_movement(unit_id, Vector2.ZERO, me.yaw)
			if _use(sim, me, heal):
				_retreat_left = 0.0
				return
		if enemy.stuns_taken < 2 and _use(sim, me, stun):
			return
		if enemy.slow_left <= 0.0 and _use(sim, me, slow):
			return
		if enemy.slow_left > 1.5 and _retreat_rest <= 0.0:
			_retreat_left = 4.0
			_retreat_rest = 14.0
	if _retreat_left > 0.0:
		return
	if _use(sim, me, rush):
		return
	var finishing := float(enemy.health) / enemy.hero.max_health < 0.35
	if (finishing or not saves_stun) and enemy.stun_left <= 0.0 and enemy.stuns_taken < 2 \
			and _use(sim, me, stun):
		return
	if enemy.slow_left <= 0.5 and me.distance_to(enemy) > 2.5 and _use(sim, me, slow):
		return
	_use(sim, me, hit)


func _watch_enemy_cast(sim: ArenaSim, me: ArenaUnit, enemy: ArenaUnit) -> void:
	if not enemy.is_casting():
		_seen_cast = false
		return
	if not _seen_cast:
		_seen_cast = true
		_cast_seen_for = 0.0
		_will_interrupt = sim.rng.randf() < interrupt_chance
		_interrupt_at = reaction + sim.rng.randf_range(0.0, 0.7)
	_cast_seen_for += ArenaSim.TICK
	if _will_interrupt and _cast_seen_for >= _interrupt_at:
		var interrupt := _find(me, func(a: AbilityData) -> bool: return a.interrupt_seconds > 0)
		if _use(sim, me, interrupt):
			_will_interrupt = false


func _escape_stun(sim: ArenaSim, me: ArenaUnit) -> void:
	if not me.is_stunned():
		_stunned_for = 0.0
		return
	_stunned_for += ArenaSim.TICK
	if _stunned_for > reaction and me.stun_left > 1.5 and me.health < me.hero.max_health * 0.5:
		_use(sim, me, _find(me, func(a: AbilityData) -> bool: return a.removes_stuns_and_slows))


func _move(sim: ArenaSim, me: ArenaUnit, enemy: ArenaUnit) -> void:
	if me.is_casting():
		sim.set_movement(unit_id, Vector2.ZERO, me.yaw)
		return
	if _retreat_left > 0.0:
		var hide := _hiding_place(me, enemy)
		var path := _way_to(me.position, hide)
		if path.length() > 0.4:
			_go(sim, me, path, path)
		else:
			_go(sim, me, Vector3.ZERO, enemy.position - me.position)
		return
	var to_enemy := enemy.position - me.position
	to_enemy.y = 0
	if to_enemy.length() > 2.6 or not ArenaMap.can_see(me.position, enemy.position):
		_go(sim, me, _way_to(me.position, enemy.position), to_enemy)
		return
	# Close enough: circle around instead of standing still.
	_strafe_left -= ArenaSim.TICK
	if _strafe_left <= 0.0:
		_strafe_left = sim.rng.randf_range(0.6, 1.8)
		_strafe = [-1.0, 0.0, 1.0][sim.rng.randi_range(0, 2)]
	_go(sim, me, to_enemy.cross(Vector3.UP).normalized() * _strafe * 0.6, to_enemy)


func _go(sim: ArenaSim, me: ArenaUnit, direction: Vector3, look: Vector3) -> void:
	var yaw := me.yaw
	if Vector2(look.x, look.z).length() > 0.05:
		yaw = rotate_toward(yaw, atan2(-look.x, -look.z), TURN_SPEED * ArenaSim.TICK)
	var local := direction.limit_length(1.0).rotated(Vector3.UP, -yaw)
	sim.set_movement(unit_id, Vector2(local.x, -local.z), yaw)


## Direction to walk, going around a pillar that is in the way.
func _way_to(from: Vector3, goal: Vector3) -> Vector3:
	var direct := goal - from
	direct.y = 0
	var pillar := ArenaMap.blocking_pillar(from, goal, ArenaMap.BODY_RADIUS)
	if pillar < 0:
		return direct
	var center := ArenaMap.PILLARS[pillar]
	var side := direct.normalized().cross(Vector3.UP)
	if side.dot(from - center) < 0.0:
		side = -side
	var corner := center + side * (ArenaMap.PILLAR_RADIUS + ArenaMap.BODY_RADIUS + 0.7)
	var around := corner - from
	around.y = 0
	return around if around.length() > 0.5 else direct


func _hiding_place(me: ArenaUnit, enemy: ArenaUnit) -> Vector3:
	var best := me.position
	var best_distance := INF
	for pillar in ArenaMap.PILLARS:
		var away := pillar - enemy.position
		away.y = 0
		var spot := pillar + away.normalized() * (ArenaMap.PILLAR_RADIUS + 1.2)
		if spot.distance_to(me.position) < best_distance:
			best = spot
			best_distance = spot.distance_to(me.position)
	return best


func _use(sim: ArenaSim, me: ArenaUnit, index: int) -> bool:
	if index < 0 or sim.why_not(me, index) != "":
		return false
	sim.use_ability(unit_id, index)
	return true


func _find(me: ArenaUnit, wanted: Callable) -> int:
	return me.hero.abilities.find_custom(wanted)


func _nearest_enemy(sim: ArenaSim, me: ArenaUnit) -> ArenaUnit:
	var best: ArenaUnit = null
	for unit: ArenaUnit in sim.units.values():
		if unit.team != me.team and unit.is_alive() \
				and (best == null or me.distance_to(unit) < me.distance_to(best)):
			best = unit
	return best
