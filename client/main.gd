extends Node
## Opens the menu over the arena and starts matches.

const LEVEL_NAMES: Array[String] = ["Easy", "Normal", "Hard"]
var current_match: MatchView
var level := BotBrain.Level.NORMAL

var _menu_camera := Camera3D.new()
var _layer := CanvasLayer.new()
var _panel := PanelContainer.new()
var _box := VBoxContainer.new()


func _ready() -> void:
	# Menus must keep working while the match is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	KeySettings.load_saved()
	add_child(ArenaView.new())
	_menu_camera.fov = 55
	add_child(_menu_camera)
	_layer.layer = 2
	add_child(_layer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(center)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.07, 0.9)
	style.border_color = Color(0.72, 0.56, 0.3)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(36)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.custom_minimum_size.x = 640
	_box.add_theme_constant_override("separation", 14)
	_panel.add_child(_box)
	center.add_child(_panel)
	show_start_menu()


func _process(_delta: float) -> void:
	if current_match == null:
		var angle := Time.get_ticks_msec() * 0.00006 + 0.6
		_menu_camera.position = Vector3(cos(angle) * 19, 7.5, sin(angle) * 19)
		_menu_camera.look_at(Vector3(0, 1.5, 0))


func _unhandled_input(event: InputEvent) -> void:
	if current_match != null and event.is_action_pressed("menu"):
		if _panel.visible:
			if not current_match.is_over():
				close_menu()
		else:
			show_pause_menu()
		get_viewport().set_input_as_handled()


func start_match(p_level: BotBrain.Level) -> void:
	level = p_level
	if current_match != null:
		current_match.free()
	current_match = MatchView.new()
	current_match.name = "Match"
	add_child(current_match)
	current_match.ended.connect(_on_match_ended)
	current_match.start_practice(level)
	close_menu()


func show_start_menu() -> void:
	if current_match != null:
		current_match.free()
		current_match = null
	get_tree().paused = false
	_menu_camera.make_current()
	_fill("PVP ARENA", "Vanguard against a computer rival. Pick a difficulty.")
	for i in LEVEL_NAMES.size():
		_button(LEVEL_NAMES[i], start_match.bind(i))
	var help := RichTextLabel.new()
	help.bbcode_enabled = true
	help.fit_content = true
	help.text = _controls_text()
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.add_theme_font_size_override("normal_font_size", 18)
	help.add_theme_font_size_override("bold_font_size", 20)
	_box.add_child(help)
	_button("Key bindings", show_key_menu.bind(show_start_menu))
	_button("Quit", get_tree().quit)


func show_pause_menu() -> void:
	get_tree().paused = true
	_fill("PAUSED", "")
	_button("Keep fighting", close_menu)
	_button("Key bindings", show_key_menu.bind(show_pause_menu))
	_button("Restart", start_match.bind(level))
	_button("Main menu", show_start_menu)


func show_key_menu(back: Callable) -> void:
	_fill("KEY BINDINGS", "")
	var keys := KeyMenu.new()
	_box.add_child(keys)
	_button("Reset to defaults", keys.reset)
	_button("Back", back)


func close_menu() -> void:
	get_tree().paused = false
	_panel.hide()


func _on_match_ended(text: String) -> void:
	await get_tree().create_timer(1.6, false).timeout
	if current_match == null or not current_match.is_over():
		return
	_fill(text, "%s rival, %d seconds" % [LEVEL_NAMES[level], current_match.fight_seconds()])
	_button("Fight again", start_match.bind(level))
	_button("Main menu", show_start_menu)


func _controls_text() -> String:
	var k := func(action: String) -> String:
		var key := KeySettings.slot_name(action, 0)
		return key if key != "" else "(no key)"
	return """[b]Moving[/b]
%s / %s   run forward, back up
%s / %s   sidestep      %s / %s   turn
%s   jump
Right mouse + drag   steer      Left mouse + drag   look around
Both mouse buttons   run        Wheel   zoom

[b]Fighting[/b]
%s or left click   target      Right click   attack
%s to %s   abilities (hover over a button to read about it)""" % [
			k.call("move_forward"), k.call("move_back"), k.call("strafe_left"), k.call("strafe_right"),
			k.call("turn_left"), k.call("turn_right"), k.call("jump"), k.call("next_target"),
			k.call(KeySettings.ability_action(0)),
			k.call(KeySettings.ability_action(MatchLink.HERO.abilities.size() - 1))]


func _fill(title: String, subtitle: String) -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_label(title, 52, Color(0.95, 0.8, 0.5))
	if subtitle != "":
		_label(subtitle, 20, Color(0.85, 0.82, 0.78))
	_panel.show()
	_panel.reset_size()


func _label(text: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_box.add_child(label)


func _button(text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 52
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 24)
	for state: String in ["normal", "hover", "pressed"]:
		var look := StyleBoxFlat.new()
		look.bg_color = {"normal": Color(0.24, 0.18, 0.13), "hover": Color(0.42, 0.3, 0.16),
				"pressed": Color(0.16, 0.12, 0.09)}[state]
		look.border_color = Color(0.55, 0.43, 0.25)
		look.set_border_width_all(1)
		look.set_corner_radius_all(4)
		button.add_theme_stylebox_override(state, look)
	button.pressed.connect(action)
	_box.add_child(button)
