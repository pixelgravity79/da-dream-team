extends Node2D
## Each repeating parallax layer paints one seamless 960 px tile.

enum Layer { CLOUDS, PEAKS, FOREST, GROUND }
@export var layer := Layer.PEAKS
## GROUND only: the walkable surface in this node's space, left to right (see TerrainGenerator).
var surface: PackedVector2Array = TerrainGenerator.flat():
	set(value):
		surface = value
		queue_redraw()


func _draw() -> void:
	match layer:
		Layer.CLOUDS:
			_cloud(Vector2(160, 150), 0.8)
			_cloud(Vector2(560, 86), 1.2)
			_cloud(Vector2(840, 205), 0.55)
		Layer.PEAKS:
			draw_colored_polygon(
				[
					Vector2(0, 440),
					Vector2(100, 368),
					Vector2(182, 396),
					Vector2(354, 213),
					Vector2(459, 339),
					Vector2(528, 302),
					Vector2(704, 427),
					Vector2(829, 316),
					Vector2(960, 440),
					Vector2(960, 900),
					Vector2(0, 900)
				],
				Color("#92b8c6")
			)
			draw_colored_polygon(
				[
					Vector2(354, 213),
					Vector2(321, 303),
					Vector2(345, 287),
					Vector2(367, 297),
					Vector2(383, 285),
					Vector2(459, 339)
				],
				Color("#739daf")
			)
			draw_colored_polygon(
				[
					Vector2(297, 273),
					Vector2(354, 213),
					Vector2(398, 266),
					Vector2(371, 255),
					Vector2(361, 265),
					Vector2(345, 250),
					Vector2(333, 266),
					Vector2(326, 260)
				],
				Color("#edf2dd")
			)
			draw_colored_polygon(
				[Vector2(829, 316), Vector2(801, 388), Vector2(820, 376), Vector2(960, 440)], Color("#769eae")
			)
		Layer.FOREST:
			draw_colored_polygon(
				[
					Vector2(0, 511),
					Vector2(116, 465),
					Vector2(263, 493),
					Vector2(378, 455),
					Vector2(542, 496),
					Vector2(691, 457),
					Vector2(834, 483),
					Vector2(960, 511),
					Vector2(960, 900),
					Vector2(0, 900)
				],
				Color("#73a99b")
			)
			for i in range(1, 30):
				var x := i * 32.0
				var y := 540.0 + 17.0 * sin(x * TAU / 960.0)
				var height := 21.0 + fmod(i * 13.0, 28.0)
				draw_colored_polygon(
					[
						Vector2(x - 15, y),
						Vector2(x, y - height),
						Vector2(x + 15, y),
						Vector2(x + 15, 580),
						Vector2(x - 15, 580)
					],
					Color("#538c82")
				)
			draw_colored_polygon(
				[
					Vector2(0, 536),
					Vector2(240, 553),
					Vector2(530, 532),
					Vector2(710, 518),
					Vector2(960, 536),
					Vector2(960, 900),
					Vector2(0, 900)
				],
				Color("#538c82")
			)
		Layer.GROUND:
			_ground()


func _cloud(at: Vector2, size_factor: float) -> void:
	draw_set_transform(at, 0, Vector2.ONE * size_factor)
	var cloud := Color("#fff7dd")
	draw_circle(Vector2(-35, -4), 15, cloud, true, -1, true)
	draw_circle(Vector2(-9, -15), 26, cloud, true, -1, true)
	draw_circle(Vector2(18, -12), 20, cloud, true, -1, true)
	draw_circle(Vector2(41, -2), 13, cloud, true, -1, true)
	draw_rect(Rect2(-37, -3, 80, 14), cloud)
	draw_line(Vector2(-33, 12), Vector2(45, 12), Color("#d3e7df"), 4, true)


## Draws the ground along `surface`: grass on top, a band of lighter rock, then dirt.
## Bands are offset straight down from the surface, so they follow any hill shape.
func _ground() -> void:
	var top := _samples(20.0)
	if top.size() < 2:
		return
	var first := top[0]
	var last := top[top.size() - 1]
	var dirt := top.duplicate()
	dirt.append(Vector2(last.x, TerrainGenerator.BOTTOM_Y))
	dirt.append(Vector2(first.x, TerrainGenerator.BOTTOM_Y))
	draw_colored_polygon(dirt, Color("#ae6861"))
	draw_colored_polygon(_band(top, 12.0, func(px: float) -> float: return 40.0 + 18.0 * absf(sin(px * 0.031))), Color("#d78d67"))
	# Shadowed chunks and cracks every 100 px, as on the old flat ground.
	var x := ceilf(first.x / 100.0) * 100.0
	var i := 0
	while x + 100.0 <= last.x:
		var dip := 30.0 + float((i * 13) % 28)
		draw_colored_polygon(
			PackedVector2Array([_below(x + 42, dip + 60), _below(x + 84, 42), _below(x + 61, 85)]), Color("#bb775f")
		)
		draw_line(_below(x + 12, 130 + dip), _below(x + 47, 123 + dip), Color("#935c59"), 4, true)
		x += 100.0
		i += 1
	draw_colored_polygon(_band(top, 0.0, func(px: float) -> float: return 22.0 + 9.0 * absf(sin(px * 0.047))), Color("#4d9268"))
	var lip := top.duplicate()
	for j in lip.size():
		lip[j].y += 3.5
	draw_polyline(lip, Color("#bce481"), 7.0, true)


## Surface points every `step` px (works for the 2-point flat ground too).
func _samples(step: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if surface.size() < 2:
		return points
	var x := surface[0].x
	var end := surface[surface.size() - 1].x
	while x < end:
		points.append(Vector2(x, TerrainGenerator.surface_y(surface, x)))
		x += step
	points.append(Vector2(end, TerrainGenerator.surface_y(surface, end)))
	return points


## A strip hanging below the surface: from `start` px deep down to start + thickness(x).
func _band(top: PackedVector2Array, start: float, thickness: Callable) -> PackedVector2Array:
	var band := PackedVector2Array()
	for p in top:
		band.append(p + Vector2(0, start))
	for j in range(top.size() - 1, -1, -1):
		var p := top[j]
		band.append(p + Vector2(0, start + float(thickness.call(p.x))))
	return band


## The point `depth` px below the ground at `x`.
func _below(x: float, depth: float) -> Vector2:
	return Vector2(x, TerrainGenerator.surface_y(surface, x) + depth)
