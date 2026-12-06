extends Node2D

const INK := Color("#253048")

## Mini clones are this fraction of a full fighter, centred on the projectile.
const CLONE_SCALE := 0.3
## A fighter is drawn from its feet (y = 0) up to about y = -140.
const CLONE_HALF_HEIGHT := 70.0

var weapon: WeaponData:
	set(value):
		weapon = value
		if value != null:
			primary_color = value.primary_color
			accent_color = value.accent_color
		_sync_clone()
		queue_redraw()
## The thrower. A `throws_clone` weapon is drawn as a mini copy of this fighter.
var clone_character: CharacterData:
	set(value):
		if value == clone_character:
			return
		clone_character = value
		_sync_clone()
		queue_redraw()

var _clone: FighterArt
## Per-throw colors. Assigning `weapon` resets them to the weapon's own colors;
## Projectile then sets them (a random hue for `random_color` weapons).
var primary_color := Color.WHITE:
	set(value):
		primary_color = value
		queue_redraw()
var accent_color := Color.WHITE:
	set(value):
		accent_color = value
		queue_redraw()


func is_showing_clone() -> bool:
	return _clone != null and _clone.visible


func _sync_clone() -> void:
	var wanted: CharacterData = clone_character if weapon != null and weapon.throws_clone else null
	if wanted == null:
		if _clone != null:
			_clone.visible = false
		return
	if _clone == null:
		_clone = FighterArt.new()
		_clone.name = "Clone"
		_clone.scale = Vector2.ONE * CLONE_SCALE
		_clone.position = Vector2(0, CLONE_HALF_HEIGHT * CLONE_SCALE)
		add_child(_clone)
	_clone.character = wanted
	_clone.visible = true


func _draw() -> void:
	if weapon == null or is_showing_clone():
		return
	var body := primary_color
	var trim := accent_color
	match weapon.special_type:
		WeaponData.SpecialType.DASH_BOOST:
			draw_line(Vector2(-17, 8), Vector2(3, -2), INK, 8, true)
			draw_line(Vector2(-17, 8), Vector2(3, -2), trim, 5, true)
			draw_circle(Vector2(5, -2), 12, INK, true, -1, true)
			draw_circle(Vector2(5, -2), 10, body, true, -1, true)
			draw_arc(Vector2(5, -2), 7, PI, 1.65 * PI, 12, Color.WHITE, 2, true)
			draw_circle(Vector2(5, -2), 3, INK, true, -1, true)
		WeaponData.SpecialType.TRIPLE_SPLIT:
			draw_circle(Vector2.ZERO, 17, Color(body, 0.25), true, -1, true)
			draw_circle(Vector2.ZERO, 12, trim, true, -1, true)
			draw_circle(Vector2.ZERO, 9, body, true, -1, true)
			draw_colored_polygon(
				[
					Vector2(4, -10),
					Vector2(-6, 1),
					Vector2(-1, 1),
					Vector2(-4, 10),
					Vector2(7, -2),
					Vector2(2, -2)
				],
				Color.WHITE
			)
		WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
			_draw_snowflake(body, trim)
		WeaponData.SpecialType.VERTICAL_DROP:
			_draw_beanie(body, trim)
		WeaponData.SpecialType.HAT_TRICK:
			_draw_duck(body, trim)


## Six-armed snowflake (Beanie Expert). Ink pass first so arms never overlap outlines.
func _draw_snowflake(body: Color, trim: Color) -> void:
	var strokes: Array[PackedVector2Array] = []
	for i in 6:
		var dir := Vector2.from_angle(TAU * i / 6.0)
		var side := dir.orthogonal()
		var fork := dir * 10.0
		strokes.append(PackedVector2Array([Vector2.ZERO, dir * 19.0]))
		strokes.append(PackedVector2Array([fork + side * 6.5 + dir * 4.5, fork, fork - side * 6.5 + dir * 4.5]))
	for stroke in strokes:
		draw_polyline(stroke, INK, 5.0, true)
	for stroke in strokes:
		draw_polyline(stroke, body, 2.6, true)
	draw_circle(Vector2.ZERO, 5.0, INK, true, -1, true)
	draw_circle(Vector2.ZERO, 3.4, trim, true, -1, true)


## Knit beanie with a ribbed cuff and pom-pom (Beanie Master).
func _draw_beanie(body: Color, trim: Color) -> void:
	# Tall rounded dome sitting on the cuff, centred near the origin so it spins evenly.
	var dome := PackedVector2Array()
	for i in 17:
		var t := PI + PI * float(i) / 16.0
		dome.append(Vector2(cos(t) * 12.5, 5.0 + sin(t) * 20.0))
	draw_colored_polygon(dome, body)
	dome.append(dome[0])
	draw_polyline(dome, INK, 2.4, true)
	draw_line(Vector2(-11, -3), Vector2(11, -3), trim, 3.5, true)
	var cuff := PackedVector2Array(
		[Vector2(-14, 3), Vector2(14, 3), Vector2(13.5, 12), Vector2(-13.5, 12)]
	)
	draw_colored_polygon(cuff, trim)
	cuff.append(cuff[0])
	draw_polyline(cuff, INK, 2.4, true)
	for x in [-9, -4.5, 0, 4.5, 9]:
		draw_line(Vector2(x, 5), Vector2(x, 10), body.darkened(0.15), 1.6, true)
	draw_circle(Vector2(0, -16), 5.2, INK, true, -1, true)
	draw_circle(Vector2(0, -16), 3.7, Color.WHITE, true, -1, true)


## Hat Expert's rubber duck: one smooth body with an upturned tail, a wing, a big shiny
## eye and a two-part beak, shaded and glossy, wearing a little red cap and a red tie.
## Centred on the origin and about as big as the other weapons.
const DUCK_OUTLINE: Array[Vector2] = [
	Vector2(-20, -8), Vector2(-15, 1), Vector2(-12, 9), Vector2(-4, 13), Vector2(8, 12),
	Vector2(15, 6), Vector2(15, 0), Vector2(10, -4), Vector2(14, -10), Vector2(13, -17),
	Vector2(7, -21), Vector2(0, -19), Vector2(-3, -13), Vector2(-2, -6), Vector2(-11, -3),
]


func _draw_duck(body: Color, beak: Color) -> void:
	var red := Color("#e0332b")
	var shape := FighterArt.rounded(PackedVector2Array(DUCK_OUTLINE), 3)
	# Ink outline as a slightly bigger copy behind, then the body.
	var rim := PackedVector2Array()
	var centre := Vector2(0, -2)
	for p in shape:
		rim.append(p + (p - centre).normalized() * 1.6)
	draw_colored_polygon(rim, INK)
	draw_colored_polygon(shape, body)
	# Shading: a deeper yellow underneath, a soft gloss on the back and head.
	for piece in Geometry2D.intersect_polygons(shape, PackedVector2Array([Vector2(-30, 5), Vector2(30, 5), Vector2(30, 30), Vector2(-30, 30)])):
		draw_colored_polygon(piece, body.darkened(0.12))
	_gloss(Vector2(-8, 0), Vector2(5, 2.2), -0.35)
	_gloss(Vector2(3, -16), Vector2(3.2, 1.8), -0.5)
	# The wing.
	# The wing: swept back, with feathery tips.
	var wing := FighterArt.rounded(PackedVector2Array([
		Vector2(-12, 0), Vector2(0, -2), Vector2(5, 2), Vector2(2, 6), Vector2(-1, 5),
		Vector2(-3, 9), Vector2(-7, 7), Vector2(-9, 9), Vector2(-12, 5),
	]), 1)
	draw_colored_polygon(wing, body.darkened(0.08))
	var wing_ring := wing.duplicate()
	wing_ring.append(wing[0])
	draw_polyline(wing_ring, body.darkened(0.38), 1.4, true)
	draw_line(Vector2(-7, 2), Vector2(-3, 6), body.darkened(0.3), 1.0, true)
	draw_line(Vector2(-3, 1), Vector2(1, 4), body.darkened(0.3), 1.0, true)
	# A white collar and a red tie on the chest.
	_outlined(PackedVector2Array([Vector2(5, -4), Vector2(9, -2.5), Vector2(13, -4), Vector2(9, 0)]), Color.WHITE)
	_outlined(PackedVector2Array([Vector2(8, -1), Vector2(10, -1), Vector2(10.8, 5), Vector2(9, 7.5), Vector2(7.4, 5)]), red)
	# Beak: a rounded upper half over a smaller lower one.
	_outlined(FighterArt.rounded(PackedVector2Array([Vector2(11.5, -14.5), Vector2(22, -12.5), Vector2(21, -8.8), Vector2(11.5, -9.5)]), 2), beak.lightened(0.12))
	_outlined(FighterArt.rounded(PackedVector2Array([Vector2(11.5, -9), Vector2(19.5, -8.2), Vector2(17.5, -5.2), Vector2(11.5, -6)]), 2), beak.darkened(0.12))
	# Eye with a shine.
	draw_circle(Vector2(7.5, -13.5), 3.6, INK, true, -1, true)
	draw_circle(Vector2(7.5, -13.5), 2.9, Color.WHITE, true, -1, true)
	draw_circle(Vector2(8.3, -13.4), 1.7, INK, true, -1, true)
	draw_circle(Vector2(8.8, -14.2), 0.6, Color.WHITE, true, -1, true)
	# The red cap: a rounded crown, a curved brim, a white button on top.
	_outlined(FighterArt.rounded(PackedVector2Array([Vector2(-1, -17), Vector2(0, -23), Vector2(6, -26), Vector2(12, -23), Vector2(13, -17)]), 2), red)
	_gloss(Vector2(4, -22.5), Vector2(2.5, 1.2), -0.3)
	_outlined(FighterArt.rounded(PackedVector2Array([Vector2(10, -19), Vector2(20, -18.5), Vector2(21, -16.5), Vector2(11, -16)]), 2), red.darkened(0.18))
	draw_circle(Vector2(6, -26), 1.8, INK, true, -1, true)
	draw_circle(Vector2(6, -26), 1.1, Color.WHITE, true, -1, true)


## A soft white highlight, `radii` px, tilted by `angle`.
func _gloss(at: Vector2, radii: Vector2, angle: float) -> void:
	var points := PackedVector2Array()
	for i in 12:
		var a := TAU * float(i) / 12.0
		points.append(at + Vector2(cos(a) * radii.x, sin(a) * radii.y).rotated(angle))
	draw_colored_polygon(points, Color(1, 1, 1, 0.5))


func _outlined(points: PackedVector2Array, fill: Color) -> void:
	draw_colored_polygon(points, fill)
	var ring := points.duplicate()
	ring.append(points[0])
	draw_polyline(ring, INK, 2.0, true)

