class_name HealthBar
extends ProgressBar
## A cartoon health bar, drawn by hand: an ink capsule with a glossy fill that turns from
## green to yellow to red as health drops. A hit leaves a pale "damage trail" that
## drains away after a moment, and the fill flashes; under a third of health it pulses.
## The fill glides to its new size rather than jumping.
## Thin notches mark every TICK_HP hit points.
##
## It is still a ProgressBar (value / max_value), so code that sets those keeps working.

const INK := Color(0.08, 0.1, 0.16, 1)
const HIGH := Color(0.36, 0.86, 0.36)
const MID := Color(1.0, 0.76, 0.2)
const LOW := Color(0.95, 0.27, 0.24)
const EMPTY := Color(0.17, 0.2, 0.27)
const TRAIL := Color(1.0, 0.93, 0.72)
## Hit points between notches.
const TICK_HP := 25.0
## How long the trail waits before draining (s), and how fast it drains (share/s).
const TRAIL_HOLD := 0.45
const TRAIL_SPEED := 0.9

## Ink outline width (px).
@export var outline := 3.0

var _trail := 1.0
var _hold := 0.0
var _flash := 0.0
var _time := 0.0
var _last_value := -1.0
## The fill as drawn: it glides to the real share (ratio) instead of jumping.
var _shown := 1.0


func _ready() -> void:
	show_percentage = false
	for style in ["background", "fill"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_last_value = value
	_trail = ratio()
	_shown = ratio()
	value_changed.connect(_on_value_changed)


## Share of health left, 0 to 1.
func ratio() -> float:
	var span := max_value - min_value
	return clampf((value - min_value) / span, 0.0, 1.0) if span > 0.0 else 0.0


## The fill colour for a share of health.
static func color_for(share: float) -> Color:
	if share > 0.6:
		return HIGH
	if share > 0.35:
		return MID.lerp(HIGH, (share - 0.35) / 0.25)
	return LOW.lerp(MID, clampf((share - 0.15) / 0.2, 0.0, 1.0))


func trail_ratio() -> float:
	return _trail


func _on_value_changed(new_value: float) -> void:
	if _last_value >= 0.0 and new_value < _last_value - 0.01:
		# A hit: the trail keeps the old amount for a moment.
		_hold = TRAIL_HOLD
		_flash = 1.0
	elif new_value > _last_value:
		# Healed or reset (a new match): no trail.
		_trail = ratio()
	_last_value = new_value
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var target := ratio()
	var gliding := absf(_shown - target) > 0.0015
	_shown = lerpf(_shown, target, 1.0 - exp(-16.0 * delta)) if gliding else target
	var animating := gliding or _flash > 0.0 or _trail > target or target < 0.35
	_flash = maxf(0.0, _flash - delta * 4.0)
	if _hold > 0.0:
		_hold -= delta
	elif _trail > target:
		_trail = maxf(target, _trail - delta * TRAIL_SPEED)
	if _trail < target:
		_trail = target
	if animating:
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if rect.size.x < 4.0 or rect.size.y < 4.0:
		return
	var radius := int(rect.size.y * 0.5)
	# Ink capsule and a dark well.
	_capsule(rect, INK, radius)
	var well := rect.grow(-outline)
	var inner_radius := maxi(radius - int(outline), 1)
	_capsule(well, EMPTY, inner_radius)
	draw_rect(Rect2(well.position + Vector2(inner_radius * 0.5, well.size.y * 0.62), Vector2(well.size.x - inner_radius, well.size.y * 0.2)), Color(0, 0, 0, 0.18))
	var share := _shown
	# The damage trail behind the fill.
	if _trail > share + 0.001:
		_capsule(Rect2(well.position, Vector2(well.size.x * _trail, well.size.y)), TRAIL, inner_radius)
	if share > 0.0:
		var fill := color_for(share)
		if share < 0.35:
			fill = fill.lightened(0.18 * (0.5 + 0.5 * sin(_time * 8.0)))
		fill = fill.lerp(Color.WHITE, _flash * 0.7)
		var bar := Rect2(well.position, Vector2(maxf(well.size.x * share, well.size.y), well.size.y))
		_capsule(bar, fill.darkened(0.22), inner_radius)
		# Lighter body and a glossy shine on top.
		var body := Rect2(bar.position, Vector2(bar.size.x, bar.size.y * 0.72))
		_capsule(body, fill, inner_radius)
		var shine_h := maxf(bar.size.y * 0.22, 1.5)
		var shine := Rect2(bar.position + Vector2(inner_radius * 0.6, bar.size.y * 0.16), Vector2(maxf(bar.size.x - inner_radius * 1.2, 0.0), shine_h))
		if shine.size.x > 2.0:
			_capsule(shine, Color(1, 1, 1, 0.45), int(shine_h * 0.5))
	# Notches every TICK_HP.
	if max_value > TICK_HP:
		var hp := TICK_HP
		while hp < max_value - 1.0:
			var x := well.position.x + well.size.x * (hp / max_value)
			draw_line(Vector2(x, well.position.y + 2.0), Vector2(x, well.end.y - 2.0), Color(INK, 0.35), 1.5)
			hp += TICK_HP


func _capsule(rect: Rect2, color: Color, radius: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(mini(radius, int(minf(rect.size.x, rect.size.y) * 0.5)))
	box.anti_aliasing = true
	draw_style_box(box, rect)
