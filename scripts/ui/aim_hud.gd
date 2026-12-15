class_name AimHud
extends Control
## Angle and power readout for the current aim. The whole control ignores the pointer
## so a tap during flight still reaches TurnManager.

@export var turn_manager: TurnManager
@export var drag_aim: DragAimController

var _angle_label: Label
var _power_label: Label
## "+25% DMG" while the aim is steep enough for the high-throw bonus.
var _bonus_label: Label
var _hint_label: Label
var _power_row: HBoxContainer
var _power_bar: ProgressBar
var _panel: Panel
## Phone layout (DeviceProfile.compact_ui): narrower panel, smaller type.
var _compact := false


func _ready() -> void:
	_compact = DeviceProfile.compact_ui()
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	var half_width := 215.0 if _compact else 250.0
	offset_left = -half_width
	offset_right = half_width
	offset_top = _full_top()
	offset_bottom = -12.0 if _compact else -24.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resolve_nodes()
	_build()
	if turn_manager != null:
		turn_manager.aim_changed.connect(_on_aim_changed)
		turn_manager.state_changed.connect(_on_state_changed)
	_refresh()


## See-through while a fighter or the shot is behind the panel, so it never hides the
## action (a fighter standing low and central, a boss's player, a narrow screen).
const COVERING_ALPHA := 0.32
## A fighter's box in art space (feet at the origin), head to toe.
const FIGHTER_BOX := Rect2(-30, -150, 60, 154)


func _process(delta: float) -> void:
	_refresh_hint()
	var target := COVERING_ALPHA if visible and is_covering_action() else 1.0
	modulate.a = move_toward(modulate.a, target, delta * 5.0)


## True when a fighter, or the shot in the air, is behind the panel on screen.
func is_covering_action() -> bool:
	if turn_manager == null:
		return false
	var panel := get_global_transform_with_canvas() * Rect2(Vector2.ZERO, size)
	for fighter: Fighter in turn_manager.fighters:
		if not is_instance_valid(fighter) or not fighter.is_visible_in_tree():
			continue
		var on_screen := fighter.get_global_transform_with_canvas() * FIGHTER_BOX
		if panel.intersects(on_screen.abs()):
			return true
	var shot := turn_manager.get_focus_projectile()
	if shot != null and is_instance_valid(shot):
		var at := shot.get_global_transform_with_canvas().origin
		if panel.grow(12.0).has_point(at):
			return true
	return false


func _build() -> void:
	_panel = Panel.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_theme_stylebox_override("panel", CartoonStyle.panel(Color(0.1, 0.14, 0.22, 0.88), Color(0.95, 0.96, 1, 0.9), 18, 4))
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(column)

	_angle_label = Label.new()
	_angle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_angle_label.text = "ANGLE  45 deg"
	CartoonStyle.style_label(_angle_label, 26 if _compact else 32, Color.WHITE, 6)
	column.add_child(_angle_label)

	_power_row = HBoxContainer.new()
	_power_row.add_theme_constant_override("separation", 10)
	column.add_child(_power_row)

	_power_bar = ProgressBar.new()
	_power_bar.min_value = 0.0
	_power_bar.max_value = 100.0
	_power_bar.value = 60.0
	_power_bar.show_percentage = false
	_power_bar.custom_minimum_size = Vector2(0, 18 if _compact else 22)
	_power_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_power_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.07, 0.1, 0.9)
	bg.set_corner_radius_all(8)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.78, 0.22)
	fill.set_corner_radius_all(8)
	_power_bar.add_theme_stylebox_override("background", bg)
	_power_bar.add_theme_stylebox_override("fill", fill)
	_power_row.add_child(_power_bar)

	_power_label = Label.new()
	_power_label.text = "60%"
	_power_label.custom_minimum_size = Vector2(72, 0)
	_power_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(_power_label, 20 if _compact else 22, Color(1, 0.86, 0.35), 5)
	_power_row.add_child(_power_label)

	_bonus_label = Label.new()
	_bonus_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(_bonus_label, 16 if _compact else 18, Color(1, 0.55, 0.35), 4)
	_power_row.add_child(_bonus_label)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.text = _aim_prompt()
	CartoonStyle.style_label(_hint_label, 15 if _compact else 14, Color(0.9, 0.94, 1), 4)
	column.add_child(_hint_label)
	CartoonStyle.ignore_pointer(self)


func _on_aim_changed(_fighter: Fighter, _angle: float, _power: float) -> void:
	_refresh()


func _on_state_changed(_previous: int, _next: int) -> void:
	_refresh()


func _refresh() -> void:
	if _angle_label == null or turn_manager == null:
		return
	var aiming := turn_manager.state == TurnManager.State.AIMING
	var human_flight := turn_manager.state == TurnManager.State.IN_FLIGHT and turn_manager.is_locally_controlled(turn_manager.current_fighter)
	visible = aiming or human_flight
	if not visible:
		return
	var compact := human_flight
	_angle_label.visible = not compact
	if _power_row != null:
		_power_row.visible = not compact
	offset_top = (-66.0 if _compact else -78.0) if compact else _full_top()
	_angle_label.text = "ANGLE   %s" % _format_angle(turn_manager.aim_angle)
	var percent := roundi(turn_manager.aim_power * 100.0)
	_power_label.text = "%d%%" % percent
	var bonus := roundi((DamageCalculator.lob_multiplier(turn_manager.aim_angle) - 1.0) * 100.0)
	_bonus_label.text = "+%d%% DMG" % bonus
	_bonus_label.visible = bonus > 0
	_power_bar.value = float(percent)
	_refresh_hint()


func _refresh_hint() -> void:
	if _hint_label == null or turn_manager == null:
		return
	if turn_manager.state == TurnManager.State.IN_FLIGHT:
		var fighter := turn_manager.current_fighter
		if turn_manager.is_locally_controlled(fighter) and fighter.get_weapon() != null:
			_hint_label.text = WeaponLabels.tap_hint(fighter.get_weapon().special_type)
		else:
			_hint_label.text = ""
		return
	if turn_manager.state != TurnManager.State.AIMING:
		_hint_label.text = ""
		return
	if not turn_manager.is_accepting_aim():
		var remote := turn_manager.current_fighter != null and turn_manager.current_fighter.is_network_controlled
		_hint_label.text = "The other player is aiming" if remote else "CPU is lining up a shot"
		return
	if drag_aim != null and drag_aim.drag_active:
		if DragAimController.is_commit_drag(drag_aim.drag_screen, drag_aim.commit_drag_px):
			_hint_label.text = "Lift your finger to fire" if DeviceProfile.touch else "Release to fire"
		else:
			_hint_label.text = "Keep dragging to set power"
		return
	_hint_label.text = _aim_prompt()
	if turn_manager.wind_system != null and turn_manager.wind_system.level != 0:
		_hint_label.text = "Dots don't include the wind: aim into it!"


func _full_top() -> float:
	return -134.0 if _compact else -158.0


static func _aim_prompt() -> String:
	if DeviceProfile.touch:
		return "Drag with your finger to aim, lift to fire"
	return "Click and drag to aim, release to fire"


func _format_angle(angle: float) -> String:
	var direction := Vector2.from_angle(angle)
	var elevation := roundi(rad_to_deg(atan2(-direction.y, absf(direction.x))))
	var side := "RIGHT" if direction.x >= 0.0 else "LEFT"
	return "%s  %d deg" % [side, elevation]


func _resolve_nodes() -> void:
	var node: Node = self
	while node != null:
		if turn_manager == null:
			turn_manager = node.get_node_or_null("TurnManager") as TurnManager
		if drag_aim == null:
			drag_aim = node.get_node_or_null("DragAim") as DragAimController
		if turn_manager != null and drag_aim != null:
			return
		node = node.get_parent()
