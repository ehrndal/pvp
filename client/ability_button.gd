class_name AbilityButton
extends Button
## One slot on the action bar: name, key, cooldown and whether it can be used.

const SIDE := 92.0

var ability: AbilityData
var key := ""
var cooldown := 0.0
var cooldown_total := 0.0
var usable := true


func _init(p_ability: AbilityData, p_key: String) -> void:
	ability = p_ability
	key = p_key
	custom_minimum_size = Vector2(SIDE, SIDE)
	focus_mode = Control.FOCUS_NONE
	flat = true
	tooltip_text = ability.describe()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var tint := ability.color if usable else ability.color.lerp(Color(0.25, 0.25, 0.27), 0.75)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.06, 0.95))
	draw_rect(Rect2(3, 3, SIDE - 6, SIDE - 6), tint.darkened(0.45))
	draw_rect(Rect2(3, 3, SIDE - 6, SIDE * 0.4), tint.darkened(0.3))
	draw_rect(Rect2(Vector2.ZERO, size),
			Color(1, 0.85, 0.5) if is_hovered() else Color(0.45, 0.38, 0.27), false, 2.0)

	var counting := cooldown > 0.0 and cooldown_total > ArenaSim.GLOBAL_COOLDOWN + 0.01
	var words := ability.display_name.split(" ")
	for i in 0 if counting else words.size():
		var y := SIDE / 2 + 12 + (i - (words.size() - 1) / 2.0) * 19
		_text(font, words[i], Vector2(0, y), 16, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)

	if cooldown > 0.0 and cooldown_total > 0.0:
		var share := clampf(cooldown / cooldown_total, 0.0, 1.0)
		draw_rect(Rect2(3, 3, SIDE - 6, (SIDE - 6) * share), Color(0, 0, 0, 0.72))
		if counting:
			var left := str(ceili(cooldown)) if cooldown >= 3.0 else "%.1f" % cooldown
			_text(font, left, Vector2(0, SIDE / 2 + 14), 34, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 0.9, 0.5))
	_text(font, key, Vector2(-7, 20), 17, HORIZONTAL_ALIGNMENT_RIGHT, Color(0.95, 0.95, 0.95))


func _text(font: Font, text: String, at: Vector2, text_size: int, align: HorizontalAlignment, color: Color) -> void:
	draw_string_outline(font, at, text, align, SIDE, text_size, 6, Color(0, 0, 0, 0.9))
	draw_string(font, at, text, align, SIDE, text_size, color)
