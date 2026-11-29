class_name Fighter
extends Node2D

signal damaged(fighter: Fighter, amount: float, hit_zone: String, remaining_hp: float)
signal defeated(fighter: Fighter)
## Went over a cliff edge (knockback) and is dropping into the chasm.
signal fell_off(fighter: Fighter)
## Back on their starting spot after a fall (TurnManager then takes the fall damage).
signal returned(fighter: Fighter)

## Every fighter joins this group (splash damage and lookups use it).
const GROUP := &"fighters"

## Knockback movement (see Knockback for where a hit sends a fighter).
enum Motion { NONE, TUMBLE, FALL, RETURN, LAUNCH }
## Tumbling speed along the ground (px/s), and the shortest push that rolls them over.
const TUMBLE_SPEED := 380.0
const ROLL_DISTANCE := 50.0
## The drop into the chasm, and the drop from the sky back onto their spot (s, px).
const FALL_TIME := 1.0
const FALL_GRAVITY := 2000.0
const RETURN_TIME := 0.6
const RETURN_HEIGHT := 560.0
## A knockout's flight (s, px).
const LAUNCH_TIME := 0.95
const LAUNCH_HEIGHT := 130.0
## Where the knockout pose ends up (see _process).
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

var _idle_phase := 0.0
var _aim_pose := 0.25
var _throw_time := 0.0
var _recoil_time := 0.0
var _ko_time := 0.0
var _motion := Motion.NONE
var _motion_time := 0.0
var _motion_duration := 1.0
var _motion_from := 0.0
var _motion_to := 0.0
var _motion_falls := false
var _motion_roll := false
## +1 when pushed right, -1 when pushed left.
var _motion_spin := 1.0
var _fall_start_rotation := 0.0
## The ground being walked on (empty: keep the current height).
var _surface := PackedVector2Array()

@onready var visuals: FighterArt = $Visuals
@onready var head_hitbox: Area2D = $HeadHitbox
@onready var torso_hitbox: Area2D = $TorsoHitbox
@onready var limb_hitbox: Area2D = $LimbHitbox
@onready var name_label: Label = $UI/NameLabel
@onready var hp_bar: ProgressBar = $UI/HPBar
@onready var launch_point: Marker2D = $LaunchPoint

func _ready() -> void:
	add_to_group(GROUP)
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
	_throw_time = 0.0
	_recoil_time = 0.0
	_ko_time = 0.0
	_idle_phase = fposmod(position.x, TAU)
	_motion = Motion.NONE
	_reset_visuals()
	visuals.arm_angle = _aim_pose
	name_label.text = data.display_name
	hp_bar.max_value = data.max_hp
	hp_bar.value = current_hp

## Extra hit points for this match only (the fighter who throws second gets a head start).
func grant_head_start(fraction: float) -> void:
	max_hp = roundf(character_data.max_hp * (1.0 + fraction))
	current_hp = max_hp
	hp_bar.max_value = max_hp
	hp_bar.value = current_hp


func set_facing(right: bool) -> void:
	facing_right = right
	visuals.scale.x = 1.0 if right else -1.0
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
	hp_bar.value = current_hp
	if final_damage > 0.0:
		_recoil_time = 0.24
	damaged.emit(self, final_damage, hit_zone, current_hp)
	if current_hp <= 0.0:
		defeated.emit(self)
	return final_damage

func is_defeated() -> bool:
	return current_hp <= 0.0


# --- Knockback ---------------------------------------------------------------------

## Stands the fighter on their starting spot on `surface` (a new match, or back from a
## fall) and stops any knockback movement.
func place_at_home(surface: PackedVector2Array) -> void:
	_surface = surface
	_motion = Motion.NONE
	_set_ground_x(spawn_x)
	home_position = position
	_reset_visuals()


## Tumbles along the ground to `to_x` and stays there. With `falls`, `to_x` is a cliff
## edge: they go over it (fell_off), drop into the chasm, and land back on their spot
## from the sky (returned).
func knock_back(to_x: float, falls: bool, surface: PackedVector2Array) -> void:
	_surface = surface
	var distance := absf(to_x - position.x)
	_begin_motion(Motion.TUMBLE, clampf(0.22 + distance / TUMBLE_SPEED, 0.3, 0.75), to_x, falls)
	_motion_roll = distance >= ROLL_DISTANCE or falls


## A knockout: flies in an arc to `to_x` and lands lying down, or goes over the edge
## into the chasm when `falls` (and does not come back).
func launch_knockout(to_x: float, falls: bool, surface: PackedVector2Array) -> void:
	_surface = surface
	_begin_motion(Motion.LAUNCH, LAUNCH_TIME, to_x, falls)


## False while tumbling, falling or coming back (TurnManager waits for this).
func is_settled() -> bool:
	return _motion == Motion.NONE


func get_motion() -> Motion:
	return _motion


func _begin_motion(kind: Motion, duration: float, to_x: float, falls: bool) -> void:
	_motion = kind
	_motion_time = 0.0
	_motion_duration = duration
	_motion_from = position.x
	_motion_to = to_x
	_motion_falls = falls
	if absf(to_x - position.x) > 0.5:
		_motion_spin = signf(to_x - position.x)
	else:
		_motion_spin = -1.0 if facing_right else 1.0
	_recoil_time = 0.0
	_ko_time = 0.0


func _update_motion(delta: float) -> void:
	_motion_time += delta
	var t := clampf(_motion_time / _motion_duration, 0.0, 1.0)
	match _motion:
		Motion.TUMBLE:
			_set_ground_x(lerpf(_motion_from, _motion_to, 1.0 - pow(1.0 - t, 2.0)))
			var hop := sin(PI * t) * minf(26.0, absf(_motion_to - _motion_from) * 0.3 + 6.0)
			var turn := _motion_spin * TAU * smoothstep(0.0, 1.0, t) if _motion_roll else _motion_spin * 0.35 * sin(PI * t)
			_pose_about_torso(turn, Vector2(0.0, -hop))
			if t >= 1.0:
				_set_ground_x(_motion_to)
				if _motion_falls:
					_begin_fall()
				else:
					_finish_motion()
		Motion.LAUNCH:
			_set_ground_x(lerpf(_motion_from, _motion_to, t))
			var facing := 1.0 if facing_right else -1.0
			var lying := -facing * PI * 0.5
			var turn := lerpf(0.0, lying + _motion_spin * TAU, t)
			var arc := 4.0 * LAUNCH_HEIGHT * t * (1.0 - t)
			# Spin about the middle in the air, settle onto the knockout pose on landing.
			var torso := Vector2(0.0, torso_hitbox.position.y)
			var airborne := torso - torso.rotated(turn)
			visuals.rotation = turn
			visuals.position = airborne.lerp(Vector2(-facing * KO_OFFSET, 0.0), t) + Vector2(0.0, -arc)
			if t >= 1.0:
				_set_ground_x(_motion_to)
				if _motion_falls:
					_begin_fall()
				else:
					_ko_time = 1.0
					_motion = Motion.NONE
		Motion.FALL:
			var seconds := _motion_time
			visuals.rotation = _fall_start_rotation + _motion_spin * TAU * 0.9 * t
			visuals.position = Vector2(_motion_spin * 110.0 * seconds, 0.5 * FALL_GRAVITY * seconds * seconds)
			visuals.modulate.a = 1.0 - smoothstep(0.55, 1.0, t)
			if t >= 1.0:
				if is_defeated():
					# A knockout over the edge stays gone.
					_motion = Motion.NONE
					_ko_time = 1.0
				else:
					_set_ground_x(spawn_x)
					_reset_visuals()
					# The nameplate comes back when they land, not while they drop in.
					_set_nameplate_visible(false)
					_begin_motion(Motion.RETURN, RETURN_TIME, spawn_x, false)
		Motion.RETURN:
			visuals.rotation = 0.0
			visuals.position = Vector2(0.0, -RETURN_HEIGHT * (1.0 - t * t))
			if t >= 1.0:
				_finish_motion()
				returned.emit(self)


func _begin_fall() -> void:
	_fall_start_rotation = visuals.rotation
	_motion = Motion.FALL
	_motion_time = 0.0
	_motion_duration = FALL_TIME
	_set_nameplate_visible(false)
	fell_off.emit(self)


func _finish_motion() -> void:
	_motion = Motion.NONE
	_reset_visuals()


## Rotates the art by `turn` about the middle of the body (not the feet), plus `offset`.
func _pose_about_torso(turn: float, offset: Vector2) -> void:
	var torso := Vector2(0.0, torso_hitbox.position.y)
	visuals.rotation = turn
	visuals.position = torso - torso.rotated(turn) + offset


## Moves to `x`, standing on the ground there.
func _set_ground_x(x: float) -> void:
	if _surface.size() >= 2:
		position = Vector2(x, TerrainGenerator.surface_y(_surface, x))
	else:
		position.x = x


func _reset_visuals() -> void:
	visuals.position = Vector2.ZERO
	visuals.rotation = 0.0
	visuals.modulate = Color.WHITE
	_set_nameplate_visible(true)


func _set_nameplate_visible(shown: bool) -> void:
	var ui := get_node_or_null("UI") as CanvasItem
	if ui != null:
		ui.visible = shown

func get_weapon() -> WeaponData:
	if character_data == null:
		return null
	return character_data.weapon

func get_launch_global_position() -> Vector2:
	return launch_point.global_position

func get_hitboxes() -> Array[Area2D]:
	var boxes: Array[Area2D] = [head_hitbox, torso_hitbox, limb_hitbox]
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
	if _motion != Motion.NONE:
		_update_motion(delta)
		return
	var facing := 1.0 if facing_right else -1.0
	if is_defeated():
		_ko_time = minf(1.0, _ko_time + delta / 0.55)
		var fall := smoothstep(0.0, 1.0, _ko_time)
		visuals.rotation = -facing * fall * PI * 0.5
		visuals.position = Vector2(-facing * KO_OFFSET * fall, -sin(PI * fall) * 16.0)
		return
	_idle_phase = fmod(_idle_phase + 2.8 * delta, TAU)
	_recoil_time = maxf(0.0, _recoil_time - delta)
	_throw_time = maxf(0.0, _throw_time - delta)
	var recoil := sin(PI * _recoil_time / 0.24)
	var release := sin(PI * _throw_time / 0.34)
	visuals.arm_angle = _aim_pose + release * 0.85
	visuals.rotation = facing * (release * 0.06 - recoil * 0.16)
	visuals.position = Vector2(facing * (release * 3.0 - recoil * 5.0), -absf(sin(_idle_phase)) * 2.0)
