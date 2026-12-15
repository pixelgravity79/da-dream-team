class_name Fighter
extends Node2D

signal damaged(fighter: Fighter, amount: float, hit_zone: String, remaining_hp: float)
signal defeated(fighter: Fighter)
## Went over a cliff edge (knockback) and is dropping into the chasm.
signal fell_off(fighter: Fighter)
## Back on their starting spot after a fall (TurnManager then takes the fall damage).
signal returned(fighter: Fighter)
## Touched down during a knockback, or landed back on their spot after a fall.
## `speed` is how fast they were coming down (px/s).
signal landed(fighter: Fighter, speed: float)

## Every fighter joins this group (splash damage and lookups use it).
const GROUP := &"fighters"

## Knockback playback: Knockback.simulate works out the path, the fighter shows it.
enum Motion { NONE, KNOCKBACK, GET_UP, RETURN }
## Lying flat, the middle of the body sits this high off the ground (px).
const LYING_HEIGHT := 18.0
## Touching down tipped over further than this (rad), they land lying down; otherwise
## they land on their feet, squashing with the impact.
const LIE_ANGLE := 1.0
## Getting back up after lying down, or steadying after a skid on their feet (s).
const GET_UP_TIME := 0.5
const STEADY_TIME := 0.2
## Spin fades in the air (per second); each touchdown keeps this share of it.
const SPIN_DRAG := 0.6
const TOUCHDOWN_SPIN_KEEP := 0.45
## A fall fades out between these depths below the edge (px).
const FALL_FADE_START := 220.0
const FALL_FADE_END := 620.0
## The drop from the sky back onto their spot after a fall (s, px).
## Back from the chasm: a short pause, then they fade in RETURN_HEIGHT px up and fall
## to their spot over RETURN_TIME (gathering speed, swaying, arms out) while a shadow
## grows under them. Then SPLAT: they flatten into a pancake on the ground with dizzy
## stars over them, peel back up with a stretch and a hop, and wobble back to normal.
## The splat lasts RETURN_SETTLE.
const RETURN_DELAY := 0.25
const RETURN_TIME := 0.8
const RETURN_HEIGHT := 420.0
const RETURN_SETTLE := 1.15
## Splat timing (seconds after touchdown): flatten, lie there, pop up.
const SPLAT_FLATTEN := 0.07
const SPLAT_HOLD := 0.55
const SPLAT_POP := 0.25
## The pancake: this wide and this tall (share of normal).
const SPLAT_SCALE := Vector2(1.6, 0.3)
## Skidding faster than this (px/s) kicks up dust every SKID_DUST_INTERVAL s.
const SKID_DUST_SPEED := 90.0
const SKID_DUST_INTERVAL := 0.07
## Where the ordinary knockout pose ends up (see _process).
const KO_OFFSET := 18.0

@export var character_data: CharacterData
@export var facing_right: bool = true
## When true, TurnManager plays this fighter's turns with the AI aim solver.
@export var is_ai_controlled: bool = false
## When true, this fighter's moves come from the other device (online play, see NetMatch);
## this device never takes local input for it.
@export var is_network_controlled: bool = false
## Optional AI tuning; TurnManager falls back to its default difficulty preset.
@export var ai_profile: AIProfile
var current_hp: float = 100.0
## Where this fighter stands at the start of a match and comes back to after a fall.
## spawn_x is their x in the scene; home_position adds the ground height (place_at_home).
var spawn_x: float = 0.0
var home_position: Vector2 = Vector2.ZERO
## This match's maximum: the character's max_hp plus any head start (grant_head_start).
var max_hp: float = 100.0
## Boss mode: every hit this fighter lands takes this share of the target's max HP,
## wherever it hits (0 = normal damage). See DamageCalculator.direct_hit_damage.
var boss_hit_share := 0.0
## How far blows push this fighter (the boss is heavy).
var knockback_scale := 1.0
## Every hit this fighter lands does exactly this much (0 = normal damage). The boss's
## mini clones hit for 15.
var fixed_hit_damage := 0.0
## Fighters on the same team (>= 0) are allies: they never target or hit each other.
## -1: on nobody's side but their own.
var team := -1
## A boss's mini clone: it does not count toward winning or losing, and no slow-motion
## finisher plays for it.
var is_minion := false


func is_ally(other: Fighter) -> bool:
	return team >= 0 and is_instance_valid(other) and other != self and other.team == team

var _idle_phase := 0.0
var _aim_pose := 0.25
## The arm as shown: it glides toward _aim_pose instead of jumping.
var _aim_shown := 0.25
## Facing as shown (-1 left .. 1 right): turning around is a quick paper-thin flip.
var _turn := 1.0
const TURN_TIME := 0.15
var _throw_time := 0.0
var _recoil_time := 0.0
var _ko_time := 0.0
var _motion := Motion.NONE
var _motion_time := 0.0
## The knockback being played back (see Knockback.simulate) and its touchdowns by step.
var _flight: Dictionary = {}
var _touchdowns: Dictionary = {}
var _last_step := -1
var _knockout := false
## Body angle (rad, + = clockwise) and spin (rad/s) while being thrown about.
var _angle := 0.0
var _spin := 0.0
var _angle_target := 0.0
var _lying := false
## How far down a leg reaches for lower ground under its shoe (px).
const MAX_FOOT_DROP := 9.0
var _get_up_from := 0.0
var _get_up_time := 0.0
## Where the knockback started, and where the fighter's spot stays while the picture
## falls into the chasm (at the edge, at cliff-top height).
var _flight_start := Vector2.ZERO
var _fall_anchor := Vector2.ZERO
var _skid_timer := 0.0
## 0..1 landing squash, easing back out.
var _squash := 0.0
## A knockout that ended lying down from a launch keeps that pose.
var _ko_keeps_pose := false
var _surface := PackedVector2Array()
## The shadow on the spot while they come back (created the first time it is needed).
var _return_shadow: Node2D
var _return_shadow_strength := 0.0
var _return_landed := false
## Dizzy stars over a splatted fighter (created the first time).
var _dizzy: Node2D
var _dizzy_strength := 0.0
## The winner hops and cheers with the throwing arm up (celebrate()) until the next match.
var _celebrating := false
var _celebrate_time := 0.0

@onready var visuals: FighterArt = $Visuals
@onready var head_hitbox: Area2D = $HeadHitbox
@onready var torso_hitbox: Area2D = $TorsoHitbox
@onready var limb_hitbox: Area2D = $LimbHitbox
@onready var name_label: Label = $UI/NameLabel
@onready var hp_bar: ProgressBar = $UI/HPBar
@onready var launch_point: Marker2D = $LaunchPoint

func _ready() -> void:
	add_to_group(GROUP)
	_build_hitboxes()
	spawn_x = position.x
	home_position = position
	_ignore_ui_pointer()
	_scale_nameplate()
	if character_data:
		apply_character_data(character_data)
	set_facing(facing_right)


## Nameplates sit over the fighter. They must not swallow the mid-air tap.
func _ignore_ui_pointer() -> void:
	var ui := get_node_or_null("UI") as Control
	if ui == null:
		return
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in ui.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE

## The nameplate is in world space, where the camera cancels the phone UI scale
## (see FollowCamera.zoom_scale). Grow it upward by the same factor to keep it readable.
func _scale_nameplate() -> void:
	var ui := get_node_or_null("UI") as Control
	if ui == null or not is_inside_tree():
		return
	var factor := get_tree().root.content_scale_factor
	ui.pivot_offset = Vector2(ui.size.x * 0.5, ui.size.y)
	ui.scale = Vector2.ONE * maxf(factor, 1.0)


func apply_character_data(data: CharacterData) -> void:
	character_data = data
	max_hp = data.max_hp
	current_hp = data.max_hp
	visuals.character = data
	_aim_pose = 0.25
	_aim_shown = _aim_pose
	_turn = 1.0 if facing_right else -1.0
	_throw_time = 0.0
	_recoil_time = 0.0
	_ko_time = 0.0
	_idle_phase = fposmod(position.x, TAU)
	_motion = Motion.NONE
	_squash = 0.0
	_lying = false
	_ko_keeps_pose = false
	_celebrating = false
	_reset_visuals()
	visuals.arm_angle = _aim_pose
	name_label.text = data.display_name
	hp_bar.max_value = data.max_hp
	hp_bar.value = current_hp

## Sets this match's max HP (the boss: 10x the challenger's), filling the health bar.
func set_match_max_hp(value: float) -> void:
	max_hp = value
	current_hp = value
	hp_bar.max_value = value
	hp_bar.value = value


## Extra hit points for this match only (the fighter who throws second gets a head start).
func grant_head_start(fraction: float) -> void:
	max_hp = roundf(character_data.max_hp * (1.0 + fraction))
	current_hp = max_hp
	hp_bar.max_value = max_hp
	hp_bar.value = current_hp


func set_facing(right: bool) -> void:
	var turned := right != facing_right
	facing_right = right
	visuals.scale.x = 1.0 if right else -1.0
	if turned:
		_build_hitboxes()
	launch_point.position.x = absf(launch_point.position.x) * (1.0 if right else -1.0)

func face_toward(point: Vector2) -> void:
	if absf(point.x - global_position.x) > 0.5:
		set_facing(point.x > global_position.x)

## Applies `base_amount` scaled by the hit-zone multiplier (see DamageCalculator).
func take_damage(base_amount: float, hit_zone: String = "torso") -> float:
	return apply_damage(DamageCalculator.calculate(base_amount, hit_zone), hit_zone)

## Applies an already-final damage amount. Returns the damage dealt.
func apply_damage(amount: float, hit_zone: String = "torso") -> float:
	if is_defeated():
		return 0.0
	var final_damage: float = maxf(0.0, amount)
	current_hp = maxf(0.0, current_hp - final_damage)
	# The little bar over the head slides down to its new value.
	if is_inside_tree():
		create_tween().tween_property(hp_bar, "value", current_hp, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		hp_bar.value = current_hp
	if final_damage > 0.0:
		_recoil_time = 0.24
	damaged.emit(self, final_damage, hit_zone, current_hp)
	if current_hp <= 0.0:
		defeated.emit(self)
	return final_damage

func is_defeated() -> bool:
	return current_hp <= 0.0


## Victory: hop and cheer, arm up, until the next match or a rematch.
func celebrate() -> void:
	if is_defeated():
		return
	_celebrating = true
	_celebrate_time = 0.0
	_set_nameplate_visible(false)


func is_celebrating() -> bool:
	return _celebrating


# --- Knockback ---------------------------------------------------------------------

## Stands the fighter on their starting spot on `surface` (a new match, or back from a
## fall) and stops any knockback movement.
func place_at_home(surface: PackedVector2Array) -> void:
	_surface = surface
	_motion = Motion.NONE
	_squash = 0.0
	_ko_keeps_pose = false
	_celebrating = false
	_set_return_shadow(0.0)
	_set_dizzy(-1.0)
	_set_ground_x(spawn_x)
	home_position = position
	_reset_visuals()


## Plays back a knockback from Knockback.simulate: flying, bouncing and skidding along
## flight["path"] while the body turns with `spin` (rad/s). Lying down at the end, they
## get back up; a `knockout` stays down. Over an edge (flight["falls"]) the picture drops
## into the chasm (fell_off) and, unless knocked out, they land back on their spot from
## the sky (returned).
func start_knockback(flight: Dictionary, spin: float, knockout: bool, surface: PackedVector2Array) -> void:
	_surface = surface
	_flight = flight
	_flight_start = position
	_knockout = knockout
	_touchdowns.clear()
	for touchdown: Dictionary in flight["landings"]:
		_touchdowns[int(touchdown["index"])] = float(touchdown["speed"])
	_last_step = -1
	_angle = 0.0
	_spin = spin
	_angle_target = 0.0
	_lying = false
	_squash = 0.0
	_skid_timer = 0.0
	_ko_keeps_pose = false
	_recoil_time = 0.0
	_ko_time = 0.0
	_motion = Motion.KNOCKBACK
	_motion_time = 0.0


## Game seconds until this knockback carries them over a cliff edge (0 at the edge), or
## -1 if it does not, or they are already over.
func seconds_to_fall() -> float:
	if _motion != Motion.KNOCKBACK or _flight.is_empty() or not _flight.get("falls", false):
		return -1.0
	var fall_step: int = _flight.get("fall_index", -1)
	if fall_step < 0 or _last_step >= fall_step:
		return -1.0
	return maxf(0.0, fall_step * Knockback.DT - _motion_time)


## Game seconds until they land back on their spot after a fall (the landing that costs
## Knockback.FALL_DAMAGE), or -1 if they are not on their way back down.
func return_landing_in() -> float:
	if _motion != Motion.RETURN or _return_landed:
		return -1.0
	return maxf(0.0, RETURN_DELAY + RETURN_TIME - _motion_time)


## True while the knockback that carries them into the chasm is playing (they are going
## over, or dropping out of sight).
func is_falling_out() -> bool:
	return _motion == Motion.KNOCKBACK and _flight.get("falls", false) and seconds_to_fall() < 0.0


## False while being thrown about, getting up, falling or coming back (TurnManager
## waits for this).
func is_settled() -> bool:
	return _motion == Motion.NONE


func get_motion() -> Motion:
	return _motion


## True while lying on the ground during a knockback (or knocked out lying down).
func is_lying() -> bool:
	return _lying


func _update_motion(delta: float) -> void:
	_motion_time += delta
	match _motion:
		Motion.KNOCKBACK:
			_play_flight(delta)
		Motion.GET_UP:
			var t := clampf(_motion_time / _get_up_time, 0.0, 1.0)
			_angle = lerpf(_get_up_from, 0.0, smoothstep(0.0, 1.0, t))
			_squash = move_toward(_squash, 0.0, delta * 4.0)
			_pose_body(_angle, Vector2(0.0, -sin(PI * t) * (8.0 if _lying else 0.0)))
			if t >= 1.0:
				_lying = false
				_finish_motion()
		Motion.RETURN:
			_play_return()


func _play_return() -> void:
	var descend := (_motion_time - RETURN_DELAY) / RETURN_TIME
	if descend < 0.0:
		# A beat with nobody there.
		visuals.modulate.a = 0.0
		_set_return_shadow(0.0)
		return
	var facing := 1.0 if facing_right else -1.0
	if descend < 1.0:
		# Easing in, then falling faster and faster into the ground.
		var drop := 1.0 - descend * descend
		var sway := sin(descend * TAU) * 0.09 * drop
		visuals.modulate.a = clampf(descend / 0.25, 0.0, 1.0)
		visuals.arm_angle = lerpf(-0.6, -1.3, descend)
		_squash = -0.4 * descend
		_pose_body(facing * sway, Vector2(0.0, -RETURN_HEIGHT * drop))
		_set_return_shadow(descend)
		return
	if not _return_landed:
		_return_landed = true
		visuals.modulate.a = 1.0
		_touch_down(900.0, false)
		returned.emit(self)
	var since := _motion_time - RETURN_DELAY - RETURN_TIME
	_pose_body(0.0, Vector2.ZERO)
	visuals.scale = Vector2(facing, 1.0) * splat_scale(since)
	visuals.position.y -= splat_hop(since)
	visuals.arm_angle = lerpf(-1.3, _aim_pose, clampf((since - SPLAT_HOLD) / SPLAT_POP, 0.0, 1.0))
	_set_return_shadow(1.0 - clampf((since - SPLAT_HOLD) / SPLAT_POP, 0.0, 1.0))
	_set_dizzy(since)
	if since >= RETURN_SETTLE:
		_squash = 0.0
		_set_return_shadow(0.0)
		_set_dizzy(-1.0)
		_finish_motion()


## The body's scale `since` seconds after a splat landing: flattening into a pancake,
## lying there with a little quiver, popping up tall, then wobbling back to normal.
static func splat_scale(since: float) -> Vector2:
	if since < SPLAT_FLATTEN:
		return Vector2.ONE.lerp(SPLAT_SCALE, since / SPLAT_FLATTEN)
	if since < SPLAT_HOLD:
		var quiver := sin(since * 40.0) * 0.03 * (1.0 - since / SPLAT_HOLD)
		return SPLAT_SCALE + Vector2(quiver, -quiver * 0.5)
	if since < SPLAT_HOLD + SPLAT_POP:
		var t := (since - SPLAT_HOLD) / SPLAT_POP
		var tall := Vector2(0.82, 1.22)
		return SPLAT_SCALE.lerp(tall, 1.0 - pow(1.0 - t, 3.0))
	var settle := clampf((since - SPLAT_HOLD - SPLAT_POP) / (RETURN_SETTLE - SPLAT_HOLD - SPLAT_POP), 0.0, 1.0)
	var wobble := 0.22 * exp(-5.0 * settle) * cos(settle * 14.0)
	return Vector2(1.0 - wobble * 0.8, 1.0 + wobble)


## How high they hop as they pop back up (px).
static func splat_hop(since: float) -> float:
	var t := (since - SPLAT_HOLD) / (SPLAT_POP + 0.15)
	return sin(PI * t) * 22.0 if t > 0.0 and t < 1.0 else 0.0


## Three little stars circling over a splatted fighter; `since` < 0 hides them.
func _set_dizzy(since: float) -> void:
	_dizzy_strength = 0.0
	if since >= SPLAT_FLATTEN and since < SPLAT_HOLD + SPLAT_POP:
		_dizzy_strength = minf((since - SPLAT_FLATTEN) / 0.1, 1.0) * clampf((SPLAT_HOLD + SPLAT_POP - since) / SPLAT_POP, 0.0, 1.0)
	if _dizzy == null:
		if _dizzy_strength <= 0.0:
			return
		_dizzy = Node2D.new()
		_dizzy.name = "DizzyStars"
		_dizzy.z_index = 5
		_dizzy.draw.connect(_draw_dizzy)
		add_child(_dizzy)
	_dizzy.set_meta("since", since)
	_dizzy.queue_redraw()


func _draw_dizzy() -> void:
	if _dizzy_strength <= 0.0:
		return
	var since: float = _dizzy.get_meta("since", 0.0)
	var center := Vector2(0, -52)
	for i in 3:
		var a := since * 7.0 + TAU * i / 3.0
		var at := center + Vector2(cos(a) * 30.0, sin(a) * 9.0)
		var points := PackedVector2Array()
		for k in 10:
			var r := 7.0 if k % 2 == 0 else 3.0
			points.append(at + Vector2.from_angle(-PI * 0.5 + TAU * k / 10.0) * r)
		_dizzy.draw_colored_polygon(points, Color(1.0, 0.88, 0.25, _dizzy_strength))
		var ring := points.duplicate()
		ring.append(points[0])
		_dizzy.draw_polyline(ring, Color(0.14, 0.18, 0.27, _dizzy_strength), 1.5, true)


## The ground shadow under a returning fighter, 0 (none) to 1 (full).
func _set_return_shadow(strength: float) -> void:
	_return_shadow_strength = clampf(strength, 0.0, 1.0)
	if _return_shadow == null:
		if _return_shadow_strength <= 0.0:
			return
		_return_shadow = Node2D.new()
		_return_shadow.name = "ReturnShadow"
		_return_shadow.z_index = -1
		_return_shadow.draw.connect(func() -> void:
			var k := _return_shadow_strength
			if k <= 0.0:
				return
			var points := PackedVector2Array()
			for i in 24:
				var a := TAU * i / 24.0
				points.append(Vector2(cos(a) * lerpf(8.0, 26.0, k), 2.0 + sin(a) * lerpf(2.0, 6.0, k)))
			_return_shadow.draw_colored_polygon(points, Color(0, 0, 0, 0.32 * k)))
		add_child(_return_shadow)
	_return_shadow.queue_redraw()


func _play_flight(delta: float) -> void:
	var path: PackedVector2Array = _flight["path"]
	var grounded: PackedByteArray = _flight["grounded"]
	var fall_step: int = _flight["fall_index"]
	var last := path.size() - 1
	var steps := _motion_time / Knockback.DT
	var step := mini(int(steps), last)
	var point := path[step]
	if step < last:
		point = point.lerp(path[step + 1], steps - float(step))
	# Touchdowns and the drop over the edge, for every step passed since the last frame.
	for k in range(_last_step + 1, step + 1):
		if _touchdowns.has(k):
			_touch_down(_touchdowns[k], true)
		if k == fall_step:
			_fall_anchor = Vector2(position.x, minf(position.y, _flight_start.y))
			_set_nameplate_visible(false)
			fell_off.emit(self)
	_last_step = step
	var speed_x := 0.0
	if step < last:
		speed_x = (path[step + 1].x - path[step].x) / Knockback.DT
	if grounded[step] == 1:
		# On the ground: lying flat, or on their feet leaning into the skid.
		var target := _angle_target if _lying else clampf(speed_x / 700.0, -0.35, 0.35)
		_angle = lerpf(_angle, target, 1.0 - exp(-14.0 * delta))
		_skid(delta, absf(speed_x))
	else:
		_spin *= exp(-SPIN_DRAG * delta)
		_angle += _spin * delta
	_squash = move_toward(_squash, 0.0, delta * 4.0)
	# The fighter's spot follows the body, except over the chasm: there it stays at
	# cliff-top height (and, once they are falling, at the edge) so the camera stays up,
	# and only the picture drops, fading into the mist.
	var spot := point
	if _surface.size() >= 2 and TerrainGenerator.surface_y(_surface, point.x) > _flight_start.y + Knockback.CHASM_DROP:
		spot.y = minf(point.y, _flight_start.y)
	if fall_step >= 0 and step >= fall_step:
		spot = _fall_anchor
		visuals.modulate.a = 1.0 - smoothstep(FALL_FADE_START, FALL_FADE_END, point.y - _fall_anchor.y)
	position = spot
	_pose_body(_angle, point - spot)
	if steps >= float(last):
		_end_flight()


func _end_flight() -> void:
	if _flight["falls"]:
		if _knockout:
			# Knocked out over the edge: gone for good.
			visuals.modulate.a = 0.0
			_ko_keeps_pose = true
			_motion = Motion.NONE
			return
		_set_ground_x(spawn_x)
		_reset_visuals()
		# The nameplate comes back when they land, not while they drop in.
		_set_nameplate_visible(false)
		_lying = false
		_return_landed = false
		visuals.modulate.a = 0.0
		_motion = Motion.RETURN
		_motion_time = 0.0
		return
	var path: PackedVector2Array = _flight["path"]
	position = path[path.size() - 1]
	if _knockout:
		_motion = Motion.NONE
		if _lying:
			_angle = _angle_target
			_pose_body(_angle, Vector2.ZERO)
			_ko_keeps_pose = true
		else:
			# Still on their feet: the ordinary knockout fall-over plays from here.
			_reset_visuals()
		return
	_get_up_from = _angle
	_get_up_time = GET_UP_TIME if _lying else STEADY_TIME
	_motion = Motion.GET_UP
	_motion_time = 0.0


## A touchdown at `speed` (px/s, downward): lying down if they came in tipped over (when
## `can_lie`), otherwise a squash on their feet. Dust either way.
func _touch_down(speed: float, can_lie: bool) -> void:
	var tipped := wrapf(_angle, -PI, PI)
	_angle = tipped
	_lying = can_lie and absf(tipped) > LIE_ANGLE
	if _lying:
		_angle_target = signf(tipped) * PI * 0.5
	else:
		_angle_target = 0.0
		_squash = clampf(speed / 700.0, 0.25, 1.0)
	_spin *= TOUCHDOWN_SPIN_KEEP
	_spawn_dust(clampf(speed / 500.0, 0.6, 1.6))
	landed.emit(self, speed)


func _skid(delta: float, speed: float) -> void:
	if speed < SKID_DUST_SPEED:
		return
	_skid_timer -= delta
	if _skid_timer <= 0.0:
		_skid_timer = SKID_DUST_INTERVAL
		_spawn_dust(clampf(speed / 400.0, 0.35, 0.8))


func _spawn_dust(intensity: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var puff := DustPuff.new()
	puff.z_index = 6
	puff.launch(Vector2.UP, intensity)
	parent.add_child(puff)
	puff.global_position = global_position


func _finish_motion() -> void:
	_motion = Motion.NONE
	_reset_visuals()


## Tilts the art by `angle` about the middle of the body, letting that middle sink
## toward LYING_HEIGHT as the body tips over, then adds `offset` and the landing squash.
func _pose_body(angle: float, offset: Vector2) -> void:
	var middle := Vector2(0.0, torso_hitbox.position.y)
	var height := lerpf(-middle.y, LYING_HEIGHT, absf(sin(angle)))
	visuals.rotation = angle
	visuals.position = Vector2(0.0, -height) - middle.rotated(angle) + offset
	_apply_squash()


func _apply_squash() -> void:
	var facing := 1.0 if facing_right else -1.0
	visuals.scale = Vector2(facing * (1.0 + 0.1 * _squash), 1.0 - 0.18 * _squash)


## Moves to `x`, standing on the ground there.
func _set_ground_x(x: float) -> void:
	if _surface.size() >= 2:
		position = Vector2(x, TerrainGenerator.surface_y(_surface, x))
	else:
		position.x = x


func _reset_visuals() -> void:
	_turn = 1.0 if facing_right else -1.0
	_aim_shown = _aim_pose
	visuals.position = Vector2.ZERO
	visuals.rotation = 0.0
	visuals.modulate = Color.WHITE
	_apply_squash()
	_set_nameplate_visible(true)


func _set_nameplate_visible(shown: bool) -> void:
	var ui := get_node_or_null("UI") as CanvasItem
	if ui != null:
		# Mini clones (1 HP) never show a name and health bar.
		ui.visible = shown and not is_minion

func get_weapon() -> WeaponData:
	if character_data == null:
		return null
	return character_data.weapon

func get_launch_global_position() -> Vector2:
	return launch_point.global_position

## Each hitbox's outline in its own space (see _build_hitboxes).
var _hitbox_points: Dictionary = {}
## The arm's own hitbox (a limb), following the arm's angle; and the angle it was built at.
var arm_hitbox: Area2D
var _arm_hitbox_angle := INF


## Replaces the hitboxes' shapes with outlines traced from the art (FighterArt), mirrored
## when facing left, so a throw counts exactly where it touches the picture.
func _build_hitboxes() -> void:
	var outlines := {head_hitbox: FighterArt.head_outline(), torso_hitbox: FighterArt.body_outline(), limb_hitbox: FighterArt.legs_outline()}
	var mirror := 1.0 if facing_right else -1.0
	for box: Area2D in outlines:
		var local := PackedVector2Array()
		for p: Vector2 in outlines[box]:
			local.append(Vector2(p.x * mirror, p.y) - box.position)
		if mirror < 0.0:
			local.reverse()
		_hitbox_points[box] = local
		var polygon := box.get_node_or_null("Outline") as CollisionPolygon2D
		if polygon == null:
			for child in box.get_children():
				if child is CollisionShape2D:
					child.free()
			polygon = CollisionPolygon2D.new()
			polygon.name = "Outline"
			box.add_child(polygon)
		polygon.polygon = local
	_arm_hitbox_angle = INF
	_update_arm_hitbox()


## Rebuilds the arm's hitbox when the arm has moved.
func _update_arm_hitbox() -> void:
	if arm_hitbox == null:
		arm_hitbox = Area2D.new()
		arm_hitbox.name = "ArmHitbox"
		arm_hitbox.collision_layer = limb_hitbox.collision_layer
		arm_hitbox.collision_mask = limb_hitbox.collision_mask
		arm_hitbox.monitoring = limb_hitbox.monitoring
		arm_hitbox.set_meta(DamageCalculator.HIT_ZONE_META, DamageCalculator.ZONE_LIMB)
		var polygon := CollisionPolygon2D.new()
		polygon.name = "Outline"
		arm_hitbox.add_child(polygon)
		add_child(arm_hitbox)
	var angle := visuals.arm_angle
	if absf(angle - _arm_hitbox_angle) < 0.04:
		return
	_arm_hitbox_angle = angle
	var mirror := 1.0 if facing_right else -1.0
	var local := PackedVector2Array()
	for p: Vector2 in FighterArt.arm_outline(angle):
		local.append(Vector2(p.x * mirror, p.y))
	if mirror < 0.0:
		local.reverse()
	_hitbox_points[arm_hitbox] = local
	(arm_hitbox.get_node("Outline") as CollisionPolygon2D).polygon = local


## A hitbox's outline in global space.
func get_hitbox_outline(box: Area2D) -> PackedVector2Array:
	var points := PackedVector2Array()
	for p: Vector2 in _hitbox_points.get(box, PackedVector2Array()):
		points.append(box.global_transform * p)
	return points


## The zone ("head", "torso", "limb", or "" for none) a ball of `radius` centred at
## `point` touches: the outline it is closest to (or inside). Where outlines overlap the
## front-most drawing wins: head, then body, then legs.
func zone_at(point: Vector2, radius: float) -> String:
	var best := ""
	var best_distance := INF
	for box: Area2D in get_hitboxes():
		var distance := distance_to_outline(point, get_hitbox_outline(box))
		if distance <= radius + 0.5 and distance < best_distance - 0.75:
			best = DamageCalculator.get_zone_from_collider(box)
			best_distance = distance
	return best


## 0 inside `outline`, else the distance to its nearest edge.
static func distance_to_outline(point: Vector2, outline: PackedVector2Array) -> float:
	if outline.size() < 3:
		return INF
	if Geometry2D.is_point_in_polygon(point, outline):
		return 0.0
	var best := INF
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)))
	return best


func get_hitboxes() -> Array[Area2D]:
	var boxes: Array[Area2D] = [head_hitbox, torso_hitbox, limb_hitbox]
	if arm_hitbox != null:
		boxes.append(arm_hitbox)
	return boxes

func get_hitbox_rids() -> Array[RID]:
	var rids: Array[RID] = []
	for box: Area2D in get_hitboxes():
		rids.append(box.get_rid())
	return rids

## Global centre of a hit zone ("head", "torso" or "limb").
func get_hit_zone_global_position(zone: String) -> Vector2:
	match zone:
		"head":
			return head_hitbox.global_position
		"limb":
			return limb_hitbox.global_position
	return torso_hitbox.global_position

func get_distance_to_nearest_hitbox(point: Vector2) -> float:
	var best: float = INF
	for box: Area2D in get_hitboxes():
		best = minf(best, box.global_position.distance_to(point))
	return best

func pose_aim(world_angle: float) -> void:
	_aim_pose = world_angle if facing_right else wrapf(PI - world_angle, -PI, PI)


func pose_throw() -> void:
	_throw_time = 0.34


func _process(delta: float) -> void:
	visuals.grounded = _motion == Motion.NONE and not is_defeated() and not _celebrating
	if not visuals.grounded:
		# Flying, knocked out or celebrating: no turning animation, just the real facing.
		_turn = 1.0 if facing_right else -1.0
	if _motion != Motion.NONE:
		_update_motion(delta)
		return
	var facing := 1.0 if facing_right else -1.0
	if is_defeated():
		if _ko_keeps_pose:
			return
		_ko_time = minf(1.0, _ko_time + delta / 0.55)
		var fall := smoothstep(0.0, 1.0, _ko_time)
		visuals.rotation = -facing * fall * PI * 0.5
		visuals.position = Vector2(-facing * KO_OFFSET * fall, -sin(PI * fall) * 16.0)
		return
	if _celebrating:
		_celebrate_time += delta
		var hop := absf(sin(_celebrate_time * 5.0))
		visuals.arm_angle = -0.35 + 0.22 * sin(_celebrate_time * 10.0)
		visuals.rotation = facing * 0.1 * sin(_celebrate_time * 5.0)
		visuals.position = Vector2(0, -hop * 28.0)
		visuals.scale = Vector2(facing * (1.0 + 0.06 * (1.0 - hop)), 1.0 - 0.07 * (1.0 - hop))
		return
	_idle_phase = fmod(_idle_phase + 2.8 * delta, TAU)
	_recoil_time = maxf(0.0, _recoil_time - delta)
	_throw_time = maxf(0.0, _throw_time - delta)
	if _squash > 0.0:
		_squash = move_toward(_squash, 0.0, delta * 4.0)
		_apply_squash()
	var recoil := sin(PI * _recoil_time / 0.24)
	var release := sin(PI * _throw_time / 0.34)
	_aim_shown = lerp_angle(_aim_shown, _aim_pose, 1.0 - exp(-22.0 * delta))
	visuals.arm_angle = _aim_shown + release * 0.85
	_update_arm_hitbox()
	visuals.rotation = facing * (release * 0.06 - recoil * 0.16)
	# Feet stay planted: idle breathing is a slight stretch up from the feet, not a hop.
	visuals.position = Vector2(facing * (release * 3.0 - recoil * 5.0), 0.0)
	var breath := 0.012 * sin(_idle_phase * 2.0)
	# Turning around: a quick paper-thin flip through the middle, not a one-frame snap.
	_turn = move_toward(_turn, facing, delta * 2.0 / TURN_TIME)
	var shown_facing := sin(_turn * PI * 0.5)
	visuals.scale = Vector2(shown_facing * (1.0 + 0.1 * _squash), 1.0 - 0.18 * _squash + breath)
	visuals.foot_drop = _foot_drops(facing)


## How far the ground sits below each shoe (back foot, front foot in art space), up to a
## leg's reach, so on a slope the downhill foot steps down onto it.
func _foot_drops(facing: float) -> Vector2:
	if _surface.size() < 2:
		return Vector2.ZERO
	var drops := Vector2.ZERO
	for k in 2:
		var foot_x: float = -13.0 if k == 0 else 11.0
		var ground := TerrainGenerator.surface_y(_surface, position.x + facing * foot_x)
		drops[k] = clampf(ground - position.y, 0.0, MAX_FOOT_DROP)
	return drops
