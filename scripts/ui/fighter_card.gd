class_name FighterCard
extends Button
## One roster card on the character select screen.

signal chosen(index: int)

const P1_BORDER := Color(0.95, 0.42, 0.16, 1)
const P2_BORDER := Color(0.22, 0.48, 0.95, 1)
const IDLE_BORDER := Color(0.12, 0.14, 0.2, 1)

var roster_index: int = -1
var character: CharacterData

var _slot: int = -1
var _compact := false

@onready var stripe: ColorRect = $Margin/Column/Stripe
@onready var portrait: FighterPortrait = $Margin/Column/Portrait
@onready var name_label: Label = $Margin/Column/NameLabel
@onready var tagline_label: Label = $Margin/Column/TaglineLabel
@onready var weapon_label: Label = $Margin/Column/WeaponLabel
@onready var special_label: Label = $Margin/Column/SpecialLabel
@onready var hp_label: Label = $Margin/Column/HpLabel


func _ready() -> void:
	text = ""
	clip_text = true
	pressed.connect(_on_pressed)
	if character != null:
		_apply_text()
		portrait.character = character
		portrait.queue_redraw()
		stripe.color = character.accent_color
	CartoonStyle.style_label(name_label, 20, Color(0.12, 0.14, 0.2))
	CartoonStyle.style_label(tagline_label, 13, Color(0.32, 0.36, 0.44))
	CartoonStyle.style_label(weapon_label, 15, Color(0.12, 0.32, 0.52))
	CartoonStyle.style_label(special_label, 14, Color(0.62, 0.22, 0.18))
	CartoonStyle.style_label(hp_label, 13, Color(0.22, 0.38, 0.28))
	_apply_compact()
	_restyle()


## Phone layout: shorter portrait, no tagline, slightly smaller type.
func set_compact(compact: bool) -> void:
	_compact = compact
	if is_node_ready():
		_apply_compact()


func _apply_compact() -> void:
	if not _compact:
		return
	portrait.custom_minimum_size = Vector2(0, 84)
	tagline_label.visible = false
	CartoonStyle.style_label(name_label, 17, Color(0.12, 0.14, 0.2))
	CartoonStyle.style_label(weapon_label, 14, Color(0.12, 0.32, 0.52))
	CartoonStyle.style_label(special_label, 13, Color(0.62, 0.22, 0.18))
	CartoonStyle.style_label(hp_label, 12, Color(0.22, 0.38, 0.28))


func setup(index: int, data: CharacterData) -> void:
	roster_index = index
	character = data
	if not is_node_ready():
		return
	_apply_text()
	portrait.character = data
	portrait.queue_redraw()
	if data != null:
		stripe.color = data.accent_color
	_restyle()


func set_slot(slot: int) -> void:
	_slot = slot
	if is_node_ready():
		_apply_text()
		_restyle()


func _apply_text() -> void:
	if character == null:
		return
	var prefix := ""
	if _slot == 0:
		prefix = "P1 | "
	elif _slot == 1:
		prefix = "P2 | "
	name_label.text = prefix + character.display_name
	tagline_label.text = character.tagline
	if character.weapon != null:
		weapon_label.text = character.weapon.weapon_name
		special_label.text = WeaponLabels.special_name(character.weapon.special_type)
	else:
		weapon_label.text = ""
		special_label.text = ""
	hp_label.text = "HP %d" % int(round(character.max_hp))


func _restyle() -> void:
	var border := IDLE_BORDER
	var width := 4
	if _slot == 0:
		border = P1_BORDER
		width = 7
	elif _slot == 1:
		border = P2_BORDER
		width = 7
	var bg := Color(0.97, 0.98, 1.0)
	var normal := CartoonStyle.panel(bg, border, 18, width)
	var hover := CartoonStyle.panel(bg.lightened(0.04), border, 18, width)
	var pressed_box := CartoonStyle.panel(Color(0.93, 0.95, 0.98), border, 18, width)
	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", pressed_box)
	add_theme_stylebox_override("focus", CartoonStyle.panel(bg, border.lightened(0.15), 18, width + 1))


func _on_pressed() -> void:
	if roster_index >= 0:
		chosen.emit(roster_index)
