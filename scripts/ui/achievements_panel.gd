class_name AchievementsPanel
extends Control
## The list of achievements, over the select screen: a trophy per achievement (gold
## when earned), its name and how to earn it, and progress for the multi-step ones.
## Closes with the X button, a click outside the card, or Escape.

const INK := Color(0.08, 0.1, 0.16, 1)
const GOLD := Color(1.0, 0.82, 0.2)

var _compact := false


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
	var title := Label.new()
	title.text = "ACHIEVEMENTS"
	CartoonStyle.style_label(title, 26 if _compact else 32, GOLD, 8)
	header.add_child(title)
	var count := Label.new()
	count.text = "%d / %d" % [Achievements.unlocked_count(), Achievements.LIST.size()]
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(count, 18 if _compact else 20, Color.WHITE, 4)
	header.add_child(count)
	var close_button := Button.new()
	close_button.text = "X"
	close_button.custom_minimum_size = Vector2(48, 44)
	CartoonStyle.style_button(close_button, Color(0.93, 0.3, 0.26), INK, Color.WHITE, 20, 12)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	column.add_child(grid)
	for entry in Achievements.LIST:
		grid.add_child(_entry_tile(entry))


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
