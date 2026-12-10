extends CanvasLayer
## The frames-per-second counter (autoload "FpsMeter"): small, see-through text in the
## bottom-left corner, on every screen, while GameSettings.show_fps() is on (the FPS
## button on the select screen). It blends in: soft white with a faint shadow so it reads
## on sky and ground alike, and only warms a little when the game is struggling.
## Updated twice a second.

const UPDATE_SECONDS := 0.5
const TEXT := Color(1, 1, 1, 0.55)
## Below this many frames a second the text warms slightly.
const SLOW_FPS := 25.0
const SLOW_TEXT := Color(1.0, 0.78, 0.62, 0.7)

var _label: Label
var _panel: PanelContainer
var _wait := 0.0
## Web, with ?fpslog=1 in the address: the frame rate is also logged to the browser
## console every 2 s (for checking performance on a device).
var _log := false
var _log_wait := 2.0


func _ready() -> void:
	layer = 230
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.offset_left = 8
	_panel.offset_bottom = -8
	_panel.offset_top = -38
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := StyleBoxEmpty.new()
	box.content_margin_left = 4
	box.content_margin_right = 4
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)
	if OS.has_feature("web"):
		_log = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('fpslog') || ''", true)) == "1"
		var cap := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('fpscap') || ''", true))
		if cap.is_valid_int():
			GameSettings.set_fps_60(int(cap) >= 60)
	# The saved frame-rate cap (30, or 60 on higher-end devices) applies from the start.
	FrameRate.apply()
	PotatoMode.apply(get_tree())
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", TEXT)
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.28))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.18))
	_label.add_theme_constant_override("outline_size", 3)
	_label.text = "-- FPS"
	_panel.add_child(_label)
	refresh()


## Shows or hides the counter to match the setting.
func refresh() -> void:
	if _panel == null:
		return
	_panel.visible = GameSettings.show_fps()
	_wait = 0.0


func _process(delta: float) -> void:
	if _log:
		_log_wait -= delta
		if _log_wait <= 0.0:
			_log_wait = 2.0
			print("Beanie Masters fps: %d (cap %d)" % [roundi(Engine.get_frames_per_second()), Engine.max_fps])
	if not _panel.visible:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = UPDATE_SECONDS
	var fps := Engine.get_frames_per_second()
	_label.text = "%d FPS" % roundi(fps)
	_label.add_theme_color_override("font_color", TEXT if fps >= SLOW_FPS else SLOW_TEXT)
