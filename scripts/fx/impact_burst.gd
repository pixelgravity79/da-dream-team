class_name ImpactBurst
extends Node2D
## Short cartoon burst of flat chunks and a ring. Spawned when a shot hits.

var color: Color = Color.WHITE
var duration: float = 0.42

var _age: float = 0.0
var _intensity: float = 1.0
var _positions: PackedVector2Array = PackedVector2Array()
var _velocities: PackedVector2Array = PackedVector2Array()
var _rotations: PackedFloat32Array = PackedFloat32Array()
var _spins: PackedFloat32Array = PackedFloat32Array()
var _sizes: PackedFloat32Array = PackedFloat32Array()
var _colors: Array[Color] = []


func launch(burst_color: Color, normal: Vector2, intensity: float) -> void:
	color = burst_color
	_intensity = maxf(intensity, 0.4)
	duration = clampf(0.34 + 0.08 * _intensity, 0.34, 0.55)
	if normal.is_zero_approx():
		normal = Vector2.UP
	var base := normal.angle()
	var count := PotatoMode.pieces(clampi(int(round(11.0 * _intensity)), 8, 22), 3)
	for i in count:
		var angle := base + randf_range(-2.4, 2.4)
		var speed := randf_range(80.0, 280.0) * _intensity
		_positions.append(Vector2.ZERO)
		_velocities.append(Vector2.from_angle(angle) * speed)
		_rotations.append(randf() * TAU)
		_spins.append(randf_range(-9.0, 9.0))
		_sizes.append(randf_range(4.0, 9.0))
		_colors.append(Color.WHITE if i % 3 == 0 else burst_color)
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	for i in _positions.size():
		var velocity := _velocities[i] + Vector2(0, 720.0) * delta
		_velocities[i] = velocity
		_positions[i] = _positions[i] + velocity * delta
		_rotations[i] = _rotations[i] + _spins[i] * delta
	queue_redraw()
	if _age >= duration:
		queue_free()


func _draw() -> void:
	var alpha := 1.0 - clampf(_age / duration, 0.0, 1.0)
	var life := clampf(_age / duration, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - life, 2.0)
	draw_circle(Vector2.ZERO, lerpf(3.0, 12.0, minf(_age / 0.08, 1.0)), Color(1, 1, 1, alpha * 0.9))
	draw_arc(Vector2.ZERO, maxf(lerpf(6.0, 52.0 * _intensity, eased), 1.0), 0.0, TAU, 28, Color(color, alpha * 0.9), 3.0, true)
	for i in _positions.size():
		var half := _sizes[i] * lerpf(1.0, 0.25, life)
		var xf := Transform2D(_rotations[i], _positions[i])
		var poly := PackedVector2Array([
			xf * Vector2(-half, -half),
			xf * Vector2(half, -half * 0.55),
			xf * Vector2(half * 0.65, half),
			xf * Vector2(-half * 0.75, half * 0.45),
		])
		var chunk := _colors[i]
		chunk.a = alpha
		Smooth.fill(self, poly, chunk)
