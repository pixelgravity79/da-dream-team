class_name ProjectileHit
extends RefCounted
## One contact produced by Projectile's swept shape cast.

## Projectile centre at first contact.
var position: Vector2 = Vector2.ZERO
## Last position before contact (outside every shape); bounces restart from here.
var safe_position: Vector2 = Vector2.ZERO
## Surface normal for terrain contacts; the reversed travel direction otherwise.
var normal: Vector2 = Vector2.UP
## Fraction of this tick's motion travelled before contact (0..1).
var travel_fraction: float = 1.0
var collider: Object
## Set when a fighter hitbox was struck.
var fighter: Fighter
## "head" / "torso" / "limb" for hitbox contacts, "" for terrain.
var zone: String = ""


func is_fighter_hit() -> bool:
	return fighter != null


func is_terrain_hit() -> bool:
	return fighter == null and zone == ""
