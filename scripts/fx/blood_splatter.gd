class_name BloodSplatter
extends Node2D
## Cartoon blood droplets thrown out from a hit, falling and fading. Only spawned while
## GameSettings.blood_enabled() (players can turn it off on the select screen).

const DURATION := 0.85
const GRAVITY := 900.0
const BLOOD := Color(0.78, 0.06, 0.08)
const DARK := Color(0.45, 0.02, 0.04)

var _age := 0.0
var _rng := RandomNumberGenerator.new()
var _drops: Array[Dictionary] = []


## `direction`: which way the blow was travelling; `amount`: number of droplets.
func launch(direction: Vector2, amount: int) -> void:
	_rng.randomize()
	var base := direction.angle() if direction.length() > 0.01 else -PI * 0.5
	for i in amount:
		var angle := base + _rng.randf_range(-0.9, 0.9)
		_drops.append({
			"position": Vector2.ZERO,
			"velocity": Vector2.from_angle(angle) * _rng.randf_range(120.0, 360.0) + Vector2(0, -_rng.randf_range(40.0, 160.0)),
			"radius": _rng.randf_range(2.0, 5.0),
		})


func drop_count() -> int:
	return _drops.size()


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return
	for drop in _drops:
		drop["velocity"] += Vector2(0, GRAVITY * delta)
		drop["position"] += drop["velocity"] * delta
	queue_redraw()


func _draw() -> void:
	var fade := 1.0 - smoothstep(0.55, 1.0, _age / DURATION)
	for drop in _drops:
		var at: Vector2 = drop["position"]
		var radius: float = drop["radius"]
		draw_circle(at, radius + 1.0, Color(DARK, fade), true, -1, true)
		draw_circle(at, radius, Color(BLOOD, fade), true, -1, true)
