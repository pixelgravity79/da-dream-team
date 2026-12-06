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
	"res://resources/roster/hat_expert.tres",
]
## The fighters everyone starts with (the rest are unlocked). Master of All counts these.
const STARTERS := 4
## Hat Expert (roster 4) unlocks once every achievement is earned.
const HAT_EXPERT := 4

const SELECT_SCENE := "res://scenes/main/character_select.tscn"
const ARENA_SCENE := "res://scenes/main/arena.tscn"
const LOBBY_SCENE := "res://scenes/main/online_lobby.tscn"

static var player_one_index: int = 0
static var player_two_index: int = 1
static var player_one_is_ai: bool = false
static var player_two_is_ai: bool = true
static var apply_on_start: bool = false
## Online match (NetSession connected): shared seeds so both devices build the same
## ground and wind. Player slots follow NetSession.local_slot().
static var online: bool = false
static var terrain_seed: int = -1
static var rng_seed: int = 1
## The map's look (a concrete MapTheme.Id; select resolves "Random") and the CPU skill.
static var map_theme: int = 0
static var ai_difficulty: AIProfile.Difficulty = AIProfile.Difficulty.NORMAL


## True if this device may pick roster `index`.
static func is_unlocked(index: int) -> bool:
	return index < STARTERS or Achievements.all_unlocked()


static func load_character(index: int) -> CharacterData:
	var safe: int = clampi(index, 0, ROSTER.size() - 1)
	return load(ROSTER[safe]) as CharacterData
