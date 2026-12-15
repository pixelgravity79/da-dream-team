class_name CartoonStyle
extends RefCounted
## Shared flat-cartoon panel, button and label styling.

## Player 1 and Player 2 colours, used across the menus.
const VERSUS_P1 := Color(0.98, 0.45, 0.14, 1)
const VERSUS_P2 := Color(0.22, 0.52, 1.0, 1)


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


## The menu screens' sky, sun, clouds and grassy hills, drawn on `item` over `size`.
static func draw_backdrop(item: CanvasItem, size: Vector2) -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	item.draw_rect(Rect2(Vector2.ZERO, size), Color(0.51, 0.8, 0.98))
	item.draw_circle(Vector2(size.x * 0.86, 74), 54, Color(1, 0.95, 0.7, 0.45))
	item.draw_circle(Vector2(size.x * 0.86, 74), 40, Color(1, 0.88, 0.38))
	_backdrop_cloud(item, Vector2(size.x * 0.16, 92), 1.0)
	_backdrop_cloud(item, Vector2(size.x * 0.4, 58), 0.72)
	_backdrop_cloud(item, Vector2(size.x * 0.62, 108), 0.84)
	var ground_y := size.y - 72.0
	Smooth.fill(item, PackedVector2Array([
		Vector2(0, ground_y),
		Vector2(size.x * 0.16, ground_y - 34),
		Vector2(size.x * 0.34, ground_y),
	]), Color(0.36, 0.76, 0.4))
	Smooth.fill(item, PackedVector2Array([
		Vector2(size.x * 0.7, ground_y),
		Vector2(size.x * 0.84, ground_y - 26),
		Vector2(size.x, ground_y),
	]), Color(0.36, 0.76, 0.4))
	item.draw_rect(Rect2(0, ground_y, size.x, size.y - ground_y), Color(0.28, 0.66, 0.33))
	item.draw_rect(Rect2(0, ground_y, size.x, 10), Color(0.18, 0.48, 0.24))


static func _backdrop_cloud(item: CanvasItem, at: Vector2, scale: float) -> void:
	var color := Color(1, 1, 1, 0.94)
	item.draw_circle(at, 24 * scale, color)
	item.draw_circle(at + Vector2(26 * scale, 6 * scale), 18 * scale, color)
	item.draw_circle(at + Vector2(-22 * scale, 8 * scale), 15 * scale, color)


## Player 1's orange half and Player 2's blue half split by a white slash, with speed
## lines rushing toward the middle. The slash leans by `lean_share` of the height and
## starts `slash_top` of the way down (under the title); an upright picture leans it less.
static func draw_versus_backdrop(item: CanvasItem, view: Vector2, time: float, lean_share: float = 0.12, slash_top: float = 0.14) -> void:
	if view.x < 2.0 or view.y < 2.0:
		return
	var mid := view.x * 0.5
	var lean := view.y * lean_share
	var p1_top := VERSUS_P1.lightened(0.18)
	var p1_bottom := VERSUS_P1.darkened(0.35)
	var p2_top := VERSUS_P2.lightened(0.18)
	var p2_bottom := VERSUS_P2.darkened(0.4)
	# All of it goes out as one batched draw (it is redrawn every frame for the speed lines).
	var own_batch := Smooth._batch_of(item) == null
	if own_batch:
		Smooth.begin(item)
	Smooth.fill_colors(item, PackedVector2Array([
		Vector2(0, 0), Vector2(mid + lean, 0), Vector2(mid - lean, view.y), Vector2(0, view.y),
	]), PackedColorArray([p1_top, p1_top, p1_bottom, p1_bottom]))
	Smooth.fill_colors(item, PackedVector2Array([
		Vector2(mid + lean, 0), Vector2(view.x, 0), Vector2(view.x, view.y), Vector2(mid - lean, view.y),
	]), PackedColorArray([p2_top, p2_top, p2_bottom, p2_bottom]))
	# Big soft rings behind each side.
	for ring in 5:
		var radius := view.y * (0.25 + 0.17 * ring)
		Smooth.band(item, Vector2(view.x * 0.22, view.y * 0.48), radius - 9.0, radius + 9.0, Color(1, 1, 1, 0.05))
		Smooth.band(item, Vector2(view.x * 0.78, view.y * 0.48), radius - 9.0, radius + 9.0, Color(1, 1, 1, 0.05))
	# Speed lines rushing in from each edge.
	for i in 16:
		var y := view.y * (0.04 + 0.06 * i)
		var length := 80.0 + 60.0 * float((i * 7) % 5)
		var run := fmod(time * (160.0 + 23.0 * (i % 4)) + i * 211.0, mid + length)
		var color := Color(1, 1, 1, 0.1)
		Smooth.fill_flat(item, PackedVector2Array([Vector2(run - length, y - 1.5), Vector2(run, y - 1.5), Vector2(run, y + 1.5), Vector2(run - length, y + 1.5)]), color)
		var x2 := view.x - run
		Smooth.fill_flat(item, PackedVector2Array([Vector2(x2, y + 12.5), Vector2(x2 + length, y + 12.5), Vector2(x2 + length, y + 15.5), Vector2(x2, y + 15.5)]), color)
	# The slash down the middle, starting under the title.
	var top := view.y * slash_top
	var at_top := lerpf(mid + lean, mid - lean, top / view.y)
	Smooth.fill(item, PackedVector2Array([
		Vector2(at_top - 9, top), Vector2(at_top + 9, top), Vector2(mid - lean + 9, view.y), Vector2(mid - lean - 9, view.y),
	]), Color(0.08, 0.1, 0.16, 0.85))
	Smooth.fill(item, PackedVector2Array([
		Vector2(at_top - 4, top), Vector2(at_top + 4, top), Vector2(mid - lean + 4, view.y), Vector2(mid - lean - 4, view.y),
	]), Color(1, 1, 1, 0.9))
	if own_batch:
		Smooth.end(item)
