class_name Hud
extends CanvasLayer
## Health bars, cast bars, action bar and messages.

signal ability_pressed(index: int)

const HEALTH := Color(0.22, 0.7, 0.28)
const GRIT := Color(0.85, 0.45, 0.15)
const CAST := Color(0.95, 0.72, 0.2)
const BACK := Color(0.05, 0.05, 0.06, 0.85)

var view: MatchView
var _hero: HeroData
var _canvas := Control.new()
var _buttons: Array[AbilityButton] = []
var _font := ThemeDB.fallback_font
var _floating: Array[Dictionary] = []
var _error := ""
var _error_left := 0.0
var _banner := ""
var _banner_left := 0.0


func setup(p_view: MatchView, hero: HeroData) -> void:
	view = p_view
	_hero = hero
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_canvas)
	add_child(_canvas)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_top = -30
	bar.offset_bottom = -30
	add_child(bar)
	for i in hero.abilities.size():
		var button := AbilityButton.new(hero.abilities[i], _key_name("ability_%d" % (i + 1)))
		button.pressed.connect(ability_pressed.emit.bind(i))
		bar.add_child(button)
		_buttons.append(button)


func show_error(text: String) -> void:
	_error = text
	_error_left = 1.6


func show_banner(text: String) -> void:
	_banner = text
	_banner_left = 1.3


## Numbers rise above the head; words go to the right, clear of the name.
func add_floating(fighter: FighterView, text: String, color: Color, size: int) -> void:
	_floating.append({
		"at": fighter.position + Vector3.UP * 2.5, "text": text, "color": color,
		"size": size, "age": 0.0, "side": randf_range(-45, 45) if text.lstrip("+").is_valid_int() else 170.0,
	})


func _process(delta: float) -> void:
	_error_left -= delta
	_banner_left -= delta
	for item in _floating:
		item["age"] += delta
	_floating = _floating.filter(func(item: Dictionary) -> bool: return item["age"] < 1.3)
	_update_buttons()
	_canvas.queue_redraw()


func _update_buttons() -> void:
	var mine := view.me()
	if not mine.has("cooldowns"):
		return
	var target := view.my_target()
	for i in _buttons.size():
		var button := _buttons[i]
		var ability := button.ability
		button.cooldown = mine["cooldowns"][i]
		button.cooldown_total = ability.cooldown
		if ability.on_global_cooldown and mine["global_cooldown"] > button.cooldown:
			button.cooldown = mine["global_cooldown"]
			button.cooldown_total = ArenaSim.GLOBAL_COOLDOWN
		button.usable = mine["grit"] >= ability.grit_cost \
				and (mine["stun"] <= 0.0 or ability.usable_while_stunned) \
				and not (ability.cast_time > 0.0 and mine["lock"] > 0.0)
		if ability.needs_target:
			button.usable = button.usable and not target.is_empty() and target["health"] > 0
			if button.usable:
				var gap: Vector3 = target["position"] - mine["position"]
				var distance := Vector2(gap.x, gap.z).length()
				button.usable = distance <= ability.max_range and distance >= ability.min_range
		button.queue_redraw()


func _draw_canvas() -> void:
	if view == null or view.me().is_empty():
		return
	var screen := _canvas.size
	var middle := screen.x / 2
	var mine := view.me()
	var target := view.my_target()

	for id in view.fighters:
		if id != view.my_id:
			_draw_nameplate(view.fighters[id])
	_draw_floating()

	var frame_y := screen.y - 330
	_draw_frame(Rect2(middle - 520, frame_y, 340, 74), mine)
	if not target.is_empty():
		_draw_frame(Rect2(middle + 180, frame_y, 340, 74), target)
		_draw_cast(Rect2(middle + 180, frame_y + 112, 340, 28), target)
	_draw_cast(Rect2(middle - 190, screen.y - 185, 380, 30), mine)

	if _error_left > 0.0:
		_text(_error, Vector2(middle, 190), 26, Color(1, 0.35, 0.3, minf(_error_left * 2, 1)))
	if view.snapshot["phase"] == ArenaSim.Phase.COUNTDOWN:
		_text(str(ceili(view.snapshot["phase_left"])), Vector2(middle, 330), 130, Color(1, 0.85, 0.45))
		_text("Get ready", Vector2(middle, 380), 30, Color.WHITE)
	elif _banner_left > 0.0:
		_text(_banner, Vector2(middle, 330), 100, Color(1, 0.85, 0.45, minf(_banner_left * 2, 1)))
	if target.is_empty() and view.snapshot["phase"] != ArenaSim.Phase.OVER:
		_text("Press %s to target your rival" % _key_name("next_target"), Vector2(middle, screen.y - 215), 22, Color.WHITE)
	var seconds := view.fight_seconds()
	_text("%d:%02d" % [seconds / 60, seconds % 60], Vector2(middle, 48), 30, Color.WHITE)


func _draw_frame(box: Rect2, info: Dictionary) -> void:
	var color := FighterView.TEAM_COLORS[info["team"]]
	_canvas.draw_rect(box, BACK)
	_text(info["name"], box.position + Vector2(10, 22), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_bar(Rect2(box.position + Vector2(6, 28), Vector2(box.size.x - 12, 26)),
			info["health"] / float(info["max_health"]), HEALTH)
	_text("%d / %d" % [info["health"], info["max_health"]], box.position + Vector2(box.size.x / 2, 48), 18, Color.WHITE)
	_bar(Rect2(box.position + Vector2(6, 57), Vector2(box.size.x - 12, 12)),
			info["grit"] / float(info["max_grit"]), GRIT)
	_text("Grit %d" % info["grit"], box.position + Vector2(box.size.x / 2, 68), 13, Color.WHITE)
	_canvas.draw_rect(box, color, false, 2.0)
	# Effects sit in a row under the frame.
	var at := box.position + Vector2(0, box.size.y + 5)
	for effect: Array in [["Stunned", info["stun"], info["stun_total"], Color(0.65, 0.45, 0.9)],
			["Slowed", info["slow"], info["slow_total"], Color(0.8, 0.55, 0.2)],
			["Can't cast", info["lock"], 4.0, Color(0.35, 0.6, 0.9)]]:
		if effect[1] <= 0.0:
			continue
		_bar(Rect2(at, Vector2(110, 24)), effect[1] / effect[2], (effect[3] as Color).darkened(0.25))
		_text("%s %.1f" % [effect[0], effect[1]], at + Vector2(55, 17), 14, Color.WHITE)
		at.x += 115


func _draw_cast(box: Rect2, info: Dictionary) -> void:
	var cast: Dictionary = info["cast"]
	if cast.is_empty():
		return
	_bar(box, 1.0 - cast["left"] / cast["total"], CAST.darkened(0.15))
	_canvas.draw_rect(box, Color(0.9, 0.8, 0.55), false, 2.0)
	_text("%s  %.1f" % [cast["name"], cast["left"]], box.position + Vector2(box.size.x / 2, box.size.y - 9), 17, Color.WHITE)


func _draw_nameplate(fighter: FighterView) -> void:
	var info := fighter.info
	var head := fighter.position + Vector3.UP * (FighterView.HEAD_HEIGHT + 0.35)
	if info["health"] <= 0 or view.camera.is_position_behind(head):
		return
	var at := view.camera.unproject_position(head)
	_text(info["name"], at + Vector2(0, -20), 17, Color(1, 0.8, 0.75))
	var box := Rect2(at + Vector2(-65, -14), Vector2(130, 13))
	_bar(box, info["health"] / float(info["max_health"]), FighterView.TEAM_COLORS[info["team"]])
	_draw_cast(Rect2(box.position + Vector2(-15, -58), Vector2(160, 24)), info)


func _draw_floating() -> void:
	for item in _floating:
		if view.camera.is_position_behind(item["at"]):
			continue
		var age: float = item["age"]
		var at := view.camera.unproject_position(item["at"]) + Vector2(item["side"], -30 - age * 85)
		var color: Color = item["color"]
		color.a = clampf((1.3 - age) * 2.5, 0.0, 1.0)
		_text(item["text"], at, item["size"], color)


func _bar(box: Rect2, share: float, color: Color) -> void:
	_canvas.draw_rect(box, BACK)
	_canvas.draw_rect(Rect2(box.position, Vector2(box.size.x * clampf(share, 0.0, 1.0), box.size.y)), color)


func _text(text: String, at: Vector2, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= width / 2
	_canvas.draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(size / 5, 4), Color(0, 0, 0, color.a * 0.9))
	_canvas.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _key_name(action: String) -> String:
	for event in InputMap.action_get_events(action) if InputMap.has_action(action) else []:
		if event is InputEventKey:
			return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode))
	return ""
