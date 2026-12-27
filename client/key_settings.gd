class_name KeySettings
extends RefCounted
## The player's key bindings. Defaults come from the project's Input Map; only
## the bindings a player has changed are saved, on their own computer.

const FILE := "user://keys.cfg"
const SLOTS := 2
const MOVEMENT: Dictionary[String, String] = {
	"move_forward": "Run forward", "move_back": "Back up",
	"strafe_left": "Sidestep left", "strafe_right": "Sidestep right",
	"turn_left": "Turn left", "turn_right": "Turn right",
	"jump": "Jump", "next_target": "Target rival",
}
const MODIFIER_KEYS: Array[Key] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]
const MOUSE_NAMES: Dictionary[int, String] = {
	MOUSE_BUTTON_MIDDLE: "Mouse 3", MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5",
}


static func ability_action(index: int) -> String:
	return "ability_%d" % (index + 1)


## Every action a player can rebind, with the name to show for it.
static func actions() -> Dictionary[String, String]:
	var all := MOVEMENT.duplicate()
	for i in MatchLink.HERO.abilities.size():
		if InputMap.has_action(ability_action(i)):
			all[ability_action(i)] = MatchLink.HERO.abilities[i].display_name
	return all


static func load_saved() -> void:
	InputMap.load_from_project_settings()
	var file := ConfigFile.new()
	if file.load(FILE) != OK:
		return
	for action in actions():
		if not file.has_section_key("keys", action):
			continue
		var saved: Variant = file.get_value("keys", action)
		if saved is Array:
			var events: Array[InputEvent] = []
			for text: Variant in saved:
				var event := _from_text(str(text))
				if event != null:
					events.append(event)
			_set_events(action, events)


static func save() -> Error:
	var file := ConfigFile.new()
	for action in actions():
		var now := _to_texts(InputMap.action_get_events(action))
		if now != _to_texts(ProjectSettings.get_setting("input/" + action)["events"]):
			file.set_value("keys", action, now)
	return file.save(FILE)


static func reset() -> void:
	InputMap.load_from_project_settings()
	save()


## Puts a key in one slot of an action. Returns the action that lost the key, or "".
static func bind(action: String, slot: int, event: InputEvent) -> String:
	var lost := ""
	var wanted := _to_text(event)
	for other in actions():
		var kept: Array[InputEvent] = []
		for existing in InputMap.action_get_events(other):
			if _to_text(existing) != wanted:
				kept.append(existing)
			elif other != action:
				lost = other
		if kept.size() != InputMap.action_get_events(other).size():
			_set_events(other, kept)
	var events := InputMap.action_get_events(action)
	if slot < events.size():
		events[slot] = event
	else:
		events.append(event)
	_set_events(action, events)
	save()
	return lost


static func clear(action: String, slot: int) -> void:
	var events := InputMap.action_get_events(action)
	if slot < events.size():
		events.remove_at(slot)
		_set_events(action, events)
		save()


## A clean binding made from a key or mouse press, or null if it can't be used.
static func binding_from(event: InputEvent) -> InputEvent:
	var binding: InputEventWithModifiers
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in MODIFIER_KEYS or event.physical_keycode in MODIFIER_KEYS \
				or event.physical_keycode == KEY_NONE:
			return null
		binding = InputEventKey.new()
		binding.physical_keycode = event.physical_keycode
	elif event is InputEventMouseButton and event.pressed and event.button_index in MOUSE_NAMES:
		binding = InputEventMouseButton.new()
		binding.button_index = event.button_index
	else:
		return null
	binding.device = -1
	binding.shift_pressed = event.shift_pressed
	binding.ctrl_pressed = event.ctrl_pressed
	binding.alt_pressed = event.alt_pressed
	return binding


static func slot_name(action: String, slot: int) -> String:
	var events := InputMap.action_get_events(action) if InputMap.has_action(action) else []
	return _event_name(events[slot]) if slot < events.size() else ""


static func _event_name(event: InputEvent) -> String:
	var text := ""
	if event is InputEventWithModifiers:
		text += "Ctrl+" if event.ctrl_pressed else ""
		text += "Alt+" if event.alt_pressed else ""
		text += "Shift+" if event.shift_pressed else ""
	if event is InputEventKey:
		# The letter printed on this player's own keyboard.
		return text + OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(event.physical_keycode))
	if event is InputEventMouseButton:
		return text + MOUSE_NAMES.get(event.button_index, "Mouse")
	return text


static func _set_events(action: String, events: Array[InputEvent]) -> void:
	InputMap.action_erase_events(action)
	for event in events:
		InputMap.action_add_event(action, event)


static func _to_texts(events: Array) -> Array[String]:
	var texts: Array[String] = []
	for event: InputEvent in events:
		texts.append(_to_text(event))
	return texts


## For example "key:65:shift" or "mouse:8:".
static func _to_text(event: InputEvent) -> String:
	var modifiers: PackedStringArray = []
	if event is InputEventWithModifiers:
		if event.shift_pressed:
			modifiers.append("shift")
		if event.ctrl_pressed:
			modifiers.append("ctrl")
		if event.alt_pressed:
			modifiers.append("alt")
	if event is InputEventMouseButton:
		return "mouse:%d:%s" % [event.button_index, "+".join(modifiers)]
	return "key:%d:%s" % [(event as InputEventKey).physical_keycode, "+".join(modifiers)]


static func _from_text(text: String) -> InputEvent:
	var parts := text.split(":")
	if parts.size() != 3 or not parts[1].is_valid_int():
		return null
	var event: InputEventWithModifiers
	if parts[0] == "mouse":
		event = InputEventMouseButton.new()
		event.button_index = parts[1].to_int() as MouseButton
	else:
		event = InputEventKey.new()
		event.physical_keycode = parts[1].to_int() as Key
	event.device = -1
	event.shift_pressed = "shift" in parts[2]
	event.ctrl_pressed = "ctrl" in parts[2]
	event.alt_pressed = "alt" in parts[2]
	return event
