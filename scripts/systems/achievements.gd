class_name Achievements
extends RefCounted
## The game's achievements, saved on this device (user://achievements.cfg; browser
## storage on the web). AchievementTracker unlocks them during matches; the select
## screen's trophy button lists them.
##
## Most unlock at once. Ones with a "goal" collect progress keys (which fighters have
## won, which maps were played, ...) and unlock when they have that many.

const LIST: Array[Dictionary] = [
	{"id": "first_win", "name": "First Victory", "text": "Win a match."},
	{"id": "headhunter", "name": "Headhunter", "text": "Land a headshot."},
	{"id": "power_play", "name": "Power Play", "text": "Hit someone with a special."},
	{"id": "big_hitter", "name": "Big Hitter", "text": "Deal 60 or more damage in one hit."},
	{"id": "sky_diver", "name": "Sky Diver", "text": "Knock someone off a cliff."},
	{"id": "flawless", "name": "Flawless", "text": "Win without losing any health."},
	{"id": "comeback", "name": "Comeback Kid", "text": "Win with 10% health or less."},
	{"id": "bot_basher", "name": "Bot Basher", "text": "Beat a Hard bot."},
	{"id": "brain_freeze", "name": "Brain Freeze", "text": "Click the title five times on the select screen."},
	{"id": "all_fighters", "name": "Master of All", "text": "Win with all four starting fighters.", "goal": 4},
	{"id": "globetrotter", "name": "Globetrotter", "text": "Play on every map.", "goal": 5},
	{"id": "veteran", "name": "Veteran", "text": "Win 10 matches.", "goal": 10},
]

## Tests point this somewhere else so they never touch the player's own file.
static var path := "user://achievements.cfg"
static var _unlocked: Dictionary = {}
static var _progress: Dictionary = {}
static var _loaded := false


static func find(id: String) -> Dictionary:
	for entry in LIST:
		if entry["id"] == id:
			return entry
	return {}


static func goal(id: String) -> int:
	return int(find(id).get("goal", 1))


static func is_unlocked(id: String) -> bool:
	_ensure_loaded()
	return _unlocked.has(id)


## Every achievement earned (this unlocks Hat Expert).
static func all_unlocked() -> bool:
	return unlocked_count() >= LIST.size()


## Beating the secret boss (Top Dog) unlocks him. Kept with the progress keys, so it
## travels with backups and online accounts like everything else (restore() merges it).
const BOSS_KEY := "boss"


static func boss_beaten() -> bool:
	_ensure_loaded()
	return (_progress.get(BOSS_KEY, []) as Array).has("beaten")


## Records the boss win. True only the first time (so the caller can celebrate).
static func mark_boss_beaten() -> bool:
	_ensure_loaded()
	if boss_beaten():
		return false
	var keys: Array = _progress.get(BOSS_KEY, [])
	keys.append("beaten")
	_progress[BOSS_KEY] = keys
	save()
	return true


static func unlocked_count() -> int:
	_ensure_loaded()
	return _unlocked.size()


static func progress(id: String) -> int:
	_ensure_loaded()
	if is_unlocked(id):
		return goal(id)
	return (_progress.get(id, []) as Array).size()


## Unlocks `id`. True only the first time (so the caller can celebrate).
static func unlock(id: String) -> bool:
	_ensure_loaded()
	if find(id).is_empty() or _unlocked.has(id):
		return false
	_unlocked[id] = Time.get_unix_time_from_system()
	save()
	return true


## Adds `key` to a goal achievement's progress (once per key). True if that unlocked it.
static func add_progress(id: String, key: String) -> bool:
	_ensure_loaded()
	if find(id).is_empty() or _unlocked.has(id):
		return false
	var keys: Array = _progress.get(id, [])
	if not keys.has(key):
		keys.append(key)
		_progress[id] = keys
		save()
	return keys.size() >= goal(id) and unlock(id)


## Everything earned, for a backup.
static func snapshot() -> Dictionary:
	_ensure_loaded()
	return {"unlocked": _unlocked.duplicate(true), "progress": _progress.duplicate(true)}


## Merges a backup in: anything earned in either stays earned. Saves.
static func restore(data: Dictionary) -> void:
	_ensure_loaded()
	var unlocked: Dictionary = data.get("unlocked", {})
	for id in unlocked:
		if not find(str(id)).is_empty() and not _unlocked.has(id):
			_unlocked[str(id)] = unlocked[id]
	var progress: Dictionary = data.get("progress", {})
	for id in progress:
		var keys: Array = _progress.get(str(id), [])
		for key in progress[id]:
			if not keys.has(key):
				keys.append(key)
		_progress[str(id)] = keys
	save()


## Clears everything (tests, or a future "reset" button).
static func reset() -> void:
	_unlocked.clear()
	_progress.clear()
	_loaded = true
	save()


## Re-reads the file (tests use it, and after changing `path`).
static func reread() -> void:
	_loaded = false
	_ensure_loaded()


static func save() -> void:
	var config := ConfigFile.new()
	config.set_value("achievements", "unlocked", _unlocked)
	config.set_value("achievements", "progress", _progress)
	WebStorage.save_config(config, path)


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_unlocked = {}
	_progress = {}
	var config := ConfigFile.new()
	if WebStorage.load_config(config, path):
		_unlocked = config.get_value("achievements", "unlocked", {})
		_progress = config.get_value("achievements", "progress", {})
	# Achievements that no longer exist (Long Distance became Brain Freeze) do not count.
	for id in _unlocked.keys():
		if find(str(id)).is_empty():
			_unlocked.erase(id)
