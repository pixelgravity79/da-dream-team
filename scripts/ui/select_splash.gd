class_name SelectSplash
extends Control
## The moment before a duel: the two picks slam in from either side in their players'
## colours, a VS burst lands in the middle, then `finished` fires (the select screen
## changes scene on it).

signal finished

const INK := Color(0.08, 0.1, 0.16, 1)
const P1_COLOR := Color(0.98, 0.45, 0.14, 1)
const P2_COLOR := Color(0.22, 0.52, 1.0, 1)
const DURATION := 1.25

var _time := 0.0
var _left: CharacterData
var _right: CharacterData
var _art_left: FighterArt
var _art_right: FighterArt
var _done := false


func play(left: CharacterData, right: CharacterData) -> void:
	_left = left
	_right = right
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100
	_art_left = FighterArt.new()
	_art_left.character = left
	add_child(_art_left)
	_art_right = FighterArt.new()
	_art_right.character = right
	add_child(_art_right)
	_layout()


func _process(delta: float) -> void:
	_time += delta
	_layout()
	queue_redraw()
	if _time >= DURATION and not _done:
		_done = true
		finished.emit()


## 0 → 1 over [from, from + length), with an overshoot.
func _slide(from: float, length: float) -> float:
	var t := clampf((_time - from) / length, 0.0, 1.0)
	return 1.0 + 2.2 * pow(t - 1.0, 3.0) + 1.2 * pow(t - 1.0, 2.0)


func _layout() -> void:
	if _art_left == null:
		return
	var view := size
	var fit := view.y / 300.0
	var drift := _time * 14.0
	var left_in := _slide(0.0, 0.32)
	var right_in := _slide(0.08, 0.32)
	_art_left.scale = Vector2(fit, fit)
	_art_left.position = Vector2(lerpf(-view.x * 0.3, view.x * 0.22, left_in) + drift, view.y * 0.86)
	_art_left.arm_angle = 0.9
	_art_right.scale = Vector2(-fit, fit)
	_art_right.position = Vector2(lerpf(view.x * 1.3, view.x * 0.78, right_in) - drift, view.y * 0.86)
	_art_right.arm_angle = 0.9
	var out := clampf((_time - (DURATION - 0.2)) / 0.2, 0.0, 1.0)
	_art_left.modulate.a = 1.0 - out
	_art_right.modulate.a = 1.0 - out


func _draw() -> void:
	var view := size
	if view.x < 10.0 or _left == null:
		return
	var fade := clampf(_time / 0.15, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, view), Color(INK, 0.7 * fade))
	var left_in := _slide(0.0, 0.32)
	var right_in := _slide(0.08, 0.32)
	# Two slanted bands meeting in the middle.
	var shift_l := lerpf(-view.x * 0.7, 0.0, left_in)
	var shift_r := lerpf(view.x * 0.7, 0.0, right_in)
	var slant := view.y * 0.18
	draw_colored_polygon(PackedVector2Array([
		Vector2(shift_l - 40, 0), Vector2(view.x * 0.5 + slant + shift_l, 0),
		Vector2(view.x * 0.5 - slant + shift_l, view.y), Vector2(shift_l - 40, view.y),
	]), P1_COLOR)
	draw_colored_polygon(PackedVector2Array([
		Vector2(view.x * 0.5 + slant + shift_r, 0), Vector2(view.x + 40 + shift_r, 0),
		Vector2(view.x + 40 + shift_r, view.y), Vector2(view.x * 0.5 - slant + shift_r, view.y),
	]), P2_COLOR)
	# Speed lines.
	for i in 14:
		var y := view.y * (0.06 + 0.067 * i)
		var run := fmod(_time * 900.0 + i * 173.0, view.x * 0.6)
		draw_line(Vector2(run - 140.0, y), Vector2(run, y), Color(1, 1, 1, 0.18), 3.0)
		draw_line(Vector2(view.x - run + 140.0, y + 18), Vector2(view.x - run, y + 18), Color(1, 1, 1, 0.18), 3.0)
	# Names, low on each side.
	var font := get_theme_default_font()
	var name_size := int(view.y * 0.075)
	_draw_name(font, _left.display_name.to_upper(), Vector2(view.x * 0.25 + shift_l, view.y * 0.2), name_size)
	_draw_name(font, _right.display_name.to_upper(), Vector2(view.x * 0.75 + shift_r, view.y * 0.2), name_size)
	# The VS lands last, from big to its size.
	var land := clampf((_time - 0.3) / 0.22, 0.0, 1.0)
	if land > 0.0:
		var grow := lerpf(3.0, 1.0, land * land)
		var radius := view.y * 0.17 * grow
		var center := view * 0.5
		VsBadge.draw_burst(self, center, radius, _time * 0.6, Color(1.0, 0.84, 0.18))
		var font_size := int(radius * 0.8)
		var width := font.get_string_size("VS", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var at := center + Vector2(-width * 0.5, font_size * 0.36)
		draw_string_outline(font, at, "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, int(font_size * 0.22), INK)
		draw_string(font, at, "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.98, 0.3, 0.22))
		if land < 1.0:
			draw_rect(Rect2(Vector2.ZERO, view), Color(1, 1, 1, 0.5 * (1.0 - land)))
	# Fade to the arena's sky at the end.
	var out := clampf((_time - (DURATION - 0.2)) / 0.2, 0.0, 1.0)
	if out > 0.0:
		draw_rect(Rect2(Vector2.ZERO, view), Color(0.51, 0.8, 0.98, out))


func _draw_name(font: Font, text: String, center: Vector2, font_size: int) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := center + Vector2(-width * 0.5, font_size * 0.36)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, int(font_size * 0.25), INK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
