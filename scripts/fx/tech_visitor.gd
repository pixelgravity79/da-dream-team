class_name TechVisitor
extends Node2D
## The Tech Visitor: in two-player matches (two humans on one device, or Two Devices),
## after a shot there is a CHANCE that he floats down on a little cloud, throws his
## phone at whoever has the most health (PHONE_DAMAGE), and floats away again.
##
## He runs in TurnManager's INTERLUDE, between the shot and the end of the turn, so
## online the thrower's end-of-turn health sync already includes his hit. Whether he
## comes and who he aims at are decided from the shared-seed TurnManager.rng and the
## fighters' health, so both devices see the same visit.

signal visited(target: Fighter)
signal phone_hit(target: Fighter, damage: float)

const CHANCE := 0.2
## He never comes in the first turns, nor twice in a row.
const FIRST_TURN := 3
const PHONE_DAMAGE := 5.0
## Where he hovers: this far down the screen (fraction of its height), and across it
## (on the far side from his target, so the phone has room to fly).
const HOVER_DOWN := 0.46
const HOVER_ACROSS := 0.36
const DESCEND_TIME := 0.9
const WIND_UP_TIME := 0.45
const PHONE_FLIGHT := 0.55
const LINGER_TIME := 0.45
const ASCEND_TIME := 0.7
const ART_SCALE := 1.0
const CLOUD_WHITE := Color(0.98, 0.99, 1.0)
const CLOUD_SHADE := Color(0.8, 0.86, 0.94)
## The arm (FighterArt art space): shoulder pivot and where the hand is along the arm.
const SHOULDER := Vector2(6, -78)
const HAND := Vector2(26, 2)
const ArenaSfxScript = preload("res://scripts/fx/arena_sfx.gd")

var turn_manager: TurnManager
## How likely a visit is after each shot (tests raise it).
var chance := CHANCE
## Decides whether a visit may happen at all (the arena: two humans, no boss).
var allowed: Callable
var art: FighterArt
var cloud: Node2D
var phone: TechPhone
var _phone_flying := false
var target: Fighter
var _last_visit_turn := -100
var _tween: Tween
var _bob := 0.0
## 0 = above the top of the screen, 1 = hovering in place. He stays pinned to the
## screen while the camera settles.
var drop := 0.0
var _across := 0.5


static func character() -> CharacterData:
	var data := CharacterData.new()
	data.fighter_id = "tech_visitor"
	data.display_name = "Tech Visitor"
	data.max_hp = 1.0
	data.body_color = Color(0.11, 0.14, 0.24)
	data.head_color = Color(0.55, 0.38, 0.28)
	data.accent_color = Color(0.85, 0.9, 0.2)
	data.face_texture = load("res://resources/faces/tech_guy.png")
	return data


func _ready() -> void:
	visible = false
	z_index = 40
	art = FighterArt.new()
	art.character = character()
	art.scale = Vector2.ONE * ART_SCALE
	art.position = Vector2(0, -6)
	add_child(art)
	# The cloud goes in front of his feet.
	cloud = Node2D.new()
	cloud.name = "Cloud"
	cloud.draw.connect(_draw_cloud)
	add_child(cloud)
	phone = TechPhone.new()
	phone.visible = false
	phone.z_index = 1
	add_child(phone)
	if turn_manager != null:
		turn_manager.interlude = maybe_visit
		turn_manager.match_started.connect(func(_roster: Array) -> void: cancel())


func _process(delta: float) -> void:
	if visible:
		var view := _view_rect()
		var above := view.position.y - 170.0
		global_position = Vector2(view.position.x + view.size.x * _across, lerpf(above, view.position.y + view.size.y * HOVER_DOWN, drop))
		_bob += delta
		art.position.y = -6.0 + sin(_bob * 3.2) * 2.0
		if not _phone_flying:
			phone.position = _hand()
			phone.rotation = art.arm_angle * signf(art.scale.x)


## TurnManager.interlude: returns true (and starts the visit) when he comes this turn.
func maybe_visit(just_threw: Fighter) -> bool:
	if turn_manager == null or (allowed.is_valid() and not allowed.call()):
		return false
	if turn_manager.turn_number < FIRST_TURN or turn_manager.turn_number - _last_visit_turn <= 1:
		return false
	# Always one roll when he could come, so both devices stay on the same random numbers.
	if not rolls_visit(turn_manager.rng, chance):
		return false
	var aim := pick_target(turn_manager.get_alive_fighters(), just_threw)
	if aim == null:
		return false
	_last_visit_turn = turn_manager.turn_number
	visit(aim)
	return true


## One roll of the dice: true (`odds` of the time) when he comes.
static func rolls_visit(rng: RandomNumberGenerator, odds: float = CHANCE) -> bool:
	return rng.randf() < odds


## Whoever has the most health; a tie goes to whoever just threw. Nobody on 1 HP or less
## (his phone never knocks anyone out).
static func pick_target(fighters: Array[Fighter], just_threw: Fighter) -> Fighter:
	var best: Fighter = null
	for fighter in fighters:
		if fighter.is_minion or fighter.current_hp <= 1.0:
			continue
		if best == null or fighter.current_hp > best.current_hp or (is_equal_approx(fighter.current_hp, best.current_hp) and fighter == just_threw):
			best = fighter
	return best


## The damage his phone does to `fighter`: PHONE_DAMAGE, but always leaving 1 HP.
static func damage_for(fighter: Fighter) -> float:
	return minf(PHONE_DAMAGE, fighter.current_hp - 1.0)


## Floats down, throws the phone at `aim`, floats away, then ends the interlude.
func visit(aim: Fighter) -> void:
	cancel()
	target = aim
	var view := _view_rect()
	var on_right := aim.global_position.x > view.get_center().x
	_across = HOVER_ACROSS if on_right else 1.0 - HOVER_ACROSS
	drop = 0.0
	modulate.a = 1.0
	visible = true
	_process(0.0)
	# Face the target.
	art.scale.x = ART_SCALE * (1.0 if on_right else -1.0)
	art.arm_angle = 0.6
	_phone_flying = false
	phone.visible = true
	phone.position = _hand()
	_sound("FALL", -4.0)
	visited.emit(aim)
	_tween = create_tween()
	_tween.tween_property(self, "drop", 1.0, DESCEND_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Wind up: the arm swings back, then the phone goes.
	_tween.tween_callback(func() -> void: _sound("PHONE"))
	_tween.tween_property(art, "arm_angle", -2.3, WIND_UP_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_throw)
	_tween.tween_property(art, "arm_angle", 0.4, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(PHONE_FLIGHT - 0.18)
	_tween.tween_callback(_hit)
	_tween.tween_interval(LINGER_TIME)
	_tween.tween_property(self, "drop", 0.0, ASCEND_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_finish)


## Stops a visit at once (a new match, leaving).
func cancel() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	visible = false
	phone.visible = false
	_phone_flying = false
	target = null


func _throw() -> void:
	_sound("THROW", -2.0)
	if not is_instance_valid(target):
		return
	_phone_flying = true
	var from := phone.global_position
	var to := target.global_position + Vector2(0, -70)
	var peak := Vector2((from.x + to.x) * 0.5, minf(from.y, to.y) - 90.0)
	var flight := create_tween()
	flight.tween_method(func(t: float) -> void:
		phone.global_position = from.lerp(peak, t).lerp(peak.lerp(to, t), t)
		phone.rotation = t * TAU * 2.0 * signf(to.x - from.x), 0.0, 1.0, PHONE_FLIGHT)


func _hit() -> void:
	phone.visible = false
	if turn_manager == null or turn_manager.state != TurnManager.State.INTERLUDE or not is_instance_valid(target):
		return
	var damage := damage_for(target)
	if damage > 0.0:
		target.apply_damage(damage, "torso")
		phone_hit.emit(target, damage)
	_sound("HIT")
	var feedback := get_parent().get_node_or_null("HitFeedback")
	if feedback != null and feedback.has_method("spawn_impact"):
		feedback.call("spawn_impact", target.global_position + Vector2(0, -70), Vector2.UP, TechPhone.BODY, 0.6)


func _finish() -> void:
	visible = false
	target = null
	if turn_manager != null:
		turn_manager.end_interlude()


func _hand() -> Vector2:
	return art.position + art.transform.basis_xform(SHOULDER + HAND.rotated(art.arm_angle))


func _view_rect() -> Rect2:
	var inverse := get_viewport().get_canvas_transform().affine_inverse()
	var size := get_viewport().get_visible_rect().size
	var top_left := inverse * Vector2.ZERO
	return Rect2(top_left, inverse.basis_xform(size))


func _sound(cue_name: String, volume: float = 0.0) -> void:
	var sfx := get_parent().get_node_or_null("SFX")
	if sfx != null and sfx.has_method("_play") and ArenaSfxScript.Cue.has(cue_name):
		sfx.call("_play", ArenaSfxScript.Cue[cue_name], volume)


## His little cloud, under his feet.
func _draw_cloud() -> void:
	var item := cloud
	Smooth.begin(item)
	var puffs := [[Vector2(-34, 2), 16.0], [Vector2(-14, -6), 20.0], [Vector2(10, -4), 21.0], [Vector2(32, 3), 15.0], [Vector2(0, 8), 22.0]]
	for puff: Array in puffs:
		Smooth.circle(item, puff[0] + Vector2(0, 4), puff[1] + 2.5, Color(0.08, 0.1, 0.16, 0.85))
	for puff: Array in puffs:
		Smooth.circle(item, puff[0] + Vector2(0, 3), puff[1], CLOUD_SHADE)
	for puff: Array in puffs:
		Smooth.circle(item, puff[0] + Vector2(-2, -1), puff[1] - 3.0, CLOUD_WHITE)
	Smooth.end(item)
