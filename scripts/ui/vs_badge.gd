class_name VsBadge
extends Control
## The big "VS" between the two fighters: a turning yellow starburst with a beat.

const INK := Color(0.08, 0.1, 0.16, 1)

var _time := 0.0
## Extra size for a moment after a pick.
var _kick := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func kick() -> void:
	_kick = 1.0


func _process(delta: float) -> void:
	_time += delta
	_kick = maxf(0.0, _kick - delta * 3.5)
	queue_redraw()


func _draw() -> void:
	var radius := minf(size.x, size.y) * 0.5 - 4.0
	if radius < 8.0:
		return
	var center := size * 0.5
	var beat := 1.0 + 0.05 * pow(maxf(0.0, sin(_time * 4.0)), 8.0) + 0.18 * _kick
	draw_burst(self, center, radius * beat, _time * 0.4, Color(1.0, 0.84, 0.18))
	var font := get_theme_default_font()
	var font_size := int(radius * 0.78 * beat)
	var width := font.get_string_size("VS", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := center + Vector2(-width * 0.5, font_size * 0.36)
	draw_string_outline(font, at + Vector2(0, 4), "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, int(font_size * 0.22), INK)
	draw_string_outline(font, at, "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, int(font_size * 0.22), INK)
	draw_string(font, at, "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.98, 0.3, 0.22))


## A spiky comic-book burst with an ink outline.
static func draw_burst(item: CanvasItem, center: Vector2, radius: float, turn: float, color: Color) -> void:
	var spikes := 14
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in spikes * 2:
		var a := turn + TAU * i / (spikes * 2)
		var r := radius if i % 2 == 0 else radius * 0.7
		outer.append(center + Vector2.from_angle(a) * (r + 5.0))
		inner.append(center + Vector2.from_angle(a) * r)
	item.draw_colored_polygon(outer, INK)
	item.draw_colored_polygon(inner, color)
	item.draw_circle(center, radius * 0.56, color.lightened(0.3))
