extends Node2D
## Duel arena. Roster indexes come from the exports (used by tests and the
## standalone scene) unless the character select screen staged a MatchSetup.

@export_range(0, 3) var player_one_roster_index: int = 0
@export_range(0, 3) var player_two_roster_index: int = 1
@export var player_one_is_ai: bool = false
@export var player_two_is_ai: bool = true
## Hilly ground (TerrainGenerator). -1 rolls a new layout every match and rematch;
## any other value always builds that same layout.
@export var terrain_seed: int = -1
## Level ground instead of hills (the systems tests use it for exact AI checks).
@export var flat_terrain: bool = false

## Layouts tried before falling back to level ground (each must leave clear shots).
const TERRAIN_ATTEMPTS := 12
const TERRAIN_SEED_STRIDE := 7919

## The current ground surface (arena space, left to right) and the seed that built it
## (-1 for level ground).
var terrain_surface: PackedVector2Array = TerrainGenerator.flat()
var current_terrain_seed: int = -1

var _player_one_facing: bool = true
var _player_two_facing: bool = false

@onready var player_one: Fighter = $PlayerOne
@onready var player_two: Fighter = $PlayerTwo
@onready var turn_manager: TurnManager = $TurnManager
@onready var _ground_art: Node2D = $Ground/TerrainArt
@onready var _ground_collision: CollisionPolygon2D = $Ground/Collision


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
	build_terrain()
	var duel: Array[Fighter] = [player_one, player_two]
	turn_manager.start_match(duel)


func rematch() -> void:
	_prepare_fighter(player_one, player_one_roster_index, _player_one_facing, player_one_is_ai)
	_prepare_fighter(player_two, player_two_roster_index, _player_two_facing, player_two_is_ai)
	build_terrain()
	var duel: Array[Fighter] = [player_one, player_two]
	turn_manager.start_match(duel)


## Rolls the ground for this match, then stands both fighters on it. A layout is used
## only if each fighter has a clear windless arc onto the other's head.
func build_terrain() -> void:
	var surface := TerrainGenerator.flat()
	current_terrain_seed = -1
	if not flat_terrain:
		var base_seed := terrain_seed if terrain_seed >= 0 else randi() % 1000000
		for attempt in TERRAIN_ATTEMPTS:
			var seed := base_seed + attempt * TERRAIN_SEED_STRIDE
			var candidate := TerrainGenerator.generate(seed, player_one.position.x, player_two.position.x)
			if has_clear_shots(candidate):
				surface = candidate
				current_terrain_seed = seed
				break
	terrain_surface = surface
	_ground_collision.polygon = TerrainGenerator.collision_polygon(surface)
	_ground_art.set("surface", surface)
	for fighter: Fighter in [player_one, player_two]:
		fighter.position.y = TerrainGenerator.surface_y(surface, fighter.position.x)


## True if, with no wind, each fighter can arc a shot onto the other's head over `surface`.
func has_clear_shots(surface: PackedVector2Array) -> bool:
	var solver := AimSolver.new()
	solver.obstacle_check = func(from: Vector2, to: Vector2) -> bool:
		return TerrainGenerator.segment_hits(surface, from, to)
	for pair: Array in [[player_one, player_two], [player_two, player_one]]:
		var shooter: Fighter = pair[0]
		var target: Fighter = pair[1]
		var weapon := shooter.get_weapon()
		if weapon == null:
			continue
		var origin := _standing_at(surface, shooter) + shooter.launch_point.position
		var head := _standing_at(surface, target) + target.head_hitbox.position
		if not solver.solve(origin, head, weapon, 0.0).clear_path:
			return false
	return true


func _standing_at(surface: PackedVector2Array, fighter: Fighter) -> Vector2:
	return Vector2(fighter.position.x, TerrainGenerator.surface_y(surface, fighter.position.x))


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
