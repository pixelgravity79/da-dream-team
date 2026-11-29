class_name TrajectoryPreview
extends Node2D
## Dotted flight preview for the current aim.
##
## Samples TurnManager.get_preview_path so the dots use the same ballistics as a real shot.
## The aim pointer is the fighter's own weapon, held out along the aim; it sits farther
## from the hand at higher power. A `random_color` weapon cycles hues while aiming.

const WeaponArt = preload("res://scripts/fx/weapon_art.gd")
## Pointer distance from the launch point: base + power * reach (px).
const MARKER_BASE := 40.0
const MARKER_REACH := 72.0
const MARKER_SCALE := 1.2
## Hue cycles per second for random-color weapons ("slot machine" shimmer).
const HUE_CYCLE_SPEED := 0.6

@export var turn_manager: TurnManager
@export var drag_aim: DragAimController

var _marker: WeaponArt
var _time := 0.0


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
		_update_marker()
		queue_redraw()


## The weapon currently shown as the aim pointer (null when nothing is aimed).
func get_marker_weapon() -> WeaponData:
	return _marker.weapon if _marker != null else null


func _update_marker() -> void:
	var fighter := turn_manager.current_fighter
	var weapon := fighter.get_weapon()
	if _marker.weapon != weapon:
		_marker.weapon = weapon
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
	return turn_manager.get_preview_path(_duration(), 1.0 / 18.0).size()


func _draw() -> void:
	if turn_manager == null or turn_manager.current_fighter == null:
		return
	if turn_manager.state != TurnManager.State.AIMING:
		return
	var fighter := turn_manager.current_fighter
	var weapon := fighter.get_weapon()
	var launch := to_local(fighter.get_launch_global_position())
	var fill := Color(1, 1, 1)
	if weapon != null:
		# The marker carries the live color (cycling for random-color weapons).
		var base := _marker.primary_color if _marker != null and _marker.weapon == weapon else weapon.primary_color
		fill = base.lerp(Color.WHITE, 0.4)
	var points := turn_manager.get_preview_path(_duration(), 1.0 / 18.0)
	var count := points.size()
	for i in range(1, count):
		var fade := 1.0 - float(i) / float(maxi(count - 1, 1))
		var radius := lerpf(7.0, 3.2, float(i) / float(maxi(count - 1, 1)))
		var point := to_local(points[i])
		draw_circle(point, radius + 2.2, Color(0.05, 0.07, 0.1, 0.72 * fade))
		draw_circle(point, radius, Color(fill, 0.95 * fade))
	_draw_rubber_band(launch, fill)


func _draw_rubber_band(launch: Vector2, fill: Color) -> void:
	if drag_aim == null or not drag_aim.drag_active:
		return
	var zoom := 1.0
	var camera := get_viewport().get_camera_2d()
	if camera != null and camera.zoom.x != 0.0:
		zoom = camera.zoom.x
	var reach := drag_aim.max_drag_px / zoom
	draw_arc(launch, reach, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 2.0, true)
	var band := drag_aim.get_drag_world()
	if band.length() < 4.0:
		return
	var shown := band.limit_length(reach)
	draw_line(launch, launch + shown, Color(0.05, 0.07, 0.1, 0.85), 5.0, true)
	draw_line(launch, launch + shown, Color(fill, 0.95), 2.5, true)
	draw_circle(launch + shown, 6.0, Color(0.05, 0.07, 0.1, 0.9))
	draw_circle(launch + shown, 3.5, Color.WHITE)


func _duration() -> float:
	var fighter := turn_manager.current_fighter
	var weapon := fighter.get_weapon()
	var velocity := Ballistics.launch_velocity(turn_manager.aim_angle, turn_manager.aim_power, weapon)
	var acceleration := Ballistics.get_weapon_acceleration(weapon, turn_manager.get_wind())
	var apex := Ballistics.get_apex_time(velocity, acceleration)
	if apex <= 0.0:
		return 0.75
	return clampf(apex * 2.1, 0.45, 2.2)


func _resolve_nodes() -> void:
	var node: Node = self
	while node != null:
		if turn_manager == null:
			turn_manager = node.get_node_or_null("TurnManager") as TurnManager
		if drag_aim == null:
			drag_aim = node.get_node_or_null("DragAim") as DragAimController
		if turn_manager != null and drag_aim != null:
			return
		node = node.get_parent()
