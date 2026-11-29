class_name DeviceProfile
extends RefCounted
## What kind of device the game is running on. DeviceAdapter (autoload) calls detect()
## once at startup; everything else reads the static fields.
##
## Until detect() runs (e.g. headless tests), the profile is a desktop with a mouse.
## Force a profile for testing with `?device=phone|tablet|desktop` in the page URL, or
## `-- --device=phone` after the Godot command line.

enum Kind { DESKTOP, TABLET, PHONE }

## Phones draw every UI element this much larger. In landscape the logical viewport then
## stays at least 960x540, which the compact layouts are built for.
const PHONE_UI_SCALE := 4.0 / 3.0
## A touch screen whose short side is below this many CSS px counts as a phone.
const PHONE_MAX_SHORT_SIDE := 600.0
## Drag length (logical px) for full power. Shorter on smaller screens so a thumb reaches it.
const DRAG_REACH := {Kind.DESKTOP: 260.0, Kind.TABLET: 240.0, Kind.PHONE: 200.0}

const DETECT_JS := """
(function () {
	var n = navigator, d = document, w = window, s = w.screen || {};
	var ua = n.userAgent || "";
	var points = n.maxTouchPoints || 0;
	var mq = function (q) { return !!(w.matchMedia && w.matchMedia(q).matches); };
	var ipadOS = /Macintosh/.test(ua) && points > 1;
	var params = new URLSearchParams(w.location.search || "");
	return JSON.stringify({
		coarse: mq("(pointer: coarse)"),
		ios: /iPhone|iPad|iPod/.test(ua) || ipadOS,
		android: /Android/i.test(ua),
		mobile_ua: /iPhone|iPod/.test(ua) || (/Mobi/i.test(ua) && !/iPad|Tablet/i.test(ua)),
		short_side: Math.min(s.width || w.innerWidth, s.height || w.innerHeight),
		fullscreen: !!(d.fullscreenEnabled || d.webkitFullscreenEnabled),
		standalone: !!n.standalone || mq("(display-mode: standalone)") || mq("(display-mode: fullscreen)"),
		force: params.get("device") || ""
	});
})()
"""

static var kind: Kind = Kind.DESKTOP
## Primary input is a finger (phones and tablets).
static var touch: bool = false
static var ios: bool = false
static var android: bool = false
## The browser can put the game canvas in full screen (not iPhone Safari).
static var fullscreen_supported: bool = false
## Launched from the home screen as a standalone app (already full screen).
static var standalone: bool = false
static var detected: bool = false


## Reads the browser (or OS) and fills in the profile.
static func detect() -> void:
	apply_info(read_environment())


## Applies a detection result. Tests feed sample devices through here.
static func apply_info(info: Dictionary) -> void:
	kind = classify(info)
	touch = kind != Kind.DESKTOP
	ios = bool(info.get("ios", false))
	android = bool(info.get("android", false))
	fullscreen_supported = bool(info.get("fullscreen", false))
	standalone = bool(info.get("standalone", false))
	detected = true


## Back to the default desktop profile.
static func reset() -> void:
	apply_info({})
	detected = false


## Pure device classification from the detection fields (see DETECT_JS).
static func classify(info: Dictionary) -> Kind:
	match str(info.get("force", "")).to_lower():
		"phone":
			return Kind.PHONE
		"tablet":
			return Kind.TABLET
		"desktop":
			return Kind.DESKTOP
	# A touch laptop reports a fine pointer, so it stays a desktop.
	var touch_first := bool(info.get("coarse", false)) or bool(info.get("ios", false)) or bool(info.get("android", false))
	if not touch_first:
		return Kind.DESKTOP
	var short_side := float(info.get("short_side", 0.0))
	if bool(info.get("mobile_ua", false)) or (short_side > 0.0 and short_side < PHONE_MAX_SHORT_SIDE):
		return Kind.PHONE
	return Kind.TABLET


static func read_environment() -> Dictionary:
	var info := {}
	if OS.has_feature("web"):
		var raw: Variant = JavaScriptBridge.eval(DETECT_JS, true)
		if raw is String:
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary:
				info = parsed
	elif OS.has_feature("mobile"):
		var screen := Vector2(DisplayServer.screen_get_size())
		var density := maxf(DisplayServer.screen_get_dpi() / 160.0, 1.0)
		info = {
			"coarse": true,
			"ios": OS.has_feature("ios"),
			"android": OS.has_feature("android"),
			"short_side": minf(screen.x, screen.y) / density,
		}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--device="):
			info["force"] = arg.get_slice("=", 1)
	return info


static func is_phone() -> bool:
	return kind == Kind.PHONE


## Phones use the compact layouts (sized for a 960x540 logical viewport).
static func compact_ui() -> bool:
	return kind == Kind.PHONE


static func ui_scale() -> float:
	return PHONE_UI_SCALE if kind == Kind.PHONE else 1.0


static func drag_reach_px() -> float:
	return DRAG_REACH[kind]


static func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## Show a full-screen button: touch devices whose browser allows it, when not already there.
static func can_offer_fullscreen() -> bool:
	return touch and fullscreen_supported and not standalone and not is_fullscreen()


## iPhone Safari cannot go full screen; a home-screen shortcut can.
static func suggest_home_screen() -> bool:
	return ios and kind == Kind.PHONE and not fullscreen_supported and not standalone


## On the web this must run inside an input callback, e.g. a Button's `pressed` signal.
static func request_fullscreen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


static func kind_name() -> String:
	return ["desktop", "tablet", "phone"][kind]


## Hint wording for the mid-air special.
static func special_prompt() -> String:
	return "Tap anywhere" if touch else "Click or press Space"


static func describe() -> String:
	return "%s (touch=%s ios=%s android=%s fullscreen=%s standalone=%s ui_scale=%.2f)" % [
		kind_name(), touch, ios, android, fullscreen_supported, standalone, ui_scale()
	]
