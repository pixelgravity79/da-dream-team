class_name HitFeedback
extends Node
## Cartoon hit feedback driven by TurnManager signals:
## screen shake, floating damage numbers, headshot callouts, and impact bursts.

@export var turn_manager: TurnManager
@export var camera: FollowCamera

var _flash: ColorRect
var _flash_alpha: float = 0.0


func _ready() -> void:
	_resolve_nodes()
	_build_flash()
	if turn_manager == null:
		return
	turn_manager.projectile_impacted.connect(_on_impacted)
	turn_manager.fighter_hit.connect(_on_fighter_hit)
	turn_manager.shockwave_triggered.connect(_on_shockwave)
	turn_manager.special_activated.connect(_on_special)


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


func _on_fighter_hit(target: Fighter, _attacker: Fighter, damage: float, zone: String) -> void:
	if not is_instance_valid(target) or damage <= 0.0:
		return
	# Head popups sit above the nameplate; other zones float off the body.
	var origin := target.get_hit_zone_global_position(zone) + Vector2(randf_range(-10.0, 10.0), -20.0)
	if zone == DamageCalculator.ZONE_HEAD:
		origin += Vector2(0, -70)
	spawn_popup(origin + Vector2(16, 28), "-%d" % int(round(damage)), _color_for_zone(zone), 32, 0.9, 64.0)
	if zone == DamageCalculator.ZONE_HEAD:
		spawn_popup(origin, "HEADSHOT!", Color(1.0, 0.88, 0.28), 36, 1.2, 36.0)
		_punch(0.58)
		_flash_screen(0.48)
	elif zone == DamageCalculator.ZONE_SPLASH:
		_punch(0.14)
	else:
		_punch(0.2)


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


func _color_for_zone(zone: String) -> Color:
	match zone:
		DamageCalculator.ZONE_HEAD:
			return Color(1.0, 0.86, 0.28)
		DamageCalculator.ZONE_LIMB:
			return Color(0.75, 0.9, 1.0)
		DamageCalculator.ZONE_SPLASH:
			return Color(1.0, 0.62, 0.28)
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
