class_name ProfilePanel
extends Control
## "WHO'S PLAYING?": the sign-in screen, over the select screen.
##
## Tap a player to sign in as them, or NEW PLAYER to make one (a name and a face). The
## signed-in player can save a backup file of their progress, load one back, or be
## removed. It opens by itself the first time (nobody signed in yet), and then cannot be
## closed until someone signs in.

signal changed

const INK := Color(0.08, 0.1, 0.16, 1)
const GOLD := Color(1.0, 0.82, 0.2)
const NAVY := Color(0.12, 0.14, 0.23)
const PURPLE := Color(0.6, 0.42, 0.95)
const BLUE := Color(0.24, 0.55, 1.0)
const GREEN := Color(0.26, 0.8, 0.44)
const SOFT := Color(0.82, 0.86, 0.95)

var _compact := false
var _body: VBoxContainer
var _status: Label
var _name_edit: LineEdit
var _avatar := 0
var _avatar_buttons: Array[Button] = []
var _remove_armed := false
var _username_edit: LineEdit
var _password_edit: LineEdit
var _confirm_edit: LineEdit
var _account_creating := false
var _close_button: Button
var _title: Label


func _init(compact: bool = false) -> void:
	_compact = compact


## The card (it eases in and out, see GameUI.pop_in), and whether it is closing.
var _card: Control
var _closing := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.1, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	# The card: striped navy with a glowing gold border, like the victory card.
	var card := PanelContainer.new()
	_card = card
	card.custom_minimum_size = Vector2(880 if _compact else 960, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = NAVY
	box.border_color = GOLD
	box.set_border_width_all(5)
	box.set_corner_radius_all(26)
	box.shadow_color = Color(GOLD, 0.35)
	box.shadow_size = 18
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 10 if _compact else 14
	box.content_margin_bottom = 16 if _compact else 20
	card.add_theme_stylebox_override("panel", box)
	card.draw.connect(_draw_card_stripes.bind(card))
	center.add_child(card)
	GameUI.pop_in(self, card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10 if _compact else 12)
	card.add_child(column)
	# Header: the title on a slanted ink ribbon in the middle, a round close button right.
	var header := HBoxContainer.new()
	column.add_child(header)
	var left_space := Control.new()
	left_space.custom_minimum_size = Vector2(48, 0)
	header.add_child(left_space)
	var ribbon_row := CenterContainer.new()
	ribbon_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(ribbon_row)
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
	_title.text = "WHO'S PLAYING?"
	CartoonStyle.style_label(_title, 26 if _compact else 30, GOLD, 8)
	ribbon.add_child(_title)
	ribbon_row.add_child(ribbon)
	_close_button = Button.new()
	_close_button.custom_minimum_size = Vector2(48, 48)
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close_button.tooltip_text = "Close"
	for state in ["normal", "hover", "pressed", "focus"]:
		_close_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_close_button.draw.connect(func() -> void:
		var c := _close_button.size * 0.5
		var hover := _close_button.is_hovered()
		_close_button.draw_circle(c + Vector2(0, 3), 21.0, Color(0, 0, 0, 0.3), true, -1, true)
		_close_button.draw_circle(c, 21.0, INK, true, -1, true)
		_close_button.draw_circle(c, 17.5, Color(0.95, 0.36, 0.3) if hover else Color(0.9, 0.27, 0.24), true, -1, true)
		_close_button.draw_line(c + Vector2(-7, -7), c + Vector2(7, 7), Color.WHITE, 4.0, true)
		_close_button.draw_line(c + Vector2(7, -7), c + Vector2(-7, 7), Color.WHITE, 4.0, true))
	_close_button.mouse_entered.connect(_close_button.queue_redraw)
	_close_button.mouse_exited.connect(_close_button.queue_redraw)
	_close_button.pressed.connect(close)
	header.add_child(_close_button)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10 if _compact else 12)
	column.add_child(_body)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	CartoonStyle.style_label(_status, 16, Color(0.7, 1.0, 0.75), 5)
	column.add_child(_status)
	show_players()


## The player list (and, for the signed-in player, backup and remove).
func show_players() -> void:
	_clear()
	_set_title("WHO'S PLAYING?")
	_close_button.visible = Profiles.has_current()
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 12)
	_body.add_child(row)
	for player: Dictionary in Profiles.players():
		var tile := ProfileTile.new(player, player["id"] == Profiles.current_id(), _compact)
		tile.pressed.connect(sign_in_as.bind(player["id"]))
		row.add_child(tile)
	var add := ProfileTile.new({}, false, _compact)
	add.pressed.connect(show_new_player)
	row.add_child(add)
	if Profiles.has_current():
		# Two boxes side by side: keeping progress safe, and the online account.
		var boxes := HBoxContainer.new()
		boxes.add_theme_constant_override("separation", 12)
		_body.add_child(boxes)
		if WebStorage.is_web():
			var backup := _section("BACKUP FILE", BLUE, boxes)
			backup.add_child(_hint("Keeps your trophies and stats safe, or moves them to another device."))
			var backup_row := _button_row(backup)
			backup_row.add_child(_button("SAVE", GREEN, Color.WHITE, save_backup))
			backup_row.add_child(_button("LOAD", BLUE, Color.WHITE, load_backup))
		_account_section(boxes)
		var bottom := HBoxContainer.new()
		bottom.alignment = BoxContainer.ALIGNMENT_END
		_body.add_child(bottom)
		var remove := _button("REMOVE %s" % str(Profiles.current()["name"]).to_upper(), Color(0.3, 0.33, 0.45), SOFT, Callable(), true)
		remove.pressed.connect(_on_remove.bind(remove))
		bottom.add_child(remove)
	else:
		_body.add_child(_hint("Make a player so the game remembers your trophies and stats on this device.", 16))
		var restore := _button_row(_body)
		if _cloud_ready():
			# Have an online account? Sign in and everything comes back.
			restore.add_child(_button("SIGN IN ONLINE", PURPLE, Color.WHITE, show_account_form.bind(false)))
		if WebStorage.is_web():
			# New device, or this browser forgot everything: bring a backup straight back.
			restore.add_child(_button("LOAD BACKUP", BLUE, Color.WHITE, load_backup))


## Online accounts (when the game has an online save set up, see CloudConfig).
func _cloud_ready() -> bool:
	var cloud := get_node_or_null("/root/Cloud")
	return cloud != null and cloud.is_configured()


func _cloud() -> Node:
	return get_node_or_null("/root/Cloud")


## The signed-in player's online account: linked (with SIGN OUT ONLINE) or not (with
## CREATE ACCOUNT / SIGN IN).
func _account_section(parent: Control) -> void:
	if not _cloud_ready():
		return
	var box := _section("ONLINE ACCOUNT", PURPLE, parent)
	var account := str(Profiles.current().get("account", ""))
	if account != "":
		var linked := Label.new()
		linked.text = "%s  -  saves by itself" % account
		linked.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		CartoonStyle.style_label(linked, 18 if _compact else 20, Color.WHITE, 5)
		box.add_child(linked)
		_button_row(box).add_child(_button("SIGN OUT ONLINE", Color(0.3, 0.33, 0.45), SOFT, _sign_out_online))
	else:
		box.add_child(_hint("Save online with a password and sign in on any device."))
		var row := _button_row(box)
		row.add_child(_button("CREATE ACCOUNT", PURPLE, Color.WHITE, show_account_form.bind(true)))
		row.add_child(_button("SIGN IN", PURPLE.darkened(0.25), Color.WHITE, show_account_form.bind(false)))


## The online account form: username and password (and the password again, to create).
func show_account_form(creating: bool) -> void:
	if NativeForm.wanted():
		_native_account_form(creating)
		return
	_clear()
	_account_creating = creating
	_set_title("CREATE ACCOUNT" if creating else "SIGN IN ONLINE")
	_close_button.visible = Profiles.has_current()
	var box := _section("YOUR ONLINE ACCOUNT", PURPLE, _body)
	if creating:
		box.add_child(_hint("Pick a username and a password you'll remember. Use them to sign in on any device."))
	_username_edit = _field("Username (letters and numbers)", false, box)
	_password_edit = _field("Password (at least %d characters)" % 6, true, box)
	if creating:
		_confirm_edit = _field("Password again", true, box)
	var actions := _button_row(_body)
	actions.add_child(_button("< BACK", Color(0.92, 0.93, 0.97), INK, show_players))
	actions.add_child(_button("CREATE ACCOUNT" if creating else "SIGN IN", GOLD, INK, submit_account))
	_username_edit.grab_focus.call_deferred()


func _field(placeholder: String, secret: bool, parent: Control) -> LineEdit:
	var edit := _text_box(placeholder)
	edit.secret = secret
	edit.text_submitted.connect(func(_t: String) -> void: submit_account())
	parent.add_child(edit)
	return edit


## A white text box with a thick ink edge (gold while typing), like the lobby's tiles.
func _text_box(placeholder: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(0, 52)
	edit.add_theme_font_size_override("font_size", 22)
	var normal := CartoonStyle.panel(Color.WHITE, INK, 12, 3)
	normal.border_width_bottom = 6
	normal.shadow_size = 0
	normal.content_margin_left = 16
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = GOLD
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_stylebox_override("read_only", normal)
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("font_uneditable_color", INK)
	# Hint text dark enough to read on the white box.
	edit.add_theme_color_override("font_placeholder_color", Color(0.38, 0.42, 0.5))
	return edit


## Sends the account form to the online save.
func submit_account() -> void:
	if _username_edit == null:
		return
	send_account(_username_edit.text, _password_edit.text, _confirm_edit.text if _confirm_edit != null else _password_edit.text)


## Sends a username and password (and the password again, when creating).
func send_account(username: String, password: String, confirm: String) -> void:
	var cloud := _cloud()
	if cloud == null:
		return
	if _account_creating and confirm != password:
		_say("The two passwords don't match.", Color(1.0, 0.65, 0.55))
		return
	_say("Talking to the online save...", Color(0.85, 0.88, 0.95))
	if not cloud.finished.is_connected(_on_cloud_finished):
		cloud.finished.connect(_on_cloud_finished, CONNECT_ONE_SHOT)
	if _account_creating:
		cloud.create_account(username, password)
	else:
		cloud.sign_in(username, password)


## Phones: the account form in the browser's own text boxes (NativeForm), with the
## player list showing behind it.
func _native_account_form(creating: bool) -> void:
	_account_creating = creating
	show_players()
	var fields := [
		{"id": "username", "label": "Username (letters and numbers)", "type": "text", "max": 16},
		{"id": "password", "label": "Password (at least 6 characters)", "type": "password", "max": 64},
	]
	if creating:
		fields.append({"id": "confirm", "label": "Password again", "type": "password", "max": 64})
	NativeForm.show(
		"CREATE AN ONLINE ACCOUNT" if creating else "SIGN IN ONLINE",
		"Pick a username and a password you'll remember." if creating else "",
		fields,
		"CREATE ACCOUNT" if creating else "SIGN IN",
		func(values: Variant) -> void:
			if values is Dictionary and is_inside_tree():
				send_account(str(values.get("username", "")), str(values.get("password", "")), str(values.get("confirm", values.get("password", "")))))


func _on_cloud_finished(ok: bool, message: String) -> void:
	if not is_inside_tree():
		return
	if ok:
		changed.emit()
		show_players()
	_say(message, Color(0.7, 1.0, 0.75) if ok else Color(1.0, 0.65, 0.55))


func _sign_out_online() -> void:
	var cloud := _cloud()
	if cloud != null:
		cloud.finished.connect(_on_cloud_finished, CONNECT_ONE_SHOT)
		cloud.sign_out()


## The new-player form: a name and a face.
func show_new_player() -> void:
	_clear()
	_set_title("NEW PLAYER")
	_close_button.visible = Profiles.has_current()
	var name_box := _section("YOUR NAME", GOLD, _body)
	_name_edit = _text_box("Type your name")
	_name_edit.max_length = Profiles.NAME_LIMIT
	_name_edit.text_submitted.connect(func(_t: String) -> void: create_player())
	name_box.add_child(_name_edit)
	var face_box := _section("PICK YOUR FACE", GOLD, _body)
	var faces := HBoxContainer.new()
	faces.alignment = BoxContainer.ALIGNMENT_CENTER
	faces.add_theme_constant_override("separation", 14)
	face_box.add_child(faces)
	_avatar_buttons.clear()
	for index in MatchSetup.STARTERS:
		var button := FaceButton.new(MatchSetup.load_character(index), _compact)
		button.pressed.connect(_pick_avatar.bind(index))
		faces.add_child(button)
		_avatar_buttons.append(button)
	_pick_avatar(_avatar)
	var actions := _button_row(_body)
	actions.add_child(_button("< BACK", Color(0.92, 0.93, 0.97), INK, show_players))
	actions.add_child(_button("LET'S GO!", GOLD, INK, create_player))
	if NativeForm.wanted():
		# Phones: tapping the name box opens the browser's own text box.
		_name_edit.editable = false
		_name_edit.placeholder_text = "Tap to type your name"
		_name_edit.gui_input.connect(func(event: InputEvent) -> void:
			if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.is_pressed():
				_ask_name_natively())
		_ask_name_natively.call_deferred()
	else:
		_name_edit.grab_focus.call_deferred()


func _ask_name_natively() -> void:
	var current := _name_edit.text if _name_edit != null else ""
	NativeForm.show("YOUR NAME", "", [{"id": "name", "label": "Type your name", "type": "text", "max": Profiles.NAME_LIMIT, "value": current}], "OK", func(values: Variant) -> void:
		if values is Dictionary and _name_edit != null and is_instance_valid(_name_edit):
			_name_edit.text = Profiles.clean_name(str(values.get("name", ""))) if str(values.get("name", "")).strip_edges() != "" else "")


## Makes the player from the form, signs them in and closes.
func create_player(player_name: String = "") -> void:
	if player_name == "" and _name_edit != null:
		player_name = _name_edit.text
	if player_name.strip_edges() == "":
		_say("Type a name first!", Color(1.0, 0.65, 0.55))
		return
	Profiles.create(player_name, _avatar)
	changed.emit()
	close()


func sign_in_as(id: String) -> void:
	Profiles.sign_in(id)
	changed.emit()
	close()


func save_backup() -> void:
	var player_name := str(Profiles.current().get("name", "player"))
	WebStorage.download_text(Profiles.export_backup(), "beanie-masters-%s.json" % player_name.to_lower().replace(" ", "-"))
	_say("Backup saved! Keep the file somewhere safe.", Color(0.7, 1.0, 0.75))


func load_backup() -> void:
	WebStorage.pick_text_file(restore_backup)


## Restores backup text (from a file). True if it worked.
func restore_backup(text: String) -> bool:
	var player_name := Profiles.import_backup(text)
	if player_name == "":
		_say("That file is not a Beanie Masters backup.", Color(1.0, 0.65, 0.55))
		return false
	changed.emit()
	show_players()
	_say("Welcome back, %s! Your progress is restored." % player_name, Color(0.7, 1.0, 0.75))
	return true


func close() -> void:
	if not Profiles.has_current() or _closing:
		return
	_closing = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _card == null or not is_inside_tree():
		queue_free()
		return
	GameUI.pop_out(self, _card, queue_free)


## Closing (fading out): not the panel to reuse for a new "Who's playing?".
func is_closing() -> bool:
	return _closing


func _on_remove(button: Button) -> void:
	if not _remove_armed:
		_remove_armed = true
		button.text = "TAP AGAIN TO REMOVE"
		return
	_remove_armed = false
	Profiles.remove(Profiles.current_id())
	changed.emit()
	show_players()


func _pick_avatar(index: int) -> void:
	_avatar = index
	for i in _avatar_buttons.size():
		(_avatar_buttons[i] as FaceButton).set_chosen(i == index)


## A chunky button that presses down into its thick ink edge (like the lobby keypad).
func _button(text: String, bg: Color, font_color: Color, action: Callable, small: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(120 if small else 150, 42 if small else 52)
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
	button.add_theme_font_size_override("font_size", 14 if small else 18)
	if action.is_valid():
		button.pressed.connect(action)
	return button


func _button_row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	return row


## A tinted box with a small heading tab, holding a group of things. Returns its column.
func _section(heading: String, color: Color, parent: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := StyleBoxFlat.new()
	box.bg_color = Color(color.darkened(0.55), 0.55)
	box.border_color = Color(color, 0.85)
	box.set_border_width_all(3)
	box.set_corner_radius_all(16)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 8
	box.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", box)
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var tab := Label.new()
	tab.text = heading
	CartoonStyle.style_label(tab, 15 if _compact else 16, color.lightened(0.25), 5)
	column.add_child(tab)
	return column


func _hint(text: String, font_size: int = 14) -> Label:
	var hint := Label.new()
	hint.text = text
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	CartoonStyle.style_label(hint, font_size - (1 if _compact else 0), SOFT, 4)
	return hint


func _set_title(text: String) -> void:
	if _title != null:
		_title.text = text


## Faint diagonal stripes across the card, like the menus' panels.
func _draw_card_stripes(card: Control) -> void:
	var inner := PackedVector2Array([Vector2(8, 8), Vector2(card.size.x - 8, 8), Vector2(card.size.x - 8, card.size.y - 8), Vector2(8, card.size.y - 8)])
	var x := -card.size.y
	while x < card.size.x:
		var stripe := PackedVector2Array([
			Vector2(x, card.size.y), Vector2(x + 22.0, card.size.y),
			Vector2(x + 22.0 + card.size.y * 0.5, 0), Vector2(x + card.size.y * 0.5, 0),
		])
		for piece in Geometry2D.intersect_polygons(stripe, inner):
			Smooth.fill(card, piece, Color(1, 1, 1, 0.035))
		x += 54.0


func _clear() -> void:
	for child in _body.get_children():
		child.queue_free()
	_remove_armed = false
	_name_edit = null
	_username_edit = null
	_password_edit = null
	_confirm_edit = null
	_avatar_buttons.clear()
	_status.text = ""


func _say(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and Profiles.has_current():
		close()
		get_viewport().set_input_as_handled()


## A player's card, like the roster's: their face on a striped panel in their fighter's
## colour, their name on an ink ribbon, a gold border and check badge when signed in.
## With no player it is the NEW PLAYER card: a big gold plus on a dashed outline.
class ProfileTile:
	extends Button

	const RADIUS := 16
	const LIFT := 6.0
	var player: Dictionary
	var signed_in := false
	var compact := false
	var _face: Texture2D
	var _accent := Color(1.0, 0.82, 0.2)
	var _lift := 0.0
	var _time := 0.0

	func _init(for_player: Dictionary, is_signed_in: bool, small: bool) -> void:
		player = for_player
		signed_in = is_signed_in
		compact = small
		custom_minimum_size = Vector2(132, 140) if small else Vector2(150, 160)
		focus_mode = Control.FOCUS_ALL
		for style in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(style, StyleBoxEmpty.new())
		if not player.is_empty():
			var data := MatchSetup.load_character(int(player.get("avatar", 0)))
			_face = data.face_texture
			_accent = data.accent_color

	func _process(delta: float) -> void:
		_time += delta
		_lift = move_toward(_lift, LIFT if is_hovered() or has_focus() else 0.0, delta * 50.0)
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(0, LIFT - _lift, size.x, size.y - LIFT)
		var font := get_theme_default_font()
		var ink := Color(0.08, 0.1, 0.16)
		var gold := Color(1.0, 0.82, 0.2)
		var shadow := StyleBoxFlat.new()
		shadow.bg_color = Color(0, 0, 0, 0.3)
		shadow.set_corner_radius_all(RADIUS)
		draw_style_box(shadow, Rect2(rect.position + Vector2(0, 6 + _lift * 0.5), rect.size))
		if player.is_empty():
			_draw_new(rect, font, ink, gold)
			return
		var back := StyleBoxFlat.new()
		back.bg_color = _accent.darkened(0.35)
		back.set_corner_radius_all(RADIUS)
		draw_style_box(back, rect)
		var inner := _rounded_rect(rect, RADIUS)
		var x := -size.y
		while x < size.x:
			var stripe := PackedVector2Array([Vector2(x, rect.end.y), Vector2(x + 12, rect.end.y), Vector2(x + 12 + rect.size.y, rect.position.y), Vector2(x + rect.size.y, rect.position.y)])
			for piece in Geometry2D.intersect_polygons(stripe, inner):
				Smooth.fill(self, piece, Color(_accent.lightened(0.2), 0.28))
			x += 26.0
		var ribbon_h := 30.0 if compact else 34.0
		var face_center := Vector2(rect.get_center().x, rect.position.y + (rect.size.y - ribbon_h) * 0.5 + 2)
		var face_size := Vector2(62, 78) if compact else Vector2(70, 88)
		draw_circle(face_center, face_size.x * 0.75, Color(_accent.lightened(0.5), 0.22))
		if _face != null:
			draw_texture_rect(_face, Rect2(face_center - face_size * 0.5, face_size), false)
		var ring := PackedVector2Array()
		for i in 33:
			var a := TAU * i / 32.0
			ring.append(face_center + Vector2(cos(a) * face_size.x * 0.5, sin(a) * face_size.y * 0.5))
		draw_polyline(ring, ink, 3.0, true)
		var ribbon := Rect2(rect.position.x, rect.end.y - ribbon_h, rect.size.x, ribbon_h)
		var ribbon_box := StyleBoxFlat.new()
		ribbon_box.bg_color = Color(ink, 0.9)
		ribbon_box.corner_radius_bottom_left = RADIUS
		ribbon_box.corner_radius_bottom_right = RADIUS
		draw_style_box(ribbon_box, ribbon)
		draw_rect(Rect2(ribbon.position, Vector2(ribbon.size.x, 3)), _accent)
		var text := str(player.get("name", "")).to_upper()
		var font_size := 16 if compact else 18
		while font_size > 10 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > ribbon.size.x - 12:
			font_size -= 1
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, Vector2(ribbon.get_center().x - width * 0.5, ribbon.get_center().y + font_size * 0.36 + 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
		var border := StyleBoxFlat.new()
		border.draw_center = false
		border.set_corner_radius_all(RADIUS)
		if signed_in:
			border.border_color = gold.lightened(0.2 * (0.5 + 0.5 * sin(_time * 4.0)))
			border.set_border_width_all(6)
		else:
			border.border_color = Color.WHITE if is_hovered() or has_focus() else ink
			border.set_border_width_all(4)
		draw_style_box(border, rect)
		if signed_in:
			# A gold check badge in the corner.
			var c := rect.position + Vector2(rect.size.x - 20, 20)
			draw_circle(c, 16.0, ink, true, -1, true)
			draw_circle(c, 13.0, gold, true, -1, true)
			draw_polyline(PackedVector2Array([c + Vector2(-6, 0), c + Vector2(-2, 5), c + Vector2(7, -5)]), ink, 3.5, true)
		elif is_hovered() or has_focus():
			var tag := "PLAY"
			var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var chip := Rect2(rect.position + Vector2(rect.size.x - tw - 22, 8), Vector2(tw + 14, 22))
			var chip_box := StyleBoxFlat.new()
			chip_box.bg_color = gold
			chip_box.border_color = ink
			chip_box.set_border_width_all(2)
			chip_box.set_corner_radius_all(8)
			draw_style_box(chip_box, chip)
			draw_string(font, chip.position + Vector2(7, 16), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)

	## A rounded rectangle's outline, so the stripes stay inside the rounded corners.
	static func _rounded_rect(rect: Rect2, radius: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		var corners := [
			[rect.position + Vector2(radius, radius), PI],
			[Vector2(rect.end.x - radius, rect.position.y + radius), PI * 1.5],
			[rect.end - Vector2(radius, radius), 0.0],
			[Vector2(rect.position.x + radius, rect.end.y - radius), PI * 0.5],
		]
		for corner in corners:
			for i in 7:
				points.append(corner[0] + Vector2.from_angle(corner[1] + PI * 0.5 * i / 6.0) * radius)
		return points

	func _draw_new(rect: Rect2, font: Font, ink: Color, gold: Color) -> void:
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.17, 0.19, 0.3) if not is_hovered() else Color(0.21, 0.24, 0.37)
		back.set_corner_radius_all(RADIUS)
		draw_style_box(back, rect)
		# Dashed gold outline.
		var inset := rect.grow(-5)
		var corners := [inset.position, Vector2(inset.end.x, inset.position.y), inset.end, Vector2(inset.position.x, inset.end.y)]
		for i in 4:
			var a: Vector2 = corners[i]
			var b: Vector2 = corners[(i + 1) % 4]
			var length := a.distance_to(b)
			var t := 10.0
			while t < length - 10.0:
				draw_line(a.lerp(b, t / length), a.lerp(b, minf(t + 10.0, length - 10.0) / length), Color(gold, 0.85), 3.0, true)
				t += 18.0
		var c := Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.42)
		var pulse := 1.0 + 0.05 * sin(_time * 3.0)
		draw_circle(c, 30.0 * pulse, ink, true, -1, true)
		draw_circle(c, 26.0 * pulse, gold, true, -1, true)
		draw_line(c + Vector2(-12, 0), c + Vector2(12, 0), ink, 6.0, true)
		draw_line(c + Vector2(0, -12), c + Vector2(0, 12), ink, 6.0, true)
		var text := "NEW PLAYER"
		var font_size := 15 if compact else 17
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var at := Vector2(rect.get_center().x - width * 0.5, rect.end.y - 18)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, ink)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, gold)


## A round face to pick for a new player: the fighter's photo in a ring, gold and bigger
## when chosen.
class FaceButton:
	extends Button

	var data: CharacterData
	var compact := false
	var chosen := false

	func _init(character: CharacterData, small: bool) -> void:
		data = character
		compact = small
		custom_minimum_size = Vector2(92, 100) if small else Vector2(104, 112)
		focus_mode = Control.FOCUS_ALL
		for style in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(style, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func set_chosen(value: bool) -> void:
		chosen = value
		queue_redraw()

	func _draw() -> void:
		var ink := Color(0.08, 0.1, 0.16)
		var gold := Color(1.0, 0.82, 0.2)
		var c := size * 0.5
		var r := minf(size.x, size.y) * (0.47 if chosen else 0.42)
		draw_circle(c + Vector2(0, 4), r, Color(0, 0, 0, 0.3), true, -1, true)
		draw_circle(c, r, ink, true, -1, true)
		draw_circle(c, r - 4.0, gold if chosen else (data.accent_color.darkened(0.2) if is_hovered() else data.accent_color.darkened(0.4)), true, -1, true)
		if data.face_texture != null:
			var face := Vector2(r * 1.25, r * 1.56)
			draw_texture_rect(data.face_texture, Rect2(c - face * 0.5, face), false)
		if chosen:
			var b := c + Vector2(r * 0.72, r * 0.72)
			draw_circle(b, 12.0, ink, true, -1, true)
			draw_circle(b, 9.5, gold, true, -1, true)
			draw_polyline(PackedVector2Array([b + Vector2(-4.5, 0), b + Vector2(-1.5, 3.5), b + Vector2(5, -3.5)]), ink, 2.6, true)

