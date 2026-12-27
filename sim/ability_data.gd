class_name AbilityData
extends Resource
## One ability. Every ability is a file in data/abilities: open it in Godot and
## change the numbers in the Inspector. A value of 0 means "does not do this".

@export var display_name := "Ability"
@export var color := Color.WHITE

@export_group("Using it")
@export var needs_target := true
## Metres. Melee is about 4.
@export var min_range := 0.0
@export var max_range := 4.0
@export var cooldown := 0.0
@export var grit_cost := 0
## Seconds standing still. 0 is instant.
@export var cast_time := 0.0
## Shares the short pause that follows most abilities.
@export var on_global_cooldown := true
@export var usable_while_stunned := false

@export_group("What it does")
@export var damage := 0
@export var heal := 0
@export var grit_gain := 0
@export var stun_seconds := 0.0
@export_range(0, 90) var slow_percent := 0
@export var slow_seconds := 0.0
## Stops a cast and blocks casting for this many seconds.
@export var interrupt_seconds := 0.0
## Run to the target very fast; the effects land on arrival.
@export var rush := false
@export var removes_stuns_and_slows := false


## Tooltip text, written from the numbers so that it is never out of date.
func describe() -> String:
	var effects: PackedStringArray = []
	if rush:
		effects.append("Rush to your enemy.")
	if damage > 0:
		effects.append("Deals about %d damage." % damage)
	if heal > 0:
		effects.append("Restores %d health." % heal)
	if stun_seconds > 0:
		effects.append("Stuns for %s sec." % _num(stun_seconds))
	if slow_percent > 0:
		effects.append("Slows by %d%% for %s sec." % [slow_percent, _num(slow_seconds)])
	if interrupt_seconds > 0:
		effects.append("Interrupts a cast and blocks casting for %s sec." % _num(interrupt_seconds))
	if removes_stuns_and_slows:
		effects.append("Removes stuns and slows.")
	if grit_gain > 0:
		effects.append("Gives %d Grit." % grit_gain)

	var facts: PackedStringArray = []
	if grit_cost > 0:
		facts.append("%d Grit" % grit_cost)
	facts.append("%s sec cast" % _num(cast_time) if cast_time > 0 else "Instant")
	if cooldown > 0:
		facts.append("%s sec cooldown" % _num(cooldown))
	if needs_target:
		if min_range > 0:
			facts.append("%s-%s m" % [_num(min_range), _num(max_range)])
		else:
			facts.append("%s m" % _num(max_range))
	return "%s\n%s\n%s" % [display_name, "  |  ".join(facts), " ".join(effects)]


static func _num(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")
