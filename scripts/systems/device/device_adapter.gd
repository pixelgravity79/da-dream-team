extends Node
## Autoload: detects the device once (DeviceProfile), then adapts the whole game to it.
##
## - Phones get a larger UI through the root `content_scale_factor`. FollowCamera divides
##   its zoom by the same factor, so the duel framing matches every other device.
## - A touch device held upright gets a "turn your device" overlay and the game pauses.
##   The overlay offers full screen where the browser allows it (which also locks the
##   orientation to landscape on Android) and a "play anyway" escape for rotation-locked phones.

const INK := Color(0.08, 0.1, 0.16)
## Locks landscape whenever the page enters full screen (Android Chrome allows it there).
const ORIENTATION_LOCK_JS := """
(function () {
	if (window.__arcClashOrientationLock) { return; }
	window.__arcClashOrientationLock = true;
	var lock = function () {
		var o = screen.orientation;
		if ((document.fullscreenElement || document.webkitFullscreenElement) && o && o.lock) {
			o.lock("landscape").catch(function () {});
		}
	};
	document.addEventListener("fullscreenchange", lock);
	document.addEventListener("webkitfullscreenchange", lock);
})()
"""

var _layer: CanvasLayer
var _rotate_panel: Control
var _fullscreen_button: Button
var _tip_label: Label
var _dismissed := false
var _paused_by_overlay := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DeviceProfile.detect()
	get_tree().root.content_scale_factor = DeviceProfile.ui_scale()
	if OS.has_feature("web") and DeviceProfile.touch:
		JavaScriptBridge.eval(ORIENTATION_LOCK_JS)
	print("Beanie Masters device: ", DeviceProfile.describe())
	_build_overlay()
	get_tree().root.size_changed.connect(refresh)
	refresh()


func is_portrait() -> bool:
	var size := get_tree().root.size
	return size.y > size.x


func is_rotate_prompt_visible() -> bool:
	return _rotate_panel != null and _rotate_panel.visible


## Shows or hides the rotate prompt for the current orientation and pauses play under it.
func refresh() -> void:
	if _rotate_panel == null:
		return
	var show := DeviceProfile.touch and is_portrait() and not _dismissed
	_rotate_panel.visible = show
	_fullscreen_button.visible = DeviceProfile.can_offer_fullscreen()
	_tip_label.visible = DeviceProfile.suggest_home_screen()
	if show != _paused_by_overlay:
		_paused_by_overlay = show
		get_tree().paused = show


func _process(_delta: float) -> void:
	# Leaving full screen (back gesture) brings the button back.
	if _rotate_panel != null and _rotate_panel.visible:
		_fullscreen_button.visible = DeviceProfile.can_offer_fullscreen()


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 128
	add_child(_layer)

	_rotate_panel = ColorRect.new()
	(_rotate_panel as ColorRect).color = Color(0.1, 0.16, 0.28, 0.97)
	_rotate_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(_rotate_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate_panel.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 28)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(column)

	var icon := RotateIcon.new()
	icon.custom_minimum_size = Vector2(320, 260)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(icon)

	var title := Label.new()
	title.text = "Turn your device sideways"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(title, 64, Color.WHITE, 10)
	column.add_child(title)

	var body := Label.new()
	body.text = "Beanie Masters plays best in landscape."
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(body, 34, Color(0.82, 0.88, 0.98))
	column.add_child(body)

	_fullscreen_button = Button.new()
	_fullscreen_button.text = "PLAY FULL SCREEN"
	_fullscreen_button.custom_minimum_size = Vector2(560, 110)
	_fullscreen_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CartoonStyle.style_button(_fullscreen_button, Color(0.95, 0.78, 0.22), INK, INK, 38, 22)
	_fullscreen_button.pressed.connect(_on_fullscreen_pressed)
	column.add_child(_fullscreen_button)

	_tip_label = Label.new()
	_tip_label.text = "Tip: tap Share, then Add to Home Screen\nto play full screen."
	_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(_tip_label, 30, Color(1, 0.88, 0.5))
	column.add_child(_tip_label)

	var anyway := Button.new()
	anyway.text = "Play anyway"
	anyway.custom_minimum_size = Vector2(420, 96)
	anyway.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CartoonStyle.style_button(anyway, Color(0.18, 0.24, 0.36), Color(0.82, 0.88, 0.98), Color.WHITE, 32, 22)
	anyway.pressed.connect(_on_play_anyway)
	column.add_child(anyway)


func _on_fullscreen_pressed() -> void:
	# Runs inside the tap's input callback, which the browser requires for full screen.
	DeviceProfile.request_fullscreen()


func _on_play_anyway() -> void:
	_dismissed = true
	refresh()


## A phone turning from upright to sideways, drawn in the cartoon style.
class RotateIcon extends Control:
	var _time := 0.0

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		# Ease between upright and sideways, holding at each end.
		var phase := fposmod(_time / 2.4, 1.0)
		var turn := smoothstep(0.15, 0.45, phase) - smoothstep(0.65, 0.95, phase)
		var angle := -PI * 0.5 * turn
		draw_arc(center, 118.0, PI * 1.08, PI * 1.42, 18, Color(1, 0.86, 0.35), 8.0, true)
		var tip := center + Vector2.from_angle(PI * 1.42) * 118.0
		draw_colored_polygon(
			PackedVector2Array([tip + Vector2(14, -6), tip + Vector2(-12, -14), tip + Vector2(-2, 14)]),
			Color(1, 0.86, 0.35)
		)
		draw_set_transform(center, angle, Vector2.ONE)
		var body := Rect2(Vector2(-58, -100), Vector2(116, 200))
		var outline := StyleBoxFlat.new()
		outline.bg_color = Color(0.95, 0.97, 1.0)
		outline.border_color = INK
		outline.set_border_width_all(8)
		outline.set_corner_radius_all(22)
		outline.draw(get_canvas_item(), body)
		draw_rect(Rect2(Vector2(-44, -78), Vector2(88, 150)), Color(0.51, 0.8, 0.98))
		draw_rect(Rect2(Vector2(-44, 40), Vector2(88, 32)), Color(0.28, 0.66, 0.33))
		draw_circle(Vector2(0, 86), 6.0, INK)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
