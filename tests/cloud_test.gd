extends SceneTree
## Online accounts against tests/cloud_mock_server.py (a stand-in for Supabase):
##   python3 tests/cloud_mock_server.py 18765 &
##   godot --headless -s tests/cloud_test.gd -- --port=18765

var _checks := 0
var _failures := 0
var _port := 18765


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_port = int(arg.get_slice("=", 1))
	_run.call_deferred()


func _run() -> void:
	print("== Beanie Masters online accounts test ==")
	var cloud: Node = root.get_node("Cloud")
	cloud.base_url = "http://127.0.0.1:%d" % _port
	cloud.anon_key = "test-anon-key"
	Profiles.path = "user://cloudtest_profiles.cfg"
	Profiles.file_prefix = "user://cloudtest_profile_"
	DirAccess.remove_absolute(Profiles.path)
	Profiles.reread()
	Profiles.enabled = true

	_check(cloud.is_configured(), "online accounts switch on once the project is set")
	_check(cloud.check_username("ab") != "" and cloud.check_username("no spaces") != "" and cloud.check_username("Brendan_01") == "", "usernames are 3-16 letters, numbers or _")

	Profiles.create("Brendan", 1)
	Achievements.unlock("headhunter")
	PlayerStats.add("wins", 4.0)
	PlayerStats.save()
	var result: Array = await _call(cloud, "create_account", ["Brendan_01", "short"])
	_check(not result[0] and "6" in result[1], "passwords need 6+ characters (%s)" % result[1])
	result = await _call(cloud, "create_account", ["Brendan_01", "duckduck"])
	_check(result[0] and Profiles.current().get("account", "") == "brendan_01", "an account is made and linked to the player (%s)" % result[1])
	_check(not "duckduck" in FileAccess.get_file_as_string(Profiles.path), "the password is never saved on the device")
	var rows: Dictionary = await _rows()
	var row: Dictionary = rows.values()[0] if rows.size() == 1 else {}
	_check(row.get("name", "") == "Brendan" and row.get("data", {}).get("achievements", {}).get("unlocked", {}).has("headhunter"), "their progress is saved online")

	result = await _call(cloud, "create_account", ["brendan_01", "another1"])
	_check(not result[0] and "taken" in result[1], "a username can only be used once (%s)" % result[1])

	# Earn more, then the save after a match.
	Achievements.unlock("first_win")
	PlayerStats.add("wins", 1.0)
	PlayerStats.save()
	cloud.push_soon()
	await create_timer(3.0).timeout
	rows = await _rows()
	row = rows.values()[0]
	_check(row["data"]["achievements"]["unlocked"].has("first_win") and float(row["data"]["stats"]["wins"]) == 5.0, "new progress is saved online after a match")

	# A new device: nothing here at all.
	for player: Dictionary in Profiles.players():
		Profiles.remove(player["id"])
	Achievements.reset()
	PlayerStats.reset()
	result = await _call(cloud, "sign_in", ["brendan_01", "wrongpass"])
	_check(not result[0] and "Wrong" in result[1], "a wrong password is refused")
	result = await _call(cloud, "sign_in", ["Brendan_01", "duckduck"])
	_check(result[0] and Profiles.current().get("name", "") == "Brendan" and Profiles.current().get("avatar", -1) == 1, "signing in on a new device brings the player back (%s)" % result[1])
	_check(Achievements.is_unlocked("headhunter") and Achievements.is_unlocked("first_win") and PlayerStats.value("wins") == 5.0, "with all their trophies and stats")

	# Two devices: the other one saves a new trophy online; this one syncs and keeps both.
	var other_rows: Dictionary = await _rows()
	var other: Dictionary = other_rows.values()[0]
	other["data"]["achievements"]["unlocked"]["sky_diver"] = 1.0
	await _put_row({"user_id": other_rows.keys()[0], "progress": other})
	Achievements.unlock("power_play")
	cloud.push_soon()
	await create_timer(3.0).timeout
	var merged: Dictionary = (await _rows()).values()[0]
	_check(Achievements.is_unlocked("sky_diver") and merged["data"]["achievements"]["unlocked"].has("power_play") and merged["data"]["achievements"]["unlocked"].has("sky_diver"), "two devices' trophies merge instead of overwriting each other")

	result = await _call(cloud, "sign_out", [])
	_check(result[0] and Profiles.current().get("account", "x") == "" and Achievements.is_unlocked("first_win"), "signing out online keeps the progress on the device")

	for player: Dictionary in Profiles.players():
		Profiles.remove(player["id"])
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Calls a Cloud method and waits for its `finished` signal: [ok, message].
func _call(cloud: Node, method: String, args: Array) -> Array:
	var outcome := []
	var on_done := func(ok: bool, message: String) -> void: outcome.append_array([ok, message])
	cloud.finished.connect(on_done, CONNECT_ONE_SHOT)
	cloud.callv(method, args)
	while outcome.is_empty():
		await process_frame
	return outcome


func _rows() -> Dictionary:
	var http := HTTPRequest.new()
	root.add_child(http)
	http.request("http://127.0.0.1:%d/debug/rows" % _port)
	var result: Array = await http.request_completed
	http.queue_free()
	return JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())


## Writes a row straight into the stand-in server (as if another device saved it).
func _put_row(row: Dictionary) -> void:
	var http := HTTPRequest.new()
	root.add_child(http)
	http.request("http://127.0.0.1:%d/debug/rows" % _port, ["Content-Type: application/json"], HTTPClient.METHOD_PUT, JSON.stringify(row))
	await http.request_completed
	http.queue_free()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  " + label)
	else:
		_failures += 1
		print("  FAIL  " + label)
