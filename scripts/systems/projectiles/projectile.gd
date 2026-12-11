class_name Projectile
extends Node2D
## A thrown weapon in flight.
##
## Movement is integrated manually with Ballistics (gravity + wind) and swept
## against the physics world every tick with a circle shape cast, so fast shots
## cannot tunnel through hitboxes. Fighter hitboxes are Area2D nodes carrying a
## `hit_zone` meta; any other solid collider counts as terrain.
##
## The weapon's mid-air special is a WeaponSpecial strategy (see SpecialFactory),
## triggered by try_activate_special() (player tap) or schedule_special() (AI).

signal special_activated(projectile: Projectile, special_type: int)
signal impacted(projectile: Projectile, hit: ProjectileHit)
signal fighter_hit(projectile: Projectile, fighter: Fighter, zone: String, damage: float)
signal shockwave_emitted(projectile: Projectile, center: Vector2, radius: float)
signal fragment_spawned(projectile: Projectile, fragment: Projectile)
signal resolved(projectile: Projectile)

## Distance from the launch point before the projectile can hit its own shooter.
const SELF_CLEAR_DISTANCE: float = 80.0
const MAX_SWEEP_ATTEMPTS: int = 4
const MAX_QUERY_RESULTS: int = 16

@export var hit_radius: float = 10.0
@export_flags_2d_physics var collision_mask: int = 1
## Leaving this rectangle (global coordinates) counts as a miss.
@export var world_bounds: Rect2 = Rect2(-3000.0, -20000.0, 9000.0, 21600.0)
@export var max_flight_time: float = 15.0
## Multiplier on WeaponData.spin_speed (rad/s) for the visual spin.
@export var spin_scale: float = 1.0

var weapon: WeaponData
## This throw's colors (art and bursts). They copy the weapon's, except that
## a `random_color` weapon rolls a fresh hue on every launch.
var primary_color: Color = Color.WHITE
var accent_color: Color = Color.WHITE
## Online lockstep: flight_time never advances past this. The watching device raises it
## as the thrower's device reports progress, so a mid-air tap replays at the same moment.
var time_limit: float = INF
var shooter: Fighter
var special: WeaponSpecial
var velocity: Vector2 = Vector2.ZERO
var gravity_scale: float = 1.0
## Wind acceleration (px/s^2) captured at launch; wind is constant for a turn.
var wind_strength: float = 0.0
## How strongly wind affects this projectile (VERTICAL_DROP sets it to 0).
var wind_factor: float = 1.0
## While > 0, gravity and wind are ignored (DASH_BOOST).
var gravity_suspend_time: float = 0.0
var damage_multiplier: float = 1.0
var is_fragment: bool = false
var flight_time: float = 0.0
var special_used: bool = false
## Flight time at which to trigger the special automatically (AI); < 0 = none.
var scheduled_special_time: float = -1.0
## Optional override for TRIPLE_SPLIT fragments (defaults to mini_bolt.tscn).
var fragment_scene: PackedScene

var _origin: Vector2 = Vector2.ZERO
var _ignore_shooter: bool = true
var _resolved: bool = false
var _ignored_rids: Array[RID] = []
var _shape: CircleShape2D = CircleShape2D.new()
var _query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
const WeaponArt = preload("res://scripts/fx/weapon_art.gd")
## Consecutive random throws step at least this far around the hue wheel.
const MIN_HUE_STEP: float = 0.18
static var _last_hue: float = randf()
var _visual: WeaponArt
var _colors_weapon: WeaponData
## Where the projectile was at the start of the current physics tick. The flight moves
## 60 times a second; on faster screens the art is drawn between the last two ticks
## (render_position), so it glides at 120 FPS too. Drawing only: the flight itself, hits
## and online play never see it.
var _tick_from := Vector2.ZERO
var _has_tick_from := false


func _ready() -> void:
	_shape.radius = hit_radius
	_query.shape = _shape
	_query.collide_with_areas = true
	_query.collide_with_bodies = true
	_query.collision_mask = collision_mask
	_visual = get_node_or_null("Visual") as WeaponArt
	_apply_weapon_visuals()


## Starts the flight. Call after the projectile has been added to the scene tree.
func launch(p_weapon: WeaponData, p_shooter: Fighter, origin: Vector2, initial_velocity: Vector2, wind: float) -> void:
	weapon = p_weapon
	shooter = p_shooter
	velocity = initial_velocity
	wind_strength = wind
	gravity_scale = 1.0
	if p_weapon != null:
		gravity_scale = p_weapon.gravity_scale
	_origin = origin
	global_position = origin
	_has_tick_from = false
	flight_time = 0.0
	if not is_fragment:
		special = SpecialFactory.create(p_weapon)
	_roll_colors()
	if is_node_ready():
		_apply_weapon_visuals()


## Picks this throw's colors from the weapon (a new random hue for random_color).
func _roll_colors() -> void:
	_colors_weapon = weapon
	if weapon == null:
		return
	primary_color = weapon.primary_color
	accent_color = weapon.accent_color
	if weapon.random_color:
		_last_hue = fposmod(_last_hue + randf_range(MIN_HUE_STEP, 1.0 - MIN_HUE_STEP), 1.0)
		primary_color = hue_primary(_last_hue)
		accent_color = hue_accent(_last_hue)


## Palette for `random_color` weapons, shared with the aim preview.
static func hue_primary(hue: float) -> Color:
	return Color.from_hsv(hue, 0.74, 0.95)


static func hue_accent(hue: float) -> Color:
	return Color.from_hsv(hue, 0.42, 1.0)


## Current constant acceleration (zero while a dash suspends gravity).
func get_acceleration() -> Vector2:
	if gravity_suspend_time > 0.0:
		return Vector2.ZERO
	return Ballistics.get_acceleration(gravity_scale, wind_strength * wind_factor)


func get_special_type() -> int:
	if weapon == null:
		return -1
	return weapon.special_type


func can_activate_special() -> bool:
	return not _resolved and not is_fragment and not special_used and special != null and special.can_activate(self)


## Player tap: triggers the weapon special once. Returns true if it fired.
func try_activate_special() -> bool:
	scheduled_special_time = -1.0
	if not can_activate_special():
		return false
	special_used = true
	special_activated.emit(self, special.get_special_type())
	special.activate(self)
	return true


## AI tap: trigger the special exactly when flight_time reaches `time`.
func schedule_special(time: float) -> void:
	scheduled_special_time = time


func is_resolved() -> bool:
	return _resolved


## Ends the flight (hit, miss or split) and frees the node.
func resolve() -> void:
	if _resolved:
		return
	_resolved = true
	set_physics_process(false)
	set_process(false)
	resolved.emit(self)
	queue_free()


func report_fighter_hit(fighter: Fighter, zone: String, damage: float) -> void:
	fighter_hit.emit(self, fighter, zone, damage)


## Spawns a child projectile (TRIPLE_SPLIT) sharing this one's weapon, shooter and wind.
func spawn_fragment(scene: PackedScene, fragment_velocity: Vector2, fragment_damage_multiplier: float) -> Projectile:
	if scene == null:
		push_error("Projectile.spawn_fragment: no fragment scene")
		return null
	var fragment := scene.instantiate() as Projectile
	if fragment == null:
		push_error("Projectile.spawn_fragment: fragment scene root must use projectile.gd")
		return null
	fragment.is_fragment = true
	var container: Node = get_parent()
	if container == null:
		container = self
	container.add_child(fragment)
	fragment.launch(weapon, shooter, global_position, fragment_velocity, wind_strength)
	fragment.gravity_scale = gravity_scale
	fragment.wind_factor = wind_factor
	fragment.damage_multiplier = fragment_damage_multiplier
	fragment.world_bounds = world_bounds
	fragment.max_flight_time = max_flight_time
	fragment.flight_time = flight_time
	fragment._origin = _origin
	fragment._ignore_shooter = _ignore_shooter
	fragment._ignored_rids.append_array(_ignored_rids)
	fragment_spawned.emit(self, fragment)
	return fragment


## Visual cue for an armed special (SHOCKWAVE_BOUNCE).
func set_armed(armed: bool) -> void:
	modulate = Color(1.4, 1.4, 1.4, 1.0) if armed else Color.WHITE


func _process(delta: float) -> void:
	if weapon == null or _visual == null:
		return
	var spin_direction: float = -1.0 if velocity.x < 0.0 else 1.0
	_visual.rotation += weapon.spin_speed * spin_scale * spin_direction * delta
	_visual.position = to_local(render_position())


## Where to draw the projectile this frame: between where it was at the start of this
## physics tick and where it is now, by how far the frame is into the next tick.
func render_position() -> Vector2:
	if not _has_tick_from or _resolved:
		return global_position
	return _tick_from.lerp(global_position, Engine.get_physics_interpolation_fraction())


func _physics_process(delta: float) -> void:
	_tick_from = global_position
	_has_tick_from = true
	if _resolved or weapon == null:
		return
	var remaining: float = minf(delta, time_limit - flight_time)
	if remaining <= 0.0:
		return
	if scheduled_special_time >= 0.0 and not special_used:
		var lead: float = scheduled_special_time - flight_time
		if lead <= remaining:
			# Split the tick so a scheduled (AI) tap lands at the exact planned time.
			if lead > 0.0:
				if _advance(lead):
					return
				remaining -= lead
			try_activate_special()
			if _resolved:
				return
	_advance(remaining)


## Moves the projectile for `duration` seconds. Returns true if an impact interrupted it.
func _advance(duration: float) -> bool:
	var remaining: float = duration
	while remaining > 0.0 and not _resolved:
		var segment: float = remaining
		var suspended: bool = gravity_suspend_time > 0.0
		if suspended:
			segment = minf(segment, gravity_suspend_time)
		var interrupted: bool = _integrate(segment, get_acceleration())
		if suspended:
			gravity_suspend_time = maxf(0.0, gravity_suspend_time - segment)
		remaining -= segment
		if interrupted:
			return true
	return _resolved


func _integrate(dt: float, acceleration: Vector2) -> bool:
	var from: Vector2 = global_position
	var to: Vector2 = Ballistics.position_at(from, velocity, acceleration, dt)
	var motion: Vector2 = to - from
	var hit: ProjectileHit = _sweep(from, motion)
	if hit == null:
		global_position = to
		velocity = Ballistics.velocity_at(velocity, acceleration, dt)
		flight_time += dt
		_update_self_clearance()
		if flight_time >= max_flight_time or not world_bounds.has_point(global_position):
			resolve()
			return true
		return false
	var contact_time: float = dt * hit.travel_fraction
	global_position = hit.safe_position
	velocity = Ballistics.velocity_at(velocity, acceleration, contact_time)
	flight_time += contact_time
	_handle_hit(hit)
	return true


func _sweep(from: Vector2, motion: Vector2) -> ProjectileHit:
	if not is_inside_tree() or motion.is_zero_approx():
		return null
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	for _attempt in MAX_SWEEP_ATTEMPTS:
		_query.exclude = _build_exclusions()
		_query.transform = Transform2D(0.0, from)
		_query.motion = motion
		var fractions: PackedFloat32Array = space.cast_motion(_query)
		if fractions.size() < 2 or fractions[1] >= 1.0:
			return null
		var contact: Vector2 = from + motion * fractions[1]
		_query.transform = Transform2D(0.0, contact)
		_query.motion = Vector2.ZERO
		var results: Array[Dictionary] = space.intersect_shape(_query, MAX_QUERY_RESULTS)
		var hit: ProjectileHit = _classify(results, contact)
		if hit == null and results.is_empty():
			# The cast reported contact but the overlap test found nothing: stop rather than tunnel.
			hit = ProjectileHit.new()
			hit.position = contact
		if hit != null:
			hit.safe_position = from + motion * fractions[0]
			hit.travel_fraction = fractions[1]
			hit.normal = _contact_normal(space, hit, motion)
			return hit
		# Only colliders we don't care about (e.g. non-hitbox areas): ignore them and sweep again.
		for result: Dictionary in results:
			var rid: RID = result.get("rid", RID())
			if rid.is_valid() and not _ignored_rids.has(rid):
				_ignored_rids.append(rid)
	return null


func _classify(results: Array[Dictionary], contact: Vector2) -> ProjectileHit:
	var best_area: Area2D = null
	var best_distance: float = INF
	var terrain: Object = null
	for result: Dictionary in results:
		var collider: Object = result.get("collider")
		if collider == null:
			continue
		if collider is Area2D:
			if DamageCalculator.get_zone_from_collider(collider) == "":
				continue
			var area := collider as Area2D
			var distance: float = area.global_position.distance_squared_to(contact)
			if distance < best_distance:
				best_distance = distance
				best_area = area
		elif terrain == null:
			terrain = collider
	if best_area != null:
		# Which part did it really touch? The outline the ball meets, not the nearest centre.
		var fighter := DamageCalculator.find_fighter(best_area)
		if fighter != null:
			var zone := fighter.zone_at(contact, hit_radius + 1.5)
			for box: Area2D in fighter.get_hitboxes():
				if zone != "" and DamageCalculator.get_zone_from_collider(box) == zone:
					best_area = box
	if best_area == null and terrain == null:
		return null
	var hit := ProjectileHit.new()
	hit.position = contact
	if best_area != null:
		# Hitboxes win over terrain so feet touching the ground still count as a limb hit.
		hit.collider = best_area
		hit.zone = DamageCalculator.get_zone_from_collider(best_area)
		hit.fighter = DamageCalculator.find_fighter(best_area)
	else:
		hit.collider = terrain
	return hit


func _contact_normal(space: PhysicsDirectSpaceState2D, hit: ProjectileHit, motion: Vector2) -> Vector2:
	if hit.fighter == null:
		var rest: Dictionary = space.get_rest_info(_query)
		var normal: Vector2 = rest.get("normal", Vector2.ZERO)
		if not normal.is_zero_approx():
			return normal.normalized()
	return -motion.normalized()


func _handle_hit(hit: ProjectileHit) -> void:
	impacted.emit(self, hit)
	if special != null and special.on_impact(self, hit):
		return
	if hit.fighter != null and weapon != null:
		var damage := DamageCalculator.direct_hit_damage(shooter, hit.fighter, weapon.base_damage * damage_multiplier, hit.zone)
		var dealt: float = hit.fighter.apply_damage(damage, hit.zone)
		report_fighter_hit(hit.fighter, hit.zone, dealt)
	resolve()


func _build_exclusions() -> Array[RID]:
	var rids: Array[RID] = []
	rids.append_array(_ignored_rids)
	if _ignore_shooter and is_instance_valid(shooter):
		rids.append_array(shooter.get_hitbox_rids())
	# Throws pass through the thrower's allies (the boss and his mini clones).
	if is_instance_valid(shooter) and shooter.team >= 0:
		for node in get_tree().get_nodes_in_group(Fighter.GROUP):
			var ally := node as Fighter
			if ally != null and shooter.is_ally(ally):
				rids.append_array(ally.get_hitbox_rids())
	return rids


func _update_self_clearance() -> void:
	if _ignore_shooter and global_position.distance_to(_origin) > SELF_CLEAR_DISTANCE:
		_ignore_shooter = false


func _apply_weapon_visuals() -> void:
	if weapon == null:
		return
	if _colors_weapon != weapon:
		_roll_colors()
	if _visual != null:
		_visual.weapon = weapon
		_visual.primary_color = primary_color
		_visual.accent_color = accent_color
		_visual.clone_character = shooter.character_data if is_instance_valid(shooter) else null
