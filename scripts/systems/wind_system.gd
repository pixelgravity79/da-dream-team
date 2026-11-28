class_name WindSystem
extends Node
## Current wind for the match, re-rolled by TurnManager at the start of each turn.
##
## Wind is a constant horizontal acceleration (px/s^2) applied to every projectile
## for the whole turn. Positive values blow toward +X (right). It is quantised to
## integer levels (-levels..levels) so the HUD can show players the exact value.

signal wind_changed(strength: float, level: int)

@export var enabled: bool = true
## Wind acceleration (px/s^2) at the maximum level.
@export_range(0.0, 600.0, 1.0) var max_strength: float = 160.0
## Discrete steps on each side of calm.
@export_range(1, 20, 1) var levels: int = 10
## Chance that a re-roll produces dead calm.
@export_range(0.0, 1.0, 0.01) var calm_chance: float = 0.1
## When > 0, each re-roll drifts at most this many levels from the previous wind
## instead of rolling a fresh random value.
@export_range(0, 20, 1) var max_level_shift: int = 0

var level: int = 0
var strength: float = 0.0


func reroll(rng: RandomNumberGenerator) -> void:
	if not enabled:
		set_level(0)
		return
	var next_level: int = 0
	if rng.randf() >= calm_chance:
		if max_level_shift > 0:
			next_level = level + rng.randi_range(-max_level_shift, max_level_shift)
		else:
			next_level = rng.randi_range(-levels, levels)
	set_level(next_level)


func set_level(value: int) -> void:
	level = clampi(value, -levels, levels)
	strength = max_strength * float(level) / float(levels)
	wind_changed.emit(strength, level)


func get_acceleration() -> Vector2:
	return Vector2(strength, 0.0)


## Wind as -1..1 of the maximum (handy for HUD arrows / particle drift).
func get_normalized() -> float:
	if max_strength <= 0.0:
		return 0.0
	return strength / max_strength
