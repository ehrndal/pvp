class_name MatchLink
extends Node
## The line between players and the server. The player's side only sends requests
## and draws what comes back. In practice mode both sides are on this computer;
## online play uses the same calls over a network connection.

signal snapshot_received(snapshot: Dictionary)
signal events_received(events: Array)

const HERO: HeroData = preload("res://data/heroes/vanguard.tres")
const BOT_ID := -1

## Only the server has this.
var sim: ArenaSim


func start_practice(level: BotBrain.Level) -> void:
	sim = ArenaSim.new()
	add_player(multiplayer.get_unique_id(), "You", 0)
	sim.add_unit(BOT_ID, "Rival", 1, HERO)
	sim.bots.append(BotBrain.new(BOT_ID, level))


func add_player(peer_id: int, player_name: String, team: int) -> void:
	sim.add_unit(peer_id, player_name, team, HERO)


func _physics_process(_delta: float) -> void:
	if sim == null:
		return
	sim.step()
	var events := sim.take_events()
	for id: int in sim.units:
		if id == BOT_ID:
			continue
		if not events.is_empty():
			var visible_events := events.filter(
					func(e: Dictionary) -> bool: return not e.has("to") or e["to"] == id)
			_receive_events.rpc_id(id, visible_events)
		_receive_snapshot.rpc_id(id, sim.snapshot_for(id))


# --- Player to server ---------------------------------------------------------

func send_movement(move: Vector2, yaw: float) -> void:
	_movement.rpc_id(1, move, yaw)


func send_jump() -> void:
	_jump.rpc_id(1)


func send_target(target_id: int, attack: bool) -> void:
	_target.rpc_id(1, target_id, attack)


func send_ability(index: int) -> void:
	_ability.rpc_id(1, index)


@rpc("any_peer", "call_local", "unreliable_ordered")
func _movement(move: Vector2, yaw: float) -> void:
	if sim != null:
		sim.set_movement(multiplayer.get_remote_sender_id(), move, yaw)


@rpc("any_peer", "call_local", "reliable")
func _jump() -> void:
	if sim != null:
		sim.jump(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_local", "reliable")
func _target(target_id: int, attack: bool) -> void:
	if sim != null:
		sim.set_target(multiplayer.get_remote_sender_id(), target_id, attack)


@rpc("any_peer", "call_local", "reliable")
func _ability(index: int) -> void:
	if sim != null:
		sim.use_ability(multiplayer.get_remote_sender_id(), index)


# --- Server to player ---------------------------------------------------------

@rpc("authority", "call_local", "unreliable_ordered")
func _receive_snapshot(snapshot: Dictionary) -> void:
	snapshot_received.emit(snapshot)


@rpc("authority", "call_local", "reliable")
func _receive_events(events: Array) -> void:
	events_received.emit(events)
