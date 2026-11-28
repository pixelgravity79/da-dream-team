extends Node2D
## Duel arena. Roster indexes come from the exports (used by tests and the
## standalone scene) unless the character select screen staged a MatchSetup.

@export_range(0, 3) var player_one_roster_index: int = 0
@export_range(0, 3) var player_two_roster_index: int = 1
@export var player_one_is_ai: bool = false
@export var player_two_is_ai: bool = true

var _player_one_facing: bool = true
var _player_two_facing: bool = false

@onready var player_one: Fighter = $PlayerOne
@onready var player_two: Fighter = $PlayerTwo
@onready var turn_manager: TurnManager = $TurnManager


func _ready() -> void:
	turn_manager.aim_changed.connect(_on_aim_changed)
	turn_manager.shot_fired.connect(_on_shot_fired)
	if MatchSetup.apply_on_start:
		player_one_roster_index = clampi(MatchSetup.player_one_index, 0, MatchSetup.ROSTER.size() - 1)
		player_two_roster_index = clampi(MatchSetup.player_two_index, 0, MatchSetup.ROSTER.size() - 1)
		player_one_is_ai = MatchSetup.player_one_is_ai
		player_two_is_ai = MatchSetup.player_two_is_ai
		MatchSetup.apply_on_start = false
	_player_one_facing = player_one.facing_right
	_player_two_facing = player_two.facing_right
	_prepare_fighter(player_one, player_one_roster_index, _player_one_facing, player_one_is_ai)
	_prepare_fighter(player_two, player_two_roster_index, _player_two_facing, player_two_is_ai)
	var duel: Array[Fighter] = [player_one, player_two]
	turn_manager.start_match(duel)


func rematch() -> void:
	_prepare_fighter(player_one, player_one_roster_index, _player_one_facing, player_one_is_ai)
	_prepare_fighter(player_two, player_two_roster_index, _player_two_facing, player_two_is_ai)
	var duel: Array[Fighter] = [player_one, player_two]
	turn_manager.start_match(duel)


func leave_to_select() -> void:
	MatchSetup.player_one_index = player_one_roster_index
	MatchSetup.player_two_index = player_two_roster_index
	MatchSetup.player_one_is_ai = player_one_is_ai
	MatchSetup.player_two_is_ai = player_two_is_ai
	MatchSetup.apply_on_start = false
	turn_manager.stop_match()
	get_tree().change_scene_to_file(MatchSetup.SELECT_SCENE)


func _prepare_fighter(fighter: Fighter, index: int, facing: bool, ai: bool) -> void:
	var data := MatchSetup.load_character(index)
	fighter.apply_character_data(data)
	fighter.set_facing(facing)
	fighter.is_ai_controlled = ai


func _on_aim_changed(fighter: Fighter, angle: float, _power: float) -> void:
	fighter.pose_aim(angle)


func _on_shot_fired(fighter: Fighter, _projectile: Projectile) -> void:
	fighter.pose_throw()
