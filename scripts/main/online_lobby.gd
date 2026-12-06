class_name OnlineLobby
extends Control
## "Two devices" lobby: host a game (shows a 4-digit code) or join one (number pad, or
## the keyboard's digits). Both devices need to be on the same Wi-Fi. Once NetSession
## connects, both go to the fighter select screen in online mode.
##
## Styled like the select screen: the orange-vs-blue backdrop and logo, two big choice
## cards, the code in four digit tiles, and a chunky keypad.

enum Mode { MENU, HOSTING, JOINING }

const INK := Color(0.08, 0.1, 0.16, 1)
const ERROR_COLOR := Color(1.0, 0.62, 0.55)
const OK_COLOR := Color(0.6, 1.0, 0.65)
const CODE_LENGTH := 4

var mode: Mode = Mode.MENU
var entered_code := ""

var _compact := false
var _time := 0.0
var _ribbon: Label
var _content: CenterContainer
var _footer: HBoxContainer
var _status: Label
var _spinner: Spinner
var _tiles: CodeTiles
var _join_button: Button
var _pad: GridContainer
var _retry_button: Button
var _sfx: UiSfx


func _ready() -> void:
	_compact = DeviceProfile.compact_ui()
	Net.session().status_changed.connect(_on_status_changed)
	_sfx = UiSfx.new()
	add_child(_sfx)
	_build_frame()
	show_menu()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	CartoonStyle.draw_versus_backdrop(self, size, _time)


func _build_frame() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20 if _compact else 32)
	margin.add_theme_constant_override("margin_top", 6 if _compact else 12)
	margin.add_theme_constant_override("margin_bottom", 12 if _compact else 20)
	add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6 if _compact else 10)
	margin.add_child(column)

	var heading := VBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", -6)
	column.add_child(heading)
	heading.add_child(GameLogo.new(32 if _compact else 46))
	var ribbon_row := CenterContainer.new()
	ribbon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(ribbon_row)
	var ribbon := PanelContainer.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ribbon_box := StyleBoxFlat.new()
	ribbon_box.bg_color = INK
	ribbon_box.set_corner_radius_all(6)
	ribbon_box.skew = Vector2(-0.3, 0)
	ribbon_box.content_margin_left = 18
	ribbon_box.content_margin_right = 18
	ribbon.add_theme_stylebox_override("panel", ribbon_box)
	_ribbon = Label.new()
	CartoonStyle.style_label(_ribbon, 12 if _compact else 15, Color(1.0, 0.86, 0.2))
	ribbon.add_child(_ribbon)
	ribbon_row.add_child(ribbon)

	_content = CenterContainer.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_content)

	_footer = HBoxContainer.new()
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_theme_constant_override("separation", 12)
	column.add_child(_footer)


func _clear() -> void:
	for container in [_content, _footer]:
		for child in container.get_children():
			child.queue_free()
	_status = null
	_spinner = null
	_tiles = null
	_join_button = null
	_pad = null
	_retry_button = null


func _label(text: String, font_size: int, color: Color = Color.WHITE, outline: int = 0) -> Label:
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
	button.pressed.connect(func() -> void:
		_sfx.play(UiSfx.Cue.SWITCH)
		action.call())
	return button


## Bottom-left: BACK / CANCEL.
func _footer_button(text: String, action: Callable) -> void:
	var back := _button("<  " + text, Color(1, 1, 1, 0.92), INK, Vector2(180 if _compact else 200, 48 if _compact else 52), 18, action)
	_footer.add_child(back)


## A slanted panel in a player's colour (orange: hosting, blue: joining) holding `child`.
func _panel(slot: int, child: Control) -> SlantPanel:
	var panel := SlantPanel.new()
	panel.slot = slot
	panel.add_child(child)
	_content.add_child(panel)
	return panel


## The status line with a spinner while the connection is being made.
func _status_row(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_spinner = Spinner.new()
	_spinner.custom_minimum_size = Vector2(22, 22)
	_spinner.visible = false
	row.add_child(_spinner)
	_status = _label("", 16 if _compact else 18, Color.WHITE, 5)
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(_status)
	parent.add_child(row)


func show_menu() -> void:
	mode = Mode.MENU
	_clear()
	_ribbon.text = "PLAY ON TWO DEVICES"
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 14 if _compact else 20)
	_content.add_child(column)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24 if _compact else 36)
	column.add_child(row)
	var card_size := Vector2(300, 220) if _compact else Vector2(360, 270)
	var host := ChoiceCard.new(0, "HOST A GAME", "Get a code to share", card_size)
	host.pressed.connect(func() -> void:
		_sfx.play(UiSfx.Cue.PICK)
		show_hosting())
	var join := ChoiceCard.new(1, "JOIN A GAME", "Type the host's code", card_size)
	join.pressed.connect(func() -> void:
		_sfx.play(UiSfx.Cue.PICK)
		show_joining())
	row.add_child(host)
	row.add_child(join)
	var tip := _label("Both devices need to be on the same Wi-Fi. One player hosts, the other joins.", 15 if _compact else 17, Color.WHITE, 5)
	column.add_child(tip)
	if not Net.is_supported():
		host.disabled = true
		join.disabled = true
		column.add_child(_label("Open the game in a web browser to play on two devices.", 16, ERROR_COLOR, 5))
	_footer_button("BACK", _back_to_select)


func show_hosting() -> void:
	mode = Mode.HOSTING
	_clear()
	_ribbon.text = "HOST A GAME"
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size = Vector2(520 if _compact else 600, 0)
	column.add_theme_constant_override("separation", 10 if _compact else 14)
	_panel(0, column)
	column.add_child(_label("YOUR GAME CODE", 20 if _compact else 24, Color.WHITE, 6))
	_tiles = CodeTiles.new()
	_tiles.compact = _compact
	_tiles.accent = CartoonStyle.VERSUS_P1
	_tiles.waiting = true
	column.add_child(_tiles)
	column.add_child(_label("On the other device: TWO DEVICES, then JOIN A GAME, then type this code.", 15 if _compact else 16, Color.WHITE, 4))
	_status_row(column)
	_retry_button = _button("TRY AGAIN", Color(1.0, 0.82, 0.2), INK, Vector2(0, 46), 18, show_hosting)
	_retry_button.visible = false
	column.add_child(_retry_button)
	_footer_button("CANCEL", _cancel)
	_set_status("Getting a game code...", Color.WHITE, true)
	Net.session().host()


func show_joining() -> void:
	mode = Mode.JOINING
	entered_code = ""
	_clear()
	_ribbon.text = "JOIN A GAME"
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 24 if _compact else 36)
	_panel(1, row)

	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.custom_minimum_size = Vector2(280 if _compact else 320, 0)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 12)
	row.add_child(left)
	left.add_child(_label("TYPE THE HOST'S CODE", 18 if _compact else 22, Color.WHITE, 6))
	_tiles = CodeTiles.new()
	_tiles.compact = _compact
	_tiles.accent = CartoonStyle.VERSUS_P2
	left.add_child(_tiles)
	_status_row(left)

	_pad = GridContainer.new()
	_pad.columns = 3
	_pad.add_theme_constant_override("h_separation", 8)
	_pad.add_theme_constant_override("v_separation", 8)
	row.add_child(_pad)
	var key := Vector2(76, 52) if _compact else Vector2(88, 62)
	for digit in ["1", "2", "3", "4", "5", "6", "7", "8", "9"]:
		_pad.add_child(_key(digit, Color.WHITE, INK, key, add_digit.bind(digit)))
	_pad.add_child(_key("DEL", Color(0.82, 0.86, 0.94), INK, key, delete_digit))
	_pad.add_child(_key("0", Color.WHITE, INK, key, add_digit.bind("0")))
	_join_button = _key("JOIN", Color(0.24, 0.8, 0.42), Color.WHITE, key, submit_code)
	_pad.add_child(_join_button)
	_footer_button("BACK", _cancel)
	_refresh_code()


## A chunky keypad key: thick ink edge underneath that it presses down into.
func _key(text: String, bg: Color, font_color: Color, min_size: Vector2, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	var normal := CartoonStyle.panel(bg, INK, 14, 3)
	normal.border_width_bottom = 8
	normal.shadow_size = 0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.15) if bg != Color.WHITE else Color(1.0, 0.95, 0.75)
	var pressed_box := normal.duplicate() as StyleBoxFlat
	pressed_box.border_width_bottom = 3
	pressed_box.border_width_top = 8
	pressed_box.bg_color = bg.darkened(0.08)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(bg, 0.45)
	disabled.border_color = Color(INK, 0.5)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed_box)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("disabled", disabled)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, font_color)
	button.add_theme_color_override("font_disabled_color", Color(font_color, 0.5))
	button.add_theme_font_size_override("font_size", 28 if text.length() == 1 else 18)
	button.pressed.connect(func() -> void:
		_sfx.play(UiSfx.Cue.HOVER if text.length() == 1 else UiSfx.Cue.SWITCH)
		action.call())
	return button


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
	_set_status("Looking for game %s..." % entered_code, Color.WHITE, true)
	Net.session().join(entered_code)
	_refresh_code()


func _is_busy() -> bool:
	return Net.session().status == Net.Status.REGISTERING or Net.session().status == Net.Status.CONNECTING


## Join screen only: shows the digits typed so far.
func _refresh_code() -> void:
	if mode != Mode.JOINING or _tiles == null:
		return
	_tiles.set_code(entered_code)
	if _join_button != null:
		_join_button.disabled = entered_code.length() != CODE_LENGTH or _is_busy()


## The digits shown in the code tiles ("" while there is none yet).
func shown_code() -> String:
	return _tiles.code if _tiles != null else ""


func _set_status(text: String, color: Color, busy: bool = false) -> void:
	if _status == null:
		return
	_status.text = text
	_status.add_theme_color_override("font_color", color)
	if _spinner != null:
		_spinner.visible = busy


func _on_status_changed(status: int, detail: String) -> void:
	match status:
		Net.Status.REGISTERING, Net.Status.WAITING, Net.Status.CONNECTING:
			_set_status(detail, Color.WHITE, true)
			if mode == Mode.HOSTING and Net.session().code != "" and _tiles != null and _tiles.code != Net.session().code:
				_tiles.waiting = false
				_tiles.set_code(Net.session().code)
				_sfx.play(UiSfx.Cue.PICK)
		Net.Status.CONNECTED:
			_set_status("Connected!", OK_COLOR)
			_sfx.play(UiSfx.Cue.FIGHT)
			MatchSetup.online = true
			get_tree().change_scene_to_file.call_deferred(MatchSetup.SELECT_SCENE)
		Net.Status.FAILED:
			_set_status(detail, ERROR_COLOR)
			if _retry_button != null:
				_retry_button.visible = true
			if mode == Mode.HOSTING and _tiles != null:
				_tiles.waiting = false
				_tiles.set_code("")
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


# --- Pieces -------------------------------------------------------------------------

## A big HOST / JOIN card in a player's colour with a drawn icon.
class ChoiceCard:
	extends Button

	var slot := 0
	var title := ""
	var blurb := ""
	var _time := 0.0
	var _lift := 0.0

	func _init(for_slot: int, card_title: String, card_blurb: String, min_size: Vector2) -> void:
		slot = for_slot
		title = card_title
		blurb = card_blurb
		custom_minimum_size = min_size
		focus_mode = Control.FOCUS_ALL
		for style in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(style, StyleBoxEmpty.new())

	func _process(delta: float) -> void:
		_time += delta
		_lift = move_toward(_lift, 8.0 if (is_hovered() or has_focus()) and not disabled else 0.0, delta * 60.0)
		queue_redraw()

	func _draw() -> void:
		var accent := CartoonStyle.VERSUS_P1 if slot == 0 else CartoonStyle.VERSUS_P2
		var rect := Rect2(Vector2(0, 8.0 - _lift), size - Vector2(0, 8.0))
		var shadow := StyleBoxFlat.new()
		shadow.bg_color = Color(0, 0, 0, 0.28)
		shadow.set_corner_radius_all(22)
		draw_style_box(shadow, Rect2(rect.position + Vector2(0, 8.0 + _lift * 0.5), rect.size))
		var box := StyleBoxFlat.new()
		box.bg_color = accent.darkened(0.12)
		box.border_color = Color.WHITE if (is_hovered() or has_focus()) and not disabled else INK
		box.set_border_width_all(5)
		box.set_corner_radius_all(22)
		draw_style_box(box, rect)
		var inner := rect.grow(-5.0)
		var top := StyleBoxFlat.new()
		top.bg_color = accent.lightened(0.12)
		top.corner_radius_top_left = 18
		top.corner_radius_top_right = 18
		draw_style_box(top, Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.55)))
		var icon_center := Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.36)
		draw_circle(icon_center, rect.size.y * 0.24, Color(1, 1, 1, 0.16))
		if slot == 0:
			_draw_host_icon(icon_center, rect.size.y * 0.2)
		else:
			_draw_join_icon(icon_center, rect.size.y * 0.2)
		var font := get_theme_default_font()
		var title_size := int(rect.size.y * 0.12)
		_text(font, title, Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.72), title_size, Color.WHITE, 7)
		_text(font, blurb, Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.86), int(title_size * 0.58), Color(1, 1, 1, 0.92), 4)
		if disabled:
			var dim := StyleBoxFlat.new()
			dim.bg_color = Color(INK, 0.45)
			dim.set_corner_radius_all(22)
			draw_style_box(dim, rect)

	func _text(font: Font, text: String, center: Vector2, font_size: int, color: Color, outline: int) -> void:
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var at := center + Vector2(-width * 0.5, font_size * 0.36)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, INK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

	## A phone sending signal waves.
	func _draw_host_icon(center: Vector2, r: float) -> void:
		var phone := Rect2(center + Vector2(-r * 0.75, -r * 0.55), Vector2(r * 0.8, r * 1.4))
		_rounded(phone.grow(3.0), INK, r * 0.18)
		_rounded(phone, Color.WHITE, r * 0.15)
		_rounded(phone.grow(-r * 0.12), Color(0.85, 0.92, 1.0), r * 0.08)
		draw_circle(Vector2(phone.get_center().x, phone.end.y - r * 0.08), r * 0.05, INK)
		var source := Vector2(phone.end.x + r * 0.05, phone.position.y + r * 0.35)
		for wave in 3:
			var pulse := fposmod(_time * 1.2 - wave * 0.33, 1.0)
			var radius := r * (0.35 + 0.35 * wave)
			draw_arc(source, radius, -0.9, 0.9, 16, INK, 9.0, true)
			draw_arc(source, radius, -0.9, 0.9, 16, Color(1, 1, 1, 0.55 + 0.45 * (1.0 - pulse)), 5.0, true)

	## A little keypad.
	func _draw_join_icon(center: Vector2, r: float) -> void:
		var pad := Rect2(center - Vector2(r, r * 0.95), Vector2(r * 2.0, r * 1.9))
		_rounded(pad.grow(3.0), INK, r * 0.2)
		_rounded(pad, Color.WHITE, r * 0.18)
		var key := r * 0.46
		var gap := (pad.size.x - key * 3.0) / 4.0
		var lit := int(_time * 3.0) % 9
		for i in 9:
			var at := pad.position + Vector2(gap + (i % 3) * (key + gap), gap * 0.9 + (i / 3) * (key + gap * 0.8))
			_rounded(Rect2(at, Vector2(key, key * 0.85)), CartoonStyle.VERSUS_P2 if i == lit else Color(0.82, 0.86, 0.94), key * 0.2)

	func _rounded(rect: Rect2, color: Color, radius: float) -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = color
		box.set_corner_radius_all(int(radius))
		draw_style_box(box, rect)


## A slanted panel in a player's colour, like the select screen's showcases.
class SlantPanel:
	extends PanelContainer

	var slot := 0
	const SLANT := 20.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := StyleBoxEmpty.new()
		box.content_margin_left = 30 + SLANT
		box.content_margin_right = 30 + SLANT
		box.content_margin_top = 20
		box.content_margin_bottom = 22
		add_theme_stylebox_override("panel", box)

	func _draw() -> void:
		var accent := CartoonStyle.VERSUS_P1 if slot == 0 else CartoonStyle.VERSUS_P2
		var w := size.x
		var h := size.y
		var points := PackedVector2Array([Vector2(SLANT, 0), Vector2(w, 0), Vector2(w - SLANT, h), Vector2(0, h)])
		var shadow := PackedVector2Array()
		var outline := PackedVector2Array([Vector2(SLANT - 5, -5), Vector2(w + 6, -5), Vector2(w - SLANT + 5, h + 5), Vector2(-6, h + 5)])
		for p in points:
			shadow.append(p + Vector2(0, 8))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.28))
		draw_colored_polygon(outline, INK)
		var top := accent.lightened(0.1)
		var bottom := accent.darkened(0.32)
		draw_polygon(points, PackedColorArray([top, top, bottom, bottom]))
		var x := -h
		while x < w:
			var stripe := PackedVector2Array([Vector2(x, h), Vector2(x + 18.0, h), Vector2(x + 18.0 + h * 0.5, 0), Vector2(x + h * 0.5, 0)])
			for piece in Geometry2D.intersect_polygons(stripe, points):
				draw_colored_polygon(piece, Color(1, 1, 1, 0.07))
			x += 46.0


## Four digit tiles for the game code. The next empty tile glows while typing; the
## host's tiles shimmer while the code is on its way. A new digit pops in.
class CodeTiles:
	extends Control

	var compact := false
	var accent := Color.WHITE
	var waiting := false
	var code := ""
	var _time := 0.0
	var _pop: Array[float] = [0.0, 0.0, 0.0, 0.0]

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 82 if compact else 100)

	func set_code(text: String) -> void:
		for i in mini(text.length(), 4):
			if i >= code.length() or code[i] != text[i]:
				_pop[i] = 1.0
		code = text

	func _process(delta: float) -> void:
		_time += delta
		for i in 4:
			_pop[i] = maxf(0.0, _pop[i] - delta * 4.0)
		queue_redraw()

	func _draw() -> void:
		var tile_h := size.y - 8.0
		var tile_w := tile_h * 0.78
		var gap := tile_w * 0.22
		var total := tile_w * 4.0 + gap * 3.0
		var font := get_theme_default_font()
		var font_size := int(tile_h * 0.66)
		for i in 4:
			var grow := 1.0 + 0.18 * sin(_pop[i] * PI)
			var center := Vector2((size.x - total) * 0.5 + tile_w * 0.5 + i * (tile_w + gap), size.y * 0.5)
			var rect := Rect2(center - Vector2(tile_w, tile_h) * 0.5 * grow, Vector2(tile_w, tile_h) * grow)
			var box := StyleBoxFlat.new()
			box.bg_color = Color(0, 0, 0, 0.25)
			box.set_corner_radius_all(14)
			draw_style_box(box, Rect2(rect.position + Vector2(0, 6), rect.size))
			box.bg_color = Color.WHITE
			box.border_color = INK
			box.set_border_width_all(4)
			var next := i == code.length() and not waiting
			if next:
				box.border_color = accent.lerp(Color.WHITE, 0.5 + 0.5 * sin(_time * 7.0))
				box.set_border_width_all(6)
			draw_style_box(box, rect)
			var inner := StyleBoxFlat.new()
			inner.bg_color = Color(0.88, 0.91, 0.97)
			inner.set_corner_radius_all(10)
			draw_style_box(inner, Rect2(rect.position + Vector2(6, rect.size.y * 0.55), Vector2(rect.size.x - 12, rect.size.y * 0.4)))
			var text := ""
			var color := INK
			if i < code.length():
				text = code[i]
			elif waiting:
				# Shimmer while the code is on its way.
				var wave := 0.5 + 0.5 * sin(_time * 6.0 - i * 0.9)
				draw_circle(rect.get_center(), tile_w * 0.12 * (0.6 + 0.4 * wave), Color(accent, 0.4 + 0.6 * wave))
				continue
			elif next and fmod(_time, 1.0) < 0.55:
				text = "_"
				color = Color(accent, 0.8)
			if text != "":
				var size_px := int(font_size * grow)
				var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
				draw_string(font, rect.get_center() + Vector2(-width * 0.5, size_px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


## A turning ring of dots while the connection is being made.
class Spinner:
	extends Control

	var _time := 0.0

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.4
		for i in 8:
			var a := TAU * i / 8.0 + _time * 5.0
			var fade := float(i) / 8.0
			draw_circle(center + Vector2.from_angle(a) * radius, radius * 0.28, Color(1, 1, 1, 0.25 + 0.75 * fade))

