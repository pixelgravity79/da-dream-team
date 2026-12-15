extends SceneTree
## Bakes the loading-screen pictures and the app icon from the game's own art: the versus
## backdrop, the title with its beanies, and the four starting fighters (the unlockable
## fighters stay a surprise). Needs a display (it renders), e.g.:
##   xvfb-run godot --path . -s tools/bake_brand_art.gd
##
## - web/loading_landscape.jpg (1920x1080) and web/loading_portrait.jpg (1080x1920): the
##   sharp pictures the web page picks between for the screen it is on (the head include in
##   export_presets.cfg; the deploy workflow copies them next to index.html). The page fills
##   the whole screen with them, trimming whichever edges that screen's shape does not fit,
##   so both are drawn "cover safe": the title and the fighters keep to the middle (any shape
##   from an ultrawide monitor to a 4:3 tablet keeps them whole) and the bottom stays calm
##   for the page's progress bar. web/ holds a .gdignore, so they stay out of the game files.
## - resources/ui/splash.png (1280x720): the landscape picture made small. The page shows it
##   first (it comes with the page), and it is the engine's boot splash.
## - resources/ui/icon.png (512x512).

const WIDE_SIZE := Vector2i(1920, 1080)
const TALL_SIZE := Vector2i(1080, 1920)
const SPLASH_SIZE := Vector2i(1280, 720)
const ICON_SIZE := Vector2i(512, 512)
const JPG_QUALITY := 0.86
const NAVY := Color(0.07, 0.09, 0.15)
const STARTERS := ["captain_barnaby", "chef_bruno", "nova_spark", "rico_skater"]
const FRAMES_TO_SETTLE := 12
const WeaponArt = preload("res://scripts/fx/weapon_art.gd")

var _wide: SubViewport
var _tall: SubViewport
var _icon: SubViewport
var _frame := 0


func _initialize() -> void:
	for autoload in ["SceneFader", "FpsMeter"]:
		var node := root.get_node_or_null(autoload)
		if node is CanvasItem:
			(node as CanvasItem).visible = false
		elif node is CanvasLayer:
			(node as CanvasLayer).visible = false
	_wide = _viewport(WIDE_SIZE)
	_build_wide(_wide)
	_tall = _viewport(TALL_SIZE)
	_build_tall(_tall)
	_icon = _viewport(ICON_SIZE)
	_build_icon(_icon)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < FRAMES_TO_SETTLE:
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://web"))
	var wide := _picture(_wide)
	_save_jpg(wide, "res://web/loading_landscape.jpg")
	var small := wide.duplicate() as Image
	small.resize(SPLASH_SIZE.x, SPLASH_SIZE.y, Image.INTERPOLATE_CUBIC)
	_save_png(small, "res://resources/ui/splash.png")
	_save_jpg(_picture(_tall), "res://web/loading_portrait.jpg")
	_save_png(_icon.get_texture().get_image(), "res://resources/ui/icon.png")
	return true


func _viewport(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	root.add_child(viewport)
	return viewport


## The loading pictures sit on the page's navy, so their soft edges blend into it.
static func _floor(size: Vector2) -> ColorRect:
	var floor_rect := ColorRect.new()
	floor_rect.color = NAVY
	floor_rect.size = size
	return floor_rect


static func _backdrop(size: Vector2, lean_share: float = 0.12, slash_top: float = 0.14) -> Control:
	var backdrop := Control.new()
	backdrop.size = size
	backdrop.draw.connect(func() -> void:
		CartoonStyle.draw_versus_backdrop(backdrop, size, 0.6, lean_share, slash_top))
	return backdrop


## A starter on its mark with a soft pool of light under it. The first two face right
## (Player 1's side), the others face left.
static func _add_fighter(viewport: SubViewport, index: int, feet: Vector2, size: float) -> void:
	var art := FighterArt.new()
	art.character = load("res://resources/roster/%s.tres" % STARTERS[index])
	art.grounded = true
	art.scale = Vector2(size if index < 2 else -size, size)
	art.position = feet
	var glow := Node2D.new()
	glow.position = feet + Vector2(0, 2.0 * size)
	glow.draw.connect(func() -> void:
		var ring := PackedVector2Array()
		for k in 40:
			ring.append(Vector2.from_angle(TAU * k / 40.0) * Vector2(37.0, 7.4) * size)
		Smooth.fill(glow, ring, Color(0.05, 0.07, 0.12, 0.35)))
	viewport.add_child(glow)
	viewport.add_child(art)


## Landscape: the title across the top and the four starters in a row. Kept inside the
## middle 75% across and 74% down, which an ultrawide (2.4:1) or 4:3 screen still shows.
func _build_wide(viewport: SubViewport) -> void:
	var size := Vector2(WIDE_SIZE)
	viewport.add_child(_floor(size))
	viewport.add_child(_backdrop(size))
	var logo := GameLogo.new(124)
	viewport.add_child(logo)
	logo.size = Vector2(size.x, 200)
	logo.position = Vector2(0, 262 - 100)
	for i in STARTERS.size():
		_add_fighter(viewport, i, Vector2(size.x * 0.5 + (float(i) - 1.5) * 345.0, 768), 2.75)


## Upright: the title on two lines, then the starters two by two, Player 1's pair on the
## orange side facing Player 2's on the blue. Kept inside the middle 82% across (tall
## phones) and 75% down (an upright tablet), with the bottom left for the page's turn-your-
## device hint and progress bar.
func _build_tall(viewport: SubViewport) -> void:
	var size := Vector2(TALL_SIZE)
	viewport.add_child(_floor(size))
	viewport.add_child(_backdrop(size, 0.03, 0.31))
	var title := StackedTitle.new()
	title.size = Vector2(size.x, 320)
	title.position = Vector2(0, 268)
	viewport.add_child(title)
	# Player 1's and Player 2's beanies either side of BEANIE.
	var font_size := StackedTitle.FONT_SIZE
	var word := title.get_theme_default_font().get_string_size(GameLogo.TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	for side in 2:
		var direction := -1.0 if side == 0 else 1.0
		var beanie := _beanie(side)
		beanie.scale = Vector2.ONE * font_size / 36.0
		beanie.rotation = direction * 0.3
		beanie.position = title.position + Vector2(size.x * 0.5 + direction * (word * 0.5 + font_size * 0.62), font_size * 0.52)
		viewport.add_child(beanie)
	# The back pair a little closer together than the front pair.
	for i in STARTERS.size():
		var column := -1.0 if i < 2 else 1.0
		var row := i % 2
		_add_fighter(viewport, i, Vector2(size.x * 0.5 + column * (205.0 + 50.0 * row), 948.0 + row * 398.0), 2.45)


## The icon: a rounded square of the versus backdrop with a big beanie in the middle.
func _build_icon(viewport: SubViewport) -> void:
	var size := Vector2(ICON_SIZE)
	var holder := Control.new()
	holder.size = size
	holder.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	holder.draw.connect(func() -> void:
		holder.draw_style_box(CartoonStyle.panel(Color.WHITE, Color.WHITE, 112, 0), Rect2(Vector2.ZERO, size)))
	viewport.add_child(holder)
	holder.add_child(_backdrop(size))
	var beanie := _beanie(0)
	beanie.scale = Vector2(9.4, 9.4)
	beanie.position = size * 0.5 + Vector2(0, 30)
	holder.add_child(beanie)
	# An ink rim round the rounded square.
	var rim := Control.new()
	rim.size = size
	rim.draw.connect(func() -> void:
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.set_corner_radius_all(112)
		box.set_border_width_all(14)
		box.border_color = Color(0.08, 0.1, 0.16)
		box.anti_aliasing = true
		rim.draw_style_box(box, Rect2(Vector2.ZERO, size)))
	viewport.add_child(rim)


## Player 1's orange beanie (side 0) or Player 2's blue one (side 1).
static func _beanie(side: int) -> Node2D:
	var source := load("res://resources/roster/captain_barnaby.tres") as CharacterData
	var beanie := WeaponArt.new()
	beanie.set("weapon", source.weapon)
	beanie.set("primary_color", CartoonStyle.VERSUS_P1 if side == 0 else CartoonStyle.VERSUS_P2)
	beanie.set("accent_color", Color.WHITE)
	return beanie


## The rendered picture without its alpha (the loading pictures are opaque).
static func _picture(viewport: SubViewport) -> Image:
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


static func _save_png(image: Image, path: String) -> void:
	var error := image.save_png(ProjectSettings.globalize_path(path))
	print("baked %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(error)])


static func _save_jpg(image: Image, path: String) -> void:
	var error := image.save_jpg(ProjectSettings.globalize_path(path), JPG_QUALITY)
	print("baked %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(error)])


## The title on two lines for the upright picture: BEANIE in white over MASTERS in gold,
## lettered like GameLogo.
class StackedTitle extends Control:
	const FONT_SIZE := 140
	const LINE_GAP := 1.04

	func _draw() -> void:
		var font := get_theme_default_font()
		var outline := maxi(int(FONT_SIZE * 0.26), 6)
		var shadow := Vector2(0, FONT_SIZE * 0.09)
		for row in 2:
			var text := GameLogo.TITLE if row == 0 else GameLogo.SUBTITLE
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
			var at := Vector2((size.x - width) * 0.5, FONT_SIZE * 0.86 + row * FONT_SIZE * LINE_GAP)
			draw_string_outline(font, at + shadow, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, outline, GameLogo.INK)
			draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, outline, GameLogo.INK)
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE if row == 0 else GameLogo.GOLD)
