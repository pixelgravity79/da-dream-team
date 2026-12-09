class_name GameLogo
extends Control
## The game's title, "BEANIE MASTERS": white and gold lettering with a thick ink
## outline and a drop shadow, between two bobbing beanies (Player 1 orange on the left,
## Player 2 blue on the right).

const TITLE := "BEANIE"
const SUBTITLE := "MASTERS"
const INK := Color(0.08, 0.1, 0.16, 1)
const GOLD := Color(1.0, 0.82, 0.2)
const WeaponArt = preload("res://scripts/fx/weapon_art.gd")
const BEANIE_SOURCE := "res://resources/roster/captain_barnaby.tres"

## Tapped (only when `clickable`): the select screen counts taps for Brain Freeze.
signal tapped

var font_size := 44
## Takes clicks and taps (it squashes a little each time). Off: clicks pass through.
var clickable := false:
	set(value):
		clickable = value
		mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
var _poke := 0.0
var _time := 0.0
var _beanies: Array[Node2D] = []


func _init(size_px: int = 44) -> void:
	font_size = size_px


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE
	var font := get_theme_default_font()
	var width := font.get_string_size(_full_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	custom_minimum_size = Vector2(width + font_size * 3.0, font_size * 1.42)
	var source := load(BEANIE_SOURCE) as CharacterData
	for side in 2:
		var beanie := WeaponArt.new()
		if source != null:
			beanie.set("weapon", source.weapon)
		beanie.set("primary_color", CartoonStyle.VERSUS_P1 if side == 0 else CartoonStyle.VERSUS_P2)
		beanie.set("accent_color", Color.WHITE)
		# Shown as a cached picture: the knitted beanie is many draw calls live.
		var picture := ArtSnapshot.new(beanie, Rect2(-19, -25, 38, 40))
		add_child(picture)
		_beanies.append(picture)


## Only the title itself (the words and the beanies beside them) takes clicks; the rest of
## this wide strip lets them through, so taps meant for the buttons along the top never
## land on the title.
func _has_point(point: Vector2) -> bool:
	return title_rect().has_point(point)


## Where the title is drawn, beanies included (local coordinates).
func title_rect() -> Rect2:
	var width := get_theme_default_font().get_string_size(_full_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + font_size * 2.4
	var height := font_size * 1.15
	return Rect2((size.x - width) * 0.5, (size.y - height) * 0.5, width, height)


func _gui_input(event: InputEvent) -> void:
	var press := (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
	if clickable and press:
		_poke = 1.0
		accept_event()
		tapped.emit()


func _full_text() -> String:
	return "%s %s" % [TITLE, SUBTITLE]


func _process(delta: float) -> void:
	_time += delta
	_poke = move_toward(_poke, 0.0, delta * 5.0)
	pivot_offset = size * 0.5
	scale = Vector2(1.0 + 0.06 * _poke, 1.0 - 0.08 * _poke)
	var font := get_theme_default_font()
	var width := font.get_string_size(_full_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	for side in _beanies.size():
		var direction := -1.0 if side == 0 else 1.0
		var bob := sin(_time * 3.0 + side * PI) * font_size * 0.08
		var beanie := _beanies[side]
		beanie.scale = Vector2.ONE * font_size / 30.0
		beanie.position = Vector2(size.x * 0.5 + direction * (width * 0.5 + font_size * 0.75), size.y * 0.5 + bob)
		beanie.rotation = direction * (0.25 + 0.1 * sin(_time * 3.0 + side * PI))
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var title_width := font.get_string_size(TITLE + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var width := font.get_string_size(_full_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := Vector2((size.x - width) * 0.5, size.y * 0.5 + font_size * 0.36)
	var outline := maxi(int(font_size * 0.26), 6)
	var shadow := Vector2(0, font_size * 0.09)
	for part in [[TITLE, origin, Color.WHITE], [SUBTITLE, origin + Vector2(title_width, 0), GOLD]]:
		var text: String = part[0]
		var at: Vector2 = part[1]
		draw_string_outline(font, at + shadow, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, INK)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, INK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, part[2])
