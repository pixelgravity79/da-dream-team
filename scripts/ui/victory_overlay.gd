class_name VictoryOverlay
extends Control
## The end of a duel, in two beats.
##
## 1. K.O.: black cinema bars slide in, the screen flashes and "K.O.!" slams down while
##    the camera closes in on the winner, who starts celebrating.
## 2. Victory card (from CARD_AT seconds): the screen dims behind turning rays in the
##    winner's colour, confetti rains, and a card pops up with the winner cheering on a
##    pedestal, "<NAME> WINS!", how much health they kept (or FLAWLESS VICTORY) and the
##    Rematch / Change Fighters buttons.
##
## A draw (both down at once) reads "DOUBLE K.O.!" and "DRAW!".

signal rematch_pressed
signal change_pressed

const INK := Color(0.08, 0.1, 0.16, 1)
const GOLD := Color(1.0, 0.82, 0.2)
## When the victory card arrives (s).
const CARD_AT := 1.15
const CONFETTI := 90

var title_label: Label
var _time := 10.0
var _compact := false
var _winner_data: CharacterData
var _accent := GOLD
var _card: PanelContainer
var _ribbon: Label
var _detail: Label
var _stage: Control
var _art: FighterArt
var _buttons: HBoxContainer
var _confetti: Control
var _pieces: Array[Dictionary] = []
var _card_shown := false


func _init(compact: bool = false) -> void:
	_compact = compact


func _ready() -> void:
	name = "ResultLayer"
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


## Starts the sequence. `winner` null is a draw.
func show_result(winner: Fighter) -> void:
	if not is_node_ready():
		# Not built yet (the HUD attaches this layer a frame late): show it once it is.
		ready.connect(show_result.bind(winner if is_instance_valid(winner) else null), CONNECT_ONE_SHOT)
		return
	_time = 0.0
	_card_shown = false
	_card.visible = false
	_confetti.visible = false
	_winner_data = winner.character_data if winner != null else null
	_accent = _winner_data.accent_color if _winner_data != null else GOLD
	_art.character = _winner_data
	_stage.visible = _winner_data != null
	if _winner_data == null:
		_ribbon.text = "WHAT A FIGHT!"
		title_label.text = "DRAW!"
		_detail.text = "Both fighters went down together."
	else:
		_ribbon.text = "VICTORY!"
		title_label.text = "%s WINS!" % _winner_data.display_name.to_upper()
		var hp := roundi(winner.current_hp)
		var max_hp := roundi(winner.max_hp)
		_detail.text = "FLAWLESS VICTORY!" if hp >= max_hp else "Finished with %d / %d HP" % [hp, max_hp]
	_card.add_theme_stylebox_override("panel", _card_box())
	_seed_confetti()
	visible = true
	queue_redraw()


func is_card_shown() -> bool:
	return _card_shown


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if not _card_shown and _time >= CARD_AT:
		_show_card()
	if _card_shown:
		_update_confetti(delta)
		_animate_art()
	queue_redraw()


func _show_card() -> void:
	_card_shown = true
	_card.visible = true
	_confetti.visible = _winner_data != null
	_card.pivot_offset = _card.size * 0.5
	_card.scale = Vector2.ONE * 0.5
	_card.modulate = Color(1, 1, 1, 0)
	var tween := create_tween()
	tween.tween_property(_card, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_card, "modulate", Color.WHITE, 0.18)
	_buttons.modulate = Color(1, 1, 1, 0)
	tween.tween_property(_buttons, "modulate", Color.WHITE, 0.25)


func _animate_art() -> void:
	if _art == null or _stage.size.y < 10.0:
		return
	var fit := (_stage.size.y - 20.0) / 175.0
	var hop := absf(sin(_time * 5.0))
	_art.scale = Vector2(fit * (1.0 + 0.05 * (1.0 - hop)), fit * (1.0 - 0.06 * (1.0 - hop)))
	_art.position = Vector2(_stage.size.x * 0.5, _stage.size.y - 14.0 - hop * 18.0 * fit)
	_art.arm_angle = -0.35 + 0.22 * sin(_time * 10.0)
	_art.rotation = 0.08 * sin(_time * 5.0)
	_stage.queue_redraw()


# --- Drawing ------------------------------------------------------------------------

func _draw() -> void:
	var view := size
	if view.x < 10.0:
		return
	var center := view * 0.5
	# Beat 2's backdrop: dim, rays in the winner's colour.
	var dim := smoothstep(CARD_AT - 0.1, CARD_AT + 0.3, _time)
	if dim > 0.0:
		draw_rect(Rect2(Vector2.ZERO, view), Color(0.04, 0.06, 0.12, 0.62 * dim))
		var reach := view.length()
		var rays := 18
		for i in rays:
			var a := _time * 0.25 + TAU * i / rays
			var spread := TAU / rays * 0.3
			draw_colored_polygon(PackedVector2Array([
				center,
				center + Vector2.from_angle(a - spread) * reach,
				center + Vector2.from_angle(a + spread) * reach,
			]), Color(_accent.lightened(0.3), 0.13 * dim))
		draw_circle(center, view.y * 0.42, Color(_accent, 0.12 * dim))
	# Cinema bars.
	var bars := smoothstep(0.0, 0.35, _time) * view.y * (0.07 if _compact else 0.09)
	draw_rect(Rect2(0, 0, view.x, bars), INK)
	draw_rect(Rect2(0, view.y - bars, view.x, bars), INK)
	# Flash.
	var flash := 1.0 - smoothstep(0.0, 0.25, _time)
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, view), Color(1, 1, 1, 0.65 * flash))
	# K.O.! slam: drops from huge, shakes, then fades as the card comes.
	var ko_alpha := 1.0 - smoothstep(CARD_AT - 0.3, CARD_AT, _time)
	if ko_alpha > 0.0:
		var land := clampf(_time / 0.2, 0.0, 1.0)
		var grow := lerpf(3.2, 1.0, land * land)
		var shake := Vector2(sin(_time * 70.0), cos(_time * 63.0)) * 7.0 * (1.0 - smoothstep(0.2, 0.55, _time)) if land >= 1.0 else Vector2.ZERO
		var text := "K.O.!" if _winner_data != null else "DOUBLE K.O.!"
		var font_size := int(view.y * (0.2 if _winner_data != null else 0.13) * grow)
		_draw_big_text(text, Vector2(center.x, view.y * 0.27) + shake, font_size, Color(1.0, 0.3, 0.22, ko_alpha), ko_alpha)


func _draw_big_text(text: String, at: Vector2, font_size: int, color: Color, alpha: float) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := at + Vector2(-width * 0.5, font_size * 0.36)
	var outline := maxi(int(font_size * 0.16), 4)
	draw_string_outline(font, origin + Vector2(0, font_size * 0.06), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Color(INK, alpha))
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Color(INK, alpha))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	# A gold top half, like a title card.
	draw_string(font, origin + Vector2(0, -font_size * 0.04), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(GOLD, 0.35 * alpha))


func _draw_stage() -> void:
	if _winner_data == null:
		return
	var s := _stage.size
	var base := Vector2(s.x * 0.5, s.y - 14.0)
	var glow := Vector2(s.x * 0.5, s.y * 0.5)
	for ring in 4:
		_stage.draw_circle(glow, s.y * (0.5 - ring * 0.09), Color(_accent.lightened(0.45), 0.14))
	var width := minf(s.x * 0.4, 84.0)
	_ellipse(_stage, base + Vector2(0, 5), Vector2(width, 13), INK)
	_ellipse(_stage, base, Vector2(width - 3, 10), _accent.darkened(0.1))
	_ellipse(_stage, base + Vector2(0, -2), Vector2(width - 12, 5), Color(_accent.lightened(0.4), 0.85))


func _ellipse(item: CanvasItem, at: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		points.append(at + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	item.draw_colored_polygon(points, color)


# --- Confetti -----------------------------------------------------------------------

func _seed_confetti() -> void:
	_pieces.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var colors: Array[Color] = [_accent, _accent.lightened(0.35), GOLD, Color.WHITE, Color(0.98, 0.45, 0.14), Color(0.22, 0.52, 1.0)]
	for i in CONFETTI:
		_pieces.append({
			"pos": Vector2(rng.randf(), rng.randf_range(-1.2, -0.02)),
			"fall": rng.randf_range(0.16, 0.3),
			"sway": rng.randf_range(0.6, 2.2),
			"phase": rng.randf() * TAU,
			"spin": rng.randf_range(-7.0, 7.0),
			"size": rng.randf_range(6.0, 12.0),
			"color": colors[i % colors.size()],
		})


func _update_confetti(delta: float) -> void:
	for piece in _pieces:
		var pos: Vector2 = piece["pos"]
		pos.y += float(piece["fall"]) * delta
		if pos.y > 1.05:
			pos.y -= 1.15
		piece["pos"] = pos
	_confetti.queue_redraw()


func _draw_confetti() -> void:
	var view := _confetti.size
	for piece in _pieces:
		var pos: Vector2 = piece["pos"]
		if pos.y < -0.05:
			continue
		var at := Vector2(pos.x * view.x + sin(_time * float(piece["sway"]) + float(piece["phase"])) * 24.0, pos.y * view.y)
		var turn := _time * float(piece["spin"]) + float(piece["phase"])
		var length := float(piece["size"])
		# Flutter: the width flips as the piece turns over.
		var width := length * 0.55 * absf(cos(turn * 1.3))
		_confetti.draw_set_transform(at, turn, Vector2.ONE)
		_confetti.draw_rect(Rect2(-length * 0.5, -width * 0.5, length, maxf(width, 1.0)), piece["color"])
	_confetti.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- Building -----------------------------------------------------------------------

func _card_box() -> StyleBoxFlat:
	var box := CartoonStyle.panel(Color(0.99, 0.98, 0.95), INK, 24, 6)
	box.border_color = INK
	box.shadow_color = Color(_accent, 0.55)
	box.shadow_size = 22
	box.shadow_offset = Vector2.ZERO
	return box


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.custom_minimum_size = Vector2(440 if _compact else 520, 0)
	_card.add_theme_stylebox_override("panel", _card_box())
	_card.visible = false
	center.add_child(_card)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 18)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 14)
	_card.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4 if _compact else 6)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(column)

	var ribbon_row := CenterContainer.new()
	ribbon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(ribbon_row)
	var ribbon := PanelContainer.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ribbon_box := StyleBoxFlat.new()
	ribbon_box.bg_color = INK
	ribbon_box.set_corner_radius_all(8)
	ribbon_box.skew = Vector2(-0.25, 0)
	ribbon_box.content_margin_left = 26
	ribbon_box.content_margin_right = 26
	ribbon_box.content_margin_top = 2
	ribbon_box.content_margin_bottom = 2
	ribbon.add_theme_stylebox_override("panel", ribbon_box)
	_ribbon = Label.new()
	CartoonStyle.style_label(_ribbon, 18 if _compact else 22, GOLD)
	ribbon.add_child(_ribbon)
	ribbon_row.add_child(ribbon)

	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.custom_minimum_size = Vector2(0, 118 if _compact else 170)
	_stage.draw.connect(_draw_stage)
	_art = FighterArt.new()
	_stage.add_child(_art)
	column.add_child(_stage)

	title_label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.text = "DRAW!"
	CartoonStyle.style_label(title_label, 30 if _compact else 38, GOLD, 10 if _compact else 12)
	column.add_child(title_label)

	_detail = Label.new()
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CartoonStyle.style_label(_detail, 15 if _compact else 17, Color(0.28, 0.32, 0.4))
	column.add_child(_detail)

	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 12)
	column.add_child(_buttons)
	var rematch := Button.new()
	rematch.text = "Rematch"
	rematch.custom_minimum_size = Vector2(170 if _compact else 190, 50 if _compact else 56)
	CartoonStyle.style_button(rematch, GOLD, INK, INK, 20 if _compact else 22, 14)
	rematch.pressed.connect(func() -> void: rematch_pressed.emit())
	_buttons.add_child(rematch)
	var change := Button.new()
	change.text = "Change Fighters"
	change.custom_minimum_size = Vector2(190 if _compact else 210, 50 if _compact else 56)
	CartoonStyle.style_button(change, Color(0.93, 0.3, 0.26), INK, Color.WHITE, 18 if _compact else 20, 14)
	change.pressed.connect(func() -> void: change_pressed.emit())
	_buttons.add_child(change)

	_confetti = Control.new()
	_confetti.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confetti.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confetti.draw.connect(_draw_confetti)
	_confetti.visible = false
	add_child(_confetti)
