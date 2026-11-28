class_name FighterPortrait
extends Control

var art := FighterArt.new()
var character: CharacterData:
	set(value):
		character = value
		art.character = value


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	resized.connect(_layout_art)
	_layout_art()


func _layout_art() -> void:
	var fit := minf(size.x / 90.0, size.y / 158.0)
	art.scale = Vector2.ONE * fit
	art.position = Vector2(size.x * 0.5, size.y - 4.0)
