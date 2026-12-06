class_name FinisherSlowMotion
extends Node
## Slow motion for the finishing blow. While a throw is in the air, its path is looked
## ahead (LOOKAHEAD seconds, same ballistics as the flight, stopping at the ground); if it
## is about to hit an opponent hard enough to knock them out, the whole game slows to
## SLOW_SCALE, the camera leans in and the screen edges darken. After the hit it holds a
## moment, then eases back to full speed.
##
## Only the clock changes: flights use exact ballistic formulas and knockback is
## precomputed, so where things land is the same at any speed (online stays in sync).

const LOOKAHEAD := 0.42
const STEP := 1.0 / 60.0
const SLOW_SCALE := 0.2
## Real seconds: easing in, holding after the hit, easing out, and a safety limit.
const EASE_IN := 0.12
const HOLD_AFTER_HIT := 0.45
const EASE_OUT := 0.4
const MAX_SLOW := 2.6

@export var turn_manager: TurnManager
@export var camera: FollowCamera

var _active := false
var _started_at := 0.0
## Real time of the hit (-1 until it lands).
var _hit_at := -1.0
var _vignette: Control
var _strength := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if turn_manager != null:
		turn_manager.fighter_hit.connect(_on_fighter_hit)
		turn_manager.match_started.connect(func(_roster: Array) -> void: _stop())
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_vignette = Control.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.draw.connect(_draw_vignette)
	layer.add_child(_vignette)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func is_active() -> bool:
	return _active


func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


func _process(_delta: float) -> void:
	if turn_manager == null:
		return
	if not _active and turn_manager.state == TurnManager.State.IN_FLIGHT and finishing_blow_coming():
		_active = true
		_started_at = _now()
		_hit_at = -1.0
	if _active:
		_update_slow()
	_vignette.queue_redraw()


func _update_slow() -> void:
	var now := _now()
	var target := SLOW_SCALE
	var since_start := now - _started_at
	if _hit_at < 0.0 and (turn_manager.get_active_projectiles().is_empty() or since_start > MAX_SLOW):
		# The throw ended without the knockout (or took too long): ease out from here.
		_hit_at = now - HOLD_AFTER_HIT
	if _hit_at >= 0.0:
		var out := clampf((now - _hit_at - HOLD_AFTER_HIT) / EASE_OUT, 0.0, 1.0)
		target = lerpf(SLOW_SCALE, 1.0, out * out)
		if out >= 1.0:
			_stop()
			return
	var ease_in := clampf(since_start / EASE_IN, 0.0, 1.0)
	Engine.time_scale = lerpf(1.0, target, ease_in)
	_strength = clampf((1.0 - Engine.time_scale) / (1.0 - SLOW_SCALE), 0.0, 1.0)
	if camera != null:
		camera.zoom_boost = 0.22 * _strength


func _stop() -> void:
	_active = false
	_hit_at = -1.0
	_strength = 0.0
	Engine.time_scale = 1.0
	if camera != null:
		camera.zoom_boost = 0.0


func _on_fighter_hit(target: Fighter, _attacker: Fighter, _damage: float, _zone: String) -> void:
	if _active and _hit_at < 0.0 and is_instance_valid(target) and target.is_defeated():
		_hit_at = _now()


## True if a throw in the air will, within LOOKAHEAD seconds, hit an opponent for at
## least the health they have left.
func finishing_blow_coming() -> bool:
	for projectile: Projectile in turn_manager.get_active_projectiles():
		if not is_instance_valid(projectile) or projectile.weapon == null:
			continue
		var pos := projectile.global_position
		var velocity := projectile.velocity
		var acceleration := projectile.get_acceleration()
		var t := 0.0
		while t < LOOKAHEAD:
			var next := Ballistics.position_at(pos, velocity, acceleration, STEP)
			if TerrainGenerator.segment_hits(turn_manager.terrain_surface, pos, next):
				break
			for fighter: Fighter in turn_manager.fighters:
				if not is_instance_valid(fighter) or fighter == projectile.shooter or fighter.is_defeated():
					continue
				var zone := zone_at(fighter, next, projectile.hit_radius)
				if zone == "":
					continue
				var damage := DamageCalculator.calculate(projectile.weapon.base_damage * projectile.damage_multiplier, zone)
				if damage >= fighter.current_hp:
					return true
			velocity = Ballistics.velocity_at(velocity, acceleration, STEP)
			pos = next
			t += STEP
	return false


## The hit zone a ball of `radius` at `point` would touch on `fighter` ("" for none).
## The head is checked first, as the projectile's own hit test prefers it.
static func zone_at(fighter: Fighter, point: Vector2, radius: float) -> String:
	for zone in [DamageCalculator.ZONE_HEAD, DamageCalculator.ZONE_TORSO, DamageCalculator.ZONE_LIMB]:
		var box: Area2D = fighter.head_hitbox if zone == DamageCalculator.ZONE_HEAD else (fighter.torso_hitbox if zone == DamageCalculator.ZONE_TORSO else fighter.limb_hitbox)
		var shape_node := box.get_child(0) as CollisionShape2D
		if shape_node == null or shape_node.shape == null:
			continue
		var local := shape_node.global_transform.affine_inverse() * point
		if shape_node.shape is CircleShape2D:
			if local.length() <= (shape_node.shape as CircleShape2D).radius + radius:
				return zone
		elif shape_node.shape is RectangleShape2D:
			var half := (shape_node.shape as RectangleShape2D).size * 0.5
			var nearest := local.clamp(-half, half)
			if nearest.distance_to(local) <= radius:
				return zone
	return ""


## Darkened screen edges while the game is slowed.
func _draw_vignette() -> void:
	if _strength <= 0.01:
		return
	var view := _vignette.size
	var steps := 10
	for i in steps:
		var inset := float(i) * minf(view.x, view.y) * 0.025
		var alpha := 0.1 * _strength * (1.0 - float(i) / steps)
		var rect := Rect2(Vector2(inset, inset), view - Vector2(inset, inset) * 2.0)
		_vignette.draw_rect(rect, Color(0.02, 0.03, 0.08, alpha), false, minf(view.x, view.y) * 0.025)
