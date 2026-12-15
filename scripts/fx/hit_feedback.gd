class_name HitFeedback
extends Node
## Cartoon hit feedback driven by TurnManager signals:
## screen shake, floating damage numbers, headshot callouts, impact bursts, dust where
## throws land, blood on hits (if GameSettings allows), weapons left stuck in, and a
## "FELL OFF!" callout and landing dust when knockback sends someone into the chasm.

@export var turn_manager: TurnManager
@export var camera: FollowCamera

## Stuck weapons kept at once; the oldest goes first.
const MAX_STUCK := 10

var _flash: ColorRect
var _flash_alpha: float = 0.0
## Last contact of each projectile in the air: {position, velocity, fighter, time}.
var _last_impacts: Dictionary = {}
var _stuck: Array[StuckWeapon] = []


func _ready() -> void:
	_resolve_nodes()
	_build_flash()
	if turn_manager == null:
		return
	turn_manager.projectile_impacted.connect(_on_impacted)
	turn_manager.fighter_hit.connect(_on_fighter_hit)
	turn_manager.shockwave_triggered.connect(_on_shockwave)
	turn_manager.special_activated.connect(_on_special)
	turn_manager.projectile_resolved.connect(_on_projectile_resolved)
	turn_manager.match_started.connect(_on_match_started)
	turn_manager.fighter_fell.connect(_on_fighter_fell)


func _process(delta: float) -> void:
	if _flash == null:
		return
	if _flash_alpha <= 0.0:
		_flash_alpha = 0.0
		var clear := _flash.color
		clear.a = 0.0
		_flash.color = clear
		return
	_flash_alpha = maxf(0.0, _flash_alpha - delta * 3.6)
	var tint := _flash.color
	tint.a = _flash_alpha
	_flash.color = tint


func spawn_popup(at: Vector2, popup_text: String, popup_color: Color, size: int, popup_duration: float, rise_speed: float) -> DamagePopup:
	var popup := DamagePopup.new()
	popup.setup(popup_text, popup_color, size, popup_duration, rise_speed)
	popup.z_index = 30
	_effects_parent().add_child(popup)
	popup.global_position = at
	popup.rotation_degrees = randf_range(-6.0, 6.0)
	return popup


func spawn_impact(at: Vector2, normal: Vector2, burst_color: Color, intensity: float = 1.0) -> ImpactBurst:
	var burst := ImpactBurst.new()
	burst.z_index = 12
	burst.launch(burst_color, normal, intensity)
	_effects_parent().add_child(burst)
	burst.global_position = at
	return burst


func _on_impacted(projectile: Projectile, hit: ProjectileHit) -> void:
	if hit == null:
		return
	var burst_color := Color(0.96, 0.97, 0.98)
	if projectile != null and projectile.weapon != null:
		burst_color = projectile.primary_color
	spawn_impact(hit.position, hit.normal, burst_color, 1.15 if hit.is_fighter_hit() else 0.95)
	_punch(0.16 if hit.is_fighter_hit() else 0.26)
	if projectile != null:
		_last_impacts[projectile.get_instance_id()] = {
			"position": hit.position, "velocity": projectile.velocity, "fighter": hit.fighter, "time": projectile.flight_time,
		}
	if hit.is_fighter_hit():
		var direction := projectile.velocity if projectile != null else -hit.normal
		spawn_blood(hit.position, direction, 18 if hit.zone == DamageCalculator.ZONE_HEAD else 10)
	else:
		spawn_dust(hit.position, hit.normal)


func spawn_dust(at: Vector2, normal: Vector2, intensity: float = 1.0) -> DustPuff:
	var puff := DustPuff.new()
	puff.z_index = 11
	puff.launch(normal, intensity)
	_effects_parent().add_child(puff)
	puff.global_position = at
	return puff


## Blood droplets, or null when the player turned blood off.
func spawn_blood(at: Vector2, direction: Vector2, amount: int) -> BloodSplatter:
	if not GameSettings.blood_enabled():
		return null
	var blood := BloodSplatter.new()
	blood.z_index = 13
	blood.launch(direction, amount)
	_effects_parent().add_child(blood)
	blood.global_position = at
	return blood


## Leaves the projectile's art stuck where it last hit, if that contact is what ended
## its flight (not an earlier bounce, a split, or flying out of bounds).
func _on_projectile_resolved(projectile: Projectile) -> void:
	if not is_instance_valid(projectile):
		return
	var impact: Variant = _last_impacts.get(projectile.get_instance_id())
	_last_impacts.erase(projectile.get_instance_id())
	if impact == null or projectile.weapon == null or absf(projectile.flight_time - float(impact["time"])) > 0.1:
		return
	var fighter: Fighter = impact["fighter"]
	var parent: Node = fighter.visuals if is_instance_valid(fighter) else _effects_parent()
	var stuck := StuckWeapon.from_projectile(projectile)
	stuck.z_index = 0 if is_instance_valid(fighter) else 5
	stuck.embed(parent, impact["position"], impact["velocity"])
	# Drop the ones that already faded out (freed) before trimming the oldest.
	_stuck = _stuck.filter(func(s: Variant) -> bool: return is_instance_valid(s))
	_stuck.append(stuck)
	while _stuck.size() > MAX_STUCK:
		_stuck.pop_front().queue_free()


func stuck_weapon_count() -> int:
	_stuck = _stuck.filter(func(s: StuckWeapon) -> bool: return is_instance_valid(s) and not s.is_queued_for_deletion())
	return _stuck.size()


func _on_match_started(_roster: Array) -> void:
	for stuck in _stuck:
		if is_instance_valid(stuck):
			stuck.queue_free()
	_stuck.clear()
	_last_impacts.clear()


## How far right of the HEADSHOT! callout's middle its damage number `amount` sits, so
## the two read as one line and stay apart even at the popups' biggest pop (x1.16).
static func headshot_number_gap(amount: String) -> float:
	var font := ThemeDB.fallback_font
	if font == null:
		return 150.0
	var callout := font.get_string_size("HEADSHOT!", HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	var number := font.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	return (callout + number) * 0.5 * 1.18 + 16.0


func _on_fighter_hit(target: Fighter, _attacker: Fighter, damage: float, zone: String) -> void:
	if not is_instance_valid(target) or damage <= 0.0:
		return
	# Head popups sit above the nameplate; other zones float off the body.
	var origin := target.get_hit_zone_global_position(zone) + Vector2(randf_range(-10.0, 10.0), -20.0)
	if zone == DamageCalculator.ZONE_HEAD:
		origin += Vector2(0, -70)
	if zone == DamageCalculator.ZONE_HEAD:
		# "HEADSHOT! -35" on one line, clear of the fighter's nameplate, rising together.
		var plate := target.get_node_or_null("UI") as Control
		if plate != null and plate.is_visible_in_tree():
			origin.y = minf(origin.y, plate.get_global_rect().position.y - 26.0)
		var amount := "-%d" % int(round(damage))
		var gap := headshot_number_gap(amount)
		origin.x -= gap * 0.5
		spawn_popup(origin + Vector2(gap, 4), amount, _color_for_zone(zone), 32, 1.1, 36.0)
	else:
		spawn_popup(origin + Vector2(16, 28), "-%d" % int(round(damage)), _color_for_zone(zone), 32, 0.9, 64.0)
	if zone == DamageCalculator.ZONE_HEAD:
		spawn_popup(origin, "HEADSHOT!", Color(1.0, 0.88, 0.28), 36, 1.2, 36.0)
		_punch(0.58)
		_flash_screen(0.48)
	elif zone == DamageCalculator.ZONE_SPLASH:
		_punch(0.14)
		spawn_blood(target.get_hit_zone_global_position(DamageCalculator.ZONE_TORSO), Vector2.UP, 6)
	elif zone == DamageCalculator.ZONE_FALL:
		# Back from the chasm: they splat onto their spot from the sky (Fighter kicks up
		# the dust and flattens).
		_punch(0.42)
		spawn_popup(target.global_position + Vector2(-58, -110), "SPLAT!", Color(1.0, 0.62, 0.3), 38, 1.0, 40.0)
		spawn_dust(target.global_position, Vector2.UP, 1.6)
	else:
		_punch(0.2)


func _on_fighter_fell(fighter: Fighter) -> void:
	if not is_instance_valid(fighter):
		return
	spawn_popup(fighter.global_position + Vector2(-60, -150), "FELL OFF!", Color(1.0, 0.55, 0.42), 36, 1.3, 30.0)
	_punch(0.22)


func _on_shockwave(center: Vector2, radius: float) -> void:
	# Only the Snowflake (Beanie Expert) makes shockwaves: a frosty burst.
	spawn_impact(center, Vector2.UP, Color(0.82, 0.93, 1.0), clampf(radius / 140.0, 1.0, 1.8))
	_punch(clampf(radius / 260.0, 0.34, 0.72))


func _on_special(_fighter: Fighter, projectile: Projectile, _special_type: int) -> void:
	_punch(0.12)
	if is_instance_valid(projectile):
		var burst_color := Color.WHITE
		if projectile.weapon != null:
			burst_color = projectile.accent_color
		spawn_impact(projectile.global_position, projectile.velocity.normalized() if projectile.velocity.length() > 1.0 else Vector2.UP, burst_color, 0.7)
		# Specials hit harder: say by how much, right where it happened.
		if projectile.special != null:
			var bonus := roundi((projectile.special.get_damage_bonus() - 1.0) * 100.0)
			if bonus > 0:
				spawn_popup(projectile.global_position + Vector2(-50, -60), "POWER +%d%%" % bonus, Color(1.0, 0.62, 0.2), 26, 0.9, 50.0)


func _color_for_zone(zone: String) -> Color:
	match zone:
		DamageCalculator.ZONE_HEAD:
			return Color(1.0, 0.86, 0.28)
		DamageCalculator.ZONE_LIMB:
			return Color(0.75, 0.9, 1.0)
		DamageCalculator.ZONE_SPLASH:
			return Color(1.0, 0.62, 0.28)
		DamageCalculator.ZONE_FALL:
			return Color(1.0, 0.5, 0.45)
		_:
			return Color.WHITE


func _punch(amount: float) -> void:
	if camera != null:
		camera.add_trauma(amount)


func _flash_screen(amount: float) -> void:
	_flash_alpha = maxf(_flash_alpha, amount)


func _build_flash() -> void:
	var layer := CanvasLayer.new()
	layer.name = "FlashLayer"
	layer.layer = 30
	add_child(layer)
	_flash = ColorRect.new()
	_flash.name = "HitFlash"
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	layer.add_child(_flash)


func _effects_parent() -> Node:
	var parent_node := get_parent()
	return parent_node if parent_node != null else self


func _resolve_nodes() -> void:
	var node: Node = self
	while node != null:
		if turn_manager == null:
			turn_manager = node.get_node_or_null("TurnManager") as TurnManager
		if camera == null:
			camera = node.get_node_or_null("Camera2D") as FollowCamera
		if turn_manager != null and camera != null:
			return
		node = node.get_parent()
