extends Node2D
## Each repeating parallax layer paints one seamless 960 px tile, in the colours of the
## map's theme (MapTheme.palette, set by the arena).

## The grass top stands this far above the ground line, so fighters' shoes sink into it.
const GRASS_RISE := 4.0

enum Layer { CLOUDS, PEAKS, FOREST, GROUND }
@export var layer := Layer.PEAKS
## GROUND only: the walkable surface in this node's space, left to right (see TerrainGenerator).
var surface: PackedVector2Array = TerrainGenerator.flat():
	set(value):
		surface = value
		queue_redraw()
## Colours and styles from MapTheme.palette().
var palette: Dictionary = MapTheme.palette(MapTheme.Id.PEAKS):
	set(value):
		palette = value
		queue_redraw()


func _c(key: String) -> Color:
	return palette[key]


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
				_c("peak")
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
				_c("peak_shade")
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
				_c("peak_cap")
			)
			draw_colored_polygon(
				[Vector2(829, 316), Vector2(801, 388), Vector2(820, 376), Vector2(960, 440)], _c("peak_shade").lightened(0.03)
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
				_c("forest_back")
			)
			for i in range(1, 30):
				var x := i * 32.0
				var y := 540.0 + 17.0 * sin(x * TAU / 960.0)
				var height := 21.0 + fmod(i * 13.0, 28.0)
				_tree(i, x, y, height)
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
				_c("forest_front")
			)
		Layer.GROUND:
			_ground()


func _cloud(at: Vector2, size_factor: float) -> void:
	draw_set_transform(at, 0, Vector2.ONE * size_factor)
	var cloud := _c("cloud")
	draw_circle(Vector2(-35, -4), 15, cloud, true, -1, true)
	draw_circle(Vector2(-9, -15), 26, cloud, true, -1, true)
	draw_circle(Vector2(18, -12), 20, cloud, true, -1, true)
	draw_circle(Vector2(41, -2), 13, cloud, true, -1, true)
	draw_rect(Rect2(-37, -3, 80, 14), cloud)
	draw_line(Vector2(-33, 12), Vector2(45, 12), _c("cloud_shade"), 4, true)


## One tree of the tree line, in the theme's style (pine, snowy pine, cactus, dead tree).
func _tree(i: int, x: float, y: float, height: float) -> void:
	var color := _c("tree")
	match str(palette.get("trees", "pine")):
		"cactus":
			if i % 3 != 0:
				return
			var h := height + 12.0
			draw_rect(Rect2(x - 5, y - h, 10, h + 40), color)
			draw_circle(Vector2(x, y - h), 5, color)
			draw_rect(Rect2(x - 15, y - h * 0.6, 10, 6), color)
			draw_rect(Rect2(x - 15, y - h * 0.85, 6, h * 0.3), color)
			draw_circle(Vector2(x - 12, y - h * 0.85), 3, color)
			draw_rect(Rect2(x + 5, y - h * 0.45, 9, 6), color)
			draw_rect(Rect2(x + 9, y - h * 0.7, 6, h * 0.3), color)
			draw_circle(Vector2(x + 12, y - h * 0.7), 3, color)
		"dead":
			if i % 2 != 0:
				return
			var h := height + 8.0
			draw_line(Vector2(x, y + 30), Vector2(x, y - h), color, 4.0, true)
			draw_line(Vector2(x, y - h * 0.55), Vector2(x - 10, y - h * 0.85), color, 3.0, true)
			draw_line(Vector2(x, y - h * 0.4), Vector2(x + 11, y - h * 0.7), color, 3.0, true)
		_:
			draw_colored_polygon(
				[Vector2(x - 15, y), Vector2(x, y - height), Vector2(x + 15, y), Vector2(x + 15, 580), Vector2(x - 15, 580)],
				color
			)
			if str(palette.get("trees", "")) == "snowpine":
				draw_colored_polygon([Vector2(x - 6, y - height * 0.6), Vector2(x, y - height), Vector2(x + 6, y - height * 0.6)], Color.WHITE)


## Draws the cliffs along `surface`: mist in the chasm, sandstone rock with strata, shaded
## sheer walls, and grass only on the gentle tops (with tufts hanging over cliff edges).
func _ground() -> void:
	var top := surface if surface.size() > 2 else _samples(20.0)
	if top.size() < 2:
		return
	_draw_chasm_mist(top)
	var body := top.duplicate()
	body.append(Vector2(top[top.size() - 1].x, TerrainGenerator.BOTTOM_Y))
	body.append(Vector2(top[0].x, TerrainGenerator.BOTTOM_Y))
	draw_colored_polygon(body, _c("rock"))
	_draw_strata(top)
	for i in top.size() - 1:
		var p := top[i]
		var q := top[i + 1]
		if _is_wall(p, q):
			# Shade a strip just inside the wall face (outward normal points into the open).
			var inward := -(q - p).orthogonal().normalized() * 16.0
			draw_colored_polygon(PackedVector2Array([p, q, q + inward, p + inward]), _c("wall"))
	for i in top.size() - 1:
		var p := top[i]
		var q := top[i + 1]
		if _is_wall(p, q):
			continue
		var depth := 20.0 + 6.0 * absf(sin(p.x * 0.05))
		# The grass stands a little above the ground line, so feet sink into it instead of
		# balancing on its edge (GRASS_RISE).
		var rise := Vector2(0, -GRASS_RISE)
		draw_colored_polygon(PackedVector2Array([p + rise, q + rise, q + Vector2(0, depth), p + Vector2(0, depth)]), _c("top"))
		draw_line(p + rise + Vector2(0, 3.5), q + rise + Vector2(0, 3.5), _c("lip"), 7.0, true)
		# A grass tuft hangs over each cliff edge.
		if i + 2 < top.size() and _is_wall(q, top[i + 2]) and top[i + 2].y > q.y:
			_tuft(q, 1.0)
		if i > 0 and _is_wall(top[i - 1], p) and top[i - 1].y > p.y:
			_tuft(p, -1.0)


func _is_wall(p: Vector2, q: Vector2) -> bool:
	return absf(q.y - p.y) > absf(q.x - p.x) * 1.5


func _tuft(edge: Vector2, toward: float) -> void:
	var points := PackedVector2Array([edge + Vector2(-toward * 6.0, 0), edge + Vector2(toward * 9.0, 2.0), edge + Vector2(toward * 3.0, 16.0), edge + Vector2(-toward * 2.0, 10.0)])
	draw_colored_polygon(points, _c("top"))


## Haze filling each deep stretch of chasm, fading in toward the bottom.
func _draw_chasm_mist(top: PackedVector2Array) -> void:
	var deep := TerrainGenerator.BASE_Y + 300.0
	var start := -1
	for i in top.size():
		var is_deep := top[i].y > deep
		if is_deep and start < 0:
			start = i
		if start >= 0 and (not is_deep or i == top.size() - 1):
			var x0 := top[maxi(start - 1, 0)].x
			var x1 := top[i].x
			var fade := PackedVector2Array([Vector2(x0, 560), Vector2(x1, 560), Vector2(x1, 740), Vector2(x0, 740)])
			draw_polygon(fade, PackedColorArray([Color(_c("mist"), 0.0), Color(_c("mist"), 0.0), Color(_c("mist"), 0.9), Color(_c("mist"), 0.9)]))
			draw_rect(Rect2(x0, 740, x1 - x0, TerrainGenerator.BOTTOM_Y - 740), Color(_c("mist"), 0.9))
			start = -1


## Wavy horizontal rock layers, drawn only where the rock is solid at that height.
func _draw_strata(top: PackedVector2Array) -> void:
	var highest := INF
	for p in top:
		highest = minf(highest, p.y)
	var k := 0
	var y := highest + 46.0
	while y < TerrainGenerator.BOTTOM_Y:
		for i in top.size() - 1:
			var p := top[i]
			var q := top[i + 1]
			if p.y < y - 10.0 and q.y < y - 10.0:
				var wave_p := y + 3.0 * sin(p.x * 0.03 + k)
				var wave_q := y + 3.0 * sin(q.x * 0.03 + k)
				draw_line(Vector2(p.x, wave_p), Vector2(q.x, wave_q), _c("strata"), 3.0, true)
		y += 46.0
		k += 1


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
