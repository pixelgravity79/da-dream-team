class_name AchievementTracker
extends Node
## Watches a match and unlocks Achievements, and records PlayerStats, for this device's
## own human players (not CPU fighters, and not the other device's player online). Each
## new unlock pops up an AchievementToast at the top of the screen.

signal unlocked(entry: Dictionary)

@export var turn_manager: TurnManager
## Set by the arena: the map being played, the CPU skill, and whether this is online.
## Boss mode match (Arena sets it): beating the boss unlocks Top Dog.
var boss_mode := false
var map_theme := 0
var ai_difficulty: AIProfile.Difficulty = AIProfile.Difficulty.NORMAL
var online := false

## True once this throw has used its special (Power Play).
var _special_this_shot := false
## This throw has already counted as a hit (split bolts can hit more than once).
var _shot_hit := false
## Real seconds played this match, saved when it ends.
var _seconds := 0.0
var _match_running := false
## The match is over: new toasts rest higher, clear of the KO! and the victory card.
var _match_over := false
var _queue: Array[Dictionary] = []
var _toast: AchievementToast
var _layer: CanvasLayer


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 45
	add_child(_layer)
	if turn_manager == null:
		return
	turn_manager.match_started.connect(_on_match_started)
	turn_manager.shot_fired.connect(_on_shot_fired)
	turn_manager.special_activated.connect(_on_special)
	turn_manager.fighter_hit.connect(_on_fighter_hit)
	turn_manager.fighter_fell.connect(_on_fighter_fell)
	turn_manager.match_over.connect(_on_match_over)


## A fighter played by a person on this device.
static func is_local_human(fighter: Fighter) -> bool:
	return is_instance_valid(fighter) and not fighter.is_ai_controlled and not fighter.is_network_controlled


func _any_local_human() -> bool:
	for fighter: Fighter in turn_manager.fighters:
		if is_local_human(fighter):
			return true
	return false


func _process(delta: float) -> void:
	if _match_running:
		# Real time, even in slow motion.
		_seconds += delta / maxf(Engine.time_scale, 0.01)


func _on_match_started(_roster: Array) -> void:
	_special_this_shot = false
	_shot_hit = false
	_seconds = 0.0
	_match_over = false
	_match_running = _any_local_human()
	if _match_running:
		_progress("globetrotter", str(map_theme))


func _on_shot_fired(shooter: Fighter, _projectile: Projectile) -> void:
	_special_this_shot = false
	_shot_hit = false
	if is_local_human(shooter):
		PlayerStats.add("throws")


func _on_special(fighter: Fighter, _projectile: Projectile, _type: int) -> void:
	_special_this_shot = true
	if is_local_human(fighter):
		PlayerStats.add("specials")


func _on_fighter_hit(target: Fighter, attacker: Fighter, damage: float, zone: String) -> void:
	if not is_local_human(attacker) or target == attacker or damage <= 0.0:
		return
	PlayerStats.add("damage", damage)
	PlayerStats.keep_max("biggest_hit", damage)
	if zone == DamageCalculator.ZONE_HEAD:
		PlayerStats.add("headshots")
	if not _shot_hit and zone != DamageCalculator.ZONE_FALL:
		_shot_hit = true
		PlayerStats.add("throws_hit")
	if zone == DamageCalculator.ZONE_HEAD:
		_unlock("headhunter")
	if damage >= 60.0:
		_unlock("big_hitter")
	if _special_this_shot and zone != DamageCalculator.ZONE_FALL:
		_unlock("power_play")


func _on_fighter_fell(fighter: Fighter) -> void:
	var thrower := turn_manager.current_fighter
	if fighter != thrower and is_local_human(thrower):
		PlayerStats.add("cliff_falls")
		_unlock("sky_diver")


func _on_match_over(winner: Fighter) -> void:
	_match_over = true
	_record_match(winner)
	if not is_local_human(winner):
		return
	if boss_mode and Achievements.mark_boss_beaten():
		# Beating the secret boss: Top Dog joins the roster.
		_queue.append({"header": "BOSS DEFEATED! NEW FIGHTER", "name": "Top Dog"})
		_show_next()
	_unlock("first_win")
	_progress("veteran", "win %d" % Achievements.progress("veteran"))
	if winner.character_data != null and MatchSetup.ROSTER.find(winner.character_data.resource_path) in range(MatchSetup.STARTERS):
		_progress("all_fighters", winner.character_data.fighter_id)
	if winner.current_hp >= winner.max_hp:
		_unlock("flawless")
	if winner.current_hp <= winner.max_hp * 0.1:
		_unlock("comeback")
	if online:
		_unlock("long_distance")
	for fighter: Fighter in turn_manager.fighters:
		if fighter != winner and is_instance_valid(fighter) and fighter.is_ai_controlled and ai_difficulty == AIProfile.Difficulty.HARD:
			_unlock("bot_basher")


## Played / won / lost per local human, the win streak, and time played.
func _record_match(winner: Fighter) -> void:
	if not _match_running:
		return
	_match_running = false
	var local_won := false
	var local_lost := false
	for fighter: Fighter in turn_manager.fighters:
		if not is_local_human(fighter):
			continue
		PlayerStats.add("matches")
		if fighter.character_data != null:
			PlayerStats.add("played:" + fighter.character_data.fighter_id)
		if winner == null:
			PlayerStats.add("draws")
		elif fighter == winner:
			PlayerStats.add("wins")
			local_won = true
			if fighter.character_data != null:
				PlayerStats.add("won:" + fighter.character_data.fighter_id)
		else:
			PlayerStats.add("losses")
			local_lost = true
	if local_won:
		PlayerStats.add("streak")
		PlayerStats.keep_max("best_streak", PlayerStats.value("streak"))
	elif local_lost:
		PlayerStats.set_value("streak", 0.0)
	PlayerStats.add("seconds", _seconds)
	PlayerStats.save()
	# Online account: save this match's progress there too.
	var cloud := get_node_or_null("/root/Cloud")
	if cloud != null:
		cloud.push_soon()


func _exit_tree() -> void:
	# Leaving mid-match still keeps the throws, hits and time so far.
	if _match_running:
		PlayerStats.add("seconds", _seconds)
	PlayerStats.save()


func _unlock(id: String) -> void:
	if Achievements.unlock(id):
		_announce(id)


func _progress(id: String, key: String) -> void:
	if Achievements.add_progress(id, key):
		_announce(id)


func _announce(id: String) -> void:
	var entry := Achievements.find(id)
	unlocked.emit(entry)
	_queue.append(entry)
	if Achievements.all_unlocked():
		# That was the last one: Hat Expert joins the roster.
		_queue.append({"header": "NEW FIGHTER UNLOCKED", "name": "Hat Expert"})
		_queue.append({"header": "SECRET UNLOCKED", "name": "Boss Mode"})
	_show_next()


func _show_next() -> void:
	if is_instance_valid(_toast) or _queue.is_empty():
		return
	_toast = AchievementToast.new()
	_toast.rest_y = 8.0 if _match_over else 108.0
	_layer.add_child(_toast)
	_toast.play(_queue.pop_front())
	_toast.tree_exited.connect(func() -> void:
		_toast = null
		_show_next.call_deferred())
