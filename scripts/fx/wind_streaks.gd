class_name WindStreaks
extends Node2D
## Light streaks blowing across the screen with the wind: none in calm air, more and
## faster the stronger it blows. Screen space (lives on a CanvasLayer); purely visual.

@export var wind_system: WindSystem
## Streaks at the strongest wind level.
const MAX_STREAKS := 28
## Screen speed (px/s) per px/s^2 of wind acceleration.
const SPEED_PER_WIND := 4.0

var _rng := RandomNumberGenerator.new()
## Per streak: x, y, length, speed factor.
var _streaks: Array[Vector4] = []


func _ready() -> void:
	_rng.randomize()
	for i in MAX_STREAKS:
		_streaks.append(Vector4(_rng.randf(), _rng.randf_range(0.05, 0.8), _rng.randf_range(50.0, 120.0), _rng.randf_range(0.7, 1.3)))


func _process(delta: float) -> void:
	if wind_system == null:
		return
	var size := get_viewport_rect().size
	var speed := wind_system.strength * SPEED_PER_WIND
	for i in _streaks.size():
		var s := _streaks[i]
		s.x = fposmod(s.x + speed * s.w * delta / maxf(size.x, 1.0), 1.0)
		_streaks[i] = s
	queue_redraw()


func _draw() -> void:
	if wind_system == null or wind_system.level == 0:
		return
	var size := get_viewport_rect().size
	var count := PotatoMode.pieces(int(ceil(MAX_STREAKS * absf(float(wind_system.level)) / float(wind_system.levels))))
	var direction := signf(wind_system.strength)
	for i in mini(count, _streaks.size()):
		var s := _streaks[i]
		var head := Vector2(s.x * (size.x + 140.0) - 70.0, s.y * size.y)
		var tail := head - Vector2(direction * s.z, 0.0)
		draw_line(head, tail, Color(1, 1, 1, 0.62), 3.5, true)
		draw_line(head, head.lerp(tail, 0.35), Color(1, 1, 1, 0.85), 3.5, true)
