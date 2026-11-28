class_name DashBoostSpecial
extends WeaponSpecial
## Chef Bruno, Spinning Pizza Cutter: tap to rocket straight along the current heading.
## Speed is multiplied by special_power (with a floor). Gravity and wind are
## suspended for DASH_DURATION, so the dash really is a straight line, then
## normal ballistic flight resumes.

const DASH_DURATION: float = 0.45
const MIN_DASH_SPEED: float = 900.0


static func get_dash_speed(current_speed: float, dash_power: float) -> float:
	return maxf(current_speed * dash_power, MIN_DASH_SPEED)


func get_special_type() -> int:
	return WeaponData.SpecialType.DASH_BOOST


func get_display_name() -> String:
	return "Dash Boost"


func _on_activate(projectile: Projectile) -> void:
	var direction: Vector2 = projectile.velocity.normalized()
	if direction.is_zero_approx():
		direction = Vector2.RIGHT
	projectile.velocity = direction * get_dash_speed(projectile.velocity.length(), power)
	projectile.gravity_suspend_time = DASH_DURATION
