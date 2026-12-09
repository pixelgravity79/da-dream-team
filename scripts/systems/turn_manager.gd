class_name TurnManager
extends Node
## Turn state machine for Beanie Masters duels (works for 2+ fighters, free-for-all).
##
##   IDLE -> TURN_START -> AIMING -> IN_FLIGHT -> RESOLVING -> TURN_END -> TURN_START ...
##                                                          \-> MATCH_OVER
##
## TURN_START  re-rolls wind, restores the fighter's last aim, short banner delay.
## AIMING      humans call set_aim()/fire(); AI fighters get a plan from AIController
##             and visibly swing their aim before firing.
## IN_FLIGHT   tracks every live projectile (split fragments included); a tap
##             (click / touch / ui_accept, or request_special_tap()) fires the special.
## RESOLVING   waits for damage to settle, then checks for a winner.
##
## The HUD (Milestone 3) should only need this public API and the signals below.

signal state_changed(previous_state: int, new_state: int)
signal match_started(roster: Array)
signal turn_started(fighter: Fighter, turn_number: int)
signal aim_changed(fighter: Fighter, angle: float, power: float)
signal shot_fired(fighter: Fighter, projectile: Projectile)
signal projectile_spawned(projectile: Projectile)
signal projectile_impacted(projectile: Projectile, hit: ProjectileHit)
signal projectile_resolved(projectile: Projectile)
signal special_activated(fighter: Fighter, projectile: Projectile, special_type: int)
signal shockwave_triggered(center: Vector2, radius: float)
signal fighter_hit(target: Fighter, attacker: Fighter, damage: float, zone: String)
signal fighter_defeated(fighter: Fighter)
## Once a shot is over, each fighter it hit is thrown (see Knockback) and comes to rest
## at `to_x`; `falls` means they went into the chasm instead.
signal fighter_knocked_back(fighter: Fighter, to_x: float, falls: bool)
## A fighter went over a cliff edge. They come back on their spot and lose
## Knockback.FALL_DAMAGE (reported through fighter_hit, attacker null, zone "fall").
signal fighter_fell(fighter: Fighter)
signal turn_ended(fighter: Fighter)
## `winner` is null on a draw (everyone defeated by the same shot).
signal match_over(winner: Fighter)

## INTERLUDE: something happens between turns (the Tech Visitor's phone throw, see
## `interlude`); it comes before TURN_END so a turn's results include it.
enum State { IDLE, TURN_START, AIMING, IN_FLIGHT, RESOLVING, INTERLUDE, TURN_END, MATCH_OVER }

## Longest an interlude may run before the turn moves on anyway.
const INTERLUDE_TIMEOUT := 8.0

const DEFAULT_PROJECTILE_SCENE := preload("res://scenes/projectiles/projectile.tscn")

@export var projectile_scene: PackedScene = DEFAULT_PROJECTILE_SCENE
## Found among children (or created) when left empty.
@export var wind_system: WindSystem
## Where projectiles are spawned; defaults to this node's parent.
@export var projectile_parent: Node

@export_group("Timing")
@export_range(0.0, 5.0, 0.05) var turn_start_delay: float = 0.8
@export_range(0.0, 5.0, 0.05) var resolve_delay: float = 0.9
## Seconds a human may aim before the current aim is fired automatically; 0 = no limit.
@export_range(0.0, 120.0, 1.0) var turn_time_limit: float = 0.0
## Taps this soon after launch are ignored (stops the fire press doubling as a tap).
@export_range(0.0, 1.0, 0.01) var min_tap_delay: float = 0.08
## Safety net: force-resolve a turn whose projectiles fly longer than this.
@export_range(1.0, 60.0, 1.0) var max_flight_duration: float = 20.0

@export_group("Rules")
@export var random_first_turn: bool = false
## 0 = random seed each run.
@export var rng_seed: int = 0
@export var default_ai_difficulty: AIProfile.Difficulty = AIProfile.Difficulty.NORMAL
## Read mouse / touch / ui_accept taps during flight for human shooters.
@export var handle_tap_input: bool = true

@export_group("Default Aim")
@export_range(0.0, 1.0, 0.01) var default_power: float = 0.6
@export_range(-80.0, 90.0, 1.0) var default_elevation_degrees: float = 45.0

var state: State = State.IDLE
var fighters: Array[Fighter] = []
var current_fighter: Fighter
var turn_number: int = 0
var aim_angle: float = -PI * 0.25
var aim_power: float = 0.6
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var ai_controller: AIController
## The ground the fighters stand on, for knockback (Arena sets it with each layout).
var terrain_surface: PackedVector2Array = TerrainGenerator.flat()

## Optional: picks who throws next, given the index of who just threw (returns an index
## into `fighters`, or -1 for the usual order). Boss mode alternates sides with it.
var turn_picker: Callable
## Optional: called with the fighter who just threw once their shot is over and nobody
## is out. Returning true starts an INTERLUDE, ended by end_interlude().
var interlude: Callable
var _current_index: int = -1
var _state_time: float = 0.0
var _active_projectiles: Array[Projectile] = []
var _root_projectile: Projectile
var _ai_plan: AimSolution
var _ai_start_angle: float = 0.0
var _ai_start_power: float = 0.0
var _ai_think_time: float = 1.0
var _last_aim: Dictionary = {}
## Online lockstep limit for projectiles of a network-controlled shot (see set_network_flight_limit).
var _network_time_limit: float = INF
var _default_ai_profile: AIProfile
## This shot's blows so far: Fighter -> {"impulse": Σ damage × blow direction,
## "damage": total, "spin": rad/s}.
var _pushes: Dictionary = {}


func _ready() -> void:
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	ai_controller = AIController.new(rng)
	if wind_system == null:
		wind_system = _find_or_create_wind_system()
	if projectile_parent == null:
		projectile_parent = get_parent()
		if projectile_parent == null:
			projectile_parent = self


# --- Public API -----------------------------------------------------------------

## Starts a match. Fighters need CharacterData with a WeaponData; first_index < 0
## means fighter 0 (or a random one when random_first_turn is on).
func start_match(match_fighters: Array[Fighter], first_index: int = -1) -> void:
	# Copy first: callers may pass `fighters` itself for a rematch.
	var roster: Array[Fighter] = []
	roster.append_array(match_fighters)
	_clear_projectiles()
	_disconnect_fighters()
	fighters.clear()
	for fighter: Fighter in roster:
		if not is_instance_valid(fighter) or fighter.get_weapon() == null:
			push_warning("TurnManager: skipping fighter without CharacterData/WeaponData")
			continue
		fighters.append(fighter)
		if not fighter.defeated.is_connected(_on_fighter_defeated):
			fighter.defeated.connect(_on_fighter_defeated)
		if not fighter.fell_off.is_connected(_on_fighter_fell_off):
			fighter.fell_off.connect(_on_fighter_fell_off)
		if not fighter.returned.is_connected(_on_fighter_returned):
			fighter.returned.connect(_on_fighter_returned)
	if fighters.size() < 2:
		push_error("TurnManager: a match needs at least two armed fighters")
		_change_state(State.IDLE)
		return
	turn_number = 0
	_last_aim.clear()
	_pushes.clear()
	ai_controller.reset()
	var start: int = first_index
	if start < 0 or start >= fighters.size():
		start = rng.randi_range(0, fighters.size() - 1) if random_first_turn else 0
	match_started.emit(fighters)
	_begin_turn(start)


## Adds a fighter to the running match (the boss's mini clones). It takes turns, can be
## targeted and hit, and reports like the others.
func add_fighter(fighter: Fighter) -> void:
	if fighters.has(fighter) or fighter.get_weapon() == null:
		return
	fighters.append(fighter)
	if not fighter.defeated.is_connected(_on_fighter_defeated):
		fighter.defeated.connect(_on_fighter_defeated)
	if not fighter.fell_off.is_connected(_on_fighter_fell_off):
		fighter.fell_off.connect(_on_fighter_fell_off)
	if not fighter.returned.is_connected(_on_fighter_returned):
		fighter.returned.connect(_on_fighter_returned)


## Stops the match where it is (e.g. leaving to a menu).
func stop_match() -> void:
	_clear_projectiles()
	_change_state(State.IDLE)


## Human aim input. Angle in radians (0 = right, negative = up), power 0..1.
func set_aim(angle: float, power: float) -> void:
	if not is_accepting_aim():
		return
	_set_aim_internal(angle, power, true)


## Fires the current aim. Returns the spawned projectile, or null if not allowed now.
func fire() -> Projectile:
	if state != State.AIMING or current_fighter == null or projectile_scene == null:
		return null
	var shooter: Fighter = current_fighter
	var weapon: WeaponData = shooter.get_weapon()
	var projectile := projectile_scene.instantiate() as Projectile
	if projectile == null:
		push_error("TurnManager: projectile_scene root must use projectile.gd")
		return null
	projectile_parent.add_child(projectile)
	var velocity: Vector2 = Ballistics.launch_velocity(aim_angle, aim_power, weapon)
	projectile.launch(weapon, shooter, shooter.get_launch_global_position(), velocity, get_wind())
	# High throws hit harder (splash and split bolts inherit this too).
	projectile.damage_multiplier *= DamageCalculator.lob_multiplier(aim_angle)
	_last_aim[shooter.get_instance_id()] = Vector2(aim_angle, aim_power)
	_root_projectile = projectile
	_register_projectile(projectile)
	if shooter.is_ai_controlled and _ai_plan != null and _ai_plan.has_special_tap():
		projectile.schedule_special(_ai_plan.tap_time)
	_change_state(State.IN_FLIGHT)
	shot_fired.emit(shooter, projectile)
	return projectile


## Human mid-air tap. Returns true if the special fired.
func request_special_tap() -> bool:
	if state != State.IN_FLIGHT or _state_time < min_tap_delay:
		return false
	if not is_locally_controlled(current_fighter):
		return false
	if not is_instance_valid(_root_projectile):
		return false
	return _root_projectile.try_activate_special()


func is_accepting_aim() -> bool:
	return state == State.AIMING and is_locally_controlled(current_fighter)


## A human on this device plays this fighter (not the CPU, not the other device).
func is_locally_controlled(fighter: Fighter) -> bool:
	return fighter != null and not fighter.is_ai_controlled and not fighter.is_network_controlled


# --- Online play: moves from the other device -------------------------------------

## The other device's live aim for its fighter. Returns false if it is not that turn.
func apply_network_aim(angle: float, power: float) -> bool:
	if state != State.AIMING or current_fighter == null or not current_fighter.is_network_controlled:
		return false
	_set_aim_internal(angle, power, true)
	return true


## The other device's throw. The flight waits for set_network_flight_limit.
func apply_network_fire(angle: float, power: float) -> Projectile:
	if not apply_network_aim(angle, power):
		return null
	_network_time_limit = 0.0
	return fire()


## The other device's mid-air tap, at the thrower's exact flight time.
func apply_network_special(time: float) -> bool:
	if state != State.IN_FLIGHT or current_fighter == null or not current_fighter.is_network_controlled:
		return false
	if not is_instance_valid(_root_projectile) or _root_projectile.special_used:
		return false
	_root_projectile.schedule_special(time)
	return true


## Lets a network-controlled flight advance up to `time` (the thrower's progress).
func set_network_flight_limit(time: float) -> void:
	_network_time_limit = time
	for projectile: Projectile in _active_projectiles:
		if is_instance_valid(projectile):
			projectile.time_limit = time


## How far the current flight has got (largest flight_time in the air), for the thrower
## to report. -1 when nothing is flying.
func get_flight_clock() -> float:
	var clock := -1.0
	for projectile: Projectile in _active_projectiles:
		if is_instance_valid(projectile) and not projectile.is_resolved():
			clock = maxf(clock, projectile.flight_time)
	return clock


func is_match_running() -> bool:
	return state != State.IDLE and state != State.MATCH_OVER


func get_state() -> State:
	return state


func get_wind() -> float:
	if wind_system == null:
		return 0.0
	return wind_system.strength


func get_alive_fighters() -> Array[Fighter]:
	var alive: Array[Fighter] = []
	for fighter: Fighter in fighters:
		if is_instance_valid(fighter) and not fighter.is_defeated():
			alive.append(fighter)
	return alive


func get_active_projectiles() -> Array[Projectile]:
	_prune_projectiles()
	var live: Array[Projectile] = []
	live.append_array(_active_projectiles)
	return live


## The projectile a follow-camera should track: the launched one, else any live fragment.
func get_focus_projectile() -> Projectile:
	if is_instance_valid(_root_projectile) and not _root_projectile.is_resolved():
		return _root_projectile
	_prune_projectiles()
	if _active_projectiles.is_empty():
		return null
	return _active_projectiles[0]


## Seconds left to aim, or -1 when there is no limit / not aiming.
func get_turn_time_remaining() -> float:
	if turn_time_limit <= 0.0 or state != State.AIMING:
		return -1.0
	return maxf(0.0, turn_time_limit - _state_time)


## Predicted flight of the current aim (no collision). The aim dots pass
## include_wind = false: they show the calm-air path, so judging the wind is up to the player.
func get_preview_path(duration: float = 1.2, step: float = 1.0 / 30.0, include_wind: bool = true) -> PackedVector2Array:
	if current_fighter == null:
		return PackedVector2Array()
	var weapon: WeaponData = current_fighter.get_weapon()
	return Ballistics.sample_path(
		current_fighter.get_launch_global_position(),
		Ballistics.launch_velocity(aim_angle, aim_power, weapon),
		Ballistics.get_weapon_acceleration(weapon, get_wind() if include_wind else 0.0),
		duration,
		step
	)


# --- State machine --------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state == State.IDLE or state == State.MATCH_OVER:
		return
	_state_time += delta
	match state:
		State.TURN_START:
			if _state_time >= turn_start_delay:
				_enter_aiming()
		State.AIMING:
			_update_aiming()
		State.IN_FLIGHT:
			_update_flight()
		State.RESOLVING:
			# Knocked-back fighters finish tumbling (or falling and coming back) first.
			if _state_time >= resolve_delay and fighters_settled():
				_finish_resolution()
		State.INTERLUDE:
			if _state_time >= INTERLUDE_TIMEOUT:
				end_interlude()
		State.TURN_END:
			_advance_turn()


func _unhandled_input(event: InputEvent) -> void:
	if not handle_tap_input or state != State.IN_FLIGHT:
		return
	if _is_tap_event(event) and request_special_tap():
		get_viewport().set_input_as_handled()


func _change_state(new_state: State) -> void:
	if new_state == state:
		return
	var previous: State = state
	state = new_state
	_state_time = 0.0
	state_changed.emit(previous, new_state)


func _begin_turn(index: int) -> void:
	_current_index = index
	current_fighter = fighters[index]
	turn_number += 1
	_ai_plan = null
	_network_time_limit = INF
	_pushes.clear()
	if wind_system != null:
		wind_system.reroll(rng)
	_restore_aim(current_fighter)
	_change_state(State.TURN_START)
	turn_started.emit(current_fighter, turn_number)
	aim_changed.emit(current_fighter, aim_angle, aim_power)


func _enter_aiming() -> void:
	_change_state(State.AIMING)
	if current_fighter.is_ai_controlled:
		_prepare_ai_turn()


func _prepare_ai_turn() -> void:
	var profile: AIProfile = _get_ai_profile(current_fighter)
	_ai_think_time = maxf(profile.think_time, 0.01)
	var target: Fighter = ai_controller.choose_target(current_fighter, fighters)
	if target == null:
		return
	# Face first: facing mirrors the launch point the plan is solved from.
	current_fighter.face_toward(target.global_position)
	var space: PhysicsDirectSpaceState2D = current_fighter.get_world_2d().direct_space_state
	_ai_plan = ai_controller.plan_shot(current_fighter, target, get_wind(), profile, space)
	_ai_start_angle = aim_angle
	_ai_start_power = aim_power


func _update_aiming() -> void:
	if current_fighter.is_ai_controlled:
		if _ai_plan == null:
			fire()
			return
		var progress: float = clampf(_state_time / _ai_think_time, 0.0, 1.0)
		var eased: float = progress * progress * (3.0 - 2.0 * progress)
		_set_aim_internal(lerp_angle(_ai_start_angle, _ai_plan.angle, eased), lerpf(_ai_start_power, _ai_plan.power, eased), false)
		if progress >= 1.0:
			fire()
	elif is_locally_controlled(current_fighter) and turn_time_limit > 0.0 and _state_time >= turn_time_limit:
		fire()


func _update_flight() -> void:
	_prune_projectiles()
	if _active_projectiles.is_empty():
		_enter_resolving()
	elif _state_time >= max_flight_duration:
		push_warning("TurnManager: flight exceeded %.0fs, forcing resolution" % max_flight_duration)
		_clear_projectiles()
		_enter_resolving()


## The shot is over: throw every fighter it hit (all worked out from where everyone
## stood, so the order does not matter).
func _enter_resolving() -> void:
	_change_state(State.RESOLVING)
	var wind := Knockback.WIND_ACCEL * (wind_system.get_normalized() if wind_system != null else 0.0)
	var plans: Array[Array] = []
	for target: Fighter in _pushes:
		if not is_instance_valid(target):
			continue
		var entry: Dictionary = _pushes[target]
		var impulse: Vector2 = entry["impulse"]
		var knockout := target.is_defeated()
		var velocity := Knockback.launch_velocity(impulse, entry["damage"])
		if not knockout:
			velocity *= target.knockback_scale
		var others: Array[float] = []
		for other: Fighter in fighters:
			if other != target and is_instance_valid(other):
				others.append(other.position.x)
		var limit := Knockback.limits(target.home_position.x, target.position.x, others)
		if knockout:
			velocity = Knockback.knockout_velocity(velocity, signf(impulse.x))
			limit = Vector2(maxf(limit.x, target.position.x - Knockback.KO_MAX_DISTANCE), minf(limit.y, target.position.x + Knockback.KO_MAX_DISTANCE))
		var flight := Knockback.simulate(terrain_surface, target.position, velocity, wind, limit.x, limit.y)
		plans.append([target, flight, entry["spin"], knockout])
	_pushes.clear()
	for item: Array in plans:
		var target: Fighter = item[0]
		var flight: Dictionary = item[1]
		target.start_knockback(flight, item[2], item[3], terrain_surface)
		fighter_knocked_back.emit(target, flight["x"], flight["falls"])


## True when no fighter is still tumbling, falling or coming back.
func fighters_settled() -> bool:
	for fighter: Fighter in fighters:
		if is_instance_valid(fighter) and not fighter.is_settled():
			return false
	return true


func _finish_resolution() -> void:
	if _alive_duelists().size() > 1 and interlude.is_valid() and interlude.call(current_fighter):
		_change_state(State.INTERLUDE)
		return
	_end_turn_or_match()


## Ends the INTERLUDE: the turn ends (or the match, if someone is out).
func end_interlude() -> void:
	if state == State.INTERLUDE:
		_end_turn_or_match()


## Minions (the boss's mini clones) do not keep a match going.
func _alive_duelists() -> Array[Fighter]:
	return get_alive_fighters().filter(func(f: Fighter) -> bool: return not f.is_minion)


func _end_turn_or_match() -> void:
	var alive: Array[Fighter] = _alive_duelists()
	if alive.size() <= 1:
		var winner: Fighter = alive[0] if alive.size() == 1 else null
		_change_state(State.MATCH_OVER)
		match_over.emit(winner)
		return
	_change_state(State.TURN_END)
	turn_ended.emit(current_fighter)


func _advance_turn() -> void:
	if turn_picker.is_valid():
		var picked: int = turn_picker.call(_current_index)
		if picked >= 0 and picked < fighters.size():
			_begin_turn(picked)
			return
	var count: int = fighters.size()
	for offset in range(1, count + 1):
		var index: int = (_current_index + offset) % count
		if is_instance_valid(fighters[index]) and not fighters[index].is_defeated():
			_begin_turn(index)
			return
	_change_state(State.MATCH_OVER)
	match_over.emit(null)


# --- Helpers --------------------------------------------------------------------

func _set_aim_internal(angle: float, power: float, update_facing: bool) -> void:
	aim_angle = wrapf(angle, -PI, PI)
	aim_power = clampf(power, 0.0, 1.0)
	if update_facing and current_fighter != null:
		var direction_x: float = cos(aim_angle)
		if absf(direction_x) > 0.05:
			current_fighter.set_facing(direction_x > 0.0)
	aim_changed.emit(current_fighter, aim_angle, aim_power)


func _restore_aim(fighter: Fighter) -> void:
	var key: int = fighter.get_instance_id()
	if _last_aim.has(key):
		var saved: Vector2 = _last_aim[key]
		aim_angle = saved.x
		aim_power = saved.y
		fighter.set_facing(cos(aim_angle) >= 0.0)
		return
	var elevation: float = deg_to_rad(default_elevation_degrees)
	aim_angle = -elevation if fighter.facing_right else -PI + elevation
	aim_power = default_power


## The preset CPU fighters without their own ai_profile use.
func set_ai_difficulty(difficulty: AIProfile.Difficulty) -> void:
	default_ai_difficulty = difficulty
	_default_ai_profile = null


func _get_ai_profile(fighter: Fighter) -> AIProfile:
	if fighter.ai_profile != null:
		return fighter.ai_profile
	if _default_ai_profile == null:
		_default_ai_profile = AIProfile.create_preset(default_ai_difficulty)
	return _default_ai_profile


func _register_projectile(projectile: Projectile) -> void:
	_active_projectiles.append(projectile)
	if current_fighter != null and current_fighter.is_network_controlled:
		projectile.time_limit = _network_time_limit
	projectile.resolved.connect(_on_projectile_resolved)
	projectile.fragment_spawned.connect(_on_fragment_spawned)
	projectile.fighter_hit.connect(_on_projectile_fighter_hit)
	projectile.special_activated.connect(_on_projectile_special_activated)
	projectile.impacted.connect(_on_projectile_impacted)
	projectile.shockwave_emitted.connect(_on_projectile_shockwave)
	projectile_spawned.emit(projectile)


func _prune_projectiles() -> void:
	for i in range(_active_projectiles.size() - 1, -1, -1):
		if not is_instance_valid(_active_projectiles[i]):
			_active_projectiles.remove_at(i)


func _clear_projectiles() -> void:
	var pending: Array = _active_projectiles.duplicate()
	_active_projectiles.clear()
	_root_projectile = null
	for item in pending:
		var projectile := item as Projectile
		if not is_instance_valid(projectile) or projectile.is_resolved():
			continue
		if projectile.resolved.is_connected(_on_projectile_resolved):
			projectile.resolved.disconnect(_on_projectile_resolved)
		projectile.resolve()


func _disconnect_fighters() -> void:
	for fighter: Fighter in fighters:
		if not is_instance_valid(fighter):
			continue
		if fighter.defeated.is_connected(_on_fighter_defeated):
			fighter.defeated.disconnect(_on_fighter_defeated)
		if fighter.fell_off.is_connected(_on_fighter_fell_off):
			fighter.fell_off.disconnect(_on_fighter_fell_off)
		if fighter.returned.is_connected(_on_fighter_returned):
			fighter.returned.disconnect(_on_fighter_returned)


func _find_or_create_wind_system() -> WindSystem:
	for child in get_children():
		if child is WindSystem:
			return child as WindSystem
	var created := WindSystem.new()
	created.name = "WindSystem"
	add_child(created)
	return created


static func _is_tap_event(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		return mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	return event.is_action_pressed("ui_accept")


# --- Signal handlers ------------------------------------------------------------

func _on_projectile_resolved(projectile: Projectile) -> void:
	_active_projectiles.erase(projectile)
	if projectile == _root_projectile:
		_root_projectile = null
	projectile_resolved.emit(projectile)
	if state == State.IN_FLIGHT and _active_projectiles.is_empty():
		_enter_resolving()


func _on_fragment_spawned(_parent: Projectile, fragment: Projectile) -> void:
	_register_projectile(fragment)


func _on_projectile_fighter_hit(projectile: Projectile, target: Fighter, zone: String, damage: float) -> void:
	_record_push(projectile, target, zone, damage)
	fighter_hit.emit(target, projectile.shooter, damage, zone)


## Adds this hit's blow: its direction is the throw's own travel (or, for splash, away
## from the burst), weighted by the damage. See Knockback.launch_velocity.
func _record_push(projectile: Projectile, target: Fighter, zone: String, damage: float) -> void:
	if not is_instance_valid(target) or damage <= 0.0:
		return
	var blow := projectile.velocity
	if zone == DamageCalculator.ZONE_SPLASH:
		blow = target.get_hit_zone_global_position(DamageCalculator.ZONE_TORSO) - projectile.global_position
	if blow.length() < 0.001 and is_instance_valid(projectile.shooter) and projectile.shooter != target:
		blow = Vector2(target.global_position.x - projectile.shooter.global_position.x, 0.0)
	if blow.length() < 0.001:
		blow = Vector2(-1.0 if target.facing_right else 1.0, 0.0)
	var direction := blow.normalized()
	var entry: Dictionary = _pushes.get(target, {"impulse": Vector2.ZERO, "damage": 0.0, "spin": 0.0})
	entry["impulse"] = (entry["impulse"] as Vector2) + direction * damage
	entry["damage"] = float(entry["damage"]) + damage
	var side := signf(direction.x) if direction.x != 0.0 else (-1.0 if target.facing_right else 1.0)
	entry["spin"] = clampf(float(entry["spin"]) + Knockback.spin_for(zone, damage, side), -Knockback.MAX_SPIN, Knockback.MAX_SPIN)
	_pushes[target] = entry


func _on_projectile_special_activated(projectile: Projectile, special_type: int) -> void:
	special_activated.emit(projectile.shooter, projectile, special_type)


func _on_projectile_impacted(projectile: Projectile, hit: ProjectileHit) -> void:
	projectile_impacted.emit(projectile, hit)


func _on_projectile_shockwave(_projectile: Projectile, center: Vector2, radius: float) -> void:
	shockwave_triggered.emit(center, radius)


func _on_fighter_defeated(fighter: Fighter) -> void:
	fighter_defeated.emit(fighter)


func _on_fighter_fell_off(fighter: Fighter) -> void:
	fighter_fell.emit(fighter)


func _on_fighter_returned(fighter: Fighter) -> void:
	var dealt := fighter.apply_damage(Knockback.FALL_DAMAGE, DamageCalculator.ZONE_FALL)
	fighter_hit.emit(fighter, null, dealt, DamageCalculator.ZONE_FALL)
