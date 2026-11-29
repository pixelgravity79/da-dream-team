class_name NetMatch
extends Node
## Keeps one duel in step across two devices (online play).
##
## Both devices simulate the whole match from the same seeds (terrain and wind), so only
## the device whose player is on turn sends moves and the other replays them:
##   aim    {a, p}     live aim, about 15 times a second
##   fire   {a, p}     the throw; the replayed flight then waits for `clock`
##   tap    {time}     mid-air special at the thrower's exact flight_time
##   clock  {time}     how far the thrower's flight has got; the replay never runs ahead,
##                    so a tap always lands at the same moment on both screens
##   sync   {hp, x}    hit points and where each fighter stands after each turn
##                    (knockback included), correcting any drift
## Every message carries the match `epoch` and `turn`, and incoming messages are applied
## strictly in order, waiting until this device has reached the turn they belong to.
## Anything else (rematch, leaving) is passed on through `control_received`.
##
## `link` is NetSession on a real device, or a LoopbackLink in tests: any object with
## send(Dictionary), has_message(), peek_message() and take_message(). Fighter-select
## messages ("pick", "start") are left in the link for the select screen.

signal control_received(msg: Dictionary)

const AIM_INTERVAL := 1.0 / 15.0
## Messages that belong to the fighter-select screen, not the duel.
const SELECT_MESSAGES := ["pick", "start"]
## Clock value meaning "the thrower's flight is over; finish yours".
const FLIGHT_DONE := 1.0e9

var link: Object
var turn_manager: TurnManager
## Which match this is; rematches bump it so stale messages are dropped.
var epoch: int = 0
## HP and position corrections applied from `sync` (should stay 0: both devices
## simulate the same).
var corrections: int = 0

var _queue: Array[Dictionary] = []
var _aim_dirty := false
var _aim_timer := 0.0
var _last_clock := -1.0
## Set once "to_select" is read: everything after it belongs to the next screen.
var _leaving := false


func setup(p_link: Object, p_turn_manager: TurnManager) -> void:
	link = p_link
	turn_manager = p_turn_manager
	turn_manager.aim_changed.connect(_on_aim_changed)
	turn_manager.shot_fired.connect(_on_shot_fired)
	turn_manager.special_activated.connect(_on_special_activated)
	turn_manager.state_changed.connect(_on_state_changed)


## Starts a new match number; queued messages from the old one are dropped.
func begin_epoch(value: int) -> void:
	epoch = value
	_queue = _queue.filter(func(msg: Dictionary) -> bool: return int(msg.get("epoch", -1)) >= epoch)
	_aim_dirty = false
	_last_clock = -1.0


func send_control(msg: Dictionary) -> void:
	link.send(msg)


func pending_count() -> int:
	return _queue.size()


func _physics_process(delta: float) -> void:
	if turn_manager == null:
		return
	while not _leaving and link.has_message() and not SELECT_MESSAGES.has(link.peek_message().get("t")):
		var msg: Dictionary = link.take_message()
		_leaving = msg.get("t") == "to_select"
		_on_message(msg)
	while not _queue.is_empty() and _apply(_queue[0]):
		_queue.pop_front()
	_send_local_progress(delta)


# --- Outgoing: this device's player is on turn -----------------------------------

func _is_local_turn() -> bool:
	return turn_manager.is_locally_controlled(turn_manager.current_fighter)


func _send(type: String, fields: Dictionary = {}) -> void:
	var msg := {"t": type, "epoch": epoch, "turn": turn_manager.turn_number}
	msg.merge(fields)
	link.send(msg)


func _on_aim_changed(fighter: Fighter, _angle: float, _power: float) -> void:
	if turn_manager.state == TurnManager.State.AIMING and turn_manager.is_locally_controlled(fighter):
		_aim_dirty = true


func _on_shot_fired(fighter: Fighter, _projectile: Projectile) -> void:
	if not turn_manager.is_locally_controlled(fighter):
		return
	_aim_dirty = false
	_last_clock = -1.0
	_send("fire", {"a": turn_manager.aim_angle, "p": turn_manager.aim_power})


func _on_special_activated(fighter: Fighter, projectile: Projectile, _type: int) -> void:
	if turn_manager.is_locally_controlled(fighter) and not projectile.is_fragment:
		_send("tap", {"time": projectile.flight_time})


func _on_state_changed(previous: int, next: int) -> void:
	if not _is_local_turn():
		return
	if previous == TurnManager.State.IN_FLIGHT:
		_send("clock", {"time": FLIGHT_DONE})
	if next == TurnManager.State.TURN_END or next == TurnManager.State.MATCH_OVER:
		var hp: Array[float] = []
		var xs: Array[float] = []
		for fighter: Fighter in turn_manager.fighters:
			hp.append(fighter.current_hp)
			xs.append(fighter.position.x)
		_send("sync", {"hp": hp, "x": xs})


func _send_local_progress(delta: float) -> void:
	if not _is_local_turn():
		return
	match turn_manager.state:
		TurnManager.State.AIMING:
			_aim_timer -= delta
			if _aim_dirty and _aim_timer <= 0.0:
				_aim_dirty = false
				_aim_timer = AIM_INTERVAL
				_send("aim", {"a": turn_manager.aim_angle, "p": turn_manager.aim_power})
		TurnManager.State.IN_FLIGHT:
			var clock := turn_manager.get_flight_clock()
			if clock > _last_clock:
				_last_clock = clock
				_send("clock", {"time": clock})


# --- Incoming: the other device's player is on turn -------------------------------

func _on_message(msg: Dictionary) -> void:
	if int(msg.get("epoch", -1)) < epoch and msg.has("turn"):
		return
	_queue.append(msg)


## Applies the message if this device has reached its moment. Returns true when the
## message is used up (applied or stale), false to wait and keep the order.
func _apply(msg: Dictionary) -> bool:
	if not msg.has("turn"):
		control_received.emit(msg)
		return true
	var msg_epoch := int(msg.get("epoch", -1))
	if msg_epoch < epoch:
		return true
	if msg_epoch > epoch:
		return false
	var turn := int(msg["turn"])
	if turn > turn_manager.turn_number:
		return false
	var same_turn := turn == turn_manager.turn_number
	var state := turn_manager.state
	match str(msg.get("t", "")):
		"aim":
			if same_turn and state == TurnManager.State.TURN_START:
				return false
			if same_turn and state == TurnManager.State.AIMING:
				turn_manager.apply_network_aim(msg["a"], msg["p"])
			return true
		"fire":
			if same_turn and state == TurnManager.State.TURN_START:
				return false
			if same_turn and state == TurnManager.State.AIMING:
				turn_manager.apply_network_fire(msg["a"], msg["p"])
			return true
		"tap", "clock":
			if same_turn and state < TurnManager.State.IN_FLIGHT:
				return false
			if same_turn and state == TurnManager.State.IN_FLIGHT:
				if msg["t"] == "tap":
					turn_manager.apply_network_special(msg["time"])
				else:
					turn_manager.set_network_flight_limit(msg["time"])
			return true
		"sync":
			# Wait until this device has finished the turn too: knockback tumbles, and a
			# fall's damage, land during RESOLVING.
			if same_turn and state < TurnManager.State.TURN_END:
				return false
			_apply_hp(msg["hp"])
			_apply_positions(msg.get("x", []))
			return true
	return true


func _apply_hp(hp: Array) -> void:
	for i in mini(hp.size(), turn_manager.fighters.size()):
		var fighter: Fighter = turn_manager.fighters[i]
		var target := float(hp[i])
		if absf(fighter.current_hp - target) <= 0.01:
			continue
		corrections += 1
		push_warning("NetMatch: corrected %s HP %.1f -> %.1f" % [fighter.name, fighter.current_hp, target])
		if target < fighter.current_hp:
			fighter.apply_damage(fighter.current_hp - target)
		else:
			fighter.current_hp = target
			fighter.hp_bar.value = target


func _apply_positions(xs: Array) -> void:
	for i in mini(xs.size(), turn_manager.fighters.size()):
		var fighter: Fighter = turn_manager.fighters[i]
		var target := float(xs[i])
		if absf(fighter.position.x - target) <= 0.01:
			continue
		corrections += 1
		push_warning("NetMatch: corrected %s x %.1f -> %.1f" % [fighter.name, fighter.position.x, target])
		fighter.position = Vector2(target, TerrainGenerator.surface_y(turn_manager.terrain_surface, target))
