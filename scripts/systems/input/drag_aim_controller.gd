class_name DragAimController
extends Node
## Drag-to-aim for the human fighter on the current turn.
##
## Press and drag with the mouse or a finger. The drag direction is the shot
## direction (0 = right, negative = up) and the drag length is power. Release
## fires through TurnManager. Mid-air taps are left unhandled so TurnManager
## can trigger the weapon special.

const DEFAULT_MAX_DRAG_PX := 260.0
const DEFAULT_COMMIT_DRAG_PX := 18.0
const MIN_ELEVATION_DEGREES := -80.0
const MAX_ELEVATION_DEGREES := 89.0
const NO_POINTER := -100
const MOUSE_POINTER := -1

@export var turn_manager: TurnManager
@export var max_drag_px: float = DEFAULT_MAX_DRAG_PX
@export var commit_drag_px: float = DEFAULT_COMMIT_DRAG_PX

var drag_active: bool = false
var drag_screen: Vector2 = Vector2.ZERO

var _origin: Vector2 = Vector2.ZERO
var _active_pointer: int = NO_POINTER


func _ready() -> void:
	_resolve_turn_manager()
	# Smaller screens get a shorter drag for full power, unless the scene set its own.
	if is_equal_approx(max_drag_px, DEFAULT_MAX_DRAG_PX):
		max_drag_px = DeviceProfile.drag_reach_px()


## Angle (radians) in x and power (0..1) in y. Power is negative when `drag_px` is too small to aim.
static func aim_from_drag(drag_px: Vector2, max_drag_px: float = DEFAULT_MAX_DRAG_PX) -> Vector2:
	var length := drag_px.length()
	if length < 1.0 or max_drag_px <= 0.0:
		return Vector2(0.0, -1.0)
	var power := clampf(length / max_drag_px, Ballistics.MIN_POWER, 1.0)
	return Vector2(clamp_elevation(drag_px.angle()), power)


static func is_commit_drag(drag_px: Vector2, commit_drag_px: float = DEFAULT_COMMIT_DRAG_PX) -> bool:
	return drag_px.length() >= commit_drag_px


## Clamps a Godot angle so elevation stays inside the playable window.
## Elevation is measured upward from the horizontal; the returned angle still uses Godot's Y-down convention.
## Side comes from which half of the circle the angle sits in, not from cos(), so a pure vertical drag does not flip from float error.
static func clamp_elevation(angle: float) -> float:
	var direction := Vector2.from_angle(wrapf(angle, -PI, PI))
	# cos() of a vertical angle is a tiny negative, so a strict sign check would flip the shot.
	var side := 1.0 if direction.x >= -0.0001 else -1.0
	var elevation := atan2(-direction.y, maxf(absf(direction.x), 0.000001))
	elevation = clampf(elevation, deg_to_rad(MIN_ELEVATION_DEGREES), deg_to_rad(MAX_ELEVATION_DEGREES))
	return atan2(-sin(elevation), side * cos(elevation))


func begin_drag(screen_pos: Vector2) -> void:
	if turn_manager == null or not turn_manager.is_accepting_aim():
		return
	if drag_active:
		return
	drag_active = true
	_origin = screen_pos
	drag_screen = Vector2.ZERO


func update_drag(screen_pos: Vector2) -> void:
	if not drag_active or turn_manager == null or not turn_manager.is_accepting_aim():
		return
	drag_screen = screen_pos - _origin
	if not is_commit_drag(drag_screen, commit_drag_px):
		return
	var aim := aim_from_drag(drag_screen, max_drag_px)
	if aim.y < 0.0:
		return
	turn_manager.set_aim(aim.x, aim.y)


func end_drag(screen_pos: Vector2) -> bool:
	if not drag_active:
		return false
	update_drag(screen_pos)
	var commit := is_commit_drag(drag_screen, commit_drag_px)
	drag_active = false
	drag_screen = Vector2.ZERO
	if commit and turn_manager != null and turn_manager.is_accepting_aim():
		return turn_manager.fire() != null
	return false


func cancel_drag() -> void:
	drag_active = false
	drag_screen = Vector2.ZERO
	if _active_pointer != NO_POINTER:
		_active_pointer = NO_POINTER


## World-space drag, scaled by the active camera zoom, for the rubber-band preview.
func get_drag_world() -> Vector2:
	if not drag_active:
		return Vector2.ZERO
	var zoom := Vector2.ONE
	var camera := get_viewport().get_camera_2d()
	if camera != null and camera.zoom.x != 0.0 and camera.zoom.y != 0.0:
		zoom = camera.zoom
	return Vector2(drag_screen.x / zoom.x, drag_screen.y / zoom.y)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_pointer_event(event):
		return
	if turn_manager == null or not turn_manager.is_accepting_aim():
		if drag_active or _active_pointer != NO_POINTER:
			cancel_drag()
		return
	if event is InputEventScreenTouch:
		_handle_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)


func _handle_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		if _active_pointer != NO_POINTER:
			get_viewport().set_input_as_handled()
			return
		_active_pointer = touch.index
		begin_drag(touch.position)
	elif touch.index == _active_pointer:
		end_drag(touch.position)
		_active_pointer = NO_POINTER
	get_viewport().set_input_as_handled()


func _handle_screen_drag(drag_event: InputEventScreenDrag) -> void:
	if drag_event.index != _active_pointer:
		return
	update_drag(drag_event.position)
	get_viewport().set_input_as_handled()


func _handle_mouse_button(mouse: InputEventMouseButton) -> void:
	if mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	# A real touch also synthesizes mouse buttons. The touch pointer owns that gesture.
	if _active_pointer >= 0:
		get_viewport().set_input_as_handled()
		return
	if mouse.pressed:
		if _active_pointer == MOUSE_POINTER:
			get_viewport().set_input_as_handled()
			return
		_active_pointer = MOUSE_POINTER
		begin_drag(mouse.position)
	elif _active_pointer == MOUSE_POINTER:
		end_drag(mouse.position)
		_active_pointer = NO_POINTER
	get_viewport().set_input_as_handled()


func _handle_mouse_motion(motion: InputEventMouseMotion) -> void:
	if _active_pointer >= 0:
		get_viewport().set_input_as_handled()
		return
	if _active_pointer != MOUSE_POINTER:
		return
	update_drag(motion.position)
	get_viewport().set_input_as_handled()


func _resolve_turn_manager() -> void:
	if turn_manager != null:
		return
	var node: Node = self
	while node != null:
		var found := node.get_node_or_null("TurnManager") as TurnManager
		if found != null:
			turn_manager = found
			return
		node = node.get_parent()


static func _is_pointer_event(event: InputEvent) -> bool:
	return event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventScreenTouch or event is InputEventScreenDrag
