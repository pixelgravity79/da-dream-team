class_name TrajectoryPreview
extends Node2D
## Dotted flight preview for the current aim.
##
## Samples TurnManager.get_preview_path so the dots use the same ballistics as a real shot.

@export var turn_manager: TurnManager
@export var drag_aim: DragAimController


func _ready() -> void:
	z_index = 4
	_resolve_nodes()


func _process(_delta: float) -> void:
	var aiming := turn_manager != null and turn_manager.state == TurnManager.State.AIMING and turn_manager.current_fighter != null
	visible = aiming
	if aiming:
		queue_redraw()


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
		fill = weapon.primary_color.lerp(Color.WHITE, 0.4)
	var points := turn_manager.get_preview_path(_duration(), 1.0 / 18.0)
	var count := points.size()
	for i in range(1, count):
		var fade := 1.0 - float(i) / float(maxi(count - 1, 1))
		var radius := lerpf(7.0, 3.2, float(i) / float(maxi(count - 1, 1)))
		var point := to_local(points[i])
		draw_circle(point, radius + 2.2, Color(0.05, 0.07, 0.1, 0.72 * fade))
		draw_circle(point, radius, Color(fill, 0.95 * fade))
	_draw_arrow(launch, fill)
	_draw_rubber_band(launch, fill)


func _draw_arrow(launch: Vector2, fill: Color) -> void:
	var direction := Vector2.from_angle(turn_manager.aim_angle)
	var length := 40.0 + turn_manager.aim_power * 72.0
	var tip := launch + direction * length
	draw_line(launch, tip, Color(0.05, 0.07, 0.1, 0.9), 7.0, true)
	draw_line(launch, tip, fill, 3.5, true)
	var side := direction.orthogonal()
	draw_colored_polygon(PackedVector2Array([
		tip + direction * 16.0,
		tip - direction * 2.0 + side * 9.0,
		tip - direction * 2.0 - side * 9.0,
	]), Color(0.05, 0.07, 0.1, 0.95))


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
