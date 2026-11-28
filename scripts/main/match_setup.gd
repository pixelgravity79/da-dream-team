class_name MatchSetup
extends RefCounted
## Static duel setup shared by the character select screen and the arena.
##
## The arena keeps its exported roster indexes so headless tests can configure a
## match before the scene enters the tree. Select writes these fields and sets
## `apply_on_start`; the arena copies them once, then clears the flag.

const ROSTER: Array[String] = [
	"res://resources/roster/chef_bruno.tres",
	"res://resources/roster/nova_spark.tres",
	"res://resources/roster/rico_skater.tres",
	"res://resources/roster/captain_barnaby.tres",
]

const SELECT_SCENE := "res://scenes/main/character_select.tscn"
const ARENA_SCENE := "res://scenes/main/arena.tscn"

static var player_one_index: int = 0
static var player_two_index: int = 1
static var player_one_is_ai: bool = false
static var player_two_is_ai: bool = true
static var apply_on_start: bool = false


static func load_character(index: int) -> CharacterData:
	var safe: int = clampi(index, 0, ROSTER.size() - 1)
	return load(ROSTER[safe]) as CharacterData
