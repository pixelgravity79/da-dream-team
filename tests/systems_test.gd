extends SceneTree
## Headless checks for the Milestone 2 systems.
##
## From the repo root (import once so class_name globals are registered):
##   godot --headless --path . --import
##   godot --headless --path . --fixed-fps 60 --script res://tests/systems_test.gd
## Exit code 0 = every check passed.
##
## Part 1 checks the pure math (damage, ballistics, aim solver, wind, specials).
## Part 2 plays one real turn in arena.tscn per roster fighter with an error-free
## AI on level ground, and expects each to land a hit on its first shot using its
## special. TERRAIN_CASES then play real turns over seeded cliff terrain.

const ARENA_SCENE_PATH := "res://scenes/main/arena.tscn"
const ROSTER := [
	"res://resources/roster/chef_bruno.tres",
	"res://resources/roster/nova_spark.tres",
	"res://resources/roster/rico_skater.tres",
	"res://resources/roster/captain_barnaby.tres",
]
const CASE_TIMEOUT: float = 15.0
## [shooter roster index, target roster index, terrain seed]
const TERRAIN_CASES := [[0, 3, 5], [3, 0, 2]]
const FIGHTER_X := Vector2(220, 1060)
const WALL_X: float = 650.0
const WALL_TOP_Y: float = 150.0

var _checks: int = 0
var _failures: int = 0
var _case_index: int = 0
var _arena: Node
var _shooter: Fighter
var _target: Fighter
var _case_time: float = 0.0
var _case_done: bool = false
var _case_damage: float = 0.0
var _case_specials: Array[int] = []
var _case_terrain: bool = false
var _finished: bool = false


func _initialize() -> void:
	# Never touch the player's own achievements.
	Profiles.enabled = false
	Achievements.path = "user://test_achievements.cfg"
	PlayerStats.path = "user://test_stats.cfg"
	PlayerStats.reset()
	Achievements.reset()
	print("== Beanie Masters Milestone 2 systems tests ==")
	_test_damage_calculator()
	_test_ballistics()
	_test_aim_solver()
	_test_obstacle_avoidance()
	_test_tangent_solver()
	_test_wind_system()
	_test_specials()
	_test_terrain()
	_test_knockback()


func _process(delta: float) -> bool:
	if _finished:
		return true
	if _arena == null:
		if _case_index >= ROSTER.size() + TERRAIN_CASES.size():
			_finish()
			return false
		_start_case(_case_index)
		return false
	_case_time += delta
	if _case_done or _case_time > CASE_TIMEOUT:
		_end_case()
	return false


# --- Part 1: unit checks --------------------------------------------------------

func _test_damage_calculator() -> void:
	_check_near(DamageCalculator.calculate(24.0, "head"), 36.0, "head hits deal 1.5x")
	_check_near(DamageCalculator.lob_multiplier(0.0), 1.0, "a flat throw gets no high-throw bonus")
	_check_near(DamageCalculator.lob_multiplier(deg_to_rad(-35.0)), 1.0, "35 degrees is where the high-throw bonus starts")
	_check_near(DamageCalculator.lob_multiplier(deg_to_rad(-55.0)), 1.25, "55 degrees hits 25% harder")
	_check_near(DamageCalculator.lob_multiplier(deg_to_rad(-80.0)), 1.5, "a steep lob hits 50% harder")
	_check_near(DamageCalculator.lob_multiplier(deg_to_rad(-125.0)), 1.25, "throwing left gets the same bonus as right")
	_check_near(DamageCalculator.lob_multiplier(deg_to_rad(20.0)), 1.0, "a downward throw gets no bonus")
	_check_near(DamageCalculator.calculate(24.0, "torso"), 24.0, "torso hits deal 1x")
	_check_near(DamageCalculator.calculate(24.0, "limb"), 18.0, "limb hits deal 0.75x")
	_check_near(DamageCalculator.calculate(24.0, "elbow"), 24.0, "unknown zones deal 1x")
	_check_near(DamageCalculator.calculate(16.0, "torso", 0.7), 11.0, "bonus multiplier applies and rounds")
	_check_near(DamageCalculator.calculate_splash(20.0, 0.0, 100.0), 20.0, "splash is full at the centre")
	_check_near(DamageCalculator.calculate_splash(20.0, 100.0, 100.0), 6.0, "splash falls off to 30% at the edge")
	_check_near(DamageCalculator.calculate_splash(20.0, 101.0, 100.0), 0.0, "no splash outside the radius")


func _test_ballistics() -> void:
	var origin := Vector2(100.0, 500.0)
	var velocity := Vector2(600.0, -700.0)
	var acceleration: Vector2 = Ballistics.get_acceleration(1.1, 90.0)
	var position: Vector2 = origin
	var current: Vector2 = velocity
	var dt: float = 1.0 / 60.0
	for _i in 120:
		position = Ballistics.position_at(position, current, acceleration, dt)
		current = Ballistics.velocity_at(current, acceleration, dt)
	var expected: Vector2 = Ballistics.position_at(origin, velocity, acceleration, 2.0)
	_check(position.distance_to(expected) < 0.05, "fixed-step integration matches the closed form (%.4f px)" % position.distance_to(expected))
	var bruno: WeaponData = _load_weapon(0)
	var launch: Vector2 = Ballistics.launch_velocity(0.0, 1.0, bruno)
	_check_near(launch.length(), Ballistics.MAX_LAUNCH_SPEED * bruno.launch_speed_multiplier, "full power uses the weapon's launch multiplier")
	_check(Ballistics.launch_velocity(0.0, 2.0, bruno).length() <= launch.length() + 0.01, "power is clamped to 100%")


func _test_aim_solver() -> void:
	var solver := AimSolver.new()
	var origin := Vector2(248.0, 504.0)
	var target := Vector2(1060.0, 472.0)
	var all_exact: bool = true
	var all_in_range: bool = true
	var arcs_ordered: bool = true
	for index in ROSTER.size():
		var weapon: WeaponData = _load_weapon(index)
		for wind: float in [-160.0, 0.0, 120.0]:
			var times: Array[float] = []
			for arc: AimSolver.Arc in [AimSolver.Arc.LOW, AimSolver.Arc.AUTO, AimSolver.Arc.HIGH]:
				var solution: AimSolution = solver.solve(origin, target, weapon, wind, arc)
				var acceleration: Vector2 = Ballistics.get_weapon_acceleration(weapon, wind)
				var launch: Vector2 = Ballistics.launch_velocity(solution.angle, solution.power, weapon)
				var landed: Vector2 = Ballistics.position_at(origin, launch, acceleration, solution.flight_time)
				if not solution.reachable or landed.distance_to(target) > 1.0:
					all_exact = false
					print("    miss: %s wind=%.0f %s -> %.2f px" % [weapon.weapon_name, wind, solution, landed.distance_to(target)])
				if solution.power > 1.0 or solution.power <= 0.0:
					all_in_range = false
				times.append(solution.flight_time)
			if not (times[0] < times[1] and times[1] < times[2]):
				arcs_ordered = false
	_check(all_exact, "solved (angle, power) lands within 1 px of the target for every weapon/wind/arc")
	_check(all_in_range, "solved power stays inside (0, 1]")
	_check(arcs_ordered, "LOW < AUTO < HIGH flight times")
	var window: Vector2 = AimSolver.get_flight_time_window(target - origin, Ballistics.get_acceleration(1.0, 0.0), 1400.0)
	var fastest: Vector2 = AimSolver.get_velocity_for_time(target - origin, Ballistics.get_acceleration(1.0, 0.0), window.x)
	_check_near(fastest.length(), 1400.0, "window edge needs exactly max speed", 0.5)
	var far: AimSolution = solver.solve(Vector2.ZERO, Vector2(50000.0, 0.0), _load_weapon(0), 0.0)
	_check(not far.reachable and is_equal_approx(far.power, 1.0), "out-of-range targets get a full-power best effort")


func _test_obstacle_avoidance() -> void:
	var solver := AimSolver.new()
	solver.obstacle_check = _wall_blocks
	var origin := Vector2(248.0, 504.0)
	var target := Vector2(1060.0, 472.0)
	var weapon: WeaponData = _load_weapon(1)
	var solution: AimSolution = solver.solve(origin, target, weapon, 0.0, AimSolver.Arc.AUTO)
	_check(solution.clear_path, "solver finds an arc over a wall")
	var acceleration: Vector2 = Ballistics.get_weapon_acceleration(weapon, 0.0)
	var clears: bool = true
	var time: float = 0.0
	while time < solution.flight_time:
		var point: Vector2 = Ballistics.position_at(origin, solution.velocity, acceleration, time)
		if absf(point.x - WALL_X) < 8.0 and point.y > WALL_TOP_Y:
			clears = false
		time += 1.0 / 240.0
	_check(clears, "chosen arc passes above the wall")


func _wall_blocks(from: Vector2, to: Vector2) -> bool:
	if (from.x - WALL_X) * (to.x - WALL_X) > 0.0:
		return false
	var fraction: float = 0.0
	if not is_equal_approx(from.x, to.x):
		fraction = (WALL_X - from.x) / (to.x - from.x)
	return lerpf(from.y, to.y, fraction) > WALL_TOP_Y


func _test_tangent_solver() -> void:
	var displacement := Vector2(587.0, -162.0)
	var direction := Vector2(0.866, 0.5).normalized()
	var acceleration := Vector2(40.0, 931.0)
	var time: float = AimSolver.get_tangent_arrival_time(displacement, acceleration, direction)
	_check(time > 0.0, "dash approach has a solution")
	var velocity: Vector2 = AimSolver.get_velocity_for_time(displacement, acceleration, time)
	var arrival: Vector2 = Ballistics.velocity_at(velocity, acceleration, time)
	_check(arrival.normalized().dot(direction) > 0.9999, "arc arrives travelling along the dash direction")
	_check(Ballistics.position_at(Vector2.ZERO, velocity, acceleration, time).distance_to(displacement) < 0.5, "arc reaches the dash start point")


func _test_wind_system() -> void:
	var wind := WindSystem.new()
	wind.max_strength = 200.0
	wind.levels = 10
	wind.set_level(5)
	_check_near(wind.strength, 100.0, "wind level maps linearly to strength")
	wind.set_level(99)
	_check(wind.level == 10 and is_equal_approx(wind.strength, 200.0), "wind level is clamped")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var in_range: bool = true
	for _i in 200:
		wind.reroll(rng)
		if absi(wind.level) > wind.levels:
			in_range = false
	_check(in_range, "re-rolled wind stays within its levels")
	wind.enabled = false
	wind.reroll(rng)
	_check(wind.level == 0, "disabled wind is calm")
	wind.free()


func _test_specials() -> void:
	var expected_classes := ["DashBoostSpecial", "TripleSplitSpecial", "ShockwaveBounceSpecial", "VerticalDropSpecial"]
	for index in ROSTER.size():
		var weapon: WeaponData = _load_weapon(index)
		var special: WeaponSpecial = SpecialFactory.create(weapon)
		var ok: bool = special != null and special.get_special_type() == weapon.special_type
		match index:
			0:
				ok = ok and special is DashBoostSpecial
			1:
				ok = ok and special is TripleSplitSpecial
			2:
				ok = ok and special is ShockwaveBounceSpecial
			3:
				ok = ok and special is VerticalDropSpecial
		_check(ok, "%s gets %s" % [weapon.weapon_name, expected_classes[index]])
	var angles: PackedFloat32Array = TripleSplitSpecial.get_fragment_angles(0.3, 3)
	_check(angles.size() == 3 and is_equal_approx(angles[1], 0.3) and angles[0] < 0.3 and angles[2] > 0.3, "split fans 3 bolts around the original heading")
	var nova_split := TripleSplitSpecial.new(_load_weapon(1))
	_check(nova_split.get_fragment_count() == 3, "Nova's special_power 3.0 means 3 bolts")
	# Using a special powers the throw up.
	var shot := (load("res://scenes/projectiles/projectile.tscn") as PackedScene).instantiate() as Projectile
	shot.velocity = Vector2(300, -200)
	shot.damage_multiplier = 1.0
	DashBoostSpecial.new(_load_weapon(0)).activate(shot)
	_check_near(shot.damage_multiplier, DashBoostSpecial.DAMAGE_BONUS, "the Scientist's Dash Boost makes the clone hit %d%% harder" % roundi((DashBoostSpecial.DAMAGE_BONUS - 1.0) * 100.0))
	shot.damage_multiplier = 1.0
	VerticalDropSpecial.new(_load_weapon(3)).activate(shot)
	_check_near(shot.damage_multiplier, VerticalDropSpecial.DAMAGE_BONUS, "Vertical Drop makes the beanie hit %d%% harder" % roundi((VerticalDropSpecial.DAMAGE_BONUS - 1.0) * 100.0))
	var bonuses_ok := true
	for index in 4:
		bonuses_ok = bonuses_ok and SpecialFactory.create(_load_weapon(index)).get_damage_bonus() > 1.0
	_check(bonuses_ok, "every special hits harder than a plain throw")
	shot.free()


func _test_knockback() -> void:
	# The launch: along the blow, popping up; steep blows from above pop less.
	var flat := Knockback.launch_velocity(Vector2(26.0, 0.0), 26.0)
	_check_near(flat.x, 26.0 * Knockback.HIT_SPEED, "a hit launches the target along the blow")
	_check(flat.y < 0.0, "and pops them up off their feet")
	var steep := Knockback.launch_velocity(Vector2(0.45, 0.89) * 26.0, 26.0)
	_check(steep.y > flat.y and steep.x < flat.x, "a lob coming down steeply drives them low and pushes less sideways")
	var hard := Knockback.launch_velocity(Vector2(40.0, 0.0), 40.0)
	_check(hard.x > flat.x and hard.y < flat.y, "harder hits throw them faster and higher")
	_check(Knockback.launch_velocity(Vector2.ZERO, 0.0) == Vector2.ZERO, "no damage, no throw")
	_check(Knockback.spin_for("head", 30.0, 1.0) > Knockback.spin_for("torso", 30.0, 1.0) and Knockback.spin_for("torso", 30.0, 1.0) > 0.0, "head hits snap the body round hardest, the way the blow went")
	_check(Knockback.spin_for("limb", 30.0, 1.0) < 0.0, "leg hits sweep the feet out, turning the body the other way")
	var ko := Knockback.knockout_velocity(flat, 1.0)
	_check(ko.x >= Knockback.KO_MIN_SPEED and ko.y < flat.y and Knockback.knockout_velocity(Vector2(0.0, -200.0), -1.0).x < 0.0, "a knockout launches them faster and higher, the same way")

	var ground := TerrainGenerator.generate(42, FIGHTER_X.x, FIGHTER_X.y)
	var home := Vector2(FIGHTER_X.y, TerrainGenerator.surface_y(ground, FIGHTER_X.y))
	var limit := Knockback.limits(home.x, home.x, [FIGHTER_X.x] as Array[float])
	var calm := Knockback.simulate(ground, home, flat, 0.0, limit.x, limit.y)
	var path: PackedVector2Array = calm["path"]
	var rest := path[path.size() - 1]
	_check(calm == Knockback.simulate(ground, home, flat, 0.0, limit.x, limit.y), "the same blow always takes exactly the same path (online play relies on it)")
	_check(not calm["falls"] and rest.x > home.x and is_equal_approx(rest.y, TerrainGenerator.surface_y(ground, rest.x)), "knocked back, they come to rest farther back, on the ground (%+.0f px)" % (rest.x - home.x))
	var highest := INF
	for point in path:
		highest = minf(highest, point.y)
	_check(highest < home.y - 10.0 and (calm["landings"] as Array).size() >= 1 and (calm["grounded"] as PackedByteArray)[path.size() - 1] == 1, "they fly up (%.0f px), land, and skid to a stop" % (home.y - highest))
	var along := Knockback.simulate(ground, home, flat, Knockback.WIND_ACCEL, limit.x, limit.y)
	var against := Knockback.simulate(ground, home, flat, -0.5 * Knockback.WIND_ACCEL, limit.x, limit.y)
	_check(along["x"] > calm["x"] + 20.0, "wind behind the blow carries them farther (%+.0f px)" % (along["x"] - home.x))
	_check(against["x"] < home.x, "a strong wind against the blow blows them back the other way, toward the chasm (%s)" % ("over the edge" if against["falls"] else "%+.0f px" % (against["x"] - home.x)))
	var big := Knockback.simulate(ground, home, ko, 0.0, limit.x, limit.y)
	var bounced := false
	for touchdown: Dictionary in big["landings"]:
		bounced = bounced or touchdown["speed"] > Knockback.BOUNCE_SPEED
	_check(bounced and (big["landings"] as Array).size() >= 2, "a hard landing bounces before they settle")
	var far := Knockback.simulate(ground, home, Vector2(4000.0, -300.0), 0.0, limit.x, limit.y)
	_check(far["x"] <= home.x + Knockback.MAX_FROM_HOME + 0.01, "they can't be thrown more than %d px from their spot" % Knockback.MAX_FROM_HOME)

	# The left fighter, thrown toward the chasm.
	var left := Vector2(FIGHTER_X.x, TerrainGenerator.surface_y(ground, FIGHTER_X.x))
	var left_limit := Knockback.limits(left.x, left.x, [FIGHTER_X.y] as Array[float])
	var over := Knockback.simulate(ground, left, Vector2(420.0, -250.0), 0.0, left_limit.x, left_limit.y)
	var over_path: PackedVector2Array = over["path"]
	_check(over["falls"] and int(over["fall_index"]) > 0 and over_path[over_path.size() - 1].y > left.y + 600.0, "thrown toward the chasm, they fly off the edge and drop deep into it")
	# Thrown across the chasm at the far cliff's wall: they stop against it and slide
	# down its face; never through the rock, never popped up onto its top.
	var walled := PackedVector2Array()
	for wall_i in 121:
		var wall_x := -600.0 + wall_i * 20.0
		walled.append(Vector2(wall_x, 500.0 if wall_x <= 0.0 else (1250.0 if wall_x < 300.0 else 400.0)))
	var wall_ok := true
	for wall_speed in [300.0, 500.0, 700.0, 900.0]:
		var wall_flight := Knockback.simulate(walled, Vector2(-30, 500), Vector2(wall_speed, -200), 0.0, -2000.0, 2000.0)
		for wall_p in wall_flight["path"]:
			wall_ok = wall_ok and wall_p.x < 300.0 - Knockback.BODY_HALF_WIDTH + 0.5
		wall_ok = wall_ok and wall_flight["falls"]
	_check(wall_ok, "thrown into a cliff wall they stop against it and fall down its face (no passing through, no popping onto the top)")
	var gentle := Knockback.simulate(ground, left, Vector2(60.0, -200.0), 0.0, left_limit.x, left_limit.y)
	_check(not gentle["falls"], "a small knock toward the edge leaves them on the cliff")
	var slide := Knockback.simulate(ground, left, Vector2(700.0, 0.0), 0.0, left_limit.x, left_limit.y)
	_check(slide["falls"], "skidding fast enough, they slide right off the edge")

	var level := TerrainGenerator.flat()
	var crowd := Knockback.limits(400.0, 400.0, [800.0] as Array[float])
	var toward := Knockback.simulate(level, Vector2(400.0, TerrainGenerator.BASE_Y), Vector2(900.0, -300.0), 0.0, crowd.x, crowd.y)
	_check(not toward["falls"] and toward["x"] <= 800.0 - Knockback.MIN_SEPARATION + 0.01, "on level ground they are never thrown into each other")


func _test_terrain() -> void:
	var a := TerrainGenerator.generate(42, FIGHTER_X.x, FIGHTER_X.y)
	_check(a == TerrainGenerator.generate(42, FIGHTER_X.x, FIGHTER_X.y), "the same terrain seed builds the same ground")
	_check(a != TerrainGenerator.generate(43, FIGHTER_X.x, FIGHTER_X.y), "a different seed builds different ground")
	var flat_pads := true
	var obstacles := true
	var in_bounds := true
	var playable := 0
	var lowest_rise := INF
	var weapons: Array[WeaponData] = []
	for i in ROSTER.size():
		weapons.append(_load_weapon(i))
	for seed in 60:
		var surface := TerrainGenerator.generate(seed, FIGHTER_X.x, FIGHTER_X.y)
		var ya := TerrainGenerator.surface_y(surface, FIGHTER_X.x)
		var yb := TerrainGenerator.surface_y(surface, FIGHTER_X.y)
		# Samples are STEP apart, so the pad is exactly flat to within one step of its edge.
		var flat_half := TerrainGenerator.PAD_HALF_WIDTH - TerrainGenerator.STEP
		for offset in [-flat_half, 0.0, flat_half]:
			flat_pads = flat_pads and absf(TerrainGenerator.surface_y(surface, FIGHTER_X.x + offset) - ya) < 0.01
			flat_pads = flat_pads and absf(TerrainGenerator.surface_y(surface, FIGHTER_X.y + offset) - yb) < 0.01
		var chasm_width := 0.0
		for p in surface:
			in_bounds = in_bounds and p.y >= TerrainGenerator.BASE_Y - TerrainGenerator.MAX_HEIGHT - 0.01 and p.y <= TerrainGenerator.BASE_Y - TerrainGenerator.MIN_HEIGHT + 0.01
			if p.x > FIGHTER_X.x and p.x < FIGHTER_X.y and p.y >= TerrainGenerator.CHASM_Y - 1.0:
				chasm_width += TerrainGenerator.STEP
		lowest_rise = minf(lowest_rise, chasm_width)
		obstacles = obstacles and chasm_width >= 200.0
		var solver := AimSolver.new()
		solver.obstacle_check = func(from: Vector2, to: Vector2) -> bool: return TerrainGenerator.segment_hits(surface, from, to)
		var clear := true
		for weapon in weapons:
			clear = clear and solver.solve(Vector2(FIGHTER_X.x + 28, ya - 76), Vector2(FIGHTER_X.y, yb - 108), weapon, 0.0).clear_path
			clear = clear and solver.solve(Vector2(FIGHTER_X.y - 28, yb - 76), Vector2(FIGHTER_X.x, ya - 108), weapon, 0.0).clear_path
		if clear:
			playable += 1
	_check(flat_pads, "both fighters always stand on a flat pad (±36 px, feet are ±20 px)")
	_check(obstacles, "every layout puts a deep chasm at least 200 px wide between the fighters (narrowest %.0f)" % lowest_rise)
	_check(in_bounds, "terrain heights stay inside the camera's range")
	_check(playable >= 57, "at least 95%% of layouts leave clear shots for every weapon without retries (%d / 60)" % playable)
	var ground := TerrainGenerator.flat()
	_check(TerrainGenerator.segment_hits(ground, Vector2(0, 500), Vector2(0, 600)), "a segment into the ground hits it")
	_check(not TerrainGenerator.segment_hits(ground, Vector2(0, 500), Vector2(400, 520)), "a segment above the ground does not")
	var gap_x := 0.0
	for p in a:
		if p.x > FIGHTER_X.x and p.x < FIGHTER_X.y and p.y >= TerrainGenerator.CHASM_Y - 1.0:
			gap_x = p.x
			break
	_check(gap_x > 0.0 and not TerrainGenerator.segment_hits(a, Vector2(gap_x, 300), Vector2(gap_x, 1000)), "a miss falls past the cliffs into the chasm")
	_check(TerrainGenerator.segment_hits(a, Vector2(gap_x, 300), Vector2(gap_x, TerrainGenerator.BOTTOM_Y)), "far below, it lands on the chasm floor")


# --- Part 2: one real AI turn per fighter ---------------------------------------

func _start_case(index: int) -> void:
	var scene: PackedScene = load(ARENA_SCENE_PATH)
	_arena = scene.instantiate()
	_case_terrain = index >= ROSTER.size()
	_arena.set("fair_first_turn", false)
	if _case_terrain:
		var layout: Array = TERRAIN_CASES[index - ROSTER.size()]
		_arena.set("player_one_roster_index", layout[0])
		_arena.set("player_two_roster_index", layout[1])
		_arena.set("terrain_seed", layout[2])
	else:
		_arena.set("player_one_roster_index", index)
		_arena.set("player_two_roster_index", (index + 1) % ROSTER.size())
		_arena.set("flat_terrain", true)
	_arena.set("player_one_is_ai", true)
	_arena.set("player_two_is_ai", true)
	_shooter = _arena.get_node("PlayerOne") as Fighter
	_target = _arena.get_node("PlayerTwo") as Fighter
	_shooter.ai_profile = _perfect_profile()
	_target.ai_profile = _perfect_profile()
	var turn_manager := _arena.get_node("TurnManager") as TurnManager
	turn_manager.rng_seed = 1000 + index
	turn_manager.turn_start_delay = 0.1
	turn_manager.resolve_delay = 0.1
	_case_time = 0.0
	_case_done = false
	_case_damage = 0.0
	_case_specials.clear()
	root.add_child(_arena)
	turn_manager.fighter_hit.connect(_on_case_fighter_hit)
	turn_manager.special_activated.connect(_on_case_special)
	turn_manager.turn_ended.connect(_on_case_turn_ended)
	turn_manager.match_over.connect(_on_case_match_over)


func _end_case() -> void:
	var weapon: WeaponData = _shooter.get_weapon()
	var label := weapon.weapon_name
	if _case_terrain:
		label += " over cliffs (seed %d)" % _arena.get("current_terrain_seed")
	_check(_case_done, "%s: first turn resolved" % label)
	if not _case_terrain:
		_check(_case_specials.has(weapon.special_type), "%s: AI triggered its special" % label)
	_check(_case_damage > 0.0, "%s: AI hit the target on its first shot (%d dmg)" % [label, int(_case_damage)])
	_arena.queue_free()
	_arena = null
	_case_index += 1


func _on_case_fighter_hit(target: Fighter, attacker: Fighter, damage: float, _zone: String) -> void:
	if attacker == _shooter and target == _target:
		_case_damage += damage


func _on_case_special(fighter: Fighter, _projectile: Projectile, special_type: int) -> void:
	if fighter == _shooter:
		_case_specials.append(special_type)


func _on_case_turn_ended(fighter: Fighter) -> void:
	if fighter == _shooter:
		_case_done = true


func _on_case_match_over(_winner: Fighter) -> void:
	_case_done = true


func _perfect_profile() -> AIProfile:
	var profile := AIProfile.new()
	profile.angle_error_degrees = 0.0
	profile.power_error = 0.0
	profile.wind_misjudge = 0.0
	profile.tap_time_error = 0.0
	profile.head_aim_chance = 1.0
	profile.special_use_chance = 1.0
	profile.high_arc_chance = 0.0
	profile.low_arc_chance = 0.0
	profile.think_time = 0.1
	return profile


# --- Helpers --------------------------------------------------------------------

func _load_weapon(index: int) -> WeaponData:
	var data: CharacterData = load(ROSTER[index])
	return data.weapon


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  " + label)
	else:
		_failures += 1
		print("  FAIL  " + label)


func _check_near(actual: float, expected: float, label: String, tolerance: float = 0.001) -> void:
	_check(absf(actual - expected) <= tolerance, "%s (got %.3f, want %.3f)" % [label, actual, expected])


func _finish() -> void:
	_finished = true
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
