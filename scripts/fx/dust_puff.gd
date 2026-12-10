class_name DustPuff
extends Node2D
## Soft dust clouds kicked up where a throw lands on the ground.

const DURATION := 0.65
const DUST := Color(0.86, 0.74, 0.58)

var _age := 0.0
var _rng := RandomNumberGenerator.new()
## Per puff: start offset, drift velocity, radius.
var _puffs: Array[Dictionary] = []


func launch(normal: Vector2, intensity: float = 1.0) -> void:
	_rng.randomize()
	if normal.is_zero_approx():
		normal = Vector2.UP
	var along := normal.orthogonal()
	for i in PotatoMode.pieces(7, 3):
		var side := _rng.randf_range(-1.0, 1.0)
		_puffs.append({
			"offset": along * side * 10.0,
			"velocity": (along * side * 70.0 + normal * _rng.randf_range(20.0, 60.0)) * intensity,
			"radius": _rng.randf_range(7.0, 13.0) * intensity,
		})


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := _age / DURATION
	var eased := 1.0 - pow(1.0 - t, 2.0)
	for puff in _puffs:
		var at: Vector2 = puff["offset"] + puff["velocity"] * eased * 0.6
		var radius: float = puff["radius"] * lerpf(0.6, 1.5, eased)
		draw_circle(at, radius, Color(DUST, 0.7 * (1.0 - t)), true, -1, true)
