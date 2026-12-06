class_name AchievementTracker
extends Node
## Watches a match and unlocks Achievements for this device's own human players
## (not CPU fighters, and not the other device's player online). Each new unlock pops
## up an AchievementToast at the top of the screen.

signal unlocked(entry: Dictionary)

@export var turn_manager: TurnManager
## Set by the arena: the map being played, the CPU skill, and whether this is online.
var map_theme := 0
var ai_difficulty: AIProfile.Difficulty = AIProfile.Difficulty.NORMAL
var online := false

## True once this throw has used its special (Power Play).
var _special_this_shot := false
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
	turn_manager.shot_fired.connect(func(_f: Fighter, _p: Projectile) -> void: _special_this_shot = false)
	turn_manager.special_activated.connect(func(_f: Fighter, _p: Projectile, _t: int) -> void: _special_this_shot = true)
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


func _on_match_started(_roster: Array) -> void:
	_special_this_shot = false
	if _any_local_human():
		_progress("globetrotter", str(map_theme))


func _on_fighter_hit(target: Fighter, attacker: Fighter, damage: float, zone: String) -> void:
	if not is_local_human(attacker) or target == attacker or damage <= 0.0:
		return
	if zone == DamageCalculator.ZONE_HEAD:
		_unlock("headhunter")
	if damage >= 60.0:
		_unlock("big_hitter")
	if _special_this_shot and zone != DamageCalculator.ZONE_FALL:
		_unlock("power_play")


func _on_fighter_fell(fighter: Fighter) -> void:
	var thrower := turn_manager.current_fighter
	if fighter != thrower and is_local_human(thrower):
		_unlock("sky_diver")


func _on_match_over(winner: Fighter) -> void:
	if not is_local_human(winner):
		return
	_unlock("first_win")
	_progress("veteran", "win %d" % Achievements.progress("veteran"))
	if winner.character_data != null:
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
	_show_next()


func _show_next() -> void:
	if is_instance_valid(_toast) or _queue.is_empty():
		return
	_toast = AchievementToast.new()
	_layer.add_child(_toast)
	_toast.play(_queue.pop_front())
	_toast.tree_exited.connect(func() -> void:
		_toast = null
		_show_next.call_deferred())
