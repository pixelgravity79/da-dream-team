class_name FrameRate
extends RefCounted
## The frame-rate cap (GameSettings.fps_60). By default the game runs at 30 frames a
## second, which slower devices can hold steadily (a steady 30 feels smoother than a
## stuttering 60, and phones stay cooler). Higher-end devices can switch "60 FPS" on, on
## the select screen or in the pause menu. Gameplay is unaffected either way: physics and
## online play run on their own fixed 60 ticks a second.

const DEFAULT_FPS := 30
const HIGH_FPS := 60


## Applies the saved setting. "60 FPS" leaves the engine uncapped so it draws once per
## screen refresh: a cap that equals the refresh rate makes the web build skip frames
## whenever the browser's frame timing jitters by a hair, which held phones near 45.
static func apply() -> void:
	Engine.max_fps = 0 if GameSettings.fps_60() else DEFAULT_FPS


## The frame rate the game is aiming for, for the FPS counter.
static func target() -> int:
	return HIGH_FPS if GameSettings.fps_60() else DEFAULT_FPS


## Switches between 30 and 60. Returns true if now at 60.
static func toggle() -> bool:
	GameSettings.set_fps_60(not GameSettings.fps_60())
	apply()
	return GameSettings.fps_60()
