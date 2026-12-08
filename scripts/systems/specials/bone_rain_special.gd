class_name BoneRainSpecial
extends WeaponSpecial
## Top Dog, Bone: tap mid-air for Bone Rain. With a bark, the bone stops dead and drops
## straight down (like a vertical drop: no sideways speed, no wind), then duplicates:
## two more bones fan out to either side as they fall, three in all. Aim the tap over a
## head: the middle bone lands on it and the copies catch anyone beside it.
##
## The middle bone hits as hard as any special (WeaponSpecial bonus); each copy deals
## COPY_DAMAGE_FACTOR of that.

const FRAGMENT_SCENE_PATH := "res://scenes/projectiles/mini_bolt.tscn"
## How fast the bones drop, and how fast the copies spread to the sides (px/s).
const DROP_SPEED: float = 520.0
const SPREAD_SPEED: float = 150.0
const COPY_DAMAGE_FACTOR: float = 0.5


## The bones' velocities right after the tap: the middle one (the original) first, then
## the copies to its left and right.
static func bone_velocities(count: int) -> PackedVector2Array:
	var velocities := PackedVector2Array([Vector2(0.0, DROP_SPEED)])
	for i in maxi(count - 1, 0):
		var side := -1.0 if i % 2 == 0 else 1.0
		velocities.append(Vector2(side * SPREAD_SPEED * (1 + i / 2), DROP_SPEED))
	return velocities


func get_special_type() -> int:
	return WeaponData.SpecialType.BONE_RAIN


func get_display_name() -> String:
	return "Bone Rain"


func get_bone_count() -> int:
	return maxi(2, roundi(power))


func _on_activate(projectile: Projectile) -> void:
	var velocities := bone_velocities(get_bone_count())
	# The drop: the original plunges straight down, ignoring the wind from here on.
	projectile.velocity = velocities[0]
	projectile.wind_factor = 0.0
	projectile.gravity_suspend_time = 0.0
	# Then the copies (they inherit the no-wind drop from the original).
	var scene: PackedScene = projectile.fragment_scene
	if scene == null:
		scene = load(FRAGMENT_SCENE_PATH) as PackedScene
	var damage := projectile.damage_multiplier * COPY_DAMAGE_FACTOR
	for i in range(1, velocities.size()):
		projectile.spawn_fragment(scene, velocities[i], damage)
