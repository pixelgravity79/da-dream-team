class_name FighterArt
extends Node2D

const INK := Color("#233046")
const CREAM := Color("#fff4dc")
const STEEL := Color("#aebfd1")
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
var arm_angle := 0.25:
	set(value):
		if not is_equal_approx(value, arm_angle):
			arm_angle = value
			queue_redraw()


func _init() -> void:
	# Photo heads are drawn far below their source size; mipmaps keep them smooth.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Fills `points` with an ink outline. The corners are rounded off first (`smooth`
## rounds of corner cutting; 0 keeps them sharp, e.g. for a lightning bolt).
func _patch(points: PackedVector2Array, fill: Color, smooth: int = 3) -> PackedVector2Array:
	var shape := rounded(points, smooth)
	draw_colored_polygon(shape, fill)
	var ring := shape.duplicate()
	ring.append(shape[0])
	draw_polyline(ring, INK, 2.6, true)
	return shape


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
		draw_colored_polygon(piece, light)
	var shadow := PackedVector2Array([Vector2(right, -400), Vector2(200, -400), Vector2(200, 400), Vector2(right, 400)])
	for piece in Geometry2D.intersect_polygons(shape, shadow):
		draw_colored_polygon(piece, dark)


func _draw() -> void:
	if character == null:
		return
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
	# Two legs, each a rounded column (the tops hide under the body).
	for leg in [[-18.0, -1.0], [1.0, 17.0]]:
		var shape := _patch(
			[Vector2(leg[0] + 1.0, -46), Vector2(leg[1], -46), Vector2(leg[1] + 0.5, -6), Vector2(leg[0], -6)],
			pants,
			2
		)
		_shade(shape, leg[0] + 4.0, leg[1] - 4.0, pants.lightened(0.1), pants.darkened(0.2))
		var outline := shape.duplicate()
		outline.append(shape[0])
		draw_polyline(outline, INK, 2.6, true)
		if hat_expert:
			# A pale stitched seam down each jean leg.
			var seam_x: float = (leg[0] + leg[1]) * 0.5 + 2.0
			draw_line(Vector2(seam_x, -32), Vector2(seam_x, -9), Color(0.55, 0.68, 0.88, 0.6), 1.2, true)
	if hat_expert:
		_draw_sneakers(trim)
	for foot in ([] if hat_expert else [-13, 11]):
		var shoe := body.darkened(0.32)
		_patch(
			[
				Vector2(foot - 8, -11),
				Vector2(foot + 4, -11),
				Vector2(foot + 13, -5),
				Vector2(foot + 12, 1),
				Vector2(foot - 9, 1)
			],
			shoe
		)
		draw_line(Vector2(foot - 5, -8), Vector2(foot + 3, -8), Color(1, 1, 1, 0.3), 2.0, true)
	# The body: a rounded bean, wider at the shoulders, shaded so it reads as round.
	var torso := _patch(PackedVector2Array(TORSO_POINTS), body)
	_shade(torso, -15.0, 11.0, body.lightened(0.12), body.darkened(0.14))
	# The outline again over the shading.
	var ring := torso.duplicate()
	ring.append(torso[0])
	draw_polyline(ring, INK, 2.6, true)
	if face == null:
		_draw_vector_head(id, skin, body, trim)
		_draw_costume_body(id, body, trim)
	else:
		_draw_costume_body(id, body, trim)
		_draw_photo_head(face)
	# The shoulder pivot is local to the mirrored costume.
	# A rounded sleeve from a round shoulder to a round hand.
	draw_set_transform(Vector2(6, -78), arm_angle, Vector2.ONE)
	var sleeve := body.lightened(0.06) if hat_expert else body.darkened(0.12)
	draw_circle(Vector2.ZERO, 7.2, INK, true, -1, true)
	draw_line(Vector2.ZERO, Vector2(19, 2), INK, 13.5, true)
	draw_circle(Vector2(19, 2), 6.7, INK, true, -1, true)
	draw_circle(Vector2.ZERO, 5.0, sleeve, true, -1, true)
	draw_line(Vector2.ZERO, Vector2(19, 2), sleeve, 9.5, true)
	draw_circle(Vector2(19, 2), 4.7, sleeve, true, -1, true)
	draw_line(Vector2(1, -2.5), Vector2(17, -1.5), Color(1, 1, 1, 0.18), 2.5, true)
	if hat_expert:
		# A ribbed cuff at the wrist.
		draw_line(Vector2(15.5, 2), Vector2(19.5, 2), INK, 11.0, true)
		draw_line(Vector2(16, 2), Vector2(19, 2), body.lightened(0.22), 8.0, true)
	draw_circle(Vector2(23, 2), 6.8, INK, true, -1, true)
	draw_circle(Vector2(23, 2), 4.9, skin, true, -1, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Hat Expert's hood, bunched up behind his head (drawn first, so the head covers most
## of it and it shows as a soft collar at the sides).
func _draw_hood(body: Color) -> void:
	var hood := _patch(
		[Vector2(-31, -101), Vector2(-25, -118), Vector2(25, -118), Vector2(31, -101), Vector2(25, -84), Vector2(-27, -84)],
		body.lightened(0.1),
		3
	)
	_shade(hood, -20.0, 18.0, body.lightened(0.2), body.darkened(0.05))


## Hat Expert's red high-top sneakers: white soles, a white toe cap and white laces.
func _draw_sneakers(red: Color) -> void:
	for foot in [-13, 11]:
		_patch(
			[Vector2(foot - 8, -14), Vector2(foot + 3, -14), Vector2(foot + 6, -8), Vector2(foot + 13, -5), Vector2(foot + 12, -2), Vector2(foot - 9, -2)],
			red,
			2
		)
		_patch(
			[Vector2(foot - 10, -3), Vector2(foot + 13, -3), Vector2(foot + 13, 1), Vector2(foot - 10, 1)],
			Color(0.97, 0.97, 0.95),
			1
		)
		draw_circle(Vector2(foot + 9, -5), 2.6, Color(0.97, 0.97, 0.95), true, -1, true)
		for k in 2:
			draw_line(Vector2(foot - 3 + k * 3, -12), Vector2(foot - 1 + k * 3, -9), Color(0.97, 0.97, 0.95), 1.6, true)


func _draw_photo_head(face: Texture2D) -> void:
	var half := PHOTO_HEAD_SIZE * 0.5
	draw_texture_rect(face, Rect2(PHOTO_HEAD_CENTER - half, PHOTO_HEAD_SIZE), false)
	var ring := PackedVector2Array()
	for i in PHOTO_OUTLINE_SEGMENTS + 1:
		var t := TAU * float(i) / PHOTO_OUTLINE_SEGMENTS
		ring.append(PHOTO_HEAD_CENTER + Vector2(cos(t), sin(t)) * (half - Vector2(0.6, 0.6)))
	draw_polyline(ring, INK, 2.4, true)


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
	draw_circle(Vector2(10, -111), 2.5, INK, true, -1, true)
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
			draw_line(Vector2(-15, -124), Vector2(16, -123), STEEL, 2, true)
			draw_arc(Vector2(10, -97), 5, PI, TAU, 10, INK, 3, true)
		"nova_spark":
			draw_line(Vector2(-17, -112), Vector2(20, -113), Color(trim, 0.28), 19, true)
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
			draw_line(Vector2(5, -115), Vector2(14, -115), Color.WHITE, 2, true)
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
			draw_line(Vector2(-17, -124), Vector2(18, -125), trim, 3, true)
			draw_circle(Vector2(4, -133), 3, trim, true, -1, true)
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
		"chef_bruno":
			# Scientist's lab coat: shirt in the V-neck, lapels, seam, buttons, pens in a pocket.
			_patch([Vector2(-8, -88), Vector2(8, -88), Vector2(0, -68)], trim, 1)
			draw_polyline(PackedVector2Array([Vector2(-11, -88), Vector2(0, -66), Vector2(11, -88)]), INK, 2.4, true)
			draw_line(Vector2(0, -66), Vector2(0, -36), INK, 2.0, true)
			for button_y in [-58, -47]:
				draw_circle(Vector2(4, button_y), 1.8, INK, true, -1, true)
			draw_line(Vector2(-14, -64), Vector2(-14, -57), Color("#3f7ee8"), 2.6, true)
			draw_line(Vector2(-10, -63), Vector2(-10, -57), Color("#e2483d"), 2.6, true)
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
			draw_line(Vector2(-5, -77), Vector2(-7, -64), CREAM, 2, true)
			draw_line(Vector2(1, -78), Vector2(3, -68), CREAM, 2, true)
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
				draw_colored_polygon(piece, body.lightened(0.16))
			draw_line(Vector2(-22, -42), Vector2(20, -42), INK, 1.6, true)
			for x in range(-16, 18, 5):
				draw_line(Vector2(x, -40), Vector2(x, -35), body.darkened(0.2), 1.0, true)
			draw_line(Vector2(-1, -86), Vector2(-1, -42), Color(0.72, 0.75, 0.82), 1.8, true)
			_patch([Vector2(-3.5, -78), Vector2(1.5, -78), Vector2(1, -70), Vector2(-3, -70)], Color(0.78, 0.8, 0.86), 1)
			for string in [[-6.0, -84.0, -7.5, -64.0], [4.0, -84.0, 5.5, -66.0]]:
				draw_line(Vector2(string[0], string[1]), Vector2(string[2], string[3]), CREAM, 1.8, true)
				draw_circle(Vector2(string[2], string[3] + 1.5), 1.8, Color(0.78, 0.8, 0.86), true, -1, true)
			_patch(
				[Vector2(-14, -60), Vector2(12, -60), Vector2(16, -45), Vector2(-17, -45)], body.lightened(0.1), 2
			)
			draw_line(Vector2(-11, -59), Vector2(-16, -46), INK, 1.4, true)
			draw_line(Vector2(9, -59), Vector2(15, -46), INK, 1.4, true)
			draw_line(Vector2(-1, -60), Vector2(-1, -45), Color(0.72, 0.75, 0.82), 1.8, true)
		"captain_barnaby":
			for y in [-70, -59, -48]:
				draw_circle(Vector2(-6, y), 2.6, trim, true, -1, true)
