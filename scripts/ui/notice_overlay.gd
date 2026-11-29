class_name NoticeOverlay
extends CanvasLayer
## A modal message with one button, e.g. "The other player left."

signal confirmed

const INK := Color(0.08, 0.1, 0.16)

var message_label: Label


static func show_notice(parent: Node, message: String, button_text: String = "OK") -> NoticeOverlay:
	var overlay := NoticeOverlay.new()
	overlay.layer = 60
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(overlay)
	overlay._build(message, button_text)
	return overlay


func _build(message: String, button_text: String) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.09, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 0)
	panel.add_theme_stylebox_override("panel", CartoonStyle.panel(Color(0.97, 0.98, 1.0), INK, 20, 5))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)
	message_label = Label.new()
	message_label.text = message
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.custom_minimum_size = Vector2(380, 0)
	CartoonStyle.style_label(message_label, 22, INK)
	column.add_child(message_label)
	var ok := Button.new()
	ok.text = button_text
	ok.custom_minimum_size = Vector2(0, 54)
	CartoonStyle.style_button(ok, Color(0.95, 0.78, 0.22), INK, INK, 22, 16)
	ok.pressed.connect(_on_ok)
	column.add_child(ok)


func _on_ok() -> void:
	confirmed.emit()
	queue_free()
