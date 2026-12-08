class_name SpecialFactory
extends RefCounted
## Maps WeaponData.SpecialType to its WeaponSpecial strategy.
## To add a new special: extend WeaponSpecial, add an enum value to WeaponData, add a case here.


static func create(weapon: WeaponData) -> WeaponSpecial:
	if weapon == null:
		return null
	match weapon.special_type:
		WeaponData.SpecialType.DASH_BOOST:
			return DashBoostSpecial.new(weapon)
		WeaponData.SpecialType.TRIPLE_SPLIT:
			return TripleSplitSpecial.new(weapon)
		WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
			return ShockwaveBounceSpecial.new(weapon)
		WeaponData.SpecialType.VERTICAL_DROP:
			return VerticalDropSpecial.new(weapon)
		WeaponData.SpecialType.HAT_TRICK:
			return HatTrickSpecial.new(weapon)
		WeaponData.SpecialType.BONE_RAIN:
			return BoneRainSpecial.new(weapon)
	push_warning("SpecialFactory: no special for type %d on '%s'" % [weapon.special_type, weapon.weapon_name])
	return null
