class_name MatchView
extends Node3D
## One match from a player's seat: controls, camera and fighters. It never
## decides what happens; it sends requests and draws what the server reports.

signal ended(text: String)

const TURN_SPEED := 3.2
const LOOK_SPEED := 0.0045
const DRAG_PIXELS := 5.0
const CLICK_PIXELS := 70.0
const EYE_HEIGHT := 1.7

var link := MatchLink.new()
var hud := Hud.new()
var camera := Camera3D.new()
var fighters: Dictionary[int, FighterView] = {}
var snapshot: Dictionary = {}
var my_id := 0

var _yaw := 0.0          # where your fighter faces
var _look_yaw := 0.0     # camera angle relative to your fighter
var _look_pitch := -0.42
var _zoom := 8.0
var _zoom_wanted := 8.0
var _left_held := false
var _right_held := false
var _dragged := 0.0
var _press_position := Vector2.ZERO
var _jump := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	link.name = "Link"
	add_child(link)
	link.snapshot_received.connect(_on_snapshot)
	link.events_received.connect(_on_events)
	camera.fov = 65
	add_child(camera)
	camera.make_current()
	add_child(hud)
	hud.ability_pressed.connect(link.send_ability)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func start_practice(level: BotBrain.Level) -> void:
	my_id = multiplayer.get_unique_id()
	hud.setup(self, MatchLink.HERO)
	link.start_practice(level)
	_yaw = link.sim.units[my_id].yaw


func is_over() -> bool:
	return snapshot.get("phase", ArenaSim.Phase.COUNTDOWN) == ArenaSim.Phase.OVER


func fight_seconds() -> int:
	return roundi(snapshot.get("fight_time", 0.0))


func me() -> Dictionary:
	return fighters[my_id].info if fighters.has(my_id) else {}


func my_target() -> Dictionary:
	var id: int = me().get("target", 0)
	return fighters[id].info if fighters.has(id) else {}


# --- Controls -----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var turn := Input.get_axis("turn_right", "turn_left")
	var strafe := Input.get_axis("strafe_left", "strafe_right")
	if _right_held:
		strafe = clampf(strafe - turn, -1.0, 1.0)
	elif me().get("stun", 0.0) <= 0.0:
		_yaw = wrapf(_yaw + turn * TURN_SPEED * delta, -PI, PI)
	var ahead := Input.get_axis("move_back", "move_forward")
	if _left_held and _right_held:
		ahead = 1.0
	link.send_movement(Vector2(strafe, ahead), _yaw)
	if _jump:
		_jump = false
		link.send_jump()
	if (ahead != 0.0 or strafe != 0.0) and not _left_held:
		_look_yaw = lerp_angle(_look_yaw, 0.0, 1.0 - exp(-5.0 * delta))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				if not _left_held and not _right_held:
					_dragged = 0.0
					_press_position = event.position
				if event.button_index == MOUSE_BUTTON_LEFT:
					_left_held = true
				else:
					_right_held = true
			MOUSE_BUTTON_WHEEL_UP:
				_zoom_wanted = maxf(_zoom_wanted - 1.0, 3.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_wanted = minf(_zoom_wanted + 1.0, 18.0)
	if (event is InputEventKey or event is InputEventMouseButton) \
			and event.is_pressed() and not event.is_echo():
		# Shift+1 may be its own binding. If it isn't, it still counts as 1.
		if not _press_action(event, true):
			_press_action(event, false)


func _press_action(event: InputEvent, exact: bool) -> bool:
	if event.is_action("jump", exact):
		_jump = true
		return true
	if event.is_action("next_target", exact):
		_next_target()
		return true
	for i in MatchLink.HERO.abilities.size():
		var action := KeySettings.ability_action(i)
		if InputMap.has_action(action) and event.is_action(action, exact):
			link.send_ability(i)
			return true
	return false


## Dragging and letting go are followed here so that they also work over buttons.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (_left_held or _right_held):
		_dragged += event.relative.length()
		if _dragged < DRAG_PIXELS:
			return
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var turned: float = -event.screen_relative.x * LOOK_SPEED
		_look_pitch = clampf(_look_pitch - event.screen_relative.y * LOOK_SPEED, -1.35, 0.25)
		if _right_held:
			_face(_yaw + _look_yaw + turned)
		else:
			_look_yaw = wrapf(_look_yaw + turned, -PI, PI)
	elif event is InputEventMouseButton and not event.pressed:
		var was_click := _dragged < DRAG_PIXELS and (_left_held != _right_held)
		if event.button_index == MOUSE_BUTTON_LEFT and _left_held:
			_left_held = false
			if was_click:
				_click(false)
		elif event.button_index == MOUSE_BUTTON_RIGHT and _right_held:
			_right_held = false
			if was_click:
				_click(true)
		if not _left_held and not _right_held and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_viewport().warp_mouse(_press_position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_left_held = false
		_right_held = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Turns your fighter to where the camera looks. While stunned only the camera turns.
func _face(yaw: float) -> void:
	if me().get("stun", 0.0) > 0.0:
		_look_yaw = wrapf(yaw - _yaw, -PI, PI)
	else:
		_yaw = wrapf(yaw, -PI, PI)
		_look_yaw = 0.0


func _click(attack: bool) -> void:
	var best := 0
	var best_distance := CLICK_PIXELS
	for id in fighters:
		if id == my_id:
			continue
		var feet := fighters[id].position
		if camera.is_position_behind(feet):
			continue
		var nearest := Geometry2D.get_closest_point_to_segment(_press_position,
				camera.unproject_position(feet), camera.unproject_position(feet + Vector3.UP * 2.4))
		if nearest.distance_to(_press_position) < best_distance:
			best = id
			best_distance = nearest.distance_to(_press_position)
	if best != 0:
		link.send_target(best, attack)
	elif not attack:
		link.send_target(0, false)


func _next_target() -> void:
	var enemies: Array[int] = []
	for id in fighters:
		var info := fighters[id].info
		if info["team"] != me()["team"] and info["health"] > 0:
			enemies.append(id)
	if not enemies.is_empty():
		var next := (enemies.find(me()["target"]) + 1) % enemies.size()
		link.send_target(enemies[next], false)


# --- Drawing ------------------------------------------------------------------

func _process(delta: float) -> void:
	if not fighters.has(my_id):
		return
	var mine := fighters[my_id]
	mine.local_yaw = _yaw
	var target_id: int = me()["target"]
	for id in fighters:
		fighters[id].show_ring(id == target_id and fighters[id].info["health"] > 0)
	_zoom = lerpf(_zoom, _zoom_wanted, 1.0 - exp(-10.0 * delta))
	_place_camera(mine)


func _place_camera(mine: FighterView) -> void:
	# Taken from the fighter's own smoothed path, so that neither one shakes.
	var eye := mine.position_now() + Vector3.UP * EYE_HEIGHT
	var turn := Basis(Vector3.UP, _yaw + _look_yaw) * Basis(Vector3.RIGHT, _look_pitch)
	var back := turn * Vector3.BACK
	var distance := 0.0
	while distance < _zoom:
		var at := eye + back * (distance + 0.1)
		var blocked := Vector2(at.x, at.z).length() > ArenaMap.RADIUS - 0.4 or at.y < 0.3
		for pillar in ArenaMap.PILLARS:
			if at.y < 6.2 and Vector2(at.x - pillar.x, at.z - pillar.z).length() < ArenaMap.PILLAR_RADIUS + 0.25:
				blocked = true
		if blocked:
			break
		distance += 0.1
	camera.transform = Transform3D(turn, eye + back * minf(distance, _zoom))
	mine.visible = distance > 1.2


func _on_snapshot(new_snapshot: Dictionary) -> void:
	snapshot = new_snapshot
	for info: Dictionary in snapshot["units"]:
		var id: int = info["id"]
		if fighters.has(id):
			fighters[id].update_from(info)
		else:
			var fighter := FighterView.new()
			add_child(fighter)
			fighter.setup(info)
			fighter.use_local_yaw = id == my_id
			fighters[id] = fighter
	# A rush turns you toward your target, so follow it.
	var mine := me()
	if (mine["velocity"] as Vector3).length() > 20.0:
		_yaw = mine["yaw"]


func _on_events(events: Array) -> void:
	for event: Dictionary in events:
		var fighter: FighterView = fighters.get(event.get("unit", 0))
		match event["type"]:
			"error":
				hud.show_error(event["text"])
			"fight":
				hud.show_banner("FIGHT!")
			"swing":
				fighter.swing()
			"ability":
				fighter.swing()
				hud.add_floating(fighter, event["name"], Color(1, 0.9, 0.6), 20)
			"damage":
				fighter.flash(Color(1, 0.3, 0.2))
				var big: bool = event["name"] != ""
				var color := Color(1, 0.35, 0.3) if event["unit"] == my_id \
						else (Color(1, 0.85, 0.2) if big else Color.WHITE)
				hud.add_floating(fighter, str(event["amount"]), color, 34 if big else 25)
			"heal":
				fighter.flash(Color(0.2, 1, 0.4))
				hud.add_floating(fighter, "+%d" % event["amount"], Color(0.4, 1, 0.5), 32)
			"interrupt":
				hud.add_floating(fighter, "Interrupted!", Color(0.5, 0.75, 1), 28)
			"immune":
				hud.add_floating(fighter, "Immune", Color(0.85, 0.85, 0.85), 24)
			"over":
				if event["team"] < 0:
					ended.emit("DRAW")
				else:
					ended.emit("VICTORY" if event["team"] == me()["team"] else "DEFEAT")
