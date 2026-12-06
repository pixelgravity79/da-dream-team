class_name VerticalDropSpecial
extends WeaponSpecial
## Beanie Master, RNG Beanie: tap to kill all horizontal motion and plunge
## straight down at BASE_DROP_SPEED * special_power. The plunging beanie ignores
## wind for the rest of its flight, so a tap directly above a head is a headshot.

const BASE_DROP_SPEED: float = 420.0
## A plunging beanie hits much harder than a plain throw.
const DAMAGE_BONUS: float = 1.5


static func get_drop_speed(drop_power: float) -> float:
	return BASE_DROP_SPEED * drop_power


func get_special_type() -> int:
	return WeaponData.SpecialType.VERTICAL_DROP


func get_display_name() -> String:
	return "Vertical Drop"


func get_damage_bonus() -> float:
	return DAMAGE_BONUS


func _on_activate(projectile: Projectile) -> void:
	projectile.velocity = Vector2(0.0, get_drop_speed(power))
	projectile.wind_factor = 0.0
	projectile.gravity_suspend_time = 0.0
