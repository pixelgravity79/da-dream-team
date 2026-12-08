extends CanvasLayer
## Screen changes (autoload "SceneFader"): instead of a hard cut, the screen fades to the
## game's dark blue, the next screen loads, and it fades in again. The game itself also
## fades in when it first opens. Clicks are blocked while a fade covers the screen.

const COLOUR := Color(0.06, 0.07, 0.12)
const FADE_OUT := 0.22
const FADE_IN := 0.32

var _cover: ColorRect
var _tween: Tween
var _busy := false


func _ready() -> void:
	layer = 250
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cover = ColorRect.new()
	_cover.color = COLOUR
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_cover)
	# Opening the game: fade in from dark.
	_fade_to(0.0, FADE_IN + 0.1)


## Goes to the scene at `path` with a fade.
func change_scene(path: String) -> void:
	if _busy:
		return
	_busy = true
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_to(1.0, FADE_OUT).tween_callback(func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file(path)
		# One frame for the new scene to build, then fade it in.
		await get_tree().process_frame
		_busy = false
		_fade_to(0.0, FADE_IN))


func is_fading() -> bool:
	return _busy


func _fade_to(alpha: float, time: float) -> Tween:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_tween.tween_property(_cover, "color:a", alpha, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if alpha <= 0.0:
		_tween.tween_callback(func() -> void: _cover.mouse_filter = Control.MOUSE_FILTER_IGNORE)
	return _tween
