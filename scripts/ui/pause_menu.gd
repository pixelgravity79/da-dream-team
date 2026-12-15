class_name PauseMenu
extends Control
## The pause button (a round button under the left health panel) and its menu.
##
## Against the CPU, or two players on one device, it pauses the game (the whole tree
## stops) with RESUME, RESTART and CHANGE FIGHTERS.
##
## Online the game can't stop (two devices play in step), so the menu says so and offers
## ASK TO CHANGE FIGHTERS: the other player gets "wants to change fighters" with AGREE /
## KEEP PLAYING. Only if they agree do both go back to character select. If both ask at
## the same time, that counts as agreeing.
##
## Messages (through NetMatch control): {"t": "change_ask"} and {"t": "change_reply",
## "ok": bool}. Agreeing sends the existing "to_select", which takes both devices back.

const INK := Color(0.08, 0.1, 0.16, 1)
const GOLD := Color(1.0, 0.82, 0.2)
const NAVY := Color(0.12, 0.14, 0.23)
const PURPLE := Color(0.6, 0.42, 0.95)
const SOFT := Color(0.82, 0.86, 0.95)

enum Ask { NONE, WAITING, ASKED_BY_OTHER }

var arena: Node
var compact := false
var pause_button: Button
var ask_state: Ask = Ask.NONE
var _overlay: Control
## The menu card (it eases in and out, see GameUI.pop_in), and whether it is closing.
var _card: Control
var _closing := false
var _pop_tween: Tween
var _card_column: VBoxContainer
var _title: Label
var _status: Label
var _buttons: HBoxContainer
## The "?" switch for the Tech Visitor against the CPU.
var visitor_button: Button
## Potato Mode's switch.
var potato_button: Button
## The frame-rate switch (30 / 60 / 120).
var fps_mode_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Keeps working while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	pause_button = Button.new()
	pause_button.name = "PauseButton"
	pause_button.tooltip_text = "Pause"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pause_button.position = Vector2(14, 128 if compact else 136)
	pause_button.size = Vector2(52, 52)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		pause_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	pause_button.draw.connect(_draw_pause_button)
	pause_button.mouse_entered.connect(pause_button.queue_redraw)
	pause_button.mouse_exited.connect(pause_button.queue_redraw)
	pause_button.pressed.connect(open)
	add_child(pause_button)
	_build_overlay()
	var turns := _turn_manager()
	if turns != null:
		turns.match_over.connect(_on_match_over)
		turns.match_started.connect(_on_match_started)


func _on_match_over(_winner: Fighter) -> void:
	# The victory card has its own Rematch / Change Fighters.
	close()
	pause_button.visible = false


## A new match (or rematch): any ask still waiting is over.
func _on_match_started(_roster: Array) -> void:
	ask_state = Ask.NONE
	close()
	pause_button.visible = true


func is_online() -> bool:
	return arena != null and arena.has_method("is_online") and arena.is_online()


func is_open() -> bool:
	return _overlay.visible and not _closing


func _turn_manager() -> TurnManager:
	return arena.get_node_or_null("TurnManager") as TurnManager if arena != null else null


## Opens the menu: pauses the game offline; online, shows the ask-to-change options.
func open() -> void:
	if is_open():
		return
	_refresh_visitor_button()
	_show_overlay()
	if is_online():
		_show_online()
	else:
		get_tree().paused = true
		_show_offline()


## Shows the menu (easing in), cancelling a close that is still fading out.
func _show_overlay() -> void:
	var was_shown := _overlay.visible and not _closing
	_closing = false
	_overlay.visible = true
	if _pop_tween != null:
		_pop_tween.kill()
		_pop_tween = null
	if _card != null and not was_shown and is_inside_tree():
		_pop_tween = GameUI.pop_in(_overlay, _card)
	else:
		_overlay.modulate.a = 1.0
		if _card != null:
			_card.scale = Vector2.ONE


func close() -> void:
	if get_tree() != null:
		get_tree().paused = false
	if not _overlay.visible or _closing:
		return
	if _card == null or not is_inside_tree():
		_overlay.visible = false
		return
	_closing = true
	if _pop_tween != null:
		_pop_tween.kill()
	_pop_tween = GameUI.pop_out(_overlay, _card, func() -> void:
		if _closing:
			_overlay.visible = false
			_overlay.modulate.a = 1.0
			_closing = false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and pause_button.visible:
		if is_open() and ask_state == Ask.NONE:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


# --- Offline -----------------------------------------------------------------------

func _show_offline() -> void:
	_title.text = "PAUSED"
	_say("")
	if arena != null and arena.get("tutorial_mode") == true:
		# The tutorial: start it over, or leave for the select screen.
		_set_buttons([
			["RESUME", GOLD, INK, close],
			["START OVER", Color(0.24, 0.55, 1.0), Color.WHITE, restart],
			["LEAVE TUTORIAL", Color(0.93, 0.3, 0.26), Color.WHITE, change_fighters],
		])
		return
	_set_buttons([
		["RESUME", GOLD, INK, close],
		["RESTART", Color(0.24, 0.55, 1.0), Color.WHITE, restart],
		["CHANGE FIGHTERS", Color(0.93, 0.3, 0.26), Color.WHITE, change_fighters],
	])


func restart() -> void:
	close()
	if arena != null:
		arena.rematch()


func change_fighters() -> void:
	close()
	if arena != null:
		arena.leave_to_select()


# --- Online ------------------------------------------------------------------------

func _show_online() -> void:
	_title.text = "PLAYING ONLINE"
	match ask_state:
		Ask.WAITING:
			_say("Waiting for the other player to agree...", SOFT)
			_set_buttons([["CANCEL", Color(0.92, 0.93, 0.97), INK, cancel_ask]])
		Ask.ASKED_BY_OTHER:
			_title.text = "CHANGE FIGHTERS?"
			_say("The other player wants to change fighters.", GOLD)
			_set_buttons([
				["KEEP PLAYING", Color(0.92, 0.93, 0.97), INK, answer.bind(false)],
				["AGREE", Color(0.26, 0.8, 0.44), Color.WHITE, answer.bind(true)],
			])
		_:
			_say("The game keeps going while two devices play. To change fighters, both players have to agree.", SOFT)
			_set_buttons([
				["KEEP PLAYING", GOLD, INK, close],
				["ASK TO CHANGE FIGHTERS", PURPLE, Color.WHITE, ask_change],
			])


## Asks the other device to go back to character select together.
func ask_change() -> void:
	if not is_online():
		return
	ask_state = Ask.WAITING
	_send({"t": "change_ask"})
	_show_online()


func cancel_ask() -> void:
	ask_state = Ask.NONE
	_send({"t": "change_reply", "ok": false, "cancel": true})
	close()


## Our answer to the other player's ask.
func answer(ok: bool) -> void:
	ask_state = Ask.NONE
	if ok:
		close()
		# "to_select" takes both devices back to character select.
		arena.leave_to_select()
		return
	_send({"t": "change_reply", "ok": false})
	close()


## The other device asked to change fighters (or cancelled its ask).
func on_ask() -> void:
	if ask_state == Ask.WAITING:
		# Both asked at once: that's both agreeing.
		answer(true)
		return
	ask_state = Ask.ASKED_BY_OTHER
	_show_overlay()
	_show_online()


func on_reply(msg: Dictionary) -> void:
	if bool(msg.get("ok", false)):
		return
	if msg.get("cancel", false):
		# They took back their ask.
		if ask_state == Ask.ASKED_BY_OTHER:
			ask_state = Ask.NONE
			close()
		return
	if ask_state == Ask.WAITING:
		ask_state = Ask.NONE
		_show_overlay()
		_title.text = "KEEP PLAYING"
		_say("The other player wants to keep playing.", Color(1.0, 0.65, 0.55))
		_set_buttons([["OK", GOLD, INK, close]])


func _send(msg: Dictionary) -> void:
	var net: Node = arena.get("net_match") if arena != null else null
	if net != null:
		net.send_control(msg)


# --- Building ----------------------------------------------------------------------

func _draw_pause_button() -> void:
	var c := pause_button.size * 0.5
	var hover := pause_button.is_hovered()
	pause_button.draw_circle(c + Vector2(0, 3), 23.0, Color(0, 0, 0, 0.3), true, -1, true)
	pause_button.draw_circle(c, 23.0, INK, true, -1, true)
	pause_button.draw_circle(c, 19.5, Color(0.2, 0.23, 0.35) if hover else NAVY.lightened(0.05), true, -1, true)
	for x in [-6.0, 6.0]:
		var bar := Rect2(c + Vector2(x - 3.5, -9), Vector2(7, 18))
		pause_button.draw_rect(bar, GOLD)


func _build_overlay() -> void:
	_overlay = Control.new()
	_overlay.name = "PauseOverlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.1, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	var card := PanelContainer.new()
	_card = card
	card.custom_minimum_size = Vector2(620 if compact else 680, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = NAVY
	box.border_color = GOLD
	box.set_border_width_all(5)
	box.set_corner_radius_all(26)
	box.shadow_color = Color(GOLD, 0.35)
	box.shadow_size = 18
	box.content_margin_left = 24
	box.content_margin_right = 24
	box.content_margin_top = 14
	box.content_margin_bottom = 22
	card.add_theme_stylebox_override("panel", box)
	card.draw.connect(func() -> void:
		var inner := PackedVector2Array([Vector2(8, 8), Vector2(card.size.x - 8, 8), card.size - Vector2(8, 8), Vector2(8, card.size.y - 8)])
		var x := -card.size.y
		while x < card.size.x:
			var stripe := PackedVector2Array([Vector2(x, card.size.y), Vector2(x + 22, card.size.y), Vector2(x + 22 + card.size.y * 0.5, 0), Vector2(x + card.size.y * 0.5, 0)])
			for piece in Geometry2D.intersect_polygons(stripe, inner):
				Smooth.fill(card, piece, Color(1, 1, 1, 0.035))
			x += 54.0)
	center.add_child(card)
	_card_column = VBoxContainer.new()
	_card_column.add_theme_constant_override("separation", 16)
	card.add_child(_card_column)
	var ribbon_row := CenterContainer.new()
	_card_column.add_child(ribbon_row)
	var ribbon := PanelContainer.new()
	var ribbon_box := StyleBoxFlat.new()
	ribbon_box.bg_color = INK
	ribbon_box.border_color = GOLD
	ribbon_box.set_border_width_all(3)
	ribbon_box.set_corner_radius_all(10)
	ribbon_box.skew = Vector2(-0.22, 0)
	ribbon_box.content_margin_left = 34
	ribbon_box.content_margin_right = 34
	ribbon_box.content_margin_top = 2
	ribbon_box.content_margin_bottom = 4
	ribbon.add_theme_stylebox_override("panel", ribbon_box)
	_title = Label.new()
	CartoonStyle.style_label(_title, 28 if compact else 32, GOLD, 8)
	ribbon.add_child(_title)
	ribbon_row.add_child(ribbon)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	CartoonStyle.style_label(_status, 17, SOFT, 5)
	_card_column.add_child(_status)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 12)
	_card_column.add_child(_buttons)
	# The sound switch, under the buttons.
	var sound_row := HBoxContainer.new()
	sound_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sound_row.add_theme_constant_override("separation", 8)
	_card_column.add_child(sound_row)
	var sound := GameUI.sound_button(Vector2(56, 44))
	sound_row.add_child(sound)
	var sound_label := Label.new()
	CartoonStyle.style_label(sound_label, 15, SOFT, 4)
	sound_label.text = _sound_text()
	sound.pressed.connect(func() -> void: sound_label.text = _sound_text())
	sound_row.add_child(sound_label)
	# The FPS counter and the 60 FPS switch (for higher-end devices), side by side.
	var speed_row := HBoxContainer.new()
	speed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_row.add_theme_constant_override("separation", 10)
	_card_column.add_child(speed_row)
	_toggle_button(speed_row, "FpsToggle", func() -> String: return "FPS COUNTER: %s" % ("ON" if GameSettings.show_fps() else "OFF"), func() -> void:
		GameSettings.set_show_fps(not GameSettings.show_fps())
		var meter := get_node_or_null("/root/FpsMeter")
		if meter != null:
			meter.call("refresh"))
	# The frame rate: 30 -> 60 -> 120 (120 for fast devices and 120 Hz screens).
	fps_mode_button = Button.new()
	fps_mode_button.name = "FpsModeToggle"
	fps_mode_button.custom_minimum_size = Vector2(150, 44)
	fps_mode_button.pressed.connect(func() -> void:
		FrameRate.cycle()
		_refresh_fps_mode_button())
	speed_row.add_child(fps_mode_button)
	_refresh_fps_mode_button()
	# "?": lets the Tech Visitor drop in on matches against the CPU (not boss or Expert).
	visitor_button = Button.new()
	visitor_button.name = "VisitorToggle"
	visitor_button.text = "?"
	visitor_button.tooltip_text = "Surprise visitor"
	visitor_button.custom_minimum_size = Vector2(52, 44)
	visitor_button.pressed.connect(func() -> void:
		GameSettings.set_visitor_vs_cpu(not GameSettings.visitor_vs_cpu())
		_refresh_visitor_button())
	speed_row.add_child(visitor_button)
	_refresh_visitor_button()
	# Potato Mode: lighter graphics for lower-powered devices.
	potato_button = Button.new()
	potato_button.name = "PotatoToggle"
	potato_button.tooltip_text = "Potato Mode: lighter graphics for lower-powered devices"
	potato_button.custom_minimum_size = Vector2(60, 44)
	potato_button.draw.connect(func() -> void:
		Smooth.begin(potato_button)
		PotatoMode.draw_icon(potato_button, potato_button.size * 0.5, 0.95, GameSettings.potato())
		Smooth.end(potato_button))
	potato_button.pressed.connect(func() -> void:
		PotatoMode.toggle(get_tree())
		_refresh_potato_button())
	speed_row.add_child(potato_button)
	_refresh_potato_button()


func _refresh_fps_mode_button() -> void:
	var target := GameSettings.fps_target()
	fps_mode_button.text = "%d FPS" % target
	var lit := target > 30
	CartoonStyle.style_button(fps_mode_button, CharacterSelect.frame_rate_color(target) if lit else Color(0.18, 0.2, 0.3), Color(0.08, 0.1, 0.16), Color(0.08, 0.1, 0.16) if lit else Color(0.85, 0.88, 0.95), 15, 12)


func _refresh_potato_button() -> void:
	var on := GameSettings.potato()
	CartoonStyle.style_button(potato_button, Color(0.45, 0.95, 0.45) if on else Color(0.18, 0.2, 0.3), Color(0.08, 0.1, 0.16), Color(0.08, 0.1, 0.16), 15, 12)
	potato_button.queue_redraw()


## The "?" switch: shown only against the CPU (not boss or Expert), lit while it is on.
func _refresh_visitor_button() -> void:
	if visitor_button == null:
		return
	visitor_button.visible = arena != null and arena.has_method("visitor_switch_shown") and arena.call("visitor_switch_shown")
	var on := GameSettings.visitor_vs_cpu()
	CartoonStyle.style_button(visitor_button, GOLD if on else Color(0.18, 0.2, 0.3), Color(0.08, 0.1, 0.16), Color(0.08, 0.1, 0.16) if on else Color(0.85, 0.88, 0.95), 22, 12)


## A small on/off button: `text_for` gives its label, `flip` changes the setting.
func _toggle_button(row: Container, button_name: String, text_for: Callable, flip: Callable) -> void:
	var button := Button.new()
	button.name = button_name
	button.custom_minimum_size = Vector2(200, 44)
	row.add_child(button)
	var refresh := func() -> void:
		button.text = text_for.call()
		var on: bool = button.text.ends_with("ON")
		CartoonStyle.style_button(button, Color(0.45, 0.95, 0.45) if on else Color(0.18, 0.2, 0.3), Color(0.08, 0.1, 0.16), Color(0.08, 0.1, 0.16) if on else Color(0.85, 0.88, 0.95), 15, 12)
	refresh.call()
	button.pressed.connect(func() -> void:
		flip.call()
		refresh.call())


static func _sound_text() -> String:
	return ["SOUND OFF", "MUSIC OFF", "SOUND ON"][GameSettings.sound_level()]


func _say(text: String, color: Color = SOFT) -> void:
	_status.text = text
	_status.visible = text != ""
	_status.add_theme_color_override("font_color", color)


## Replaces the buttons: [[text, colour, text colour, action], ...].
func _set_buttons(specs: Array) -> void:
	for child in _buttons.get_children():
		child.queue_free()
	for spec in specs:
		_buttons.add_child(_button(spec[0], spec[1], spec[2], spec[3]))


## A chunky button that presses down into its thick ink edge.
func _button(text: String, bg: Color, font_color: Color, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150, 56)
	var normal := CartoonStyle.panel(bg, INK, 14, 3)
	normal.border_width_bottom = 7
	normal.shadow_size = 0
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	var pressed_box := normal.duplicate() as StyleBoxFlat
	pressed_box.border_width_bottom = 3
	pressed_box.border_width_top = 7
	pressed_box.bg_color = bg.darkened(0.08)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed_box)
	button.add_theme_stylebox_override("focus", hover)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, font_color)
	if font_color == Color.WHITE:
		button.add_theme_color_override("font_outline_color", INK)
		button.add_theme_constant_override("outline_size", 5)
	button.add_theme_font_size_override("font_size", 18 if compact else 20)
	button.pressed.connect(action)
	return button
