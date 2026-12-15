class_name TrainingDummy
extends RefCounted
## The tutorial's target: a burlap training dummy with a target on its chest, standing on
## wooden feet. It never throws (the tutorial keeps the turns with the player) and has
## plenty of health, so it can take every lesson's hits. FighterArt draws its look.

const ID := "training_dummy"
const HP := 999.0


static func character() -> CharacterData:
	var data := CharacterData.new()
	data.fighter_id = ID
	data.display_name = "Training Dummy"
	data.tagline = "Hit me, I can take it."
	data.max_hp = HP
	data.body_color = Color(0.8, 0.66, 0.44)
	data.head_color = Color(0.86, 0.73, 0.52)
	data.accent_color = Color(0.88, 0.22, 0.2)
	data.face_texture = null
	# A weapon only because every fighter needs one; the dummy never throws it.
	var weapon := WeaponData.new()
	weapon.weapon_name = "Nothing"
	weapon.base_damage = 0.0
	data.weapon = weapon
	return data


static func is_dummy(fighter: Fighter) -> bool:
	return fighter != null and fighter.character_data != null and fighter.character_data.fighter_id == ID
