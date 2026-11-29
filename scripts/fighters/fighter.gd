class_name Fighter
extends Node2D

signal damaged(fighter: Fighter, amount: float, hit_zone: String, remaining_hp: float)
signal defeated(fighter: Fighter)

## Every fighter joins this group (splash damage and lookups use it).
const GROUP := &"fighters"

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
## This match's maximum: the character's max_hp plus any head start (grant_head_start).
var max_hp: float = 100.0

var _idle_phase := 0.0
var _aim_pose := 0.25
var _throw_time := 0.0
var _recoil_time := 0.0
var _ko_time := 0.0

@onready var visuals: FighterArt = $Visuals
@onready var head_hitbox: Area2D = $HeadHitbox
@onready var torso_hitbox: Area2D = $TorsoHitbox
@onready var limb_hitbox: Area2D = $LimbHitbox
@onready var name_label: Label = $UI/NameLabel
@onready var hp_bar: ProgressBar = $UI/HPBar
@onready var launch_point: Marker2D = $LaunchPoint

func _ready() -> void:
	add_to_group(GROUP)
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
	visuals.position = Vector2.ZERO
	visuals.rotation = 0.0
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
	var facing := 1.0 if facing_right else -1.0
	if is_defeated():
		_ko_time = minf(1.0, _ko_time + delta / 0.55)
		var fall := smoothstep(0.0, 1.0, _ko_time)
		visuals.rotation = -facing * fall * PI * 0.5
		visuals.position = Vector2(-facing * 18.0 * fall, -sin(PI * fall) * 16.0)
		return
	_idle_phase = fmod(_idle_phase + 2.8 * delta, TAU)
	_recoil_time = maxf(0.0, _recoil_time - delta)
	_throw_time = maxf(0.0, _throw_time - delta)
	var recoil := sin(PI * _recoil_time / 0.24)
	var release := sin(PI * _throw_time / 0.34)
	visuals.arm_angle = _aim_pose + release * 0.85
	visuals.rotation = facing * (release * 0.06 - recoil * 0.16)
	visuals.position = Vector2(facing * (release * 3.0 - recoil * 5.0), -absf(sin(_idle_phase)) * 2.0)
