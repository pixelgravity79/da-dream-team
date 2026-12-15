class_name GameSettings
extends RefCounted
## Player preferences, saved on this device (user://settings.cfg; browser storage on the
## web). Each device keeps its own, so in online play one player can have blood off.

const PATH := "user://settings.cfg"

static var _blood := true
## The map picked on the select screen (MapTheme.Id, or MapTheme.RANDOM) and bot skill.
static var _map := 0
static var _difficulty := 1
## Sound: 2 = everything on, 1 = sound effects only (music off), 0 = all off.
static var _sound := 2
## The select screen's roster: 1 = one row of cards, 2 = two rows (less cluttered).
static var _roster_rows := 1
## Show the frames-per-second counter (FpsMeter).
static var _show_fps := false
## The frame rate the game aims for: 30 (default), 60 or 120 (see FrameRate).
static var _fps_target := 30
## The Tech Visitor in matches against the CPU (the pause menu's "?" switch).
static var _visitor_vs_cpu := false
## Potato Mode: lighter graphics for lower-powered devices (see PotatoMode).
static var _potato := false
## The tutorial has been played or turned down (it is offered once, on the first FIGHT!).
static var _tutorial_seen := false
static var _loaded := false


static func blood_enabled() -> bool:
	_ensure_loaded()
	return _blood


static func set_blood(enabled: bool) -> void:
	_ensure_loaded()
	_blood = enabled
	save()


static func map_choice() -> int:
	_ensure_loaded()
	return _map


static func set_map_choice(choice: int) -> void:
	_ensure_loaded()
	_map = choice
	save()


static func ai_difficulty() -> int:
	_ensure_loaded()
	return _difficulty


static func set_ai_difficulty(difficulty: int) -> void:
	_ensure_loaded()
	_difficulty = difficulty
	save()


static func sound_level() -> int:
	_ensure_loaded()
	return _sound


static func set_sound_level(level: int) -> void:
	_ensure_loaded()
	_sound = clampi(level, 0, 2)
	save()


static func roster_rows() -> int:
	_ensure_loaded()
	return _roster_rows


static func set_roster_rows(rows: int) -> void:
	_ensure_loaded()
	_roster_rows = clampi(rows, 1, 2)
	save()


static func show_fps() -> bool:
	_ensure_loaded()
	return _show_fps


static func set_show_fps(shown: bool) -> void:
	_ensure_loaded()
	_show_fps = shown
	save()


static func fps_target() -> int:
	_ensure_loaded()
	return _fps_target


static func set_fps_target(target: int) -> void:
	_ensure_loaded()
	_fps_target = FrameRate.closest_mode(target)
	save()


## True at 60 or 120 (above the default 30).
static func fps_60() -> bool:
	return fps_target() >= 60


## On: 60 frames a second; off: 30.
static func set_fps_60(on: bool) -> void:
	set_fps_target(60 if on else 30)


static func visitor_vs_cpu() -> bool:
	_ensure_loaded()
	return _visitor_vs_cpu


static func set_visitor_vs_cpu(on: bool) -> void:
	_ensure_loaded()
	_visitor_vs_cpu = on
	save()


static func potato() -> bool:
	_ensure_loaded()
	return _potato


static func set_potato(on: bool) -> void:
	_ensure_loaded()
	_potato = on
	save()


static func tutorial_seen() -> bool:
	_ensure_loaded()
	return _tutorial_seen


static func set_tutorial_seen(seen: bool) -> void:
	_ensure_loaded()
	_tutorial_seen = seen
	save()


## Re-reads the file (tests use this to check what was saved).
static func reread() -> void:
	_loaded = false
	_ensure_loaded()


static func save() -> void:
	var config := ConfigFile.new()
	config.set_value("effects", "blood", _blood)
	config.set_value("match", "map", _map)
	config.set_value("match", "difficulty", _difficulty)
	config.set_value("audio", "sound", _sound)
	config.set_value("ui", "roster_rows", _roster_rows)
	config.set_value("ui", "fps", _show_fps)
	config.set_value("ui", "fps_target", _fps_target)
	config.set_value("match", "visitor_vs_cpu", _visitor_vs_cpu)
	config.set_value("ui", "potato", _potato)
	config.set_value("ui", "tutorial_seen", _tutorial_seen)
	WebStorage.save_config(config, PATH)


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var config := ConfigFile.new()
	if WebStorage.load_config(config, PATH):
		_blood = bool(config.get_value("effects", "blood", true))
		_map = clampi(int(config.get_value("match", "map", 0)), MapTheme.RANDOM, MapTheme.count() - 1)
		_difficulty = clampi(int(config.get_value("match", "difficulty", 1)), 0, AIProfile.Difficulty.EXPERT)
		_sound = clampi(int(config.get_value("audio", "sound", 2)), 0, 2)
		_roster_rows = clampi(int(config.get_value("ui", "roster_rows", 1)), 1, 2)
		_show_fps = bool(config.get_value("ui", "fps", false))
		# Older saves only had an on/off 60 FPS switch.
		var old_60 := bool(config.get_value("ui", "fps_60", false))
		_fps_target = FrameRate.closest_mode(int(config.get_value("ui", "fps_target", 60 if old_60 else 30)))
		_visitor_vs_cpu = bool(config.get_value("match", "visitor_vs_cpu", false))
		_potato = bool(config.get_value("ui", "potato", false))
		_tutorial_seen = bool(config.get_value("ui", "tutorial_seen", false))
