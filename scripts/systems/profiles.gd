class_name Profiles
extends RefCounted
## Players on this device ("Who's playing?"). Each has a name, a face (a starter fighter's
## photo) and their own achievements and stats files; the device remembers who signed in
## last, so the game opens as them next time. Saved in user://profiles.cfg (with the web
## localStorage copy, see WebStorage).
##
## Backups: export_backup() packs a player's name, face, achievements and stats into a
## small JSON text the player can download; import_backup() reads it back (as a new
## player, or over an existing one with the same name).

## Tests point these somewhere else so they never touch the player's own files.
static var path := "user://profiles.cfg"
static var file_prefix := "user://profile_"
const BACKUP_FORMAT := "beanie-masters-backup"
const NAME_LIMIT := 12

## Tests turn this off so the select screen never points the game at real profiles.
static var enabled := true
static var _players: Array = []
static var _current := ""
static var _next_id := 1
static var _loaded := false


## [{id, name, avatar}, ...] in the order they were made.
static func players() -> Array:
	_ensure_loaded()
	return _players.duplicate(true)


static func current_id() -> String:
	_ensure_loaded()
	return _current


## The signed-in player ({} if nobody yet).
static func current() -> Dictionary:
	for player: Dictionary in players():
		if player["id"] == _current:
			return player
	return {}


static func has_current() -> bool:
	return not current().is_empty()


static func achievements_path(id: String) -> String:
	return "%s%s_achievements.cfg" % [file_prefix, id]


static func stats_path(id: String) -> String:
	return "%s%s_stats.cfg" % [file_prefix, id]


## A new player, signed in at once. The very first player keeps any progress saved before
## sign-in existed. Returns their id.
static func create(player_name: String, avatar: int) -> String:
	_ensure_loaded()
	var id := str(_next_id)
	_next_id += 1
	var first := _players.is_empty()
	_players.append({"id": id, "name": clean_name(player_name), "avatar": clampi(avatar, 0, MatchSetup.STARTERS - 1)})
	if first:
		_adopt_old_progress(id)
	sign_in(id)
	return id


## Signs in as `id` and points achievements and stats at their files.
static func sign_in(id: String) -> void:
	_ensure_loaded()
	_current = id
	save()
	apply()


static func rename(id: String, player_name: String, avatar: int) -> void:
	_ensure_loaded()
	for player: Dictionary in _players:
		if player["id"] == id:
			player["name"] = clean_name(player_name)
			player["avatar"] = clampi(avatar, 0, MatchSetup.STARTERS - 1)
	save()


## The local player linked to an online account (username), or "".
static func find_by_account(account: String) -> String:
	for player: Dictionary in players():
		if str(player.get("account", "")) == account:
			return player["id"]
	return ""


## A new local player for an online account, signed in. Returns their id.
static func create_for_account(player_name: String, avatar: int, account: String) -> String:
	var id := create(player_name, avatar)
	set_account(id, account, "")
	return id


## Links (or with account "", unlinks) a player to an online account. Keeps the account's
## refresh token so the game can sign in again by itself; never a password.
static func set_account(id: String, account: String, refresh: String) -> void:
	_ensure_loaded()
	for player: Dictionary in _players:
		if player["id"] == id:
			player["account"] = account
			player["refresh"] = refresh
	save()


## Merges backup data (a parsed backup) into the signed-in player's progress.
static func merge_backup(data: Dictionary) -> void:
	Achievements.restore(data.get("achievements", {}))
	PlayerStats.restore(data.get("stats", {}))


## Removes a player and their progress. Signs out if it was the current one.
static func remove(id: String) -> void:
	_ensure_loaded()
	_players = _players.filter(func(p: Dictionary) -> bool: return p["id"] != id)
	DirAccess.remove_absolute(achievements_path(id))
	DirAccess.remove_absolute(stats_path(id))
	if _current == id:
		_current = ""
	save()
	apply()


## Points Achievements and PlayerStats at the signed-in player's files.
static func apply() -> void:
	if not enabled:
		return
	_ensure_loaded()
	var id := _current if _current != "" else "guest"
	Achievements.path = achievements_path(id)
	Achievements.reread()
	PlayerStats.path = stats_path(id)
	PlayerStats.reread()


static func clean_name(player_name: String) -> String:
	var trimmed := player_name.strip_edges()
	if trimmed == "":
		trimmed = "Player"
	return trimmed.left(NAME_LIMIT).strip_edges()


## The signed-in player's progress as backup text (JSON).
static func export_backup() -> String:
	var player := current()
	return JSON.stringify({
		"format": BACKUP_FORMAT,
		"version": 1,
		"name": player.get("name", "Player"),
		"avatar": player.get("avatar", 0),
		"achievements": Achievements.snapshot(),
		"stats": PlayerStats.snapshot(),
	})


## Restores backup text: over the player with the same name, or as a new player. Signs in
## as them. Returns their name, or "" if the text is not a backup.
static func import_backup(text: String) -> String:
	var json := JSON.new()
	if json.parse(text) != OK:
		return ""
	var data: Variant = json.data
	if not (data is Dictionary) or data.get("format", "") != BACKUP_FORMAT:
		return ""
	var player_name := clean_name(str(data.get("name", "Player")))
	var id := ""
	for player: Dictionary in players():
		if player["name"] == player_name:
			id = player["id"]
	if id == "":
		_ensure_loaded()
		id = str(_next_id)
		_next_id += 1
		_players.append({"id": id, "name": player_name, "avatar": clampi(int(data.get("avatar", 0)), 0, MatchSetup.STARTERS - 1)})
	sign_in(id)
	merge_backup(data)
	return player_name


static func save() -> void:
	var config := ConfigFile.new()
	config.set_value("profiles", "players", _players)
	config.set_value("profiles", "current", _current)
	config.set_value("profiles", "next_id", _next_id)
	WebStorage.save_config(config, path)


## Forgets what is in memory (tests).
static func reread() -> void:
	_loaded = false
	_ensure_loaded()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_players = []
	_current = ""
	_next_id = 1
	var config := ConfigFile.new()
	if WebStorage.load_config(config, path):
		_players = config.get_value("profiles", "players", [])
		_current = str(config.get_value("profiles", "current", ""))
		_next_id = int(config.get_value("profiles", "next_id", _players.size() + 1))


## Progress saved before sign-in existed (one shared file each) becomes the first player's.
static func _adopt_old_progress(id: String) -> void:
	for pair in [["user://achievements.cfg", achievements_path(id)], ["user://stats.cfg", stats_path(id)]]:
		var config := ConfigFile.new()
		if WebStorage.load_config(config, pair[0]) and not FileAccess.file_exists(pair[1]):
			WebStorage.save_config(config, pair[1])
