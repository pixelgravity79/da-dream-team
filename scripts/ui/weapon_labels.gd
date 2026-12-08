class_name WeaponLabels
extends RefCounted
## Player-facing names for the four weapon specials.


static func special_name(special_type: int) -> String:
	match special_type:
		WeaponData.SpecialType.DASH_BOOST:
			return "Dash Boost"
		WeaponData.SpecialType.TRIPLE_SPLIT:
			return "Triple Split"
		WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
			return "Shockwave Bounce"
		WeaponData.SpecialType.VERTICAL_DROP:
			return "Vertical Drop"
		WeaponData.SpecialType.HAT_TRICK:
			return "Hat Trick"
		WeaponData.SpecialType.BONE_RAIN:
			return "Bone Rain"
		_:
			return "Special"


## "Tap anywhere for ..." on touch screens, "Click or press Space for ..." with a mouse.
static func tap_hint(special_type: int) -> String:
	return "%s for %s" % [DeviceProfile.special_prompt(), special_name(special_type)]
