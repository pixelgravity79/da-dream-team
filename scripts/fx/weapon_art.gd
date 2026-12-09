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
	# One batched draw (see Smooth.begin).
	Smooth.begin(self)
	_draw_weapon()
	Smooth.end(self)


func _draw_weapon() -> void:
	var body := primary_color
	var trim := accent_color
	match weapon.special_type:
		WeaponData.SpecialType.DASH_BOOST:
			# A little rocket ball: a striped exhaust trail, a shaded ball with a window.
			Smooth.stroke(self, PackedVector2Array([Vector2(-17, 8), Vector2(3, -2)]), INK, 8)
			Smooth.stroke(self, PackedVector2Array([Vector2(-17, 8), Vector2(3, -2)]), trim, 5)
			Smooth.stroke(self, PackedVector2Array([Vector2(-14, 6.5), Vector2(-4, 1.5)]), trim.lightened(0.4), 1.6)
			Smooth.circle(self, Vector2(5, -2), 12, INK)
			Smooth.circle(self, Vector2(5, -2), 10, body)
			Smooth.circle(self, Vector2(6.5, 0), 8, body.darkened(0.12))
			Smooth.circle(self, Vector2(4.5, -3), 7.5, body)
			Smooth.arc(self, Vector2(5, -2), 7, PI, 1.65 * PI, Color.WHITE, 2)
			Smooth.circle(self, Vector2(5, -2), 3.4, INK)
			Smooth.circle(self, Vector2(5, -2), 2.2, trim.lightened(0.3))
			Smooth.circle(self, Vector2(4.2, -2.8), 0.8, Color.WHITE)
		WeaponData.SpecialType.TRIPLE_SPLIT:
			_draw_orb(body, trim)
		WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
			_draw_snowflake(body, trim)
		WeaponData.SpecialType.VERTICAL_DROP:
			_draw_beanie(body, trim)
		WeaponData.SpecialType.HAT_TRICK:
			_draw_duck(body, trim)
		WeaponData.SpecialType.BONE_RAIN:
			_draw_bone(body, trim)


## Six-armed snowflake (Beanie Expert). Ink pass first so arms never overlap outlines,
## then crystal details: bright veins, diamond tips, an inner hexagon and a sparkle.
func _draw_snowflake(body: Color, trim: Color) -> void:
	var strokes: Array[PackedVector2Array] = []
	for i in 6:
		var dir := Vector2.from_angle(TAU * i / 6.0)
		var side := dir.orthogonal()
		var fork := dir * 10.0
		strokes.append(PackedVector2Array([Vector2.ZERO, dir * 19.0]))
		strokes.append(PackedVector2Array([fork + side * 6.5 + dir * 4.5, fork, fork - side * 6.5 + dir * 4.5]))
	for stroke in strokes:
		Smooth.stroke(self, stroke, INK, 5.0)
	for stroke in strokes:
		Smooth.stroke(self, stroke, body, 2.6)
	# Crystal detail: a bright line down each arm, a tiny diamond at each tip, an inner
	# hexagon and a sparkle.
	for i in 6:
		var dir := Vector2.from_angle(TAU * i / 6.0)
		Smooth.stroke(self, PackedVector2Array([dir * 6.0, dir * 17.0]), Color(1, 1, 1, 0.75), 0.9)
		var tip := dir * 19.5
		var side := dir.orthogonal()
		Smooth.fill(self, PackedVector2Array([tip - dir * 2.2, tip + side * 1.4, tip + dir * 1.6, tip - side * 1.4]), body.lightened(0.35))
	var hexagon := PackedVector2Array()
	for i in 6:
		hexagon.append(Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * 7.0)
	hexagon.append(hexagon[0])
	Smooth.stroke(self, hexagon, INK, 3.2)
	Smooth.stroke(self, hexagon, body.lightened(0.2), 1.4)
	Smooth.circle(self, Vector2.ZERO, 5.0, INK)
	Smooth.circle(self, Vector2.ZERO, 3.4, trim)
	Smooth.circle(self, Vector2(-1.1, -1.1), 1.1, Color(1, 1, 1, 0.9))


## Electric orb (Electric Master): a soft glow, a crackling ring, a shaded core and a
## white lightning bolt, with little sparks around it.
func _draw_orb(body: Color, trim: Color) -> void:
	for k in 4:
		Smooth.circle(self, Vector2.ZERO, 19.0 - k * 2.0, Color(trim, 0.08 + k * 0.04))
	Smooth.circle(self, Vector2.ZERO, 12.5, INK)
	Smooth.circle(self, Vector2.ZERO, 11, trim)
	Smooth.circle(self, Vector2.ZERO, 8.6, body)
	Smooth.circle(self, Vector2(1.2, 1.4), 7.2, body.darkened(0.15))
	Smooth.circle(self, Vector2(-0.6, -0.8), 6.4, body)
	Smooth.arc(self, Vector2.ZERO, 6.8, PI * 1.1, PI * 1.55, Color(1, 1, 1, 0.6), 1.6)
	var bolt := PackedVector2Array([Vector2(4, -10), Vector2(-6, 1), Vector2(-1, 1), Vector2(-4, 10), Vector2(7, -2), Vector2(2, -2)])
	Smooth.fill(self, bolt, Color.WHITE)
	var ring := bolt.duplicate()
	ring.append(bolt[0])
	Smooth.stroke(self, ring, trim.darkened(0.2), 1.0)
	# Sparks crackling off the rim.
	for i in 5:
		var dir := Vector2.from_angle(TAU * i / 5.0 + 0.4)
		var from := dir * 13.0
		Smooth.stroke(self, PackedVector2Array([from, from + dir * 3.0 + dir.orthogonal() * 1.8, from + dir * 5.5]), trim.lightened(0.35), 1.2)


## Knit beanie with a ribbed cuff and a fluffy pom-pom (Beanie Master): rows of knit
## stitches on a shaded dome.
func _draw_beanie(body: Color, trim: Color) -> void:
	# Tall rounded dome sitting on the cuff, centred near the origin so it spins evenly.
	var dome := PackedVector2Array()
	for i in 33:
		var t := PI + PI * float(i) / 32.0
		dome.append(Vector2(cos(t) * 12.5, 5.0 + sin(t) * 20.0))
	Smooth.fill(self, dome, body)
	# Shading: darker on the right, a soft highlight on the left.
	for piece in Geometry2D.intersect_polygons(dome, PackedVector2Array([Vector2(5, -30), Vector2(20, -30), Vector2(20, 10), Vector2(5, 10)])):
		Smooth.fill_flat(self, piece, Color(body.darkened(0.15), 0.85))
	Smooth.arc(self, Vector2(-1, 5), 8.5, PI * 1.18, PI * 1.42, Color(1, 1, 1, 0.35), 2.2)
	# Knit stitches: little V's in rows up the dome.
	var stitch := body.darkened(0.22)
	for row in 3:
		var y := 0.5 - row * 5.5
		var half := 12.5 * sqrt(maxf(0.0, 1.0 - pow((y - 5.0) / 20.0, 2.0))) - 2.5
		var x := -half
		while x <= half:
			Smooth.stroke(self, PackedVector2Array([Vector2(x - 1.3, y - 1.4), Vector2(x, y), Vector2(x + 1.3, y - 1.4)]), stitch, 0.9)
			x += 3.4
	var outline := dome.duplicate()
	outline.append(dome[0])
	Smooth.stroke(self, outline, INK, 2.4)
	Smooth.stroke(self, PackedVector2Array([Vector2(-11, -3), Vector2(11, -3)]), trim, 3.5)
	Smooth.stroke(self, PackedVector2Array([Vector2(-10.5, -4.2), Vector2(10.5, -4.2)]), trim.lightened(0.3), 1.0)
	var cuff := FighterArt.rounded(PackedVector2Array([Vector2(-14, 3), Vector2(14, 3), Vector2(13.5, 12), Vector2(-13.5, 12)]), 1)
	Smooth.fill(self, cuff, trim)
	Smooth.stroke(self, PackedVector2Array([Vector2(-13, 10.5), Vector2(13, 10.5)]), trim.darkened(0.15), 2.0)
	for x in [-10.5, -7, -3.5, 0, 3.5, 7, 10.5]:
		Smooth.stroke(self, PackedVector2Array([Vector2(x, 4.8), Vector2(x, 10.6)]), body.darkened(0.15), 1.4)
		Smooth.stroke(self, PackedVector2Array([Vector2(x + 1.2, 4.8), Vector2(x + 1.2, 10.6)]), trim.lightened(0.25), 0.8)
	cuff.append(cuff[0])
	Smooth.stroke(self, cuff, INK, 2.4)
	# Fluffy pom-pom: a ring of puffs with a highlight.
	Smooth.circle(self, Vector2(0, -16), 5.6, INK)
	for k in 7:
		var puff := Vector2(0, -16) + Vector2.from_angle(TAU * k / 7.0) * 3.0
		Smooth.circle(self, puff, 2.6, Color(0.96, 0.96, 0.96))
	Smooth.circle(self, Vector2(0, -16), 3.6, Color.WHITE)
	Smooth.circle(self, Vector2(-1.3, -17.5), 1.3, Color(1, 1, 1, 0.9))
	Smooth.arc(self, Vector2(0, -16), 4.2, PI * 0.1, PI * 0.8, Color(0.75, 0.78, 0.85), 1.0)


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
	Smooth.fill(self, rim, INK)
	Smooth.fill(self, shape, body)
	# Shading: a deeper yellow underneath, a soft gloss on the back and head.
	for piece in Geometry2D.intersect_polygons(shape, PackedVector2Array([Vector2(-30, 5), Vector2(30, 5), Vector2(30, 30), Vector2(-30, 30)])):
		Smooth.fill(self, piece, body.darkened(0.12))
	_gloss(Vector2(-8, 0), Vector2(5, 2.2), -0.35)
	_gloss(Vector2(3, -16), Vector2(3.2, 1.8), -0.5)
	# The wing.
	# The wing: swept back, with feathery tips.
	var wing := FighterArt.rounded(PackedVector2Array([
		Vector2(-12, 0), Vector2(0, -2), Vector2(5, 2), Vector2(2, 6), Vector2(-1, 5),
		Vector2(-3, 9), Vector2(-7, 7), Vector2(-9, 9), Vector2(-12, 5),
	]), 1)
	Smooth.fill(self, wing, body.darkened(0.08))
	var wing_ring := wing.duplicate()
	wing_ring.append(wing[0])
	Smooth.stroke(self, wing_ring, body.darkened(0.38), 1.4)
	Smooth.stroke(self, PackedVector2Array([Vector2(-7, 2), Vector2(-3, 6)]), body.darkened(0.3), 1.0)
	Smooth.stroke(self, PackedVector2Array([Vector2(-3, 1), Vector2(1, 4)]), body.darkened(0.3), 1.0)
	# A white collar and a red tie on the chest.
	_outlined(PackedVector2Array([Vector2(5, -4), Vector2(9, -2.5), Vector2(13, -4), Vector2(9, 0)]), Color.WHITE)
	_outlined(PackedVector2Array([Vector2(8, -1), Vector2(10, -1), Vector2(10.8, 5), Vector2(9, 7.5), Vector2(7.4, 5)]), red)
	# Beak: a rounded upper half over a smaller lower one.
	_outlined(FighterArt.rounded(PackedVector2Array([Vector2(11.5, -14.5), Vector2(22, -12.5), Vector2(21, -8.8), Vector2(11.5, -9.5)]), 2), beak.lightened(0.12))
	_outlined(FighterArt.rounded(PackedVector2Array([Vector2(11.5, -9), Vector2(19.5, -8.2), Vector2(17.5, -5.2), Vector2(11.5, -6)]), 2), beak.darkened(0.12))
	# Eye with a shine.
	Smooth.circle(self, Vector2(7.5, -13.5), 3.6, INK)
	Smooth.circle(self, Vector2(7.5, -13.5), 2.9, Color.WHITE)
	Smooth.circle(self, Vector2(8.3, -13.4), 1.7, INK)
	Smooth.circle(self, Vector2(8.8, -14.2), 0.6, Color.WHITE)
	# The red cap: a rounded crown, a curved brim, a white button on top.
	_outlined(FighterArt.rounded(PackedVector2Array([Vector2(-1, -17), Vector2(0, -23), Vector2(6, -26), Vector2(12, -23), Vector2(13, -17)]), 2), red)
	_gloss(Vector2(4, -22.5), Vector2(2.5, 1.2), -0.3)
	_outlined(FighterArt.rounded(PackedVector2Array([Vector2(10, -19), Vector2(20, -18.5), Vector2(21, -16.5), Vector2(11, -16)]), 2), red.darkened(0.18))
	Smooth.circle(self, Vector2(6, -26), 1.8, INK)
	Smooth.circle(self, Vector2(6, -26), 1.1, Color.WHITE)


## Top Dog's bone: a shaded shaft between two pairs of round knobs, with a shine.
func _draw_bone(body: Color, shade: Color) -> void:
	var knobs: Array[Vector2] = [Vector2(-15, -5), Vector2(-15, 5), Vector2(15, -5), Vector2(15, 5)]
	for knob in knobs:
		Smooth.circle(self, knob, 7.4, INK)
	Smooth.stroke(self, PackedVector2Array([Vector2(-14, 0), Vector2(14, 0)]), INK, 12.6)
	for knob in knobs:
		Smooth.circle(self, knob, 5.4, body)
	Smooth.stroke(self, PackedVector2Array([Vector2(-14, 0), Vector2(14, 0)]), body, 8.6)
	# Shading along the bottom, a shine along the top, and the knobs' shadows.
	Smooth.stroke(self, PackedVector2Array([Vector2(-12, 2.6), Vector2(12, 2.6)]), shade, 2.4)
	Smooth.circle(self, Vector2(-15, 6.2), 2.8, shade)
	Smooth.circle(self, Vector2(15, 6.2), 2.8, shade)
	Smooth.stroke(self, PackedVector2Array([Vector2(-9, -2.3), Vector2(8, -2.3)]), Color.WHITE, 1.6)
	Smooth.circle(self, Vector2(-16.5, -6.5), 1.6, Color.WHITE)
	Smooth.circle(self, Vector2(13.5, -6.5), 1.6, Color.WHITE)


## A soft white highlight, `radii` px, tilted by `angle`.
func _gloss(at: Vector2, radii: Vector2, angle: float) -> void:
	var points := PackedVector2Array()
	for i in 12:
		var a := TAU * float(i) / 12.0
		points.append(at + Vector2(cos(a) * radii.x, sin(a) * radii.y).rotated(angle))
	Smooth.fill(self, points, Color(1, 1, 1, 0.5))


func _outlined(points: PackedVector2Array, fill: Color) -> void:
	Smooth.fill(self, points, fill)
	var ring := points.duplicate()
	ring.append(points[0])
	Smooth.stroke(self, ring, INK, 2.0)

