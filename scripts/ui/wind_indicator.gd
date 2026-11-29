class_name WindIndicator
extends Control
## Turn wind sign: an arrow for direction and strength (no numbers). Positive wind blows right. Ignores the pointer so flight taps pass through.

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


## Arrow tilt for the lightest wind (degrees below horizontal); full wind flies level.
const MAX_DROOP_DEGREES := 30.0


func _draw() -> void:
	if _panel_style != null:
		_panel_style.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	if level == 0:
		return
	var arrow := arrow_for(level)
	var tail: Vector2 = arrow["tail"]
	var head: Vector2 = arrow["head"]
	var along := (head - tail).normalized()
	var across := along.orthogonal()
	var head_length: float = arrow["head_length"]
	var base := head - along * head_length
	var tip := PackedVector2Array([head, base + across * head_length * 0.75, base - across * head_length * 0.75])
	var tint := Color(1.0, 0.86, 0.45) if level > 0 else Color(0.75, 0.9, 1.0)
	var ink := Color(0.05, 0.07, 0.1, 0.9)
	var width: float = arrow["width"]
	draw_line(tail, base, ink, width + 4.0, true)
	var outline := tip.duplicate()
	outline.append(tip[0])
	draw_colored_polygon(tip, tint)
	draw_polyline(outline, ink, 3.0, true)
	draw_line(tail, base + along * 1.5, tint, width, true)
	draw_circle(tail, width * 0.5 + 2.0, ink, true, -1, true)
	draw_circle(tail, width * 0.5, tint, true, -1, true)


## The wind arrow for `wind_level` in this pill: it points the way the wind blows, grows
## longer and thicker with strength, and droops in a light wind like a windsock, flying
## level at full strength. Keys: tail, head (pill space), length, tilt (radians below
## horizontal), width, head_length.
func arrow_for(wind_level: int) -> Dictionary:
	var levels := 10
	if turn_manager != null and turn_manager.wind_system != null:
		levels = maxi(turn_manager.wind_system.levels, 1)
	var fraction := clampf(absf(float(wind_level)) / float(levels), 0.0, 1.0)
	var dir := 1.0 if wind_level >= 0 else -1.0
	var tilt := deg_to_rad(lerpf(MAX_DROOP_DEGREES, 0.0, fraction))
	var length := lerpf(size.x * 0.16, size.x * 0.48, fraction)
	var tail := Vector2(size.x * (0.4 if dir > 0.0 else 0.6), size.y * lerpf(0.3, 0.5, fraction))
	return {
		"tail": tail,
		"head": tail + Vector2(cos(tilt) * dir, sin(tilt)) * length,
		"length": length,
		"tilt": tilt,
		"width": lerpf(4.0, 9.0, fraction),
		"head_length": lerpf(12.0, 22.0, fraction),
	}


func _on_wind_changed(next_strength: float, next_level: int) -> void:
	strength = next_strength
	level = next_level
	if readout == null:
		return
	# No numbers: "WIND" sits on the side the arrow comes from, and the arrow shows the rest.
	readout.offset_left = 18.0
	readout.offset_right = -18.0
	if level == 0:
		readout.text = "CALM"
		readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_panel_style = CartoonStyle.panel(Color(0.14, 0.2, 0.3, 0.9), Color(0.9, 0.94, 1, 0.8), 18, 4)
	else:
		readout.text = "WIND"
		readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if level > 0 else HORIZONTAL_ALIGNMENT_RIGHT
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
