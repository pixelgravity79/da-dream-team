class_name WeaponSpecial
extends RefCounted
## Base class for a weapon's mid-air "tap" ability.
##
## SpecialFactory creates one instance per launched projectile. Subclasses
## override `_on_activate()` (runs once, on tap) and optionally `on_impact()`.
## Each special reads WeaponData.special_power as its own strength knob.

var weapon: WeaponData
var power: float = 1.0
var activated: bool = false


func _init(p_weapon: WeaponData = null) -> void:
	weapon = p_weapon
	if p_weapon != null:
		power = p_weapon.special_power


## WeaponData.SpecialType value, or -1 for the base class.
func get_special_type() -> int:
	return -1


func get_display_name() -> String:
	return "Special"


func can_activate(_projectile: Projectile) -> bool:
	return not activated


func activate(projectile: Projectile) -> void:
	activated = true
	_on_activate(projectile)


## Called on every impact before damage is applied. Return true if the special
## absorbed the impact and the projectile keeps flying (e.g. a bounce).
func on_impact(_projectile: Projectile, _hit: ProjectileHit) -> bool:
	return false


func _on_activate(_projectile: Projectile) -> void:
	pass
