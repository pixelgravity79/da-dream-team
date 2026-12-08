class_name DamageCalculator
extends RefCounted
## Single source of truth for hit-zone multipliers and damage math.
##
## Fighter hitboxes are Area2D nodes with a `hit_zone` meta of "head", "torso" or
## "limb" (see scenes/fighters/fighter.tscn). Splash damage (shockwaves) uses the
## "splash" zone, which is not multiplied.

const ZONE_HEAD := "head"
const ZONE_TORSO := "torso"
const ZONE_LIMB := "limb"
const ZONE_SPLASH := "splash"
## Falling off a cliff (Knockback.FALL_DAMAGE, applied directly, never scaled).
const ZONE_FALL := "fall"
const HIT_ZONE_META := &"hit_zone"

const ZONE_MULTIPLIERS := {
	"head": 1.5,
	"torso": 1.0,
	"limb": 0.75,
	"splash": 1.0,
}

## High throws hit harder: no bonus up to LOB_BONUS_START degrees above the horizontal,
## rising evenly to +LOB_BONUS_MAX at LOB_BONUS_FULL degrees and steeper.
const LOB_BONUS_START: float = 35.0
const LOB_BONUS_FULL: float = 75.0
const LOB_BONUS_MAX: float = 0.5

## Splash damage at the edge of the blast radius, as a fraction of the centre damage.
const MIN_SPLASH_FACTOR: float = 0.3


static func get_zone_multiplier(zone: String) -> float:
	return float(ZONE_MULTIPLIERS.get(zone, 1.0))


## Damage multiplier for a throw aimed at `aim_angle` (radians, 0 = right, negative = up);
## left and right throws are treated alike.
static func lob_multiplier(aim_angle: float) -> float:
	var direction := Vector2.from_angle(aim_angle)
	var elevation := rad_to_deg(atan2(-direction.y, absf(direction.x)))
	var t := clampf((elevation - LOB_BONUS_START) / (LOB_BONUS_FULL - LOB_BONUS_START), 0.0, 1.0)
	return 1.0 + LOB_BONUS_MAX * t


## Final (rounded) damage for a direct hit on `zone`.
static func calculate(base_damage: float, zone: String, bonus_multiplier: float = 1.0) -> float:
	return maxf(0.0, roundf(base_damage * get_zone_multiplier(zone) * bonus_multiplier))


## Linear falloff from `max_damage` at the centre to MIN_SPLASH_FACTOR at `radius`; 0 outside.
static func calculate_splash(max_damage: float, distance: float, radius: float, min_factor: float = MIN_SPLASH_FACTOR) -> float:
	if radius <= 0.0 or distance > radius or max_damage <= 0.0:
		return 0.0
	var falloff: float = lerpf(1.0, min_factor, clampf(distance / radius, 0.0, 1.0))
	return maxf(1.0, roundf(max_damage * falloff))


## The `hit_zone` meta of a collider, or "" if it is not a hitbox.
static func get_zone_from_collider(collider: Object) -> String:
	if collider != null and collider.has_meta(HIT_ZONE_META):
		return str(collider.get_meta(HIT_ZONE_META))
	return ""


## Walks up from a hitbox node to the Fighter that owns it.
static func find_fighter(node: Node) -> Fighter:
	var current: Node = node
	while current != null:
		if current is Fighter:
			return current as Fighter
		current = current.get_parent()
	return null


## A direct hit's damage: normally by zone, but a boss's hits (shooter.boss_hit_share)
## take that share of the target's max HP wherever they land, and a mini clone's
## (shooter.fixed_hit_damage) always do that much.
static func direct_hit_damage(shooter: Fighter, target: Fighter, base_damage: float, zone: String) -> float:
	if is_instance_valid(shooter) and shooter.boss_hit_share > 0.0 and target != null:
		return roundf(target.max_hp * shooter.boss_hit_share)
	if is_instance_valid(shooter) and shooter.fixed_hit_damage > 0.0:
		return shooter.fixed_hit_damage
	return calculate(base_damage, zone)


## Computes and applies a direct hit; returns the damage dealt.
static func apply_hit(fighter: Fighter, base_damage: float, zone: String, bonus_multiplier: float = 1.0) -> float:
	if fighter == null:
		return 0.0
	return fighter.apply_damage(calculate(base_damage, zone, bonus_multiplier), zone)
