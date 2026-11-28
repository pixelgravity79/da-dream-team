class_name CartoonStyle
extends RefCounted
## Shared flat-cartoon panel, button and label styling.


static func panel(bg: Color, border: Color = Color(0.08, 0.1, 0.16, 1), radius: int = 16, border_width: int = 4) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(12)
	box.shadow_color = Color(0.05, 0.08, 0.12, 0.22)
	box.shadow_size = 5
	box.shadow_offset = Vector2(0, 3)
	return box


static func style_button(button: Button, bg: Color, border: Color, font_color: Color, font_size: int = 20, radius: int = 16) -> void:
	button.add_theme_stylebox_override("normal", panel(bg, border, radius))
	button.add_theme_stylebox_override("hover", panel(bg.lightened(0.08), border, radius))
	button.add_theme_stylebox_override("pressed", panel(bg.darkened(0.06), border, radius))
	button.add_theme_stylebox_override("focus", panel(bg, border.lightened(0.2), radius, 5))
	button.add_theme_stylebox_override("disabled", panel(Color(bg, 0.45), Color(border, 0.4), radius))
	button.add_theme_color_override("font_color", font_color)
	button.add_theme_color_override("font_hover_color", font_color)
	button.add_theme_color_override("font_pressed_color", font_color)
	button.add_theme_color_override("font_focus_color", font_color)
	button.add_theme_color_override("font_disabled_color", Color(font_color, 0.55))
	button.add_theme_font_size_override("font_size", font_size)


static func style_label(label: Label, size: int, color: Color, outline: int = 0) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if outline > 0:
		label.add_theme_color_override("font_outline_color", Color(0.08, 0.1, 0.16))
		label.add_theme_constant_override("outline_size", outline)


static func ignore_pointer(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		ignore_pointer(child)
