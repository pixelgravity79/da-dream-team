class_name GameSettings
extends RefCounted
## Player preferences, saved on this device (user://settings.cfg; browser storage on the
## web). Each device keeps its own, so in online play one player can have blood off.

const PATH := "user://settings.cfg"

static var _blood := true
static var _loaded := false


static func blood_enabled() -> bool:
	_ensure_loaded()
	return _blood


static func set_blood(enabled: bool) -> void:
	_ensure_loaded()
	_blood = enabled
	save()


## Re-reads the file (tests use this to check what was saved).
static func reload() -> void:
	_loaded = false
	_ensure_loaded()


static func save() -> void:
	var config := ConfigFile.new()
	config.set_value("effects", "blood", _blood)
	config.save(PATH)


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var config := ConfigFile.new()
	if config.load(PATH) == OK:
		_blood = bool(config.get_value("effects", "blood", true))
