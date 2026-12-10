class_name BossAura
extends Node2D
## A slowly pulsing fiery glow behind the boss, so the giant stands out against the dark
## volcano. Drawn behind the fighter (z_index -1), in the fighter's own space.

var _time := 0.0


func _ready() -> void:
	z_index = -1
	show_behind_parent = true


func _process(delta: float) -> void:
	# Potato Mode: no glow.
	visible = not PotatoMode.enabled()
	if not visible:
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_time * 2.2)
	var center := Vector2(0, -70)
	for k in 6:
		var radius := 96.0 - k * 13.0 + pulse * 6.0
		var alpha := (0.05 + k * 0.025) * (0.75 + 0.25 * pulse)
		Smooth.circle(self, center, radius, Color(1.0, 0.45 - k * 0.04, 0.12, alpha))
