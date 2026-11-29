class_name WindIndicator
extends Control
## Turn wind readout. Positive wind blows right. Ignores the pointer so flight taps pass through.

@export var turn_manager: TurnManager

var readout: Label
var level: int = 0
var strength: float = 0.0

var _panel_style: StyleBoxFlat


var _compact := false


func _ready() -> void:
	# Phones (DeviceProfile.compact_ui) get a narrower pill so the fighter plates fit beside it.
	_compact = DeviceProfile.compact_ui()
	var half_width := 180.0 if _compact else 220.0
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -half_width
	offset_right = half_width
	offset_top = 10.0 if _compact else 12.0
	offset_bottom = 74.0 if _compact else 86.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(half_width * 2.0, offset_bottom - offset_top)
	_resolve_turn_manager()
	_build()
	if turn_manager != null and turn_manager.wind_system != null:
		var wind := turn_manager.wind_system
		if not wind.wind_changed.is_connected(_on_wind_changed):
			wind.wind_changed.connect(_on_wind_changed)
		_on_wind_changed(wind.strength, wind.level)


func _build() -> void:
	_panel_style = CartoonStyle.panel(Color(0.12, 0.18, 0.28, 0.9), Color(0.95, 0.97, 1, 0.85), 18, 4)
	readout = Label.new()
	readout.set_anchors_preset(Control.PRESET_FULL_RECT)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	readout.text = "CALM"
	CartoonStyle.style_label(readout, 22 if _compact else 26, Color.WHITE, 6)
	add_child(readout)
	CartoonStyle.ignore_pointer(self)


func _draw() -> void:
	if _panel_style != null:
		_panel_style.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	if level == 0:
		return
	var dir := 1.0 if level > 0 else -1.0
	var count := clampi(int(ceil(float(absi(level)) / 2.0)), 1, 5)
	# Chevrons start just past the text, so they never overlap it at any pill width.
	var text_half := readout.get_minimum_size().x * 0.5
	var start := size.x * 0.5 + dir * (text_half + 18.0)
	var step := 14.0 if _compact else 16.0
	var tint := Color(1.0, 0.86, 0.45) if level > 0 else Color(0.75, 0.9, 1.0)
	for i in count:
		_chevron(Vector2(start + dir * float(i) * step, size.y * 0.5), dir, tint)


func _chevron(center: Vector2, dir: float, color: Color) -> void:
	var tip := center + Vector2(dir * 9.0, 0.0)
	var tail := center - Vector2(dir * 5.0, 0.0)
	var points := PackedVector2Array([
		tip,
		tail + Vector2(0, -8),
		tail + Vector2(-dir * 3.5, 0),
		tail + Vector2(0, 8),
	])
	draw_colored_polygon(points, color)
	var outline := PackedVector2Array([points[0], points[1], points[2], points[3], points[0]])
	draw_polyline(outline, Color(0.05, 0.07, 0.1, 0.9), 1.5, true)


func _on_wind_changed(next_strength: float, next_level: int) -> void:
	strength = next_strength
	level = next_level
	if readout == null:
		return
	if level == 0:
		readout.text = "CALM"
		_panel_style = CartoonStyle.panel(Color(0.14, 0.2, 0.3, 0.9), Color(0.9, 0.94, 1, 0.8), 18, 4)
	else:
		var side := "RIGHT" if level > 0 else "LEFT"
		readout.text = "WIND %s %d" % [side, absi(level)]
		var bg := Color(0.75, 0.34, 0.14, 0.94) if level > 0 else Color(0.16, 0.4, 0.75, 0.94)
		_panel_style = CartoonStyle.panel(bg, Color(1, 1, 1, 0.9), 18, 4)
	queue_redraw()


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
