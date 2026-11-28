extends Node2D
## Each repeating parallax layer paints one seamless 960 px tile.

enum Layer { CLOUDS, PEAKS, FOREST, GROUND }
@export var layer := Layer.PEAKS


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


func _ground() -> void:
	# Local y = -60 is the actual collision surface.
	draw_rect(Rect2(-1800, -60, 3600, 660), Color("#ae6861"))
	for i in range(36):
		var x := -1800 + i * 100
		var dip := 30 + (i * 13) % 28
		draw_colored_polygon(
			[
				Vector2(x, -48),
				Vector2(x + 100, -48),
				Vector2(x + 84, -18),
				Vector2(x + 42, dip),
				Vector2(x + 14, dip - 12)
			],
			Color("#d78d67")
		)
		draw_colored_polygon(
			[Vector2(x + 42, dip), Vector2(x + 84, -18), Vector2(x + 61, 25)], Color("#bb775f")
		)
		draw_colored_polygon(
			[
				Vector2(x, -60),
				Vector2(x + 100, -60),
				Vector2(x + 100, -38),
				Vector2(x + 68, -34),
				Vector2(x + 53, -25),
				Vector2(x + 41, -34),
				Vector2(x, -38)
			],
			Color("#4d9268")
		)
		draw_line(Vector2(x + 12, 70 + dip), Vector2(x + 47, 63 + dip), Color("#935c59"), 4, true)
	draw_rect(Rect2(-1800, -60, 3600, 8), Color("#bce481"))
