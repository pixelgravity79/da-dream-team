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
const P1_COLOR := FighterShowcase.P1_COLOR
const P2_COLOR := FighterShowcase.P2_COLOR

var player_one_index: int = 0
var player_two_index: int = 1
var player_one_is_ai: bool = false
var player_two_is_ai: bool = true

var _active_slot: int = 0
var _characters: Array[CharacterData] = []
var _cards: Array[FighterCard] = []
var _fight_button: Button
var _frame: AspectRatioContainer
var _showcases: Array[FighterShowcase] = []
var _vs: VsBadge
var _sfx: UiSfx
## The card under the pointer (for the hover tick), and whether the splash is playing.
var _hovered := -1
var _starting := false
## Brain Freeze: tap the title TITLE_TAPS times (each within TITLE_TAP_GAP s of the last)
## and the game "freezes" for FREEZE_TIME s (a still picture, stuck audio, no input),
## then shakes back to life and awards the achievement.
const TITLE_TAPS := 5
const TITLE_TAP_GAP := 1.5
const FREEZE_TIME := 2.2
var _title_taps := 0
var _last_title_tap := -10.0
var _freeze_layer: CanvasLayer
var _freeze_time := -1.0
var _time := 0.0
var _fullscreen_button: Button
var _home_screen_tip: Label
## Phone layout (DeviceProfile.compact_ui), sized for a 960x540 logical viewport.
var _compact := false
var _online := false
var _local_slot := -1
var _two_devices_button: Button
var _blood_button: Button
var _map_button: Button
var _random_card: RandomCard
var _trophy_button: Button
var _profile_button: Button
var _sound_button: Button
## A random pick is shuffling through the fighters (other picks wait for it).
var _shuffling := false
var _bots_button: Button
## Secret: shown once every achievement is earned (offline only). Player One takes on
## the boss, Top Dog, with the fighter they picked.
var _boss_button: Button
## HOW TO PLAY: the tutorial (offline only).
var _tutorial_button: Button
## The first-FIGHT! offer of the tutorial, while it is open.
var _tutorial_offer: Control
## The roster's rows (see _layout_roster) and the one-row / two-row toggle.
var _roster_box: VBoxContainer
var _rows_button: Button
## Shows / hides the frames-per-second counter (FpsMeter).
var _fps_button: Button
## 60 FPS for higher-end devices (the default is 30, see FrameRate).
var _lite_button: Button
var _potato_button: Button


func _ready() -> void:
	# Whoever signed in last on this device (their trophies, stats and unlocks).
	Profiles.apply()
	WebStorage.request_persistence()
	# Signed in online: pick up anything earned on other devices.
	var cloud := get_node_or_null("/root/Cloud")
	if cloud != null and Profiles.enabled:
		cloud.push_soon()
	player_one_index = clampi(MatchSetup.player_one_index, 0, MatchSetup.ROSTER.size() - 1)
	player_two_index = clampi(MatchSetup.player_two_index, 0, MatchSetup.ROSTER.size() - 1)
	player_one_is_ai = MatchSetup.player_one_is_ai
	player_two_is_ai = MatchSetup.player_two_is_ai
	# A fighter locked on this device (e.g. after a reset) falls back to the starters.
	if not MatchSetup.is_unlocked(player_one_index):
		player_one_index = 0
	if not MatchSetup.is_unlocked(player_two_index):
		player_two_index = 1
	if player_one_index == player_two_index:
		player_two_index = (player_one_index + 1) % MatchSetup.STARTERS
	_compact = DeviceProfile.compact_ui()
	_online = MatchSetup.online and Net.session().is_connected_to_peer()
	MatchSetup.online = _online
	if _online:
		_local_slot = Net.session().local_slot()
		_active_slot = _local_slot
		player_one_is_ai = false
		player_two_is_ai = false
		Net.session().peer_disconnected.connect(_on_peer_left)
	for index in MatchSetup.ROSTER.size():
		# Two Devices shows (and plays) the toned-down Top Dog.
		var data := MatchSetup.match_character(index, _online)
		if data != null:
			_characters.append(data)
	_build()
	_refresh()
	if _online:
		_send_pick()
	if Profiles.enabled and not Profiles.has_current():
		# First time on this device: "Who's playing?"
		show_profiles.call_deferred()


func assign_roster_index(index: int) -> void:
	if index < 0 or index >= _characters.size() or not MatchSetup.is_unlocked(index):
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
		_on_picked()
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
	_on_picked()
	_refresh()


func _on_picked() -> void:
	_play(UiSfx.Cue.PICK)
	if _vs != null:
		_vs.kick()


func _on_card_chosen(index: int) -> void:
	if _shuffling:
		return
	if not MatchSetup.is_unlocked(index):
		_play(UiSfx.Cue.SWITCH)
		NoticeOverlay.show_notice(self, "%s is locked.\nEarn all %d achievements to unlock him (you have %d)." % [
			_characters[index].display_name, Achievements.LIST.size(), Achievements.unlocked_count()], "OK")
		return
	assign_roster_index(index)


## A random fighter for whoever is picking (online: your own slot), never the one the
## other player has. `animate` shuffles the showcase through the roster first.
func pick_random(animate: bool = true) -> void:
	if _shuffling or _characters.size() < 2:
		return
	var slot := _local_slot if _online else _active_slot
	var other := player_two_index if slot == 0 else player_one_index
	var current := player_one_index if slot == 0 else player_two_index
	var choices: Array[int] = []
	for index in _characters.size():
		if index != other and index != current and MatchSetup.is_unlocked(index):
			choices.append(index)
	if choices.is_empty():
		for index in _characters.size():
			if index != other and MatchSetup.is_unlocked(index):
				choices.append(index)
	if choices.is_empty():
		return
	var final: int = choices[randi() % choices.size()]
	if not animate:
		assign_roster_index(final)
		return
	_shuffling = true
	var showcase := _showcases[slot]
	var tween := create_tween()
	var reel := shuffle_reel()
	var start := reel.find(final)
	var steps := 9
	for step in steps:
		var shown: int = reel[(start + step + 1) % reel.size()] if step < steps - 1 else final
		tween.tween_callback(func() -> void:
			showcase.show_character(_characters[shown], false)
			_play(UiSfx.Cue.HOVER))
		tween.tween_interval(0.05 + 0.012 * step * step / 2.0)
	tween.tween_callback(func() -> void:
		_shuffling = false
		if not _online:
			_active_slot = slot
		assign_roster_index(final))


## The fighters the RANDOM shuffle flips through: only ones this device has unlocked,
## so it never gives away a locked fighter.
func shuffle_reel() -> Array[int]:
	var reel: Array[int] = []
	for index in _characters.size():
		if MatchSetup.is_unlocked(index):
			reel.append(index)
	return reel


func set_active_slot(slot: int) -> void:
	if _online:
		return
	if slot != _active_slot:
		_play(UiSfx.Cue.SWITCH)
	_active_slot = clampi(slot, 0, 1)
	_refresh()


func set_player_ai(slot: int, ai: bool) -> void:
	if _online:
		return
	if slot == 0:
		player_one_is_ai = ai
	else:
		player_two_is_ai = ai
	_play(UiSfx.Cue.SWITCH)
	_refresh()


## The next map: each theme in turn, then Random. Online only the host picks.
func cycle_map() -> void:
	if _online and _local_slot != 0:
		return
	var choice := GameSettings.map_choice()
	choice = MapTheme.RANDOM if choice == MapTheme.count() - 1 else (0 if choice == MapTheme.RANDOM else choice + 1)
	GameSettings.set_map_choice(choice)
	_play(UiSfx.Cue.SWITCH)
	_refresh_options()


## Easy, Normal, Hard, then back to Easy.
func cycle_difficulty() -> void:
	GameSettings.set_ai_difficulty((GameSettings.ai_difficulty() + 1) % AIProfile.Difficulty.size())
	_play(UiSfx.Cue.SWITCH)
	_refresh_options()


func _refresh_options() -> void:
	if _map_button == null:
		return
	var choice := GameSettings.map_choice()
	_map_button.text = "MAP: %s" % MapTheme.display_name(choice).to_upper()
	var map_color := Color(0.55, 0.36, 0.85)
	if choice != MapTheme.RANDOM:
		var palette := MapTheme.palette(choice)
		map_color = (palette["sky_top"] as Color).lerp(palette["top"], 0.35)
	var guest := _online and _local_slot != 0
	if guest:
		_map_button.text = "MAP: HOST PICKS"
	_map_button.disabled = guest
	CartoonStyle.style_button(_map_button, map_color, INK, Color.WHITE, 15 if _compact else 17, 18)
	_map_button.add_theme_color_override("font_outline_color", INK)
	_map_button.add_theme_constant_override("outline_size", 5)
	var difficulty := GameSettings.ai_difficulty()
	_bots_button.text = "BOTS: %s" % ["EASY", "NORMAL", "HARD", "EXPERT"][difficulty]
	_bots_button.tooltip_text = "Expert: the CPU fighter is a mini boss (250 HP, 1.5x size, sharp aim)." if difficulty == AIProfile.Difficulty.EXPERT else ""
	var bot_colors := [Color(0.3, 0.75, 0.4), Color(0.95, 0.72, 0.2), Color(0.85, 0.25, 0.3), Color(0.55, 0.22, 0.78)]
	CartoonStyle.style_button(_bots_button, bot_colors[difficulty], INK, Color.WHITE, 15 if _compact else 17, 18)
	_bots_button.add_theme_color_override("font_outline_color", INK)
	_bots_button.add_theme_constant_override("outline_size", 5)
	# Bots only play offline.
	_bots_button.visible = not _online


func commit_selection() -> void:
	if player_one_index == player_two_index:
		player_two_index = (player_one_index + 1) % MatchSetup.STARTERS
	MatchSetup.player_one_index = player_one_index
	MatchSetup.player_two_index = player_two_index
	MatchSetup.player_one_is_ai = player_one_is_ai
	MatchSetup.player_two_is_ai = player_two_is_ai
	MatchSetup.map_theme = MapTheme.resolve(GameSettings.map_choice())
	MatchSetup.ai_difficulty = GameSettings.ai_difficulty() as AIProfile.Difficulty
	MatchSetup.apply_on_start = true


func _draw() -> void:
	CartoonStyle.draw_versus_backdrop(self, size, _time)


func _process(delta: float) -> void:
	_update_freeze(delta)
	_time += delta
	queue_redraw()
	# FIGHT! beats like a heart while it can be pressed.
	if _fight_button != null:
		var beat := 0.0 if _fight_button.disabled else pow(maxf(0.0, sin(_time * 3.2)), 10.0)
		_fight_button.scale = Vector2.ONE * (1.0 + 0.035 * beat)
	# Entering or leaving full screen (e.g. the back gesture) shows or hides the button.
	if _fullscreen_button != null:
		_fullscreen_button.visible = DeviceProfile.can_offer_fullscreen()
		_place_sound_button()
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
					if _vs != null:
						_vs.kick()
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
	MatchSetup.map_theme = clampi(int(msg.get("map", 0)), 0, MapTheme.count() - 1)
	MatchSetup.apply_on_start = true
	_online = false
	_start_splash(_go_to_arena)


func _go_to_arena() -> void:
	MatchSetup.go_to(MatchSetup.ARENA_SCENE)


func _on_two_devices_pressed() -> void:
	if _online:
		Net.session().leave()
		MatchSetup.online = false
		get_tree().reload_current_scene()
	else:
		MatchSetup.go_to(MatchSetup.LOBBY_SCENE)


func _on_peer_left() -> void:
	if _starting:
		# The duel is starting; the arena tells them if the other player is gone.
		return
	_online = false
	MatchSetup.online = false
	var notice := NoticeOverlay.show_notice(self, "The other player left the game.", "OK")
	notice.confirmed.connect(get_tree().reload_current_scene)


func _build() -> void:
	_sfx = UiSfx.new()
	add_child(_sfx)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.offset_left = 16 if _compact else 28
	margin.offset_top = 6 if _compact else 12
	margin.offset_right = -margin.offset_left
	margin.offset_bottom = -8 if _compact else -16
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
	column.add_theme_constant_override("separation", 6 if _compact else 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(column)

	# Title, with a ribbon under it.
	var heading := VBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", -6)
	column.add_child(heading)
	var logo := GameLogo.new(32 if _compact else 46)
	logo.clickable = true
	logo.tapped.connect(_on_title_tapped)
	heading.add_child(logo)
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
	var ribbon_text := Label.new()
	ribbon_text.text = "PICK YOUR FIGHTER" if _online else "CHOOSE YOUR FIGHTERS"
	if _online:
		ribbon_text.text += "  -  THE HOST STARTS THE DUEL"
	CartoonStyle.style_label(ribbon_text, 12 if _compact else 15, Color(1.0, 0.86, 0.2))
	ribbon.add_child(ribbon_text)
	ribbon_row.add_child(ribbon)

	# The face-off: Player 1, VS, Player 2.
	var faceoff := HBoxContainer.new()
	faceoff.add_theme_constant_override("separation", 0)
	faceoff.size_flags_vertical = Control.SIZE_EXPAND_FILL
	faceoff.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(faceoff)
	for slot in 2:
		var showcase := FighterShowcase.new(slot, _compact)
		showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		showcase.size_flags_vertical = Control.SIZE_EXPAND_FILL
		showcase.slot_pressed.connect(set_active_slot)
		showcase.ai_pressed.connect(set_player_ai)
		_showcases.append(showcase)
		if slot == 1:
			_vs = VsBadge.new()
			_vs.custom_minimum_size = Vector2(84 if _compact else 112, 0)
			faceoff.add_child(_vs)
		faceoff.add_child(showcase)

	# The roster: one row of cards, or two (GameSettings.roster_rows, the toggle in the
	# top bar) with the four starters on top and the unlockables and RANDOM below.
	_roster_box = VBoxContainer.new()
	_roster_box.add_theme_constant_override("separation", 6 if _compact else 10)
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_roster_box)
	for index in _characters.size():
		var card := CARD_SCENE.instantiate() as FighterCard
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.set_compact(_compact)
		card.setup(index, _characters[index])
		card.set_unlocked(MatchSetup.is_unlocked(index))
		card.chosen.connect(_on_card_chosen)
		card.hovered.connect(_on_card_hovered)
		_cards.append(card)
	_random_card = RandomCard.new()
	_random_card.compact = _compact
	_random_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_random_card.size_flags_stretch_ratio = 0.55
	_random_card.pressed.connect(pick_random)
	_layout_roster()

	_fight_button = Button.new()
	_fight_button.text = "FIGHT!"
	_fight_button.custom_minimum_size = Vector2(0, 48 if _compact else 60)
	CartoonStyle.style_button(_fight_button, Color(0.93, 0.24, 0.2), INK, Color.WHITE, 28 if _compact else 32, 18)
	_fight_button.add_theme_color_override("font_outline_color", INK)
	_fight_button.add_theme_constant_override("outline_size", 8)
	_fight_button.pressed.connect(_on_fight_pressed)
	_fight_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fight_button.resized.connect(func() -> void: _fight_button.pivot_offset = _fight_button.size * 0.5)

	_two_devices_button = Button.new()
	_two_devices_button.text = "LEAVE" if _online else "TWO DEVICES"
	_two_devices_button.custom_minimum_size = Vector2(170 if _compact else 220, 0)
	CartoonStyle.style_button(_two_devices_button, Color(0.22, 0.48, 0.95), INK, Color.WHITE, 18 if _compact else 20, 18)
	_two_devices_button.pressed.connect(_on_two_devices_pressed)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_button = Button.new()
	_tutorial_button.name = "TutorialButton"
	_tutorial_button.text = "HOW TO PLAY"
	_tutorial_button.tooltip_text = "A quick tutorial against a training dummy"
	_tutorial_button.custom_minimum_size = Vector2(130 if _compact else 170, 0)
	CartoonStyle.style_button(_tutorial_button, Color(0.18, 0.7, 0.48), INK, Color.WHITE, 15 if _compact else 17, 18)
	_tutorial_button.add_theme_color_override("font_outline_color", INK)
	_tutorial_button.add_theme_constant_override("outline_size", 5)
	_tutorial_button.pressed.connect(start_tutorial)
	_tutorial_button.visible = not _online
	bottom.add_child(_tutorial_button)
	_map_button = Button.new()
	_map_button.custom_minimum_size = Vector2(210 if _compact else 260, 0)
	_map_button.pressed.connect(cycle_map)
	_bots_button = Button.new()
	_bots_button.custom_minimum_size = Vector2(150 if _compact else 190, 0)
	_bots_button.pressed.connect(cycle_difficulty)
	bottom.add_child(_two_devices_button)
	bottom.add_child(_map_button)
	bottom.add_child(_bots_button)
	_boss_button = Button.new()
	_boss_button.name = "BossButton"
	_boss_button.text = "BOSS"
	_boss_button.tooltip_text = "Secret boss fight: Player One against Top Dog on the volcano."
	_boss_button.custom_minimum_size = Vector2(96 if _compact else 130, 0)
	CartoonStyle.style_button(_boss_button, Color(0.16, 0.06, 0.08), Color(1.0, 0.45, 0.12), Color(1.0, 0.72, 0.25), 18 if _compact else 22, 18)
	_boss_button.add_theme_color_override("font_outline_color", Color(0.45, 0.05, 0.02))
	_boss_button.add_theme_constant_override("outline_size", 6)
	_boss_button.pressed.connect(start_boss_fight)
	_boss_button.visible = MatchSetup.boss_mode_open() and not _online
	bottom.add_child(_boss_button)
	bottom.add_child(_fight_button)
	_refresh_options()
	column.add_child(bottom)
	_build_device_corner()
	_build_settings_corner()
	# Fade in.
	modulate = Color(1, 1, 1, 0)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.3)


## Top-left: the blood switch (saved on this device, GameSettings), who's playing (the
## signed-in player's face and name), and the trophy button.
func _build_settings_corner() -> void:
	_blood_button = _corner_button(10.0, 56.0)
	_blood_button.tooltip_text = "Blood on / off"
	_blood_button.pressed.connect(toggle_blood)
	_blood_button.draw.connect(_draw_blood_icon)
	_refresh_blood_button()
	_profile_button = _corner_button(62.0, 198.0)
	_profile_button.tooltip_text = "Who's playing?"
	CartoonStyle.style_button(_profile_button, Color(0.13, 0.15, 0.24), INK, Color.WHITE, 12, 12)
	_profile_button.pressed.connect(show_profiles)
	_profile_button.draw.connect(_draw_profile_button)
	_trophy_button = _corner_button(204.0, 298.0)
	CartoonStyle.style_button(_trophy_button, Color(0.13, 0.15, 0.24), INK, Color.WHITE, 12, 12)
	_trophy_button.pressed.connect(show_achievements)
	_trophy_button.draw.connect(func() -> void:
		AchievementToast.draw_trophy(_trophy_button, Vector2(26, 21), 24.0, true)
		# The count, with clear space after the trophy's handle.
		var font := _trophy_button.get_theme_default_font()
		var count := "%d/%d" % [Achievements.unlocked_count(), Achievements.LIST.size()]
		var width := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var x := 52.0 + (_trophy_button.size.x - 52.0 - 10.0 - width) * 0.5
		_trophy_button.draw_string(font, Vector2(x, 27), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE))
	_rows_button = _corner_button(304.0, 350.0)
	_rows_button.name = "RosterRowsButton"
	_rows_button.tooltip_text = "Fighters in one row / two rows"
	CartoonStyle.style_button(_rows_button, Color(0.13, 0.15, 0.24), INK, Color.WHITE, 12, 12)
	_rows_button.pressed.connect(toggle_roster_rows)
	_rows_button.draw.connect(_draw_rows_icon)
	# The FPS switch sits in the top-right corner, left of the sound switch.
	_fps_button = Button.new()
	_fps_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fps_button.offset_top = 6.0
	_fps_button.offset_bottom = 46.0
	add_child(_fps_button)
	_fps_button.name = "FpsButton"
	_fps_button.text = "FPS"
	_fps_button.tooltip_text = "Show / hide the frames-per-second counter"
	_fps_button.pressed.connect(toggle_fps)
	_refresh_fps_button()
	_lite_button = Button.new()
	_lite_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_lite_button.offset_top = 6.0
	_lite_button.offset_bottom = 46.0
	_lite_button.name = "Fps60Button"
	_lite_button.text = "30"
	_lite_button.pressed.connect(toggle_lite)
	add_child(_lite_button)
	_refresh_lite_button()
	# Potato Mode (lighter graphics for lower-powered devices), left of the 30/60 switch.
	_potato_button = Button.new()
	_potato_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_potato_button.offset_top = 6.0
	_potato_button.offset_bottom = 46.0
	_potato_button.name = "PotatoButton"
	_potato_button.tooltip_text = "Potato Mode: lighter graphics for lower-powered devices"
	_potato_button.pressed.connect(toggle_potato)
	_potato_button.draw.connect(func() -> void:
		Smooth.begin(_potato_button)
		PotatoMode.draw_icon(_potato_button, _potato_button.size * 0.5, 0.95, GameSettings.potato())
		Smooth.end(_potato_button))
	add_child(_potato_button)
	_refresh_potato_button()
	_place_sound_button()


## Lays the cards out in one row of tall cards, or two rows of wide name tags (face and
## name side by side): the four starters on top; Hat Expert, Top Dog and RANDOM below,
## with an empty end so every tag keeps the same width. Both take the same height.
func _layout_roster() -> void:
	var rows := GameSettings.roster_rows()
	for card: Control in _cards + [_random_card]:
		if card.get_parent() != null:
			card.get_parent().remove_child(card)
	for old in _roster_box.get_children():
		_roster_box.remove_child(old)
		old.queue_free()
	# Two rows of wide name tags take the same height as one row of tall cards.
	var tall := 112.0 if _compact else 150.0
	var gap := float(_roster_box.get_theme_constant("separation"))
	var height := tall if rows == 1 else (tall - gap) * 0.5
	for card in _cards:
		card.custom_minimum_size = Vector2(120 if _compact else 150, height) if rows == 1 else Vector2(0, height)
		card.set_wide(rows == 2)
	_random_card.custom_minimum_size = Vector2(84 if _compact else 110, height) if rows == 1 else Vector2(0, height)
	_random_card.wide = rows == 2
	_random_card.size_flags_stretch_ratio = 0.55 if rows == 1 else 1.0
	_random_card.queue_redraw()
	var split := MatchSetup.STARTERS if rows == 2 else _cards.size()
	var row := _roster_row()
	for index in _cards.size():
		if index == split:
			row = _roster_row()
		row.add_child(_cards[index])
	row.add_child(_random_card)
	if rows == 2:
		# Fill the rest of the bottom row so its cards line up with the ones above.
		var used := float(_cards.size() - split) + _random_card.size_flags_stretch_ratio
		if used < float(split):
			var filler := Control.new()
			filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
			filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			filler.size_flags_stretch_ratio = float(split) - used
			row.add_child(filler)


func _roster_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10 if _compact else 14)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roster_box.add_child(row)
	return row


## Shows or hides the frames-per-second counter (saved on this device).
func toggle_fps() -> void:
	GameSettings.set_show_fps(not GameSettings.show_fps())
	var meter := get_node_or_null("/root/FpsMeter")
	if meter != null:
		meter.call("refresh")
	_refresh_fps_button()


func _refresh_fps_button() -> void:
	var on := GameSettings.show_fps()
	CartoonStyle.style_button(_fps_button, Color(0.45, 0.95, 0.45) if on else Color(0.13, 0.15, 0.24), INK, INK if on else Color(0.8, 0.84, 0.92), 15, 12)


## Potato Mode on or off (saved on this device; applies at once).
func toggle_potato() -> void:
	PotatoMode.toggle(get_tree())
	_refresh_potato_button()
	_refresh_lite_button()


func _refresh_potato_button() -> void:
	var on := GameSettings.potato()
	CartoonStyle.style_button(_potato_button, Color(0.45, 0.95, 0.45) if on else Color(0.13, 0.15, 0.24), INK, INK, 15, 12)
	_potato_button.queue_redraw()


## Steps the frame rate 30 -> 60 -> 120 (saved on this device; applies at once).
func toggle_lite() -> void:
	FrameRate.cycle()
	_refresh_lite_button()


func _refresh_lite_button() -> void:
	var target := GameSettings.fps_target()
	_lite_button.text = str(target)
	_lite_button.tooltip_text = "Frame rate: 30 / 60 / 120 FPS (120 for fast devices and 120 Hz screens)"
	CartoonStyle.style_button(_lite_button, frame_rate_color(target), INK, INK if target > 30 else Color(0.8, 0.84, 0.92), 15 if target < 100 else 13, 12)


## The frame-rate button's colour: dark at 30, green at 60, gold at 120.
static func frame_rate_color(target: int) -> Color:
	if target >= 120:
		return Color(1.0, 0.82, 0.2)
	return Color(0.45, 0.95, 0.45) if target >= 60 else Color(0.13, 0.15, 0.24)


## Switches the roster between one row and two (saved on this device).
func toggle_roster_rows() -> void:
	GameSettings.set_roster_rows(3 - GameSettings.roster_rows())
	_layout_roster()
	_refresh()
	if _rows_button != null:
		_rows_button.queue_redraw()


## The toggle's icon: the layout you get by pressing it (two rows, or one).
func _draw_rows_icon() -> void:
	var c := _rows_button.size * 0.5
	var rows := 3 - GameSettings.roster_rows()
	var tile := Vector2(7, 6) if rows == 2 else Vector2(5, 10)
	var per_row := 3 if rows == 2 else 4
	for r in rows:
		for i in per_row:
			var at := c + Vector2((i - (per_row - 1) * 0.5) * (tile.x + 3.0), (r - (rows - 1) * 0.5) * (tile.y + 3.0))
			_rows_button.draw_rect(Rect2(at - tile * 0.5, tile), Color(1.0, 0.86, 0.2) if r == 0 else Color.WHITE)


## Counts quick taps on the title; the fifth freezes the game.
func _on_title_tapped() -> void:
	if is_frozen():
		return
	var now := Time.get_ticks_msec() / 1000.0
	_title_taps = _title_taps + 1 if now - _last_title_tap <= TITLE_TAP_GAP else 1
	_last_title_tap = now
	if _title_taps >= TITLE_TAPS:
		_title_taps = 0
		freeze()


func is_frozen() -> bool:
	return _freeze_layer != null


## The fake crash: a still picture of the screen over everything (eating every click),
## the music cut off by a stuck-audio stutter.
func freeze() -> void:
	if is_frozen():
		return
	_freeze_layer = CanvasLayer.new()
	_freeze_layer.layer = 120
	add_child(_freeze_layer)
	var cover := TextureRect.new()
	cover.name = "Frozen"
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_SCALE
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	# A picture of the screen as it was (no screen to copy when running headless).
	var image: Image = null
	if DisplayServer.get_name() != "headless" and get_viewport().get_texture() != null:
		image = get_viewport().get_texture().get_image()
	if image != null and not image.is_empty():
		cover.texture = ImageTexture.create_from_image(image)
	_freeze_layer.add_child(cover)
	_freeze_time = 0.0
	_pause_music(true)
	_play(UiSfx.Cue.FREEZE)


## Back to life: the music resumes and Brain Freeze is earned (the first time), with the
## fighters and boss mode it may unlock.
func thaw() -> void:
	if not is_frozen():
		return
	_freeze_layer.queue_free()
	_freeze_layer = null
	_freeze_time = -1.0
	_pause_music(false)
	if not Achievements.unlock("brain_freeze"):
		return
	var toasts: Array[Dictionary] = [Achievements.find("brain_freeze")]
	if Achievements.all_unlocked():
		toasts.append({"header": "NEW FIGHTER UNLOCKED", "name": "Hat Expert"})
		toasts.append({"header": "SECRET UNLOCKED", "name": "Boss Mode"})
	_show_toasts(toasts)
	for index in _cards.size():
		_cards[index].set_unlocked(MatchSetup.is_unlocked(index))
	if _boss_button != null:
		_boss_button.visible = MatchSetup.boss_mode_open() and not _online
	if _tutorial_button != null:
		_tutorial_button.visible = not _online
	if _trophy_button != null:
		_trophy_button.queue_redraw()
	_refresh()


func _pause_music(paused: bool) -> void:
	var audio := get_node_or_null("/root/GameAudio")
	if audio != null:
		audio.set("music_frozen", paused)


func _show_toasts(entries: Array[Dictionary]) -> void:
	if entries.is_empty() or not is_inside_tree():
		return
	var layer := CanvasLayer.new()
	layer.layer = 110
	add_child(layer)
	var toast := AchievementToast.new()
	toast.rest_y = 60.0
	layer.add_child(toast)
	toast.play(entries[0])
	toast.tree_exited.connect(func() -> void:
		layer.queue_free()
		_show_toasts(entries.slice(1)))


## While frozen: hold still, then a quick shake as it "recovers", then thaw.
func _update_freeze(delta: float) -> void:
	if not is_frozen():
		return
	_freeze_time += delta
	var cover := _freeze_layer.get_node("Frozen") as Control
	var shaking := _freeze_time > FREEZE_TIME - 0.3
	cover.position = Vector2(randf_range(-6, 6), randf_range(-4, 4)) if shaking else Vector2.ZERO
	if _freeze_time >= FREEZE_TIME:
		thaw()


func _corner_button(left: float, right: float) -> Button:
	var button := Button.new()
	button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	button.offset_left = left
	button.offset_right = right
	button.offset_top = 6.0
	button.offset_bottom = 46.0
	add_child(button)
	return button


## A blood drop: red when blood is on, grey and crossed out when it is off.
func _draw_blood_icon() -> void:
	var on := GameSettings.blood_enabled()
	var c := _blood_button.size * 0.5 + Vector2(0, 2)
	var drop := PackedVector2Array([c + Vector2(0, -13)])
	for i in 13:
		var a := -PI * 0.15 + PI * 1.3 * float(i) / 12.0
		drop.append(c + Vector2(cos(a), sin(a)) * 8.0 + Vector2(0, 2))
	var color := Color(0.85, 0.12, 0.14) if on else Color(0.55, 0.58, 0.66)
	var ring := drop.duplicate()
	ring.append(drop[0])
	Smooth.fill(_blood_button, drop, color)
	_blood_button.draw_polyline(ring, INK, 2.0, true)
	_blood_button.draw_circle(c + Vector2(-3, 1), 2.0, Color(1, 1, 1, 0.5), true, -1, true)
	if not on:
		_blood_button.draw_line(c + Vector2(-12, -12), c + Vector2(12, 12), INK, 4.0, true)
		_blood_button.draw_line(c + Vector2(-12, -12), c + Vector2(12, 12), Color(0.93, 0.3, 0.26), 2.4, true)


## The signed-in player's face and name ("SIGN IN" if nobody yet).
func _draw_profile_button() -> void:
	var player := Profiles.current()
	var font := _profile_button.get_theme_default_font()
	if player.is_empty():
		_profile_button.draw_string(font, Vector2(14, 27), "SIGN IN", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.82, 0.2))
		return
	var face: Texture2D = MatchSetup.load_character(int(player.get("avatar", 0))).face_texture
	if face != null:
		_profile_button.draw_texture_rect(face, Rect2(6, 4, 26, 32), false)
	var name_text := str(player["name"])
	var size_px := 16
	while size_px > 11 and font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > _profile_button.size.x - 46.0:
		size_px -= 1
	_profile_button.draw_string(font, Vector2(38, 26), name_text, HORIZONTAL_ALIGNMENT_LEFT, _profile_button.size.x - 44.0, size_px, Color.WHITE)


## "Who's playing?": sign in, make a player, back up or restore progress.
func show_profiles() -> ProfilePanel:
	if not Profiles.enabled:
		return null
	for child in get_children():
		if child is ProfilePanel and not child.is_queued_for_deletion() and not (child as ProfilePanel).is_closing():
			return child as ProfilePanel
	_play(UiSfx.Cue.SWITCH)
	var panel := ProfilePanel.new(_compact)
	panel.changed.connect(_on_profile_changed)
	add_child(panel)
	return panel


## A different player signed in (or restored a backup): their unlocks and trophy count.
func _on_profile_changed() -> void:
	for card in _cards:
		card.set_unlocked(MatchSetup.is_unlocked(card.roster_index))
	if not MatchSetup.is_unlocked(player_one_index):
		player_one_index = 0 if player_two_index != 0 else 1
	if not MatchSetup.is_unlocked(player_two_index):
		player_two_index = 1 if player_one_index != 1 else 0
	_refresh()
	_profile_button.queue_redraw()
	_trophy_button.queue_redraw()


## Opens the achievements list over the screen.
func show_achievements() -> AchievementsPanel:
	_play(UiSfx.Cue.SWITCH)
	var panel := AchievementsPanel.new(_compact)
	add_child(panel)
	return panel


func toggle_blood() -> void:
	GameSettings.set_blood(not GameSettings.blood_enabled())
	_refresh_blood_button()


func _refresh_blood_button() -> void:
	var on := GameSettings.blood_enabled()
	CartoonStyle.style_button(_blood_button, Color(1, 1, 1, 0.95) if on else Color(0.82, 0.85, 0.9), INK, INK, 12, 12)
	_blood_button.queue_redraw()


## Landscape screens use their full shape; anything narrower than 16:10 is boxed to 16:10.
func _update_frame_ratio() -> void:
	if _frame == null:
		return
	var view := get_viewport_rect().size
	_frame.ratio = maxf(view.x / maxf(view.y, 1.0), 1.6)


## Top corners, clear of the centred title: a full-screen button on touch devices whose
## browser supports it, or the home-screen tip on iPhone.
func _place_sound_button() -> void:
	if _sound_button == null:
		return
	var right := -186.0 if _fullscreen_button != null and _fullscreen_button.visible else -10.0
	_sound_button.offset_right = right
	_sound_button.offset_left = right - 52.0
	if _fps_button != null:
		_fps_button.offset_right = right - 58.0
		_fps_button.offset_left = right - 58.0 - 60.0
	if _lite_button != null:
		_lite_button.offset_right = right - 124.0
		_lite_button.offset_left = right - 124.0 - 52.0
	if _potato_button != null:
		_potato_button.offset_right = right - 182.0
		_potato_button.offset_left = right - 182.0 - 56.0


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
	# The sound switch, in the top-right corner (left of FULL SCREEN when that shows).
	_sound_button = GameUI.sound_button()
	_sound_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_sound_button.offset_top = 6.0
	_sound_button.offset_bottom = 46.0
	add_child(_sound_button)
	_place_sound_button()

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


func _refresh() -> void:
	var taken := -1
	if _online:
		taken = player_two_index if _local_slot == 0 else player_one_index
	for card in _cards:
		var slot := -1
		if card.roster_index == player_one_index:
			slot = 0
		elif card.roster_index == player_two_index:
			slot = 1
		card.set_slot(slot)
		card.set_cursor_slot(_local_slot if _online else _active_slot)
		card.set_locked(card.roster_index == taken)
	var picks: Array[int] = [player_one_index, player_two_index]
	var ais: Array[bool] = [player_one_is_ai, player_two_is_ai]
	for slot in _showcases.size():
		var showcase := _showcases[slot]
		var index := picks[slot]
		if index < 0 or index >= _characters.size():
			continue
		showcase.show_character(_characters[index], showcase.is_node_ready())
		var tag := "PICKING" if _active_slot == slot else ("CPU" if ais[slot] else "")
		if _online:
			tag = "YOU" if slot == _local_slot else "OTHER DEVICE"
		showcase.set_state(_active_slot == slot or _online, tag, ais[slot], not _online)
	if _fight_button != null:
		_fight_button.disabled = player_one_index == player_two_index
		if _online and _local_slot != 0:
			_fight_button.text = "WAITING FOR HOST TO START"
			_fight_button.disabled = true


func _on_card_hovered(index: int) -> void:
	if index != _hovered:
		_hovered = index
		_play(UiSfx.Cue.HOVER)


func _play(cue: UiSfx.Cue) -> void:
	if _sfx != null:
		_sfx.play(cue)


## Showcases for tests and screenshots.
func get_showcase(slot: int) -> FighterShowcase:
	return _showcases[slot] if slot >= 0 and slot < _showcases.size() else null


## The face-off splash, then `then`. True if it started (not already starting).
func _start_splash(then: Callable) -> bool:
	if _starting:
		return false
	_starting = true
	_play(UiSfx.Cue.FIGHT)
	var splash := SelectSplash.new()
	add_child(splash)
	splash.play(MatchSetup.load_character(MatchSetup.player_one_index), MatchSetup.load_character(MatchSetup.player_two_index))
	splash.finished.connect(then)
	return true


## Boss mode: Player One (a human, with their pick) against Top Dog on the volcano.
func start_boss_fight() -> void:
	if _online or _starting or not MatchSetup.boss_mode_open():
		return
	commit_selection()
	MatchSetup.player_two_index = MatchSetup.TOP_DOG
	MatchSetup.player_one_is_ai = false
	MatchSetup.player_two_is_ai = true
	MatchSetup.map_theme = MapTheme.Id.VOLCANO
	MatchSetup.boss_mode = true
	_start_splash(_go_to_arena)


## HOW TO PLAY: the tutorial, Player One's pick against a training dummy on Sunny Peaks.
func start_tutorial() -> void:
	if _online or _starting:
		return
	_close_tutorial_offer()
	GameSettings.set_tutorial_seen(true)
	commit_selection()
	MatchSetup.player_one_is_ai = false
	MatchSetup.map_theme = MapTheme.Id.PEAKS
	MatchSetup.tutorial = true
	_starting = true
	_play(UiSfx.Cue.PICK)
	MatchSetup.go_to(MatchSetup.ARENA_SCENE)


## A new player's first FIGHT! (never played a match, never seen the tutorial) offers the
## tutorial first, once.
func should_offer_tutorial() -> bool:
	return not _online and not GameSettings.tutorial_seen() and PlayerStats.value("matches") <= 0.0


func _offer_tutorial() -> void:
	if _tutorial_offer != null:
		return
	_tutorial_offer = Control.new()
	_tutorial_offer.name = "TutorialOffer"
	_tutorial_offer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tutorial_offer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_tutorial_offer)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.1, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tutorial_offer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_offer.add_child(center)
	var card := GameUI.card(500.0 if _compact else 560.0)
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	card.add_child(column)
	column.add_child(GameUI.ribbon("NEW TO BEANIE MASTERS?", 24 if _compact else 28)[0])
	var text := Label.new()
	text.text = "Learn to aim, throw and use your special move in a quick tutorial against a training dummy."
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(text, 16 if _compact else 18, Color.WHITE, 4)
	column.add_child(text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var skip := GameUI.chunky_button("JUST FIGHT", Color(0.22, 0.25, 0.36), GameUI.SOFT, 16, Vector2(170, 54))
	skip.name = "JustFightButton"
	skip.pressed.connect(func() -> void:
		GameSettings.set_tutorial_seen(true)
		_close_tutorial_offer()
		_on_fight_pressed())
	row.add_child(skip)
	var play := GameUI.chunky_button("PLAY TUTORIAL", GameUI.GOLD, INK, 18, Vector2(200, 54))
	play.name = "PlayTutorialButton"
	play.pressed.connect(start_tutorial)
	row.add_child(play)
	GameUI.pop_in(_tutorial_offer, card)
	_play(UiSfx.Cue.SWITCH)


func _close_tutorial_offer() -> void:
	if _tutorial_offer != null:
		_tutorial_offer.queue_free()
		_tutorial_offer = null


func _on_fight_pressed() -> void:
	if _online:
		# The host starts the duel for both devices, with the shared seeds.
		if _local_slot != 0 or player_one_index == player_two_index or _starting:
			return
		var msg := {"t": "start", "p1": player_one_index, "p2": player_two_index, "terrain": randi() % 1000000, "rng": 1 + randi() % 1000000, "map": MapTheme.resolve(GameSettings.map_choice())}
		Net.session().send(msg)
		_begin_online_match(msg)
		return
	if _starting:
		return
	if should_offer_tutorial():
		_offer_tutorial()
		return
	commit_selection()
	_start_splash(_go_to_arena)
