class_name Fighter
extends Node2D

signal damaged(fighter: Fighter, amount: float, hit_zone: String, remaining_hp: float)
signal defeated(fighter: Fighter)

const ZONE_MULTIPLIERS := {"head": 2.0, "torso": 1.0, "limb": 0.75}

@export var character_data: CharacterData
@export var facing_right: bool = true
var current_hp: float = 100.0

@onready var head_poly: Polygon2D = $Visuals/HeadPoly
@onready var torso_poly: Polygon2D = $Visuals/TorsoPoly
@onready var accent_poly: Polygon2D = $Visuals/AccentPoly
@onready var name_label: Label = $UI/NameLabel
@onready var hp_bar: ProgressBar = $UI/HPBar
@onready var launch_point: Marker2D = $LaunchPoint

func _ready() -> void:
	if character_data:
		apply_character_data(character_data)
	$Visuals.scale.x = 1.0 if facing_right else -1.0
	launch_point.position.x = absf(launch_point.position.x) * (1.0 if facing_right else -1.0)

func apply_character_data(data: CharacterData) -> void:
	character_data = data
	current_hp = data.max_hp
	head_poly.color = data.head_color
	torso_poly.color = data.body_color
	accent_poly.color = data.accent_color
	name_label.text = data.display_name
	hp_bar.max_value = data.max_hp
	hp_bar.value = current_hp

func take_damage(base_amount: float, hit_zone: String = "torso") -> float:
	var final_damage: float = roundf(base_amount * ZONE_MULTIPLIERS.get(hit_zone, 1.0))
	current_hp = maxf(0.0, current_hp - final_damage)
	hp_bar.value = current_hp
	damaged.emit(self, final_damage, hit_zone, current_hp)
	if current_hp <= 0.0:
		defeated.emit(self)
	return final_damage

func get_launch_global_position() -> Vector2:
	return launch_point.global_position
