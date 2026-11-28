class_name DebugAimInput
extends Node2D
## TEMPORARY keyboard aiming + dotted preview so the Milestone 2 systems are
## playable before the Milestone 3 drag-to-aim HUD exists. It only talks to
## TurnManager's public API; delete this node once the real HUD drives it.
##
## Up/Down: elevation | Left/Right: power | F: flip direction
## Space/Enter: fire, then Space/Enter/click mid-air to trigger the special.

const MIN_ELEVATION_DEGREES := -80.0
const MAX_ELEVATION_DEGREES := 89.5

@export var turn_manager: TurnManager
@export var elevation_speed_degrees: float = 70.0
@export var power_speed: float = 0.6
@export var preview_duration: float = 0.9
@export var dot_color: Color = Color(1.0, 1.0, 1.0, 0.85)


func _process(delta: float) -> void:
	queue_redraw()
	if turn_manager == null or not turn_manager.is_accepting_aim():
		return
	var fighter: Fighter = turn_manager.current_fighter
	var direction: Vector2 = Vector2.from_angle(turn_manager.aim_angle)
	var side: float = 1.0 if fighter.facing_right else -1.0
	var elevation: float = atan2(-direction.y, absf(direction.x))
	var power: float = turn_manager.aim_power
	var changed: bool = false
	if Input.is_key_pressed(KEY_UP):
		elevation += deg_to_rad(elevation_speed_degrees) * delta
		changed = true
	if Input.is_key_pressed(KEY_DOWN):
		elevation -= deg_to_rad(elevation_speed_degrees) * delta
		changed = true
	if Input.is_key_pressed(KEY_RIGHT):
		power += power_speed * delta
		changed = true
	if Input.is_key_pressed(KEY_LEFT):
		power -= power_speed * delta
		changed = true
	if changed:
		elevation = clampf(elevation, deg_to_rad(MIN_ELEVATION_DEGREES), deg_to_rad(MAX_ELEVATION_DEGREES))
		power = clampf(power, Ballistics.MIN_POWER, 1.0)
		turn_manager.set_aim(atan2(-sin(elevation), side * cos(elevation)), power)


func _unhandled_input(event: InputEvent) -> void:
	if turn_manager == null or not turn_manager.is_accepting_aim():
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo and key_event.keycode == KEY_F:
		turn_manager.set_aim(PI - turn_manager.aim_angle, turn_manager.aim_power)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		turn_manager.fire()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	if turn_manager == null or turn_manager.state != TurnManager.State.AIMING:
		return
	var points: PackedVector2Array = turn_manager.get_preview_path(preview_duration, 1.0 / 20.0)
	var count: int = points.size()
	for i in count:
		var alpha: float = 1.0 - float(i) / float(maxi(count, 1))
		draw_circle(to_local(points[i]), 4.0, Color(dot_color, dot_color.a * alpha))
