extends Node
## Online accounts (autoload "Cloud"): a username and password, with the player's
## trophies and stats saved online so they come back on any device.
##
## Built on Supabase: its auth API for accounts (the username becomes a made-up email
## address, USERNAME@EMAIL_DOMAIN, so nobody needs a real email), and one database table,
## `progress`, with a row per account holding the player's name, face and a backup
## (Profiles.export_backup()). Row-level security lets each account touch only its own row.
##
## A local player (Profiles) linked to an account keeps the account's username and a
## refresh token (never the password), so the game signs them in again by itself. Their
## progress is pushed after each match and when they sign in; signing in also pulls the
## online copy and merges it (earned stays earned, counters keep the larger value).

signal finished(ok: bool, message: String)

const EMAIL_DOMAIN := "players.beaniemasters.example.com"
const USERNAME_MIN := 3
const USERNAME_MAX := 16
const PASSWORD_MIN := 6

## Tests point these at a local stand-in server.
static var base_url := CloudConfig.SUPABASE_URL
static var anon_key := CloudConfig.SUPABASE_ANON_KEY

var _busy := false
var _push_queued := false


static func is_configured() -> bool:
	return base_url != "" and anon_key != ""


static func clean_username(username: String) -> String:
	return username.strip_edges().to_lower()


## "" if usable, else why not.
static func check_username(username: String) -> String:
	var cleaned := clean_username(username)
	if cleaned.length() < USERNAME_MIN or cleaned.length() > USERNAME_MAX:
		return "Usernames are %d to %d letters or numbers." % [USERNAME_MIN, USERNAME_MAX]
	var regex := RegEx.create_from_string("^[a-z0-9_]+$")
	if regex.search(cleaned) == null:
		return "Usernames can only use letters, numbers and _."
	return ""


func is_busy() -> bool:
	return _busy


## Makes an account and links it to the signed-in local player, then saves their progress
## online. Emits `finished`.
func create_account(username: String, password: String) -> void:
	var problem := _check(username, password)
	if problem != "":
		finished.emit(false, problem)
		return
	_busy = true
	var reply := await _request("/auth/v1/signup", HTTPClient.METHOD_POST, {"email": _email(username), "password": password})
	if not _ok_session(reply):
		_busy = false
		var info: Dictionary = reply["body"] if reply["body"] is Dictionary else {}
		var text := str(info.get("msg", info.get("error_description", info.get("message", ""))))
		if "already" in text.to_lower():
			finished.emit(false, "That username is taken. Try another, or SIGN IN.")
		elif reply["code"] == 0:
			finished.emit(false, "Couldn't reach the online save. Check the internet and try again.")
		else:
			finished.emit(false, "Couldn't make the account (%s)." % text if text != "" else "Couldn't make the account.")
		return
	if not Profiles.has_current():
		# A new device with nobody signed in: the account gets a local player too.
		Profiles.create(username, 0)
	_link(username, reply["body"])
	await _push_now()
	_busy = false
	finished.emit(true, "Account made! Your progress saves online now.")


## Signs in to an account: links it to a local player of the same username (made if
## needed, and signed in locally), merges the online progress in and pushes the result.
func sign_in(username: String, password: String) -> void:
	var problem := _check(username, password)
	if problem != "":
		finished.emit(false, problem)
		return
	_busy = true
	var reply := await _request("/auth/v1/token?grant_type=password", HTTPClient.METHOD_POST, {"email": _email(username), "password": password})
	if not _ok_session(reply):
		_busy = false
		if reply["code"] == 0:
			finished.emit(false, "Couldn't reach the online save. Check the internet and try again.")
		else:
			finished.emit(false, "Wrong username or password.")
		return
	var session: Dictionary = reply["body"]
	var user_id := str(session.get("user", {}).get("id", ""))
	var online := await _request("/rest/v1/progress?user_id=eq.%s&select=*" % user_id, HTTPClient.METHOD_GET, null, str(session["access_token"]))
	var row: Dictionary = {}
	if online["code"] < 300 and online["body"] is Array and not (online["body"] as Array).is_empty():
		row = online["body"][0]
	var player_name := str(row.get("name", username))
	var id := Profiles.find_by_account(clean_username(username))
	if id == "":
		id = Profiles.create_for_account(player_name, int(row.get("avatar", 0)), clean_username(username))
	else:
		Profiles.sign_in(id)
	_link(username, session)
	if row.has("data") and row["data"] is Dictionary:
		Profiles.merge_backup(row["data"])
	await _push_now()
	_busy = false
	finished.emit(true, "Signed in as %s. Welcome back!" % clean_username(username))


## Unlinks the signed-in local player from their account (their progress stays here).
func sign_out() -> void:
	Profiles.set_account(Profiles.current_id(), "", "")
	finished.emit(true, "Signed out online. Your progress stays on this device too.")


## Syncs the signed-in player's progress with their account soon (after a match, or when
## the game opens): pulls and merges what other devices saved, then saves. Quiet: no
## `finished`. Several calls close together make one sync.
func push_soon() -> void:
	if not is_configured() or str(Profiles.current().get("account", "")) == "":
		return
	if _push_queued:
		return
	_push_queued = true
	await get_tree().create_timer(1.5, true, false, true).timeout
	_push_queued = false
	if not _busy:
		_busy = true
		await _push_now()
		_busy = false


## Pushes progress now with a fresh access token (from the stored refresh token).
## True if it was saved.
func _push_now() -> bool:
	var player := Profiles.current()
	var refresh := str(player.get("refresh", ""))
	if refresh == "":
		return false
	var renewed := await _request("/auth/v1/token?grant_type=refresh_token", HTTPClient.METHOD_POST, {"refresh_token": refresh})
	if not _ok_session(renewed):
		return false
	var session: Dictionary = renewed["body"]
	Profiles.set_account(Profiles.current_id(), str(player.get("account", "")), str(session.get("refresh_token", refresh)))
	var user_id := str(session.get("user", {}).get("id", ""))
	var access := str(session["access_token"])
	# Two-way: merge what other devices saved first, so no device overwrites another's.
	var online := await _request("/rest/v1/progress?user_id=eq.%s&select=*" % user_id, HTTPClient.METHOD_GET, null, access)
	if online["code"] < 300 and online["body"] is Array and not (online["body"] as Array).is_empty():
		var remote: Variant = (online["body"] as Array)[0].get("data", {})
		if remote is Dictionary:
			Profiles.merge_backup(remote)
	var data: Variant = JSON.parse_string(Profiles.export_backup())
	var body := {"user_id": user_id, "name": player.get("name", ""), "avatar": player.get("avatar", 0), "data": data}
	var saved := await _request("/rest/v1/progress?on_conflict=user_id", HTTPClient.METHOD_POST, body, access, ["Prefer: resolution=merge-duplicates,return=minimal"])
	return saved["code"] < 300


static func _ok_session(reply: Dictionary) -> bool:
	return reply["code"] > 0 and reply["code"] < 300 and reply["body"] is Dictionary and (reply["body"] as Dictionary).has("access_token")


func _check(username: String, password: String) -> String:
	if not is_configured():
		return "Online accounts aren't switched on yet."
	if _busy:
		return "Hang on, still talking to the online save."
	var problem := check_username(username)
	if problem != "":
		return problem
	if password.length() < PASSWORD_MIN:
		return "Passwords need at least %d characters." % PASSWORD_MIN
	return ""


func _link(username: String, session: Dictionary) -> void:
	Profiles.set_account(Profiles.current_id(), clean_username(username), str(session.get("refresh_token", "")))


static func _email(username: String) -> String:
	return "%s@%s" % [clean_username(username), EMAIL_DOMAIN]


## One HTTP request to the Supabase project: {code, body} (code 0 = no connection).
func _request(path: String, method: int, payload: Variant, access_token: String = "", extra_headers: Array = []) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	# The publishable key goes in `apikey`; Authorization only carries a signed-in user's
	# token (new-style sb_publishable_ keys are not tokens).
	var headers := PackedStringArray(["apikey: " + anon_key, "Content-Type: application/json"])
	if access_token != "":
		headers.append("Authorization: Bearer " + access_token)
	for header in extra_headers:
		headers.append(str(header))
	var error := http.request(base_url + path, headers, method, JSON.stringify(payload) if payload != null else "")
	if error != OK:
		http.queue_free()
		return {"code": 0, "body": {}}
	var result: Array = await http.request_completed
	http.queue_free()
	var code: int = result[1] if result[0] == HTTPRequest.RESULT_SUCCESS else 0
	var text := (result[3] as PackedByteArray).get_string_from_utf8()
	var json := JSON.new()
	var body: Variant = json.data if text != "" and json.parse(text) == OK else {}
	if body == null:
		body = {}
	return {"code": code, "body": body}
