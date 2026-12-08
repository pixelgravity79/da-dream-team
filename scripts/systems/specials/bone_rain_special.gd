class_name BoneRainSpecial
extends WeaponSpecial
## Top Dog, Bone: tap mid-air for Bone Rain. With a bark, the bone bursts into
## round(special_power) mini bones (3) that pop up a little and rain down, spread out
## around where the bone was: a shower for landing on a head from above, or for
## catching someone who stands between the bones. Each mini bone deals
## FRAGMENT_DAMAGE_FACTOR of the throw's damage.

const FRAGMENT_SCENE_PATH := "res://scenes/projectiles/mini_bolt.tscn"
## How far apart the bones spread sideways (px/s), how much forward speed they keep,
## and the little hop they make before falling.
const SPREAD_SPEED: float = 110.0
const KEEP_X: float = 0.3
const POP_SPEED: float = 140.0
const FRAGMENT_DAMAGE_FACTOR: float = 0.65


## The mini bones' velocities right after the burst.
static func fragment_velocities(velocity: Vector2, count: int) -> PackedVector2Array:
	var velocities := PackedVector2Array()
	for i in count:
		var side := 0.0 if count <= 1 else lerpf(-1.0, 1.0, float(i) / float(count - 1))
		velocities.append(Vector2(velocity.x * KEEP_X + side * SPREAD_SPEED, -POP_SPEED))
	return velocities


func get_special_type() -> int:
	return WeaponData.SpecialType.BONE_RAIN


func get_display_name() -> String:
	return "Bone Rain"


func get_fragment_count() -> int:
	return maxi(2, roundi(power))


func _on_activate(projectile: Projectile) -> void:
	var scene: PackedScene = projectile.fragment_scene
	if scene == null:
		scene = load(FRAGMENT_SCENE_PATH) as PackedScene
	var damage := projectile.damage_multiplier * FRAGMENT_DAMAGE_FACTOR
	for velocity in fragment_velocities(projectile.velocity, get_fragment_count()):
		projectile.spawn_fragment(scene, velocity, damage)
	projectile.resolve()
