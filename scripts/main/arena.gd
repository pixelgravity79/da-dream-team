extends Node2D

const ROSTER := [
	"res://resources/roster/chef_bruno.tres",
	"res://resources/roster/nova_spark.tres",
	"res://resources/roster/rico_skater.tres",
	"res://resources/roster/captain_barnaby.tres",
]

@onready var player_one: Fighter = $PlayerOne
@onready var player_two: Fighter = $PlayerTwo
@onready var status_label: Label = $HUD/StatusLabel

func _ready() -> void:
	var p1: CharacterData = load(ROSTER[0])
	var p2: CharacterData = load(ROSTER[1])
	player_one.apply_character_data(p1)
	player_two.apply_character_data(p2)
	status_label.text = "Arc Clash — %s vs %s (Milestone 1 Ready)" % [p1.display_name, p2.display_name]
