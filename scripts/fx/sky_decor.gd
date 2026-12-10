class_name SkyDecor
extends Control
## The extra in a map's sky (MapTheme palette "sky"), drawn in screen space.
##   Behind the world (foreground = false): "sun" (a big low sun), "stars" (twinkling
##   stars and a crescent moon) or "birds" (small flocks flying across the sky now and
##   then, flapping and gliding; flock_started lets the sound follow them).
##   In front of it (foreground = true): "snow" (drifting flakes) or "embers" (sparks
##   rising from the lava).

var style := ""
var foreground := false
var _time := 0.0
var _points: Array[Vector3] = []

## A flock has just started across the sky: its size, and whether it flies to the right.
signal flock_started(size: int, to_right: bool)
## Seconds between flocks.
const FLOCK_GAP := Vector2(6.0, 14.0)
## Each bird: {x, y (shares of the screen), speed (shares/s), scale, flap phase, flap rate}.
var birds: Array[Dictionary] = []
var _next_flock := 2.5
var _rng := RandomNumberGenerator.new()


func setup(sky_style: String, in_front: bool) -> void:
	style = sky_style
	foreground = in_front
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	_points.clear()
	var count := 0
	match style:
		"stars": count = 0 if foreground else 90
		"snow": count = 70 if foreground else 0
		"embers": count = 40 if foreground else 0
	for i in count:
		# x, y as shares of the screen, z a per-point random.
		_points.append(Vector3(rng.randf(), rng.randf() * (0.62 if style == "stars" else 1.0), rng.randf()))
	birds.clear()
	_rng.randomize()
	_next_flock = _rng.randf_range(1.5, 4.0)
	visible = _wants_drawing()


func _wants_drawing() -> bool:
	if foreground:
		return style == "snow" or style == "embers"
	return style == "sun" or style == "stars" or style == "birds"


func _process(delta: float) -> void:
	if not visible:
		return
	# Potato Mode: no snow, embers or bird flocks.
	if PotatoMode.enabled() and (foreground or style == "birds"):
		if not birds.is_empty() or foreground:
			birds.clear()
			queue_redraw()
		return
	_time += delta
	if style == "birds" and not foreground:
		_update_birds(delta)
	queue_redraw()


## Sends a new flock across now and then, and moves the ones in the air.
func _update_birds(delta: float) -> void:
	_next_flock -= delta
	if _next_flock <= 0.0:
		_next_flock = _rng.randf_range(FLOCK_GAP.x, FLOCK_GAP.y)
		start_flock()
	for bird in birds:
		bird["x"] = float(bird["x"]) + float(bird["speed"]) * delta
		bird["flap"] = float(bird["flap"]) + float(bird["rate"]) * delta
	birds = birds.filter(func(bird: Dictionary) -> bool: return float(bird["x"]) > -0.2 and float(bird["x"]) < 1.2)


## A loose V of 1-6 birds entering from one side, high in the sky.
func start_flock() -> void:
	var to_right := _rng.randf() < 0.5
	var size := _rng.randi_range(1, 6)
	var depth := _rng.randf_range(0.6, 1.0)
	var speed := _rng.randf_range(0.05, 0.085) * depth * (1.0 if to_right else -1.0)
	var lead := Vector2(-0.08 if to_right else 1.08, _rng.randf_range(0.2, 0.34))
	for i in size:
		var rank := (i + 1) / 2
		var side := 1.0 if i % 2 == 1 else -1.0
		birds.append({
			"x": lead.x - signf(speed) * rank * 0.035 + _rng.randf_range(-0.008, 0.008),
			"y": lead.y + side * rank * 0.025 + _rng.randf_range(-0.01, 0.01),
			"speed": speed * _rng.randf_range(0.97, 1.03),
			"scale": depth * _rng.randf_range(0.85, 1.15),
			"flap": _rng.randf_range(0.0, TAU),
			"rate": _rng.randf_range(10.0, 13.0),
		})
	flock_started.emit(size, to_right)


## One bird as a silhouette: a small body with two wings that flap, then hold still for a
## glide every few seconds.
func _draw_bird(bird: Dictionary, view: Vector2) -> void:
	var at := Vector2(float(bird["x"]) * view.x, float(bird["y"]) * view.y + sin(float(bird["flap"]) * 0.25) * view.y * 0.004)
	var length := view.y * 0.018 * float(bird["scale"])
	var flap := float(bird["flap"])
	var gliding := fmod(flap, TAU * 8.0) > TAU * 5.0
	var lift := 0.15 if gliding else sin(flap)
	var color := Color(0.16, 0.22, 0.3, 0.55 + 0.3 * float(bird["scale"]))
	var facing := signf(float(bird["speed"]))
	var tip_y := -lift * length * 0.75
	var elbow_y := -lift * length * 0.35 - length * 0.12
	for side in [-1.0, 1.0]:
		var wing := PackedVector2Array([
			at,
			at + Vector2(side * length * 0.45, elbow_y),
			at + Vector2(side * length, tip_y + length * 0.05),
		])
		draw_polyline(wing, color, maxf(1.5, length * 0.16), true)
	draw_line(at - Vector2(facing * length * 0.18, 0), at + Vector2(facing * length * 0.22, -length * 0.02), color, maxf(2.0, length * 0.2), true)


func _draw() -> void:
	if PotatoMode.enabled() and foreground:
		return
	var view := size
	match style:
		"sun":
			var center := Vector2(view.x * 0.78, view.y * 0.36)
			for ring in 5:
				draw_circle(center, view.y * (0.2 - ring * 0.025), Color(1.0, 0.92, 0.6, 0.1))
			draw_circle(center, view.y * 0.09, Color(1.0, 0.94, 0.62))
		"birds":
			for bird in birds:
				_draw_bird(bird, view)
		"stars":
			var dots := _Dots.new()
			for p in _points:
				var twinkle := 0.45 + 0.55 * (0.5 + 0.5 * sin(_time * (1.5 + p.z * 3.0) + p.z * 40.0))
				dots.add(Vector2(p.x * view.x, p.y * view.y), 1.0 + p.z * 1.6, Color(1, 1, 0.9, twinkle))
			dots.draw(self)
			var moon := Vector2(view.x * 0.8, view.y * 0.18)
			var radius := view.y * 0.06
			draw_circle(moon, radius * 2.2, Color(0.85, 0.9, 1.0, 0.08))
			draw_circle(moon, radius, Color(0.98, 0.96, 0.85))
			draw_circle(moon + Vector2(radius * 0.45, -radius * 0.2), radius * 0.85, Color(0.1, 0.12, 0.3))
		"snow":
			var dots := _Dots.new()
			for p in _points:
				var y := fposmod(p.y + _time * (0.05 + 0.06 * p.z), 1.05) - 0.03
				var x := p.x * view.x + sin(_time * (0.8 + p.z) + p.z * 20.0) * 18.0
				dots.add(Vector2(x, y * view.y), 1.5 + p.z * 2.5, Color(1, 1, 1, 0.85))
			dots.draw(self)
		"embers":
			var dots := _Dots.new()
			for p in _points:
				var y := 1.03 - fposmod(p.y + _time * (0.05 + 0.08 * p.z), 1.06)
				var x := p.x * view.x + sin(_time * (1.2 + p.z * 2.0) + p.z * 30.0) * 14.0
				var glow := 0.5 + 0.5 * sin(_time * 6.0 + p.z * 50.0)
				dots.add(Vector2(x, y * view.y), 1.5 + p.z * 2.0, Color(1.0, 0.55 + 0.3 * glow, 0.2, 0.55 + 0.4 * glow))
			dots.draw(self)


## Many small round dots (stars, snowflakes, embers) as one batch: one draw call for all
## of them, instead of one per dot (90 stars were thousands of draw calls a frame). Each
## dot is a little fan with a soft one-pixel rim, so it stays smooth.
class _Dots:
	const SIDES := 8
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func add(center: Vector2, radius: float, color: Color) -> void:
		var first := points.size()
		points.append(center)
		colors.append(color)
		var clear := Color(color, 0.0)
		for i in SIDES:
			var dir := Vector2.from_angle(TAU * i / SIDES)
			points.append(center + dir * maxf(radius - 0.5, 0.3))
			colors.append(color)
			points.append(center + dir * (radius + 0.7))
			colors.append(clear)
		for i in SIDES:
			var inner := first + 1 + i * 2
			var outer := inner + 1
			var next_inner := first + 1 + ((i + 1) % SIDES) * 2
			var next_outer := next_inner + 1
			indices.append_array([first, inner, next_inner, inner, outer, next_outer, inner, next_outer, next_inner])

	func draw(item: CanvasItem) -> void:
		if indices.is_empty():
			return
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), indices, points, colors)
