class_name PotatoMode
extends RefCounted
## Potato Mode (GameSettings.potato, the potato button on the select screen and in the
## pause menu): for lower-powered devices. The game stays smooth with less to do:
##   - it draws at its base size (1280x720) and the screen scales that up, instead of
##     drawing every pixel of a sharp phone screen;
##   - a steady 30 frames a second (the 60 FPS switch waits until it is off);
##   - no snow, embers or bird flocks, fewer wind streaks, lighter blood, impact bursts
##     and dust, and no glow behind the boss.
## Gameplay is the same either way, so online matches stay in sync with any mix.


static func enabled() -> bool:
	return GameSettings.potato()


## Applies the saved setting to the whole game (resolution and frame rate).
static func apply(tree: SceneTree) -> void:
	if tree != null and tree.root != null:
		tree.root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT if enabled() else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	FrameRate.apply()


## Switches Potato Mode. Returns true if it is now on.
static func toggle(tree: SceneTree) -> bool:
	GameSettings.set_potato(not enabled())
	apply(tree)
	return enabled()


## `full` effect pieces in Potato Mode: fewer (at least `least`), else all of them.
static func pieces(full: int, least: int = 1) -> int:
	return maxi(least, int(round(full * 0.4))) if enabled() else full


## A potato, centred on `c` (about 30 x 22 px at `size` 1): a lumpy tan oval with a
## darker outline, a soft highlight and a few eyes.
static func draw_icon(item: CanvasItem, c: Vector2, size: float = 1.0, lit: bool = true) -> void:
	var skin := Color(0.85, 0.66, 0.4) if lit else Color(0.62, 0.55, 0.47)
	var shape := PackedVector2Array()
	for i in 28:
		var t := TAU * i / 28.0
		var lump := 1.0 + 0.07 * sin(t * 3.0 + 0.6) + 0.04 * sin(t * 5.0)
		shape.append(c + Vector2(cos(t) * 15.0, sin(t) * 10.5) * lump * size)
	var outline := Geometry2D.offset_polygon(shape, 1.8 * size)
	if not outline.is_empty():
		Smooth.fill(item, outline[0], Color(0.32, 0.2, 0.1))
	Smooth.fill(item, shape, skin)
	Smooth.circle(item, c + Vector2(-5, -4) * size, 4.0 * size, Color(1, 1, 1, 0.22))
	for eye: Vector2 in [Vector2(5, -3), Vector2(-3, 4), Vector2(9, 4), Vector2(-9, -1)]:
		Smooth.circle(item, c + eye * size, 1.2 * size, Color(0.45, 0.3, 0.16))
