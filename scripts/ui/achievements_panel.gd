class_name AchievementsPanel
extends Control
## The trophy button's panel, over the select screen, with two tabs:
##   ACHIEVEMENTS: a trophy per achievement (gold when earned), its name and how to earn
##     it, and progress for the multi-step ones.
##   STATS: all-time PlayerStats in big tiles, and games / wins with each fighter.
## Closes with the X button, a click outside the card, or Escape.

enum Tab { ACHIEVEMENTS, STATS }

const INK := Color(0.08, 0.1, 0.16, 1)
const GOLD := Color(1.0, 0.82, 0.2)

var _compact := false
var tab: Tab = Tab.ACHIEVEMENTS
var _body: VBoxContainer
var _tab_buttons: Array[Button] = []


func _init(compact: bool = false) -> void:
	_compact = compact


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.1, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			close())
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(880 if _compact else 1000, 0)
	var box := CartoonStyle.panel(Color(0.13, 0.15, 0.24), INK, 24, 6)
	box.border_color = GOLD
	box.set_content_margin_all(16 if _compact else 22)
	card.add_theme_stylebox_override("panel", box)
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10 if _compact else 14)
	card.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	for index in 2:
		var tab_button := Button.new()
		tab_button.text = "ACHIEVEMENTS  %d/%d" % [Achievements.unlocked_count(), Achievements.LIST.size()] if index == Tab.ACHIEVEMENTS else "ALL-TIME STATS"
		tab_button.custom_minimum_size = Vector2(0, 46)
		tab_button.pressed.connect(show_tab.bind(index))
		header.add_child(tab_button)
		_tab_buttons.append(tab_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var close_button := Button.new()
	close_button.text = "X"
	close_button.custom_minimum_size = Vector2(48, 44)
	CartoonStyle.style_button(close_button, Color(0.93, 0.3, 0.26), INK, Color.WHITE, 20, 12)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	column.add_child(_body)
	show_tab(tab)


func show_tab(which: int) -> void:
	tab = which as Tab
	for index in _tab_buttons.size():
		var on := index == tab
		CartoonStyle.style_button(_tab_buttons[index], GOLD if on else Color(0.2, 0.23, 0.34), INK, INK if on else Color.WHITE, 17 if _compact else 20, 12)
	for child in _body.get_children():
		child.queue_free()
	if tab == Tab.ACHIEVEMENTS:
		_build_achievements()
	else:
		_build_stats()


func _build_achievements() -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_body.add_child(grid)
	for entry in Achievements.LIST:
		grid.add_child(_entry_tile(entry))


## The stat tiles: [label, value text] in the order shown.
static func stat_lines() -> Array:
	var minutes := int(PlayerStats.value("seconds") / 60.0)
	var played := "%dh %dm" % [minutes / 60, minutes % 60] if minutes >= 60 else "%dm" % minutes
	return [
		["MATCHES", "%d" % PlayerStats.value("matches")],
		["WINS", "%d" % PlayerStats.value("wins")],
		["LOSSES", "%d" % PlayerStats.value("losses")],
		["WIN RATE", "%d%%" % roundi(PlayerStats.win_rate() * 100.0)],
		["BEST STREAK", "%d" % PlayerStats.value("best_streak")],
		["THROWS", "%d" % PlayerStats.value("throws")],
		["ACCURACY", "%d%%" % roundi(PlayerStats.accuracy() * 100.0)],
		["HEADSHOTS", "%d" % PlayerStats.value("headshots")],
		["DAMAGE DEALT", "%d" % PlayerStats.value("damage")],
		["BIGGEST HIT", "%d" % PlayerStats.value("biggest_hit")],
		["SPECIALS USED", "%d" % PlayerStats.value("specials")],
		["CLIFF KNOCKOFFS", "%d" % PlayerStats.value("cliff_falls")],
		["TIME PLAYED", played],
	]


func _build_stats() -> void:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	var lines := stat_lines()
	# Thirteen tiles fill five columns with the fighters' row; the last two slots go to
	# the current streak and the favourite fighter.
	lines.append(["STREAK NOW", "%d" % PlayerStats.value("streak")])
	var favorite := PlayerStats.favorite_fighter()
	var favorite_name := "-"
	for roster_path in MatchSetup.ROSTER:
		var data := load(roster_path) as CharacterData
		if data != null and data.fighter_id == favorite:
			favorite_name = data.display_name
	lines.append(["FAVORITE", favorite_name])
	for line in lines:
		grid.add_child(_stat_tile(line[0], line[1]))
	var fighters := HBoxContainer.new()
	fighters.add_theme_constant_override("separation", 8)
	_body.add_child(fighters)
	for index in MatchSetup.ROSTER.size():
		var data := MatchSetup.load_character(index)
		# Locked fighters stay a surprise.
		if data != null and MatchSetup.is_unlocked(index):
			fighters.add_child(_fighter_tile(data))


func _stat_tile(label_text: String, value_text: String) -> Control:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(0, 60 if _compact else 70)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.2, 0.23, 0.34)
	box.border_color = Color(0.32, 0.36, 0.5)
	box.set_border_width_all(2)
	box.set_corner_radius_all(12)
	box.set_content_margin_all(6)
	tile.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", -2)
	tile.add_child(column)
	var value := Label.new()
	value.text = value_text
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.clip_text = true
	# Words (the favourite fighter) get a smaller size than numbers so they fit.
	var big := 22 if _compact else 26
	CartoonStyle.style_label(value, big if value_text.length() <= 7 else int(big * 0.72), GOLD, 5)
	column.add_child(value)
	var label := Label.new()
	label.text = label_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(label, 11 if _compact else 12, Color(0.78, 0.82, 0.92))
	column.add_child(label)
	return tile


## A fighter's head with how many matches they were played in and won.
func _fighter_tile(data: CharacterData) -> Control:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(0, 66 if _compact else 76)
	var box := StyleBoxFlat.new()
	box.bg_color = data.accent_color.darkened(0.45)
	box.border_color = data.accent_color
	box.set_border_width_all(3)
	box.set_corner_radius_all(12)
	box.content_margin_left = 62 if _compact else 70
	box.content_margin_right = 6
	tile.add_theme_stylebox_override("panel", box)
	var face := FighterArt.new()
	face.character = data
	tile.add_child(face)
	tile.resized.connect(func() -> void:
		var fit := (tile.size.y - 8.0) / 64.0
		face.scale = Vector2.ONE * fit
		face.position = Vector2(34.0 * fit + 4.0, 4.0 + 146.0 * fit))
	tile.clip_contents = true
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	tile.add_child(column)
	var name_label := Label.new()
	name_label.text = data.display_name
	name_label.clip_text = true
	CartoonStyle.style_label(name_label, 14 if _compact else 16, Color.WHITE, 4)
	column.add_child(name_label)
	var record := Label.new()
	var played := int(PlayerStats.value("played:" + data.fighter_id))
	var won := int(PlayerStats.value("won:" + data.fighter_id))
	record.text = "%d played  |  %d won" % [played, won]
	CartoonStyle.style_label(record, 12 if _compact else 13, Color(0.85, 0.88, 0.95))
	column.add_child(record)
	return tile


func _entry_tile(entry: Dictionary) -> Control:
	var id: String = entry["id"]
	var earned := Achievements.is_unlocked(id)
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(0, 78 if _compact else 88)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.22, 0.25, 0.36) if earned else Color(0.17, 0.19, 0.27)
	box.border_color = GOLD if earned else Color(0.3, 0.33, 0.45)
	box.set_border_width_all(3)
	box.set_corner_radius_all(14)
	box.content_margin_left = 64
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	tile.add_theme_stylebox_override("panel", box)
	tile.draw.connect(func() -> void: AchievementToast.draw_trophy(tile, Vector2(34, tile.size.y * 0.5), 30.0, earned))
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 0)
	tile.add_child(text)
	var name_label := Label.new()
	name_label.text = str(entry["name"])
	CartoonStyle.style_label(name_label, 16 if _compact else 18, Color.WHITE if earned else Color(0.75, 0.78, 0.86), 4)
	text.add_child(name_label)
	var how := Label.new()
	how.text = str(entry["text"])
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	CartoonStyle.style_label(how, 12 if _compact else 14, Color(0.82, 0.85, 0.92) if earned else Color(0.6, 0.63, 0.72))
	text.add_child(how)
	var goal := Achievements.goal(id)
	if goal > 1:
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = goal
		bar.value = Achievements.progress(id)
		bar.custom_minimum_size = Vector2(0, 8)
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.08, 0.09, 0.14)
		back.set_corner_radius_all(4)
		var fill := StyleBoxFlat.new()
		fill.bg_color = GOLD
		fill.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", back)
		bar.add_theme_stylebox_override("fill", fill)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		var count := Label.new()
		count.text = "%d/%d" % [Achievements.progress(id), goal]
		CartoonStyle.style_label(count, 12, Color(0.85, 0.88, 0.95))
		row.add_child(count)
		text.add_child(row)
	return tile


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	queue_free()
