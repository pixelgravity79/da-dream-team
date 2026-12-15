class_name TutorialCoach
extends Control
## The tutorial's coach (Arena.tutorial_mode): a card under the wind box that teaches the
## game one step at a time (see STEPS) and waits for the player to really do each thing:
## aim, throw, hit the dummy, land a headshot, use the weapon's special, beat the wind.
## Animated hints point the way on the field: a finger showing the drag, an arrow over
## the dummy, a ring round its head, "TAP!" by the weapon in the air, a glow round the
## wind box. A finished step chimes and turns the card green; the next one starts on the
## player's next turn. Steps can be skipped. The arena keeps every turn with the player;
## the coach sets the wind for each step and keeps the dummy's health topped up.

signal step_started(index: int)
signal finished

enum Goal { DRAG, THROW, HIT, HEADSHOT, SPECIAL, WIND_HIT, NEXT, FINISH }

## Each step: its goal, title and text. {press}, {release} and {tap} read right for a
## touch screen or a mouse; {special} is the player's weapon's special move.
const STEPS: Array[Dictionary] = [
	{"goal": Goal.DRAG, "title": "Aim", "text": "{press} anywhere and drag toward where you want to throw. The dots show the path. A longer drag throws harder."},
	{"goal": Goal.THROW, "title": "Throw!", "text": "{release} to throw at the dummy."},
	{"goal": Goal.HIT, "title": "Hit the dummy", "text": "Line the dots up with the dummy, then throw. No rush: it's your turn again after every throw."},
	{"goal": Goal.HEADSHOT, "title": "Go for the head", "text": "Hits on the head do extra damage. Aim a little higher, at the dummy's head!"},
	{"goal": Goal.SPECIAL, "title": "Use your special", "text": "Every weapon has a special move. While your weapon is flying, {tap} to use it: {special}!"},
	{"goal": Goal.WIND_HIT, "title": "Mind the wind", "text": "The WIND box at the top shows which way it blows. Wind pushes your throw, and the dots don't show it, so aim into the wind!"},
	{"goal": Goal.NEXT, "title": "Big hits", "text": "Steep, high throws hit harder: watch the +% DMG while you aim. Big hits knock fighters back, and anyone knocked off a cliff takes extra damage!"},
	{"goal": Goal.FINISH, "title": "You're ready!", "text": "Players take turns. Knock your opponent's health down to zero to win. Pick your fighters and press FIGHT!"},
]
## What the card says after a throw that missed the step's goal.
const RETRY := {
	Goal.HIT: "So close! Change the angle, or drag further for more power.",
	Goal.HEADSHOT: "Almost! Aim a little higher, at the head.",
	Goal.SPECIAL: "Throw, then {tap} while the weapon is still in the air.",
	Goal.WIND_HIT: "The wind pushed it! Aim further into the wind.",
}
## The card's title when a step is done.
const CHEERS := {
	Goal.THROW: "NICE THROW!",
	Goal.HIT: "NICE HIT!",
	Goal.HEADSHOT: "HEADSHOT!",
	Goal.SPECIAL: "AWESOME!",
	Goal.WIND_HIT: "YOU BEAT THE WIND!",
}
## The wind during "Mind the wind": blowing back towards the player, at half strength.
const WIND_STEP_LEVEL := -5
## The dummy is healed back to full when it drops below this.
const DUMMY_REFILL_BELOW := 400.0
## A finger drag for the "Aim" hint, in screen pixels.
const DRAG_HINT_LENGTH := 150.0
const DRAG_HINT_CYCLE := 2.2
const GREEN := Color(0.42, 0.9, 0.46)

var arena: Node
var turn_manager: TurnManager
var drag_aim: DragAimController

## The current step (STEPS.size() once the tutorial is over and the player practises).
var step := -1
var _goal_met := false
var _tries := 0
## What the last throw did (a throw can do several lessons at once).
var _throw_hit := false
var _throw_head := false
var _time := 0.0
var _compact := false
var _card: PanelContainer
var _chip: Label
var _counter: Label
var _dots: Control
var _title: Label
var _body: Label
var _buttons: HBoxContainer
var _skip: Button
var _next: Button
var _play: Button
var _practise: Button
var _sfx: UiSfx
var _pop: Tween
## The field hints, drawn over the card (a parent draws under its children).
var _hints: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compact = DeviceProfile.compact_ui()
	_build()
	_sfx = UiSfx.new()
	add_child(_sfx)
	if turn_manager != null:
		turn_manager.match_started.connect(_on_match_started)
		turn_manager.turn_started.connect(_on_turn_started)
		turn_manager.turn_ended.connect(_on_turn_ended)
		turn_manager.shot_fired.connect(_on_shot_fired)
		turn_manager.fighter_hit.connect(_on_fighter_hit)
		turn_manager.special_activated.connect(_on_special_activated)
	_card.visible = false


# --- Steps ---------------------------------------------------------------------------

func goal() -> int:
	return STEPS[step]["goal"] if step >= 0 and step < STEPS.size() else -1


## The step that teaches `which` goal.
static func step_of(which: int) -> int:
	for i in STEPS.size():
		if STEPS[i]["goal"] == which:
			return i
	return -1


func is_practising() -> bool:
	return step >= STEPS.size()


func _player() -> Fighter:
	return arena.get("player_one") as Fighter if arena != null else null


func _dummy() -> Fighter:
	return arena.get("player_two") as Fighter if arena != null else null


func _on_match_started(_roster: Array) -> void:
	start_step(0)


func start_step(index: int) -> void:
	step = index
	_goal_met = false
	_tries = 0
	if is_practising():
		_card.visible = false
		return
	_apply_wind()
	_show_step()
	step_started.emit(step)


## Moves on to the next step, skipping any the last throw already did (a first throw
## that hits, a hit that was a headshot).
func advance() -> void:
	var next := step + 1
	while next < STEPS.size():
		var next_goal: int = STEPS[next]["goal"]
		if (next_goal == Goal.HIT and _throw_hit) or (next_goal == Goal.HEADSHOT and _throw_head):
			next += 1
			continue
		break
	start_step(next)


## The SKIP button: this step is done, on to the next one.
func skip_step() -> void:
	if is_practising() or goal() == Goal.FINISH:
		return
	_play_sound(UiSfx.Cue.SWITCH)
	_throw_hit = false
	_throw_head = false
	advance()


## The last step's PLAY A MATCH: back to the select screen to play for real.
func finish_tutorial() -> void:
	GameSettings.set_tutorial_seen(true)
	finished.emit()
	if arena != null and arena.has_method("leave_to_select"):
		arena.call("leave_to_select")


## The last step's KEEP PRACTISING: the card goes and the dummy stays.
func keep_practising() -> void:
	GameSettings.set_tutorial_seen(true)
	finished.emit()
	start_step(STEPS.size())


func _complete() -> void:
	if _goal_met or is_practising():
		return
	_goal_met = true
	_title.text = CHEERS.get(goal(), "NICE!")
	_title.add_theme_color_override("font_color", GREEN)
	_body.text = "Get ready for the next step..."
	_skip.visible = false
	_card.add_theme_stylebox_override("panel", _card_style(GREEN))
	_bump()
	_play_sound(UiSfx.Cue.STEP)


func _on_turn_started(fighter: Fighter, _turn: int) -> void:
	if fighter != _player():
		return
	_refill_dummy()
	if _goal_met and goal() != Goal.DRAG:
		advance()
	else:
		_apply_wind()


func _on_turn_ended(fighter: Fighter) -> void:
	if fighter != _player() or _goal_met or not RETRY.has(goal()):
		return
	_tries += 1
	_body.text = _fill(RETRY[goal()])
	_bump()


func _on_shot_fired(fighter: Fighter, _shot: Projectile) -> void:
	if fighter != _player():
		return
	_throw_hit = false
	_throw_head = false
	if goal() == Goal.DRAG:
		# Dragged and let go in one go: both lessons at once.
		start_step(step_of(Goal.THROW))
	if goal() == Goal.THROW:
		_complete()


func _on_fighter_hit(target: Fighter, attacker: Fighter, _damage: float, zone: String) -> void:
	if attacker != _player() or not TrainingDummy.is_dummy(target):
		return
	_throw_hit = true
	var head := zone == DamageCalculator.ZONE_HEAD
	_throw_head = _throw_head or head
	match goal():
		Goal.HIT:
			_complete()
			if head:
				_title.text = CHEERS[Goal.HEADSHOT]
		Goal.HEADSHOT:
			if head:
				_complete()
		Goal.WIND_HIT:
			if turn_manager.wind_system == null or turn_manager.wind_system.level != 0:
				_complete()


func _on_special_activated(fighter: Fighter, _shot: Projectile, _type: int) -> void:
	if fighter == _player() and goal() == Goal.SPECIAL:
		_complete()


## Calm air for every lesson but the wind one (practice keeps the game's own wind).
func _apply_wind() -> void:
	if is_practising() or turn_manager == null or turn_manager.wind_system == null:
		return
	var level := WIND_STEP_LEVEL if goal() == Goal.WIND_HIT else 0
	if turn_manager.wind_system.level != level:
		turn_manager.wind_system.set_level(level)


func _refill_dummy() -> void:
	var dummy := _dummy()
	if dummy != null and dummy.current_hp < DUMMY_REFILL_BELOW:
		dummy.set_match_max_hp(TrainingDummy.HP)


func _process(delta: float) -> void:
	_time += delta
	if goal() == Goal.DRAG and not _goal_met and drag_aim != null and drag_aim.drag_active and DragAimController.is_commit_drag(drag_aim.drag_screen, drag_aim.commit_drag_px):
		# Aiming: straight on to "let go to throw".
		_play_sound(UiSfx.Cue.PICK)
		start_step(step_of(Goal.THROW))
	# The card turns see-through while the shot flies behind it, and a little while the
	# aiming dots do (it stays readable: the dots arc behind it on most throws).
	var target := 1.0
	if _card.visible:
		match _covered_by():
			Cover.SHOT: target = 0.3
			Cover.DOTS: target = 0.8
	_card.modulate.a = move_toward(_card.modulate.a, target, delta * 5.0)
	_hints.queue_redraw()


# --- The card ------------------------------------------------------------------------

func _build() -> void:
	_card = PanelContainer.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", _card_style(GameUI.GOLD))
	# Between the two health panels, under the wind box.
	var width := 500.0 if _compact else 540.0
	_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_card.offset_left = -width * 0.5
	_card.offset_right = width * 0.5
	_card.offset_top = 86.0 if _compact else 100.0
	_card.grow_vertical = Control.GROW_DIRECTION_END
	_card.draw.connect(GameUI.draw_stripes.bind(_card))
	add_child(_card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2 if _compact else 4)
	_card.add_child(column)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 10)
	column.add_child(top)
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip_box := CartoonStyle.panel(GameUI.GOLD, GameUI.INK, 8, 2)
	chip_box.content_margin_left = 8
	chip_box.content_margin_right = 8
	chip.add_theme_stylebox_override("panel", chip_box)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chip = Label.new()
	_chip.text = "TUTORIAL"
	CartoonStyle.style_label(_chip, 12 if _compact else 13, GameUI.INK)
	chip.add_child(_chip)
	top.add_child(chip)
	_dots = Control.new()
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.custom_minimum_size = Vector2(STEPS.size() * 16.0, 18)
	_dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dots.draw.connect(_draw_step_dots)
	top.add_child(_dots)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_counter = Label.new()
	CartoonStyle.style_label(_counter, 12 if _compact else 13, GameUI.SOFT, 3)
	top.add_child(_counter)
	_title = Label.new()
	CartoonStyle.style_label(_title, 24 if _compact else 28, GameUI.GOLD, 6)
	column.add_child(_title)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	CartoonStyle.style_label(_body, 15 if _compact else 17, Color.WHITE, 4)
	column.add_child(_body)
	_buttons = HBoxContainer.new()
	_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	_buttons.add_theme_constant_override("separation", 10)
	column.add_child(_buttons)
	var button_size := Vector2(0, 40 if _compact else 44)
	_skip = GameUI.chunky_button("SKIP", Color(0.22, 0.25, 0.36), GameUI.SOFT, 14, Vector2(96, button_size.y))
	_skip.name = "SkipButton"
	_skip.pressed.connect(skip_step)
	_next = GameUI.chunky_button("NEXT", GameUI.GOLD, GameUI.INK, 16, Vector2(130, button_size.y))
	_next.name = "NextButton"
	_next.pressed.connect(func() -> void:
		_play_sound(UiSfx.Cue.PICK)
		advance())
	_practise = GameUI.chunky_button("KEEP PRACTISING", Color(0.22, 0.25, 0.36), GameUI.SOFT, 14, Vector2(170, button_size.y))
	_practise.name = "PractiseButton"
	_practise.pressed.connect(keep_practising)
	_play = GameUI.chunky_button("PLAY A MATCH", GameUI.GOLD, GameUI.INK, 16, Vector2(170, button_size.y))
	_play.name = "PlayButton"
	_play.pressed.connect(finish_tutorial)
	for button: Button in [_skip, _next, _practise, _play]:
		_buttons.add_child(button)
	_hints = Control.new()
	_hints.name = "Hints"
	_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hints.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hints.draw.connect(_draw_hints)
	add_child(_hints)


static func _card_style(border: Color) -> StyleBoxFlat:
	var box := GameUI.card_style(border, 16)
	box.border_color = border
	box.bg_color = Color(GameUI.NAVY, 0.94)
	return box


func _show_step() -> void:
	var current: Dictionary = STEPS[step]
	_card.visible = true
	_card.add_theme_stylebox_override("panel", _card_style(GameUI.GOLD))
	_title.text = current["title"]
	_title.add_theme_color_override("font_color", GameUI.GOLD)
	_body.text = _fill(current["text"])
	_counter.text = "STEP %d OF %d" % [step + 1, STEPS.size()]
	var step_goal: int = current["goal"]
	_skip.visible = RETRY.has(step_goal)
	_next.visible = step_goal == Goal.NEXT
	_play.visible = step_goal == Goal.FINISH
	_practise.visible = step_goal == Goal.FINISH
	_buttons.visible = _skip.visible or _next.visible or _play.visible
	_dots.queue_redraw()
	_bump()


## The card gives a little bounce (a new step, a cheer, a retry).
func _bump() -> void:
	if _pop != null and _pop.is_valid():
		_pop.kill()
	_card.pivot_offset = Vector2(_card.size.x * 0.5, 0)
	_card.scale = Vector2.ONE * 0.95
	_pop = create_tween()
	_pop.tween_property(_card, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _fill(text: String) -> String:
	var touch := DeviceProfile.touch
	var player := _player()
	var special := "its special move"
	if player != null and player.get_weapon() != null:
		special = WeaponLabels.special_name(player.get_weapon().special_type)
	return text.format({
		"press": "Touch" if touch else "Click",
		"release": "Lift your finger" if touch else "Let go of the mouse button",
		"tap": "tap anywhere" if touch else "click (or press Space)",
		"special": special,
	})


func _draw_step_dots() -> void:
	for i in STEPS.size():
		var at := Vector2(8.0 + i * 16.0, _dots.size.y * 0.5)
		if i < step:
			_dots.draw_circle(at, 5.0, GameUI.GOLD, true, -1, true)
		elif i == step:
			_dots.draw_circle(at, 6.5, GameUI.INK, true, -1, true)
			_dots.draw_circle(at, 5.0, Color.WHITE, true, -1, true)
		else:
			_dots.draw_arc(at, 4.5, 0, TAU, 20, Color(GameUI.SOFT, 0.5), 1.5, true)


func _play_sound(cue: UiSfx.Cue) -> void:
	if _sfx != null:
		_sfx.play(cue)


# --- Hints on the field --------------------------------------------------------------

## Where `local` (in `node`'s own space) is on screen.
static func _on_screen(node: Node2D, local: Vector2) -> Vector2:
	return node.get_global_transform_with_canvas() * local


func _world_to_screen(world: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * world


enum Cover { NOTHING, DOTS, SHOT }


## What is behind the card: the shot in the air, the aiming dots, or nothing.
func _covered_by() -> Cover:
	var rect := _card.get_global_rect().grow(8.0)
	if turn_manager == null:
		return Cover.NOTHING
	var shot := turn_manager.get_focus_projectile()
	if shot != null and is_instance_valid(shot) and rect.has_point(_world_to_screen(shot.render_position())):
		return Cover.SHOT
	if turn_manager.state == TurnManager.State.AIMING and arena != null:
		var preview := arena.get_node_or_null("TrajectoryPreview") as TrajectoryPreview
		if preview != null and preview.visible:
			for dot in preview.get_dots():
				if rect.has_point(_world_to_screen(dot)):
					return Cover.DOTS
	return Cover.NOTHING


func _draw_hints() -> void:
	if turn_manager == null or is_practising() or _goal_met:
		return
	var player := _player()
	var dummy := _dummy()
	if player == null or dummy == null:
		return
	var aiming := turn_manager.state == TurnManager.State.AIMING and turn_manager.current_fighter == player
	match goal():
		Goal.DRAG:
			if aiming and (drag_aim == null or not drag_aim.drag_active):
				_draw_drag_hint(player, dummy)
		Goal.HIT, Goal.WIND_HIT:
			if aiming:
				_draw_target_arrow(dummy)
		Goal.HEADSHOT:
			if aiming:
				_draw_head_ring(dummy)
		Goal.SPECIAL:
			_draw_tap_hint()
	if goal() == Goal.WIND_HIT and arena != null:
		var wind := arena.get_node_or_null("HUD/WindIndicator") as Control
		if wind != null and wind.is_visible_in_tree():
			_draw_glow_rect(wind.get_global_rect())


## A finger pressing near the player, dragging up toward the dummy, and letting go.
func _draw_drag_hint(player: Fighter, dummy: Fighter) -> void:
	var chest := _on_screen(player, Vector2(0, -80))
	var toward := (_on_screen(dummy, Vector2(0, -80)) - chest).normalized()
	if toward.is_zero_approx():
		toward = Vector2.RIGHT
	var direction := toward.rotated(-0.6 * signf(toward.x if absf(toward.x) > 0.01 else 1.0))
	var start := chest + direction * 70.0
	var finish := start + direction * DRAG_HINT_LENGTH
	var u := fmod(_time, DRAG_HINT_CYCLE) / DRAG_HINT_CYCLE
	var alpha := 1.0 - smoothstep(0.85, 1.0, u)
	var travel := smoothstep(0.15, 0.7, u)
	var finger := start.lerp(finish, travel)
	# The trail of the drag so far.
	var steps := int(travel * 9.0)
	for k in steps + 1:
		var at := start.lerp(finish, float(k) / 9.0)
		_hints.draw_circle(at, 3.2, Color(1, 1, 1, 0.75 * alpha), true, -1, true)
	# Press ripple at the start, release ripple at the end.
	if u < 0.2:
		_hints.draw_arc(start, 16.0 + u * 90.0, 0, TAU, 32, Color(1, 1, 1, (0.2 - u) * 4.0), 3.0, true)
	if u > 0.7 and u < 0.9:
		_hints.draw_arc(finish, 16.0 + (u - 0.7) * 110.0, 0, TAU, 32, Color(1, 1, 1, (0.9 - u) * 4.0), 3.0, true)
	var pressed := u > 0.08 and u < 0.74
	_hints.draw_circle(finger + Vector2(0, 3), 17.0, Color(0, 0, 0, 0.25 * alpha), true, -1, true)
	_hints.draw_circle(finger, 17.0, Color(GameUI.INK, alpha), true, -1, true)
	_hints.draw_circle(finger, 13.5 if pressed else 14.5, Color(1, 1, 1, 0.95 * alpha), true, -1, true)
	_hints.draw_circle(finger, 5.0, Color(GameUI.GOLD, alpha), true, -1, true)


## A bouncing gold arrow over the dummy, above its nameplate.
func _draw_target_arrow(dummy: Fighter) -> void:
	var tip := _on_screen(dummy, Vector2(0, -150))
	var plate := dummy.get_node_or_null("UI") as Control
	if plate != null and plate.is_visible_in_tree():
		tip.y = minf(tip.y, (plate.get_global_transform_with_canvas() * Vector2.ZERO).y)
	tip += Vector2(0, -6.0 - 8.0 * absf(sin(_time * 4.0)))
	var arrow := PackedVector2Array([
		tip, tip + Vector2(-16, -18), tip + Vector2(-7, -18), tip + Vector2(-7, -40),
		tip + Vector2(7, -40), tip + Vector2(7, -18), tip + Vector2(16, -18),
	])
	var outline := arrow.duplicate()
	outline.append(arrow[0])
	_hints.draw_colored_polygon(arrow, GameUI.GOLD)
	_hints.draw_polyline(outline, GameUI.INK, 3.5, true)


## A pulsing gold ring round the dummy's head.
func _draw_head_ring(dummy: Fighter) -> void:
	var center := _on_screen(dummy, FighterArt.PHOTO_HEAD_CENTER)
	var zoom := absf(dummy.get_global_transform_with_canvas().get_scale().y)
	var radius := 40.0 * zoom * (1.0 + 0.08 * sin(_time * 5.0))
	_hints.draw_arc(center, radius, 0, TAU, 48, GameUI.INK, 7.0, true)
	_hints.draw_arc(center, radius, 0, TAU, 48, GameUI.GOLD, 4.0, true)


## "TAP!" (or "CLICK!") by the player's weapon while it is in the air.
func _draw_tap_hint() -> void:
	if turn_manager.state != TurnManager.State.IN_FLIGHT:
		return
	var shot := turn_manager.get_focus_projectile()
	if shot == null or not is_instance_valid(shot) or shot.special_used:
		return
	var at := _world_to_screen(shot.render_position())
	var pulse := 0.5 + 0.5 * sin(_time * 9.0)
	_hints.draw_arc(at, 26.0 + 6.0 * pulse, 0, TAU, 32, GameUI.INK, 6.0, true)
	_hints.draw_arc(at, 26.0 + 6.0 * pulse, 0, TAU, 32, GameUI.GOLD, 3.0, true)
	var word := "TAP!" if DeviceProfile.touch else "CLICK!"
	var font := get_theme_default_font()
	var size := 26
	var width := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var spot := at + Vector2(-width * 0.5, -44.0)
	_hints.draw_string_outline(font, spot, word, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 7, GameUI.INK)
	_hints.draw_string(font, spot, word, HORIZONTAL_ALIGNMENT_LEFT, -1, size, GameUI.GOLD)


## A pulsing gold glow round `rect` (the wind box).
func _draw_glow_rect(rect: Rect2) -> void:
	var grown := rect.grow(6.0 + 3.0 * sin(_time * 5.0))
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.set_corner_radius_all(18)
	box.set_border_width_all(4)
	box.border_color = GameUI.GOLD
	box.anti_aliasing = true
	_hints.draw_style_box(box, grown)
