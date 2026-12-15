class_name FollowCamera
extends Camera2D
## Smooth duel camera.
##
## Frames both fighters until TurnManager.projectile_spawned, then follows
## get_focus_projectile() (the launched shot, or a live fragment after it resolves).
## projectile_resolved drops back to the overview once nothing is left in the air.
## Screen shake is applied on `offset` so it does not fight the follow.

@export var turn_manager: TurnManager
@export var player_one: Fighter
@export var player_two: Fighter
@export var follow_smooth: float = 5.5
@export var overview_smooth: float = 3.2
@export var look_ahead_time: float = 0.16
@export var max_look_ahead: float = 240.0
## Shifts the follow point downward so the shot stays in the upper half and the fighters stay on screen.
@export var follow_bias: Vector2 = Vector2(0, 150)
@export var follow_zoom: float = 1.08
@export var overview_zoom: float = 1.0
## The overview zooms out when knockback pushes the fighters apart, keeping this much
## world (px) beside them in view. At their starting spots nothing changes.
@export var frame_margin: float = 440.0
@export var max_shake: float = 24.0
## Visible world the camera center is kept inside: position is the top-left, size extends to the bottom-right.
@export var view_bounds: Rect2 = Rect2(-240, -560, 2000, 1400)

var trauma: float = 0.0

var _follow_shot: bool = false
## Extra zoom on top of the usual (FinisherSlowMotion leans in during a finishing blow).
var zoom_boost: float = 0.0
## The winner, once the match is over: the camera closes in on them.
var _spotlight: Fighter
## A fighter to lean in on (FinisherSlowMotion sets it for a deadly fall): the camera
## moves to them and zooms in by LEAN_ZOOM, unless a shot or the winner has its eye.
var lean_on: Fighter
const LEAN_ZOOM := 1.32
## Where to look, from the fighter's spot: a little below it, so a plunge off the edge
## stays in the picture.
const LEAN_OFFSET := Vector2(0, 40)
## Zoom on the winner, relative to overview_zoom.
@export var winner_zoom: float = 1.55


func _ready() -> void:
	position_smoothing_enabled = false
	_resolve_nodes()
	make_current()
	zoom = Vector2.ONE * overview_zoom * zoom_scale()
	if turn_manager != null:
		turn_manager.projectile_spawned.connect(_on_projectile_spawned)
		turn_manager.projectile_resolved.connect(_on_projectile_resolved)
		turn_manager.match_over.connect(func(winner: Fighter) -> void: _spotlight = winner)
		turn_manager.match_started.connect(func(_roster: Array) -> void: _spotlight = null)


func get_spotlight() -> Fighter:
	return _spotlight if is_instance_valid(_spotlight) else null


## Phones enlarge the UI through the root content scale factor (DeviceAdapter). Dividing it
## back out of the zoom keeps the visible world the same on every device.
func zoom_scale() -> float:
	if not is_inside_tree():
		return 1.0
	var factor := get_tree().root.content_scale_factor
	return 1.0 / factor if factor > 0.0 else 1.0


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func is_following_projectile() -> bool:
	return _follow_shot and _focus_projectile() != null


func _process(delta: float) -> void:
	var focus := _focus_projectile() if _follow_shot else null
	if focus == null:
		_follow_shot = false
	var target := _overview_point()
	var smooth := overview_smooth
	var desired_zoom := overview_fit_zoom()
	if focus != null:
		var lead := focus.velocity * look_ahead_time
		if lead.length() > max_look_ahead:
			lead = lead.normalized() * max_look_ahead
		# Follow where the shot is drawn (smooth between physics ticks at high frame rates).
		target = focus.render_position() + lead + follow_bias
		smooth = follow_smooth
		desired_zoom = follow_zoom
	elif get_spotlight() != null:
		target = _spotlight.global_position + Vector2(0, -120)
		smooth = 2.4
		desired_zoom = overview_zoom * winner_zoom
	elif lean_on != null and is_instance_valid(lean_on):
		target = lean_on.global_position + LEAN_OFFSET
		smooth = 3.6
		desired_zoom = overview_fit_zoom() * LEAN_ZOOM
	var weight := 1.0 - exp(-smooth * delta)
	global_position = global_position.lerp(target, weight)
	zoom = zoom.lerp(Vector2.ONE * desired_zoom * (1.0 + zoom_boost) * zoom_scale(), 1.0 - exp(-2.8 * delta))
	_clamp_to_bounds()
	_update_shake(delta)


## overview_zoom, or less if that is what it takes to keep both fighters on screen.
func overview_fit_zoom() -> float:
	if not is_instance_valid(player_one) or not is_instance_valid(player_two):
		return overview_zoom
	var view_width := get_viewport_rect().size.x / (overview_zoom * zoom_scale())
	var needed := absf(player_one.global_position.x - player_two.global_position.x) + frame_margin
	if view_width <= 1.0 or needed <= view_width:
		return overview_zoom
	return overview_zoom * view_width / needed


func _on_projectile_spawned(_projectile: Projectile) -> void:
	_follow_shot = _focus_projectile() != null


func _on_projectile_resolved(_projectile: Projectile) -> void:
	_follow_shot = _focus_projectile() != null


func _focus_projectile() -> Projectile:
	if turn_manager == null:
		return null
	return turn_manager.get_focus_projectile()


func _overview_point() -> Vector2:
	var total := Vector2.ZERO
	var count := 0
	if is_instance_valid(player_one):
		total += player_one.global_position
		count += 1
	if is_instance_valid(player_two):
		total += player_two.global_position
		count += 1
	if count == 0:
		return global_position
	return total / float(count) + Vector2(0, -200)


func _clamp_to_bounds() -> void:
	var view := get_viewport_rect().size
	if view.x <= 1.0 or view.y <= 1.0 or zoom.x == 0.0 or zoom.y == 0.0:
		return
	view.x /= zoom.x
	view.y /= zoom.y
	var half := view * 0.5
	var min_center := view_bounds.position + half
	var max_center := view_bounds.position + view_bounds.size - half
	if min_center.x > max_center.x:
		var mid_x := view_bounds.position.x + view_bounds.size.x * 0.5
		min_center.x = mid_x
		max_center.x = mid_x
	if min_center.y > max_center.y:
		var mid_y := view_bounds.position.y + view_bounds.size.y * 0.5
		min_center.y = mid_y
		max_center.y = mid_y
	global_position.x = clampf(global_position.x, min_center.x, max_center.x)
	global_position.y = clampf(global_position.y, min_center.y, max_center.y)


func _update_shake(delta: float) -> void:
	if trauma <= 0.001:
		trauma = 0.0
		offset = Vector2.ZERO
		rotation = 0.0
		return
	trauma = maxf(0.0, trauma - delta * 1.65)
	var magnitude := trauma * trauma * max_shake
	offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * magnitude
	rotation = deg_to_rad(randf_range(-1.0, 1.0) * trauma * trauma * 2.4)


func _resolve_nodes() -> void:
	var node: Node = get_parent()
	while node != null and (turn_manager == null or player_one == null or player_two == null):
		if turn_manager == null:
			turn_manager = node.get_node_or_null("TurnManager") as TurnManager
		if player_one == null:
			player_one = node.get_node_or_null("PlayerOne") as Fighter
		if player_two == null:
			player_two = node.get_node_or_null("PlayerTwo") as Fighter
		node = node.get_parent()
