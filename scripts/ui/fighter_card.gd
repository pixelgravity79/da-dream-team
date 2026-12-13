class_name FighterCard
extends Button
## One roster tile on the character select screen: the fighter from the chest up on a
## striped panel in their colour, their name on a ribbon, and a P1 / P2 badge once
## picked. Lifts when hovered, pops when picked; the hover badge shows which player the
## next pick goes to.
##
## Wide (the two-row roster): a name tag instead, the face on the left and the name
## beside it, so two rows fit in the height of one.

signal chosen(index: int)
## The pointer (or keyboard focus) moved onto this card.
signal hovered(index: int)

const P1_BORDER := Color(0.98, 0.45, 0.14, 1)
const P2_BORDER := Color(0.22, 0.52, 1.0, 1)
const INK := Color(0.08, 0.1, 0.16, 1)
## Art units shown from the top of the head down (the whole fighter is ~150 tall).
const CROP_HEIGHT := 118.0
const RADIUS := 16
## Room kept above the card for it to lift into when hovered (px).
const MAX_LIFT := 8.0
## Wide tags show this many art units from the top of the head (head and shoulders).
const WIDE_CROP := 77.0

var roster_index: int = -1
var character: CharacterData

var _slot: int = -1
## Which player a click would pick for (shown as a ghost badge while hovered); -1: none.
var _cursor_slot: int = -1
var _compact := false
var _art: FighterArt
var _overlay: Control
var _lift := 0.0
var _pop := 0.0
var _time := 0.0
var _locked := false
## False for a fighter this device has not unlocked yet: a dark silhouette with a padlock.
var unlocked := true
## The name-tag layout (see set_wide).
var wide := false
## The fighter is drawn once into a picture (_viewport) at the card's real on-screen
## size and shown as one sprite (_portrait): a live FighterArt with its crisp outlines
## is hundreds of draw calls a frame, seven cards over. Redrawn only when the fighter,
## the card's size or the screen scale changes.
const PORTRAIT_AREA := Rect2(-46, -154, 92, 164)
var _viewport: SubViewport
var _portrait: Sprite2D
var _render_scale := 0.0


func _ready() -> void:
	text = ""
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	for style in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_art = FighterArt.new()
	_viewport.add_child(_art)
	_portrait = Sprite2D.new()
	_portrait.centered = false
	_portrait.texture = _viewport.get_texture()
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_portrait)
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	pressed.connect(_on_pressed)
	mouse_entered.connect(_on_hover)
	focus_entered.connect(_on_hover)
	resized.connect(_layout_art)
	if character != null:
		_art.character = character
	_render_scale = 0.0
	_layout_art()


## Phone layout: a shorter ribbon and smaller name.
func set_compact(compact: bool) -> void:
	_compact = compact
	_layout_art()


func setup(index: int, data: CharacterData) -> void:
	roster_index = index
	character = data
	if _art != null:
		_art.character = data
		_render_scale = 0.0
	_layout_art()
	queue_redraw()


func set_slot(slot: int) -> void:
	if slot != _slot and slot >= 0:
		_pop = 1.0
	_slot = slot
	_redraw_all()


func get_slot() -> int:
	return _slot


func set_cursor_slot(slot: int) -> void:
	_cursor_slot = slot
	_redraw_all()


## Switches between the tall card and the wide name tag.
func set_wide(value: bool) -> void:
	wide = value
	_layout_art()
	_redraw_all()


## Shows the fighter, or (not yet unlocked) a silhouette with a padlock.
func set_unlocked(value: bool) -> void:
	unlocked = value
	_layout_art()
	_redraw_all()


## Online: the other player has this fighter, so it cannot be picked here.
func set_locked(locked: bool) -> void:
	_locked = locked
	_redraw_all()


func _process(delta: float) -> void:
	_time += delta
	var target := 0.0
	if is_hovered() or has_focus():
		target = MAX_LIFT
	elif _slot >= 0:
		target = 3.0
	var changed := absf(_lift - target) > 0.05 or _pop > 0.0 or _slot >= 0
	_lift = move_toward(_lift, target, delta * 60.0)
	_pop = maxf(0.0, _pop - delta * 3.0)
	if changed:
		_layout_art()
		_redraw_all()


## The card as drawn: it rests MAX_LIFT below the top and rises into that room.
func _card_rect() -> Rect2:
	return Rect2(0, MAX_LIFT - _lift, size.x, size.y - MAX_LIFT)


func _ribbon_height() -> float:
	return 26.0 if _compact else 32.0


func _layout_art() -> void:
	if _art == null:
		return
	var bounce := 1.0 + 0.12 * sin(_pop * PI) * _pop
	var fit: float
	var origin: Vector2
	if wide:
		# Head and shoulders at the left end of the tag.
		fit = maxf((size.y - MAX_LIFT) / WIDE_CROP, 0.1)
		origin = Vector2(_face_center_x(), _card_rect().position.y + 4.0 + 150.0 * fit * bounce)
	else:
		var art_height := size.y - MAX_LIFT - _ribbon_height() * 0.4
		fit = maxf(art_height / CROP_HEIGHT, 0.1)
		# The top of the head (y about -150) sits just under the card's top edge.
		origin = Vector2(size.x * 0.5, _card_rect().position.y + 10.0 + 150.0 * fit * bounce)
	_update_portrait(fit)
	_portrait.position = origin
	_portrait.scale = Vector2.ONE * fit * bounce / _render_scale
	# Keep the picture inside the card as drawn: when the card lifts (picked or hovered),
	# the fighter's legs must not show in the room it rose from.
	var rows := (_card_rect().end.y - origin.y) / _portrait.scale.y - _portrait.offset.y
	_portrait.region_enabled = true
	_portrait.region_rect = Rect2(0, 0, _viewport.size.x, clampf(rows, 0.0, float(_viewport.size.y)))
	_portrait.modulate = Color(1, 1, 1, 0.45) if _locked else Color.WHITE
	if not unlocked:
		_portrait.modulate = Color(0.05, 0.06, 0.1, 0.92)


## Redraws the portrait picture when the size it is shown at changes (by more than 3%).
func _update_portrait(fit: float) -> void:
	var screen := get_viewport().get_final_transform().get_scale().x if is_inside_tree() else 1.0
	var wanted := maxf(fit * screen, 0.2)
	if _render_scale > 0.0 and absf(wanted / _render_scale - 1.0) < 0.03:
		return
	_render_scale = wanted
	_viewport.size = Vector2i(ceili(PORTRAIT_AREA.size.x * wanted), ceili(PORTRAIT_AREA.size.y * wanted))
	_art.scale = Vector2.ONE * wanted
	_art.position = -PORTRAIT_AREA.position * wanted
	_portrait.offset = PORTRAIT_AREA.position * wanted
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _redraw_all() -> void:
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


## Wide tags: the x of the face's centre, and where the name starts.
func _face_center_x() -> float:
	return 10.0 + (size.y - MAX_LIFT) / WIDE_CROP * 30.0


func _name_left() -> float:
	return _face_center_x() * 2.0 + 2.0


## Behind the fighter: the striped panel in the fighter's colour and a glow.
func _draw() -> void:
	if character == null:
		return
	var rect := _card_rect()
	var base := character.accent_color
	var back := StyleBoxFlat.new()
	back.bg_color = base.darkened(0.35)
	back.set_corner_radius_all(RADIUS)
	draw_style_box(back, rect)
	# The stripes and the glow go out as one batched draw.
	Smooth.begin(self)
	# Diagonal stripes.
	var stripe := Color(base.lightened(0.2), 0.28)
	var step := 26.0
	var x := -size.y
	while x < size.x:
		Smooth.fill(self, PackedVector2Array([
			Vector2(x, rect.end.y), Vector2(x + 12.0, rect.end.y),
			Vector2(x + 12.0 + size.y, rect.position.y), Vector2(x + size.y, rect.position.y),
		]), stripe)
		x += step
	# A soft glow behind the head.
	var glow_center := Vector2(size.x * 0.5, rect.position.y + rect.size.y * 0.42)
	var glow_radius := size.x * 0.46
	if wide:
		glow_center = Vector2(_face_center_x(), rect.get_center().y)
		glow_radius = rect.size.y * 0.62
	for ring in 4:
		Smooth.circle(self, glow_center, glow_radius * (1.0 - ring * 0.17), Color(base.lightened(0.5), 0.12))
	Smooth.end(self)


## Over the fighter: the name ribbon, the border and the badges.
func _draw_overlay() -> void:
	if character == null:
		return
	var o := _overlay
	var rect := _card_rect()
	var ribbon_h := _ribbon_height()
	var font := get_theme_default_font()
	if wide:
		_draw_tag_name(o, font, rect)
		_draw_border_and_badges(o, font, rect)
		if not unlocked:
			_draw_padlock(o, Vector2(_face_center_x(), rect.get_center().y + 3.0), 0.55 if _compact else 0.75)
		return
	var ribbon := Rect2(rect.position.x, rect.end.y - ribbon_h, rect.size.x, ribbon_h)
	var ribbon_box := StyleBoxFlat.new()
	ribbon_box.bg_color = Color(INK, 0.88)
	ribbon_box.corner_radius_bottom_left = RADIUS
	ribbon_box.corner_radius_bottom_right = RADIUS
	o.draw_style_box(ribbon_box, ribbon)
	o.draw_rect(Rect2(ribbon.position, Vector2(ribbon.size.x, 3)), character.accent_color)
	var name_size := 15 if _compact else 18
	var name_text := character.display_name.to_upper() if unlocked else "LOCKED"
	var name_width := font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
	if name_width > ribbon.size.x - 12.0:
		name_size = int(floor(name_size * (ribbon.size.x - 12.0) / name_width))
		name_width = font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
	var baseline := ribbon.position.y + ribbon_h * 0.5 + name_size * 0.36 + 1.0
	o.draw_string(font, Vector2(ribbon.get_center().x - name_width * 0.5, baseline), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, Color.WHITE)

	_draw_border_and_badges(o, font, rect)
	if not unlocked:
		_draw_padlock(o, rect.position + Vector2(rect.size.x * 0.5, (rect.size.y - ribbon_h) * 0.55), 0.9 if _compact else 1.1)


## The name beside the face on a wide tag, on a dark band, shrunk to fit.
func _draw_tag_name(o: Control, font: Font, rect: Rect2) -> void:
	var left := _name_left()
	# The right end stays clear for the P1 / P2 badge.
	var badge_room := rect.size.y * 0.6 + 12.0
	var band := Rect2(left - 4.0, rect.position.y + rect.size.y * 0.22, rect.end.x - left - badge_room, rect.size.y * 0.56)
	var band_box := StyleBoxFlat.new()
	band_box.bg_color = Color(INK, 0.78)
	band_box.set_corner_radius_all(8)
	o.draw_style_box(band_box, band)
	o.draw_rect(Rect2(band.position + Vector2(0, band.size.y - 3.0), Vector2(band.size.x, 3.0)), character.accent_color)
	var name_size := 14 if _compact else 18
	var name_text := character.display_name.to_upper() if unlocked else "LOCKED"
	var room := band.size.x - 14.0
	var width := font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
	if width > room:
		name_size = maxi(8, int(floor(name_size * room / width)))
		width = font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
	var baseline := band.get_center().y + name_size * 0.36 - 1.0
	o.draw_string(font, Vector2(band.position.x + 7.0, baseline), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, Color.WHITE)


## The border (the picking player's colour, pulsing; ink otherwise), the P1 / P2 badge
## and the dimmed look of a fighter the other player has.
func _draw_border_and_badges(o: Control, font: Font, rect: Rect2) -> void:
	# Border: the picking player's colour, pulsing; ink otherwise.
	var border := StyleBoxFlat.new()
	border.draw_center = false
	border.set_corner_radius_all(RADIUS)
	if _slot >= 0:
		var color := P1_BORDER if _slot == 0 else P2_BORDER
		var glow := 0.5 + 0.5 * sin(_time * 5.0)
		border.border_color = color.lightened(0.25 * glow)
		border.set_border_width_all(6)
	elif is_hovered() or has_focus():
		border.border_color = Color.WHITE
		border.set_border_width_all(4)
	else:
		border.border_color = INK
		border.set_border_width_all(4)
	o.draw_style_box(border, rect)

	if _slot >= 0:
		_draw_badge(o, font, rect, _slot, 1.0 + 0.35 * sin(_pop * PI))
	elif _cursor_slot >= 0 and not _locked and (is_hovered() or has_focus()):
		_draw_badge(o, font, rect, _cursor_slot, 1.0, 0.55)
	if _locked:
		o.draw_style_box(_dim_box(), rect)


func _draw_padlock(o: Control, center: Vector2, size_scale: float) -> void:
	var s := size_scale
	o.draw_arc(center + Vector2(0, -8) * s, 11.0 * s, PI, TAU, 16, INK, 9.0 * s, true)
	o.draw_arc(center + Vector2(0, -8) * s, 11.0 * s, PI, TAU, 16, Color(0.8, 0.83, 0.9), 4.5 * s, true)
	var body := Rect2(center + Vector2(-17, -9) * s, Vector2(34, 28) * s)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1.0, 0.8, 0.22)
	box.border_color = INK
	box.set_border_width_all(int(3 * s))
	box.set_corner_radius_all(int(6 * s))
	o.draw_style_box(box, body)
	o.draw_circle(body.get_center() + Vector2(0, -2) * s, 4.0 * s, INK, true, -1, true)
	o.draw_line(body.get_center() + Vector2(0, -1) * s, body.get_center() + Vector2(0, 7) * s, INK, 3.0 * s, true)


func _draw_badge(o: Control, font: Font, rect: Rect2, slot: int, grow: float, alpha: float = 1.0) -> void:
	var radius := (15.0 if _compact else 18.0) * grow
	var center := rect.position + Vector2(radius + 6.0, radius + 6.0)
	if slot == 1:
		center.x = rect.end.x - radius - 6.0
	if wide:
		# On a tag both badges sit at the right end, clear of the face and the name.
		radius = minf(radius, rect.size.y * 0.3 * grow)
		center = Vector2(rect.end.x - radius - 8.0, rect.get_center().y)
	var color := P1_BORDER if slot == 0 else P2_BORDER
	o.draw_circle(center, radius + 3.0, Color(INK, alpha))
	o.draw_circle(center, radius, Color(color, alpha))
	var label := "P%d" % (slot + 1)
	var label_size := int(radius * 0.9)
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	o.draw_string(font, center + Vector2(-width * 0.5, label_size * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color(1, 1, 1, alpha))


func _dim_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(INK, 0.35)
	box.set_corner_radius_all(RADIUS)
	return box


func _on_hover() -> void:
	if roster_index >= 0:
		hovered.emit(roster_index)


func _on_pressed() -> void:
	if roster_index >= 0:
		chosen.emit(roster_index)
