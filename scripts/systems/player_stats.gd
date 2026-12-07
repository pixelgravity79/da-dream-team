class_name PlayerStats
extends RefCounted
## All-time stats for the people playing on this device, saved in user://stats.cfg
## (browser storage on the web). AchievementTracker records them during matches; the
## trophy button's STATS tab shows them. Only this device's human players count (not
## CPUs, and not the other device online).
##
## Counters (see KEYS) plus per-fighter "played:<fighter_id>" and "won:<fighter_id>".

const KEYS: Array[String] = [
	"matches", "wins", "losses", "draws", "throws", "throws_hit", "headshots",
	"damage", "biggest_hit", "specials", "cliff_falls", "streak", "best_streak", "seconds",
]

## Tests point this somewhere else so they never touch the player's own file.
static var path := "user://stats.cfg"
static var _values: Dictionary = {}
static var _loaded := false


static func value(key: String) -> float:
	_ensure_loaded()
	return float(_values.get(key, 0.0))


static func add(key: String, amount: float = 1.0) -> void:
	_ensure_loaded()
	_values[key] = value(key) + amount


## Keeps the larger of the stored value and `amount` (biggest hit, best streak).
static func keep_max(key: String, amount: float) -> void:
	_ensure_loaded()
	_values[key] = maxf(value(key), amount)


static func set_value(key: String, amount: float) -> void:
	_ensure_loaded()
	_values[key] = amount


## Throws that hit someone, as a share of all throws (0 with no throws yet).
static func accuracy() -> float:
	return value("throws_hit") / value("throws") if value("throws") > 0.0 else 0.0


static func win_rate() -> float:
	var decided := value("wins") + value("losses")
	return value("wins") / decided if decided > 0.0 else 0.0


## The fighter_id played most (ties: the first in roster order), or "" if none yet.
static func favorite_fighter() -> String:
	var best := ""
	var most := 0.0
	for roster_path in MatchSetup.ROSTER:
		var data := load(roster_path) as CharacterData
		if data != null and value("played:" + data.fighter_id) > most:
			most = value("played:" + data.fighter_id)
			best = data.fighter_id
	return best


## Every counter, for a backup.
static func snapshot() -> Dictionary:
	_ensure_loaded()
	return _values.duplicate(true)


## Merges a backup in, keeping the larger value of each counter (so restoring an older
## backup never lowers anything). Saves.
static func restore(data: Dictionary) -> void:
	_ensure_loaded()
	for key in data:
		_values[str(key)] = maxf(value(str(key)), float(data[key]))
	save()


static func reset() -> void:
	_values.clear()
	_loaded = true
	save()


## Re-reads the file. (Not "reload": that is Godot's own Script method.)
static func reread() -> void:
	_loaded = false
	_ensure_loaded()


static func save() -> void:
	var config := ConfigFile.new()
	config.set_value("stats", "values", _values)
	WebStorage.save_config(config, path)


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_values = {}
	var config := ConfigFile.new()
	if WebStorage.load_config(config, path):
		_values = config.get_value("stats", "values", {})
