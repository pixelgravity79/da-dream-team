class_name TrajectoryPreview
extends Node2D
## Dotted flight preview for the current aim.
##
## Samples TurnManager.get_preview_path so the dots use the same ballistics as a real shot,
## but in calm air: the wind is left out, so players have to aim into it themselves.
## The aim pointer is the fighter's own weapon, held out along the aim; it sits farther
## from the hand at higher power. A `random_color` weapon cycles hues while aiming.

const WeaponArt = preload("res://scripts/fx/weapon_art.gd")
## Pointer distance from the launch point: base + power * reach (px).
const MARKER_BASE := 40.0
const MARKER_REACH := 72.0
const MARKER_SCALE := 1.2
## Hue cycles per second for random-color weapons ("slot machine" shimmer).
const HUE_CYCLE_SPEED := 0.6
## In wind the dots flutter: blown downwind and bobbing, rippling along the path. The
## furthest dot moves up to this many px at full wind. Drawing only; the shot is unchanged.
const WIND_FLUTTER_PX := 48.0
## How fast the flutter ripples (radians per second).
const FLUTTER_SPEED := 5.0
## The dots only cover the rising part of the arc, stopping short of the top, so players
## see direction and power but not where the throw comes down.
const PREVIEW_APEX_FRACTION := 0.85
const MIN_PREVIEW_SECONDS := 0.3
const MAX_PREVIEW_SECONDS := 1.1

@export var turn_manager: TurnManager

## Ground is on physics layer 1 (the arena's StaticBody2D).
const GROUND_MASK := 1

var _marker: WeaponArt
var _time := 0.0
## The dots for this frame: the predicted path, cut off where it meets the ground.
var _path := PackedVector2Array()


func _ready() -> void:
	z_index = 4
	_resolve_nodes()
	_marker = WeaponArt.new()
	_marker.name = "WeaponMarker"
	add_child(_marker)


func _process(delta: float) -> void:
	_time += delta
	refresh()


## Syncs visibility, the weapon pointer and the dots with the current aim.
## Runs every frame; call it directly to sync mid-frame.
func refresh() -> void:
	var aiming := turn_manager != null and turn_manager.state == TurnManager.State.AIMING and turn_manager.current_fighter != null
	visible = aiming
	if aiming:
		_path = _clip_to_ground(turn_manager.get_preview_path(_duration(), 1.0 / 18.0, false))
		_update_marker()
		queue_redraw()


## Stops the path at the first point where it meets the ground (cliffs and spires included), so
## players can see a shot that would hit a cliff or spire. Fighters are not detected.
func _clip_to_ground(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 2 or not is_inside_tree():
		return points
	var space := get_world_2d().direct_space_state
	var clipped := PackedVector2Array([points[0]])
	for i in range(1, points.size()):
		var query := PhysicsRayQueryParameters2D.create(points[i - 1], points[i], GROUND_MASK)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			clipped.append(hit["position"])
			return clipped
		clipped.append(points[i])
	return clipped


## Number of dots drawn this frame (the path after clipping at the ground).
func visible_point_count() -> int:
	return _path.size()


## The weapon currently shown as the aim pointer (null when nothing is aimed).
func get_marker_weapon() -> WeaponData:
	return _marker.weapon if _marker != null else null


func _update_marker() -> void:
	var fighter := turn_manager.current_fighter
	var weapon := fighter.get_weapon()
	if _marker.weapon != weapon:
		_marker.weapon = weapon
	_marker.clone_character = fighter.character_data
	if weapon == null:
		return
	if weapon.random_color:
		var hue := fposmod(_time * HUE_CYCLE_SPEED, 1.0)
		_marker.primary_color = Projectile.hue_primary(hue)
		_marker.accent_color = Projectile.hue_accent(hue)
	var direction := Vector2.from_angle(turn_manager.aim_angle)
	var tip := fighter.get_launch_global_position() + direction * (MARKER_BASE + turn_manager.aim_power * MARKER_REACH)
	_marker.position = to_local(tip)
	# Upright and readable: mirror when aiming left, with a small idle sway.
	var mirror := -1.0 if direction.x < 0.0 else 1.0
	_marker.scale = Vector2(mirror, 1.0) * MARKER_SCALE
	_marker.rotation = sin(_time * 3.2) * 0.14


func point_count() -> int:
	if turn_manager == null or turn_manager.current_fighter == null:
		return 0
	return turn_manager.get_preview_path(_duration(), 1.0 / 18.0, false).size()


## The dots drawn this frame (world positions), after clipping at the ground.
func get_dots() -> PackedVector2Array:
	return _path


## Where each dot is drawn right now: the calm-air path plus the wind's flutter.
func get_drawn_dots() -> PackedVector2Array:
	var drawn := _path.duplicate()
	var count := point_count()
	for i in drawn.size():
		drawn[i] += dot_offset(i, count)
	return drawn


## The wind's push on dot `index` of `count`: downwind by up to WIND_FLUTTER_PX (more
## for stronger wind and for dots further along), pulsing, with a small up-down bob.
func dot_offset(index: int, count: int) -> Vector2:
	var wind := turn_manager.wind_system if turn_manager != null else null
	if wind == null or wind.level == 0:
		return Vector2.ZERO
	var fraction := absf(float(wind.level)) / float(maxi(wind.levels, 1))
	var along := pow(float(index) / float(maxi(count - 1, 1)), 1.2)
	var reach := WIND_FLUTTER_PX * fraction * along
	var push := 0.55 + 0.45 * sin(_time * FLUTTER_SPEED - float(index) * 0.6)
	var bob := 0.25 * sin(_time * FLUTTER_SPEED * 1.7 + float(index) * 1.1)
	return Vector2(signf(wind.strength) * reach * push, reach * bob)


func _draw() -> void:
	if turn_manager == null or turn_manager.current_fighter == null:
		return
	if turn_manager.state != TurnManager.State.AIMING:
		return
	var fighter := turn_manager.current_fighter
	var weapon := fighter.get_weapon()
	var fill := Color(1, 1, 1)
	if weapon != null:
		# The marker carries the live color (cycling for random-color weapons).
		var base := _marker.primary_color if _marker != null and _marker.weapon == weapon else weapon.primary_color
		fill = base.lerp(Color.WHITE, 0.4)
	# Fade and size follow the full path length, so a clipped path just stops early.
	var count := point_count()
	for i in range(1, _path.size()):
		var fade := 1.0 - float(i) / float(maxi(count - 1, 1))
		var radius := lerpf(7.0, 3.2, float(i) / float(maxi(count - 1, 1)))
		var point := to_local(_path[i] + dot_offset(i, count))
		draw_circle(point, radius + 2.2, Color(0.05, 0.07, 0.1, 0.72 * fade))
		draw_circle(point, radius, Color(fill, 0.95 * fade))


func _duration() -> float:
	var fighter := turn_manager.current_fighter
	var weapon := fighter.get_weapon()
	var velocity := Ballistics.launch_velocity(turn_manager.aim_angle, turn_manager.aim_power, weapon)
	var acceleration := Ballistics.get_weapon_acceleration(weapon, 0.0)
	var apex := Ballistics.get_apex_time(velocity, acceleration)
	if apex <= 0.0:
		return 0.45
	return clampf(apex * PREVIEW_APEX_FRACTION, MIN_PREVIEW_SECONDS, MAX_PREVIEW_SECONDS)


func _resolve_nodes() -> void:
	var node: Node = self
	while node != null:
		if turn_manager == null:
			turn_manager = node.get_node_or_null("TurnManager") as TurnManager
		if turn_manager != null:
			return
		node = node.get_parent()
