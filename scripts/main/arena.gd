extends Node2D

const ROSTER := [
	"res://resources/roster/chef_bruno.tres",
	"res://resources/roster/nova_spark.tres",
	"res://resources/roster/rico_skater.tres",
	"res://resources/roster/captain_barnaby.tres",
]

@export_range(0, 3) var player_one_roster_index: int = 0
@export_range(0, 3) var player_two_roster_index: int = 1
@export var player_one_is_ai: bool = false
@export var player_two_is_ai: bool = true

var _headline: String = ""

@onready var player_one: Fighter = $PlayerOne
@onready var player_two: Fighter = $PlayerTwo
@onready var status_label: Label = $HUD/StatusLabel
@onready var turn_manager: TurnManager = $TurnManager

func _ready() -> void:
	var p1: CharacterData = load(ROSTER[player_one_roster_index])
	var p2: CharacterData = load(ROSTER[player_two_roster_index])
	player_one.apply_character_data(p1)
	player_two.apply_character_data(p2)
	player_one.is_ai_controlled = player_one_is_ai
	player_two.is_ai_controlled = player_two_is_ai
	turn_manager.turn_started.connect(_on_turn_started)
	turn_manager.aim_changed.connect(_on_aim_changed)
	turn_manager.fighter_hit.connect(_on_fighter_hit)
	turn_manager.match_over.connect(_on_match_over)
	_headline = "Arc Clash: %s vs %s" % [p1.display_name, p2.display_name]
	_refresh_status()
	var duel: Array[Fighter] = [player_one, player_two]
	turn_manager.start_match(duel)

# Placeholder text HUD until the Milestone 3 HUD replaces it.
func _on_turn_started(fighter: Fighter, turn: int) -> void:
	var controller: String = " (AI)" if fighter.is_ai_controlled else ""
	_headline = "Turn %d | %s%s | Wind %s" % [turn, fighter.character_data.display_name, controller, _wind_text()]
	_refresh_status()

func _on_aim_changed(_fighter: Fighter, _angle: float, _power: float) -> void:
	_refresh_status()

func _on_fighter_hit(target: Fighter, _attacker: Fighter, damage: float, zone: String) -> void:
	_headline = "%s takes %d (%s) | Wind %s" % [target.character_data.display_name, int(damage), zone, _wind_text()]
	_refresh_status()

func _on_match_over(winner: Fighter) -> void:
	_headline = "%s wins!" % winner.character_data.display_name if winner != null else "Draw!"
	_refresh_status()

func _refresh_status() -> void:
	var detail: String = ""
	if turn_manager.is_accepting_aim():
		var direction: Vector2 = Vector2.from_angle(turn_manager.aim_angle)
		var elevation: float = rad_to_deg(atan2(-direction.y, absf(direction.x)))
		detail = "  |  Aim %d deg, %d%%  |  Arrows aim, F flip, Space fire / tap special" % [roundi(elevation), roundi(turn_manager.aim_power * 100.0)]
	status_label.text = _headline + detail

func _wind_text() -> String:
	var level: int = turn_manager.wind_system.level if turn_manager.wind_system != null else 0
	if level == 0:
		return "calm"
	var arrow: String = ">" if level > 0 else "<"
	var arrow_count: int = clampi(floori(absi(level) / 3.0) + 1, 1, 4)
	return "%s %d" % [arrow.repeat(arrow_count), absi(level)]
