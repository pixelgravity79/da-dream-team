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
