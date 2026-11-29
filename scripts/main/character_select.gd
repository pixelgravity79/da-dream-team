class_name CharacterSelect
extends Control
## Four-fighter select. Player 1 and Player 2 each take a roster fighter
## (human or CPU), then the arena starts with that pairing.
##
## Online (two devices, NetSession connected) each device picks only its own slot: the
## host is Player 1, the guest Player 2. Picks are mirrored with "pick" messages and the
## host starts the match with a "start" message carrying the shared seeds.

const CARD_SCENE := preload("res://scenes/ui/fighter_card.tscn")
const INK := Color(0.1, 0.12, 0.16, 1)
const P1_COLOR := Color(0.95, 0.42, 0.16, 1)
const P2_COLOR := Color(0.22, 0.48, 0.95, 1)

var player_one_index: int = 0
var player_two_index: int = 1
var player_one_is_ai: bool = false
var player_two_is_ai: bool = true

var _active_slot: int = 0
var _characters: Array[CharacterData] = []
var _cards: Array[FighterCard] = []
var _p1_name: Label
var _p2_name: Label
var _p1_detail: Label
var _p2_detail: Label
var _p1_button: Button
var _p2_button: Button
var _p1_human: Button
var _p1_cpu: Button
var _p2_human: Button
var _p2_cpu: Button
var _fight_button: Button
var _frame: AspectRatioContainer
var _slot_panels: Array[PanelContainer] = []
var _fullscreen_button: Button
var _home_screen_tip: Label
## Phone layout (DeviceProfile.compact_ui), sized for a 960x540 logical viewport.
var _compact := false
var _online := false
var _local_slot := -1
var _two_devices_button: Button
var _blood_button: Button


func _ready() -> void:
	player_one_index = clampi(MatchSetup.player_one_index, 0, MatchSetup.ROSTER.size() - 1)
	player_two_index = clampi(MatchSetup.player_two_index, 0, MatchSetup.ROSTER.size() - 1)
	player_one_is_ai = MatchSetup.player_one_is_ai
	player_two_is_ai = MatchSetup.player_two_is_ai
	if player_one_index == player_two_index:
		player_two_index = (player_one_index + 1) % MatchSetup.ROSTER.size()
	_compact = DeviceProfile.compact_ui()
	_online = MatchSetup.online and Net.session().is_connected_to_peer()
	MatchSetup.online = _online
	if _online:
		_local_slot = Net.session().local_slot()
		_active_slot = _local_slot
		player_one_is_ai = false
		player_two_is_ai = false
		Net.session().peer_disconnected.connect(_on_peer_left)
	for path in MatchSetup.ROSTER:
		var data := load(path) as CharacterData
		if data != null:
			_characters.append(data)
	_build()
	_refresh()
	if _online:
		_send_pick()


func assign_roster_index(index: int) -> void:
	if index < 0 or index >= _characters.size():
		return
	if _online:
		# Your own slot only, and not the fighter the other player already has.
		if index == (player_two_index if _local_slot == 0 else player_one_index):
			return
		if _local_slot == 0:
			player_one_index = index
		else:
			player_two_index = index
		_send_pick()
		_refresh()
		return
	var picks: Array[int] = [player_one_index, player_two_index]
	var other: int = 1 - _active_slot
	if picks[other] == index:
		picks[other] = picks[_active_slot]
	picks[_active_slot] = index
	player_one_index = picks[0]
	player_two_index = picks[1]
	_active_slot = other
	_refresh()


func set_active_slot(slot: int) -> void:
	if _online:
		return
	_active_slot = clampi(slot, 0, 1)
	_refresh()


func set_player_ai(slot: int, ai: bool) -> void:
	if _online:
		return
	if slot == 0:
		player_one_is_ai = ai
	else:
		player_two_is_ai = ai
	_refresh()


func commit_selection() -> void:
	if player_one_index == player_two_index:
		player_two_index = (player_one_index + 1) % MatchSetup.ROSTER.size()
	MatchSetup.player_one_index = player_one_index
	MatchSetup.player_two_index = player_two_index
	MatchSetup.player_one_is_ai = player_one_is_ai
	MatchSetup.player_two_is_ai = player_two_is_ai
	MatchSetup.apply_on_start = true


func _draw() -> void:
	CartoonStyle.draw_backdrop(self, size)


func _process(_delta: float) -> void:
	# Entering or leaving full screen (e.g. the back gesture) shows or hides the button.
	if _fullscreen_button != null:
		_fullscreen_button.visible = DeviceProfile.can_offer_fullscreen()
	if _online:
		_read_network()


# --- Online (two devices) -----------------------------------------------------------

func is_online() -> bool:
	return _online


func _send_pick() -> void:
	Net.session().send({"t": "pick", "slot": _local_slot, "index": player_one_index if _local_slot == 0 else player_two_index})


## Takes this screen's messages in order. Anything else is left over from a finished
## duel and dropped; "start" ends reading so the duel's messages wait for the arena.
func _read_network() -> void:
	while Net.session().has_message():
		var msg: Dictionary = Net.session().take_message()
		match str(msg.get("t", "")):
			"pick":
				var slot := int(msg.get("slot", -1))
				var index := clampi(int(msg.get("index", 0)), 0, _characters.size() - 1)
				if slot == 1 - _local_slot:
					if slot == 0:
						player_one_index = index
					else:
						player_two_index = index
					_refresh()
			"start":
				_begin_online_match(msg)
				return


func _begin_online_match(msg: Dictionary) -> void:
	MatchSetup.player_one_index = int(msg["p1"])
	MatchSetup.player_two_index = int(msg["p2"])
	MatchSetup.player_one_is_ai = false
	MatchSetup.player_two_is_ai = false
	MatchSetup.online = true
	MatchSetup.terrain_seed = int(msg["terrain"])
	MatchSetup.rng_seed = int(msg["rng"])
	MatchSetup.apply_on_start = true
	_online = false
	get_tree().change_scene_to_file(MatchSetup.ARENA_SCENE)


func _on_two_devices_pressed() -> void:
	if _online:
		Net.session().leave()
		MatchSetup.online = false
		get_tree().reload_current_scene()
	else:
		get_tree().change_scene_to_file(MatchSetup.LOBBY_SCENE)


func _on_peer_left() -> void:
	_online = false
	MatchSetup.online = false
	var notice := NoticeOverlay.show_notice(self, "The other player left the game.", "OK")
	notice.confirmed.connect(get_tree().reload_current_scene)


func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.offset_left = 20 if _compact else 28
	margin.offset_top = 8 if _compact else 18
	margin.offset_right = -margin.offset_left
	margin.offset_bottom = -10 if _compact else -18
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	# Keeps the layout landscape-shaped: on an upright screen ("Play anyway") it sits
	# centred instead of stretching the cards down the whole screen.
	_frame = AspectRatioContainer.new()
	_frame.stretch_mode = AspectRatioContainer.STRETCH_FIT
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_frame)
	_update_frame_ratio()
	get_viewport().size_changed.connect(_update_frame_ratio)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6 if _compact else 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(column)

	var title := Label.new()
	title.text = "ARC CLASH"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(title, 34 if _compact else 46, Color.WHITE, 8 if _compact else 10)
	column.add_child(title)

	if not _compact:
		var subtitle := Label.new()
		subtitle.text = "Pick two fighters. %s once the duel starts." % ("Drag your finger to aim" if DeviceProfile.touch else "Click and drag to aim")
		if _online:
			subtitle.text = "Playing on two devices: pick your fighter, then the host starts the duel."
		subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		CartoonStyle.style_label(subtitle, 16, INK, 4)
		column.add_child(subtitle)

	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 16)
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(slots)
	slots.add_child(_make_slot(0))
	slots.add_child(_make_slot(1))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(row)
	for index in _characters.size():
		var card := CARD_SCENE.instantiate() as FighterCard
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(150, 190) if _compact else Vector2(180, 300)
		row.add_child(card)
		card.set_compact(_compact)
		card.setup(index, _characters[index])
		card.chosen.connect(assign_roster_index)
		_cards.append(card)

	_fight_button = Button.new()
	_fight_button.text = "FIGHT!"
	_fight_button.custom_minimum_size = Vector2(0, 48 if _compact else 58)
	CartoonStyle.style_button(_fight_button, Color(0.93, 0.28, 0.24), INK, Color.WHITE, 26 if _compact else 28, 18)
	_fight_button.pressed.connect(_on_fight_pressed)
	_fight_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_two_devices_button = Button.new()
	_two_devices_button.text = "LEAVE" if _online else "TWO DEVICES"
	_two_devices_button.custom_minimum_size = Vector2(190 if _compact else 240, 0)
	CartoonStyle.style_button(_two_devices_button, Color(0.22, 0.48, 0.95), INK, Color.WHITE, 18 if _compact else 20, 18)
	_two_devices_button.pressed.connect(_on_two_devices_pressed)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_two_devices_button)
	bottom.add_child(_fight_button)
	column.add_child(bottom)
	_build_device_corner()
	_build_settings_corner()


## Top-left: the blood switch, saved on this device (GameSettings).
func _build_settings_corner() -> void:
	_blood_button = Button.new()
	_blood_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_blood_button.offset_left = 10.0
	_blood_button.offset_right = 160.0
	_blood_button.offset_top = 6.0
	_blood_button.offset_bottom = 46.0
	_blood_button.pressed.connect(toggle_blood)
	add_child(_blood_button)
	_refresh_blood_button()


func toggle_blood() -> void:
	GameSettings.set_blood(not GameSettings.blood_enabled())
	_refresh_blood_button()


func _refresh_blood_button() -> void:
	var on := GameSettings.blood_enabled()
	_blood_button.text = "BLOOD: ON" if on else "BLOOD: OFF"
	CartoonStyle.style_button(_blood_button, Color(0.78, 0.1, 0.12) if on else Color(0.9, 0.92, 0.96), INK, Color.WHITE if on else INK, 16, 12)


## Landscape screens use their full shape; anything narrower than 16:10 is boxed to 16:10.
func _update_frame_ratio() -> void:
	if _frame == null:
		return
	var view := get_viewport_rect().size
	_frame.ratio = maxf(view.x / maxf(view.y, 1.0), 1.6)


## Top corners, clear of the centred title: a full-screen button on touch devices whose
## browser supports it, or the home-screen tip on iPhone.
func _build_device_corner() -> void:
	_fullscreen_button = Button.new()
	_fullscreen_button.text = "FULL SCREEN"
	_fullscreen_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fullscreen_button.offset_left = -178.0
	_fullscreen_button.offset_right = -10.0
	_fullscreen_button.offset_top = 6.0
	_fullscreen_button.offset_bottom = 52.0
	CartoonStyle.style_button(_fullscreen_button, Color(0.95, 0.78, 0.22), INK, INK, 18, 14)
	# Runs inside the tap's input callback, which the browser requires for full screen.
	_fullscreen_button.pressed.connect(DeviceProfile.request_fullscreen)
	_fullscreen_button.visible = DeviceProfile.can_offer_fullscreen()
	add_child(_fullscreen_button)

	if DeviceProfile.suggest_home_screen():
		_home_screen_tip = Label.new()
		_home_screen_tip.text = "Play full screen:\nShare > Add to Home Screen"
		_home_screen_tip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_home_screen_tip.offset_left = -250.0
		_home_screen_tip.offset_right = -12.0
		_home_screen_tip.offset_top = 8.0
		_home_screen_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		CartoonStyle.style_label(_home_screen_tip, 14, Color.WHITE, 4)
		add_child(_home_screen_tip)


func _make_slot(slot: int) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 0 if _compact else 108)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_panels.append(panel)
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 2)
	panel.add_child(inner)

	var header := Button.new()
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.pressed.connect(set_active_slot.bind(slot))

	var name_label := Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	CartoonStyle.style_label(name_label, 17 if _compact else 20, INK)

	var detail := Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size = Vector2(0, 36)
	CartoonStyle.style_label(detail, 13, Color(0.22, 0.26, 0.34))

	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 8)
	toggles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var human := Button.new()
	human.text = "Human"
	human.custom_minimum_size = Vector2(96, 34)
	human.pressed.connect(set_player_ai.bind(slot, false))
	var cpu := Button.new()
	cpu.text = "CPU"
	cpu.custom_minimum_size = Vector2(96, 34)
	cpu.pressed.connect(set_player_ai.bind(slot, true))

	if _compact:
		# One row: header, then the Human/CPU toggles as thumb-sized buttons; the long
		# weapon description is left out.
		header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		human.custom_minimum_size = Vector2(84, 42)
		cpu.custom_minimum_size = Vector2(72, 42)
		toggles.add_child(header)
		toggles.add_child(human)
		toggles.add_child(cpu)
		inner.add_child(toggles)
		inner.add_child(name_label)
		detail.visible = false
		inner.add_child(detail)
	else:
		inner.add_child(header)
		inner.add_child(name_label)
		inner.add_child(detail)
		inner.add_child(toggles)
		toggles.add_child(human)
		toggles.add_child(cpu)

	if slot == 0:
		_p1_button = header
		_p1_name = name_label
		_p1_detail = detail
		_p1_human = human
		_p1_cpu = cpu
	else:
		_p2_button = header
		_p2_name = name_label
		_p2_detail = detail
		_p2_human = human
		_p2_cpu = cpu
	return panel


func _refresh() -> void:
	for card in _cards:
		var slot := -1
		if card.roster_index == player_one_index:
			slot = 0
		elif card.roster_index == player_two_index:
			slot = 1
		card.set_slot(slot)
	_fill_slot(0, _p1_button, _p1_name, _p1_detail, _p1_human, _p1_cpu, player_one_index, player_one_is_ai)
	_fill_slot(1, _p2_button, _p2_name, _p2_detail, _p2_human, _p2_cpu, player_two_index, player_two_is_ai)
	if _fight_button != null:
		_fight_button.disabled = player_one_index == player_two_index
		if _online and _local_slot != 0:
			_fight_button.text = "WAITING FOR HOST TO START"
			_fight_button.disabled = true


func _fill_slot(slot: int, header: Button, name_label: Label, detail: Label, human: Button, cpu: Button, index: int, ai: bool) -> void:
	if header == null or index < 0 or index >= _characters.size():
		return
	var data := _characters[index]
	var picking := _active_slot == slot
	var accent := P1_COLOR if slot == 0 else P2_COLOR
	var picking_suffix := "  |  PICKING" if picking else ""
	if _online:
		picking_suffix = "  |  YOU" if slot == _local_slot else "  |  OTHER DEVICE"
	header.text = "PLAYER %d%s" % [slot + 1, picking_suffix]
	human.visible = not _online
	cpu.visible = not _online
	CartoonStyle.style_button(header, accent if picking else Color(0.94, 0.95, 0.98), accent, Color.WHITE if picking else INK, 16, 12)
	name_label.text = data.display_name
	var weapon_line := ""
	if data.weapon != null:
		weapon_line = "%s  |  %s\n%s" % [data.weapon.weapon_name, WeaponLabels.special_name(data.weapon.special_type), data.weapon.description]
	detail.text = weapon_line
	var on := Color(0.18, 0.2, 0.28)
	var off := Color(0.9, 0.92, 0.96)
	CartoonStyle.style_button(human, on if not ai else off, INK, Color.WHITE if not ai else INK, 14, 10)
	CartoonStyle.style_button(cpu, on if ai else off, INK, Color.WHITE if ai else INK, 14, 10)
	var panel := _slot_panels[slot] if slot < _slot_panels.size() else null
	if panel != null:
		panel.add_theme_stylebox_override("panel", CartoonStyle.panel(Color(0.97, 0.98, 1, 0.94), accent if picking else INK, 16, 5 if picking else 3))


func _on_fight_pressed() -> void:
	if _online:
		# The host starts the duel for both devices, with the shared seeds.
		if _local_slot != 0 or player_one_index == player_two_index:
			return
		var msg := {"t": "start", "p1": player_one_index, "p2": player_two_index, "terrain": randi() % 1000000, "rng": 1 + randi() % 1000000}
		Net.session().send(msg)
		_begin_online_match(msg)
		return
	commit_selection()
	get_tree().change_scene_to_file(MatchSetup.ARENA_SCENE)
