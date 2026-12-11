class_name FrameRate
extends RefCounted
## The frame rate (GameSettings.fps_target): 30, 60 or 120 frames a second, picked on the
## select screen (the "30" / "60" / "120" button, top right) or in the pause menu.
##   30 (default): slower devices hold it steadily, and phones stay cooler.
##   60: a steady 60, on 60 Hz and 120 Hz screens alike.
##   120: no cap at all, so the game draws once per screen refresh: 120 on a 120 Hz screen
##        (144 on a 144 Hz one), and 60 on an ordinary 60 Hz screen.
## Potato Mode holds 30 whatever this says. Gameplay is unaffected: physics and online
## play run on their own fixed 60 ticks a second, and thrown weapons are drawn smoothly
## between those ticks (Projectile.render_position).

const MODES: Array[int] = [30, 60, 120]
const DEFAULT_FPS := 30
## The 60 mode's cap sits a little above 60. On the web the limiter skips a screen refresh
## whenever one comes even a hair early, so an exact 60 would stutter on a 60 Hz screen;
## 62 lets every 60 Hz refresh through and every other 120 Hz one.
const CAP_60 := 62


## The cap Engine.max_fps gets for a mode (0 = none).
static func cap_for(target: int, potato: bool = false) -> int:
	if potato or target <= 30:
		return DEFAULT_FPS
	return CAP_60 if target <= 60 else 0


## Applies the saved setting.
static func apply() -> void:
	Engine.max_fps = cap_for(GameSettings.fps_target(), GameSettings.potato())


## Steps 30 -> 60 -> 120 -> 30. Returns the new target.
static func cycle() -> int:
	var index := MODES.find(GameSettings.fps_target())
	GameSettings.set_fps_target(MODES[(index + 1) % MODES.size()])
	apply()
	return GameSettings.fps_target()


## The nearest of 30 / 60 / 120 to `value`.
static func closest_mode(value: int) -> int:
	var best := DEFAULT_FPS
	for mode in MODES:
		if absi(mode - value) < absi(best - value):
			best = mode
	return best
