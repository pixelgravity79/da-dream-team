class_name ArtSnapshot
extends Node2D
## Shows a drawing (a FighterArt, a WeaponArt...) as a picture: the drawing is rendered
## once into an off-screen viewport at the size it is shown on screen, and displayed as
## one sprite. A live drawing with crisp outlines is hundreds of draw calls every frame;
## the picture is one. Move, scale, rotate and tint this node as you would the drawing.
##
## It re-renders only when the on-screen size changes by more than RESCALE_STEP (or
## after refresh()), so animating the scale a little (breathing, bobbing) costs nothing.

const RESCALE_STEP := 0.06
const MAX_PIXELS_PER_UNIT := 5.0

## The drawing, inside the viewport (art units, like a Node2D child would be).
var content: Node2D
## The part of the drawing to keep, in art units.
var area: Rect2
var _viewport: SubViewport
var _sprite: Sprite2D
var _pixels := 0.0


func _init(art: Node2D, art_area: Rect2) -> void:
	content = art
	area = art_area
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_viewport.add_child(art)
	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_sprite.texture = _viewport.get_texture()
	add_child(_sprite)


## Renders the picture again (after the drawing changed: a new fighter, new colours).
func refresh() -> void:
	_pixels = 0.0
	_update()


func _ready() -> void:
	_update()


func _process(_delta: float) -> void:
	_update()


## Pixels on screen per art unit: re-render when that has changed noticeably.
func _update() -> void:
	if not is_inside_tree():
		return
	var shown := get_global_transform_with_canvas().get_scale().abs()
	var wanted := clampf(maxf(shown.x, shown.y) * get_viewport().get_final_transform().get_scale().x, 0.2, MAX_PIXELS_PER_UNIT)
	if _pixels > 0.0 and absf(wanted / _pixels - 1.0) < RESCALE_STEP:
		return
	_pixels = wanted
	_viewport.size = Vector2i(maxi(ceili(area.size.x * wanted), 1), maxi(ceili(area.size.y * wanted), 1))
	content.scale = Vector2.ONE * wanted
	content.position = -area.position * wanted
	_sprite.offset = area.position * wanted
	_sprite.scale = Vector2.ONE / wanted
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
