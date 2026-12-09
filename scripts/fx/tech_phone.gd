class_name TechPhone
extends Node2D
## The Tech Visitor's phone, drawn in the game's cartoon style: a deep-red phone with a
## big square camera bump (three lenses and a flash). Centred on the origin, upright.

const BODY := Color(0.42, 0.13, 0.2)
const EDGE := Color(0.58, 0.24, 0.31)
const BUMP := Color(0.5, 0.18, 0.25)
const LENS := Color(0.08, 0.07, 0.1)
const INK := Color(0.1, 0.09, 0.14)
const SIZE := Vector2(17, 32)


static func rounded_rect(rect: Rect2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var corners := [
		[rect.position + Vector2(rect.size.x - radius, radius), -PI * 0.5],
		[rect.end - Vector2(radius, radius), 0.0],
		[rect.position + Vector2(radius, rect.size.y - radius), PI * 0.5],
		[rect.position + Vector2(radius, radius), PI],
	]
	for corner: Array in corners:
		for k in 5:
			var angle: float = corner[1] + PI * 0.5 * k / 4.0
			points.append(corner[0] + Vector2(cos(angle), sin(angle)) * radius)
	return points


func _draw() -> void:
	Smooth.begin(self)
	var body := Rect2(-SIZE * 0.5, SIZE)
	Smooth.fill(self, rounded_rect(body.grow(1.6), 5.6), INK)
	Smooth.fill(self, rounded_rect(body, 4.2), EDGE)
	Smooth.fill(self, rounded_rect(body.grow(-1.4), 3.4), BODY)
	# The camera bump, top left.
	var bump := Rect2(body.position + Vector2(1.8, 1.8), Vector2(10.5, 10.5))
	Smooth.fill(self, rounded_rect(bump.grow(0.8), 3.2), INK)
	Smooth.fill(self, rounded_rect(bump, 2.6), BUMP)
	for lens: Vector2 in [Vector2(2.8, 2.8), Vector2(2.8, 7.8), Vector2(7.2, 5.3)]:
		var centre := bump.position + lens
		Smooth.circle(self, centre, 2.3, EDGE)
		Smooth.circle(self, centre, 1.6, LENS)
		Smooth.circle(self, centre + Vector2(-0.5, -0.5), 0.5, Color(1, 1, 1, 0.6))
	Smooth.circle(self, bump.position + Vector2(8.6, 1.9), 0.9, Color(0.95, 0.93, 0.85))
	# A soft shine down one side.
	Smooth.fill(self, PackedVector2Array([body.position + Vector2(2.5, 14), body.position + Vector2(4, 14), body.position + Vector2(4, 28), body.position + Vector2(2.5, 28)]), Color(1, 1, 1, 0.12))
	Smooth.end(self)
