class_name AchievementToast
extends Control
## "ACHIEVEMENT UNLOCKED" banner: drops in at the top centre with a trophy, shines,
## waits, then slides back up and frees itself.

const INK := Color(0.08, 0.1, 0.16, 1)
const GOLD := Color(1.0, 0.82, 0.2)
const SHOW_TIME := 2.8

## Where it rests (px from the top). The tracker raises it into the top cinema bar at the
## end of a match so it never covers the KO! or the victory card.
var rest_y := 108.0
var _entry: Dictionary
var _time := 0.0
var _sfx: UiSfx


func play(entry: Dictionary) -> void:
	_entry = entry
	custom_minimum_size = Vector2(440, 78)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sfx = UiSfx.new()
	add_child(_sfx)
	_sfx.play.call_deferred(UiSfx.Cue.PICK)


func _process(delta: float) -> void:
	# Real time, even while the finishing blow is in slow motion.
	_time += delta / maxf(Engine.time_scale, 0.01)
	# Slide in, wait, slide out (real time: this also runs during slow motion).
	var drop := minf(_time / 0.3, 1.0)
	var lift := clampf((_time - SHOW_TIME) / 0.3, 0.0, 1.0)
	var show := (1.0 - pow(1.0 - drop, 3.0)) - lift * lift
	position = Vector2((get_viewport_rect().size.x - size.x) * 0.5, lerpf(-size.y - 10.0, rest_y, show))
	queue_redraw()
	if _time > SHOW_TIME + 0.35:
		queue_free()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0.3)
	shadow.set_corner_radius_all(18)
	draw_style_box(shadow, Rect2(rect.position + Vector2(0, 6), rect.size))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.12, 0.14, 0.22)
	box.border_color = GOLD
	box.set_border_width_all(4)
	box.set_corner_radius_all(18)
	draw_style_box(box, rect)
	# A shine sweeping across.
	var sweep := fposmod(_time * 1.2, 2.2) - 0.6
	var x := rect.position.x + rect.size.x * sweep
	var shine := PackedVector2Array([Vector2(x, 4), Vector2(x + 30, 4), Vector2(x + 10, rect.size.y - 4), Vector2(x - 20, rect.size.y - 4)])
	var clipped := Geometry2D.intersect_polygons(shine, PackedVector2Array([Vector2(4, 4), Vector2(rect.size.x - 4, 4), Vector2(rect.size.x - 4, rect.size.y - 4), Vector2(4, rect.size.y - 4)]))
	for piece in clipped:
		draw_colored_polygon(piece, Color(1, 1, 1, 0.08))
	draw_trophy(self, Vector2(44, rect.size.y * 0.5), 26.0, true)
	var font := get_theme_default_font()
	draw_string(font, Vector2(84, 30), str(_entry.get("header", "ACHIEVEMENT UNLOCKED")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
	draw_string_outline(font, Vector2(84, 58), str(_entry.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 5, INK)
	draw_string(font, Vector2(84, 58), str(_entry.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)


## A cartoon trophy cup centred at `center`, `size` px tall. Grey when not earned.
static func draw_trophy(item: CanvasItem, center: Vector2, size: float, earned: bool) -> void:
	var gold := GOLD if earned else Color(0.55, 0.58, 0.65)
	var dark := gold.darkened(0.3)
	var s := size / 26.0
	var c := center + Vector2(0, -2 * s)
	# Handles.
	item.draw_arc(c + Vector2(-10 * s, -5 * s), 6 * s, PI * 0.5, PI * 1.5, 12, INK, 6 * s, true)
	item.draw_arc(c + Vector2(10 * s, -5 * s), 6 * s, -PI * 0.5, PI * 0.5, 12, INK, 6 * s, true)
	item.draw_arc(c + Vector2(-10 * s, -5 * s), 6 * s, PI * 0.5, PI * 1.5, 12, gold, 3 * s, true)
	item.draw_arc(c + Vector2(10 * s, -5 * s), 6 * s, -PI * 0.5, PI * 0.5, 12, gold, 3 * s, true)
	# Cup, stem, base.
	var cup := PackedVector2Array([c + Vector2(-12, -13) * s, c + Vector2(12, -13) * s, c + Vector2(9, 0) * s, c + Vector2(3, 5) * s, c + Vector2(-3, 5) * s, c + Vector2(-9, 0) * s])
	var outline := PackedVector2Array([c + Vector2(-14.5, -15.5) * s, c + Vector2(14.5, -15.5) * s, c + Vector2(11.5, 1.5) * s, c + Vector2(4.5, 7.5) * s, c + Vector2(-4.5, 7.5) * s, c + Vector2(-11.5, 1.5) * s])
	item.draw_colored_polygon(outline, INK)
	item.draw_colored_polygon(cup, gold)
	item.draw_rect(Rect2(c + Vector2(-4, 4) * s, Vector2(8, 7) * s), INK)
	item.draw_rect(Rect2(c + Vector2(-2, 4) * s, Vector2(4, 6) * s), dark)
	item.draw_rect(Rect2(c + Vector2(-10, 10) * s, Vector2(20, 7) * s), INK)
	item.draw_rect(Rect2(c + Vector2(-8, 11.5) * s, Vector2(16, 4) * s), gold)
	if earned:
		item.draw_line(c + Vector2(-7, -10) * s, c + Vector2(-5, -2) * s, Color(1, 1, 1, 0.6), 2.0 * s, true)
