class_name GameUI
extends RefCounted
## The game's shared menu pieces, so every overlay looks the same: a striped navy card
## with a glowing gold border, a title on a slanted ink ribbon, a round red close button
## and chunky buttons that press down into a thick ink edge.

const INK := Color(0.08, 0.1, 0.16, 1)
const GOLD := Color(1.0, 0.82, 0.2)
const NAVY := Color(0.12, 0.14, 0.23)
const SOFT := Color(0.82, 0.86, 0.95)
const RED := Color(0.93, 0.3, 0.26)


## The card's look. `glow` tints the border glow (gold by default).
static func card_style(glow: Color = GOLD, margin: int = 20) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = NAVY
	box.border_color = GOLD
	box.set_border_width_all(5)
	box.set_corner_radius_all(26)
	box.shadow_color = Color(glow, 0.4)
	box.shadow_size = 18
	box.content_margin_left = margin + 2
	box.content_margin_right = margin + 2
	box.content_margin_top = margin - 6
	box.content_margin_bottom = margin
	return box


## A PanelContainer card with faint diagonal stripes.
## Pop-ups open softly: the whole thing fades in while the card eases up from 94% size.
## Real time (it runs while the game is paused or in slow motion).
static func pop_in(root: CanvasItem, card: Control) -> Tween:
	root.modulate.a = 0.0
	_keep_centred_pivot(card)
	card.scale = Vector2.ONE * 0.94
	var tween := root.create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tween.tween_property(root, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	return tween


## ...and close softly: fading out while easing down a touch, then `then` runs (hide it,
## free it).
static func pop_out(root: CanvasItem, card: Control, then: Callable) -> Tween:
	_keep_centred_pivot(card)
	var tween := root.create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tween.tween_property(root, "modulate:a", 0.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(card, "scale", Vector2.ONE * 0.96, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(then)
	return tween


static func _keep_centred_pivot(card: Control) -> void:
	card.pivot_offset = card.size * 0.5
	if not card.resized.is_connected(_centre_pivot.bind(card)):
		card.resized.connect(_centre_pivot.bind(card))


static func _centre_pivot(card: Control) -> void:
	card.pivot_offset = card.size * 0.5


static func card(min_width: float, glow: Color = GOLD, margin: int = 20) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_width, 0)
	panel.add_theme_stylebox_override("panel", card_style(glow, margin))
	panel.draw.connect(draw_stripes.bind(panel))
	return panel


static func draw_stripes(panel: Control) -> void:
	var inner := PackedVector2Array([Vector2(8, 8), Vector2(panel.size.x - 8, 8), panel.size - Vector2(8, 8), Vector2(8, panel.size.y - 8)])
	var x := -panel.size.y
	while x < panel.size.x:
		var stripe := PackedVector2Array([
			Vector2(x, panel.size.y), Vector2(x + 22.0, panel.size.y),
			Vector2(x + 22.0 + panel.size.y * 0.5, 0), Vector2(x + panel.size.y * 0.5, 0),
		])
		for piece in Geometry2D.intersect_polygons(stripe, inner):
			Smooth.fill(panel, piece, Color(1, 1, 1, 0.035))
		x += 54.0


## A centred title on a slanted ink ribbon. Returns [row, label].
static func ribbon(text: String, font_size: int) -> Array:
	var row := CenterContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = INK
	box.border_color = GOLD
	box.set_border_width_all(3)
	box.set_corner_radius_all(10)
	box.skew = Vector2(-0.22, 0)
	box.content_margin_left = 34
	box.content_margin_right = 34
	box.content_margin_top = 2
	box.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", box)
	var label := Label.new()
	label.text = text
	CartoonStyle.style_label(label, font_size, GOLD, 8)
	panel.add_child(label)
	row.add_child(panel)
	return [row, label]


## A round red close button with a white X.
static func close_button() -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(48, 48)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.tooltip_text = "Close"
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.draw.connect(func() -> void:
		var c := button.size * 0.5
		button.draw_circle(c + Vector2(0, 3), 21.0, Color(0, 0, 0, 0.3), true, -1, true)
		button.draw_circle(c, 21.0, INK, true, -1, true)
		button.draw_circle(c, 17.5, RED.lightened(0.08) if button.is_hovered() else RED.darkened(0.05), true, -1, true)
		button.draw_line(c + Vector2(-7, -7), c + Vector2(7, 7), Color.WHITE, 4.0, true)
		button.draw_line(c + Vector2(7, -7), c + Vector2(-7, 7), Color.WHITE, 4.0, true))
	button.mouse_entered.connect(button.queue_redraw)
	button.mouse_exited.connect(button.queue_redraw)
	return button


## A chunky button that presses down into its thick ink edge (like the lobby keypad).
static func chunky_button(text: String, bg: Color, font_color: Color, font_size: int = 18, min_size: Vector2 = Vector2(150, 54)) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	style_chunky(button, bg, font_color, font_size)
	return button


static func style_chunky(button: Button, bg: Color, font_color: Color, font_size: int = 18) -> void:
	var normal := CartoonStyle.panel(bg, INK, 14, 3)
	normal.border_width_bottom = 7
	normal.shadow_size = 0
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	var pressed_box := normal.duplicate() as StyleBoxFlat
	pressed_box.border_width_bottom = 3
	pressed_box.border_width_top = 7
	pressed_box.bg_color = bg.darkened(0.08)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed_box)
	button.add_theme_stylebox_override("focus", hover)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, font_color)
	if font_color == Color.WHITE:
		button.add_theme_color_override("font_outline_color", INK)
		button.add_theme_constant_override("outline_size", 5)
	else:
		button.remove_theme_color_override("font_outline_color")
		button.add_theme_constant_override("outline_size", 0)
	button.add_theme_font_size_override("font_size", font_size)


## The sound switch: a speaker (with waves and a note when everything is on, waves only
## when music is off, a red cross when all is off). Each press moves on to the next.
static func sound_button(size_px: Vector2 = Vector2(48, 40)) -> Button:
	var button := Button.new()
	button.custom_minimum_size = size_px
	button.size = size_px
	button.tooltip_text = "Sound: all on / music off / all off"
	CartoonStyle.style_button(button, Color(0.13, 0.15, 0.24), INK, Color.WHITE, 12, 12)
	button.draw.connect(func() -> void: draw_sound_icon(button, GameSettings.sound_level()))
	button.pressed.connect(func() -> void:
		var audio := button.get_node_or_null("/root/GameAudio")
		if audio != null:
			audio.cycle_setting()
		else:
			GameSettings.set_sound_level((GameSettings.sound_level() + 2) % 3)
		button.queue_redraw())
	return button


static func draw_sound_icon(item: Control, level: int) -> void:
	var c := item.size * 0.5 + Vector2(-5, 0)
	var on := level > 0
	var color := Color.WHITE if on else Color(0.6, 0.63, 0.72)
	Smooth.fill(item, PackedVector2Array([
		c + Vector2(-9, -4), c + Vector2(-4, -4), c + Vector2(3, -10), c + Vector2(3, 10), c + Vector2(-4, 4), c + Vector2(-9, 4),
	]), color)
	if level >= 1:
		item.draw_arc(c + Vector2(4, 0), 6.0, -0.9, 0.9, 10, color, 2.2, true)
		item.draw_arc(c + Vector2(4, 0), 11.0, -0.9, 0.9, 12, color, 2.2, true)
	if level == 2:
		var n := c + Vector2(17, 3)
		item.draw_circle(n, 2.6, GOLD, true, -1, true)
		item.draw_line(n + Vector2(2.2, 0), n + Vector2(2.2, -10), GOLD, 1.8, true)
		item.draw_line(n + Vector2(2.2, -10), n + Vector2(6, -8), GOLD, 1.8, true)
	if level == 0:
		item.draw_line(c + Vector2(7, -6), c + Vector2(17, 6), RED, 3.0, true)
		item.draw_line(c + Vector2(17, -6), c + Vector2(7, 6), RED, 3.0, true)

