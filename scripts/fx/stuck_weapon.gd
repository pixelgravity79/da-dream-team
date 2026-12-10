class_name StuckWeapon
extends Node2D
## A thrown weapon left embedded where it came down: in a fighter (it moves with them,
## knockouts included) or in the ground. It is gone 5 seconds after landing: it stays
## LIFETIME seconds, then fades out over FADE.

const WeaponArt = preload("res://scripts/fx/weapon_art.gd")
const LIFETIME := 4.2
const FADE := 0.8
## How far past the contact point the weapon sinks in (px).
const EMBED := 7.0

var _age := 0.0


## A frozen copy of the projectile's art (pose, colours, clone and size included).
static func from_projectile(projectile: Projectile) -> StuckWeapon:
	var stuck := StuckWeapon.new()
	stuck.name = "StuckWeapon"
	var art := WeaponArt.new()
	art.weapon = projectile.weapon
	art.primary_color = projectile.primary_color
	art.accent_color = projectile.accent_color
	if is_instance_valid(projectile.shooter):
		art.clone_character = projectile.shooter.character_data
	var source := projectile.get_node_or_null("Visual") as Node2D
	if source != null:
		art.scale = source.scale
		art.rotation = source.global_rotation
	stuck.add_child(art)
	return stuck


## Places it at `contact`, pushed EMBED px along the direction it was travelling.
func embed(parent: Node, contact: Vector2, travel: Vector2) -> void:
	parent.add_child(self)
	var direction := travel.normalized() if travel.length() > 1.0 else Vector2.DOWN
	global_transform = Transform2D(0.0, contact + direction * EMBED)


func _process(delta: float) -> void:
	_age += delta
	if _age <= LIFETIME:
		return
	modulate.a = 1.0 - (_age - LIFETIME) / FADE
	if modulate.a <= 0.0:
		queue_free()
