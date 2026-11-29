class_name TripleSplitSpecial
extends WeaponSpecial
## Electric Master, Arc Orb: tap to split into round(special_power) mini-bolts
## (3 for Nova). The centre bolt keeps the exact original heading; the others fan
## out over SPREAD_DEGREES. Each bolt deals FRAGMENT_DAMAGE_FACTOR of the base damage.

const FRAGMENT_SCENE_PATH := "res://scenes/projectiles/mini_bolt.tscn"
const SPREAD_DEGREES: float = 22.0
const FRAGMENT_DAMAGE_FACTOR: float = 0.7
const MIN_FRAGMENTS: int = 2


## Headings for `count` fragments spread evenly around `base_angle`.
static func get_fragment_angles(base_angle: float, count: int, spread_degrees: float = SPREAD_DEGREES) -> PackedFloat32Array:
	var angles := PackedFloat32Array()
	if count <= 1:
		angles.append(base_angle)
		return angles
	var spread: float = deg_to_rad(spread_degrees)
	for i in count:
		angles.append(base_angle - spread * 0.5 + spread * float(i) / float(count - 1))
	return angles


func get_special_type() -> int:
	return WeaponData.SpecialType.TRIPLE_SPLIT


func get_display_name() -> String:
	return "Triple Split"


func get_fragment_count() -> int:
	return maxi(MIN_FRAGMENTS, roundi(power))


func _on_activate(projectile: Projectile) -> void:
	# Loaded at runtime (not preloaded): mini_bolt.tscn inherits projectile.tscn,
	# which references this script through SpecialFactory.
	var scene: PackedScene = projectile.fragment_scene
	if scene == null:
		scene = load(FRAGMENT_SCENE_PATH) as PackedScene
	var speed: float = projectile.velocity.length()
	var fragment_damage: float = projectile.damage_multiplier * FRAGMENT_DAMAGE_FACTOR
	for angle: float in get_fragment_angles(projectile.velocity.angle(), get_fragment_count()):
		projectile.spawn_fragment(scene, Vector2.from_angle(angle) * speed, fragment_damage)
	projectile.resolve()
