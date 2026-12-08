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
	"res://resources/roster/top_dog.tres",
]
## The fighters everyone starts with (the rest are unlocked). Master of All counts these.
const STARTERS := 4
## Hat Expert (roster 4) unlocks once every achievement is earned.
const HAT_EXPERT := 4
## Top Dog (roster 5) is the secret boss: earning every achievement opens boss mode, and
## beating him there unlocks him.
const TOP_DOG := 5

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
## Secret boss fight: Player One (their own pick) against Top Dog on the volcano.
static var boss_mode: bool = false


## Goes to another screen with a soft fade (SceneFader), or straight there if it is not
## running (some tests).
static func go_to(path: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var fader := tree.root.get_node_or_null("SceneFader")
	if fader != null and fader.has_method("change_scene"):
		fader.call("change_scene", path)
	else:
		tree.change_scene_to_file(path)


## True if this device may pick roster `index`.
static func is_unlocked(index: int) -> bool:
	if index == TOP_DOG:
		return Achievements.boss_beaten()
	return index < STARTERS or Achievements.all_unlocked()


## Boss mode is open once every achievement is earned.
static func boss_mode_open() -> bool:
	return Achievements.all_unlocked()


static func load_character(index: int) -> CharacterData:
	var safe: int = clampi(index, 0, ROSTER.size() - 1)
	return load(ROSTER[safe]) as CharacterData
