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


func _init(compact: bool = false) -> void:
	_compact = compact


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.1, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(860 if _compact else 940, 0)
	var box := CartoonStyle.panel(Color(0.13, 0.15, 0.24), GOLD, 24, 6)
	box.set_content_margin_all(16 if _compact else 22)
	card.add_theme_stylebox_override("panel", box)
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10 if _compact else 14)
	card.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "WHO'S PLAYING?"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CartoonStyle.style_label(title, 26 if _compact else 32, GOLD, 8)
	header.add_child(title)
	_close_button = Button.new()
	_close_button.text = "X"
	_close_button.custom_minimum_size = Vector2(48, 44)
	CartoonStyle.style_button(_close_button, Color(0.93, 0.3, 0.26), INK, Color.WHITE, 20, 12)
	_close_button.pressed.connect(close)
	header.add_child(_close_button)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10 if _compact else 12)
	column.add_child(_body)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(_status, 15, Color(0.7, 1.0, 0.75), 4)
	column.add_child(_status)
	show_players()


## The player list (and, for the signed-in player, backup and remove).
func show_players() -> void:
	_clear()
	_close_button.visible = Profiles.has_current()
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	_body.add_child(row)
	for player: Dictionary in Profiles.players():
		row.add_child(_player_tile(player))
	row.add_child(_new_tile())
	if Profiles.has_current():
		var actions := HBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		actions.add_theme_constant_override("separation", 10)
		_body.add_child(actions)
		if WebStorage.is_web():
			actions.add_child(_button("SAVE BACKUP", Color(0.24, 0.8, 0.42), Color.WHITE, save_backup))
			actions.add_child(_button("LOAD BACKUP", Color(0.22, 0.52, 1.0), Color.WHITE, load_backup))
		var remove := _button("REMOVE %s" % str(Profiles.current()["name"]).to_upper(), Color(0.35, 0.38, 0.5), Color.WHITE, Callable())
		remove.pressed.connect(_on_remove.bind(remove))
		actions.add_child(remove)
		_account_section()
		var hint := Label.new()
		hint.text = "Backups keep your trophies and stats safe if this browser forgets them (or to move to another device)."
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		CartoonStyle.style_label(hint, 13 if _compact else 14, Color(0.75, 0.79, 0.9))
		_body.add_child(hint)
	else:
		var hint := Label.new()
		hint.text = "Make a player so the game remembers your trophies and stats on this device."
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		CartoonStyle.style_label(hint, 15 if _compact else 16, Color(0.85, 0.88, 0.95))
		_body.add_child(hint)
		var restore := HBoxContainer.new()
		restore.alignment = BoxContainer.ALIGNMENT_CENTER
		restore.add_theme_constant_override("separation", 10)
		_body.add_child(restore)
		if _cloud_ready():
			# Have an online account? Sign in and everything comes back.
			restore.add_child(_button("SIGN IN ONLINE", Color(0.62, 0.4, 0.95), Color.WHITE, show_account_form.bind(false)))
		if WebStorage.is_web():
			# New device, or this browser forgot everything: bring a backup straight back.
			restore.add_child(_button("LOAD BACKUP", Color(0.22, 0.52, 1.0), Color.WHITE, load_backup))


## Online accounts (when the game has an online save set up, see CloudConfig).
func _cloud_ready() -> bool:
	var cloud := get_node_or_null("/root/Cloud")
	return cloud != null and cloud.is_configured()


func _cloud() -> Node:
	return get_node_or_null("/root/Cloud")


## The signed-in player's online account: linked (with SIGN OUT ONLINE) or not (with
## CREATE ACCOUNT / SIGN IN).
func _account_section() -> void:
	if not _cloud_ready():
		return
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_body.add_child(row)
	var account := str(Profiles.current().get("account", ""))
	if account != "":
		var linked := Label.new()
		linked.text = "ONLINE ACCOUNT: %s  -  saves automatically" % account
		linked.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		CartoonStyle.style_label(linked, 15 if _compact else 16, Color(0.75, 0.6, 1.0), 4)
		row.add_child(linked)
		row.add_child(_button("SIGN OUT ONLINE", Color(0.35, 0.38, 0.5), Color.WHITE, _sign_out_online))
	else:
		var label := Label.new()
		label.text = "SAVE ONLINE WITH A PASSWORD:"
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		CartoonStyle.style_label(label, 15 if _compact else 16, Color(0.85, 0.88, 0.95), 4)
		row.add_child(label)
		row.add_child(_button("CREATE ACCOUNT", Color(0.62, 0.4, 0.95), Color.WHITE, show_account_form.bind(true)))
		row.add_child(_button("SIGN IN", Color(0.45, 0.3, 0.75), Color.WHITE, show_account_form.bind(false)))


## The online account form: username and password (and the password again, to create).
func show_account_form(creating: bool) -> void:
	if NativeForm.wanted():
		_native_account_form(creating)
		return
	_clear()
	_account_creating = creating
	_close_button.visible = Profiles.has_current()
	var title := Label.new()
	title.text = "CREATE AN ONLINE ACCOUNT" if creating else "SIGN IN ONLINE"
	CartoonStyle.style_label(title, 20, Color(0.75, 0.6, 1.0), 5)
	_body.add_child(title)
	if creating:
		var note := Label.new()
		note.text = "Pick a username and a password you'll remember. Use them to sign in on any device."
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		CartoonStyle.style_label(note, 14, Color(0.8, 0.83, 0.92))
		_body.add_child(note)
	_username_edit = _field("Username (letters and numbers)", false)
	_password_edit = _field("Password (at least %d characters)" % 6, true)
	if creating:
		_confirm_edit = _field("Password again", true)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	_body.add_child(actions)
	actions.add_child(_button("< BACK", Color(1, 1, 1, 0.9), INK, show_players))
	actions.add_child(_button("CREATE ACCOUNT" if creating else "SIGN IN", GOLD, INK, submit_account))
	_username_edit.grab_focus.call_deferred()


func _field(placeholder: String, secret: bool) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.secret = secret
	edit.custom_minimum_size = Vector2(0, 48)
	edit.add_theme_font_size_override("font_size", 22)
	edit.add_theme_stylebox_override("normal", CartoonStyle.panel(Color.WHITE, INK, 12, 3))
	edit.add_theme_stylebox_override("focus", CartoonStyle.panel(Color.WHITE, GOLD, 12, 4))
	edit.add_theme_color_override("font_color", INK)
	# Hint text dark enough to read on the white box.
	edit.add_theme_color_override("font_placeholder_color", Color(0.38, 0.42, 0.5))
	edit.text_submitted.connect(func(_t: String) -> void: submit_account())
	_body.add_child(edit)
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
	_close_button.visible = Profiles.has_current()
	var label := Label.new()
	label.text = "YOUR NAME"
	CartoonStyle.style_label(label, 16, Color(0.85, 0.88, 0.95))
	_body.add_child(label)
	_name_edit = LineEdit.new()
	_name_edit.max_length = Profiles.NAME_LIMIT
	_name_edit.placeholder_text = "Type your name"
	_name_edit.custom_minimum_size = Vector2(0, 52)
	_name_edit.add_theme_font_size_override("font_size", 24)
	_name_edit.add_theme_stylebox_override("normal", CartoonStyle.panel(Color.WHITE, INK, 12, 3))
	_name_edit.add_theme_stylebox_override("focus", CartoonStyle.panel(Color.WHITE, GOLD, 12, 4))
	_name_edit.add_theme_color_override("font_color", INK)
	# Hint text dark enough to read on the white box.
	_name_edit.add_theme_color_override("font_placeholder_color", Color(0.38, 0.42, 0.5))
	_name_edit.text_submitted.connect(func(_t: String) -> void: create_player())
	_body.add_child(_name_edit)
	var pick := Label.new()
	pick.text = "PICK YOUR FACE"
	CartoonStyle.style_label(pick, 16, Color(0.85, 0.88, 0.95))
	_body.add_child(pick)
	var faces := HBoxContainer.new()
	faces.alignment = BoxContainer.ALIGNMENT_CENTER
	faces.add_theme_constant_override("separation", 12)
	_body.add_child(faces)
	_avatar_buttons.clear()
	for index in MatchSetup.STARTERS:
		var button := Button.new()
		button.custom_minimum_size = Vector2(88, 96) if _compact else Vector2(100, 110)
		button.pressed.connect(_pick_avatar.bind(index))
		var face := TextureRect.new()
		face.texture = MatchSetup.load_character(index).face_texture
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		face.offset_left = 10
		face.offset_top = 8
		face.offset_right = -10
		face.offset_bottom = -8
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(face)
		faces.add_child(button)
		_avatar_buttons.append(button)
	_pick_avatar(_avatar)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	_body.add_child(actions)
	actions.add_child(_button("< BACK", Color(1, 1, 1, 0.9), INK, show_players))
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
	if not Profiles.has_current():
		return
	queue_free()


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
		var on := i == index
		_avatar_buttons[i].add_theme_stylebox_override("normal", CartoonStyle.panel(GOLD if on else Color(0.22, 0.25, 0.36), Color.WHITE if on else INK, 16, 5 if on else 3))
		_avatar_buttons[i].add_theme_stylebox_override("hover", CartoonStyle.panel(GOLD.lightened(0.2) if on else Color(0.3, 0.33, 0.46), Color.WHITE, 16, 5))
		_avatar_buttons[i].add_theme_stylebox_override("pressed", CartoonStyle.panel(GOLD, Color.WHITE, 16, 5))


func _player_tile(player: Dictionary) -> Button:
	var signed_in: bool = player["id"] == Profiles.current_id()
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(190, 82) if _compact else Vector2(206, 90)
	tile.pressed.connect(sign_in_as.bind(player["id"]))
	var box := CartoonStyle.panel(Color(0.22, 0.25, 0.36), GOLD if signed_in else Color(0.32, 0.36, 0.5), 16, 4 if signed_in else 3)
	for state in ["normal", "focus"]:
		tile.add_theme_stylebox_override(state, box)
	tile.add_theme_stylebox_override("hover", CartoonStyle.panel(Color(0.28, 0.31, 0.44), Color.WHITE, 16, 4))
	tile.add_theme_stylebox_override("pressed", CartoonStyle.panel(Color(0.18, 0.2, 0.3), GOLD, 16, 4))
	var face := TextureRect.new()
	face.texture = MatchSetup.load_character(int(player.get("avatar", 0))).face_texture
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.position = Vector2(10, 8)
	face.size = Vector2(52, 66 if not _compact else 60)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(face)
	var name_label := Label.new()
	name_label.text = str(player["name"])
	name_label.position = Vector2(70, 14)
	name_label.size = Vector2(tile.custom_minimum_size.x - 78, 30)
	name_label.clip_text = true
	CartoonStyle.style_label(name_label, 19, Color.WHITE, 4)
	tile.add_child(name_label)
	var tag := Label.new()
	tag.text = "SIGNED IN" if signed_in else "TAP TO PLAY"
	tag.position = Vector2(70, 46)
	CartoonStyle.style_label(tag, 12, GOLD if signed_in else Color(0.7, 0.74, 0.85))
	tile.add_child(tag)
	return tile


func _new_tile() -> Button:
	var tile := Button.new()
	tile.text = "+  NEW PLAYER"
	tile.custom_minimum_size = Vector2(190, 82) if _compact else Vector2(206, 90)
	CartoonStyle.style_button(tile, GOLD, INK, INK, 18, 16)
	tile.pressed.connect(show_new_player)
	return tile


func _button(text: String, bg: Color, font_color: Color, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(170, 50)
	CartoonStyle.style_button(button, bg, INK, font_color, 17, 14)
	if action.is_valid():
		button.pressed.connect(action)
	return button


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
