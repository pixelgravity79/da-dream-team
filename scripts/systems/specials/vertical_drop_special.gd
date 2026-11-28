class_name VerticalDropSpecial
extends WeaponSpecial
## Captain Barnaby, Anchor Hook: tap to kill all horizontal motion and plunge
## straight down at BASE_DROP_SPEED * special_power. The heavy anchor ignores
## wind for the rest of its flight, so a tap directly above a head is a headshot.

const BASE_DROP_SPEED: float = 420.0


static func get_drop_speed(drop_power: float) -> float:
	return BASE_DROP_SPEED * drop_power


func get_special_type() -> int:
	return WeaponData.SpecialType.VERTICAL_DROP


func get_display_name() -> String:
	return "Vertical Drop"


func _on_activate(projectile: Projectile) -> void:
	projectile.velocity = Vector2(0.0, get_drop_speed(power))
	projectile.wind_factor = 0.0
	projectile.gravity_suspend_time = 0.0
