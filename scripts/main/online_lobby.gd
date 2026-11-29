class_name OnlineLobby
extends Control
## "Two devices" lobby: host a game (shows a 4-digit code) or join one (number pad, or
## the keyboard's digits). Both devices need to be on the same Wi-Fi. Once NetSession
## connects, both go to the fighter select screen in online mode.

enum Mode { MENU, HOSTING, JOINING }

const INK := Color(0.1, 0.12, 0.16, 1)
const ERROR_COLOR := Color(0.75, 0.16, 0.12)
const CODE_LENGTH := 4

var mode: Mode = Mode.MENU
var entered_code := ""

var _compact := false
var _content: VBoxContainer
var _status: Label
var _code_label: Label
var _join_button: Button
var _pad: GridContainer
var _retry_button: Button


func _ready() -> void:
	_compact = DeviceProfile.compact_ui()
	Net.session().status_changed.connect(_on_status_changed)
	_build_frame()
	show_menu()


func _draw() -> void:
	CartoonStyle.draw_backdrop(self, size)


func _build_frame() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(600 if _compact else 680, 0)
	panel.add_theme_stylebox_override("panel", CartoonStyle.panel(Color(0.97, 0.98, 1.0, 0.97), INK, 22, 5))
	center.add_child(panel)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10 if _compact else 14)
	panel.add_child(_content)


func _clear() -> void:
	for child in _content.get_children():
		child.queue_free()
	_status = null
	_code_label = null
	_join_button = null
	_pad = null
	_retry_button = null


func _label(text: String, font_size: int, color: Color = INK, outline: int = 0) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	CartoonStyle.style_label(label, font_size, color, outline)
	return label


func _button(text: String, bg: Color, font_color: Color, min_size: Vector2, font_size: int, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	CartoonStyle.style_button(button, bg, INK, font_color, font_size, 16)
	button.pressed.connect(action)
	return button


func show_menu() -> void:
	mode = Mode.MENU
	_clear()
	_content.add_child(_label("PLAY ON TWO DEVICES", 30 if _compact else 36))
	_content.add_child(_label("Both devices need to be on the same Wi-Fi. One player hosts, the other joins with the game code.", 16, Color(0.25, 0.3, 0.4)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	var size := Vector2(240, 78) if _compact else Vector2(270, 90)
	var host_button := _button("HOST A GAME", Color(0.95, 0.78, 0.22), INK, size, 24, show_hosting)
	var join_button := _button("JOIN A GAME", Color(0.22, 0.48, 0.95), Color.WHITE, size, 24, show_joining)
	row.add_child(host_button)
	row.add_child(join_button)
	_content.add_child(row)
	if not Net.is_supported():
		host_button.disabled = true
		join_button.disabled = true
		_content.add_child(_label("Open the game in a web browser to play on two devices.", 16, ERROR_COLOR))
	_content.add_child(_button("BACK", Color(0.9, 0.92, 0.96), INK, Vector2(0, 48), 18, _back_to_select))


func show_hosting() -> void:
	mode = Mode.HOSTING
	_clear()
	_content.add_child(_label("HOST A GAME", 30 if _compact else 34))
	_content.add_child(_label("Your game code", 18, Color(0.25, 0.3, 0.4)))
	_code_label = _label("- - - -", 64 if _compact else 76, Color(0.93, 0.28, 0.24), 6)
	_content.add_child(_code_label)
	_content.add_child(_label("On the other device, tap TWO DEVICES, then JOIN A GAME, and type this code.", 16, Color(0.25, 0.3, 0.4)))
	_status = _label("Getting a game code...", 18)
	_content.add_child(_status)
	_retry_button = _button("TRY AGAIN", Color(0.95, 0.78, 0.22), INK, Vector2(0, 48), 18, show_hosting)
	_retry_button.visible = false
	_content.add_child(_retry_button)
	_content.add_child(_button("CANCEL", Color(0.9, 0.92, 0.96), INK, Vector2(0, 48), 18, _cancel))
	Net.session().host()


func show_joining() -> void:
	mode = Mode.JOINING
	entered_code = ""
	_clear()
	_content.add_child(_label("JOIN A GAME", 30 if _compact else 34))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_child(row)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	left.add_child(_label("Type the host's game code", 17, Color(0.25, 0.3, 0.4)))
	_code_label = _label("", 56 if _compact else 64, Color(0.22, 0.48, 0.95), 6)
	left.add_child(_code_label)
	_status = _label("", 16)
	left.add_child(_status)
	left.add_child(_button("BACK", Color(0.9, 0.92, 0.96), INK, Vector2(0, 46), 18, _cancel))

	_pad = GridContainer.new()
	_pad.columns = 3
	_pad.add_theme_constant_override("h_separation", 8)
	_pad.add_theme_constant_override("v_separation", 8)
	row.add_child(_pad)
	var key := Vector2(78, 54) if _compact else Vector2(84, 60)
	for digit in ["1", "2", "3", "4", "5", "6", "7", "8", "9"]:
		_pad.add_child(_button(digit, Color(0.94, 0.95, 0.98), INK, key, 26, add_digit.bind(digit)))
	_pad.add_child(_button("DEL", Color(0.9, 0.92, 0.96), INK, key, 18, delete_digit))
	_pad.add_child(_button("0", Color(0.94, 0.95, 0.98), INK, key, 26, add_digit.bind("0")))
	_join_button = _button("JOIN", Color(0.22, 0.75, 0.4), Color.WHITE, key, 20, submit_code)
	_pad.add_child(_join_button)
	_refresh_code()


func add_digit(digit: String) -> void:
	if mode != Mode.JOINING or entered_code.length() >= CODE_LENGTH or _is_busy():
		return
	entered_code += digit
	_status.text = ""
	_refresh_code()


func delete_digit() -> void:
	if mode != Mode.JOINING or _is_busy():
		return
	entered_code = entered_code.left(maxi(entered_code.length() - 1, 0))
	_refresh_code()


func submit_code() -> void:
	if mode != Mode.JOINING or entered_code.length() != CODE_LENGTH or _is_busy():
		return
	_set_status("Looking for game %s..." % entered_code, INK)
	Net.session().join(entered_code)
	_refresh_code()


func _is_busy() -> bool:
	return Net.session().status == Net.Status.REGISTERING or Net.session().status == Net.Status.CONNECTING


## Join screen only: shows the digits typed so far.
func _refresh_code() -> void:
	if mode != Mode.JOINING or _code_label == null:
		return
	var shown := ""
	for i in CODE_LENGTH:
		shown += (entered_code[i] if i < entered_code.length() else "_") + (" " if i < CODE_LENGTH - 1 else "")
	_code_label.text = shown
	if _join_button != null:
		_join_button.disabled = entered_code.length() != CODE_LENGTH or _is_busy()


## "4821" -> "4 8 2 1", easier to read out loud.
static func _spaced(text: String) -> String:
	var spaced := ""
	for i in text.length():
		spaced += text[i] + (" " if i < text.length() - 1 else "")
	return spaced


func _set_status(text: String, color: Color) -> void:
	if _status == null:
		return
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _on_status_changed(status: int, detail: String) -> void:
	match status:
		Net.Status.REGISTERING, Net.Status.WAITING, Net.Status.CONNECTING:
			_set_status(detail, INK)
			if mode == Mode.HOSTING and Net.session().code != "" and _code_label != null:
				_code_label.text = _spaced(Net.session().code)
		Net.Status.CONNECTED:
			_set_status("Connected!", Color(0.15, 0.55, 0.3))
			MatchSetup.online = true
			get_tree().change_scene_to_file.call_deferred(MatchSetup.SELECT_SCENE)
		Net.Status.FAILED:
			_set_status(detail, ERROR_COLOR)
			if _retry_button != null:
				_retry_button.visible = true
			if mode == Mode.HOSTING and _code_label != null:
				_code_label.text = "- - - -"
	_refresh_code()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or mode != Mode.JOINING:
		return
	if key.keycode >= KEY_0 and key.keycode <= KEY_9:
		add_digit(str(key.keycode - KEY_0))
	elif key.keycode >= KEY_KP_0 and key.keycode <= KEY_KP_9:
		add_digit(str(key.keycode - KEY_KP_0))
	elif key.keycode == KEY_BACKSPACE:
		delete_digit()
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		submit_code()
	else:
		return
	get_viewport().set_input_as_handled()


func _cancel() -> void:
	Net.session().leave()
	show_menu()


func _back_to_select() -> void:
	Net.session().leave()
	MatchSetup.online = false
	get_tree().change_scene_to_file(MatchSetup.SELECT_SCENE)
