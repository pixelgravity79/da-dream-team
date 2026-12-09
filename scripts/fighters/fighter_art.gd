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
func _shade(shape: PackedVector2Array, left: float, right: float, light: Color, dark: Color) -> void:
	var lit := PackedVector2Array([Vector2(-200, -400), Vector2(left, -400), Vector2(left, 400), Vector2(-200, 400)])
	for piece in Geometry2D.intersect_polygons(shape, lit):
		Smooth.fill(self, piece, light)
	var shadow := PackedVector2Array([Vector2(right, -400), Vector2(200, -400), Vector2(200, 400), Vector2(right, 400)])
	for piece in Geometry2D.intersect_polygons(shape, shadow):
		Smooth.fill(self, piece, dark)


func _draw() -> void:
	if character == null:
		return
	# Everything below is one batched draw (see Smooth.begin), split only around the photo.
	Smooth.begin(self)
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
	var hat_expert := id == "hat_expert"
	if hat_expert:
		_draw_hood(body)
	# Hat Expert wears jeans; everyone else dark trousers.
	var pants := Color(0.25, 0.37, 0.58) if hat_expert else INK.lightened(0.15)
	if id == "top_dog":
		# Top Dog's legs are his fur.
		pants = body.lightened(0.05)
	# Two legs, each a rounded column (the tops hide under the body).
	if grounded:
		# Soft contact shadows where the shoes meet the ground.
		for foot in [[-13.0, foot_drop.x], [11.0, foot_drop.y]]:
			_ellipse(Vector2(foot[0] + 2.0, 1.5 + foot[1]), Vector2(15.0, 3.6), Color(0.05, 0.08, 0.06, 0.28))
			_ellipse(Vector2(foot[0] + 2.0, 1.5 + foot[1]), Vector2(10.0, 2.2), Color(0.05, 0.08, 0.06, 0.25))
	for leg in [[-18.0, -1.0, foot_drop.x], [1.0, 17.0, foot_drop.y]]:
		var shape := _patch(
			[Vector2(leg[0] + 1.0, -46), Vector2(leg[1], -46), Vector2(leg[1] + 0.5, -6 + leg[2]), Vector2(leg[0], -6 + leg[2])],
			pants,
			2
		)
		_shade(shape, leg[0] + 4.0, leg[1] - 4.0, pants.lightened(0.1), pants.darkened(0.2))
		if hat_expert:
			# A pale stitched seam down each jean leg.
			var seam_x: float = (leg[0] + leg[1]) * 0.5 + 2.0
			Smooth.stroke(self, PackedVector2Array([Vector2(seam_x, -32), Vector2(seam_x, -9)]), Color(0.55, 0.68, 0.88, 0.6), 1.2)
	_draw_shoes(id, body, trim)
	# The body: a rounded bean, wider at the shoulders, shaded so it reads as round.
	var torso := _patch(PackedVector2Array(TORSO_POINTS), body)
	_shade(torso, -15.0, 11.0, body.lightened(0.12), body.darkened(0.14))
	if face == null:
		_draw_vector_head(id, skin, body, trim)
		_draw_costume_body(id, body, trim)
	else:
		_draw_costume_body(id, body, trim)
		_draw_photo_head(face)
	# The shoulder pivot is local to the mirrored costume.
	# A rounded sleeve from a round shoulder to a round hand.


## The throwing arm, on its own layer (ShoulderLayer) at the shoulder: turning it is a
## rotation, so aiming never redraws the whole fighter (a full redraw with its crisp
## outlines costs several milliseconds).
func _draw_arm(on: CanvasItem) -> void:
	if character == null:
		return
	Smooth.begin(on)
	_draw_arm_shapes(on)
	Smooth.end(on)


func _draw_arm_shapes(on: CanvasItem) -> void:
	var body := character.body_color
	var skin := character.head_color
	var hat_expert := character.fighter_id == "hat_expert"
	var sleeve := body.lightened(0.06) if hat_expert else body.darkened(0.12)
	Smooth.circle(on, Vector2.ZERO, 7.2, INK)
	Smooth.stroke(on, PackedVector2Array([Vector2.ZERO, Vector2(19, 2)]), INK, 13.5)
	Smooth.circle(on, Vector2(19, 2), 6.7, INK)
	Smooth.circle(on, Vector2.ZERO, 5.0, sleeve)
	Smooth.stroke(on, PackedVector2Array([Vector2.ZERO, Vector2(19, 2)]), sleeve, 9.5)
	Smooth.circle(on, Vector2(19, 2), 4.7, sleeve)
	Smooth.stroke(on, PackedVector2Array([Vector2(1, -2.5), Vector2(17, -1.5)]), Color(1, 1, 1, 0.18), 2.5)
	if hat_expert:
		# A ribbed cuff at the wrist.
		Smooth.stroke(on, PackedVector2Array([Vector2(15.5, 2), Vector2(19.5, 2)]), INK, 11.0)
		Smooth.stroke(on, PackedVector2Array([Vector2(16, 2), Vector2(19, 2)]), body.lightened(0.22), 8.0)
	Smooth.circle(on, Vector2(23, 2), 6.8, INK)
	Smooth.circle(on, Vector2(23, 2), 4.9, skin)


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


## Each fighter's own shoes, on both feet (each lowered to the ground under it):
##   Beanie Master   glossy black captain's boots, a stacked heel and a gold buckle
##   Scientist       clean white lab sneakers with green side stripes
##   Electric Master dark tech runners with a glowing cyan sole and a lightning bolt
##   Beanie Expert   light-blue skate shoes on a thick gum sole, with a white side stripe
##   Hat Expert      red high-tops with white soles, toe caps and laces
func _draw_shoes(id: String, body: Color, trim: Color) -> void:
	for foot in [[-13.0, foot_drop.x], [11.0, foot_drop.y]]:
		# The batch is sent before each change of origin, so each shoe lands where it should.
		Smooth.flush(self)
		draw_set_transform(Vector2(foot[0], foot[1]), 0.0, Vector2.ONE)
		match id:
			"captain_barnaby": _boot(trim)
			"chef_bruno": _lab_sneaker(trim)
			"nova_spark": _tech_runner(trim)
			"rico_skater": _skate_shoe(trim)
			"hat_expert": _high_top(trim)
			"top_dog": _paw(body)
			_: _sneaker(body.darkened(0.32), WHITE_SOLE)
		Smooth.flush(self)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The common shoe: an upper with a rounded toe, on a sole. Returns the upper's shape.
func _sneaker(upper: Color, sole: Color, top: float = -13.0, sole_depth: float = 4.5) -> PackedVector2Array:
	var shape := _patch(
		[Vector2(-8, top), Vector2(2, top), Vector2(5, -9), Vector2(12, -6.5), Vector2(14.5, -3), Vector2(-9.5, -3)],
		upper,
		2
	)
	_shade(shape, -4.0, 8.0, upper.lightened(0.12), upper.darkened(0.12))
	_patch(
		[Vector2(-10.5, -sole_depth + 1.0), Vector2(15, -sole_depth + 1.0), Vector2(14.5, 1.5), Vector2(-10.5, 1.5)],
		sole,
		1
	)
	return shape


func _laces(color: Color) -> void:
	# Short crossings over the tongue.
	for k in 3:
		var at := Vector2(1.0 + k * 2.4, -10.5 + k * 1.1)
		Smooth.stroke(self, PackedVector2Array([at + Vector2(-1.2, -0.8), at + Vector2(1.2, 0.8)]), color, 1.3)


func _boot(buckle: Color) -> void:
	var leather := Color(0.1, 0.1, 0.13)
	_patch(
		[Vector2(-8.5, -22), Vector2(3, -22), Vector2(4, -10), Vector2(12, -7), Vector2(14.5, -3), Vector2(-9.5, -3)],
		leather,
		2
	)
	# A stacked heel and a thin leather sole.
	_patch([Vector2(-10, -4), Vector2(-2, -4), Vector2(-2.5, 1.5), Vector2(-9.5, 1.5)], Color(0.28, 0.17, 0.1), 1)
	_patch([Vector2(-2, -3.5), Vector2(15, -3.5), Vector2(14.5, -0.5), Vector2(-2, -0.5)], Color(0.28, 0.17, 0.1), 1)
	# Polish shine on the toe and the shaft, and a gold buckle strap.
	Smooth.arc(self, Vector2(10, -4.5), 2.6, PI * 1.15, PI * 1.5, Color(1, 1, 1, 0.4), 1.3)
	Smooth.stroke(self, PackedVector2Array([Vector2(-5.5, -19), Vector2(-5.5, -12)]), Color(1, 1, 1, 0.3), 1.8)
	Smooth.stroke(self, PackedVector2Array([Vector2(-8.5, -15), Vector2(3.5, -15)]), INK, 3.2)
	var buckle_box := PackedVector2Array([Vector2(-1.5, -17), Vector2(2.5, -17), Vector2(2.5, -13), Vector2(-1.5, -13)])
	Smooth.fill(self, buckle_box, buckle)
	Smooth.ring(self, buckle_box, INK, 1.0)


func _lab_sneaker(stripe: Color) -> void:
	_sneaker(Color(0.95, 0.96, 0.97), Color(0.78, 0.8, 0.84))
	# A toe cap seam, two green side stripes and grey laces.
	Smooth.arc(self, Vector2(10, -3), 5.0, PI * 1.05, PI * 1.55, Color(0.62, 0.66, 0.72), 1.3)
	for k in 2:
		Smooth.stroke(self, PackedVector2Array([Vector2(-6.0 + k * 3.5, -4.5), Vector2(-2.0 + k * 3.5, -11.0)]), stripe, 1.8)
	_laces(Color(0.55, 0.6, 0.68))


func _tech_runner(glow: Color) -> void:
	var upper := Color(0.13, 0.16, 0.3)
	_sneaker(upper, Color(0.12, 0.13, 0.2), -12.0)
	# A glowing line along the sole and a lightning bolt on the side.
	Smooth.stroke(self, PackedVector2Array([Vector2(-9.5, -1.2), Vector2(14, -1.2)]), Color(glow, 0.35), 4.0)
	Smooth.stroke(self, PackedVector2Array([Vector2(-9.5, -1.2), Vector2(14, -1.2)]), glow, 1.6)
	Smooth.stroke(self, PackedVector2Array([Vector2(-5, -10), Vector2(-1, -7.5), Vector2(-3, -6.5), Vector2(2, -4.5)]), glow, 1.5)
	_laces(Color(0.6, 0.85, 1.0, 0.8))


func _skate_shoe(upper: Color) -> void:
	# Flat and chunky: a low upper on a thick gum sole.
	var shape := _patch(
		[Vector2(-8, -12), Vector2(3, -12), Vector2(7, -8.5), Vector2(13.5, -7.5), Vector2(14.5, -4), Vector2(-9.5, -4)],
		upper,
		2
	)
	_shade(shape, -4.0, 8.0, upper.lightened(0.12), upper.darkened(0.12))
	_patch([Vector2(-10.5, -5), Vector2(15.5, -5), Vector2(15, 1.5), Vector2(-10.5, 1.5)], Color(0.8, 0.56, 0.32), 1)
	Smooth.stroke(self, PackedVector2Array([Vector2(-10, -2), Vector2(15, -2)]), Color(0.62, 0.4, 0.2, 0.7), 1.0)
	# A white side stripe swooping back, and a toe cap.
	Smooth.stroke(self, PackedVector2Array([Vector2(-8, -6.5), Vector2(-3, -7), Vector2(1, -9.5)]), WHITE_SOLE, 2.4)
	Smooth.arc(self, Vector2(11, -4.5), 4.0, PI * 1.05, PI * 1.6, upper.darkened(0.3), 1.3)
	_laces(WHITE_SOLE)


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


func _high_top(red: Color) -> void:
	_sneaker(red, WHITE_SOLE, -17.0)
	# A white toe cap, a round ankle patch and white laces.
	Smooth.arc(self, Vector2(10, -3), 5.0, PI * 1.0, PI * 1.6, WHITE_SOLE, 2.2)
	Smooth.circle(self, Vector2(-4.5, -12), 2.6, WHITE_SOLE)
	Smooth.arc(self, Vector2(-4.5, -12), 2.6, 0.0, TAU, INK, 1.0)
	for k in 3:
		Smooth.stroke(self, PackedVector2Array([Vector2(-0.5 + k * 2.2, -15.0 + k * 2.0), Vector2(2.5 + k * 2.2, -13.5 + k * 2.0)]), WHITE_SOLE, 1.5)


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


## Outfit details below the neck: lab coat, bolt, hoodie, buttons.
func _draw_costume_body(id: String, body: Color, trim: Color) -> void:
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
		"chef_bruno":
			# Scientist's lab coat: shirt in the V-neck, lapels, seam, buttons, pens in a pocket.
			_patch([Vector2(-8, -88), Vector2(8, -88), Vector2(0, -68)], trim, 1)
			Smooth.stroke(self, PackedVector2Array([Vector2(-11, -88), Vector2(0, -66), Vector2(11, -88)]), INK, 2.4)
			Smooth.stroke(self, PackedVector2Array([Vector2(0, -66), Vector2(0, -36)]), INK, 2.0)
			for button_y in [-58, -47]:
				Smooth.circle(self, Vector2(4, button_y), 1.8, INK)
			Smooth.stroke(self, PackedVector2Array([Vector2(-14, -64), Vector2(-14, -57)]), Color("#3f7ee8"), 2.6)
			Smooth.stroke(self, PackedVector2Array([Vector2(-10, -63), Vector2(-10, -57)]), Color("#e2483d"), 2.6)
			_patch([Vector2(-17, -59), Vector2(-6, -59), Vector2(-6, -50), Vector2(-16, -50)], body.darkened(0.06), 2)
		"nova_spark":
			_patch(
				[
					Vector2(0, -83),
					Vector2(-9, -66),
					Vector2(-1, -66),
					Vector2(-4, -55),
					Vector2(10, -72),
					Vector2(2, -72)
				],
				trim,
				0
			)
		"rico_skater":
			_patch(
				[Vector2(-21, -90), Vector2(-7, -88), Vector2(11, -90), Vector2(5, -76), Vector2(-9, -74)],
				body.darkened(0.32)
			)
			Smooth.stroke(self, PackedVector2Array([Vector2(-5, -77), Vector2(-7, -64)]), CREAM, 2)
			Smooth.stroke(self, PackedVector2Array([Vector2(1, -78), Vector2(3, -68)]), CREAM, 2)
			_patch(
				[Vector2(-9, -53), Vector2(7, -53), Vector2(13, -43), Vector2(-14, -43)], body.darkened(0.18), 1
			)
		"hat_expert":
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
			_patch(
				[Vector2(-14, -60), Vector2(12, -60), Vector2(16, -45), Vector2(-17, -45)], body.lightened(0.1), 2
			)
			Smooth.stroke(self, PackedVector2Array([Vector2(-11, -59), Vector2(-16, -46)]), INK, 1.4)
			Smooth.stroke(self, PackedVector2Array([Vector2(9, -59), Vector2(15, -46)]), INK, 1.4)
			Smooth.stroke(self, PackedVector2Array([Vector2(-1, -60), Vector2(-1, -45)]), Color(0.72, 0.75, 0.82), 1.8)
		"captain_barnaby":
			for y in [-70, -59, -48]:
				Smooth.circle(self, Vector2(-6, y), 2.6, trim)
