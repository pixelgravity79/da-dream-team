class_name FighterShowcase
extends Control
## One player's side of the select screen: their fighter standing large on a lit
## pedestal (facing the other player across the VS badge), with the name, weapon,
## special, three rating bars and the Human / CPU switch.
##
## The panel is drawn slanted toward the middle in the player's colour; the picking
## player's panel is bright with a pulsing PICKING tag, the other is dimmed a little.

signal slot_pressed(slot: int)
signal ai_pressed(slot: int, ai: bool)

const WeaponArt = preload("res://scripts/fx/weapon_art.gd")
const INK := Color(0.08, 0.1, 0.16, 1)
const P1_COLOR := Color(0.98, 0.45, 0.14, 1)
const P2_COLOR := Color(0.22, 0.52, 1.0, 1)
## How far the inner edge leans (px).
const SLANT := 22.0

var slot := 0
var character: CharacterData
var header: Button
var tag_label: Label
var name_label: Label
var tagline_label: Label
var weapon_label: Label
var special_label: Label
var description_label: Label
var stats: StatBars
var human_button: Button
var cpu_button: Button

var _compact := false
var _active := false
var _time := 0.0
var _entrance_tween: Tween
var _stage: Control
var _art: FighterArt
## The body as a cached picture (see ArtSnapshot), with the throwing arm live over it.
var _body: ArtSnapshot
var _arm: Node2D
var _weapon: Node2D
## Two of each (fighter art, picture, arm, weapon): picking someone new crossfades from
## one layer to the other (the old fighter fades out as the new one fades in), instead
## of a cut. `_front` is the layer showing the current fighter, `_fade` 0..1 its fade-in.
const FADE_TIME := 0.45
var _layers: Array[Dictionary] = []
var _front := 0
var _fade := 1.0
var _fade_tween: Tween
## The stage glow's colour, blended toward the current fighter's.
var _glow := Color.WHITE
## How visible the outgoing fighter was when the crossfade began (a pick mid-fade starts
## from there instead of popping back to full).
var _back_from := 1.0
var _info: VBoxContainer
var _special_chip: PanelContainer


func _init(for_slot: int = 0, compact: bool = false) -> void:
	slot = for_slot
	_compact = compact


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func accent() -> Color:
	return P1_COLOR if slot == 0 else P2_COLOR


## Shows `data`; `animate` drops the fighter in and refills the bars.
func show_character(data: CharacterData, animate: bool) -> void:
	var changed := data != character
	character = data
	if data == null:
		return
	if animate and changed and _layers.size() == 2 and _layers[_front]["art"].character != null:
		# Crossfade: the new fighter goes on the other layer.
		_back_from = _fade
		_front = 1 - _front
		_fade = 0.0
		if _fade_tween != null:
			_fade_tween.kill()
		_fade_tween = create_tween()
		_fade_tween.tween_property(self, "_fade", 1.0, FADE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _layers[_front]["art"].character == null or not animate:
		_glow = data.accent_color
	_use_layer(_front)
	_art.character = data
	_body.refresh()
	_arm.queue_redraw()
	_weapon.set("clone_character", data)
	_weapon.set("weapon", data.weapon)
	name_label.text = data.display_name.to_upper()
	tagline_label.text = "\"%s\"" % data.tagline
	if data.weapon != null:
		weapon_label.text = data.weapon.weapon_name
		special_label.text = WeaponLabels.special_name(data.weapon.special_type).to_upper()
		description_label.text = data.weapon.description
	_special_chip.add_theme_stylebox_override("panel", _chip_box(data.accent_color))
	stats.set_values(FighterStats.ratings(data), animate and changed)
	if animate and changed:
		_play_entrance()
	queue_redraw()
	_stage.queue_redraw()


## `tag` is the chip by the header: PICKING, YOU, OTHER DEVICE or "" (hidden).
func set_state(active: bool, tag: String, ai: bool, show_toggles: bool) -> void:
	_active = active
	tag_label.text = tag
	tag_label.get_parent().visible = tag != ""
	human_button.visible = show_toggles
	cpu_button.visible = show_toggles
	var on := INK
	var off := Color(1, 1, 1, 0.9)
	CartoonStyle.style_button(human_button, on if not ai else off, INK, Color.WHITE if not ai else INK, 15 if _compact else 16, 12)
	CartoonStyle.style_button(cpu_button, on if ai else off, INK, Color.WHITE if ai else INK, 15 if _compact else 16, 12)
	CartoonStyle.style_button(header, Color.WHITE if active else Color(1, 1, 1, 0.75), INK, accent().darkened(0.25) if active else INK, 17 if _compact else 20, 12)
	modulate = Color.WHITE if active else Color(0.86, 0.86, 0.9)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_animate_fighter()
	_stage.queue_redraw()
	if _active:
		var pulse := 0.5 + 0.5 * sin(_time * 6.0)
		tag_label.get_parent().modulate = Color(1, 1, 1, 0.75 + 0.25 * pulse)
		queue_redraw()


## The details (name, tagline, weapon) dip softly and come back with the new text.
func _play_entrance() -> void:
	if _entrance_tween != null:
		_entrance_tween.kill()
	_info.modulate = Color(1, 1, 1, 0.35)
	_entrance_tween = create_tween()
	_entrance_tween.tween_property(_info, "modulate", Color.WHITE, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Points _art, _body, _arm and _weapon at layer `index`.
func _use_layer(index: int) -> void:
	var layer := _layers[index]
	_art = layer["art"]
	_body = layer["body"]
	_arm = layer["arm"]
	_weapon = layer["weapon"]


## Idle sway: a little bounce, a breath, the throwing arm winding up, the weapon
## turning over in the hand. During a crossfade the new fighter fades in rising a few
## pixels and growing a touch, while the old one fades out sinking and shrinking a touch.
func _animate_fighter() -> void:
	if _layers.is_empty() or _stage.size.y < 10.0:
		return
	var fade := _fade
	_pose_layer(_layers[_front], fade, (1.0 - fade) * 10.0, lerpf(0.96, 1.0, fade))
	var back: Dictionary = _layers[1 - _front]
	var showing := fade < 1.0 and back["art"].character != null
	(back["body"] as Node2D).visible = showing
	(back["weapon"] as Node2D).visible = showing
	if showing:
		_pose_layer(back, _back_from * (1.0 - fade), -fade * 6.0, lerpf(1.0, 0.96, fade))
	# The glow behind the fighter blends to their colour.
	if character != null:
		_glow = _glow.lerp(character.accent_color, clampf(get_process_delta_time() * 6.0, 0.0, 1.0))


## One layer's pose: `alpha`, raised by `rise` px and scaled by `grow`.
func _pose_layer(layer: Dictionary, alpha: float, rise: float, grow: float) -> void:
	var body: Node2D = layer["body"]
	var arm: Node2D = layer["arm"]
	var weapon: Node2D = layer["weapon"]
	var fit := (_stage.size.y - 26.0) / 160.0
	fit = minf(fit, _stage.size.x / 120.0)
	var facing := 1.0 if slot == 0 else -1.0
	var breathe := 1.0 + 0.018 * sin(_time * 2.4)
	body.visible = true
	weapon.visible = true
	body.scale = Vector2(facing * fit * grow, fit * grow * breathe)
	body.position = Vector2(_stage.size.x * 0.5, _stage.size.y - 18.0 + rise - absf(sin(_time * 2.4)) * 3.0)
	arm.rotation = 0.1 + 0.35 * (0.5 + 0.5 * sin(_time * 1.7))
	body.modulate = Color(1, 1, 1, alpha)
	var hand := Vector2(29.0, -76.0)
	weapon.scale = Vector2.ONE * fit * 1.25 * grow
	weapon.position = body.position + Vector2(facing * (hand.x + 14.0), hand.y - 18.0 + 4.0 * sin(_time * 3.1)) * fit * grow
	weapon.rotation = facing * _time * 1.4
	weapon.modulate = body.modulate


func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outer := 14 if _compact else 18
	var inner := int(SLANT) + (10 if _compact else 14)
	margin.add_theme_constant_override("margin_left", outer if slot == 0 else inner)
	margin.add_theme_constant_override("margin_right", inner if slot == 0 else outer)
	margin.add_theme_constant_override("margin_top", 10 if _compact else 14)
	margin.add_theme_constant_override("margin_bottom", 10 if _compact else 14)
	add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8 if _compact else 12)
	margin.add_child(row)

	_stage = Control.new()
	_stage.name = "Stage"
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_stretch_ratio = 0.72
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = false
	_stage.draw.connect(_draw_stage)
	for i in 2:
		var art := FighterArt.new()
		art.show_arm = false
		var body := ArtSnapshot.new(art, Rect2(-48, -156, 96, 168))
		_stage.add_child(body)
		var arm := Node2D.new()
		arm.position = Vector2(6, -78)
		arm.draw.connect(func() -> void: art._draw_arm(arm))
		body.add_child(arm)
		var weapon := WeaponArt.new()
		_stage.add_child(weapon)
		_layers.append({"art": art, "body": body, "arm": arm, "weapon": weapon})
	_use_layer(0)

	_info = VBoxContainer.new()
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info.add_theme_constant_override("separation", 2 if _compact else 4)
	# The fighters stand toward the middle, facing each other across the VS badge.
	if slot == 0:
		row.add_child(_info)
		row.add_child(_stage)
	else:
		row.add_child(_stage)
		row.add_child(_info)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	_info.add_child(top)
	header = Button.new()
	header.text = "PLAYER %d" % (slot + 1)
	header.custom_minimum_size = Vector2(0, 36 if _compact else 40)
	header.pressed.connect(func() -> void: slot_pressed.emit(slot))
	top.add_child(header)
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel", _chip_box(Color(1.0, 0.86, 0.2)))
	tag_label = Label.new()
	CartoonStyle.style_label(tag_label, 12 if _compact else 14, INK)
	chip.add_child(tag_label)
	top.add_child(chip)

	name_label = Label.new()
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	CartoonStyle.style_label(name_label, 24 if _compact else 32, Color.WHITE, 8 if _compact else 10)
	_info.add_child(name_label)

	tagline_label = Label.new()
	tagline_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	CartoonStyle.style_label(tagline_label, 14, Color(1, 1, 1, 0.95), 5)
	tagline_label.visible = not _compact
	_info.add_child(tagline_label)

	var weapon_row := HBoxContainer.new()
	weapon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_row.add_theme_constant_override("separation", 8)
	_info.add_child(weapon_row)
	weapon_label = Label.new()
	CartoonStyle.style_label(weapon_label, 15 if _compact else 18, Color(1.0, 0.93, 0.55), 6)
	weapon_row.add_child(weapon_label)
	_special_chip = PanelContainer.new()
	_special_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_special_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	special_label = Label.new()
	CartoonStyle.style_label(special_label, 11 if _compact else 13, INK)
	_special_chip.add_child(special_label)
	weapon_row.add_child(_special_chip)

	description_label = Label.new()
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_label.custom_minimum_size = Vector2(0, 38)
	CartoonStyle.style_label(description_label, 13, Color.WHITE, 4)
	description_label.visible = not _compact
	_info.add_child(description_label)

	stats = StatBars.new()
	stats.compact = _compact
	stats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info.add_child(stats)

	var toggles := HBoxContainer.new()
	toggles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toggles.add_theme_constant_override("separation", 8)
	_info.add_child(toggles)
	human_button = Button.new()
	human_button.text = "Human"
	human_button.custom_minimum_size = Vector2(88 if _compact else 104, 42 if _compact else 38)
	human_button.pressed.connect(func() -> void: ai_pressed.emit(slot, false))
	toggles.add_child(human_button)
	cpu_button = Button.new()
	cpu_button.text = "CPU"
	cpu_button.custom_minimum_size = Vector2(76 if _compact else 92, 42 if _compact else 38)
	cpu_button.pressed.connect(func() -> void: ai_pressed.emit(slot, true))
	toggles.add_child(cpu_button)


func _chip_box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = INK
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 1
	box.content_margin_bottom = 1
	return box


## The slanted panel: the inner edge leans toward the VS badge.
func _panel_points(grow: float) -> PackedVector2Array:
	var w := size.x
	var h := size.y
	if slot == 0:
		return PackedVector2Array([
			Vector2(-grow, -grow), Vector2(w + grow, -grow), Vector2(w - SLANT + grow, h + grow), Vector2(-grow, h + grow),
		])
	return PackedVector2Array([
		Vector2(SLANT - grow, -grow), Vector2(w + grow, -grow), Vector2(w + grow, h + grow), Vector2(-grow, h + grow),
	])


func _draw() -> void:
	if size.x < 10.0:
		return
	Smooth.begin(self)
	_draw_panel()
	Smooth.end(self)


## The panel: shadow, outline, gradient, speed stripes, and the glow while it is picking.
## Redrawn every frame while active, so it is one batched draw and the stripes are cut
## out once per size (see _stripe_pieces).
func _draw_panel() -> void:
	var base := accent()
	# Shadow, ink outline, then the colour with a lighter top.
	var shadow := _panel_points(0.0)
	for i in shadow.size():
		shadow[i] += Vector2(0, 6)
	Smooth.fill(self, shadow, Color(0, 0, 0, 0.25))
	Smooth.fill(self, _panel_points(5.0 if _active else 4.0), Color.WHITE if _active else INK)
	var points := _panel_points(0.0)
	var top := base.lightened(0.12)
	var bottom := base.darkened(0.3)
	Smooth.fill_colors(self, points, PackedColorArray([top, top, bottom, bottom]))
	# Speed stripes across the panel.
	var stripe := Color(1, 1, 1, 0.07)
	for piece in _stripe_pieces(points):
		Smooth.fill(self, piece, stripe)
	if _active:
		var glow := 0.5 + 0.5 * sin(_time * 4.0)
		Smooth.ring(self, _panel_points(9.0), Color(1, 0.95, 0.6, 0.25 + 0.35 * glow), 4.0)


var _stripes_for := Vector2.ZERO
var _stripes: Array[PackedVector2Array] = []


## The speed stripes clipped to the panel, worked out again only when its size changes.
func _stripe_pieces(points: PackedVector2Array) -> Array[PackedVector2Array]:
	if _stripes_for == size and not _stripes.is_empty():
		return _stripes
	_stripes_for = size
	_stripes.clear()
	var x := -size.y
	while x < size.x:
		var poly := PackedVector2Array([
			Vector2(x, size.y), Vector2(x + 18.0, size.y), Vector2(x + 18.0 + size.y * 0.5, 0), Vector2(x + size.y * 0.5, 0),
		])
		_stripes.append_array(Geometry2D.intersect_polygons(poly, points))
		x += 46.0
	return _stripes


## Behind the fighter: turning light rays and a pedestal in the fighter's colour.
func _draw_stage() -> void:
	if character == null:
		return
	Smooth.begin(_stage)
	_draw_stage_shapes()
	Smooth.end(_stage)


func _draw_stage_shapes() -> void:
	var s := _stage.size
	var center := Vector2(s.x * 0.5, s.y - 18.0)
	var ray_center := Vector2(s.x * 0.5, s.y * 0.48)
	var reach := maxf(s.x, s.y) * 0.75
	var rays := 12
	for i in rays:
		var a := _time * 0.35 + TAU * i / rays
		var spread := TAU / rays * 0.28
		Smooth.fill(_stage, PackedVector2Array([
			ray_center,
			ray_center + Vector2.from_angle(a - spread) * reach,
			ray_center + Vector2.from_angle(a + spread) * reach,
		]), Color(1, 1, 1, 0.09))
	Smooth.circle(_stage, ray_center, s.x * 0.36, Color(_glow.lightened(0.4), 0.22))
	# Pedestal: a flat ellipse with a rim.
	var width := minf(s.x * 0.42, 90.0)
	_draw_ellipse(center + Vector2(0, 7), Vector2(width, 14.0), Color(0, 0, 0, 0.3))
	_draw_ellipse(center + Vector2(0, 4), Vector2(width, 14.0), INK)
	_draw_ellipse(center, Vector2(width - 3.0, 11.0), character.accent_color.darkened(0.15))
	_draw_ellipse(center + Vector2(0, -2), Vector2(width - 12.0, 6.0), Color(character.accent_color.lightened(0.35), 0.8))


func _draw_ellipse(at: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		points.append(at + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	Smooth.fill(_stage, points, color)


## Three rating bars of five pips each, filling up when a new fighter is shown.
class StatBars:
	extends Control

	var compact := false
	var _target: Array[float] = [0.0, 0.0, 0.0]
	var _shown: Array[float] = [0.0, 0.0, 0.0]

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 54 if compact else 72)

	func set_values(values: Array[float], animate: bool) -> void:
		_target = values.duplicate()
		if not animate:
			_shown = values.duplicate()
		queue_redraw()

	func shown_values() -> Array[float]:
		return _shown

	func _process(delta: float) -> void:
		var moving := false
		for i in _shown.size():
			var next := move_toward(_shown[i], _target[i], delta * 9.0)
			moving = moving or next != _shown[i]
			_shown[i] = next
		if moving:
			queue_redraw()

	func _draw() -> void:
		var font := get_theme_default_font()
		var row_h := size.y / 3.0
		var font_size := 11 if compact else 13
		var label_w := 62.0 if compact else 72.0
		var pip_gap := 4.0
		var bar_w := minf(size.x - label_w, 230.0)
		var pip_w := (bar_w - pip_gap * 4.0) / 5.0
		var pip_h := minf(row_h - 6.0, 13.0)
		# The names first, then every pip as one batched draw.
		for i in 3:
			var y := row_h * i + row_h * 0.5
			draw_string_outline(font, Vector2(0, y + font_size * 0.36), FighterStats.NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, INK)
			draw_string(font, Vector2(0, y + font_size * 0.36), FighterStats.NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
		Smooth.begin(self)
		for i in 3:
			var y := row_h * i + row_h * 0.5
			for p in 5:
				var rect := Rect2(label_w + p * (pip_w + pip_gap), y - pip_h * 0.5, pip_w, pip_h)
				var skew := pip_h * 0.35
				var outline := PackedVector2Array([
					rect.position + Vector2(skew - 2, -2), Vector2(rect.end.x + 2, rect.position.y - 2),
					rect.end + Vector2(-skew + 2, 2), Vector2(rect.position.x - 2, rect.end.y + 2),
				])
				Smooth.fill(self, outline, INK)
				var empty := PackedVector2Array([
					rect.position + Vector2(skew, 0), Vector2(rect.end.x, rect.position.y),
					rect.end - Vector2(skew, 0), Vector2(rect.position.x, rect.end.y),
				])
				Smooth.fill(self, empty, Color(1, 1, 1, 0.18))
				var fill := clampf(_shown[i] - p, 0.0, 1.0)
				if fill > 0.0:
					var wide := (rect.size.x - skew) * fill
					Smooth.fill(self, PackedVector2Array([
						rect.position + Vector2(skew, 0), rect.position + Vector2(skew + wide, 0),
						Vector2(rect.position.x + wide, rect.end.y), Vector2(rect.position.x, rect.end.y),
					]), FighterStats.COLORS[i])
		Smooth.end(self)
