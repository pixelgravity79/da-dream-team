class_name AIProfile
extends Resource
## Tuning for an AI opponent. Assign one to Fighter.ai_profile, or let TurnManager
## use a preset from create_preset(). Errors are standard deviations of a normal
## distribution and shrink as the AI keeps shooting at the same target.

enum Difficulty { EASY, NORMAL, HARD, EXPERT }

@export var display_name: String = "Normal"
## Angle error (degrees, std dev) added to the solved shot.
@export_range(0.0, 20.0, 0.1) var angle_error_degrees: float = 2.5
## Power error (fraction of max power, std dev).
@export_range(0.0, 0.5, 0.005) var power_error: float = 0.035
## How badly the AI misreads wind (fraction of the real wind, std dev).
@export_range(0.0, 1.0, 0.01) var wind_misjudge: float = 0.2
## Chance to go for the head instead of the torso on a direct shot.
@export_range(0.0, 1.0, 0.01) var head_aim_chance: float = 0.35
## Chance to plan the shot around the weapon's mid-air special.
@export_range(0.0, 1.0, 0.01) var special_use_chance: float = 0.7
## Special tap timing error (seconds, std dev).
@export_range(0.0, 0.5, 0.005) var tap_time_error: float = 0.05
## Error multiplier per consecutive shot at the same target ("zeroing in").
@export_range(0.1, 1.0, 0.01) var error_decay_per_shot: float = 0.85
## Floor for the zeroing-in multiplier.
@export_range(0.0, 1.0, 0.01) var min_error_scale: float = 0.5
@export_range(0.0, 1.0, 0.01) var high_arc_chance: float = 0.25
@export_range(0.0, 1.0, 0.01) var low_arc_chance: float = 0.15
## Seconds spent visibly swinging the aim before firing.
@export_range(0.1, 5.0, 0.05) var think_time: float = 1.0


## The secret boss: a wild thrower. Big aim and power errors that never zero in, and
## he never uses his special (each of his hits already takes a quarter of your health).
static func create_boss() -> AIProfile:
	var profile := AIProfile.new()
	profile.display_name = "Boss"
	profile.angle_error_degrees = 34.0
	profile.power_error = 0.32
	profile.wind_misjudge = 0.6
	profile.head_aim_chance = 0.0
	profile.special_use_chance = 0.0
	profile.error_decay_per_shot = 1.0
	profile.min_error_scale = 1.0
	profile.high_arc_chance = 0.3
	profile.low_arc_chance = 0.15
	profile.think_time = 1.3
	return profile


## The boss's mini clones: sharp shooters next to the boss (about half their throws
## land, against his one in ten), aiming for the body; they never use a special.
static func create_minion() -> AIProfile:
	var profile := AIProfile.new()
	profile.display_name = "Mini Clone"
	profile.angle_error_degrees = 5.5
	profile.power_error = 0.05
	profile.wind_misjudge = 0.08
	profile.head_aim_chance = 0.0
	profile.special_use_chance = 0.0
	profile.error_decay_per_shot = 1.0
	profile.min_error_scale = 1.0
	profile.high_arc_chance = 0.2
	profile.low_arc_chance = 0.1
	profile.think_time = 0.8
	return profile


static func create_preset(difficulty: Difficulty) -> AIProfile:
	var profile := AIProfile.new()
	match difficulty:
		Difficulty.EASY:
			profile.display_name = "Easy"
			profile.angle_error_degrees = 6.0
			profile.power_error = 0.07
			profile.wind_misjudge = 0.45
			profile.head_aim_chance = 0.1
			profile.special_use_chance = 0.35
			profile.tap_time_error = 0.12
			profile.error_decay_per_shot = 0.9
			profile.min_error_scale = 0.6
			profile.high_arc_chance = 0.2
			profile.low_arc_chance = 0.2
			profile.think_time = 1.4
		Difficulty.EXPERT:
			# The mini boss (see Arena.make_mini_boss): its 250 HP and size are the main
			# threat, so it aims between Normal and Hard (Hard's aim made it unbeatable).
			profile.display_name = "Expert"
			profile.angle_error_degrees = 1.7
			profile.power_error = 0.025
			profile.wind_misjudge = 0.12
			profile.head_aim_chance = 0.5
			profile.special_use_chance = 0.85
			profile.tap_time_error = 0.035
			profile.error_decay_per_shot = 0.85
			profile.min_error_scale = 0.45
			profile.high_arc_chance = 0.25
			profile.low_arc_chance = 0.15
			profile.think_time = 0.9
		Difficulty.HARD:
			profile.display_name = "Hard"
			profile.angle_error_degrees = 0.9
			profile.power_error = 0.012
			profile.wind_misjudge = 0.05
			profile.head_aim_chance = 0.65
			profile.special_use_chance = 0.95
			profile.tap_time_error = 0.02
			profile.error_decay_per_shot = 0.8
			profile.min_error_scale = 0.35
			profile.high_arc_chance = 0.3
			profile.low_arc_chance = 0.1
			profile.think_time = 0.8
	return profile
