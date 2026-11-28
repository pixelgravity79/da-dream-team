class_name CharacterSelect
extends Control
## Four-fighter select. Player 1 and Player 2 each take a roster fighter
## (human or CPU), then the arena starts with that pairing.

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


func _ready() -> void:
	player_one_index = clampi(MatchSetup.player_one_index, 0, MatchSetup.ROSTER.size() - 1)
	player_two_index = clampi(MatchSetup.player_two_index, 0, MatchSetup.ROSTER.size() - 1)
	player_one_is_ai = MatchSetup.player_one_is_ai
	player_two_is_ai = MatchSetup.player_two_is_ai
	if player_one_index == player_two_index:
		player_two_index = (player_one_index + 1) % MatchSetup.ROSTER.size()
	for path in MatchSetup.ROSTER:
		var data := load(path) as CharacterData
		if data != null:
			_characters.append(data)
	_build()
	_refresh()


func assign_roster_index(index: int) -> void:
	if index < 0 or index >= _characters.size():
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
	_active_slot = clampi(slot, 0, 1)
	_refresh()


func set_player_ai(slot: int, ai: bool) -> void:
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
	if size.x < 2.0 or size.y < 2.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.51, 0.8, 0.98))
	draw_circle(Vector2(size.x * 0.86, 74), 54, Color(1, 0.95, 0.7, 0.45))
	draw_circle(Vector2(size.x * 0.86, 74), 40, Color(1, 0.88, 0.38))
	_cloud(Vector2(size.x * 0.16, 92), 1.0)
	_cloud(Vector2(size.x * 0.4, 58), 0.72)
	_cloud(Vector2(size.x * 0.62, 108), 0.84)
	var ground_y := size.y - 72.0
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, ground_y),
		Vector2(size.x * 0.16, ground_y - 34),
		Vector2(size.x * 0.34, ground_y),
	]), Color(0.36, 0.76, 0.4))
	draw_colored_polygon(PackedVector2Array([
		Vector2(size.x * 0.7, ground_y),
		Vector2(size.x * 0.84, ground_y - 26),
		Vector2(size.x, ground_y),
	]), Color(0.36, 0.76, 0.4))
	draw_rect(Rect2(0, ground_y, size.x, size.y - ground_y), Color(0.28, 0.66, 0.33))
	draw_rect(Rect2(0, ground_y, size.x, 10), Color(0.18, 0.48, 0.24))


func _cloud(at: Vector2, scale: float) -> void:
	var color := Color(1, 1, 1, 0.94)
	draw_circle(at, 24 * scale, color)
	draw_circle(at + Vector2(26 * scale, 6 * scale), 18 * scale, color)
	draw_circle(at + Vector2(-22 * scale, 8 * scale), 15 * scale, color)


func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.offset_left = 28
	margin.offset_top = 18
	margin.offset_right = -28
	margin.offset_bottom = -18
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)

	var title := Label.new()
	title.text = "ARC CLASH"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(title, 46, Color.WHITE, 10)
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Pick two fighters. Drag to aim once the duel starts."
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
		card.custom_minimum_size = Vector2(180, 300)
		row.add_child(card)
		card.setup(index, _characters[index])
		card.chosen.connect(assign_roster_index)
		_cards.append(card)

	_fight_button = Button.new()
	_fight_button.text = "FIGHT!"
	_fight_button.custom_minimum_size = Vector2(0, 58)
	CartoonStyle.style_button(_fight_button, Color(0.93, 0.28, 0.24), INK, Color.WHITE, 28, 18)
	_fight_button.pressed.connect(_on_fight_pressed)
	column.add_child(_fight_button)


func _make_slot(slot: int) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 108)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 2)
	panel.add_child(inner)

	var header := Button.new()
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.pressed.connect(set_active_slot.bind(slot))
	inner.add_child(header)

	var name_label := Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	CartoonStyle.style_label(name_label, 20, INK)
	inner.add_child(name_label)

	var detail := Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size = Vector2(0, 36)
	CartoonStyle.style_label(detail, 13, Color(0.22, 0.26, 0.34))
	inner.add_child(detail)

	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 8)
	toggles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(toggles)
	var human := Button.new()
	human.text = "Human"
	human.custom_minimum_size = Vector2(96, 34)
	human.pressed.connect(set_player_ai.bind(slot, false))
	var cpu := Button.new()
	cpu.text = "CPU"
	cpu.custom_minimum_size = Vector2(96, 34)
	cpu.pressed.connect(set_player_ai.bind(slot, true))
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


func _fill_slot(slot: int, header: Button, name_label: Label, detail: Label, human: Button, cpu: Button, index: int, ai: bool) -> void:
	if header == null or index < 0 or index >= _characters.size():
		return
	var data := _characters[index]
	var picking := _active_slot == slot
	var accent := P1_COLOR if slot == 0 else P2_COLOR
	var picking_suffix := "  |  PICKING" if picking else ""
	header.text = "PLAYER %d%s" % [slot + 1, picking_suffix]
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
	var panel := header.get_parent().get_parent() as PanelContainer
	if panel != null:
		panel.add_theme_stylebox_override("panel", CartoonStyle.panel(Color(0.97, 0.98, 1, 0.94), accent if picking else INK, 16, 5 if picking else 3))


func _on_fight_pressed() -> void:
	commit_selection()
	get_tree().change_scene_to_file(MatchSetup.ARENA_SCENE)
