class_name RandomCard
extends Button
## The "?" tile at the end of the roster: picks a random fighter for whoever is
## picking (the select screen shuffles the showcase first, like a slot machine).

const INK := Color(0.08, 0.1, 0.16, 1)
const PURPLE := Color(0.55, 0.36, 0.85)
const MAX_LIFT := 8.0
const RADIUS := 16

var compact := false
## The name-tag layout of the two-row roster: the "?" on the left, RANDOM beside it.
var wide := false
var _lift := 0.0
var _time := 0.0


func _ready() -> void:
	text = ""
	focus_mode = Control.FOCUS_ALL
	for style in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())


func _process(delta: float) -> void:
	_time += delta
	_lift = move_toward(_lift, MAX_LIFT if (is_hovered() or has_focus()) and not disabled else 0.0, delta * 60.0)
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(0, MAX_LIFT - _lift, size.x, size.y - MAX_LIFT)
	var back := StyleBoxFlat.new()
	back.bg_color = PURPLE.darkened(0.3)
	back.set_corner_radius_all(RADIUS)
	draw_style_box(back, rect)
	var stripe := Color(PURPLE.lightened(0.25), 0.3)
	var x := -size.y
	while x < size.x:
		var poly := PackedVector2Array([Vector2(x, rect.end.y), Vector2(x + 12.0, rect.end.y), Vector2(x + 12.0 + rect.size.y, rect.position.y), Vector2(x + rect.size.y, rect.position.y)])
		for piece in Geometry2D.intersect_polygons(poly, PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])):
			Smooth.fill(self, piece, stripe)
		x += 26.0
	var font := get_theme_default_font()
	# A big bobbing "?".
	var q_size := int(rect.size.y * (0.75 if wide else 0.5))
	var wobble := sin(_time * 3.0) * 0.12
	var center := Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.42)
	if wide:
		center = Vector2(rect.position.x + rect.size.y * 0.55, rect.get_center().y)
	draw_set_transform(center, wobble, Vector2.ONE)
	var q_width := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, q_size).x
	draw_string_outline(font, Vector2(-q_width * 0.5, q_size * 0.36), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, q_size, 10, INK)
	draw_string(font, Vector2(-q_width * 0.5, q_size * 0.36), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, q_size, Color(1.0, 0.86, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if wide:
		var tag_size := 14 if compact else 18
		var left := rect.position.x + rect.size.y * 1.05
		draw_string_outline(font, Vector2(left, rect.get_center().y + tag_size * 0.36), "RANDOM", HORIZONTAL_ALIGNMENT_LEFT, -1, tag_size, 6, INK)
		draw_string(font, Vector2(left, rect.get_center().y + tag_size * 0.36), "RANDOM", HORIZONTAL_ALIGNMENT_LEFT, -1, tag_size, Color.WHITE)
		_draw_border(rect)
		return
	# Name ribbon.
	var ribbon_h := 26.0 if compact else 32.0
	var ribbon := Rect2(rect.position.x, rect.end.y - ribbon_h, rect.size.x, ribbon_h)
	var ribbon_box := StyleBoxFlat.new()
	ribbon_box.bg_color = Color(INK, 0.88)
	ribbon_box.corner_radius_bottom_left = RADIUS
	ribbon_box.corner_radius_bottom_right = RADIUS
	draw_style_box(ribbon_box, ribbon)
	var label_size := 15 if compact else 18
	var label_width := font.get_string_size("RANDOM", HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	draw_string(font, Vector2(ribbon.get_center().x - label_width * 0.5, ribbon.get_center().y + label_size * 0.36), "RANDOM", HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color.WHITE)
	_draw_border(rect)


func _draw_border(rect: Rect2) -> void:
	var border := StyleBoxFlat.new()
	border.draw_center = false
	border.set_corner_radius_all(RADIUS)
	border.set_border_width_all(4)
	border.border_color = Color.WHITE if (is_hovered() or has_focus()) and not disabled else INK
	draw_style_box(border, rect)
