class_name Smooth
extends RefCounted
## Smooth-edged filled shapes. Godot fills polygons without antialiasing, so on sharp
## (high-DPI) screens their edges come out stair-stepped, and 2D MSAA does not work in
## the Compatibility renderer the web build uses. Instead, each filled shape gets a thin
## antialiased outline in its own colour, which feathers the edge.

## The feathering outline is about one screen pixel wide: Godot's antialiasing grows
## with the drawing's scale, so a fixed width would go soft wherever things are zoomed
## up (a 6x close-up measured 3 px of blur at 1 unit, 1 px at a pixel-sized width).
const MAX_EDGE := 1.0
const MIN_EDGE := 0.15


## Fills `points` with `color` on `item`, with a smooth edge. See-through fills (shadows,
## glows, gloss) are left as they are: an outline would show as a darker ring on them.
static func fill(item: CanvasItem, shape: Variant, color: Color) -> void:
	var points := PackedVector2Array(shape)
	if points.size() < 3:
		return
	item.draw_colored_polygon(points, color)
	if color.a < 0.99:
		return
	var ring := points.duplicate()
	ring.append(points[0])
	item.draw_polyline(ring, color, edge_width(item), true)


## One screen pixel in `item`'s drawing units.
static func edge_width(item: CanvasItem) -> float:
	if not item.is_inside_tree():
		return MAX_EDGE
	var scale := item.get_global_transform_with_canvas().get_scale().abs()
	var pixels := maxf(scale.x, scale.y) * item.get_viewport().get_final_transform().get_scale().x
	return clampf(1.0 / maxf(pixels, 0.001), MIN_EDGE, MAX_EDGE)


## A filled circle with a crisp, smooth edge (Godot's antialiased circles blur by about
## one drawing unit, which shows when zoomed up). More points for bigger circles.
static func circle(item: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var count := clampi(int(radius * 3.0), 16, 64)
	var points := PackedVector2Array()
	points.resize(count)
	for i in count:
		points[i] = center + Vector2.from_angle(TAU * i / count) * radius
	item.draw_colored_polygon(points, color)
	if color.a < 0.99:
		return
	points.append(points[0])
	item.draw_polyline(points, color, edge_width(item), true)


## A stroke along `points` (`width` wide, round joins, flat ends like Godot's lines) with crisp, smooth
## edges: the stroke's own outline is filled, instead of Godot's antialiased line, whose
## soft edge grows with the zoom. A path that ends where it starts is drawn as a ring.
static func stroke(item: CanvasItem, points: PackedVector2Array, color: Color, width: float) -> void:
	if points.size() < 2:
		return
	if color.a < 0.99 or width < 0.6:
		item.draw_polyline(points, color, width, true)
		return
	if points.size() > 3 and points[0].is_equal_approx(points[points.size() - 1]):
		ring(item, points.slice(0, points.size() - 1), color, width)
		return
	var pieces := Geometry2D.offset_polyline(points, width * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT)
	if _has_hole(pieces):
		item.draw_polyline(points, color, width, true)
		return
	for piece in pieces:
		fill(item, piece, color)


## An outline around the closed shape `points`, `width` wide (centred on its edge). Filled
## as two halves, so neither has a hole in it.
static func ring(item: CanvasItem, points: PackedVector2Array, color: Color, width: float) -> void:
	var outer := Geometry2D.offset_polygon(points, width * 0.5, Geometry2D.JOIN_ROUND)
	var inner := Geometry2D.offset_polygon(points, -width * 0.5, Geometry2D.JOIN_ROUND)
	var drawn := PackedVector2Array()
	var bounds := Rect2(points[0], Vector2.ZERO)
	for p in points:
		bounds = bounds.expand(p)
	bounds = bounds.grow(width + 2.0)
	var mid := bounds.get_center().x
	var halves := [
		PackedVector2Array([bounds.position, Vector2(mid, bounds.position.y), Vector2(mid, bounds.end.y), Vector2(bounds.position.x, bounds.end.y)]),
		PackedVector2Array([Vector2(mid, bounds.position.y), Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(mid, bounds.end.y)]),
	]
	var pieces: Array[PackedVector2Array] = []
	for shape in outer:
		if Geometry2D.is_polygon_clockwise(shape):
			continue
		for half: PackedVector2Array in halves:
			var parts := Geometry2D.intersect_polygons(shape, half)
			for hole in inner:
				if Geometry2D.is_polygon_clockwise(hole):
					continue
				var cut: Array[PackedVector2Array] = []
				for part in parts:
					cut.append_array(Geometry2D.clip_polygons(part, hole))
				parts = cut
			pieces.append_array(parts)
	if _has_hole(pieces):
		var closed := points.duplicate()
		closed.append(points[0])
		item.draw_polyline(closed, color, width, true)
		return
	for piece in pieces:
		fill(item, piece, color)


## An arc stroke (see stroke).
static func arc(item: CanvasItem, center: Vector2, radius: float, from: float, to: float, color: Color, width: float) -> void:
	var count := clampi(int(absf(to - from) * radius * 0.8), 6, 48)
	var points := PackedVector2Array()
	for i in count + 1:
		points.append(center + Vector2.from_angle(lerpf(from, to, float(i) / count)) * radius)
	stroke(item, points, color, width)


static func _has_hole(pieces: Array) -> bool:
	for piece: PackedVector2Array in pieces:
		if Geometry2D.is_polygon_clockwise(piece):
			return true
	return false
