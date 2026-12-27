class_name ArenaSim
extends RefCounted
## The rules of a match, with no graphics, input or networking. Only the server
## runs this. Players and bots can do nothing except call the "Requests" below.

const TICK := 1.0 / 60.0
const COUNTDOWN := 5.0
const GLOBAL_COOLDOWN := 1.2
const QUEUE_WINDOW := 0.4
const MELEE_RANGE := 4.0
const RUSH_SPEED := 30.0
const BACKPEDAL := 0.65
const JUMP_SPEED := 7.5
const GRAVITY := 20.0
const DAMAGE_SPREAD := 0.08
const STUN_MEMORY := 16.0
const STUN_FALLOFF: Array[float] = [1.0, 0.5, 0.25, 0.0]

enum Phase { COUNTDOWN, FIGHT, OVER }

var phase := Phase.COUNTDOWN
var phase_left := COUNTDOWN
var fight_time := 0.0
var winner_team := -1  # -1 while undecided, or a draw once the match is over
var units: Dictionary[int, ArenaUnit] = {}
var bots: Array[BotBrain] = []
## What happened since the last take_events(). "to" limits an event to one player.
var events: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()


func add_unit(id: int, unit_name: String, team: int, hero: HeroData) -> ArenaUnit:
	var unit := ArenaUnit.new(id, unit_name, team, hero)
	unit.position = ArenaMap.SPAWNS[team]
	unit.yaw = -PI / 2 if unit.position.x < 0 else PI / 2
	units[id] = unit
	return unit


func take_events() -> Array[Dictionary]:
	var taken := events
	events = []
	return taken


# --- Requests -----------------------------------------------------------------

func set_movement(id: int, move: Vector2, yaw: float) -> void:
	var unit: ArenaUnit = units.get(id)
	if unit == null or not move.is_finite() or not is_finite(yaw):
		return
	unit.move = move.limit_length(1.0)
	if unit.is_alive() and not unit.is_stunned():
		unit.yaw = wrapf(yaw, -PI, PI)


func jump(id: int) -> void:
	var unit: ArenaUnit = units.get(id)
	if unit != null:
		unit.wants_jump = true


func set_target(id: int, target_id: int, attack := false) -> void:
	var unit: ArenaUnit = units.get(id)
	if unit == null or (target_id != 0 and not units.has(target_id)):
		return
	if unit.target_id != target_id:
		unit.auto_attack = false
	unit.target_id = target_id
	if attack and _enemy_target(unit) != null:
		unit.auto_attack = true


func use_ability(id: int, index: int) -> void:
	var unit: ArenaUnit = units.get(id)
	if unit == null or index < 0 or index >= unit.hero.abilities.size():
		return
	var ability := unit.hero.abilities[index]
	var wait := unit.cooldowns[index]
	if ability.on_global_cooldown:
		wait = maxf(wait, unit.global_cooldown)
	if unit.is_casting():
		wait = maxf(wait, unit.cast_left)
	# A press that is slightly early waits its turn instead of being lost.
	if wait > 0.0 and wait <= QUEUE_WINDOW:
		unit.queued_ability = index
		unit.queue_left = QUEUE_WINDOW + TICK
		return
	_try_ability(unit, index)


## Why the ability can't be used now, or "" if it can.
func why_not(unit: ArenaUnit, index: int) -> String:
	var ability := unit.hero.abilities[index]
	if phase != Phase.FIGHT:
		return "The match has not started" if phase == Phase.COUNTDOWN else "The match is over"
	if not unit.is_alive():
		return "You are dead"
	if unit.is_stunned() and not ability.usable_while_stunned:
		return "You are stunned"
	if unit.cooldowns[index] > 0.0:
		return "Not ready yet"
	if ability.on_global_cooldown and unit.global_cooldown > 0.0:
		return "Not ready yet"
	if unit.is_casting() or unit.rush_ability >= 0:
		return "You are busy"
	if unit.grit < ability.grit_cost:
		return "Not enough Grit"
	if ability.cast_time > 0.0:
		if unit.cast_lock > 0.0:
			return "You were interrupted"
		if unit.move != Vector2.ZERO or unit.position.y > 0.0:
			return "You must stand still"
	if ability.needs_target:
		return _why_not_target(unit, _enemy_target(unit), ability)
	return ""


# --- Time ---------------------------------------------------------------------

func step() -> void:
	match phase:
		Phase.COUNTDOWN:
			phase_left -= TICK
			if phase_left <= 0.0:
				phase = Phase.FIGHT
				events.append({"type": "fight"})
		Phase.FIGHT:
			fight_time += TICK
	for bot in bots:
		bot.think(self)
	for unit: ArenaUnit in units.values():
		_tick_timers(unit)
		_tick_movement(unit)
		if phase == Phase.FIGHT and unit.is_alive():
			_tick_actions(unit)
	if phase == Phase.FIGHT:
		_check_winner()


func _tick_timers(unit: ArenaUnit) -> void:
	for i in unit.cooldowns.size():
		unit.cooldowns[i] = maxf(unit.cooldowns[i] - TICK, 0.0)
	unit.global_cooldown = maxf(unit.global_cooldown - TICK, 0.0)
	unit.swing_left = maxf(unit.swing_left - TICK, 0.0)
	unit.cast_lock = maxf(unit.cast_lock - TICK, 0.0)
	unit.stun_left = maxf(unit.stun_left - TICK, 0.0)
	unit.slow_left = maxf(unit.slow_left - TICK, 0.0)
	unit.stun_memory = maxf(unit.stun_memory - TICK, 0.0)
	if unit.stun_memory == 0.0:
		unit.stuns_taken = 0
	unit.queue_left -= TICK
	if unit.queue_left <= 0.0:
		unit.queued_ability = -1


func _tick_movement(unit: ArenaUnit) -> void:
	var before := unit.position
	if unit.rush_ability >= 0:
		_tick_rush(unit)
	elif unit.is_alive() and phase != Phase.COUNTDOWN:
		if not unit.is_stunned():
			var speed := unit.hero.run_speed
			if unit.move.y < 0.0:
				speed *= BACKPEDAL
			if unit.slow_left > 0.0:
				speed *= 1.0 - unit.slow_percent / 100.0
			var direction := Vector3(unit.move.x, 0, -unit.move.y).rotated(Vector3.UP, unit.yaw)
			unit.position += direction * speed * TICK
			if unit.wants_jump and unit.position.y <= 0.0:
				unit.fall_speed = -JUMP_SPEED
			if unit.is_casting() and (unit.move != Vector2.ZERO or unit.wants_jump):
				_stop_cast(unit)
	unit.wants_jump = false
	unit.position.y -= unit.fall_speed * TICK
	if unit.position.y <= 0.0:
		unit.position.y = 0.0
		unit.fall_speed = 0.0
	else:
		unit.fall_speed += GRAVITY * TICK
	unit.position = ArenaMap.resolve(unit.position)
	unit.velocity = (unit.position - before) / TICK


func _tick_rush(unit: ArenaUnit) -> void:
	var target: ArenaUnit = units.get(unit.rush_target)
	unit.rush_left -= TICK
	if target == null or not target.is_alive() or unit.is_stunned() or unit.rush_left <= 0.0:
		unit.rush_ability = -1
		return
	var to := target.position - unit.position
	to.y = 0
	unit.yaw = atan2(-to.x, -to.z)
	unit.position += to.normalized() * minf(RUSH_SPEED * TICK, maxf(to.length() - 1.6, 0.0))
	if to.length() <= 2.2:
		var ability := unit.hero.abilities[unit.rush_ability]
		unit.rush_ability = -1
		_apply(unit, target, ability)


func _tick_actions(unit: ArenaUnit) -> void:
	if unit.is_casting():
		unit.cast_left -= TICK
		if unit.cast_left <= 0.0:
			_finish_cast(unit)
	if unit.queued_ability >= 0 and why_not(unit, unit.queued_ability) != "Not ready yet" \
			and not unit.is_casting():
		var index := unit.queued_ability
		unit.queued_ability = -1
		_try_ability(unit, index)

	var target := _enemy_target(unit)
	if target == null:
		unit.auto_attack = false
	elif unit.auto_attack and unit.swing_left == 0.0 and not unit.is_stunned() \
			and not unit.is_casting() and unit.rush_ability < 0 \
			and unit.distance_to(target) <= MELEE_RANGE and unit.is_facing(target) \
			and ArenaMap.can_see(unit.position, target.position):
		unit.swing_left = unit.hero.swing_seconds
		unit.grit = mini(unit.grit + unit.hero.swing_grit, unit.hero.max_grit)
		events.append({"type": "swing", "unit": unit.id})
		_damage(unit, target, unit.hero.swing_damage, "")


func _check_winner() -> void:
	var standing: Dictionary[int, bool] = {}
	for unit: ArenaUnit in units.values():
		if unit.is_alive():
			standing[unit.team] = true
	if standing.size() > 1:
		return
	phase = Phase.OVER
	winner_team = standing.keys()[0] if standing.size() == 1 else -1
	for unit: ArenaUnit in units.values():
		unit.auto_attack = false
		_stop_cast(unit)
	events.append({"type": "over", "team": winner_team})


# --- Abilities ----------------------------------------------------------------

func _enemy_target(unit: ArenaUnit) -> ArenaUnit:
	var target: ArenaUnit = units.get(unit.target_id)
	if target == null or target.team == unit.team or not target.is_alive():
		return null
	return target


func _why_not_target(unit: ArenaUnit, target: ArenaUnit, ability: AbilityData) -> String:
	if target == null:
		return "You have no target"
	var distance := unit.distance_to(target)
	if distance > ability.max_range:
		return "Out of range"
	if distance < ability.min_range:
		return "Too close"
	if not ArenaMap.can_see(unit.position, target.position):
		return "Target is behind a pillar"
	if not unit.is_facing(target):
		return "You are facing the wrong way"
	return ""


func _try_ability(unit: ArenaUnit, index: int) -> void:
	var problem := why_not(unit, index)
	if problem != "":
		events.append({"type": "error", "to": unit.id, "text": problem})
		return
	var ability := unit.hero.abilities[index]
	if ability.on_global_cooldown:
		unit.global_cooldown = GLOBAL_COOLDOWN
	if ability.needs_target:
		unit.auto_attack = true
	if ability.cast_time > 0.0:
		unit.cast_ability = index
		unit.cast_left = ability.cast_time
		unit.cast_target = unit.target_id
		return
	_pay(unit, index)
	if ability.rush:
		unit.rush_ability = index
		unit.rush_target = unit.target_id
		unit.rush_left = 1.5
		events.append({"type": "ability", "unit": unit.id, "name": ability.display_name})
	else:
		events.append({"type": "ability", "unit": unit.id, "name": ability.display_name})
		_apply(unit, _enemy_target(unit) if ability.needs_target else null, ability)


func _finish_cast(unit: ArenaUnit) -> void:
	var index := unit.cast_ability
	var ability := unit.hero.abilities[index]
	unit.cast_ability = -1
	var target: ArenaUnit = null
	if ability.needs_target:
		target = units.get(unit.cast_target)
		if target != null and not target.is_alive():
			target = null
		var problem := _why_not_target(unit, target, ability)
		if problem != "":
			events.append({"type": "error", "to": unit.id, "text": problem})
			return
	_pay(unit, index)
	events.append({"type": "ability", "unit": unit.id, "name": ability.display_name})
	_apply(unit, target, ability)


func _pay(unit: ArenaUnit, index: int) -> void:
	var ability := unit.hero.abilities[index]
	unit.cooldowns[index] = ability.cooldown
	unit.grit -= ability.grit_cost


func _apply(unit: ArenaUnit, target: ArenaUnit, ability: AbilityData) -> void:
	if ability.removes_stuns_and_slows:
		unit.stun_left = 0.0
		unit.slow_left = 0.0
	if ability.grit_gain > 0:
		unit.grit = mini(unit.grit + ability.grit_gain, unit.hero.max_grit)
	if ability.heal > 0:
		var healed := mini(ability.heal, unit.hero.max_health - unit.health)
		unit.health += healed
		events.append({"type": "heal", "unit": unit.id, "amount": healed})
	if target == null:
		return
	if ability.interrupt_seconds > 0.0 and target.is_casting():
		_stop_cast(target)
		target.cast_lock = ability.interrupt_seconds
		events.append({"type": "interrupt", "unit": target.id})
	if ability.slow_seconds > 0.0:
		target.slow_left = ability.slow_seconds
		target.slow_total = ability.slow_seconds
		target.slow_percent = ability.slow_percent
	if ability.stun_seconds > 0.0:
		_stun(target, ability.stun_seconds)
	if ability.damage > 0:
		_damage(unit, target, ability.damage, ability.display_name)


func _stun(target: ArenaUnit, seconds: float) -> void:
	var duration := seconds * STUN_FALLOFF[mini(target.stuns_taken, STUN_FALLOFF.size() - 1)]
	if duration == 0.0:
		events.append({"type": "immune", "unit": target.id})
		return
	target.stuns_taken += 1
	target.stun_memory = STUN_MEMORY
	if duration > target.stun_left:
		target.stun_left = duration
		target.stun_total = duration
	_stop_cast(target)


func _damage(source: ArenaUnit, target: ArenaUnit, base: int, ability_name: String) -> void:
	var amount := roundi(base * rng.randf_range(1.0 - DAMAGE_SPREAD, 1.0 + DAMAGE_SPREAD))
	target.health = maxi(target.health - amount, 0)
	events.append({
		"type": "damage", "unit": target.id, "source": source.id,
		"amount": amount, "name": ability_name,
	})
	if not target.is_alive():
		_stop_cast(target)
		target.rush_ability = -1
		target.move = Vector2.ZERO
		events.append({"type": "death", "unit": target.id})


func _stop_cast(unit: ArenaUnit) -> void:
	unit.cast_ability = -1
	unit.cast_left = 0.0


# --- What players are told ----------------------------------------------------

## The match as one player may see it. Cooldowns are only sent to their owner.
func snapshot_for(viewer_id: int) -> Dictionary:
	var list: Array[Dictionary] = []
	for unit: ArenaUnit in units.values():
		var cast := {}
		if unit.is_casting():
			var ability := unit.hero.abilities[unit.cast_ability]
			cast = {"name": ability.display_name, "left": unit.cast_left, "total": ability.cast_time}
		var info := {
			"id": unit.id, "name": unit.name, "team": unit.team,
			"position": unit.position, "yaw": unit.yaw, "velocity": unit.velocity,
			"health": unit.health, "max_health": unit.hero.max_health,
			"grit": unit.grit, "max_grit": unit.hero.max_grit,
			"target": unit.target_id, "cast": cast, "lock": unit.cast_lock,
			"stun": unit.stun_left, "stun_total": unit.stun_total,
			"slow": unit.slow_left, "slow_total": unit.slow_total,
		}
		if unit.id == viewer_id:
			info["cooldowns"] = unit.cooldowns.duplicate()
			info["global_cooldown"] = unit.global_cooldown
			info["auto_attack"] = unit.auto_attack
		list.append(info)
	return {
		"phase": phase, "phase_left": phase_left, "fight_time": fight_time,
		"winner": winner_team, "units": list,
	}
