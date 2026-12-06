class_name SkyDecor
extends Control
## The extra in a map's sky (MapTheme palette "sky"), drawn in screen space.
##   Behind the world (foreground = false): "sun" (a big low sun) or "stars" (twinkling
##   stars and a crescent moon).
##   In front of it (foreground = true): "snow" (drifting flakes) or "embers" (sparks
##   rising from the lava).

var style := ""
var foreground := false
var _time := 0.0
var _points: Array[Vector3] = []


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
	visible = _wants_drawing()


func _wants_drawing() -> bool:
	if foreground:
		return style == "snow" or style == "embers"
	return style == "sun" or style == "stars"


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	var view := size
	match style:
		"sun":
			var center := Vector2(view.x * 0.78, view.y * 0.36)
			for ring in 5:
				draw_circle(center, view.y * (0.2 - ring * 0.025), Color(1.0, 0.92, 0.6, 0.1))
			draw_circle(center, view.y * 0.09, Color(1.0, 0.94, 0.62))
		"stars":
			for p in _points:
				var twinkle := 0.45 + 0.55 * (0.5 + 0.5 * sin(_time * (1.5 + p.z * 3.0) + p.z * 40.0))
				draw_circle(Vector2(p.x * view.x, p.y * view.y), 1.0 + p.z * 1.6, Color(1, 1, 0.9, twinkle))
			var moon := Vector2(view.x * 0.8, view.y * 0.18)
			var radius := view.y * 0.06
			draw_circle(moon, radius * 2.2, Color(0.85, 0.9, 1.0, 0.08))
			draw_circle(moon, radius, Color(0.98, 0.96, 0.85))
			draw_circle(moon + Vector2(radius * 0.45, -radius * 0.2), radius * 0.85, Color(0.1, 0.12, 0.3))
		"snow":
			for p in _points:
				var y := fposmod(p.y + _time * (0.05 + 0.06 * p.z), 1.05) - 0.03
				var x := p.x * view.x + sin(_time * (0.8 + p.z) + p.z * 20.0) * 18.0
				draw_circle(Vector2(x, y * view.y), 1.5 + p.z * 2.5, Color(1, 1, 1, 0.85))
		"embers":
			for p in _points:
				var y := 1.03 - fposmod(p.y + _time * (0.05 + 0.08 * p.z), 1.06)
				var x := p.x * view.x + sin(_time * (1.2 + p.z * 2.0) + p.z * 30.0) * 14.0
				var glow := 0.5 + 0.5 * sin(_time * 6.0 + p.z * 50.0)
				draw_circle(Vector2(x, y * view.y), 1.5 + p.z * 2.0, Color(1.0, 0.55 + 0.3 * glow, 0.2, 0.55 + 0.4 * glow))
