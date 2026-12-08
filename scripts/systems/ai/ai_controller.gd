class_name AIController
extends RefCounted
## Plans AI turns: picks a target, chooses a hit zone, solves the shot with
## AimSolver, optionally plans a mid-air special tap, then applies human-like
## error from an AIProfile.
##
## Special plans (all exact before error is applied):
##   VERTICAL_DROP    - arc through a point straight above the target's head, tap there.
##   DASH_BOOST       - arc that arrives already pointing at the head, tap and dash in.
##   TRIPLE_SPLIT     - normal torso shot, split when ~SPLIT_TRIGGER_DISTANCE away.
##   SHOCKWAVE_BOUNCE - normal torso shot, armed mid-flight so near-misses still splash.

const ZONE_HEAD := "head"
const ZONE_TORSO := "torso"
## Height range (px) above the head for the anchor drop point.
const DROP_HEIGHT_RANGE := Vector2(170.0, 300.0)
## Dive angles (degrees below horizontal) tried for the dash approach, in order.
const DASH_APPROACH_DEGREES := [30.0, 42.0, 20.0, 55.0]
## Straight-line dash distance (px) to the head.
const DASH_APPROACH_DISTANCE: float = 260.0
const SPLIT_TRIGGER_DISTANCE: float = 240.0
const BOUNCE_ARM_FRACTION: float = 0.5
const TIME_SAMPLE_STEP: float = 1.0 / 60.0
const TERRAIN_COLLISION_MASK: int = 1

var rng: RandomNumberGenerator
var solver: AimSolver = AimSolver.new()

var _shot_streaks: Dictionary = {}


func _init(p_rng: RandomNumberGenerator = null) -> void:
	if p_rng != null:
		rng = p_rng
	else:
		rng = RandomNumberGenerator.new()
		rng.randomize()


## Forget zeroing-in history (call at match start).
func reset() -> void:
	_shot_streaks.clear()


## Lowest-HP living opponent; ties go to the nearest.
func choose_target(shooter: Fighter, candidates: Array[Fighter]) -> Fighter:
	var best: Fighter = null
	var best_hp: float = INF
	var best_distance: float = INF
	for candidate: Fighter in candidates:
		if not is_instance_valid(candidate) or candidate == shooter or candidate.is_defeated() or shooter.is_ally(candidate):
			continue
		var distance: float = shooter.global_position.distance_to(candidate.global_position)
		var hp: float = candidate.current_hp
		if hp < best_hp - 0.5 or (absf(hp - best_hp) <= 0.5 and distance < best_distance):
			best = candidate
			best_hp = hp
			best_distance = distance
	return best


## Plans a full shot. `space` enables terrain checks; pass null to skip them.
## The shooter should already face the target, since facing moves the launch point.
func plan_shot(shooter: Fighter, target: Fighter, wind: float, profile: AIProfile, space: PhysicsDirectSpaceState2D = null) -> AimSolution:
	if shooter == null or target == null:
		return null
	var weapon: WeaponData = shooter.get_weapon()
	if weapon == null:
		return null
	if profile == null:
		profile = AIProfile.create_preset(AIProfile.Difficulty.NORMAL)
	solver.obstacle_check = Callable()
	if space != null:
		solver.obstacle_check = _make_obstacle_check(space)
	var origin: Vector2 = shooter.get_launch_global_position()
	var perceived_wind: float = wind * (1.0 + rng.randfn(0.0, profile.wind_misjudge))
	var arc: AimSolver.Arc = _pick_arc(profile)
	var plan: AimSolution = null
	if rng.randf() < profile.special_use_chance:
		plan = _plan_special(origin, target, weapon, perceived_wind, arc)
	if plan == null:
		var zone: String = ZONE_HEAD if rng.randf() < profile.head_aim_chance else ZONE_TORSO
		plan = solver.solve(origin, target.get_hit_zone_global_position(zone), weapon, perceived_wind, arc)
		plan.zone = zone
		plan.strategy = &"direct"
	plan.target = target
	_apply_error(plan, shooter, target, weapon, profile)
	return plan


func _plan_special(origin: Vector2, target: Fighter, weapon: WeaponData, wind: float, arc: AimSolver.Arc) -> AimSolution:
	match weapon.special_type:
		WeaponData.SpecialType.VERTICAL_DROP:
			return _plan_vertical_drop(origin, target, weapon, wind, arc)
		WeaponData.SpecialType.DASH_BOOST:
			return _plan_dash(origin, target, weapon, wind)
		WeaponData.SpecialType.TRIPLE_SPLIT:
			return _plan_split(origin, target, weapon, wind, arc)
		WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
			return _plan_bounce(origin, target, weapon, wind, arc)
		WeaponData.SpecialType.HAT_TRICK:
			return _plan_hat_trick(origin, target, weapon, wind, arc)
		WeaponData.SpecialType.BONE_RAIN:
			# Like a vertical drop: arrive above the head, then tap so the bones rain down.
			var plan := _plan_vertical_drop(origin, target, weapon, wind, arc)
			if plan != null:
				plan.strategy = &"bone_rain"
			return plan
	return null


## Hat Trick: aim short of the target, then tap so the duck's hop carries it onto the
## head. Tries a few short aim points and tap times; each candidate's whole path (the
## arc up to the tap, then the hop) must stay clear of the ground.
func _plan_hat_trick(origin: Vector2, target: Fighter, weapon: WeaponData, wind: float, arc: AimSolver.Arc) -> AimSolution:
	var head: Vector2 = target.get_hit_zone_global_position(ZONE_HEAD)
	var side: float = 1.0 if head.x >= origin.x else -1.0
	var acceleration: Vector2 = Ballistics.get_weapon_acceleration(weapon, wind)
	for short in [220.0, 160.0, 280.0]:
		for lift in [-40.0, 30.0, -110.0]:
			var aim := head + Vector2(-side * short, lift)
			var plan: AimSolution = solver.solve(origin, aim, weapon, wind, arc)
			if not plan.reachable or not plan.clear_path:
				continue
			var tap := plan.flight_time * 0.55
			while tap <= plan.flight_time:
				var at: Vector2 = Ballistics.position_at(origin, plan.velocity, acceleration, tap)
				var hop: Vector2 = HatTrickSpecial.hop_velocity(Ballistics.velocity_at(plan.velocity, acceleration, tap), weapon.special_power)
				if _hop_reaches(at, hop, acceleration, head):
					plan.tap_time = tap
					plan.zone = ZONE_HEAD
					plan.strategy = &"hat_trick"
					return plan
				tap += 0.05
	return null


## True if a duck hopping from `from` with `velocity` passes within a head's reach of
## `head` before anything blocks it.
func _hop_reaches(from: Vector2, velocity: Vector2, acceleration: Vector2, head: Vector2) -> bool:
	var pos := from
	var vel := velocity
	for _step in 150:
		var next := Ballistics.position_at(pos, vel, acceleration, TIME_SAMPLE_STEP)
		if next.distance_to(head) <= 22.0:
			return not solver.is_segment_blocked(pos, next)
		if solver.is_segment_blocked(pos, next):
			return false
		vel = Ballistics.velocity_at(vel, acceleration, TIME_SAMPLE_STEP)
		pos = next
	return false


func _plan_vertical_drop(origin: Vector2, target: Fighter, weapon: WeaponData, wind: float, arc: AimSolver.Arc) -> AimSolution:
	var head: Vector2 = target.get_hit_zone_global_position(ZONE_HEAD)
	var drop_point: Vector2 = head + Vector2(0.0, -rng.randf_range(DROP_HEIGHT_RANGE.x, DROP_HEIGHT_RANGE.y))
	var plan: AimSolution = solver.solve(origin, drop_point, weapon, wind, arc)
	if not plan.reachable or not plan.clear_path or solver.is_segment_blocked(drop_point, head):
		return null
	plan.tap_time = plan.flight_time
	plan.zone = ZONE_HEAD
	plan.strategy = &"vertical_drop"
	return plan


func _plan_dash(origin: Vector2, target: Fighter, weapon: WeaponData, wind: float) -> AimSolution:
	var head: Vector2 = target.get_hit_zone_global_position(ZONE_HEAD)
	var side: float = 1.0 if head.x >= origin.x else -1.0
	var acceleration: Vector2 = Ballistics.get_weapon_acceleration(weapon, wind)
	var max_speed: float = Ballistics.get_max_launch_speed(weapon)
	for degrees in DASH_APPROACH_DEGREES:
		var dive: float = deg_to_rad(float(degrees))
		var direction := Vector2(side * cos(dive), sin(dive))
		var dash_start: Vector2 = head - direction * DASH_APPROACH_DISTANCE
		var displacement: Vector2 = dash_start - origin
		var time: float = AimSolver.get_tangent_arrival_time(displacement, acceleration, direction)
		if time <= 0.0 or time > solver.max_flight_time:
			continue
		var velocity: Vector2 = AimSolver.get_velocity_for_time(displacement, acceleration, time)
		if velocity.length() > max_speed:
			continue
		var arrival_speed: float = Ballistics.velocity_at(velocity, acceleration, time).length()
		var dash_reach: float = DashBoostSpecial.get_dash_speed(arrival_speed, weapon.special_power) * DashBoostSpecial.DASH_DURATION
		if dash_reach < DASH_APPROACH_DISTANCE:
			continue
		if solver.is_path_blocked(origin, velocity, acceleration, time) or solver.is_segment_blocked(dash_start, head):
			continue
		var plan: AimSolution = AimSolver.make_solution(origin, dash_start, velocity, time, max_speed)
		plan.tap_time = time
		plan.zone = ZONE_HEAD
		plan.strategy = &"dash_boost"
		return plan
	return null


func _plan_split(origin: Vector2, target: Fighter, weapon: WeaponData, wind: float, arc: AimSolver.Arc) -> AimSolution:
	var plan: AimSolution = solver.solve(origin, target.get_hit_zone_global_position(ZONE_TORSO), weapon, wind, arc)
	if not plan.reachable:
		return null
	var acceleration: Vector2 = Ballistics.get_weapon_acceleration(weapon, wind)
	plan.tap_time = _time_when_within(plan, acceleration, SPLIT_TRIGGER_DISTANCE, 0.4)
	plan.zone = ZONE_TORSO
	plan.strategy = &"triple_split"
	return plan


func _plan_bounce(origin: Vector2, target: Fighter, weapon: WeaponData, wind: float, arc: AimSolver.Arc) -> AimSolution:
	var plan: AimSolution = solver.solve(origin, target.get_hit_zone_global_position(ZONE_TORSO), weapon, wind, arc)
	if not plan.reachable:
		return null
	plan.tap_time = plan.flight_time * BOUNCE_ARM_FRACTION
	plan.zone = ZONE_TORSO
	plan.strategy = &"shockwave_bounce"
	return plan


## First flight time at which the planned arc is within `distance` of its aim point.
func _time_when_within(plan: AimSolution, acceleration: Vector2, distance: float, fallback_fraction: float) -> float:
	var time: float = TIME_SAMPLE_STEP
	while time < plan.flight_time:
		var point: Vector2 = Ballistics.position_at(plan.origin, plan.velocity, acceleration, time)
		if point.distance_to(plan.aim_point) <= distance:
			if time <= TIME_SAMPLE_STEP * 2.0:
				return plan.flight_time * fallback_fraction
			return time
		time += TIME_SAMPLE_STEP
	return plan.flight_time * fallback_fraction


func _apply_error(plan: AimSolution, shooter: Fighter, target: Fighter, weapon: WeaponData, profile: AIProfile) -> void:
	var key: String = "%d>%d" % [shooter.get_instance_id(), target.get_instance_id()]
	var streak: int = int(_shot_streaks.get(key, 0))
	_shot_streaks[key] = streak + 1
	var error_scale: float = maxf(profile.min_error_scale, pow(profile.error_decay_per_shot, float(streak)))
	plan.ideal_angle = plan.angle
	plan.ideal_power = plan.power
	plan.angle += deg_to_rad(rng.randfn(0.0, profile.angle_error_degrees * error_scale))
	plan.power = clampf(plan.power + rng.randfn(0.0, profile.power_error * error_scale), Ballistics.MIN_POWER, 1.0)
	if plan.has_special_tap():
		plan.tap_time = maxf(0.05, plan.tap_time + rng.randfn(0.0, profile.tap_time_error * error_scale))
	plan.velocity = Ballistics.launch_velocity(plan.angle, plan.power, weapon)


func _pick_arc(profile: AIProfile) -> AimSolver.Arc:
	var roll: float = rng.randf()
	if roll < profile.high_arc_chance:
		return AimSolver.Arc.HIGH
	if roll < profile.high_arc_chance + profile.low_arc_chance:
		return AimSolver.Arc.LOW
	return AimSolver.Arc.AUTO


func _make_obstacle_check(space: PhysicsDirectSpaceState2D) -> Callable:
	return func(from: Vector2, to: Vector2) -> bool:
		var query := PhysicsRayQueryParameters2D.create(from, to, TERRAIN_COLLISION_MASK)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		return not space.intersect_ray(query).is_empty()
