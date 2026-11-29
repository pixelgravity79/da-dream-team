class_name BattleHud
extends Control
## Match chrome: fighter plates, turn banner, and the end-of-match actions.
##
## Plates and the banner ignore the pointer. The result overlay is hidden during play
## and only accepts clicks once the match is over.

class Plate extends RefCounted:
	var root: PanelContainer
	var name_label: Label
	var hp_label: Label
	var bar: ProgressBar
	var stripe: ColorRect


@export var turn_manager: TurnManager

var _plates: Array[Plate] = []
var _fighters: Array[Fighter] = []
var _banner: Label
var _banner_age: float = 10.0
var _result_layer: Control
var _result_title: Label
## Phone layout (DeviceProfile.compact_ui): narrower plates that fit beside the wind pill.
var _compact := false


func _ready() -> void:
	_compact = DeviceProfile.compact_ui()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resolve_turn_manager()
	_build_plates()
	_build_banner()
	_build_result()
	CartoonStyle.ignore_pointer(self)
	if turn_manager != null:
		turn_manager.match_started.connect(_on_match_started)
		turn_manager.turn_started.connect(_on_turn_started)
		turn_manager.match_over.connect(_on_match_over)
		turn_manager.state_changed.connect(_on_state_changed)
		if not turn_manager.fighters.is_empty():
			_bind_roster(turn_manager.fighters)


func _process(delta: float) -> void:
	_banner_age += delta
	if _banner == null:
		return
	var alpha := 1.0 - smoothstep(1.2, 1.75, _banner_age)
	_banner.modulate.a = clampf(alpha, 0.0, 1.0)
	_banner.visible = alpha > 0.04


func _build_plates() -> void:
	_plates.append(_make_plate(false))
	_plates.append(_make_plate(true))


func _make_plate(align_right: bool) -> Plate:
	var plate := Plate.new()
	var root := PanelContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_stylebox_override("panel", CartoonStyle.panel(Color(0.1, 0.14, 0.22, 0.9), Color(0.95, 0.96, 1, 0.75), 14, 4))
	var edge := 12.0 if _compact else 16.0
	var width := 262.0 if _compact else 344.0
	if align_right:
		root.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		root.offset_left = -edge - width
		root.offset_right = -edge
	else:
		root.set_anchors_preset(Control.PRESET_TOP_LEFT)
		root.offset_left = edge
		root.offset_right = edge + width
	root.offset_top = 10.0 if _compact else 14.0
	root.offset_bottom = root.offset_top + (78.0 if _compact else 82.0)
	add_child(root)
	plate.root = root

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 8)
	root.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	margin.add_child(column)

	plate.stripe = ColorRect.new()
	plate.stripe.custom_minimum_size = Vector2(0, 6)
	plate.stripe.color = Color(0.95, 0.45, 0.2)
	column.add_child(plate.stripe)

	plate.name_label = Label.new()
	plate.name_label.text = "Fighter"
	plate.name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if align_right else HORIZONTAL_ALIGNMENT_LEFT
	CartoonStyle.style_label(plate.name_label, 17 if _compact else 18, Color.WHITE, 5)
	column.add_child(plate.name_label)

	plate.hp_label = Label.new()
	plate.hp_label.text = "100"
	plate.hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if align_right else HORIZONTAL_ALIGNMENT_LEFT
	CartoonStyle.style_label(plate.hp_label, 13, Color(0.85, 0.9, 0.95), 3)
	column.add_child(plate.hp_label)

	plate.bar = ProgressBar.new()
	plate.bar.min_value = 0.0
	plate.bar.max_value = 100.0
	plate.bar.value = 100.0
	plate.bar.show_percentage = false
	plate.bar.custom_minimum_size = Vector2(0, 14)
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.04, 0.05, 0.08, 0.9)
	background.set_corner_radius_all(6)
	plate.bar.add_theme_stylebox_override("background", background)
	_set_bar_color(plate.bar, Color(0.38, 0.84, 0.42))
	column.add_child(plate.bar)
	return plate


func _build_banner() -> void:
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -340.0
	_banner.offset_right = 340.0
	_banner.offset_top = 92.0 if _compact else 102.0
	_banner.offset_bottom = _banner.offset_top + 44.0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.text = ""
	CartoonStyle.style_label(_banner, 26, Color.WHITE, 7)
	add_child(_banner)


func _build_result() -> void:
	_result_layer = Control.new()
	_result_layer.name = "ResultLayer"
	_result_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_layer.visible = false
	_result_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.05, 0.08, 0.14, 0.58)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_layer.add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -260.0
	panel.offset_right = 260.0
	panel.offset_top = -150.0
	panel.offset_bottom = 150.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", CartoonStyle.panel(Color(0.97, 0.98, 1), Color(0.1, 0.12, 0.16), 22, 6))
	_result_layer.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(column)

	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.text = "DRAW!"
	CartoonStyle.style_label(_result_title, 36, Color(0.12, 0.14, 0.2))
	column.add_child(_result_title)

	var blurb := Label.new()
	blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blurb.text = "Rematch keeps this pairing."
	CartoonStyle.style_label(blurb, 15, Color(0.28, 0.32, 0.4))
	column.add_child(blurb)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var rematch := Button.new()
	rematch.text = "Rematch"
	rematch.custom_minimum_size = Vector2(180, 52)
	CartoonStyle.style_button(rematch, Color(0.95, 0.78, 0.22), Color(0.1, 0.12, 0.16), Color(0.12, 0.14, 0.2), 20, 14)
	rematch.pressed.connect(_on_rematch_pressed)
	row.add_child(rematch)
	var change := Button.new()
	change.text = "Change Fighters"
	change.custom_minimum_size = Vector2(200, 52)
	CartoonStyle.style_button(change, Color(0.93, 0.3, 0.26), Color(0.1, 0.12, 0.16), Color.WHITE, 18, 14)
	change.pressed.connect(_on_change_pressed)
	row.add_child(change)

	# The HUD canvas is still entering the tree here, so the overlay is attached on the next idle frame.
	_attach_result_layer.call_deferred()


func _attach_result_layer() -> void:
	if _result_layer == null:
		return
	var canvas := get_parent()
	if canvas != null and _result_layer.get_parent() != canvas:
		canvas.add_child(_result_layer)
	_result_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_layer.offset_left = 0.0
	_result_layer.offset_top = 0.0
	_result_layer.offset_right = 0.0
	_result_layer.offset_bottom = 0.0


func _on_match_started(roster: Array) -> void:
	if _result_layer != null:
		_result_layer.visible = false
	_bind_roster(roster)


func _on_turn_started(fighter: Fighter, turn_number: int) -> void:
	if _banner == null or fighter == null or fighter.character_data == null:
		_refresh_plates()
		return
	var who := fighter.character_data.display_name
	_banner.text = "Turn %d  |  %s%s" % [turn_number, who, _who_suffix(fighter, "  (%s)")]
	if turn_number == 1:
		_banner.text = "%s%s goes first!" % [who, _who_suffix(fighter, " (%s)")]
	_banner_age = 0.0
	_banner.visible = true
	_refresh_plates()


## "CPU" for the computer; in a two-device match, "YOU" marks this device's fighter.
func _who_suffix(fighter: Fighter, pattern: String) -> String:
	if fighter.is_ai_controlled:
		return pattern % "CPU"
	var online := _fighters.any(func(f: Fighter) -> bool: return is_instance_valid(f) and f.is_network_controlled)
	if online and not fighter.is_network_controlled:
		return pattern % "YOU"
	return ""


func _on_state_changed(_previous: int, _next: int) -> void:
	_refresh_plates()


func _on_match_over(winner: Fighter) -> void:
	_refresh_plates()
	if _result_layer == null or _result_title == null:
		return
	if winner == null or winner.character_data == null:
		_result_title.text = "DRAW!"
	else:
		_result_title.text = "%s WINS!" % winner.character_data.display_name.to_upper()
	_result_layer.visible = true


func _on_fighter_damaged(_fighter: Fighter, _amount: float, _zone: String, _remaining: float) -> void:
	_refresh_plates()


func _bind_roster(roster: Array) -> void:
	_fighters.clear()
	for entry in roster:
		var fighter := entry as Fighter
		if fighter == null:
			continue
		_fighters.append(fighter)
		if not fighter.damaged.is_connected(_on_fighter_damaged):
			fighter.damaged.connect(_on_fighter_damaged)
	_refresh_plates()


func _refresh_plates() -> void:
	for index in _plates.size():
		var plate := _plates[index]
		if index >= _fighters.size() or not is_instance_valid(_fighters[index]):
			plate.root.visible = false
			continue
		plate.root.visible = true
		var fighter := _fighters[index]
		var data := fighter.character_data
		if data == null:
			continue
		var active := turn_manager != null and turn_manager.current_fighter == fighter and turn_manager.is_match_running()
		plate.name_label.text = data.display_name + _who_suffix(fighter, "  %s")
		plate.name_label.add_theme_color_override("font_color", Color(1, 0.86, 0.35) if active else Color.WHITE)
		var max_hp := maxf(fighter.max_hp, 1.0)
		plate.hp_label.text = "%d / %d" % [int(round(fighter.current_hp)), int(round(max_hp))]
		plate.bar.max_value = max_hp
		plate.bar.value = fighter.current_hp
		plate.stripe.color = data.accent_color
		var ratio := fighter.current_hp / max_hp
		var fill := Color(0.38, 0.84, 0.42)
		if fighter.is_defeated():
			fill = Color(0.4, 0.42, 0.46)
			plate.name_label.modulate = Color(0.7, 0.7, 0.72)
		else:
			plate.name_label.modulate = Color.WHITE
			if ratio < 0.35:
				fill = Color(0.92, 0.32, 0.28)
			elif ratio < 0.6:
				fill = Color(0.95, 0.72, 0.28)
		_set_bar_color(plate.bar, fill)


func _set_bar_color(bar: ProgressBar, color: Color) -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", fill)


func _on_rematch_pressed() -> void:
	if _result_layer != null:
		_result_layer.visible = false
	if owner != null and owner.has_method("rematch"):
		owner.call_deferred("rematch")


func _on_change_pressed() -> void:
	if owner != null and owner.has_method("leave_to_select"):
		owner.call_deferred("leave_to_select")


func _resolve_turn_manager() -> void:
	if turn_manager != null:
		return
	var node: Node = self
	while node != null:
		var found := node.get_node_or_null("TurnManager") as TurnManager
		if found != null:
			turn_manager = found
			return
		node = node.get_parent()
