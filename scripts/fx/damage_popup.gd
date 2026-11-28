class_name DamagePopup
extends Node2D
## Floating combat text. Rises, pops, then fades.

var text: String = ""
var color: Color = Color.WHITE
var font_size: int = 32
var duration: float = 0.9
var rise: float = 72.0

var _age: float = 0.0


func setup(p_text: String, p_color: Color, p_size: int, p_duration: float, p_rise: float) -> void:
	text = p_text
	color = p_color
	font_size = p_size
	duration = maxf(p_duration, 0.05)
	rise = p_rise


func _process(delta: float) -> void:
	_age += delta
	global_position.y -= rise * delta
	var grow := 1.0
	if _age < 0.12:
		grow = lerpf(0.45, 1.16, _age / 0.12)
	else:
		grow = lerpf(1.16, 1.0, clampf((_age - 0.12) / 0.14, 0.0, 1.0))
	scale = Vector2.ONE * grow
	var fade_start := duration * 0.55
	if _age > fade_start:
		modulate.a = 1.0 - clampf((_age - fade_start) / (duration - fade_start), 0.0, 1.0)
	else:
		modulate.a = 1.0
	queue_redraw()
	if _age >= duration:
		queue_free()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if font == null or text.is_empty():
		return
	var measure := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := Vector2(-measure.x * 0.5, measure.y * 0.32)
	var outline := maxi(4, int(font_size / 7.0))
	draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Color(0.08, 0.09, 0.14, 0.95))
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
