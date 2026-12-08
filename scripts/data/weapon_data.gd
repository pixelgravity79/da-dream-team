class_name WeaponData
extends Resource

enum SpecialType { DASH_BOOST, TRIPLE_SPLIT, SHOCKWAVE_BOUNCE, VERTICAL_DROP, HAT_TRICK, BONE_RAIN }

@export var weapon_name: String = "Starter Weapon"
@export var base_damage: float = 25.0
@export var gravity_scale: float = 1.0
@export var launch_speed_multiplier: float = 1.0
@export var spin_speed: float = 10.0
@export var special_type: SpecialType = SpecialType.DASH_BOOST
@export var special_power: float = 1.5
@export var primary_color: Color = Color(0.95, 0.35, 0.25, 1.0)
@export var accent_color: Color = Color(1.0, 0.85, 0.2, 1.0)
## When true, every throw rolls its own bright hue (see Projectile.primary_color);
## primary_color/accent_color above are only the aim-preview and fallback colors.
@export var random_color: bool = false
## When true, the thrower hurls mini copies of themself: WeaponArt draws the shooter's
## own fighter (photo head included) instead of the weapon art for its special type.
@export var throws_clone: bool = false
@export_multiline var description: String = ""
