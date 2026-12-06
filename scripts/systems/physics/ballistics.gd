class_name Ballistics
extends RefCounted
## Shared, deterministic 2D ballistic math for Beanie Masters.
##
## Every system that moves or predicts a projectile (Projectile, AimSolver, the
## trajectory preview) goes through these helpers, so live flight, preview and AI
## agree exactly. Acceleration is constant within a flight segment (gravity +
## horizontal wind), which makes the closed-form step below exact for any dt.
##
## Conventions: pixels, seconds, +Y is down. Angles follow Godot (0 = right,
## negative = upward). Power is 0..1 of the weapon's maximum launch speed.

## Launch speed (px/s) at 100% power, before WeaponData.launch_speed_multiplier.
const MAX_LAUNCH_SPEED: float = 1400.0
## Used when the project has no "physics/2d/default_gravity" setting.
const DEFAULT_GRAVITY: float = 980.0
## Lowest power a shot can be fired with.
const MIN_POWER: float = 0.05


static func get_base_gravity() -> float:
	return float(ProjectSettings.get_setting("physics/2d/default_gravity", DEFAULT_GRAVITY))


static func get_max_launch_speed(weapon: WeaponData) -> float:
	if weapon == null:
		return MAX_LAUNCH_SPEED
	return MAX_LAUNCH_SPEED * weapon.launch_speed_multiplier


## Constant acceleration for a projectile: wind (px/s^2, +X = right) plus scaled gravity.
static func get_acceleration(gravity_scale: float, wind: float) -> Vector2:
	return Vector2(wind, get_base_gravity() * gravity_scale)


static func get_weapon_acceleration(weapon: WeaponData, wind: float) -> Vector2:
	var gravity_scale: float = 1.0
	if weapon != null:
		gravity_scale = weapon.gravity_scale
	return get_acceleration(gravity_scale, wind)


## Converts an (angle, power) aim into a launch velocity for the given weapon.
static func launch_velocity(angle: float, power: float, weapon: WeaponData) -> Vector2:
	return Vector2.from_angle(angle) * clampf(power, 0.0, 1.0) * get_max_launch_speed(weapon)


static func velocity_to_power(velocity: Vector2, weapon: WeaponData) -> float:
	return velocity.length() / get_max_launch_speed(weapon)


static func position_at(origin: Vector2, velocity: Vector2, acceleration: Vector2, time: float) -> Vector2:
	return origin + velocity * time + acceleration * (0.5 * time * time)


static func velocity_at(velocity: Vector2, acceleration: Vector2, time: float) -> Vector2:
	return velocity + acceleration * time


## Time at which the vertical velocity reaches zero (apex), or -1 if the shot never rises.
static func get_apex_time(velocity: Vector2, acceleration: Vector2) -> float:
	if acceleration.y <= 0.0 or velocity.y >= 0.0:
		return -1.0
	return -velocity.y / acceleration.y


## Evenly spaced points along a flight (no collision), e.g. for a trajectory preview.
static func sample_path(origin: Vector2, velocity: Vector2, acceleration: Vector2, duration: float, step: float = 1.0 / 30.0) -> PackedVector2Array:
	var points := PackedVector2Array()
	if step <= 0.0 or duration <= 0.0:
		return points
	var time: float = 0.0
	while time < duration:
		points.append(position_at(origin, velocity, acceleration, time))
		time += step
	points.append(position_at(origin, velocity, acceleration, duration))
	return points


## Like sample_path, but stops at the first segment that hits something in the physics world.
## Areas (fighter hitboxes) and bodies (terrain) both stop the preview.
static func sample_path_until_blocked(space: PhysicsDirectSpaceState2D, origin: Vector2, velocity: Vector2, acceleration: Vector2, max_duration: float, step: float = 1.0 / 30.0, exclude: Array[RID] = [], collision_mask: int = 1) -> PackedVector2Array:
	var points := PackedVector2Array()
	if space == null or step <= 0.0:
		return points
	points.append(origin)
	var previous: Vector2 = origin
	var time: float = step
	while time <= max_duration:
		var point: Vector2 = position_at(origin, velocity, acceleration, time)
		var query := PhysicsRayQueryParameters2D.create(previous, point, collision_mask, exclude)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		var result: Dictionary = space.intersect_ray(query)
		if not result.is_empty():
			points.append(result.get("position", point))
			return points
		points.append(point)
		previous = point
		time += step
	return points
