class_name AimSolution
extends RefCounted
## A planned shot from AimSolver / AIController.
## Angle uses Godot's convention (0 = right, negative = upward); power is 0..1.

## A velocity was produced.
var valid: bool = false
## The aim point can actually be reached at <= 100% power.
var reachable: bool = false
## No terrain blocks the predicted path (only meaningful with an obstacle check).
var clear_path: bool = true
var origin: Vector2 = Vector2.ZERO
## Point the un-modified ballistic arc passes through (a target zone or a special's waypoint).
var aim_point: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var angle: float = 0.0
var power: float = 0.0
## Seconds from launch to aim_point.
var flight_time: float = 0.0
## Seconds after launch to trigger the weapon special; < 0 = don't.
var tap_time: float = -1.0
## Angle/power before AIProfile error was applied.
var ideal_angle: float = 0.0
var ideal_power: float = 0.0
var target: Fighter
var zone: String = ""
var strategy: StringName = &"direct"


func has_special_tap() -> bool:
	return tap_time >= 0.0


func _to_string() -> String:
	return "AimSolution(%s angle=%.1fdeg power=%.2f t=%.2fs tap=%.2fs reachable=%s clear=%s)" % [
		strategy, rad_to_deg(angle), power, flight_time, tap_time, reachable, clear_path
	]
