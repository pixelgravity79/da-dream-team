class_name FighterStats
extends RefCounted
## The select screen's 1-5 ratings, worked out from a fighter's own numbers so they stay
## true when the roster is rebalanced.

const NAMES: Array[String] = ["HEALTH", "POWER", "RANGE"]
const COLORS: Array[Color] = [Color(0.36, 0.86, 0.42), Color(1.0, 0.42, 0.26), Color(0.32, 0.8, 1.0)]


## [health, power, range], each from 1 to 5.
static func ratings(data: CharacterData) -> Array[float]:
	if data == null:
		return [1.0, 1.0, 1.0]
	var health := _rate(data.max_hp, 100.0, 150.0)
	var power := 1.0
	var reach := 1.0
	if data.weapon != null:
		var damage := data.weapon.base_damage
		if data.weapon.special_type == WeaponData.SpecialType.TRIPLE_SPLIT:
			# Three bolts spread out: more chances to land a hit.
			damage *= 1.25
		power = _rate(damage, 14.0, 30.0)
		# Faster and floatier throws carry further.
		reach = _rate(data.weapon.launch_speed_multiplier / sqrt(maxf(data.weapon.gravity_scale, 0.1)), 0.7, 1.15)
	return [health, power, reach]


static func _rate(value: float, low: float, high: float) -> float:
	return clampf(1.0 + 4.0 * (value - low) / (high - low), 1.0, 5.0)
