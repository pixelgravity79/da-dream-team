class_name ShockwaveRing
extends Node2D
## Short-lived expanding ring drawn where a SHOCKWAVE_BOUNCE special detonates.
## Purely visual; damage is applied by ShockwaveBounceSpecial.

@export var max_radius: float = 150.0
@export var duration: float = 0.4
@export var color: Color = Color(1.0, 1.0, 1.0, 0.9)
@export var width: float = 6.0

var _elapsed: float = 0.0


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var progress: float = clampf(_elapsed / maxf(duration, 0.001), 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - progress, 3.0)
	var ring_color := Color(color, color.a * (1.0 - progress))
	draw_arc(Vector2.ZERO, maxf(max_radius * eased, 1.0), 0.0, TAU, 48, ring_color, maxf(width * (1.0 - 0.6 * progress), 1.0), true)
