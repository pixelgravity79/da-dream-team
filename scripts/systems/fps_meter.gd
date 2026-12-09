extends CanvasLayer
## The frames-per-second counter (autoload "FpsMeter"): a small pill in the bottom-left
## corner, on every screen, while GameSettings.show_fps() is on (the FPS button on the
## select screen). Updated twice a second; green at 55+, yellow at 30+, red below.

const UPDATE_SECONDS := 0.5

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
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.07, 0.12, 0.8)
	box.set_corner_radius_all(10)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)
	if OS.has_feature("web"):
		_log = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('fpslog') || ''", true)) == "1"
		var cap := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('fpscap') || ''", true))
		if cap.is_valid_int():
			GameSettings.set_fps_60(int(cap) >= 60)
	# The saved frame-rate cap (30, or 60 on higher-end devices) applies from the start.
	FrameRate.apply()
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 16)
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
	_label.text = "%d FPS / %d" % [roundi(fps), FrameRate.target()]
	var color := Color(0.45, 0.95, 0.45) if fps >= 55.0 else (Color(1.0, 0.85, 0.3) if fps >= 30.0 else Color(1.0, 0.45, 0.4))
	_label.add_theme_color_override("font_color", color)
