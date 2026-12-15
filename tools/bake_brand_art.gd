extends SceneTree
## Bakes the web build's loading-screen picture (resources/ui/splash.png) and the app
## icon (resources/ui/icon.png) from the game's own art: the versus backdrop, the
## title with its beanies, and the four starting fighters (the unlockable fighters stay
## a surprise). Needs a display (it renders), e.g.:
##   xvfb-run godot --path . -s tools/bake_brand_art.gd

const SPLASH_SIZE := Vector2i(1280, 720)
const ICON_SIZE := Vector2i(512, 512)
const STARTERS := ["captain_barnaby", "chef_bruno", "nova_spark", "rico_skater"]
const FRAMES_TO_SETTLE := 12
const WeaponArt = preload("res://scripts/fx/weapon_art.gd")

var _splash: SubViewport
var _icon: SubViewport
var _frame := 0


func _initialize() -> void:
	for autoload in ["SceneFader", "FpsMeter"]:
		var node := root.get_node_or_null(autoload)
		if node is CanvasItem:
			(node as CanvasItem).visible = false
		elif node is CanvasLayer:
			(node as CanvasLayer).visible = false
	_splash = _viewport(SPLASH_SIZE)
	_build_splash(_splash)
	_icon = _viewport(ICON_SIZE)
	_build_icon(_icon)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < FRAMES_TO_SETTLE:
		return false
	_save(_splash, "res://resources/ui/splash.png")
	_save(_icon, "res://resources/ui/icon.png")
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


static func _backdrop(size: Vector2) -> Control:
	var backdrop := Control.new()
	backdrop.size = size
	backdrop.draw.connect(func() -> void: CartoonStyle.draw_versus_backdrop(backdrop, size, 0.6))
	return backdrop


## The loading screen: the backdrop, the title and the four starters on their marks. The
## bottom stays calm: the page's progress bar sits there.
func _build_splash(viewport: SubViewport) -> void:
	var size := Vector2(SPLASH_SIZE)
	viewport.add_child(_backdrop(size))
	var logo := GameLogo.new(86)
	viewport.add_child(logo)
	logo.size = Vector2(size.x, 130)
	logo.position = Vector2(0, 70)
	for i in STARTERS.size():
		var art := FighterArt.new()
		art.character = load("res://resources/roster/%s.tres" % STARTERS[i])
		art.grounded = true
		var left_side := i < 2
		art.scale = Vector2(-1.9 if not left_side else 1.9, 1.9)
		art.position = Vector2(size.x * 0.5 + (float(i) - 1.5) * 250.0, 560)
		# A soft pool of light under each fighter.
		var glow := Node2D.new()
		glow.position = art.position + Vector2(0, 4)
		glow.draw.connect(func() -> void:
			var ring := PackedVector2Array()
			for k in 40:
				ring.append(Vector2.from_angle(TAU * k / 40.0) * Vector2(70, 14))
			Smooth.fill(glow, ring, Color(0.05, 0.07, 0.12, 0.35)))
		viewport.add_child(glow)
		viewport.add_child(art)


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
	var source := load("res://resources/roster/captain_barnaby.tres") as CharacterData
	var beanie := WeaponArt.new()
	beanie.set("weapon", source.weapon)
	beanie.set("primary_color", CartoonStyle.VERSUS_P1)
	beanie.set("accent_color", Color.WHITE)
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


func _save(viewport: SubViewport, path: String) -> void:
	var image := viewport.get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path(path))
	print("baked %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(error)])
