class_name FighterArt
extends Node2D

const INK := Color("#233046")
const CREAM := Color("#fff4dc")
const STEEL := Color("#aebfd1")
## The ink outline's width around each shape.
const OUTLINE := 2.6
## Photo heads are an oversized "bobblehead" oval around the head hitbox
## (0, -108, r 20). With the 10 px projectile radius, shots register out to
## r 30, which covers nearly all of this oval.
const PHOTO_HEAD_CENTER := Vector2(0, -112)
const PHOTO_HEAD_SIZE := Vector2(54, 68)
const PHOTO_OUTLINE_SEGMENTS := 48
## The body's outline before rounding (shared with the hitbox, so hits match the picture).
const TORSO_POINTS: Array[Vector2] = [
	Vector2(-14, -92), Vector2(12, -92), Vector2(21, -82), Vector2(20, -56),
	Vector2(18, -33), Vector2(-19, -33), Vector2(-22, -56), Vector2(-24, -76),
]
## Legs and shoes as one outline (hitbox only; the top tucks under the body).
const LEGS_POINTS: Array[Vector2] = [
	Vector2(-18, -40), Vector2(17, -40), Vector2(17.5, -11), Vector2(24, -5),
	Vector2(23, 1), Vector2(-22, 1), Vector2(-21, -6), Vector2(-18, -11),
]


## Hitbox outlines in art space (facing right, feet at the origin), traced from what is
## drawn: the photo head's oval, the rounded body, the legs and shoes.
static func head_outline() -> PackedVector2Array:
	var half := PHOTO_HEAD_SIZE * 0.5
	var points := PackedVector2Array()
	for i in 28:
		var t := TAU * float(i) / 28.0
		points.append(PHOTO_HEAD_CENTER + Vector2(cos(t) * half.x, sin(t) * half.y))
	return points


static func body_outline() -> PackedVector2Array:
	return rounded(PackedVector2Array(TORSO_POINTS), 2)


## The throwing arm (sleeve and hand) at `angle`, from the shoulder: a capsule.
static func arm_outline(angle: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var radius := 7.0
	var hand := Vector2(23, 2)
	var along := hand.angle()
	for i in 9:
		points.append(hand + Vector2.from_angle(along - PI * 0.5 + PI * i / 8.0) * radius)
	for i in 9:
		points.append(Vector2.from_angle(along + PI * 0.5 + PI * i / 8.0) * radius)
	var shoulder := Vector2(6, -78)
	for i in points.size():
		points[i] = shoulder + points[i].rotated(angle)
	return points


static func legs_outline() -> PackedVector2Array:
	return rounded(PackedVector2Array(LEGS_POINTS), 1)

var character: CharacterData:
	set(value):
		character = value
		queue_redraw()
		if _arm != null:
			_arm.queue_redraw()
## Standing on the ground: soft contact shadows under the shoes.
var grounded := false:
	set(value):
		if value != grounded:
			grounded = value
			queue_redraw()
## How far below the feet the ground is under each shoe (back foot, front foot), so on
## a slope the downhill leg reaches down to it instead of dangling.
var foot_drop := Vector2.ZERO:
	set(value):
		if value.distance_to(foot_drop) > 0.2:
			foot_drop = value
			queue_redraw()
var arm_angle := 0.25:
	set(value):
		arm_angle = value
		if _arm != null:
			_arm.rotation = value
## The arm's layer (see _draw_arm), in front of the rest of the fighter. Off: the arm is
## drawn somewhere else (a cached picture of the body with a live arm over it).
var _arm: Node2D
var show_arm := true:
	set(value):
		show_arm = value
		if _arm != null:
			_arm.visible = value


func _init() -> void:
	_arm = Node2D.new()
	_arm.name = "ShoulderLayer"
	_arm.position = Vector2(6, -78)
	_arm.rotation = arm_angle
	_arm.draw.connect(func() -> void: _draw_arm(_arm))
	add_child(_arm)
	# Photo heads are drawn far below their source size; mipmaps keep them smooth.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Fills `points` with an ink outline. The corners are rounded off first (`smooth`
## rounds of corner cutting; 0 keeps them sharp, e.g. for a lightning bolt).
## Drawn as the ink shape (grown by half the outline) with the colour shape (shrunk by
## half) on top: the same look as a fill plus an outline, in about half the draw calls.
## Returns the colour shape, so shading drawn into it stays inside the outline.
func _patch(points: PackedVector2Array, fill: Color, smooth: int = 3) -> PackedVector2Array:
	var shape := rounded(points, smooth)
	for outer in Geometry2D.offset_polygon(shape, OUTLINE * 0.5, Geometry2D.JOIN_ROUND):
		if not Geometry2D.is_polygon_clockwise(outer):
			Smooth.fill(self, outer, INK)
	var inner := shape
	for piece in Geometry2D.offset_polygon(shape, -OUTLINE * 0.5, Geometry2D.JOIN_ROUND):
		if not Geometry2D.is_polygon_clockwise(piece):
			inner = piece
			break
	Smooth.fill(self, inner, fill)
	return inner


## Like _patch, with a thinner outline (`line` wide): for small pieces sewn onto the
## clothes (pockets, cuffs, tabs), where the full outline would swallow them.
func _panel(points: PackedVector2Array, fill: Color, smooth: int = 2, line: float = 1.2) -> PackedVector2Array:
	var shape := rounded(points, smooth)
	for outer in Geometry2D.offset_polygon(shape, line * 0.5, Geometry2D.JOIN_ROUND):
		if not Geometry2D.is_polygon_clockwise(outer):
			Smooth.fill(self, outer, INK)
	var inner := shape
	for piece in Geometry2D.offset_polygon(shape, -line * 0.5, Geometry2D.JOIN_ROUND):
		if not Geometry2D.is_polygon_clockwise(piece):
			inner = piece
			break
	Smooth.fill(self, inner, fill)
	return inner


## Chaikin corner cutting on a closed outline: each round replaces every corner with two
## points a quarter of the way along its edges, so the shape comes out soft and round.
static func rounded(points: PackedVector2Array, rounds: int) -> PackedVector2Array:
	var shape := points
	for _round in rounds:
		var next := PackedVector2Array()
		var count := shape.size()
		for i in count:
			var p := shape[i]
			var q := shape[(i + 1) % count]
			next.append(p.lerp(q, 0.25))
			next.append(p.lerp(q, 0.75))
		shape = next
	return shape


## A lighter left side and a darker right side on a filled shape, so it looks round.
## Soft gradients, not hard bands: the light fades in towards the left edge (from a little
## past `left`), the shadow towards the right edge (from a little before `right`).
func _shade(shape: PackedVector2Array, left: float, right: float, light: Color, dark: Color) -> void:
	var lo := INF
	var hi := -INF
	for p in shape:
		lo = minf(lo, p.x)
		hi = maxf(hi, p.x)
	_soft_side(shape, lo, minf(left + 3.0, (lo + hi) * 0.5), light)
	_soft_side(shape, hi, maxf(right - 3.0, (lo + hi) * 0.5), dark)


## Lays `color` over the part of `shape` between `edge` and `inner` (x), fully at the
## edge and fading to nothing at `inner`: a straight gradient whatever the triangles.
func _soft_side(shape: PackedVector2Array, edge: float, inner: float, color: Color) -> void:
	if absf(edge - inner) < 0.5:
		return
	var far := edge + signf(edge - inner) * 50.0
	var region := PackedVector2Array([Vector2(inner, -400), Vector2(far, -400), Vector2(far, 400), Vector2(inner, 400)])
	for piece in Geometry2D.intersect_polygons(shape, region):
		if Geometry2D.is_polygon_clockwise(piece):
			continue
		var colors := PackedColorArray()
		for p in piece:
			colors.append(Color(color, clampf((p.x - inner) / (edge - inner), 0.0, 1.0)))
		Smooth.fill_colors(self, piece, colors)


func _draw() -> void:
	if character == null:
		return
	# Everything below is one batched draw (see Smooth.begin), split only around the photo.
	# Soft: creases, shading and other see-through details get smooth edges too.
	Smooth.begin(self, true)
	_draw_fighter()
	Smooth.end(self)


func _draw_fighter() -> void:
	var body := character.body_color
	var trim := character.accent_color
	var skin := character.head_color
	var id := character.fighter_id
	var face := character.face_texture
	if id == "nova_spark" and face == null:
		_patch(
			[
				Vector2(-9, -89),
				Vector2(-22, -79),
				Vector2(-29, -51),
				Vector2(-42, -29),
				Vector2(-24, -32),
				Vector2(-18, -27),
				Vector2(2, -51)
			],
			Color("#9659cb"),
			2
		)
	if id == "hat_expert":
		_draw_hood(body)
	elif id == "rico_skater":
		_draw_hood(body)
	var pants := _trouser_color(id, body)
	if grounded:
		# Soft contact shadows where the shoes meet the ground.
		for foot in [[-13.0, foot_drop.x], [11.0, foot_drop.y]]:
			_ellipse(Vector2(foot[0] + 2.0, 1.5 + foot[1]), Vector2(15.0, 3.6), Color(0.05, 0.08, 0.06, 0.28))
			_ellipse(Vector2(foot[0] + 2.0, 1.5 + foot[1]), Vector2(10.0, 2.2), Color(0.05, 0.08, 0.06, 0.25))
	_draw_legs(id, pants, trim)
	_draw_shoes(id, body, trim)
	_draw_hems(id, pants)
	# The body: a rounded bean, wider at the shoulders, shaded so it reads as round. Long
	# coats carry on below it in one piece, open at the front.
	var outline := PackedVector2Array(TORSO_POINTS)
	if id == "chef_bruno":
		outline = _with_coat_tails(outline, -23.0)
	elif id == "captain_barnaby":
		outline = _with_coat_tails(outline, -28.0)
	if face == null:
		var torso := _patch(outline, body)
		_shade(torso, -15.0, 11.0, body.lightened(0.12), body.darkened(0.14))
		_draw_vector_head(id, skin, body, trim)
		_draw_costume_body(id, body, trim, torso)
		return
	# The body and outfit never change, so they are worked out once and kept.
	Smooth.flush(self)
	var key := _cache_key("body")
	if not _art_cache.has(key):
		var torso := _patch(outline, body)
		_shade(torso, -15.0, 11.0, body.lightened(0.12), body.darkened(0.14))
		_draw_costume_body(id, body, trim, torso)
		_keep(key, Smooth.take(self))
	Smooth.replay(self, _art_cache[key])
	_draw_photo_head(face)


## Drawings that never change (a fighter's body and outfit, its shoe), kept by
## character, part and edge softness: redrawing a fighter (it landed, turned, or stepped
## onto a slope) then only rebuilds the legs.
static var _art_cache: Dictionary = {}


func _cache_key(part: String) -> String:
	return "%d:%s:%.2f" % [character.get_instance_id(), part, snappedf(Smooth.edge_width(self), 0.05)]


static func _keep(key: String, taken: Array) -> void:
	if _art_cache.size() > 96:
		_art_cache.clear()
	_art_cache[key] = taken


# --- Clothing helpers -------------------------------------------------------------------

## Fills the part of `region` inside `inside` (a panel or band kept within the body).
func _fill_within(region: PackedVector2Array, inside: PackedVector2Array, color: Color) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	for piece in Geometry2D.intersect_polygons(region, inside):
		if not Geometry2D.is_polygon_clockwise(piece):
			Smooth.fill(self, piece, color)
			pieces.append(piece)
	return pieces


## How far `shape` reaches left and right at height `y` (x = left, y = right).
static func _span_at(shape: PackedVector2Array, y: float) -> Vector2:
	var lo := INF
	var hi := -INF
	var strip := PackedVector2Array([Vector2(-200, y - 0.3), Vector2(200, y - 0.3), Vector2(200, y + 0.3), Vector2(-200, y + 0.3)])
	for piece in Geometry2D.intersect_polygons(shape, strip):
		for p in piece:
			lo = minf(lo, p.x)
			hi = maxf(hi, p.x)
	return Vector2(lo, hi) if lo < hi else Vector2.ZERO


## A soft crease in the cloth.
## A soft crease in the cloth: a smooth curve through `points`, thickest in the middle
## and tapering to nothing at both ends, like a brush stroke.
func _fold(points: PackedVector2Array, strength: float = 0.15, width: float = 1.1, on: CanvasItem = null) -> void:
	var path := _curve_through(points, 10)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in path.size():
		var t := float(i) / float(path.size() - 1)
		var before := path[maxi(i - 1, 0)]
		var after := path[mini(i + 1, path.size() - 1)]
		var normal := (after - before).orthogonal().normalized()
		var half := width * 0.5 * sin(PI * t) + 0.04
		left.append(path[i] + normal * half)
		right.append(path[i] - normal * half)
	right.reverse()
	left.append_array(right)
	Smooth.fill(on if on != null else self, left, Color(0, 0, 0, strength))


## A smooth curve through `points` (Catmull-Rom), `per_span` samples between each pair.
static func _curve_through(points: PackedVector2Array, per_span: int) -> PackedVector2Array:
	if points.size() < 3:
		var line := PackedVector2Array()
		for i in per_span + 1:
			line.append(points[0].lerp(points[points.size() - 1], float(i) / per_span))
		return line
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var p0 := points[maxi(i - 1, 0)]
		var p1 := points[i]
		var p2 := points[i + 1]
		var p3 := points[mini(i + 2, points.size() - 1)]
		for k in per_span:
			var t := float(k) / per_span
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
	out.append(points[points.size() - 1])
	return out


## A dashed line along `points`: stitching.
func _stitch(points: PackedVector2Array, color: Color, width: float = 0.75, dash: float = 1.5, gap: float = 1.2) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		var along := (b - a) / maxf(length, 0.001)
		var t := 0.0
		while t < length:
			Smooth.stroke(self, PackedVector2Array([a + along * t, a + along * minf(t + dash, length)]), color, width)
			t += dash + gap


## A button: an ink rim, the button and a glint.
func _button(at: Vector2, color: Color, radius: float = 1.9) -> void:
	Smooth.circle(self, at, radius + 0.9, INK)
	Smooth.circle(self, at, radius, color)
	Smooth.circle(self, at + Vector2(-0.5, -0.5), radius * 0.35, Color(1, 1, 1, 0.75))


## A band across the bottom of the body (a hem or waistband), with its seam and, if
## `ribbed`, knit ribs.
func _hem_band(torso: PackedVector2Array, top: float, color: Color, ribbed: bool) -> void:
	_fill_within(PackedVector2Array([Vector2(-60, top), Vector2(60, top), Vector2(60, 0), Vector2(-60, 0)]), torso, color)
	var span := _span_at(torso, top)
	Smooth.stroke(self, PackedVector2Array([Vector2(span.x, top), Vector2(span.y, top)]), INK, 1.3)
	if ribbed:
		var inner := _span_at(torso, top + 3.0)
		var x := inner.x + 2.0
		while x < inner.y - 1.5:
			_soft_line(PackedVector2Array([Vector2(x, top + 1.6), Vector2(x, top + 4.8)]), Color(0, 0, 0, 0.16), 0.9)
			x += 3.4


## The body's outline with a long coat's tails below it: two panels flaring out a little,
## with the coat's front opening between them. One outline, so the coat reads as one
## piece (the hitbox stays the body).
static func _with_coat_tails(body: PackedVector2Array, bottom: float) -> PackedVector2Array:
	var shape := body
	for tail: PackedVector2Array in [
		PackedVector2Array([Vector2(-21.2, -46), Vector2(-2.4, -46), Vector2(-3.0, bottom), Vector2(-22.8, bottom + 0.6)]),
		PackedVector2Array([Vector2(0.4, -46), Vector2(19.4, -46), Vector2(20.8, bottom + 0.4), Vector2(1.0, bottom)]),
	]:
		for piece in Geometry2D.merge_polygons(shape, tail):
			if not Geometry2D.is_polygon_clockwise(piece):
				shape = piece
				break
	return shape


# --- Trousers ---------------------------------------------------------------------------

## The two trouser legs: x from, x to (the back leg, then the front leg).
const LEG_SPANS := [[-18.0, -1.0], [1.0, 17.0]]


## Each fighter's trousers.
static func _trouser_color(id: String, body: Color) -> Color:
	match id:
		"captain_barnaby": return body.darkened(0.32)
		"chef_bruno": return Color(0.33, 0.35, 0.41)
		"nova_spark": return Color(0.12, 0.13, 0.19)
		"rico_skater": return Color(0.68, 0.57, 0.4)
		"hat_expert": return Color(0.25, 0.37, 0.58)
		"top_dog": return body.lightened(0.05)
		TrainingDummy.ID: return body.darkened(0.1)
	return Color(0.2, 0.24, 0.34)


func _leg_drop(index: int) -> float:
	return foot_drop.x if index == 0 else foot_drop.y


## Two trouser legs (the tops hide under the body), each with the details of its cut:
##   Beanie Master   uniform trousers with a gold stripe down the side, tucked into boots
##   Scientist       pressed grey slacks with a crease
##   Electric Master black track pants with two cyan stripes
##   Beanie Expert   khaki chinos with a pocket on the thigh
##   Hat Expert      jeans: double gold stitching and a faded knee
func _draw_legs(id: String, pants: Color, trim: Color) -> void:
	for index in 2:
		var x0: float = LEG_SPANS[index][0]
		var x1: float = LEG_SPANS[index][1]
		var drop := _leg_drop(index)
		# Each leg flares a touch towards the hem, which tucks behind the shoe.
		var flare := 0.0 if id == "top_dog" or id == "nova_spark" else 0.8
		var shape := _patch([Vector2(x0 + 1.0, -46), Vector2(x1, -46), Vector2(x1 + 0.5 + flare, -6 + drop), Vector2(x0 - flare, -6 + drop)], pants, 3)
		_shade(shape, x0 + 4.0, x1 - 4.0, pants.lightened(0.12), pants.darkened(0.2))
		if id == "top_dog":
			continue
		var mid := (x0 + x1) * 0.5
		match id:
			"hat_expert":
				_fill_within(rounded(PackedVector2Array([Vector2(mid - 4, -28), Vector2(mid + 4, -28), Vector2(mid + 4, -19), Vector2(mid - 4, -19)]), 2), shape, pants.lightened(0.1))
				_stitch(PackedVector2Array([Vector2(mid + 3.6, -33), Vector2(mid + 4.1, -24 + drop)]), Color(0.88, 0.68, 0.32, 0.85), 0.7, 1.6, 1.3)
			"nova_spark":
				for dx in [-1.2, 1.0]:
					Smooth.stroke(self, PackedVector2Array([Vector2(mid + dx, -34), Vector2(mid + dx + 0.3, -16 + drop)]), trim, 1.1)
			"captain_barnaby":
				Smooth.stroke(self, PackedVector2Array([Vector2(mid + 0.5, -34), Vector2(mid + 0.8, -18 + drop)]), trim, 1.6)
			TrainingDummy.ID:
				_stitch(PackedVector2Array([Vector2(mid, -33), Vector2(mid, -12 + drop)]), Color(0.4, 0.28, 0.16, 0.8), 0.8, 1.6, 1.4)
			"rico_skater":
				# Chinos: a soft side seam.
				_soft_line(PackedVector2Array([Vector2(mid - 0.6, -33), Vector2(mid - 0.3, -24), Vector2(mid, -13 + drop)]), Color(0, 0, 0, 0.22), 0.9)
			_:
				# A pressed crease down the front of the leg.
				_soft_line(PackedVector2Array([Vector2(mid + 2.0, -33), Vector2(mid + 2.2, -24), Vector2(mid + 2.5, -13 + drop)]), Color(1, 1, 1, 0.16), 1.0)
		# A soft fold at the back of the knee.
		_fold(PackedVector2Array([Vector2(x0 + 1.8, -27.5 + drop * 0.4), Vector2(x0 + 3.6, -26.0 + drop * 0.4), Vector2(x0 + 5.0, -26.4 + drop * 0.4)]), 0.16)


## Trouser hems drawn over the shoes: track pants gather in a ribbed cuff, and jeans roll
## up into a cuff above the high-tops. Other trousers tuck behind the shoe (see
## _draw_legs), boots have them tucked in, and Top Dog has fur.
func _draw_hems(id: String, pants: Color) -> void:
	if id != "hat_expert" and id != "nova_spark":
		return
	for index in 2:
		var x0: float = LEG_SPANS[index][0]
		var x1: float = LEG_SPANS[index][1]
		var drop := _leg_drop(index)
		match id:
			"hat_expert":
				var cuff := _panel([Vector2(x0 - 0.6, -23.5 + drop), Vector2(x1 + 1.1, -23.5 + drop), Vector2(x1 + 1.3, -18.5 + drop), Vector2(x0 - 0.8, -18.5 + drop)], pants.lightened(0.16), 3, 1.8)
				_shade(cuff, x0 + 3.0, x1 - 3.0, pants.lightened(0.26), pants.darkened(0.04))
			"nova_spark":
				_panel([Vector2(x0 + 0.6, -18.5 + drop), Vector2(x1 - 0.2, -18.5 + drop), Vector2(x1 - 0.8, -13.5 + drop), Vector2(x0 + 1.2, -13.5 + drop)], pants.darkened(0.12), 3, 1.8)
				var x := x0 + 3.4
				while x < x1 - 2.0:
					_soft_line(PackedVector2Array([Vector2(x, -17.4 + drop), Vector2(x, -14.6 + drop)]), Color(1, 1, 1, 0.1), 0.8)
					x += 3.0
			_:
				# The hem sits on the shoe and dips a little at the front.
				var hem := PackedVector2Array([Vector2(x0 - 0.2, -22 + drop), Vector2(x1 + 0.8, -22 + drop), Vector2(x1 + 1.2, -15.0 + drop), Vector2(x0 + 4.0, -15.9 + drop), Vector2(x0 - 0.4, -16.4 + drop)])
				Smooth.fill(self, hem, pants)
				_shade(hem, x0 + 4.0, x1 - 4.0, pants.lightened(0.1), pants.darkened(0.2))
				Smooth.stroke(self, PackedVector2Array([hem[0], hem[4], hem[3], hem[2], hem[1]]), INK, 2.4)
				_fold(PackedVector2Array([Vector2(x1 - 6.0, -18.2 + drop), Vector2(x1 - 2.2, -16.8 + drop)]), 0.24)


## The throwing arm, on its own layer (ShoulderLayer) at the shoulder: turning it is a
## rotation, so aiming never redraws the whole fighter (a full redraw with its crisp
## outlines costs several milliseconds).
func _draw_arm(on: CanvasItem) -> void:
	if character == null:
		return
	Smooth.begin(on, true)
	_draw_arm_shapes(on)
	Smooth.end(on)


func _draw_arm_shapes(on: CanvasItem) -> void:
	var id := character.fighter_id
	var body := character.body_color
	var trim := character.accent_color
	var skin := character.head_color
	var sleeve := body.darkened(0.12)
	match id:
		"hat_expert": sleeve = body.lightened(0.06)
		"chef_bruno": sleeve = body.darkened(0.05)
	Smooth.circle(on, Vector2.ZERO, 7.2, INK)
	Smooth.stroke(on, PackedVector2Array([Vector2.ZERO, Vector2(19, 2)]), INK, 13.5)
	Smooth.circle(on, Vector2(19, 2), 6.7, INK)
	Smooth.circle(on, Vector2.ZERO, 5.0, sleeve)
	Smooth.stroke(on, PackedVector2Array([Vector2.ZERO, Vector2(19, 2)]), sleeve, 9.5)
	Smooth.circle(on, Vector2(19, 2), 4.7, sleeve)
	# Soft light along the top, shadow underneath, and a crease at the elbow.
	_glint(on, PackedVector2Array([Vector2(1, -2.4), Vector2(9, -2.2), Vector2(17, -1.4)]), Color(1, 1, 1, 0.2), 2.4)
	_glint(on, PackedVector2Array([Vector2(2, 3.2), Vector2(10, 4.0), Vector2(17, 4.4)]), Color(0, 0, 0, 0.14), 2.2)
	if id != "top_dog":
		_fold(PackedVector2Array([Vector2(9.2, -3.2), Vector2(10.0, -1.6), Vector2(10.4, 0.0)]), 0.18, 1.0, on)
	match id:
		"captain_barnaby":
			# Two gold rings round the cuff, and the white shirt cuff at the wrist.
			_cuff_band(on, 17.2, 20.4, Color(0.96, 0.96, 0.94))
			for x in [12.6, 15.0]:
				_cuff_line(on, x, trim, 1.4)
		"chef_bruno":
			# The coat's turned-back cuff, and the blue shirt cuff peeking out.
			_cuff_band(on, 18.2, 20.6, Color(0.62, 0.78, 0.95))
			_cuff_band(on, 13.8, 18.2, body.darkened(0.1))
		"nova_spark":
			# A cyan stripe down the sleeve and a ribbed cuff.
			Smooth.stroke(on, PackedVector2Array([Vector2(1.5, -3.4), Vector2(15.0, -2.0)]), trim, 1.2)
			_cuff_band(on, 15.4, 19.6, body.darkened(0.3), true)
		"top_dog":
			pass
		"hat_expert":
			_cuff_band(on, 15.5, 19.6, body.lightened(0.22), true)
		_:
			_cuff_band(on, 15.5, 19.6, sleeve.darkened(0.15), true)
	if id == TrainingDummy.ID:
		# Straw poking out of the sleeve instead of a hand.
		for k in 5:
			var tip := Vector2(19, 2) + Vector2.from_angle(-0.7 + k * 0.35) * 8.5
			Smooth.stroke(on, PackedVector2Array([Vector2(18, 2), tip]), INK, 2.6)
		for k in 5:
			var tip := Vector2(19, 2) + Vector2.from_angle(-0.7 + k * 0.35) * 7.8
			Smooth.stroke(on, PackedVector2Array([Vector2(18, 2), tip]), Color(0.96, 0.82, 0.4), 1.2)
		return
	# The hand, with its thumb up over the weapon.
	Smooth.circle(on, Vector2(23, 2), 6.8, INK)
	if id != "top_dog":
		Smooth.circle(on, Vector2(21.8, -2.4), 3.0, INK)
	Smooth.circle(on, Vector2(23, 2), 4.9, skin)
	if id != "top_dog":
		Smooth.circle(on, Vector2(21.8, -2.4), 1.7, skin)
		Smooth.stroke(on, PackedVector2Array([Vector2(20.4, -0.4), Vector2(23.0, -0.6)]), skin.darkened(0.25), 0.8)
	Smooth.circle(on, Vector2(24.3, 0.6), 1.2, Color(1, 1, 1, 0.3))


## A soft tapered stroke (a highlight or shadow) through `points` on `on`.
func _glint(on: CanvasItem, points: PackedVector2Array, color: Color, width: float) -> void:
	var path := _curve_through(points, 8)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in path.size():
		var t := float(i) / float(path.size() - 1)
		var normal := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).orthogonal().normalized()
		var half := width * 0.5 * sin(PI * t) + 0.04
		left.append(path[i] + normal * half)
		right.append(path[i] - normal * half)
	right.reverse()
	left.append_array(right)
	Smooth.fill(on, left, color)


## A band round the sleeve from `from` to `to` along it (a cuff), with ink edges and,
## if `ribbed`, knit ribs.
func _cuff_band(on: CanvasItem, from: float, to: float, color: Color, ribbed: bool = false) -> void:
	var along := Vector2(19, 2).normalized()
	var across := along.orthogonal() * 4.75
	var a := along * from
	var b := along * to
	Smooth.fill(on, PackedVector2Array([a - across, b - across, b + across, a + across]), color)
	for at: Vector2 in [a, b]:
		Smooth.stroke(on, PackedVector2Array([at - across, at + across]), INK, 1.0)
	if ribbed:
		var x := from + 1.3
		while x < to - 0.6:
			Smooth.stroke(on, PackedVector2Array([along * x - across * 0.85, along * x + across * 0.85]), Color(0, 0, 0, 0.22), 0.7)
			x += 1.4


## A thin ring round the sleeve at `at` along it.
func _cuff_line(on: CanvasItem, at: float, color: Color, width: float) -> void:
	var along := Vector2(19, 2).normalized()
	var across := along.orthogonal() * 4.7
	Smooth.stroke(on, PackedVector2Array([along * at - across, along * at + across]), color, width)


## Hat Expert's hood, bunched up behind his head (drawn first, so the head covers most
## of it and it shows as a soft collar at the sides).
func _draw_hood(body: Color) -> void:
	var hood := _patch(
		[Vector2(-31, -101), Vector2(-25, -118), Vector2(25, -118), Vector2(31, -101), Vector2(25, -84), Vector2(-27, -84)],
		body.lightened(0.1),
		3
	)
	_shade(hood, -20.0, 18.0, body.lightened(0.2), body.darkened(0.05))


func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 20:
		var t := TAU * i / 20.0
		points.append(center + Vector2(cos(t) * radius.x, sin(t) * radius.y))
	Smooth.fill(self, points, color)


const WHITE_SOLE := Color(0.96, 0.96, 0.93)
const RUBBER := Color(0.24, 0.24, 0.28)


## Each fighter's own shoes, on both feet (each lowered to the ground under it):
##   Beanie Master   polished lace-up captain's boots: a stacked heel, a stitched welt, gold
##                   lace hooks and a buckled ankle strap
##   Scientist       clean white leather sneakers with green side stripes and heel tab
##   Electric Master dark mesh runners on a chunky sole with a glowing cyan line and a bolt
##   Beanie Expert   light-blue suede skate shoes on a thick gum sole, with a white side stripe
##   Hat Expert      red canvas high-tops with a white rubber toe cap, an ankle patch and
##                   laces all the way up
##   Top Dog         paws
##   anyone else     navy sneakers on a white sole
func _draw_shoes(id: String, body: Color, trim: Color) -> void:
	# The shoe is the same on both feet and never changes: worked out once and kept.
	Smooth.flush(self)
	var key := _cache_key("shoe")
	if not _art_cache.has(key):
		match id:
			"captain_barnaby": _boot(trim)
			"chef_bruno": _lab_sneaker(trim)
			"nova_spark": _tech_runner(trim)
			"rico_skater": _skate_shoe(trim)
			"hat_expert": _high_top(trim)
			"top_dog": _paw(body)
			TrainingDummy.ID: _dummy_foot()
			_: _sneaker(Color(0.17, 0.21, 0.36), WHITE_SOLE, Color(0.58, 0.6, 0.66), -12.5, WHITE_SOLE, -4.2, Color(0.13, 0.16, 0.28))
		_keep(key, Smooth.take(self))
	for foot in [[-13.0, foot_drop.x], [11.0, foot_drop.y]]:
		# Each shoe is sent under its own origin, so it lands where it should.
		draw_set_transform(Vector2(foot[0], foot[1]), 0.0, Vector2.ONE)
		Smooth.replay(self, _art_cache[key])
		Smooth.flush(self)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A sneaker seen from the side (toe to the right), round and chunky like a cartoon shoe
## but built like a real one: a padded tongue showing at the throat, the upper with a
## soft collar, an optional toe cap and heel tab, laces lying along the top, and a
## two-tone sole (midsole over a rubber outsole). `top`: the collar height (higher for
## high-tops); `sole_top`: where the sole starts. Returns the upper's colour shape.
func _sneaker(upper: Color, midsole: Color, outsole: Color, top: float = -12.5, lace: Color = WHITE_SOLE, sole_top: float = -4.2, toe: Color = Color(0, 0, 0, 0), heel_tab: Color = Color(0, 0, 0, 0)) -> PackedVector2Array:
	var vamp := minf(top + 4.4, -7.8)
	# The tongue: a soft padded tab rising just above the collar at the front.
	_patch([Vector2(-2.0, top + 2.4), Vector2(-1.0, top - 1.2), Vector2(3.4, top - 1.5), Vector2(5.6, top + 2.8)], upper.lightened(0.14), 3)
	var shape := _patch(
		[
			Vector2(-10.0, sole_top + 0.6), Vector2(-11.0, top + 5.0), Vector2(-9.8, top + 0.8), Vector2(-6.2, top - 0.2),
			Vector2(-2.2, top + 1.4), Vector2(3.0, top + 2.8), Vector2(8.6, vamp), Vector2(13.2, -7.2),
			Vector2(16.2, -5.0), Vector2(16.4, sole_top + 0.6),
		],
		upper,
		3
	)
	_shade(shape, -5.0, 9.0, upper.lightened(0.16), upper.darkened(0.16))
	# A toe cap (its seam is the edge of the colour) and a heel tab.
	if toe.a > 0.0:
		_fill_within(rounded(PackedVector2Array([Vector2(10.4, -16), Vector2(30, -16), Vector2(30, 4), Vector2(8.4, 4), Vector2(8.6, -3.0), Vector2(9.2, -6.0)]), 2), shape, toe)
	if heel_tab.a > 0.0:
		_fill_within(rounded(PackedVector2Array([Vector2(-20, top - 4), Vector2(-7.6, top - 4), Vector2(-7.8, top + 4.0), Vector2(-20, top + 4.6)]), 2), shape, heel_tab)
	# The soft padded collar round the ankle.
	_soft_line(PackedVector2Array([Vector2(-9.2, top + 2.0), Vector2(-6.2, top + 1.3), Vector2(-2.8, top + 2.4)]), Color(1, 1, 1, 0.3), 1.5)
	# The sole: one rounded piece with a bold outline, lifting a little at the toe, its
	# rubber outsole a band along the bottom.
	var sole := _patch(
		[
			Vector2(-11.2, sole_top), Vector2(16.4, sole_top), Vector2(17.4, sole_top + 1.6), Vector2(16.8, -0.2),
			Vector2(15.0, 1.2), Vector2(12.4, 1.7), Vector2(-10.4, 1.7), Vector2(-11.6, 0.4),
		],
		midsole,
		3
	)
	_shade(sole, -6.0, 11.0, midsole.lightened(0.1), midsole.darkened(0.12))
	_fill_within(PackedVector2Array([Vector2(-20, -0.5), Vector2(30, -0.5), Vector2(30, 6), Vector2(-20, 6)]), sole, outsole)
	# Laces: short rounded bars lying along the top of the foot, inside the outline.
	var count := 3 + int(round((-12.5 - top) / 2.6))
	var throat := PackedVector2Array([Vector2(-2.2, top + 1.4), Vector2(3.0, top + 2.8), Vector2(8.6, vamp)])
	for k in count:
		var t := (float(k) + 0.5) / float(count)
		var at := _point_along(throat, lerpf(0.42, 0.95, t)) + Vector2(0.2, 2.5)
		var along := (throat[2] - throat[0]).normalized()
		var across := along.orthogonal()
		var a := at - across * 1.3 - along * 0.2
		var b := at + across * 1.3 + along * 0.2
		Smooth.stroke(self, PackedVector2Array([a, b]), INK.lerp(upper, 0.35), 2.4)
		Smooth.stroke(self, PackedVector2Array([a, b]), lace, 1.2)
	return shape


## The point `t` (0 to 1) of the way along the polyline `points`.
static func _point_along(points: PackedVector2Array, t: float) -> Vector2:
	var total := 0.0
	for i in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	var goal := total * clampf(t, 0.0, 1.0)
	for i in points.size() - 1:
		var length := points[i].distance_to(points[i + 1])
		if goal <= length:
			return points[i].lerp(points[i + 1], goal / maxf(length, 0.001))
		goal -= length
	return points[points.size() - 1]


## A smooth, rounded line through `points` (a highlight or a seam).
func _soft_line(points: PackedVector2Array, color: Color, width: float) -> void:
	Smooth.stroke(self, _curve_through(points, 6), color, width)


func _boot(buckle: Color) -> void:
	var leather := Color(0.13, 0.12, 0.16)
	var sole := Color(0.36, 0.23, 0.14)
	var top := -22.0
	var shape := _patch(
		[
			Vector2(-9.8, -4.4), Vector2(-10.4, top + 3.0), Vector2(-9.0, top), Vector2(1.4, top), Vector2(3.0, top + 3.0),
			Vector2(4.0, -11.4), Vector2(10.8, -8.4), Vector2(15.4, -5.8), Vector2(15.8, -4.4),
		],
		leather,
		3
	)
	_shade(shape, -5.0, 8.0, leather.lightened(0.22), leather.darkened(0.06))
	# Laces up the front of the shaft.
	for k in 4:
		var y := top + 3.6 + k * 2.6
		var x := lerpf(0.4, 2.0, float(k) / 3.0)
		Smooth.stroke(self, PackedVector2Array([Vector2(x - 2.2, y - 0.8), Vector2(x + 0.6, y + 0.6)]), Color(0.66, 0.5, 0.33), 1.2)
	# A buckled strap round the ankle.
	_panel([Vector2(-10.0, -15.4), Vector2(3.8, -14.2), Vector2(3.6, -11.6), Vector2(-10.2, -12.8)], leather.lightened(0.18), 2, 1.0)
	_panel(TechPhone.rounded_rect(Rect2(-3.4, -15.6, 3.8, 4.4), 0.8), buckle, 0, 0.9)
	# Polish: a soft shine on the toe and down the shaft.
	_soft_line(PackedVector2Array([Vector2(8.4, -8.0), Vector2(11.4, -7.0), Vector2(13.2, -5.6)]), Color(1, 1, 1, 0.38), 1.3)
	_soft_line(PackedVector2Array([Vector2(-7.4, top + 3.0), Vector2(-7.6, top + 6.5), Vector2(-7.4, top + 9.0)]), Color(1, 1, 1, 0.26), 1.5)
	# The sole and a stacked heel, both rounded.
	_patch([Vector2(-2.6, -4.7), Vector2(16.0, -4.7), Vector2(16.6, -2.6), Vector2(15.6, 0.6), Vector2(13.0, 1.4), Vector2(-2.6, 1.5)], sole, 3)
	var heel := _patch([Vector2(-11.0, -5.0), Vector2(-2.4, -5.0), Vector2(-3.0, 1.7), Vector2(-10.4, 1.7)], sole.darkened(0.12), 2)
	_shade(heel, -8.0, -4.0, sole.lightened(0.05), sole.darkened(0.25))
	_soft_line(PackedVector2Array([Vector2(-9.6, -1.6), Vector2(-3.6, -1.6)]), Color(1, 1, 1, 0.16), 0.8)


func _lab_sneaker(stripe: Color) -> void:
	var white := Color(0.97, 0.97, 0.98)
	var shape := _sneaker(white, WHITE_SOLE, Color(0.68, 0.72, 0.78), -12.5, Color(0.6, 0.65, 0.72), -4.2, Color(0.9, 0.92, 0.94), stripe)
	# Two green stripes slanting across the side.
	for k in 2:
		var x := -5.0 + k * 3.0
		for piece in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(x, -4.0), Vector2(x + 4.0, -11.0)]), shape):
			Smooth.stroke(self, piece, stripe, 1.7)


func _tech_runner(glow: Color) -> void:
	var upper := Color(0.14, 0.17, 0.32)
	var shape := _sneaker(upper, Color(0.12, 0.13, 0.2), Color(0.07, 0.08, 0.12), -12.0, Color(0.62, 0.86, 1.0), -5.2, upper.darkened(0.2), glow)
	# A few mesh dots, the glowing line round the chunky sole, and a lightning bolt.
	for at: Vector2 in [Vector2(-6.5, -9.0), Vector2(-4.0, -8.2), Vector2(-6.0, -6.6), Vector2(-3.4, -6.0), Vector2(5.0, -6.4), Vector2(7.4, -6.0)]:
		if Geometry2D.is_point_in_polygon(at, shape):
			Smooth.circle(self, at, 0.5, Color(upper.lightened(0.4), 0.7))
	Smooth.stroke(self, PackedVector2Array([Vector2(-9.6, -2.6), Vector2(15.4, -2.6)]), Color(glow, 0.35), 2.6)
	Smooth.stroke(self, PackedVector2Array([Vector2(-9.6, -2.6), Vector2(15.4, -2.6)]), glow, 1.0)
	var bolt := PackedVector2Array([Vector2(-1.2, -10.4), Vector2(1.8, -7.8), Vector2(0.2, -7.2), Vector2(4.4, -5.0)])
	for piece in Geometry2D.intersect_polyline_with_polygon(bolt, shape):
		Smooth.stroke(self, piece, glow, 1.4)


func _skate_shoe(upper: Color) -> void:
	# Flat and chunky: a low suede upper on a thick gum sole.
	var gum := Color(0.86, 0.62, 0.36)
	var shape := _sneaker(upper, gum, gum.darkened(0.22), -11.8, WHITE_SOLE, -5.4, upper.darkened(0.14), upper.darkened(0.14))
	# The side stripe swooping back to the heel.
	var stripe := PackedVector2Array([Vector2(-7.6, -6.8), Vector2(-3.8, -7.0), Vector2(-0.4, -8.0), Vector2(2.6, -9.6)])
	var path := _curve_through(stripe, 6)
	for piece in Geometry2D.intersect_polyline_with_polygon(path, shape):
		Smooth.stroke(self, piece, INK, 3.2)
		Smooth.stroke(self, piece, WHITE_SOLE, 1.8)


func _high_top(red: Color) -> void:
	_sneaker(red, WHITE_SOLE, WHITE_SOLE.darkened(0.16), -17.5, WHITE_SOLE, -5.4, WHITE_SOLE)
	# A thin coloured stripe round the rubber sole, and the round ankle patch.
	Smooth.stroke(self, PackedVector2Array([Vector2(-9.4, -3.0), Vector2(15.6, -3.0)]), red, 0.8)
	Smooth.circle(self, Vector2(-5.2, -13.2), 3.0, INK)
	Smooth.circle(self, Vector2(-5.2, -13.2), 2.3, WHITE_SOLE)
	Smooth.circle(self, Vector2(-5.2, -13.2), 1.0, red)


## Top Dog's paws: a round furry foot with three toe lines and a pale pad edge.
func _paw(fur: Color) -> void:
	var paw := _patch(
		[Vector2(-8, -10), Vector2(4, -11), Vector2(12, -8), Vector2(14.5, -2), Vector2(12, 1.5), Vector2(-9, 1.5), Vector2(-10, -4)],
		fur.lightened(0.08),
		3
	)
	_shade(paw, -4.0, 8.0, fur.lightened(0.18), fur.darkened(0.1))
	for k in 3:
		var x := 4.0 + k * 3.4
		Smooth.stroke(self, PackedVector2Array([Vector2(x, -5.5 + k * 0.6), Vector2(x + 0.6, 1.0)]), INK, 1.4)
	Smooth.stroke(self, PackedVector2Array([Vector2(-7, 0.5), Vector2(11, 0.5)]), Color(0.75, 0.62, 0.6), 1.2)


func _draw_photo_head(face: Texture2D) -> void:
	var half := PHOTO_HEAD_SIZE * 0.5
	Smooth.flush(self)
	draw_texture_rect(face, Rect2(PHOTO_HEAD_CENTER - half, PHOTO_HEAD_SIZE), false)
	var ring := PackedVector2Array()
	for i in PHOTO_OUTLINE_SEGMENTS + 1:
		var t := TAU * float(i) / PHOTO_OUTLINE_SEGMENTS
		ring.append(PHOTO_HEAD_CENTER + Vector2(cos(t), sin(t)) * (half - Vector2(0.6, 0.6)))
	Smooth.stroke(self, ring, INK, 2.4)


## Vector head, eye, and everything worn on the head (hats, visor, beard).
func _draw_vector_head(id: String, skin: Color, body: Color, trim: Color) -> void:
	if id == TrainingDummy.ID:
		_dummy_head(skin)
		return
	_patch(
		[
			Vector2(-15, -124),
			Vector2(7, -128),
			Vector2(18, -119),
			Vector2(19, -108),
			Vector2(24, -103),
			Vector2(19, -100),
			Vector2(17, -94),
			Vector2(7, -88),
			Vector2(-12, -92),
			Vector2(-21, -107)
		],
		skin
	)
	Smooth.circle(self, Vector2(10, -111), 2.5, INK)
	match id:
		"chef_bruno":
			_patch(
				[
					Vector2(-20, -119),
					Vector2(-24, -132),
					Vector2(-17, -140),
					Vector2(-8, -140),
					Vector2(-3, -146),
					Vector2(7, -145),
					Vector2(11, -140),
					Vector2(20, -140),
					Vector2(24, -132),
					Vector2(17, -121),
					Vector2(17, -117)
				],
				CREAM
			)
			Smooth.stroke(self, PackedVector2Array([Vector2(-15, -124), Vector2(16, -123)]), STEEL, 2)
			Smooth.arc(self, Vector2(10, -97), 5, PI, TAU, INK, 3)
		"nova_spark":
			Smooth.stroke(self, PackedVector2Array([Vector2(-17, -112), Vector2(20, -113)]), Color(trim, 0.28), 19)
			_patch(
				[
					Vector2(-19, -118),
					Vector2(21, -118),
					Vector2(17, -107),
					Vector2(1, -105),
					Vector2(-6, -110),
					Vector2(-17, -110)
				],
				trim
			)
			Smooth.stroke(self, PackedVector2Array([Vector2(5, -115), Vector2(14, -115)]), Color.WHITE, 2)
		"rico_skater":
			_patch(
				[
					Vector2(-35, -119),
					Vector2(-20, -124),
					Vector2(-17, -132),
					Vector2(-7, -136),
					Vector2(8, -134),
					Vector2(16, -127),
					Vector2(17, -119),
					Vector2(-15, -117)
				],
				trim
			)
		"captain_barnaby":
			_patch(
				[
					Vector2(-19, -122),
					Vector2(-28, -136),
					Vector2(-9, -132),
					Vector2(0, -141),
					Vector2(9, -140),
					Vector2(15, -131),
					Vector2(25, -134),
					Vector2(17, -120)
				],
				body.darkened(0.4)
			)
			Smooth.stroke(self, PackedVector2Array([Vector2(-17, -124), Vector2(18, -125)]), trim, 3)
			Smooth.circle(self, Vector2(4, -133), 3, trim)
			_patch(
				[
					Vector2(-19, -110),
					Vector2(-8, -101),
					Vector2(4, -102),
					Vector2(11, -99),
					Vector2(19, -102),
					Vector2(17, -89),
					Vector2(8, -80),
					Vector2(5, -85),
					Vector2(-3, -81),
					Vector2(-16, -94)
				],
				STEEL
			)


## The outfit on the body (under the head): collars, lapels, buttons, zips, pockets,
## seams, hems and folds.
##   Beanie Master   a double-breasted captain's coat: wide lapels, two rows of brass
##                   buttons, a gold epaulette
##   Scientist       a white lab coat: notched lapels over a blue shirt and green tie, a
##                   breast pocket with pens, lower pockets
##   Electric Master a zip-up track jacket: a stand collar, cyan piping and a bolt badge
##   Beanie Expert   a pullover hoodie: drawstrings, a kangaroo pocket, a ribbed waistband
##   Hat Expert      a zip hoodie: zip, drawstrings, pocket, ribbed waistband
##   Top Dog         fur, a white chest patch, a collar and tag
##   anyone else     a crew-neck sweatshirt with a small chest logo
func _draw_costume_body(id: String, body: Color, trim: Color, torso: PackedVector2Array) -> void:
	match id:
		"top_dog":
			# Top Dog: soft fur strokes, the white chest patch, his blue collar and tag.
			# The chest patch has no ink line: it blends into the fur through a pale rim.
			var patch := rounded(PackedVector2Array([Vector2(-11, -74), Vector2(1, -76), Vector2(6, -62), Vector2(2, -48), Vector2(-7, -46), Vector2(-12, -58)]), 3)
			for rim in Geometry2D.offset_polygon(patch, 1.6, Geometry2D.JOIN_ROUND):
				if not Geometry2D.is_polygon_clockwise(rim):
					Smooth.fill(self, rim, body.lerp(Color(0.94, 0.93, 0.9), 0.45))
			Smooth.fill(self, patch, Color(0.94, 0.93, 0.9))
			_shade(patch, -9.0, 1.0, Color(0.99, 0.99, 0.97), Color(0.84, 0.83, 0.8))
			# Fur: short soft strokes, lighter where the light falls and darker in shadow.
			for strand: Array in [[Vector2(-17, -70), Vector2(-14, -65)], [Vector2(-18, -56), Vector2(-15, -51)], [Vector2(-16, -44), Vector2(-13, -40)], [Vector2(10, -72), Vector2(12, -67)], [Vector2(13, -58), Vector2(14, -53)], [Vector2(11, -46), Vector2(12, -41)], [Vector2(-3, -42), Vector2(-1, -38)]]:
				var from: Vector2 = strand[0]
				var to: Vector2 = strand[1]
				var shade := body.lightened(0.2) if from.x < 0.0 else body.darkened(0.18)
				Smooth.stroke(self, PackedVector2Array([from, from.lerp(to, 0.5) + Vector2(0.8, 0), to]), shade, 1.4)
			Smooth.stroke(self, PackedVector2Array([Vector2(-15, -88), Vector2(0, -85.5), Vector2(14, -88)]), INK, 6.0)
			Smooth.stroke(self, PackedVector2Array([Vector2(-14, -88), Vector2(0, -85.5), Vector2(13, -88)]), trim, 3.6)
			Smooth.circle(self, Vector2(2, -80), 3.6, INK)
			Smooth.circle(self, Vector2(2, -80), 2.6, Color(0.82, 0.85, 0.9))
			Smooth.circle(self, Vector2(1.2, -80.8), 0.8, Color.WHITE)
		TrainingDummy.ID:
			_dummy_body(body, trim, torso)
		"captain_barnaby":
			_captain_coat(body, trim, torso)
		"chef_bruno":
			_lab_coat(body, trim, torso)
		"nova_spark":
			_track_jacket(body, trim, torso)
		"rico_skater":
			_pullover_hoodie(body, trim, torso)
		"hat_expert":
			_zip_hoodie(body, torso)
		_:
			_crew_sweatshirt(body, trim, torso)


func _captain_coat(body: Color, trim: Color, torso: PackedVector2Array) -> void:
	var dark := body.darkened(0.22)
	# Wide lapels folded back from the collar, darker, with a gold edge.
	for lapel: Array in [
		[Vector2(-17, -88), Vector2(-6, -86), Vector2(-1.5, -64), Vector2(-8.5, -69), Vector2(-20, -79)],
		[Vector2(5, -86), Vector2(15, -89), Vector2(18.5, -80), Vector2(8, -69), Vector2(2.5, -64)],
	]:
		for piece in _fill_within(PackedVector2Array(lapel), torso, dark):
			Smooth.ring(self, piece, trim, 0.8)
	# The front edge where the coat wraps over, from the lapels to the hem.
	Smooth.stroke(self, PackedVector2Array([Vector2(1.5, -64), Vector2(2.2, -50), Vector2(2.4, -34)]), INK, 1.4)
	Smooth.stroke(self, PackedVector2Array([Vector2(3.4, -63), Vector2(4.0, -40)]), Color(1, 1, 1, 0.1), 1.0)
	# Two rows of brass buttons.
	for y in [-60.0, -51.0, -42.0]:
		for x in [-7.5, 8.0]:
			_button(Vector2(x, y), trim, 1.8)
	# A gold epaulette on the far shoulder, with its fringe.
	var board := _patch([Vector2(-26, -84.5), Vector2(-13.5, -89), Vector2(-11.5, -85), Vector2(-23.5, -80.5)], trim, 2)
	_shade(board, -22.0, -14.0, trim.lightened(0.2), trim.darkened(0.12))
	for k in 5:
		var at := Vector2(-24.4 + k * 2.6, -80.6 - k * 1.0)
		Smooth.stroke(self, PackedVector2Array([at, at + Vector2(-0.6, 3.6)]), trim.darkened(0.15), 1.1)
	# Soft creases at the waist, and a darker hem.
	_fold(PackedVector2Array([Vector2(-21, -49), Vector2(-17, -46.5)]))
	_fold(PackedVector2Array([Vector2(17.5, -50), Vector2(14.5, -46.5)]))


func _lab_coat(body: Color, trim: Color, _torso: PackedVector2Array) -> void:
	var shirt := Color(0.62, 0.78, 0.95)
	# The shirt and a green tie in the V of the coat.
	_patch([Vector2(-9, -89), Vector2(9, -89), Vector2(0, -63)], shirt, 1)
	Smooth.stroke(self, PackedVector2Array([Vector2(-3.0, -84), Vector2(0, -80), Vector2(3.0, -84)]), shirt.darkened(0.2), 0.8)
	_patch([Vector2(-1.8, -84.5), Vector2(1.8, -84.5), Vector2(1.3, -81.0), Vector2(-1.3, -81.0)], trim.darkened(0.1), 1)
	_patch([Vector2(-1.4, -81.5), Vector2(1.4, -81.5), Vector2(2.6, -70.5), Vector2(0, -67), Vector2(-2.6, -70.5)], trim, 1)
	# Notched lapels, folded back from the collar to the first button.
	for lapel: Array in [
		[Vector2(-13, -90), Vector2(-6.5, -88.5), Vector2(-0.6, -63.5), Vector2(-5, -67.5), Vector2(-10.5, -79), Vector2(-14.5, -81)],
		[Vector2(6.5, -88.5), Vector2(13, -90), Vector2(15.5, -82), Vector2(11, -79), Vector2(5, -67.5), Vector2(0.6, -63.5)],
	]:
		var shape := _patch(PackedVector2Array(lapel), body.darkened(0.03), 1)
		_shade(shape, -6.0, 8.0, body, body.darkened(0.1))
	# The front edge down to the hem, with buttons.
	Smooth.stroke(self, PackedVector2Array([Vector2(0.6, -63.5), Vector2(0.4, -30.0)]), INK, 1.4)
	for y in [-56.0, -46.0]:
		_button(Vector2(4.6, y), Color(0.86, 0.88, 0.92), 1.5)
	# A breast pocket with two pens, and a lower pocket on each side.
	Smooth.stroke(self, PackedVector2Array([Vector2(-15, -69), Vector2(-15, -61)]), Color("#3f7ee8"), 2.4)
	Smooth.stroke(self, PackedVector2Array([Vector2(-11, -68), Vector2(-11, -61)]), Color("#e2483d"), 2.4)
	Smooth.circle(self, Vector2(-15, -69.5), 1.1, Color(0.85, 0.87, 0.9))
	for pocket: Rect2 in [Rect2(-18.5, -63, 11, 8), Rect2(-20, -48, 11.5, 9.5), Rect2(6.5, -48, 11, 9.5)]:
		_panel(TechPhone.rounded_rect(pocket, 1.6), body.darkened(0.03), 0, 0.9)
		_soft_line(PackedVector2Array([pocket.position + Vector2(1.4, 1.8), Vector2(pocket.end.x - 1.4, pocket.position.y + 1.8)]), Color(0, 0, 0, 0.12), 0.8)
	# Folds at the sides.
	_fold(PackedVector2Array([Vector2(-21, -66), Vector2(-18.5, -60)]), 0.14)
	_fold(PackedVector2Array([Vector2(17.5, -64), Vector2(16, -58)]), 0.14)


func _track_jacket(body: Color, trim: Color, torso: PackedVector2Array) -> void:
	# A darker shoulder yoke with cyan piping along its seam.
	_fill_within(PackedVector2Array([Vector2(-60, -200), Vector2(60, -200), Vector2(60, -81), Vector2(-60, -76)]), torso, body.darkened(0.2))
	var left := _span_at(torso, -76.5)
	var right := _span_at(torso, -80.5)
	Smooth.stroke(self, PackedVector2Array([Vector2(left.x + 0.5, -76.4), Vector2(right.y - 0.5, -80.6)]), trim, 1.2)
	# A stand-up collar round the neck.
	_patch([Vector2(-16, -91), Vector2(15, -91), Vector2(14, -84.5), Vector2(-15, -84.5)], body.darkened(0.25), 2)
	# Piping down the far side seam.
	Smooth.stroke(self, PackedVector2Array([Vector2(-20.4, -74), Vector2(-18.6, -41)]), trim, 1.2)
	# The zip: metal teeth down the middle, with its pull at the top.
	Smooth.stroke(self, PackedVector2Array([Vector2(1.2, -81), Vector2(1.6, -40)]), Color(0.4, 0.43, 0.5), 2.2)
	Smooth.stroke(self, PackedVector2Array([Vector2(1.0, -81), Vector2(1.4, -40)]), Color(0.72, 0.75, 0.82), 0.9)
	_panel([Vector2(-0.4, -79), Vector2(3.0, -79), Vector2(2.6, -73), Vector2(0.0, -73)], Color(0.78, 0.8, 0.86), 1, 0.9)
	# The bolt badge on the chest.
	_patch([Vector2(9, -76), Vector2(4.5, -67), Vector2(8.5, -67), Vector2(6.5, -59), Vector2(14.5, -70), Vector2(10.5, -70)], trim, 0)
	Smooth.stroke(self, PackedVector2Array([Vector2(8.5, -74), Vector2(6.2, -69.4)]), Color(1, 1, 1, 0.55), 0.9)
	# A ribbed hem with a cyan stripe, and creases at the waist.
	_hem_band(torso, -41.0, body.darkened(0.22), true)
	var hem := _span_at(torso, -39.0)
	Smooth.stroke(self, PackedVector2Array([Vector2(hem.x + 0.6, -39.0), Vector2(hem.y - 0.6, -39.0)]), Color(trim, 0.8), 0.9)
	_fold(PackedVector2Array([Vector2(-20, -52), Vector2(-16.5, -48.5)]))
	_fold(PackedVector2Array([Vector2(17, -53), Vector2(14.5, -49)]))


func _pullover_hoodie(body: Color, trim: Color, torso: PackedVector2Array) -> void:
	# Drawstrings from the hood, with metal tips.
	for string in [[-6.0, -85.0, -7.0, -66.0], [4.0, -85.0, 5.0, -68.0]]:
		Smooth.stroke(self, PackedVector2Array([Vector2(string[0], string[1]), Vector2(string[2], string[3])]), CREAM, 1.8)
		Smooth.circle(self, Vector2(string[2], string[3] + 1.6), 1.7, Color(0.78, 0.8, 0.86))
	# A small print on the chest.
	Smooth.circle(self, Vector2(-1.0, -73.0), 3.6, INK)
	Smooth.circle(self, Vector2(-1.0, -73.0), 2.8, trim)
	Smooth.stroke(self, PackedVector2Array([Vector2(-2.6, -73), Vector2(0.6, -73)]), Color.WHITE, 1.0)
	# The kangaroo pocket across the belly, open at both sides, stitched along the top.
	var pocket := _panel([Vector2(-15.5, -60), Vector2(12.5, -60), Vector2(17.5, -43.5), Vector2(-19.5, -43.5)], body.darkened(0.05), 1, 1.3)
	_shade(pocket, -12.0, 10.0, body.lightened(0.06), body.darkened(0.14))
	Smooth.stroke(self, PackedVector2Array([Vector2(-14.2, -58.5), Vector2(-17.4, -51.0), Vector2(-17.0, -45.0)]), Color(0, 0, 0, 0.3), 1.2)
	Smooth.stroke(self, PackedVector2Array([Vector2(11.4, -58.5), Vector2(15.0, -51.0), Vector2(15.4, -45.0)]), Color(0, 0, 0, 0.3), 1.2)
	_soft_line(PackedVector2Array([Vector2(-13.0, -58.0), Vector2(10.4, -58.0)]), Color(1, 1, 1, 0.2), 0.8)
	# A ribbed waistband, and creases.
	_hem_band(torso, -41.0, body.darkened(0.1), true)
	_fold(PackedVector2Array([Vector2(-21, -66), Vector2(-18, -62)]))
	_fold(PackedVector2Array([Vector2(17.5, -66), Vector2(15, -62)]))


func _zip_hoodie(body: Color, _torso: PackedVector2Array) -> void:
	# A black zip hoodie: a ribbed waistband, a zip with a pull tab, drawstrings
	# with metal tips, and a rounded front pocket.
	var band := Geometry2D.intersect_polygons(
		rounded(PackedVector2Array(TORSO_POINTS), 3),
		PackedVector2Array([Vector2(-40, -42), Vector2(40, -42), Vector2(40, 0), Vector2(-40, 0)])
	)
	for piece in band:
		Smooth.fill(self, piece, body.lightened(0.16))
	Smooth.stroke(self, PackedVector2Array([Vector2(-22, -42), Vector2(20, -42)]), INK, 1.6)
	for x in range(-16, 18, 5):
		Smooth.stroke(self, PackedVector2Array([Vector2(x, -40), Vector2(x, -35)]), body.darkened(0.2), 1.0)
	Smooth.stroke(self, PackedVector2Array([Vector2(-1, -86), Vector2(-1, -42)]), Color(0.72, 0.75, 0.82), 1.8)
	_patch([Vector2(-3.5, -78), Vector2(1.5, -78), Vector2(1, -70), Vector2(-3, -70)], Color(0.78, 0.8, 0.86), 1)
	for string in [[-6.0, -84.0, -7.5, -64.0], [4.0, -84.0, 5.5, -66.0]]:
		Smooth.stroke(self, PackedVector2Array([Vector2(string[0], string[1]), Vector2(string[2], string[3])]), CREAM, 1.8)
		Smooth.circle(self, Vector2(string[2], string[3] + 1.5), 1.8, Color(0.78, 0.8, 0.86))
	_panel([Vector2(-14, -60), Vector2(12, -60), Vector2(16, -45), Vector2(-17, -45)], body.lightened(0.1), 1, 1.3)
	Smooth.stroke(self, PackedVector2Array([Vector2(-11, -59), Vector2(-16, -46)]), INK, 1.4)
	Smooth.stroke(self, PackedVector2Array([Vector2(9, -59), Vector2(15, -46)]), INK, 1.4)
	Smooth.stroke(self, PackedVector2Array([Vector2(-1, -60), Vector2(-1, -45)]), Color(0.72, 0.75, 0.82), 1.8)
	_fold(PackedVector2Array([Vector2(-21, -66), Vector2(-18, -62)]), 0.3)
	_fold(PackedVector2Array([Vector2(17.5, -66), Vector2(15, -62)]), 0.3)


func _crew_sweatshirt(body: Color, trim: Color, torso: PackedVector2Array) -> void:
	# A ribbed crew collar, showing at the sides of the head.
	var collar := PackedVector2Array([Vector2(-17, -89), Vector2(-9, -82), Vector2(0, -80.5), Vector2(9, -82), Vector2(16, -89)])
	Smooth.stroke(self, collar, INK, 4.6)
	Smooth.stroke(self, collar, body.lightened(0.14), 2.8)
	# Raglan seams from the collar down to the underarms.
	Smooth.stroke(self, PackedVector2Array([Vector2(-14, -85), Vector2(-21.5, -66)]), Color(0, 0, 0, 0.3), 0.9)
	Smooth.stroke(self, PackedVector2Array([Vector2(12, -85), Vector2(19, -68)]), Color(0, 0, 0, 0.3), 0.9)
	# A small logo on the chest.
	_panel([Vector2(-12.5, -72), Vector2(-3, -72), Vector2(-3, -65), Vector2(-12.5, -65)], trim, 2, 0.9)
	for line: Array in [[-70.2, 7.0], [-67.0, 5.0]]:
		Smooth.stroke(self, PackedVector2Array([Vector2(-11.2, line[0]), Vector2(-11.2 + float(line[1]), line[0])]), body, 1.2)
	# A ribbed hem, and creases.
	_hem_band(torso, -41.0, body.darkened(0.08), true)
	_fold(PackedVector2Array([Vector2(-21, -52), Vector2(-17.5, -48.5)]))
	_fold(PackedVector2Array([Vector2(17, -53), Vector2(14.5, -49)]))


# --- The tutorial's training dummy ---------------------------------------------------

## A burlap sack head tied at the neck, a tuft of straw on top, stitched X eyes and a
## stitched smile.
func _dummy_head(burlap: Color) -> void:
	for k in 6:
		var a := -PI * 0.5 + (float(k) - 2.5) * 0.22
		var root := PHOTO_HEAD_CENTER + Vector2(0, -24)
		var tip := root + Vector2.from_angle(a) * 12.0
		Smooth.stroke(self, PackedVector2Array([root, tip]), INK, 3.0)
		Smooth.stroke(self, PackedVector2Array([root, tip]), Color(0.96, 0.82, 0.4), 1.5)
	var sack := PackedVector2Array()
	for k in 40:
		var t := TAU * k / 40.0
		var lump := 1.0 + 0.03 * sin(t * 5.0 + 0.7)
		sack.append(PHOTO_HEAD_CENTER + Vector2(cos(t) * 24.0, sin(t) * 27.0) * lump + Vector2(0, 2))
	var head := _patch(sack, burlap, 0)
	_shade(head, -12.0, 12.0, burlap.lightened(0.12), burlap.darkened(0.16))
	# A faint weave.
	for k in 4:
		var y := PHOTO_HEAD_CENTER.y - 14.0 + k * 9.0
		_soft_line(PackedVector2Array([Vector2(-18, y), Vector2(0, y + 1.0), Vector2(18, y)]), Color(0.45, 0.32, 0.18, 0.16), 0.8)
	# Stitched X eyes and a smile.
	for eye: Vector2 in [Vector2(-8, -116), Vector2(8, -116)]:
		Smooth.stroke(self, PackedVector2Array([eye + Vector2(-3, -3), eye + Vector2(3, 3)]), INK, 2.0)
		Smooth.stroke(self, PackedVector2Array([eye + Vector2(3, -3), eye + Vector2(-3, 3)]), INK, 2.0)
	var smile := _curve_through(PackedVector2Array([Vector2(-9, -102), Vector2(0, -98), Vector2(9, -102)]), 6)
	Smooth.stroke(self, smile, INK, 1.6)
	for k in 5:
		var at := _point_along(smile, (float(k) + 0.5) / 5.0)
		Smooth.stroke(self, PackedVector2Array([at + Vector2(0, -2), at + Vector2(0, 2)]), INK, 1.1)
	# The rope tie under the chin.
	Smooth.stroke(self, PackedVector2Array([Vector2(-12, -86), Vector2(0, -84.5), Vector2(12, -86)]), INK, 4.4)
	Smooth.stroke(self, PackedVector2Array([Vector2(-11, -86), Vector2(0, -84.5), Vector2(11, -86)]), Color(0.66, 0.5, 0.3), 2.4)


## Burlap with a red-and-white target on the chest, a stitched patch and a rope belt.
func _dummy_body(burlap: Color, red: Color, torso: PackedVector2Array) -> void:
	var center := Vector2(-1, -63)
	Smooth.circle(self, center, 12.2, INK)
	for ring: Array in [[11.0, red], [8.0, Color(0.98, 0.96, 0.92)], [5.0, red], [2.2, Color(0.98, 0.96, 0.92)]]:
		Smooth.circle(self, center, ring[0], ring[1])
	# A patch sewn on with cross stitches.
	_panel(TechPhone.rounded_rect(Rect2(-19, -54, 8, 7), 1.2), burlap.darkened(0.08), 0, 0.9)
	for k in 3:
		var at := Vector2(-17.6 + k * 2.6, -54.6)
		Smooth.stroke(self, PackedVector2Array([at + Vector2(-0.8, -0.8), at + Vector2(0.8, 0.8)]), INK, 0.8)
	# A stitched seam down the side.
	_stitch(PackedVector2Array([Vector2(13, -80), Vector2(15, -60), Vector2(14, -44)]), Color(0.4, 0.28, 0.16, 0.8), 0.8, 1.6, 1.4)
	# The rope belt with its knot.
	var span := _span_at(torso, -42.0)
	Smooth.stroke(self, PackedVector2Array([Vector2(span.x, -42), Vector2(span.y, -42)]), INK, 4.6)
	Smooth.stroke(self, PackedVector2Array([Vector2(span.x + 0.6, -42), Vector2(span.y - 0.6, -42)]), Color(0.66, 0.5, 0.3), 2.6)
	var x := span.x + 2.0
	while x < span.y - 1.5:
		Smooth.stroke(self, PackedVector2Array([Vector2(x, -43.2), Vector2(x + 1.2, -40.8)]), Color(0.45, 0.32, 0.18, 0.6), 0.7)
		x += 2.4
	for tail: Array in [[Vector2(6, -42), Vector2(4, -34)], [Vector2(7, -42), Vector2(10, -35)]]:
		Smooth.stroke(self, PackedVector2Array([tail[0], tail[1]]), INK, 3.2)
		Smooth.stroke(self, PackedVector2Array([tail[0], tail[1]]), Color(0.66, 0.5, 0.3), 1.6)
	Smooth.circle(self, Vector2(6.5, -42), 2.4, INK)
	Smooth.circle(self, Vector2(6.5, -42), 1.6, Color(0.66, 0.5, 0.3))


## A wooden block foot with grain lines.
func _dummy_foot() -> void:
	var wood := Color(0.56, 0.37, 0.21)
	var block := _patch([Vector2(-9.5, -10), Vector2(13.5, -10), Vector2(14.5, 1.6), Vector2(-10.5, 1.6)], wood, 2)
	_shade(block, -5.0, 9.0, wood.lightened(0.14), wood.darkened(0.18))
	for y in [-6.5, -2.5]:
		_soft_line(PackedVector2Array([Vector2(-7, y), Vector2(2, y + 0.6), Vector2(11, y - 0.3)]), Color(0.3, 0.18, 0.08, 0.4), 0.8)
	for nail: Vector2 in [Vector2(-6.5, -7.6), Vector2(10.5, -7.6)]:
		Smooth.circle(self, nail, 0.9, Color(0.75, 0.76, 0.8))
