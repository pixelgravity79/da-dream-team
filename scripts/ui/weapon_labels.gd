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
		_:
			return "Special"


static func tap_hint(special_type: int) -> String:
	return "Tap anywhere for %s" % special_name(special_type)
