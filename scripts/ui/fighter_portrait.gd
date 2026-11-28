class_name FighterPortrait
extends Control
## Flat vector portrait using the same polygons as fighter.tscn.

var character: CharacterData

var _legs: PackedVector2Array
var _torso: PackedVector2Array
var _accent: PackedVector2Array
var _head: PackedVector2Array


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legs = PackedVector2Array([
		Vector2(-14, -36), Vector2(14, -36), Vector2(18, 0), Vector2(4, 0),
		Vector2(0, -18), Vector2(-4, 0), Vector2(-18, 0),
	])
	_torso = PackedVector2Array([
		Vector2(-18, -88), Vector2(18, -88), Vector2(16, -34), Vector2(-16, -34),
	])
	_accent = PackedVector2Array([
		Vector2(-18, -74), Vector2(18, -74), Vector2(18, -62), Vector2(-18, -62),
	])
	_head = PackedVector2Array([
		Vector2(-16, -124), Vector2(16, -124), Vector2(20, -108),
		Vector2(16, -90), Vector2(-16, -90), Vector2(-20, -108),
	])


func _draw() -> void:
	if character == null or size.x < 4.0 or size.y < 4.0:
		return
	var fit: float = minf(size.x / 70.0, size.y / 148.0)
	var origin := Vector2(size.x * 0.5, size.y - 6.0)
	draw_set_transform(origin + Vector2(0, 2), 0.0, Vector2(16.0 * fit, 5.5 * fit))
	draw_circle(Vector2.ZERO, 1.0, Color(0.05, 0.08, 0.12, 0.18))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var shadow := Color(0.08, 0.1, 0.14, 0.28)
	_poly(_legs, origin + Vector2(2.0, 3.0), fit, shadow)
	_poly(_torso, origin + Vector2(2.0, 3.0), fit, shadow)
	_poly(_head, origin + Vector2(2.0, 3.0), fit, shadow)
	_poly(_legs, origin, fit, Color(0.16, 0.18, 0.22))
	_poly(_torso, origin, fit, character.body_color)
	_poly(_accent, origin, fit, character.accent_color)
	_poly(_head, origin, fit, character.head_color)
	if character.weapon != null:
		var hand := origin + Vector2(30, -78) * fit
		var gem: Color = character.weapon.primary_color
		var gem_size: float = 7.0 * fit
		draw_colored_polygon(PackedVector2Array([
			hand + Vector2(0, -gem_size),
			hand + Vector2(gem_size, 0),
			hand + Vector2(0, gem_size),
			hand + Vector2(-gem_size, 0),
		]), gem)


func _poly(points: PackedVector2Array, origin: Vector2, fit: float, color: Color) -> void:
	var transformed := PackedVector2Array()
	for point in points:
		transformed.append(origin + point * fit)
	draw_colored_polygon(transformed, color)
