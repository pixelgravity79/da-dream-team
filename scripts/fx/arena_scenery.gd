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
	# Each layer is one batched draw (see Smooth.begin): it was hundreds of calls a frame.
	if layer == Layer.GROUND:
		_ground()
		return
	Smooth.begin(self)
	_draw_layer()
	Smooth.end(self)


func _draw_layer() -> void:
	match layer:
		Layer.CLOUDS:
			_cloud(Vector2(160, 150), 0.8)
			_cloud(Vector2(560, 86), 1.2)
			_cloud(Vector2(840, 205), 0.55)
		Layer.PEAKS:
			Smooth.fill(self, 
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
			Smooth.fill(self, 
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
			Smooth.fill(self, 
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
			Smooth.fill(self, 
				[Vector2(829, 316), Vector2(801, 388), Vector2(820, 376), Vector2(960, 440)], _c("peak_shade").lightened(0.03)
			)
		Layer.FOREST:
			Smooth.fill(self, 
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
			var trees: Array[PackedVector2Array] = []
			var caps: Array[PackedVector2Array] = []
			for i in range(1, 30):
				var x := i * 32.0
				var y := 540.0 + 17.0 * sin(x * TAU / 960.0)
				var height := 21.0 + fmod(i * 13.0, 28.0)
				_tree(i, x, y, height, trees, caps)
			_fill_merged(trees, _c("tree"))
			_fill_merged(caps, Color.WHITE)
			Smooth.fill(self, 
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


## A cloud: four puffs and a flat base merged into one shape (one draw instead of six),
## with a shaded underside.
func _cloud(at: Vector2, size_factor: float) -> void:
	var parts: Array[PackedVector2Array] = [
		_circle_points(Vector2(-35, -4), 15), _circle_points(Vector2(-9, -15), 26),
		_circle_points(Vector2(18, -12), 20), _circle_points(Vector2(41, -2), 13),
		PackedVector2Array([Vector2(-37, -3), Vector2(43, -3), Vector2(43, 11), Vector2(-37, 11)]),
	]
	Smooth.flush(self)
	draw_set_transform(at, 0, Vector2.ONE * size_factor)
	_fill_merged(parts, _c("cloud"))
	Smooth.stroke(self, PackedVector2Array([Vector2(-33, 12), Vector2(45, 12)]), _c("cloud_shade"), 4.0)
	Smooth.flush(self)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Scenery is made of many small overlapping shapes; drawn one by one that is hundreds
## of draw calls every frame. Shapes of one colour are merged into a few silhouettes
## first (the same picture, far fewer draws).
func _fill_merged(parts: Array[PackedVector2Array], color: Color) -> void:
	var merged: Array[PackedVector2Array] = []
	for part in parts:
		var shape := part
		var apart: Array[PackedVector2Array] = []
		for other in merged:
			var outers := Geometry2D.merge_polygons(shape, other).filter(func(p: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(p))
			if outers.size() == 1:
				shape = outers[0]
			else:
				apart.append(other)
		apart.append(shape)
		merged = apart
	for shape in merged:
		Smooth.fill(self, shape, color)


static func _circle_points(center: Vector2, radius: float, count: int = 20) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in count:
		points.append(center + Vector2.from_angle(TAU * i / count) * radius)
	return points


static func _rect_points(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


## One tree of the tree line, in the theme's style (pine, snowy pine, cactus, dead tree),
## added to `shapes` (and snowy tops to `caps`) to be merged and drawn together.
func _tree(i: int, x: float, y: float, height: float, shapes: Array[PackedVector2Array], caps: Array[PackedVector2Array]) -> void:
	match str(palette.get("trees", "pine")):
		"cactus":
			if i % 3 != 0:
				return
			var h := height + 12.0
			shapes.append(_rect_points(Rect2(x - 5, y - h, 10, h + 40)))
			shapes.append(_circle_points(Vector2(x, y - h), 5, 12))
			shapes.append(_rect_points(Rect2(x - 15, y - h * 0.6, 10, 6)))
			shapes.append(_rect_points(Rect2(x - 15, y - h * 0.85, 6, h * 0.3)))
			shapes.append(_circle_points(Vector2(x - 12, y - h * 0.85), 3, 10))
			shapes.append(_rect_points(Rect2(x + 5, y - h * 0.45, 9, 6)))
			shapes.append(_rect_points(Rect2(x + 9, y - h * 0.7, 6, h * 0.3)))
			shapes.append(_circle_points(Vector2(x + 12, y - h * 0.7), 3, 10))
		"dead":
			if i % 2 != 0:
				return
			var h := height + 8.0
			for limb: Array in [[Vector2(x, y + 30), Vector2(x, y - h), 4.0], [Vector2(x, y - h * 0.55), Vector2(x - 10, y - h * 0.85), 3.0], [Vector2(x, y - h * 0.4), Vector2(x + 11, y - h * 0.7), 3.0]]:
				shapes.append_array(Geometry2D.offset_polyline(PackedVector2Array([limb[0], limb[1]]), float(limb[2]) * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))
		_:
			shapes.append(PackedVector2Array([Vector2(x - 15, y), Vector2(x, y - height), Vector2(x + 15, y), Vector2(x + 15, 580), Vector2(x - 15, 580)]))
			if str(palette.get("trees", "")) == "snowpine":
				caps.append(PackedVector2Array([Vector2(x - 6, y - height * 0.6), Vector2(x, y - height), Vector2(x + 6, y - height * 0.6)]))


## Draws the cliffs along `surface`: mist in the chasm, sandstone rock with strata, shaded
## sheer walls, and grass only on the gentle tops (with tufts hanging over cliff edges).
func _ground() -> void:
	var top := surface if surface.size() > 2 else _samples(20.0)
	if top.size() < 2:
		return
	_draw_chasm_mist(top)
	# The mist is drawn first, on its own; the rest of the ground is one batched draw.
	Smooth.begin(self)
	var body := top.duplicate()
	body.append(Vector2(top[top.size() - 1].x, TerrainGenerator.BOTTOM_Y))
	body.append(Vector2(top[0].x, TerrainGenerator.BOTTOM_Y))
	Smooth.fill(self, body, _c("rock"))
	_draw_strata(top)
	for i in top.size() - 1:
		var p := top[i]
		var q := top[i + 1]
		if _is_wall(p, q):
			# Shade a strip just inside the wall face (outward normal points into the open).
			var inward := -(q - p).orthogonal().normalized() * 16.0
			Smooth.fill(self, PackedVector2Array([p, q, q + inward, p + inward]), _c("wall"))
	# The grass on each run of gentle ground is one shape with one lip line (drawn
	# segment by segment it was hundreds of draws). It stands GRASS_RISE above the
	# ground line, so feet sink into it instead of balancing on its edge.
	var run := PackedVector2Array()
	for i in top.size() - 1:
		var p := top[i]
		var q := top[i + 1]
		if _is_wall(p, q):
			_grass_run(run)
			run = PackedVector2Array()
			continue
		if run.is_empty():
			run.append(p)
		run.append(q)
		# A grass tuft hangs over each cliff edge.
		if i + 2 < top.size() and _is_wall(q, top[i + 2]) and top[i + 2].y > q.y:
			_tuft(q, 1.0)
		if i > 0 and _is_wall(top[i - 1], p) and top[i - 1].y > p.y:
			_tuft(p, -1.0)
	_grass_run(run)
	Smooth.end(self)


## One run of grass along `run` (ground-line points): the green band and its light lip.
func _grass_run(run: PackedVector2Array) -> void:
	if run.size() < 2:
		return
	var rise := Vector2(0, -GRASS_RISE)
	var band := PackedVector2Array()
	var lip := PackedVector2Array()
	for p in run:
		band.append(p + rise)
		lip.append(p + rise + Vector2(0, 3.5))
	for k in range(run.size() - 1, -1, -1):
		var p := run[k]
		band.append(p + Vector2(0, 20.0 + 6.0 * absf(sin(p.x * 0.05))))
	Smooth.fill(self, band, _c("top"))
	Smooth.stroke(self, lip, _c("lip"), 7.0)


func _is_wall(p: Vector2, q: Vector2) -> bool:
	return absf(q.y - p.y) > absf(q.x - p.x) * 1.5


func _tuft(edge: Vector2, toward: float) -> void:
	var points := PackedVector2Array([edge + Vector2(-toward * 6.0, 0), edge + Vector2(toward * 9.0, 2.0), edge + Vector2(toward * 3.0, 16.0), edge + Vector2(-toward * 2.0, 10.0)])
	Smooth.fill(self, points, _c("top"))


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
		# Each band is drawn as long lines (runs under the rock), not segment by segment.
		var line := PackedVector2Array()
		for i in top.size() - 1:
			var p := top[i]
			var q := top[i + 1]
			if p.y < y - 10.0 and q.y < y - 10.0:
				if line.is_empty():
					line.append(Vector2(p.x, y + 3.0 * sin(p.x * 0.03 + k)))
				line.append(Vector2(q.x, y + 3.0 * sin(q.x * 0.03 + k)))
			elif line.size() >= 2:
				Smooth.stroke(self, line, _c("strata"), 3.0)
				line = PackedVector2Array()
			else:
				line = PackedVector2Array()
		if line.size() >= 2:
			Smooth.stroke(self, line, _c("strata"), 3.0)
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
