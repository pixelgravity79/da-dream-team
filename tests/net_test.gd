extends SceneTree
## Online play without a network: a "host" and a "guest" arena, each in its own
## SubViewport (so each has its own physics world), joined by a LoopbackLink that delays
## every message by a few frames. Each device plays its own turns through the normal
## TurnManager API, including mid-air specials, and every turn the two devices must agree
## on wind, impacts, hits, special timing and hit points.
##
##   godot --headless --path . --import
##   godot --headless --path . --fixed-fps 60 --script res://tests/net_test.gd

const TURNS := 4
const TIMEOUT := 40.0
## [elevation (rad, up is negative), power, tap after seconds (-1 = no tap)] per turn.
const SHOTS := [[-0.95, 0.72, 0.42], [-0.9, 0.7, 0.5], [-1.05, 0.68, -1.0], [-0.85, 0.74, 0.3]]
## On these turns the thrower aims with AimSolver instead (no tap), so each player lands a
## hit and knockback has to come out the same on both devices.
const AIMED_TURNS := [2, 3]

var _checks := 0
var _failures := 0
var _time := 0.0
var _started := false
var _devices: Array[Dictionary] = []
var _rematch_time := -1.0


func _process(delta: float) -> bool:
	if not _started:
		_started = true
		_start()
		return false
	_time += delta
	if _change_time >= 0.0:
		_run_change_ask(delta)
		return _change_time < 0.0 and _change_step >= 2
	if _rematch_time >= 0.0:
		# Phase 2: the guest asked for a rematch; the host picked the seeds for both.
		_rematch_time += delta
		if _rematch_time > 1.0:
			_report_rematch()
			return _change_time < 0.0
		return false
	for device in _devices:
		_drive(device, delta)
	var done := _devices.all(func(d: Dictionary) -> bool: return _finished(d))
	if done or _time > TIMEOUT:
		_report(done)
		if _failures > 0 or not done:
			_finish()
			return true
		_rematch_time = 0.0
		_devices[1]["arena"].rematch()
	return false


func _report_rematch() -> void:
	var host: Node = _devices[0]["arena"]
	var guest: Node = _devices[1]["arena"]
	_check(host.net_match.epoch == 1 and guest.net_match.epoch == 1, "a rematch asked for by the guest starts match 2 on both devices")
	_check(host.current_terrain_seed == guest.current_terrain_seed and host.current_terrain_seed != 31 and host.terrain_surface == guest.terrain_surface, "both devices build the same new cliffs for the rematch")
	var fresh := true
	for device in _devices:
		var turns: TurnManager = device["turns"]
		fresh = fresh and turns.turn_number == 1
		for fighter: Fighter in turns.fighters:
			fresh = fresh and is_equal_approx(fighter.current_hp, fighter.max_hp) and is_equal_approx(fighter.position.x, fighter.spawn_x)
	_check(fresh, "the rematch starts at turn 1 with full hit points, everyone back on their spot, on both devices")
	_check(_devices[0]["turns"].wind_system.level == _devices[1]["turns"].wind_system.level, "both devices roll the same wind for the rematch")
	# Phase 3: the host asks to change fighters through the pause menu; the guest says no.
	_change_time = 0.0
	_rematch_time = -1.0


var _change_time := -1.0
var _change_step := 0


func _run_change_ask(delta: float) -> void:
	_change_time += delta
	var host: PauseMenu = _devices[0]["arena"].pause_menu
	var guest: PauseMenu = _devices[1]["arena"].pause_menu
	match _change_step:
		0:
			host.open()
			host.ask_change()
			_change_step = 1
			_change_time = 0.0
		1:
			if _change_time > 0.6:
				_check(guest.ask_state == PauseMenu.Ask.ASKED_BY_OTHER and guest.is_open(), "online, the other device is asked to agree to change fighters")
				_check(not _devices[0]["arena"].get_tree().paused, "online, nobody's game is paused")
				guest.answer(false)
				_change_step = 2
				_change_time = 0.0
		2:
			if _change_time > 0.6:
				_check(host.ask_state == PauseMenu.Ask.NONE and is_instance_valid(_devices[0]["arena"]) and is_instance_valid(_devices[1]["arena"]), "when they say no, both keep playing")
				_finish()
				_change_time = -1.0


func _start() -> void:
	if Achievements.path != "user://test_achievements.cfg":
		# Never touch the player's own achievements.
		Profiles.enabled = false
		Achievements.path = "user://test_achievements.cfg"
		PlayerStats.path = "user://test_stats.cfg"
		PlayerStats.reset()
		Achievements.reset()
	print("== Beanie Masters online sync test ==")
	var links := LoopbackLink.make_pair()
	for i in 2:
		links[i].delay_frames = 8
		root.add_child(links[i])
		var viewport := SubViewport.new()
		viewport.world_2d = World2D.new()
		viewport.size = Vector2i(1280, 720)
		root.add_child(viewport)
		MatchSetup.apply_on_start = false
		var arena: Node = (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
		arena.set("player_one_roster_index", 0)
		arena.set("player_two_roster_index", 1)
		arena.set("terrain_seed", 31)
		arena.net_link = links[i]
		arena.net_local_slot = i
		arena.net_rng_seed = 4242
		var turns := arena.get_node("TurnManager") as TurnManager
		turns.turn_start_delay = 0.2
		turns.resolve_delay = 0.25
		var device := {"name": ["host", "guest"][i], "slot": i, "arena": arena, "turns": turns, "link": links[i], "log": [], "tapped": -1, "fired": -1, "aim_time": 0.0}
		turns.turn_started.connect(func(_f: Fighter, n: int) -> void: device["log"].append("turn %d wind %d" % [n, turns.wind_system.level]))
		turns.projectile_impacted.connect(func(_p: Projectile, hit: ProjectileHit) -> void: device["log"].append("impact %.4f,%.4f" % [hit.position.x, hit.position.y]))
		turns.fighter_hit.connect(func(target: Fighter, _a: Fighter, damage: float, zone: String) -> void: device["log"].append("hit %s %.3f %s" % [target.name, damage, zone]))
		turns.fighter_knocked_back.connect(func(target: Fighter, to_x: float, falls: bool) -> void: device["log"].append("knock %s %.3f %s" % [target.name, to_x, falls]))
		turns.special_activated.connect(func(_f: Fighter, p: Projectile, type: int) -> void: device["log"].append("special %d at %.5f" % [type, p.flight_time]))
		viewport.add_child(arena)
		# The Tech Visitor comes often here, so his visits are checked for sync too.
		var visitor: TechVisitor = arena.get("tech_visitor")
		visitor.chance = 0.6
		visitor.phone_hit.connect(func(target: Fighter, damage: float) -> void: device["log"].append("phone %s %.1f" % [target.name, damage]))
		_devices.append(device)


## Plays this device's own turns: aim, wiggle the aim, throw, and tap mid-air.
func _drive(device: Dictionary, delta: float) -> void:
	var turns: TurnManager = device["turns"]
	var turn := turns.turn_number
	if turn > TURNS or not turns.is_locally_controlled(turns.current_fighter):
		return
	var shot: Array = SHOTS[(turn - 1) % SHOTS.size()]
	var facing := 1.0 if turns.current_fighter == turns.fighters[0] else -1.0
	if turns.is_accepting_aim() and device["fired"] != turn:
		device["aim_time"] += delta
		# Drag the aim around for a moment first, so live aim messages flow too.
		var wiggle := 0.25 * sin(device["aim_time"] * 9.0) * maxf(0.0, 1.0 - device["aim_time"] / 0.4)
		if AIMED_TURNS.has(turn):
			var aimed := _solve_hit(device)
			turns.set_aim(aimed.angle + wiggle, aimed.power)
		else:
			var elevation: float = shot[0] + wiggle
			turns.set_aim(elevation if facing > 0.0 else wrapf(PI - elevation, -PI, PI), shot[1])
		if device["aim_time"] >= 0.5:
			device["fired"] = turn
			device["aim_time"] = 0.0
			turns.fire()
	elif turns.state == TurnManager.State.IN_FLIGHT and shot[2] >= 0.0 and device["tapped"] != turn and not AIMED_TURNS.has(turn):
		var root_flight := turns.get_flight_clock()
		if root_flight >= shot[2]:
			device["tapped"] = turn
			turns.request_special_tap()


## A windless-solver aim at the other fighter's head, allowing for this turn's wind.
func _solve_hit(device: Dictionary) -> AimSolution:
	var turns: TurnManager = device["turns"]
	var shooter := turns.current_fighter
	var target: Fighter = turns.fighters[1] if shooter == turns.fighters[0] else turns.fighters[0]
	var surface: PackedVector2Array = device["arena"].terrain_surface
	var solver := AimSolver.new()
	solver.obstacle_check = func(from: Vector2, to: Vector2) -> bool: return TerrainGenerator.segment_hits(surface, from, to)
	return solver.solve(shooter.get_launch_global_position(), target.head_hitbox.global_position, shooter.get_weapon(), turns.get_wind())


func _finished(device: Dictionary) -> bool:
	var turns: TurnManager = device["turns"]
	var net: NetMatch = device["arena"].net_match
	return (turns.turn_number > TURNS or turns.state == TurnManager.State.MATCH_OVER) and net.pending_count() == 0


func _report(done: bool) -> void:
	var host: Dictionary = _devices[0]
	var guest: Dictionary = _devices[1]
	_check(done, "both devices finished %d turns (host turn %d, guest turn %d)" % [TURNS, host["turns"].turn_number, guest["turns"].turn_number])
	var host_log: Array = host["log"]
	var guest_log: Array = guest["log"]
	var length := mini(host_log.size(), guest_log.size())
	var first_diff := -1
	for i in length:
		if host_log[i] != guest_log[i]:
			first_diff = i
			break
	_check(first_diff == -1 and host_log.size() == guest_log.size(), "host and guest saw identical turns, wind, specials, impacts and hits (%d events)" % host_log.size())
	if first_diff != -1:
		print("    first difference at %d: host '%s' vs guest '%s'" % [first_diff, host_log[first_diff], guest_log[first_diff]])
	var specials := host_log.filter(func(e: String) -> bool: return e.begins_with("special")).size()
	var hits := host_log.filter(func(e: String) -> bool: return e.begins_with("hit")).size()
	_check(specials >= 2, "mid-air specials were replayed on the other device (%d)" % specials)
	print("    events: %d specials, %d hits, %d impacts" % [specials, hits, host_log.filter(func(e: String) -> bool: return e.begins_with("impact")).size()])
	var hp_match := true
	for i in 2:
		var a: Fighter = host["turns"].fighters[i]
		var b: Fighter = guest["turns"].fighters[i]
		hp_match = hp_match and is_equal_approx(a.current_hp, b.current_hp)
	_check(hp_match, "both devices agree on hit points")
	var phones := host_log.filter(func(e: String) -> bool: return e.begins_with("phone")).size()
	_check(phones >= 1, "the Tech Visitor visited both devices alike (%d phone hits)" % phones)
	var knocks := host_log.filter(func(e: String) -> bool: return e.begins_with("knock")).size()
	var spots_match := true
	var moved := false
	for i in 2:
		var a: Fighter = host["turns"].fighters[i]
		var b: Fighter = guest["turns"].fighters[i]
		spots_match = spots_match and a.position == b.position
		moved = moved or absf(a.position.x - a.spawn_x) > 1.0
	_check(knocks >= 1 and moved and spots_match, "hits knocked fighters back, to the same spots on both devices (%d knockbacks)" % knocks)
	_check(host["arena"].net_match.corrections == 0 and guest["arena"].net_match.corrections == 0, "no hit-point or position corrections were needed")
	_check(host["arena"].current_terrain_seed == guest["arena"].current_terrain_seed and host["arena"].terrain_surface == guest["arena"].terrain_surface, "both devices built the same cliffs")
	_check(host["link"].sent > 20 and guest["link"].sent > 20, "live aim and flight progress were streamed (host %d, guest %d messages)" % [host["link"].sent, guest["link"].sent])
	# Staying connected: a brief drop is a hiccup, not the other player leaving.
	var connected := WebRTCPeerConnection.STATE_CONNECTED
	var dropped := WebRTCPeerConnection.STATE_DISCONNECTED
	var open := WebRTCDataChannel.STATE_OPEN
	_check(Net.judge_link(connected, open, 0.5) == Net.Link.OK and Net.judge_link(connected, open, 2.0) == Net.Link.OK, "a connected link with steady pings is fine")
	_check(Net.judge_link(dropped, open, 1.0) == Net.Link.SHAKY and Net.judge_link(connected, open, 5.0) == Net.Link.SHAKY, "a momentary drop or a few quiet seconds is only a hiccup (the game waits, it does not say they left)")
	_check(Net.judge_link(WebRTCPeerConnection.STATE_FAILED, open, 0.0) == Net.Link.LOST and Net.judge_link(connected, WebRTCDataChannel.STATE_CLOSED, 0.0) == Net.Link.LOST and Net.judge_link(dropped, open, Net.SILENT_LIMIT + 1.0) == Net.Link.LOST, "they have left only when the connection is closed or failed, or after %d s of silence" % int(Net.SILENT_LIMIT))


func _finish() -> void:
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print(("  PASS  " if condition else "  FAIL  ") + label)
