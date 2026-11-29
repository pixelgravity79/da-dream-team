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


func _patch(points: PackedVector2Array, fill: Color) -> void:
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, INK, 2.4, true)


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
			Color("#9659cb")
		)
	_patch(
		[
			Vector2(-16, -42),
			Vector2(15, -42),
			Vector2(17, -7),
			Vector2(5, -7),
			Vector2(0, -28),
			Vector2(-6, -7),
			Vector2(-18, -7)
		],
		INK.lightened(0.15)
	)
	for foot in [-13, 11]:
		_patch(
			[
				Vector2(foot - 7, -9),
				Vector2(foot + 5, -9),
				Vector2(foot + 12, -4),
				Vector2(foot + 11, 0),
				Vector2(foot - 8, 0)
			],
			body.darkened(0.32)
		)
	_patch(
		[
			Vector2(-13, -89),
			Vector2(11, -89),
			Vector2(19, -79),
			Vector2(17, -35),
			Vector2(-18, -35),
			Vector2(-22, -70)
		],
		body
	)
	if face == null:
		_draw_vector_head(id, skin, body, trim)
		_draw_costume_body(id, body, trim)
	else:
		_draw_costume_body(id, body, trim)
		_draw_photo_head(face)
	# The shoulder pivot is local to the mirrored costume.
	draw_set_transform(Vector2(6, -78), arm_angle, Vector2.ONE)
	draw_line(Vector2.ZERO, Vector2(19, 2), INK, 13, true)
	draw_line(Vector2.ZERO, Vector2(19, 2), body.darkened(0.12), 9, true)
	draw_circle(Vector2(23, 2), 6.5, INK, true, -1, true)
	draw_circle(Vector2(23, 2), 4.6, skin, true, -1, true)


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
			_patch([Vector2(-8, -88), Vector2(8, -88), Vector2(0, -68)], trim)
			draw_polyline(PackedVector2Array([Vector2(-11, -88), Vector2(0, -66), Vector2(11, -88)]), INK, 2.4, true)
			draw_line(Vector2(0, -66), Vector2(0, -36), INK, 2.0, true)
			for button_y in [-58, -47]:
				draw_circle(Vector2(4, button_y), 1.8, INK, true, -1, true)
			draw_line(Vector2(-14, -64), Vector2(-14, -57), Color("#3f7ee8"), 2.6, true)
			draw_line(Vector2(-10, -63), Vector2(-10, -57), Color("#e2483d"), 2.6, true)
			_patch([Vector2(-17, -59), Vector2(-6, -59), Vector2(-6, -50), Vector2(-16, -50)], body.darkened(0.06))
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
				trim
			)
		"rico_skater":
			_patch(
				[Vector2(-21, -90), Vector2(-7, -88), Vector2(11, -90), Vector2(5, -76), Vector2(-9, -74)],
				body.darkened(0.32)
			)
			draw_line(Vector2(-5, -77), Vector2(-7, -64), CREAM, 2, true)
			draw_line(Vector2(1, -78), Vector2(3, -68), CREAM, 2, true)
			_patch(
				[Vector2(-9, -53), Vector2(7, -53), Vector2(13, -43), Vector2(-14, -43)], body.darkened(0.18)
			)
		"captain_barnaby":
			for y in [-70, -59, -48]:
				draw_circle(Vector2(-6, y), 2.6, trim, true, -1, true)
