class_name KeyMenu
extends VBoxContainer
## The key bindings screen: click a slot, then press the new key.

const HINT := "Click a box, then press a key. Shift, Ctrl, Alt and extra mouse buttons work too."

var _hint := Label.new()
var _slots: Array[Button] = []
var _waiting: Button


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 18)
	add_child(_hint)
	var grid := GridContainer.new()
	grid.columns = 1 + KeySettings.SLOTS
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 5)
	add_child(grid)
	var all := KeySettings.actions()
	for action in all:
		var label := Label.new()
		label.text = all[action]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 19)
		grid.add_child(label)
		for slot in KeySettings.SLOTS:
			var button := Button.new()
			button.custom_minimum_size = Vector2(190, 36)
			button.focus_mode = Control.FOCUS_NONE
			button.add_theme_font_size_override("font_size", 18)
			button.set_meta("action", action)
			button.set_meta("slot", slot)
			button.pressed.connect(_wait_for_key.bind(button))
			grid.add_child(button)
			_slots.append(button)
	_refresh(HINT)


func reset() -> void:
	KeySettings.reset()
	_refresh("All keys are back to their defaults.")


func _wait_for_key(button: Button) -> void:
	_refresh("Press the new key. Esc cancels, Delete empties the box.")
	_waiting = button
	button.text = "..."


## Runs before the rest of the game sees the key.
func _input(event: InputEvent) -> void:
	if _waiting == null:
		return
	if event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_refresh(HINT)
		return
	if not (event is InputEventKey or event is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	var action: String = _waiting.get_meta("action")
	var slot: int = _waiting.get_meta("slot")
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		_refresh(HINT)
		return
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_DELETE:
		KeySettings.clear(action, slot)
		_refresh(HINT)
		return
	var binding := KeySettings.binding_from(event)
	if binding == null:
		return
	var lost := KeySettings.bind(action, slot, binding)
	_refresh(HINT if lost == "" else "That key was taken from %s." % KeySettings.actions()[lost])


func _refresh(hint: String) -> void:
	_waiting = null
	_hint.text = hint
	for button in _slots:
		var text := KeySettings.slot_name(button.get_meta("action"), button.get_meta("slot"))
		button.text = text if text != "" else "-"
