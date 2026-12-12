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


## Batching. Every shape drawn on its own is a separate draw call, and on phones each
## call costs real time (the fighters and scenery were well over a thousand a frame).
## Between begin(item) and end(item), every fill, circle, stroke and ring on `item` is
## collected into ONE triangle list (in drawing order, so layering is unchanged) and
## sent as a single draw call. The smooth edge is built in: a one-pixel strip around
## each opaque shape fading from its colour to clear. Call flush(item) before drawing
## anything else on the item (a texture, text, a transform change), to keep the order.
static var _batches: Dictionary = {}


## `soft`: see-through shapes get the smooth edge too (their fading strip lies outside the
## shape, so it never darkens the shape itself). Off by default, for drawings where
## see-through pieces meet edge to edge (a ring's two halves would show their seam).
static func begin(item: CanvasItem, soft: bool = false) -> void:
	_batches[item.get_instance_id()] = _Batch.new(edge_width(item))
	_batches[item.get_instance_id()].soft = soft


static func flush(item: CanvasItem) -> void:
	var batch: _Batch = _batches.get(item.get_instance_id())
	if batch != null:
		batch.send(item)


static func end(item: CanvasItem) -> void:
	flush(item)
	_batches.erase(item.get_instance_id())


## Takes the triangles collected on `item` since the last flush without drawing them, so
## a drawing that never changes can be kept and drawn again with replay.
static func take(item: CanvasItem) -> Array:
	var batch := _batch_of(item)
	if batch == null:
		return []
	var taken := [batch.points, batch.colors, batch.indices]
	batch.points = PackedVector2Array()
	batch.colors = PackedColorArray()
	batch.indices = PackedInt32Array()
	return taken


## Draws triangles kept with take (into the batch if there is one).
static func replay(item: CanvasItem, taken: Array) -> void:
	if taken.size() < 3 or (taken[2] as PackedInt32Array).is_empty():
		return
	var batch := _batch_of(item)
	if batch != null:
		batch.add_triangles(taken[0], taken[1], taken[2])
	else:
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), taken[2], taken[0], taken[1])


static func _batch_of(item: CanvasItem) -> _Batch:
	return _batches.get(item.get_instance_id())


## Fills `points` with no smooth edge (shading inside a shape, shadows).
static func fill_flat(item: CanvasItem, shape: Variant, color: Color) -> void:
	var points := PackedVector2Array(shape)
	if points.size() < 3:
		return
	var batch := _batch_of(item)
	if batch != null and batch.add(points, color, false):
		return
	if batch != null:
		batch.send(item)
	item.draw_colored_polygon(points, color)


## Fills `points` with a colour per corner (a gradient), no smooth edge.
static func fill_colors(item: CanvasItem, shape: Variant, corner_colors: PackedColorArray) -> void:
	var points := PackedVector2Array(shape)
	if points.size() < 3 or corner_colors.size() != points.size():
		return
	var batch := _batch_of(item)
	if batch != null and batch.add_colored(points, corner_colors):
		return
	if batch != null:
		batch.send(item)
	item.draw_polygon(points, corner_colors)


## A flat ring (annulus) from `inner` to `outer` radius, as one strip of triangles: cheap
## to build every frame, unlike a wide stroked arc.
static func band(item: CanvasItem, center: Vector2, inner: float, outer: float, color: Color, segments: int = 64) -> void:
	var points := PackedVector2Array()
	var corner_colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in segments:
		var direction := Vector2.from_angle(TAU * i / segments)
		points.append(center + direction * inner)
		points.append(center + direction * outer)
		corner_colors.append(color)
		corner_colors.append(color)
		var a := i * 2
		var b := ((i + 1) % segments) * 2
		indices.append_array([a, a + 1, b + 1, a, b + 1, b])
	var batch := _batch_of(item)
	if batch != null:
		batch.add_triangles(points, corner_colors, indices)
		return
	RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), indices, points, corner_colors)


## Fills `points` with `color` on `item`, with a smooth edge. See-through fills (shadows,
## glows, gloss) are left as they are: an outline would show as a darker ring on them.
static func fill(item: CanvasItem, shape: Variant, color: Color) -> void:
	var points := PackedVector2Array(shape)
	if points.size() < 3:
		return
	var batch := _batch_of(item)
	if batch != null:
		if batch.add(points, color, color.a >= 0.99 or batch.soft):
			return
		# A shape the batch cannot cut into triangles: drawn on its own, in order.
		batch.send(item)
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
	if _batch_of(item) != null:
		fill(item, points, color)
		return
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
	var batched := _batch_of(item) != null
	if (color.a < 0.99 or width < 0.6) and not batched:
		item.draw_polyline(points, color, width, true)
		return
	if points.size() > 3 and points[0].is_equal_approx(points[points.size() - 1]):
		ring(item, points.slice(0, points.size() - 1), color, width)
		return
	var pieces := Geometry2D.offset_polyline(points, width * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT)
	if _has_hole(pieces) or pieces.is_empty():
		flush(item)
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
		flush(item)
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


## One item's collected triangles (see begin).
class _Batch:
	var edge := 1.0
	var soft := false
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func _init(edge_width: float) -> void:
		edge = edge_width

	## Adds a filled polygon (and its fading edge strip). False if it cannot be cut into
	## triangles (then it is drawn on its own).
	func add(shape: PackedVector2Array, color: Color, feather: bool) -> bool:
		var cut := Geometry2D.triangulate_polygon(shape)
		if cut.is_empty():
			return false
		var count := shape.size()
		var first := points.size()
		points.append_array(shape)
		for i in count:
			colors.append(color)
		for index in cut:
			indices.append(first + index)
		if not feather:
			return true
		# The edge strip: each corner pushed out one pixel, faded to clear.
		var outward := -1.0 if Geometry2D.is_polygon_clockwise(shape) else 1.0
		var clear := Color(color, 0.0)
		var rim := points.size()
		for i in count:
			var before := shape[(i - 1 + count) % count]
			var here := shape[i]
			var after := shape[(i + 1) % count]
			var normal := ((here - before).orthogonal().normalized() + (after - here).orthogonal().normalized())
			normal = normal.normalized() if normal.length_squared() > 0.0001 else (here - before).orthogonal().normalized()
			points.append(here + normal * outward * edge)
			colors.append(clear)
		for i in count:
			var j := (i + 1) % count
			indices.append_array([first + i, first + j, rim + j, first + i, rim + j, rim + i])
		return true

	## Adds a polygon with a colour per corner (no edge strip).
	func add_colored(shape: PackedVector2Array, corner_colors: PackedColorArray) -> bool:
		var cut := Geometry2D.triangulate_polygon(shape)
		if cut.is_empty():
			return false
		add_triangles(shape, corner_colors, cut)
		return true

	## Adds ready-made triangles (indices into `shape`).
	func add_triangles(shape: PackedVector2Array, corner_colors: PackedColorArray, cut: PackedInt32Array) -> void:
		var first := points.size()
		points.append_array(shape)
		colors.append_array(corner_colors)
		for index in cut:
			indices.append(first + index)

	func send(item: CanvasItem) -> void:
		if indices.is_empty():
			return
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), indices, points, colors)
		points = PackedVector2Array()
		colors = PackedColorArray()
		indices = PackedInt32Array()
