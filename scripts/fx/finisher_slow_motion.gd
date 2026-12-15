class_name FinisherSlowMotion
extends Node
## Slow motion for the big moments:
##   The finishing blow. While a throw is in the air, its path is looked ahead (LOOKAHEAD
##   seconds, same ballistics as the flight, stopping at the ground); if it is about to
##   hit an opponent hard enough to knock them out, the game slows to SLOW_SCALE. After
##   the hit it holds a moment, then eases back to full speed.
##   A deadly fall. A fighter knocked over a cliff edge who will not survive it (the hit
##   already knocked them out, or the fall's Knockback.FALL_DAMAGE will) goes over in
##   slow motion (FALL_SCALE), the camera leaning in on them as they drop out of sight;
##   and if they come back down for the fatal landing, that slows too (LANDING_SCALE).
## The screen edges darken and the camera leans in while it is slow.
##
## Only the clock changes: flights use exact ballistic formulas and knockback is
## precomputed, so where things land is the same at any speed (online stays in sync).

const LOOKAHEAD := 0.5
const STEP := 1.0 / 60.0
## The look-ahead never moves more than this per step (px), so fast throws cannot skip
## over a thin part like the arm.
const MAX_STEP_DISTANCE := 5.0
const SLOW_SCALE := 0.2
## Real seconds: easing in, holding after the hit, easing out, and a safety limit.
const EASE_IN := 0.12
const HOLD_AFTER_HIT := 0.45
const EASE_OUT := 0.4
const MAX_SLOW := 2.6
## A deadly fall: how slow, how many game seconds before the edge it starts, and the most
## real seconds the plunge stays slow (it ends sooner once they are out of sight).
const FALL_SCALE := 0.3
const FALL_LEAD := 0.18
const FALL_MAX := 2.4
## The fatal landing after a fall: how slow, how many game seconds before touchdown it
## starts, and how long (real seconds) it holds after.
const LANDING_SCALE := 0.25
const LANDING_LEAD := 0.22
const LANDING_HOLD := 0.6

## Why the game is slow right now.
enum Reason { NONE, FINISHER, FALL, LANDING }

@export var turn_manager: TurnManager
@export var camera: FollowCamera

var _reason := Reason.NONE
var _scale := SLOW_SCALE
## The speed it eased in from (another slow moment can hand over without a jolt).
var _from_scale := 1.0
var _started_at := 0.0
## Real time it starts easing back to full speed (-1 until decided).
var _release_at := -1.0
## The fighter whose deadly fall is slowed.
var _faller: Fighter
## A fighter who went over to their death and will come back down for the fatal landing.
var _landing_watch: Fighter
var _vignette: Control
var _strength := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if turn_manager != null:
		turn_manager.fighter_hit.connect(_on_fighter_hit)
		turn_manager.match_started.connect(func(_roster: Array) -> void:
			_landing_watch = null
			_stop())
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
	return _reason != Reason.NONE


## What the slow motion is for right now (Reason).
func reason() -> Reason:
	return _reason


func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


func _process(_delta: float) -> void:
	if turn_manager == null or get_tree().paused:
		return
	if _reason != Reason.FALL and _reason != Reason.LANDING:
		var faller := deadly_faller()
		if faller != null:
			_begin(Reason.FALL, FALL_SCALE, faller)
			# Still standing (the fall's damage is what will finish them): they come back
			# down for the fatal landing.
			_landing_watch = faller if not faller.is_defeated() else null
	if _reason != Reason.LANDING and _landing_watch != null and is_instance_valid(_landing_watch):
		var due := _landing_watch.return_landing_in()
		if due >= 0.0 and due <= LANDING_LEAD:
			_begin(Reason.LANDING, LANDING_SCALE, _landing_watch)
			_landing_watch = null
	if _reason == Reason.NONE and turn_manager.state == TurnManager.State.IN_FLIGHT and finishing_blow_coming():
		_begin(Reason.FINISHER, SLOW_SCALE, null)
	if _reason != Reason.NONE:
		_update_slow()
	_vignette.queue_redraw()


func _begin(why: Reason, scale: float, fighter: Fighter) -> void:
	_from_scale = Engine.time_scale
	_reason = why
	_scale = scale
	_started_at = _now()
	_release_at = -1.0
	_faller = fighter
	if camera != null:
		camera.lean_on = fighter


func _update_slow() -> void:
	var now := _now()
	var since := now - _started_at
	if _release_at < 0.0:
		match _reason:
			Reason.FINISHER:
				if turn_manager.get_active_projectiles().is_empty() or since > MAX_SLOW:
					# The throw ended without the knockout (or took too long): ease out now.
					_release_at = now
			Reason.FALL:
				# Out of sight in the chasm (or over the edge a good while): ease out.
				var gone := not is_instance_valid(_faller) or _faller.visuals.modulate.a < 0.08
				var over := is_instance_valid(_faller) and not _faller.is_falling_out() and _faller.seconds_to_fall() < 0.0
				if gone or (over and since > 0.4) or since > FALL_MAX:
					_release_at = now
			Reason.LANDING:
				if not is_instance_valid(_faller) or _faller.return_landing_in() < 0.0:
					_release_at = now + LANDING_HOLD
				elif since > MAX_SLOW:
					_release_at = now
	var target := _scale
	if _release_at >= 0.0 and now >= _release_at:
		var out := clampf((now - _release_at) / EASE_OUT, 0.0, 1.0)
		target = lerpf(_scale, 1.0, out * out)
		if out >= 1.0:
			_stop()
			return
	var ease_in := clampf(since / EASE_IN, 0.0, 1.0)
	Engine.time_scale = lerpf(_from_scale, target, ease_in)
	_strength = clampf((1.0 - Engine.time_scale) / (1.0 - SLOW_SCALE), 0.0, 1.0)
	if camera != null:
		camera.zoom_boost = 0.22 * _strength


func _stop() -> void:
	_reason = Reason.NONE
	_release_at = -1.0
	_strength = 0.0
	_faller = null
	Engine.time_scale = 1.0
	if camera != null:
		camera.zoom_boost = 0.0
		camera.lean_on = null


func _on_fighter_hit(target: Fighter, _attacker: Fighter, _damage: float, _zone: String) -> void:
	if _reason == Reason.FINISHER and _release_at < 0.0 and is_instance_valid(target) and target.is_defeated():
		_release_at = _now() + HOLD_AFTER_HIT


## A fighter about to go over a cliff edge (within FALL_LEAD game seconds) who will not
## survive it: already knocked out, or with no more health than the fall will take.
func deadly_faller() -> Fighter:
	if turn_manager == null:
		return null
	for fighter: Fighter in turn_manager.fighters:
		if not is_instance_valid(fighter) or fighter.is_minion:
			continue
		var due := fighter.seconds_to_fall()
		if due < 0.0 or due > FALL_LEAD:
			continue
		if fighter.is_defeated() or fighter.current_hp <= Knockback.FALL_DAMAGE:
			return fighter
	return null


## True if a throw in the air will, within LOOKAHEAD seconds, hit an opponent for at
## least the health they have left.
func finishing_blow_coming() -> bool:
	# Damage each fighter is about to take, added up over every throw in the air (split
	# bolts can finish someone together), shockwave splash included.
	var incoming: Dictionary = {}
	for projectile: Projectile in turn_manager.get_active_projectiles():
		if is_instance_valid(projectile) and projectile.weapon != null:
			_predict(projectile, incoming)
	for fighter: Fighter in incoming:
		if is_instance_valid(fighter) and not fighter.is_defeated() and not fighter.is_minion and float(incoming[fighter]) >= fighter.current_hp:
			return true
	return false


## Follows `projectile` for LOOKAHEAD seconds and adds the damage it would deal to
## `incoming` (fighter -> damage). Hitboxes are checked before the ground, so a shot at
## someone's feet still counts.
func _predict(projectile: Projectile, incoming: Dictionary) -> void:
	var pos := projectile.global_position
	var velocity := projectile.velocity
	var suspended := projectile.gravity_suspend_time
	var falling := Ballistics.get_acceleration(projectile.gravity_scale, projectile.wind_strength * projectile.wind_factor)
	var t := 0.0
	while t < LOOKAHEAD:
		var acceleration := Vector2.ZERO if suspended > t else falling
		var step := minf(STEP, MAX_STEP_DISTANCE / maxf(velocity.length(), 1.0))
		var next := Ballistics.position_at(pos, velocity, acceleration, step)
		for fighter: Fighter in turn_manager.fighters:
			if not is_instance_valid(fighter) or fighter == projectile.shooter or fighter.is_defeated():
				continue
			# Cheap test first: only near the fighter is the exact outline worth checking.
			if next.distance_squared_to(fighter.global_position + Vector2(0, -75)) > 115.0 * 115.0:
				continue
			var zone := zone_at(fighter, next, projectile.hit_radius)
			if zone != "":
				var damage := DamageCalculator.direct_hit_damage(projectile.shooter, fighter, projectile.weapon.base_damage * projectile.damage_multiplier, zone)
				incoming[fighter] = float(incoming.get(fighter, 0.0)) + damage
				_predict_splash(projectile, next, fighter, incoming)
				return
		if TerrainGenerator.segment_hits(turn_manager.terrain_surface, pos, next):
			_predict_splash(projectile, next, null, incoming)
			return
		velocity = Ballistics.velocity_at(velocity, acceleration, step)
		pos = next
		t += step


## An armed snowflake's shockwave at `center`: splash on everyone but `direct`.
func _predict_splash(projectile: Projectile, center: Vector2, direct: Fighter, incoming: Dictionary) -> void:
	var wave := projectile.special as ShockwaveBounceSpecial
	if wave == null or not wave.activated or wave.has_bounced:
		return
	var max_damage := projectile.weapon.base_damage * ShockwaveBounceSpecial.SPLASH_DAMAGE_FACTOR * projectile.damage_multiplier
	for fighter: Fighter in turn_manager.fighters:
		if not is_instance_valid(fighter) or fighter == direct or fighter.is_defeated():
			continue
		var damage := DamageCalculator.calculate_splash(max_damage, fighter.get_distance_to_nearest_hitbox(center), wave.get_radius())
		if damage > 0.0:
			incoming[fighter] = float(incoming.get(fighter, 0.0)) + damage


## The hit zone a ball of `radius` at `point` would touch on `fighter` ("" for none),
## using the same outlines the projectile's own hit test uses.
static func zone_at(fighter: Fighter, point: Vector2, radius: float) -> String:
	return fighter.zone_at(point, radius)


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
