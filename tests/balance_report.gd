extends SceneTree
## Balance report (not a pass/fail test): CPU vs CPU matches at Normal difficulty on
## random cliffs, every ordered pairing, several arenas at once (each in its own
## SubViewport so physics worlds stay separate). Prints how often the fighter who goes
## first wins, how long matches last, how many hits a knockout takes, and each
## fighter's win rate.
##
##   godot --headless --path . --fixed-fps 60 --script res://tests/balance_report.gd
##   ... -- --matches=8      (matches per ordered pairing, default 6)
##   ... -- --head-start=0.1 (extra max HP for the second thrower, default: the arena's)
## Player One always throws first here, so "first wins" measures the first-turn edge.

const PARALLEL := 8
const MAX_TURNS := 40

var _queue: Array[Dictionary] = []
var _running: Array[Dictionary] = []
var _results: Array[Dictionary] = []
var _total := 0
var _started := false
var _head_start := -1.0


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_plan()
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


func _plan() -> void:
	var per_pair := 6
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--matches="):
			per_pair = maxi(1, int(arg.get_slice("=", 1)))
		elif arg.begins_with("--head-start="):
			_head_start = float(arg.get_slice("=", 1))
	var n := MatchSetup.ROSTER.size()
	var index := 0
	for a in n:
		for b in n:
			if a == b:
				continue
			for i in per_pair:
				index += 1
				_queue.append({"p1": a, "p2": b, "seed": 1000 + index})
	_total = _queue.size()
	print("== Balance report: %d matches (%d per ordered pairing), Normal CPU, random cliffs ==" % [_total, per_pair])


func _start(game: Dictionary) -> void:
	var viewport := SubViewport.new()
	viewport.world_2d = World2D.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	MatchSetup.apply_on_start = false
	var arena: Node = (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	arena.set("player_one_roster_index", game["p1"])
	arena.set("player_two_roster_index", game["p2"])
	arena.set("player_one_is_ai", true)
	arena.set("player_two_is_ai", true)
	arena.set("terrain_seed", game["seed"])
	arena.set("fair_first_turn", false)
	if _head_start >= 0.0:
		arena.set("second_turn_head_start", _head_start)
	var profile := AIProfile.create_preset(AIProfile.Difficulty.NORMAL)
	profile.think_time = 0.05
	for path in ["PlayerOne", "PlayerTwo"]:
		(arena.get_node(path) as Fighter).ai_profile = profile
	var turns := arena.get_node("TurnManager") as TurnManager
	turns.rng_seed = game["seed"]
	turns.turn_start_delay = 0.0
	turns.resolve_delay = 0.05
	game.merge({"viewport": viewport, "arena": arena, "turns": turns, "done": false, "hits": [], "winner": -1, "falls": 0, "fall_kos": 0})
	turns.fighter_hit.connect(func(target: Fighter, attacker: Fighter, damage: float, zone: String) -> void:
		if zone == DamageCalculator.ZONE_FALL:
			# Knocked off a cliff: nobody threw this, so it is not counted as a hit.
			game["falls"] += 1
			game["fall_kos"] += 1 if target.is_defeated() else 0
		elif target != attacker:
			game["hits"].append({"damage": damage, "zone": zone, "by": 0 if attacker == turns.fighters[0] else 1}))
	turns.match_over.connect(func(winner: Fighter) -> void:
		game["done"] = true
		game["winner"] = -1 if winner == null else (0 if winner == turns.fighters[0] else 1))
	viewport.add_child(arena)
	_running.append(game)


func _finish(game: Dictionary) -> void:
	var turns: TurnManager = game["turns"]
	game["turn_count"] = turns.turn_number
	_results.append(game)
	_running.erase(game)
	game["viewport"].queue_free()
	for key in ["viewport", "arena", "turns"]:
		game.erase(key)
	if _results.size() % 12 == 0:
		print("  %d / %d matches" % [_results.size(), _total])


func _report() -> void:
	var names: Array[String] = []
	for path in MatchSetup.ROSTER:
		names.append((load(path) as CharacterData).display_name)
	var decided := _results.filter(func(g: Dictionary) -> bool: return g["winner"] >= 0)
	var first_wins := decided.filter(func(g: Dictionary) -> bool: return g["winner"] == 0).size()
	var quick := decided.filter(func(g: Dictionary) -> bool: return g["winner"] == 0 and g["turn_count"] <= 3).size()
	var turn_total := 0
	var winner_hits := 0
	for g in decided:
		turn_total += g["turn_count"]
		winner_hits += g["hits"].filter(func(h: Dictionary) -> bool: return h["by"] == g["winner"]).size()
	print("")
	print("Matches decided: %d / %d (rest hit the %d-turn cap)" % [decided.size(), _results.size(), MAX_TURNS])
	if decided.is_empty():
		return
	print("Player who goes first wins: %.0f%%" % (100.0 * first_wins / decided.size()))
	print("Won by the first player's 2nd throw (turn 3 or sooner): %.0f%%" % (100.0 * quick / decided.size()))
	print("Average match length: %.1f turns" % (float(turn_total) / decided.size()))
	print("Average hits the winner needed: %.1f" % (float(winner_hits) / decided.size()))
	var falls := 0
	var fall_kos := 0
	for g in _results:
		falls += g["falls"]
		fall_kos += g["fall_kos"]
	print("Knocked off a cliff: %.2f per match (%d falls, %d of them finished someone off)" % [float(falls) / _results.size(), falls, fall_kos])
	print("")
	print("%-16s %7s %10s %9s %12s %14s" % ["Fighter", "Win %", "Dmg/turn", "Avg hit", "Headshot %", "Turns to KO*"])
	for i in names.size():
		var played := 0
		var won := 0
		var damage := 0.0
		var hits := 0
		var heads := 0
		var own_turns := 0
		for g in decided:
			var slot := 0 if g["p1"] == i else (1 if g["p2"] == i else -1)
			if slot < 0:
				continue
			played += 1
			won += 1 if g["winner"] == slot else 0
			# Player One takes the odd turns, Player Two the even ones.
			own_turns += (g["turn_count"] + (1 if slot == 0 else 0)) / 2
			for h in g["hits"]:
				if h["by"] == slot:
					hits += 1
					damage += h["damage"]
					heads += 1 if h["zone"] == "head" else 0
		var per_turn := damage / maxi(own_turns, 1)
		print("%-16s %6.0f%% %10.1f %9.1f %11.0f%% %14.1f" % [names[i], 100.0 * won / maxi(played, 1), per_turn, damage / maxi(hits, 1), 100.0 * heads / maxi(hits, 1), _average_hp() / maxf(per_turn, 0.01)])
	print("* average roster HP divided by this fighter's damage per turn")


func _average_hp() -> float:
	var total := 0.0
	for path in MatchSetup.ROSTER:
		total += (load(path) as CharacterData).max_hp
	return total / MatchSetup.ROSTER.size()
