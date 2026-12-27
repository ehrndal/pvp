extends SceneTree
## Checks the match rules without opening a window:
##   godot --headless --path . -s tests/run_tests.gd
## Add "-- rules", "-- bots" or "-- network" to run only that part.

const HERO: HeroData = preload("res://data/heroes/vanguard.tres")

enum { STRIKE, SLOW, RUSH, INTERRUPT, STUN, HEAL, FREE }

var failures := 0


func _initialize() -> void:
	var parts := OS.get_cmdline_user_args()
	if parts.is_empty():
		parts = ["rules", "bots", "network"]
	if "rules" in parts:
		test_countdown_blocks_everything()
		test_melee_needs_range_and_facing()
		test_rush_closes_gap_and_stuns()
		test_pillar_blocks_sight()
		test_pillars_are_solid()
		test_cast_heals_and_moving_cancels()
		test_interrupt_locks_casting()
		test_stuns_get_shorter()
		test_break_free()
		test_early_press_is_queued()
		test_private_information()
	if "bots" in parts:
		test_bots_finish_matches()
	if "network" in parts:
		await test_over_network()
	print("ALL PASSED" if failures == 0 else "%d FAILED" % failures)
	quit(mini(failures, 1))


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print(("  ok    " if ok else "  FAIL  ") + what)


## Two fighters facing each other in the open, with the fight under way.
func duel(gap := 3.0) -> ArenaSim:
	var sim := ArenaSim.new()
	sim.rng.seed = 1
	var a := sim.add_unit(1, "A", 0, HERO)
	var b := sim.add_unit(2, "B", 1, HERO)
	a.position = Vector3(-gap / 2, 0, 0)
	b.position = Vector3(gap / 2, 0, 0)
	a.target_id = 2
	b.target_id = 1
	sim.phase = ArenaSim.Phase.FIGHT
	return sim


func run(sim: ArenaSim, seconds: float) -> void:
	for i in roundi(seconds / ArenaSim.TICK):
		sim.step()


func test_countdown_blocks_everything() -> void:
	var sim := duel()
	sim.phase = ArenaSim.Phase.COUNTDOWN
	var start := sim.units[1].position
	sim.set_movement(1, Vector2.UP * -1, 0.0)
	sim.use_ability(1, STRIKE)
	run(sim, 1.0)
	check(sim.units[1].position == start and sim.units[2].health == HERO.max_health, "countdown blocks moving and attacking")
	run(sim, ArenaSim.COUNTDOWN)
	check(sim.phase == ArenaSim.Phase.FIGHT, "countdown ends")


func test_melee_needs_range_and_facing() -> void:
	var sim := duel(10.0)
	sim.units[1].grit = 100
	check(sim.why_not(sim.units[1], STRIKE) == "Out of range", "strike needs range")
	sim = duel()
	check(sim.why_not(sim.units[1], STRIKE) == "Not enough Grit", "strike needs grit")
	sim.units[1].grit = 100
	sim.units[1].yaw += PI
	check(sim.why_not(sim.units[1], STRIKE) == "You are facing the wrong way", "strike needs facing")
	sim.units[1].yaw += PI
	sim.use_ability(1, STRIKE)
	check(sim.units[2].health < HERO.max_health and sim.units[1].grit == 70, "strike hits and costs grit")


func test_rush_closes_gap_and_stuns() -> void:
	var sim := duel(14.0)
	sim.use_ability(1, RUSH)
	run(sim, 0.6)
	check(sim.units[1].distance_to(sim.units[2]) < ArenaSim.MELEE_RANGE and sim.units[2].is_stunned(), "rush arrives and stuns")


func test_pillar_blocks_sight() -> void:
	var sim := duel()
	var pillar := ArenaMap.PILLARS[0]
	sim.units[1].position = pillar + Vector3(-6, 0, 0)
	sim.units[2].position = pillar + Vector3(6, 0, 0)
	check(sim.why_not(sim.units[1], RUSH) == "Target is behind a pillar", "pillar blocks sight")


func test_pillars_are_solid() -> void:
	var sim := duel()
	var unit := sim.units[1]
	unit.position = ArenaMap.PILLARS[0] + Vector3(-6, 0, 0)
	sim.set_movement(1, Vector2(0, 1), -PI / 2)
	var closest := INF
	for i in 300:
		sim.step()
		closest = minf(closest, unit.position.distance_to(ArenaMap.PILLARS[0]))
	check(closest >= ArenaMap.PILLAR_RADIUS + ArenaMap.BODY_RADIUS - 0.01, "pillars are solid")
	run(sim, 10.0)
	check(unit.position.length() <= ArenaMap.RADIUS, "outer wall is solid")


func test_cast_heals_and_moving_cancels() -> void:
	var sim := duel(12.0)
	sim.units[1].health = 500
	sim.use_ability(1, HEAL)
	run(sim, 1.0)
	sim.set_movement(1, Vector2(1, 0), -PI / 2)
	run(sim, 1.5)
	check(sim.units[1].health == 500 and not sim.units[1].is_casting(), "moving cancels the heal")
	sim.set_movement(1, Vector2.ZERO, -PI / 2)
	sim.use_ability(1, HEAL)
	run(sim, 2.1)
	check(sim.units[1].health == 500 + HERO.abilities[HEAL].heal, "standing still finishes the heal")


func test_interrupt_locks_casting() -> void:
	var sim := duel()
	sim.units[1].health = 500
	sim.use_ability(1, HEAL)
	run(sim, 0.5)
	sim.use_ability(2, INTERRUPT)
	check(not sim.units[1].is_casting(), "interrupt stops the cast")
	run(sim, 1.5)
	check(sim.why_not(sim.units[1], HEAL) == "You were interrupted", "interrupt blocks casting")
	run(sim, 3.0)
	check(sim.why_not(sim.units[1], HEAL) == "", "casting comes back")


func test_stuns_get_shorter() -> void:
	var sim := duel()
	var lengths: Array[float] = []
	for i in 4:
		sim.units[2].stun_left = 0.0
		sim._stun(sim.units[2], 4.0)
		lengths.append(sim.units[2].stun_left)
	check(lengths == [4.0, 2.0, 1.0, 0.0], "repeated stuns get shorter, then immune")


func test_break_free() -> void:
	var sim := duel()
	sim._stun(sim.units[1], 4.0)
	sim.units[1].grit = 100
	check(sim.why_not(sim.units[1], STRIKE) == "You are stunned", "stun blocks attacks")
	sim.use_ability(1, FREE)
	check(not sim.units[1].is_stunned(), "break free ends a stun")


func test_early_press_is_queued() -> void:
	var sim := duel()
	sim.units[1].grit = 100
	sim.use_ability(1, STRIKE)
	run(sim, ArenaSim.GLOBAL_COOLDOWN - 0.3)
	sim.use_ability(1, STRIKE)
	var grit := sim.units[1].grit
	run(sim, 0.4)
	check(sim.units[1].grit < grit, "a slightly early press still goes off")


func test_private_information() -> void:
	var list: Array = duel().snapshot_for(1)["units"]
	check(list[0].has("cooldowns") and not list[1].has("cooldowns"), "enemy cooldowns are not sent")


func test_bots_finish_matches() -> void:
	for pair: Array in [[1, 1], [2, 0], [2, 2]]:
		var wins := [0, 0]
		var total := 0.0
		var longest := 0.0
		var heals := 0
		var interrupts := 0
		var matches := 40
		for i in matches:
			var sim := ArenaSim.new()
			sim.rng.seed = i
			sim.add_unit(1, "A", 0, HERO)
			sim.add_unit(2, "B", 1, HERO)
			sim.bots.append(BotBrain.new(1, pair[0]))
			sim.bots.append(BotBrain.new(2, pair[1]))
			while sim.phase != ArenaSim.Phase.OVER and sim.fight_time < 300.0:
				sim.step()
				for event in sim.take_events():
					heals += int(event["type"] == "heal")
					interrupts += int(event["type"] == "interrupt")
			if sim.winner_team >= 0:
				wins[sim.winner_team] += 1
			total += sim.fight_time
			longest = maxf(longest, sim.fight_time)
		print("  level %d v %d: wins %s, average %.0f s, longest %.0f s, per match %.1f heals %.1f interrupts" % [
				pair[0], pair[1], wins, total / matches, longest, heals / float(matches), interrupts / float(matches)])
		check(wins[0] + wins[1] >= matches - 2 and longest < 300.0, "bots finish their matches")
		if pair[0] > pair[1]:
			check(wins[0] > wins[1] * 2, "a harder bot wins more")


## A server and a player with a real network connection between them.
func test_over_network() -> void:
	await process_frame
	var links: Array[MatchLink] = []
	var peers: Array[ENetMultiplayerPeer] = []
	for side: String in ["Server", "Player"]:
		var holder := Node.new()
		holder.name = side
		root.add_child(holder)
		var api := MultiplayerAPI.create_default_interface()
		set_multiplayer(api, holder.get_path())
		var peer := ENetMultiplayerPeer.new()
		var error := peer.create_server(24555) if side == "Server" else peer.create_client("127.0.0.1", 24555)
		check(error == OK, "%s opens a connection" % side)
		api.multiplayer_peer = peer
		var link := MatchLink.new()
		link.name = "Link"
		holder.add_child(link)
		links.append(link)
		peers.append(peer)
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline and links[0].multiplayer.get_peers().is_empty():
		await process_frame
	check(not links[0].multiplayer.get_peers().is_empty(), "the player connects")
	for i in 10:
		await process_frame
	var player_id := peers[1].get_unique_id()
	var sim := ArenaSim.new()
	sim.add_unit(player_id, "Player", 0, HERO)
	sim.add_unit(MatchLink.BOT_ID, "Rival", 1, HERO)
	sim.phase = ArenaSim.Phase.FIGHT
	links[0].sim = sim
	var got := {}
	links[1].snapshot_received.connect(func(s: Dictionary) -> void: got["snapshot"] = s)
	links[1].events_received.connect(func(_e: Array) -> void: got["events"] = true)
	var start := sim.units[player_id].position
	links[1].send_target(MatchLink.BOT_ID, false)
	for i in 60:
		links[1].send_movement(Vector2(0, 1), -PI / 2)
		if i == 30:
			links[1].send_ability(STRIKE)
		await physics_frame
	check(sim.units[player_id].position.x > start.x + 3.0, "movement reaches the server")
	check(sim.units[player_id].target_id == MatchLink.BOT_ID, "targeting reaches the server")
	check(got.has("snapshot") and got["snapshot"]["units"].size() == 2, "the match reaches the player")
	check(got.has("events"), "events reach the player")
