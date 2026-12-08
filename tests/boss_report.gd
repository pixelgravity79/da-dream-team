extends SceneTree
## Boss mode report (not a pass/fail test): a Normal CPU challenger (standing in for a
## player) against the secret boss, for every starter fighter on random boss terrain.
## Prints the challenger's win rate, match length, and each side's hit rate.
##
##   godot --headless --path . --fixed-fps 60 --script res://tests/boss_report.gd -- --matches=6

const PARALLEL := 8
const MAX_TURNS := 160

var _queue: Array[Dictionary] = []
var _running: Array[Dictionary] = []
var _results: Array[Dictionary] = []
var _started := false


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		var per := 6
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--matches="):
				per = maxi(1, int(arg.get_slice("=", 1)))
		for fighter in MatchSetup.HAT_EXPERT + 1:
			for i in per:
				_queue.append({"p1": fighter, "seed": 500 + fighter * 100 + i})
	while _running.size() < PARALLEL and not _queue.is_empty():
		_start(_queue.pop_front())
	for game in _running.duplicate():
		var turns: TurnManager = game["turns"]
		if game["done"] or turns.turn_number > MAX_TURNS:
			_finish(game)
	if _running.is_empty() and _queue.is_empty():
		_report()
		return true
	return false


func _start(game: Dictionary) -> void:
	var viewport := SubViewport.new()
	viewport.world_2d = World2D.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	MatchSetup.apply_on_start = false
	var arena: Node = (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	arena.set("player_one_roster_index", game["p1"])
	arena.set("player_one_is_ai", true)
	arena.set("terrain_seed", game["seed"])
	arena.set("boss_mode", true)
	var turns := arena.get_node("TurnManager") as TurnManager
	turns.rng_seed = game["seed"]
	turns.turn_start_delay = 0.0
	turns.resolve_delay = 0.05
	var profile := AIProfile.create_preset(AIProfile.Difficulty.NORMAL)
	profile.think_time = 0.05
	(arena.get_node("PlayerOne") as Fighter).ai_profile = profile
	game.merge({"viewport": viewport, "arena": arena, "turns": turns, "done": false, "winner": -1, "shots": [0, 0], "hits": [0, 0], "falls": [0, 0], "waves": 0, "clone_kills": 0, "clone_damage": 0.0, "boss_damage": 0.0, "boss_shots": 0, "boss_hits": 0, "clone_shots": 0, "clone_hits": 0})
	arena.connect("minions_summoned", func(_c: Array) -> void: game["waves"] += 1)
	turns.shot_fired.connect(func(fighter: Fighter, _p: Projectile) -> void:
		game["shots"][0 if fighter == turns.fighters[0] else 1] += 1
		if fighter != turns.fighters[0]:
			game["clone_shots" if fighter.is_minion else "boss_shots"] += 1)
	turns.fighter_hit.connect(func(target: Fighter, attacker: Fighter, _damage: float, zone: String) -> void:
		var side := 0 if target == turns.fighters[0] else 1
		if zone == DamageCalculator.ZONE_FALL:
			game["falls"][side] += 1
		elif attacker != null and attacker != target:
			game["hits"][1 - side] += 1
			if side == 0:
				game["clone_damage" if attacker.is_minion else "boss_damage"] += _damage
				game["clone_hits" if attacker.is_minion else "boss_hits"] += 1
			elif target.is_minion and target.is_defeated():
				game["clone_kills"] += 1)
	turns.match_over.connect(func(winner: Fighter) -> void:
		game["done"] = true
		game["winner"] = -1 if winner == null else (0 if winner == turns.fighters[0] else 1))
	viewport.add_child(arena)
	(arena.get_node("PlayerTwo") as Fighter).ai_profile.think_time = 0.05
	arena.connect("minions_summoned", func(clones: Array) -> void:
		for clone: Fighter in clones:
			clone.ai_profile.think_time = 0.05)
	_running.append(game)


func _finish(game: Dictionary) -> void:
	game["turn_count"] = (game["turns"] as TurnManager).turn_number
	_results.append(game)
	_running.erase(game)
	game["viewport"].queue_free()
	for key in ["viewport", "arena", "turns"]:
		game.erase(key)


func _report() -> void:
	var wins := 0
	var unfinished := 0
	var turns := 0
	var shots := [0, 0]
	var hits := [0, 0]
	var falls := [0, 0]
	for game in _results:
		wins += 1 if game["winner"] == 0 else 0
		unfinished += 1 if game["winner"] == -1 else 0
		turns += int(game["turn_count"])
		for side in 2:
			shots[side] += int(game["shots"][side])
			hits[side] += int(game["hits"][side])
			falls[side] += int(game["falls"][side])
	var n := _results.size()
	print("== Boss report: %d matches, Normal CPU challenger ==" % n)
	print("challenger wins %d%% (%d unfinished), %.1f turns a match" % [roundi(100.0 * wins / n), unfinished, float(turns) / n])
	print("challenger hit rate %d%%, boss hit rate %d%%" % [roundi(100.0 * hits[0] / maxi(1, shots[0])), roundi(100.0 * hits[1] / maxi(1, shots[1]))])
	print("falls: challenger %d, boss %d" % falls)
	var waves := 0
	var kills := 0
	var clone_damage := 0.0
	var boss_damage := 0.0
	for game in _results:
		waves += int(game["waves"])
		kills += int(game["clone_kills"])
		clone_damage += float(game["clone_damage"])
		boss_damage += float(game["boss_damage"])
	var bs := 0
	var bh := 0
	var cs := 0
	var ch := 0
	for game in _results:
		bs += int(game["boss_shots"])
		bh += int(game["boss_hits"])
		cs += int(game["clone_shots"])
		ch += int(game["clone_hits"])
	print("boss: %d%% of %.1f throws a match hit; clones: %d%% of %.1f throws a match hit" % [roundi(100.0 * bh / maxi(1, bs)), float(bs) / n, roundi(100.0 * ch / maxi(1, cs)), float(cs) / n])
	print("clone waves %.1f a match, %.1f clones knocked out; damage to the challenger: clones %.0f, boss %.0f a match" % [float(waves) / n, float(kills) / n, clone_damage / n, boss_damage / n])
	for fighter in MatchSetup.HAT_EXPERT + 1:
		var w := 0
		var m := 0
		for game in _results:
			if game["p1"] == fighter:
				m += 1
				w += 1 if game["winner"] == 0 else 0
		print("  %s: %d/%d" % [MatchSetup.load_character(fighter).display_name, w, m])
