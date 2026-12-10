class_name BloodSplatter
extends Node2D
## Cartoon blood droplets thrown out from a hit, falling and fading. Only spawned while
## GameSettings.blood_enabled() (players can turn it off on the select screen).
##
## Smooth by design: a soft splash puff at the hit, droplets that grow in rather than pop,
## stretch into teardrops along their flight (longer when fast, rounder as they slow), arc
## with a little air drag, and shrink as they fade. The whole splatter fades as one (node
## alpha), so overlapping drops never turn muddy, and every edge is crisp (Smooth).

const DURATION := 0.85
const GRAVITY := 900.0
const DRAG := 1.6
const GROW_TIME := 0.06
const PUFF_TIME := 0.18
const BLOOD := Color(0.78, 0.06, 0.08)
const DARK := Color(0.45, 0.02, 0.04)
const SHINE := Color(1.0, 0.6, 0.6, 0.6)

var _age := 0.0
var _rng := RandomNumberGenerator.new()
var _drops: Array[Dictionary] = []
var _puff := 0.0


## `direction`: which way the blow was travelling; `amount`: number of droplets.
func launch(direction: Vector2, amount: int) -> void:
	_rng.randomize()
	var base := direction.angle() if direction.length() > 0.01 else -PI * 0.5
	_puff = 1.0 if amount > 0 else 0.0
	amount = PotatoMode.pieces(amount, 0) if amount > 0 else 0
	for i in amount:
		var angle := base + _rng.randf_range(-0.9, 0.9)
		_drops.append({
			"position": Vector2.ZERO,
			"velocity": Vector2.from_angle(angle) * _rng.randf_range(120.0, 360.0) + Vector2(0, -_rng.randf_range(40.0, 160.0)),
			"radius": _rng.randf_range(2.0, 5.0),
			# A small stagger, so they leave the wound as a spray, not all on one frame.
			"delay": _rng.randf_range(0.0, 0.04),
		})


func drop_count() -> int:
	return _drops.size()


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return
	var drag := exp(-DRAG * delta)
	for drop in _drops:
		if _age < float(drop["delay"]):
			continue
		var velocity: Vector2 = drop["velocity"]
		velocity = velocity * drag + Vector2(0, GRAVITY * delta)
		drop["velocity"] = velocity
		drop["position"] += velocity * delta
	# The whole splatter fades as one, so overlapping drops stay clean.
	modulate.a = 1.0 - smoothstep(0.6, 1.0, _age / DURATION)
	queue_redraw()


func _draw() -> void:
	# A soft puff where the blow landed, opening and fading in a blink.
	var puff_t := _age / PUFF_TIME
	if _puff > 0.0 and puff_t < 1.0:
		var ease_out := 1.0 - pow(1.0 - puff_t, 3.0)
		draw_circle(Vector2.ZERO, lerpf(3.0, 15.0, ease_out), Color(BLOOD, 0.35 * (1.0 - puff_t)), true, -1, true)
	var life := _age / DURATION
	for drop in _drops:
		var since: float = _age - float(drop["delay"])
		if since < 0.0:
			continue
		# Grows in, then shrinks a little as it fades.
		var grow := smoothstep(0.0, GROW_TIME, since) * lerpf(1.0, 0.55, smoothstep(0.5, 1.0, life))
		var radius: float = float(drop["radius"]) * grow
		if radius < 0.3:
			continue
		var at: Vector2 = drop["position"]
		var velocity: Vector2 = drop["velocity"]
		var shape := _teardrop(at, velocity, radius)
		Smooth.fill(self, _grown(shape, 0.9), DARK)
		Smooth.fill(self, shape, BLOOD)
		if radius > 2.2:
			Smooth.circle(self, at + velocity.normalized() * radius * 0.25 + Vector2(-radius * 0.3, -radius * 0.35), radius * 0.2, SHINE)


## A drop stretched along its flight: round at the front, tapering to a tail behind.
## Faster drops have longer tails; slow ones are nearly round.
static func _teardrop(at: Vector2, velocity: Vector2, radius: float) -> PackedVector2Array:
	var speed := velocity.length()
	var heading := velocity / speed if speed > 1.0 else Vector2.DOWN
	var tail := radius * (1.0 + clampf(speed / 260.0, 0.0, 1.8) * 1.6)
	var points := PackedVector2Array()
	var side := heading.orthogonal()
	for i in 11:
		var a := PI * float(i) / 10.0
		# Front half-circle, from one side round the nose to the other.
		points.append(at + (side * cos(a) + heading * sin(a)) * radius)
	points.append(at - heading * tail)
	return points


## `shape` pushed outward by `by` (for the darker rim under each drop).
static func _grown(shape: PackedVector2Array, by: float) -> PackedVector2Array:
	var grown := Geometry2D.offset_polygon(shape, by, Geometry2D.JOIN_ROUND)
	for piece in grown:
		if not Geometry2D.is_polygon_clockwise(piece):
			return piece
	return shape
