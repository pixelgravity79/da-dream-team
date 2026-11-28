extends Node2D

const INK := Color("#253048")

var weapon: WeaponData:
	set(value):
		weapon = value
		queue_redraw()


func _draw() -> void:
	if weapon == null:
		return
	var body := weapon.primary_color
	var trim := weapon.accent_color
	match weapon.special_type:
		WeaponData.SpecialType.DASH_BOOST:
			draw_line(Vector2(-17, 8), Vector2(3, -2), INK, 8, true)
			draw_line(Vector2(-17, 8), Vector2(3, -2), trim, 5, true)
			draw_circle(Vector2(5, -2), 12, INK, true, -1, true)
			draw_circle(Vector2(5, -2), 10, body, true, -1, true)
			draw_arc(Vector2(5, -2), 7, PI, 1.65 * PI, 12, Color.WHITE, 2, true)
			draw_circle(Vector2(5, -2), 3, INK, true, -1, true)
		WeaponData.SpecialType.TRIPLE_SPLIT:
			draw_circle(Vector2.ZERO, 17, Color(body, 0.25), true, -1, true)
			draw_circle(Vector2.ZERO, 12, trim, true, -1, true)
			draw_circle(Vector2.ZERO, 9, body, true, -1, true)
			draw_colored_polygon(
				[
					Vector2(4, -10),
					Vector2(-6, 1),
					Vector2(-1, 1),
					Vector2(-4, 10),
					Vector2(7, -2),
					Vector2(2, -2)
				],
				Color.WHITE
			)
		WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
			var deck := PackedVector2Array(
				[Vector2(-19, -5), Vector2(-11, -1), Vector2(10, -1), Vector2(19, -6)]
			)
			for x in [-10, 10]:
				draw_circle(Vector2(x, 6), 4.5, INK, true, -1, true)
				draw_circle(Vector2(x, 6), 2, trim, true, -1, true)
			draw_polyline(deck, INK, 8, true)
			draw_polyline(deck, body, 5, true)
			draw_line(Vector2(-5, -1), Vector2(4, -1), trim, 3, true)
		WeaponData.SpecialType.VERTICAL_DROP:
			var hooks := PackedVector2Array(
				[Vector2(-15, 1), Vector2(-12, 9), Vector2(0, 14), Vector2(12, 9), Vector2(15, 1)]
			)
			draw_polyline(hooks, INK, 7, true)
			draw_polyline(hooks, body, 4, true)
			draw_line(Vector2(0, -10), Vector2(0, 13), INK, 7, true)
			draw_line(Vector2(0, -10), Vector2(0, 13), body, 4, true)
			draw_line(Vector2(-8, -5), Vector2(8, -5), trim, 3, true)
			draw_arc(Vector2(0, -14), 4, 0, TAU, 18, INK, 3, true)
			for side in [-1, 1]:
				draw_colored_polygon(
					[Vector2(17 * side, -3), Vector2(17 * side, 6), Vector2(9 * side, 4)], body
				)
