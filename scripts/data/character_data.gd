class_name CharacterData
extends Resource

@export var fighter_id: String = ""
@export var display_name: String = "Fighter"
@export var tagline: String = ""
@export var max_hp: float = 100.0
@export var body_color: Color = Color(0.25, 0.6, 0.95, 1.0)
@export var head_color: Color = Color(1.0, 0.86, 0.72, 1.0)
@export var accent_color: Color = Color(0.95, 0.3, 0.3, 1.0)
## Optional photo head (oval-masked RGBA). When set, FighterArt draws it in
## place of the vector head and its hat/visor/beard; the body costume stays.
@export var face_texture: Texture2D
@export var weapon: WeaponData
