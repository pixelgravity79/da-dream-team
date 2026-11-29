class_name ShockwaveBounceSpecial
extends WeaponSpecial
## Beanie Expert, Snowflake: tap to arm the flake. On its next impact it
## releases a radial shockwave (splash damage with falloff, radius scaled by
## special_power). On terrain it also bounces back into the air for a second
## chance at a direct hit; on a fighter the direct hit lands and the wave splashes
## everyone else nearby. The wave can hurt the shooter too.

const SHOCKWAVE_SCENE := preload("res://scenes/projectiles/shockwave_ring.tscn")
const BASE_RADIUS: float = 110.0
const SPLASH_DAMAGE_FACTOR: float = 0.6
const BOUNCE_SPEED_FACTOR: float = 0.5
const MIN_BOUNCE_SPEED: float = 420.0

var has_bounced: bool = false


func get_special_type() -> int:
	return WeaponData.SpecialType.SHOCKWAVE_BOUNCE


func get_display_name() -> String:
	return "Shockwave Bounce"


func get_radius() -> float:
	return BASE_RADIUS * power


func _on_activate(projectile: Projectile) -> void:
	projectile.set_armed(true)


func on_impact(projectile: Projectile, hit: ProjectileHit) -> bool:
	if not activated or has_bounced:
		return false
	has_bounced = true
	projectile.set_armed(false)
	emit_shockwave(projectile, hit.position, hit.fighter)
	if hit.fighter != null:
		return false
	var normal: Vector2 = Vector2.UP
	if not hit.normal.is_zero_approx():
		normal = hit.normal.normalized()
	var bounced: Vector2 = projectile.velocity.bounce(normal)
	if bounced.dot(normal) <= 0.0:
		bounced = normal
	var speed: float = maxf(projectile.velocity.length() * BOUNCE_SPEED_FACTOR * power, MIN_BOUNCE_SPEED)
	projectile.velocity = bounced.normalized() * speed
	projectile.global_position = hit.safe_position + normal * 1.5
	return true


## Splash-damages every fighter (except `direct_target`) within the radius of `center`.
func emit_shockwave(projectile: Projectile, center: Vector2, direct_target: Fighter) -> void:
	var radius: float = get_radius()
	var base_damage: float = weapon.base_damage if weapon != null else 0.0
	var max_damage: float = base_damage * SPLASH_DAMAGE_FACTOR * projectile.damage_multiplier
	for node: Node in projectile.get_tree().get_nodes_in_group(Fighter.GROUP):
		var fighter := node as Fighter
		if fighter == null or fighter == direct_target or fighter.is_defeated():
			continue
		# Only fighters in this projectile's world (one arena; tests may run several).
		if fighter.get_world_2d() != projectile.get_world_2d():
			continue
		var distance: float = fighter.get_distance_to_nearest_hitbox(center)
		var damage: float = DamageCalculator.calculate_splash(max_damage, distance, radius)
		if damage <= 0.0:
			continue
		var dealt: float = fighter.apply_damage(damage, DamageCalculator.ZONE_SPLASH)
		projectile.report_fighter_hit(fighter, DamageCalculator.ZONE_SPLASH, dealt)
	_spawn_ring(projectile, center, radius)
	projectile.shockwave_emitted.emit(projectile, center, radius)


func _spawn_ring(projectile: Projectile, center: Vector2, radius: float) -> void:
	var parent: Node = projectile.get_parent()
	if parent == null:
		return
	var ring := SHOCKWAVE_SCENE.instantiate() as ShockwaveRing
	if ring == null:
		return
	ring.max_radius = radius
	if weapon != null:
		ring.color = weapon.accent_color
	parent.add_child(ring)
	ring.global_position = center
