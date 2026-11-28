class_name AimSolver
extends RefCounted
## Closed-form ballistic aim solver for constant acceleration (gravity + wind).
##
## A shot that reaches displacement d after time t needs launch velocity
##     v(t) = d / t - a * t / 2
## so every t > 0 is an exact hit. Capping |v| at the weapon's max speed s
## bounds t to [t_fast, t_slow], the positive roots of
##     |a|^2/4 * t^4 - (d.a + s^2) * t^2 + |d|^2 = 0
## and the minimum-power shot sits at t* = sqrt(2|d| / |a|). The solver picks a
## flight time in that window from the arc preference, rejects candidates whose
## path is blocked by terrain, and converts the velocity back to (angle, power).

enum Arc { LOW, AUTO, HIGH }

## Longest lob considered, in seconds (keeps turns snappy).
var max_flight_time: float = 4.5
## Candidate flight times sampled across the window when looking for a clear path.
var sample_count: int = 14
## Step (s) used when walking a path for the obstacle check.
var path_check_step: float = 1.0 / 30.0
## LOW aims this far from the fastest shot toward the minimum-power shot (0..1).
var low_arc_blend: float = 0.35
## HIGH aims this far from the minimum-power shot toward the slowest lob (0..1).
var high_arc_blend: float = 0.55
## Optional terrain test: func(from: Vector2, to: Vector2) -> bool, true = blocked.
var obstacle_check: Callable = Callable()


static func get_velocity_for_time(displacement: Vector2, acceleration: Vector2, time: float) -> Vector2:
	return displacement / time - acceleration * (0.5 * time)


## Flight time of the lowest-speed shot through `displacement`; -1 without acceleration.
static func get_min_speed_time(displacement: Vector2, acceleration: Vector2) -> float:
	var accel_length: float = acceleration.length()
	if accel_length < 0.001:
		return -1.0
	return sqrt(2.0 * displacement.length() / accel_length)


## (t_fast, t_slow) flight-time window reachable at `speed`, or (-1, -1) if out of range.
static func get_flight_time_window(displacement: Vector2, acceleration: Vector2, speed: float) -> Vector2:
	var d2: float = displacement.length_squared()
	if d2 < 0.0001 or speed <= 0.0:
		return Vector2(-1.0, -1.0)
	var a2: float = acceleration.length_squared()
	if a2 < 0.000001:
		return Vector2(sqrt(d2) / speed, INF)
	var qa: float = 0.25 * a2
	var qb: float = displacement.dot(acceleration) + speed * speed
	var discriminant: float = qb * qb - 4.0 * qa * d2
	if discriminant < 0.0 or qb <= 0.0:
		return Vector2(-1.0, -1.0)
	var root: float = sqrt(discriminant)
	var u_slow: float = (qb + root) / (2.0 * qa)
	# Product of roots is d2 / qa; this form avoids cancellation for weak acceleration.
	var u_fast: float = 2.0 * d2 / (qb + root)
	return Vector2(sqrt(u_fast), sqrt(u_slow))


## Flight time for which the arc through `displacement` arrives travelling along
## `direction` (unit vector); -1 if no such arc exists. Used to line up dashes.
static func get_tangent_arrival_time(displacement: Vector2, acceleration: Vector2, direction: Vector2) -> float:
	# Arrival velocity is d/t + a*t/2; parallel to u when cross(d,u)/t + t/2 * cross(a,u) = 0.
	var denominator: float = acceleration.cross(direction)
	if absf(denominator) < 0.0001:
		return -1.0
	var t_squared: float = -2.0 * displacement.cross(direction) / denominator
	if t_squared <= 0.0:
		return -1.0
	var time: float = sqrt(t_squared)
	var arrival: Vector2 = displacement / time + acceleration * (0.5 * time)
	if arrival.dot(direction) <= 0.0:
		return -1.0
	return time


static func make_solution(origin: Vector2, aim_point: Vector2, velocity: Vector2, flight_time: float, max_speed: float) -> AimSolution:
	var solution := AimSolution.new()
	solution.valid = true
	solution.reachable = velocity.length() <= max_speed * 1.0001
	solution.origin = origin
	solution.aim_point = aim_point
	solution.velocity = velocity
	solution.flight_time = flight_time
	solution.angle = velocity.angle()
	solution.power = clampf(velocity.length() / max_speed, 0.0, 1.0) if max_speed > 0.0 else 0.0
	solution.ideal_angle = solution.angle
	solution.ideal_power = solution.power
	return solution


## Solves a shot from `origin` through `aim_point` for `weapon` in `wind` (px/s^2).
func solve(origin: Vector2, aim_point: Vector2, weapon: WeaponData, wind: float, arc: Arc = Arc.AUTO) -> AimSolution:
	var acceleration: Vector2 = Ballistics.get_weapon_acceleration(weapon, wind)
	var max_speed: float = Ballistics.get_max_launch_speed(weapon)
	var displacement: Vector2 = aim_point - origin
	var window: Vector2 = get_flight_time_window(displacement, acceleration, max_speed)
	if window.x < 0.0:
		return _solve_out_of_range(origin, aim_point, acceleration, max_speed)
	var t_fast: float = window.x
	var t_slow: float = minf(window.y, maxf(max_flight_time, t_fast))
	var t_ideal: float = clampf(get_min_speed_time(displacement, acceleration), t_fast, t_slow)
	var preferred: float = _get_preferred_time(arc, t_fast, t_ideal, t_slow)
	var best_time: float = -1.0
	var best_score: float = INF
	for time: float in _get_candidate_times(t_fast, t_slow, preferred):
		if time <= 0.0:
			continue
		if is_path_blocked(origin, get_velocity_for_time(displacement, acceleration, time), acceleration, time):
			continue
		var score: float = absf(time - preferred)
		if score < best_score:
			best_score = score
			best_time = time
	var clear: bool = best_time > 0.0
	if not clear:
		best_time = preferred
	var solution := make_solution(origin, aim_point, get_velocity_for_time(displacement, acceleration, best_time), best_time, max_speed)
	solution.reachable = true
	solution.clear_path = clear
	return solution


## True if the obstacle check reports terrain anywhere along the first `duration` seconds.
func is_path_blocked(origin: Vector2, velocity: Vector2, acceleration: Vector2, duration: float) -> bool:
	if not obstacle_check.is_valid() or duration <= 0.0:
		return false
	var step: float = maxf(path_check_step, 0.005)
	var previous: Vector2 = origin
	var time: float = step
	while time < duration:
		var point: Vector2 = Ballistics.position_at(origin, velocity, acceleration, time)
		if obstacle_check.call(previous, point):
			return true
		previous = point
		time += step
	return is_segment_blocked(previous, Ballistics.position_at(origin, velocity, acceleration, duration))


func is_segment_blocked(from: Vector2, to: Vector2) -> bool:
	if not obstacle_check.is_valid():
		return false
	return bool(obstacle_check.call(from, to))


func _get_preferred_time(arc: Arc, t_fast: float, t_ideal: float, t_slow: float) -> float:
	match arc:
		Arc.LOW:
			return lerpf(t_fast, t_ideal, low_arc_blend)
		Arc.HIGH:
			return lerpf(t_ideal, t_slow, high_arc_blend)
	return t_ideal


func _get_candidate_times(t_fast: float, t_slow: float, preferred: float) -> PackedFloat32Array:
	var times := PackedFloat32Array([preferred])
	var count: int = maxi(sample_count, 2)
	for i in count:
		times.append(lerpf(t_fast, t_slow, float(i) / float(count - 1)))
	return times


## Target out of range: fire at full power in the direction that gets closest.
func _solve_out_of_range(origin: Vector2, aim_point: Vector2, acceleration: Vector2, max_speed: float) -> AimSolution:
	var displacement: Vector2 = aim_point - origin
	var direction: Vector2 = Vector2.from_angle(-PI * 0.25 if displacement.x >= 0.0 else -PI * 0.75)
	var time: float = get_min_speed_time(displacement, acceleration)
	if time > 0.0:
		direction = get_velocity_for_time(displacement, acceleration, time).normalized()
	var solution := make_solution(origin, aim_point, direction * max_speed, maxf(time, 0.0), max_speed)
	solution.reachable = false
	return solution
