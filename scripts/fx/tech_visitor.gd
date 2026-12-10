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

const CHANCE := 1.0 / 3.0
## He never comes in the first turns, nor twice in a row.
const FIRST_TURN := 3
const PHONE_DAMAGE := 5.0
## Where he stops: in the middle of the screen, this far down it (fraction of its height).
const HOVER_DOWN := 0.46
const DESCEND_TIME := 1.0
const SETTLE_TIME := 0.25
const WIND_UP_TIME := 0.5
const RELEASE_TIME := 0.14
const PHONE_FLIGHT := 0.55
const LINGER_TIME := 0.4
const ASCEND_TIME := 0.85
const ART_SCALE := 1.0
const CLOUD_WHITE := Color(0.99, 0.995, 1.0)
const CLOUD_SHADE := Color(0.78, 0.85, 0.94)
const CLOUD_INK := Color(0.1, 0.12, 0.2)
## The cloud's lobes: centre, radius. Merged into one silhouette (see cloud_shape).
const CLOUD_PUFFS := [
	[Vector2(-38, 5), 14.0], [Vector2(-22, -5), 18.0], [Vector2(0, -11), 21.0],
	[Vector2(22, -5), 18.0], [Vector2(39, 5), 13.0], [Vector2(-12, 8), 17.0], [Vector2(14, 8), 17.0],
]
## Little puffs the cloud leaves behind as it moves.
const WISP_GAP := 0.06
const WISP_LIFE := 0.6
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
## Fades in on the way down and out on the way up.
var fade := 0.0
## The cloud's squash when he settles (stretches wide, then springs back).
var squash := 0.0
var _last_drop := 0.0
var _wisp_wait := 0.0
## [global position, age, radius] for each trailing puff.
var _wisps: Array[Array] = []
static var _cloud_shape := PackedVector2Array()
## 0 = above the top of the screen, 1 = hovering in place. He stays pinned to the
## screen while the camera settles.
var drop := 0.0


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
	if not visible:
		return
	var view := _view_rect()
	var above := view.position.y - 190.0
	# A gentle float while he hovers: he and the cloud bob and sway together.
	_bob += delta
	var hover := smoothstep(0.6, 1.0, drop)
	var float_y := sin(_bob * 2.4) * 3.0 * hover
	global_position = Vector2(view.position.x + view.size.x * 0.5, lerpf(above, view.position.y + view.size.y * HOVER_DOWN, drop) + float_y)
	rotation = sin(_bob * 1.6) * 0.025 * hover
	modulate.a = fade
	cloud.scale = Vector2(1.0 + squash, 1.0 - squash * 0.7)
	art.position.y = -6.0 + squash * 10.0
	if not _phone_flying:
		phone.position = _hand()
		phone.rotation = art.arm_angle * signf(art.scale.x)
	_update_wisps(delta)


## Puffs trail behind the cloud while it moves, drifting apart and fading.
func _update_wisps(delta: float) -> void:
	var moving := absf(drop - _last_drop) > 0.0005
	var going_down := drop > _last_drop
	_last_drop = drop
	_wisp_wait -= delta
	if moving and _wisp_wait <= 0.0:
		_wisp_wait = WISP_GAP
		var side := randf_range(-30.0, 30.0)
		_wisps.append([cloud.global_position + Vector2(side, -14.0 if going_down else 18.0), 0.0, randf_range(5.0, 9.0)])
	for wisp in _wisps:
		wisp[1] = float(wisp[1]) + delta
	_wisps = _wisps.filter(func(w: Array) -> bool: return float(w[1]) < WISP_LIFE)
	cloud.queue_redraw()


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
	drop = 0.0
	_last_drop = 0.0
	fade = 0.0
	squash = 0.0
	_wisps.clear()
	modulate.a = 0.0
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
	# Drifts down, fading in, and eases to a stop; the cloud gives a little as he settles.
	_tween.tween_property(self, "drop", 1.0, DESCEND_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "fade", 1.0, 0.35)
	_tween.parallel().tween_property(self, "squash", 0.14, 0.18).set_delay(DESCEND_TIME - 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "squash", 0.0, SETTLE_TIME).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	# Wind up: an underarm swing (back and low, clear of his face), then the arm whips
	# forward and up and the phone goes.
	_tween.parallel().tween_callback(func() -> void: _sound("PHONE"))
	_tween.tween_property(art, "arm_angle", 2.5, WIND_UP_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(art, "arm_angle", -0.5, RELEASE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_throw)
	# Follow through, then the arm eases back to rest while the phone flies.
	_tween.tween_property(art, "arm_angle", 0.4, PHONE_FLIGHT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_hit)
	_tween.tween_interval(LINGER_TIME)
	# A small dip before he rises away, fading out near the top.
	_tween.tween_property(self, "drop", 1.04, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "drop", 0.0, ASCEND_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(self, "fade", 0.0, 0.3).set_delay(ASCEND_TIME - 0.3)
	_tween.tween_callback(_finish)


## Stops a visit at once (a new match, leaving).
func cancel() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	visible = false
	phone.visible = false
	_phone_flying = false
	phone.modulate.a = 1.0
	phone.scale = Vector2.ONE
	_wisps.clear()
	target = null


func _throw() -> void:
	_sound("THROW", -2.0)
	if not is_instance_valid(target):
		return
	_phone_flying = true
	var from := phone.global_position
	var to := target.global_position + Vector2(0, -70)
	var peak := Vector2((from.x + to.x) * 0.5, minf(from.y, to.y) - 90.0)
	var spin := signf(to.x - from.x)
	var start_angle := phone.rotation
	var flight := create_tween()
	flight.tween_method(func(t: float) -> void:
		phone.global_position = from.lerp(peak, t).lerp(peak.lerp(to, t), t)
		phone.rotation = start_angle + t * TAU * 2.0 * spin, 0.0, 1.0, PHONE_FLIGHT)


func _hit() -> void:
	# The phone bounces off and fades rather than vanishing.
	var bounce := create_tween()
	var back := -signf(phone.global_position.x - global_position.x)
	var from := phone.global_position
	var angle := phone.rotation
	bounce.tween_method(func(t: float) -> void:
		phone.global_position = from + Vector2(back * 50.0 * t, -60.0 * t + 90.0 * t * t)
		phone.rotation = angle + back * 5.0 * t
		phone.modulate.a = 1.0 - t * t, 0.0, 1.0, 0.4)
	bounce.tween_callback(func() -> void:
		phone.visible = false
		phone.modulate.a = 1.0)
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


## The cloud's outline: its lobes merged into one rounded silhouette (built once).
static func cloud_shape() -> PackedVector2Array:
	if not _cloud_shape.is_empty():
		return _cloud_shape
	var shape := PackedVector2Array()
	for puff: Array in CLOUD_PUFFS:
		var lobe := PackedVector2Array()
		for i in 36:
			var t := TAU * i / 36.0
			lobe.append(puff[0] + Vector2(cos(t), sin(t)) * float(puff[1]))
		if shape.is_empty():
			shape = lobe
			continue
		for piece in Geometry2D.merge_polygons(shape, lobe):
			if not Geometry2D.is_polygon_clockwise(piece):
				shape = piece
				break
	_cloud_shape = shape
	return shape


## His cloud: an ink outline, a shaded underside, a bright top with highlights, a few
## lobe creases underneath, and the puffs it leaves behind.
func _draw_cloud() -> void:
	var item := cloud
	Smooth.begin(item)
	for wisp in _wisps:
		var life := float(wisp[1]) / WISP_LIFE
		var at := item.to_local(wisp[0])
		Smooth.circle(item, at, float(wisp[2]) * (1.0 + life * 0.6), Color(CLOUD_WHITE, 0.55 * (1.0 - life)))
	var shape := cloud_shape()
	for ring in Geometry2D.offset_polygon(shape, 2.6, Geometry2D.JOIN_ROUND):
		if not Geometry2D.is_polygon_clockwise(ring):
			Smooth.fill(item, ring, CLOUD_INK)
	Smooth.fill(item, shape, CLOUD_SHADE)
	# The lit top: the silhouette nudged up and in, kept inside the cloud.
	var lifted := PackedVector2Array()
	for point in shape:
		lifted.append(point * Vector2(0.94, 0.86) + Vector2(-1.5, -4.5))
	for piece in Geometry2D.intersect_polygons(lifted, shape):
		Smooth.fill(item, piece, CLOUD_WHITE)
	# Creases where the lower lobes meet.
	for crease: Vector2 in [Vector2(-25, 10), Vector2(1, 13), Vector2(26, 10)]:
		Smooth.arc(item, crease + Vector2(0, -8), 8.0, PI * 0.25, PI * 0.75, Color(CLOUD_SHADE.darkened(0.12), 0.9), 1.6)
	# Highlights on the top lobes.
	for spark: Array in [[Vector2(-6, -21), 5.5], [Vector2(-27, -13), 3.8], [Vector2(17, -14), 3.2]]:
		Smooth.circle(item, spark[0], spark[1], Color(1, 1, 1, 0.95))
	Smooth.end(item)
