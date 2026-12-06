class_name HatTrickSpecial
extends WeaponSpecial
## Hat Expert, Rubber Duck: tap mid-air for a Hat Trick. The duck quacks and hops
## straight back up (HOP_SPEED × special_power) keeping KEEP_X of its forward speed: a
## second arc, for clearing a tall spire or coming down on a head from above. Like every
## special it hits harder once used (WeaponSpecial.DEFAULT_DAMAGE_BONUS).

const HOP_SPEED: float = 560.0
const KEEP_X: float = 0.8


## The duck's velocity right after the hop.
static func hop_velocity(velocity: Vector2, hop_power: float) -> Vector2:
	return Vector2(velocity.x * KEEP_X, -HOP_SPEED * hop_power)


func get_special_type() -> int:
	return WeaponData.SpecialType.HAT_TRICK


func get_display_name() -> String:
	return "Hat Trick"


func _on_activate(projectile: Projectile) -> void:
	projectile.velocity = hop_velocity(projectile.velocity, power)
	projectile.gravity_suspend_time = 0.0
	projectile.spin_scale = -projectile.spin_scale
