extends SceneTree
## Headless checks for the Milestone 3 HUD, camera, feedback and character select.
##
##   godot --headless --path . --import
##   godot --headless --path . --fixed-fps 60 --script res://tests/gameplay_test.gd

var _checks: int = 0
var _failures: int = 0
var _phase: int = 0
var _time: float = 0.0
var _arena: Node
var _turn_manager: TurnManager
var _camera: FollowCamera
var _drag: DragAimController
var _finished: bool = false
var _phone_select: CharacterSelect
var _phone_arena: Node
var _phone_frames: int = 0
var _saved_window_size: Vector2i
## Knockback scenario (phase 20): its own two-human arena, played step by step.
var _kb_arena: Node
var _kb_turns: TurnManager
var _kb_step: int = 0
var _kb_expect: Dictionary = {}
var _kb_waited_for_motion: bool = true
var _kb_falls: int = 0
var _kb_fell_popup: bool = false
var _kb_fall_hits: Array[String] = []
var _kb_settled_at_match_over: bool = false
## What the fighter being thrown did on screen: highest point off the ground, deepest
## drop of the picture, how far the fighter's own spot sank, and touchdowns.
var _kb_watch: Fighter
var _kb_peak: float = 0.0
var _kb_drop: float = 0.0
var _kb_spot_sank: float = 0.0
var _kb_touchdowns: int = 0
var _tv_arena: Node
var _tv_time: float = 0.0
var _tv_hp: float = 0.0
var _tv_turn: int = 0
var _tv_saw_interlude: bool = false
var _fs_arena: Node
var _fs_slow: FinisherSlowMotion
var _fs_faller: Fighter
var _fs_falls: bool = false
var _fs_frames: int = 0
var _fs_slowest: Dictionary = {}
var _fs_leaned: bool = false
var _fs_landed_defeated: bool = false


func _initialize() -> void:
	# Never touch the player's own achievements.
	Profiles.enabled = false
	Achievements.path = "user://test_achievements.cfg"
	PlayerStats.path = "user://test_stats.cfg"
	PlayerStats.reset()
	Achievements.reset()
	print("== Beanie Masters Milestone 3 gameplay tests ==")
	_test_aim_math()
	_test_roster_resources()
	_test_throw_colors()
	_test_device_profiles()
	_test_debug_aim_removed()
	var main := str(ProjectSettings.get_setting("application/run/main_scene"))
	_check(main.ends_with("character_select.tscn"), "the game opens on the character select screen")


func _process(delta: float) -> bool:
	if _finished:
		return true
	match _phase:
		0:
			_start_arena()
			_phase = 1
			_time = 0.0
		1:
			_time += delta
			if _turn_manager.is_accepting_aim() or _time > 2.0:
				_check_hud_and_aim()
				_phase = 2
		2:
			# Needs a running tree so the fighter and projectile get _ready.
			_test_planted_feet()
			_test_clone_throw()
			_test_hit_effects()
			_test_smooth_projectile()
			_check_select_screen()
			_check_setup_reaches_arena()
			_start_knockback_arena()
			_phase = 20
		20:
			if _knockback_step():
				_start_visitor_arena()
				_phase = 21
		21:
			if _visitor_step(delta):
				_start_fall_slowmo()
				_phase = 22
		22:
			if _fall_slowmo_step():
				_start_phone_layout()
				_phase = 3
		3:
			# Containers settle over a couple of frames.
			_phone_frames += 1
			if _phone_frames >= 3:
				_check_terrain(_phone_arena)
				_check_phone_layout()
				_finish()
	return false


func _test_planted_feet() -> void:
	var fighter := (load("res://scenes/fighters/fighter.tscn") as PackedScene).instantiate() as Fighter
	root.add_child(fighter)
	fighter.apply_character_data(MatchSetup.load_character(0))
	fighter.spawn_x = 0.0
	# Ground sloping down to the right: 0.3 px per px.
	fighter.place_at_home(PackedVector2Array([Vector2(-200, 500), Vector2(200, 620)]))
	fighter.facing_right = true
	var lowest_lift := 0.0
	for frame in 40:
		fighter._process(0.05)
		lowest_lift = minf(lowest_lift, fighter.visuals.position.y)
	_check(is_zero_approx(lowest_lift), "standing idle, a fighter's feet never leave the ground (no hovering bob)")
	var drops := fighter.visuals.foot_drop
	_check(fighter.visuals.grounded and is_zero_approx(drops.x) and absf(drops.y - 3.3) < 0.2, "on a slope the downhill foot steps down to the ground (%.1f px), the uphill one stays put" % drops.y)
	fighter.facing_right = false
	fighter._process(0.05)
	_check(fighter.visuals.foot_drop.x > 3.0 and is_zero_approx(fighter.visuals.foot_drop.y), "facing the other way, the other foot is the downhill one")
	# Turning around is a quick flip through the middle, not a one-frame snap.
	fighter.set_facing(true)
	for frame in 20:
		fighter._process(0.05)
	fighter.set_facing(false)
	fighter._process(0.03)
	var mid_turn := fighter.visuals.scale.x
	for frame in 10:
		fighter._process(0.03)
	_check(mid_turn > -0.95 and mid_turn < 0.95 and is_equal_approx(fighter.visuals.scale.x, -1.0), "turning around flips smoothly (%.2f mid-turn), then faces the new way" % mid_turn)
	# The arm glides to a new aim.
	fighter.pose_aim(-1.2)
	fighter._process(0.016)
	var partway := fighter.visuals.arm_angle
	for frame in 40:
		fighter._process(0.016)
	_check(absf(partway - fighter.visuals.arm_angle) > 0.1 and absf(angle_difference(fighter.visuals.arm_angle, fighter.get("_aim_pose"))) < 0.02, "the arm glides to a new aim instead of jumping")
	fighter.queue_free()


func _test_clone_throw() -> void:
	var scientist := MatchSetup.load_character(0)
	_check(scientist.weapon.throws_clone, "the Scientist throws clones")
	var fighter := (load("res://scenes/fighters/fighter.tscn") as PackedScene).instantiate() as Fighter
	root.add_child(fighter)
	fighter.apply_character_data(scientist)
	var scene: PackedScene = load("res://scenes/projectiles/projectile.tscn")
	var shot := scene.instantiate() as Projectile
	root.add_child(shot)
	shot.launch(scientist.weapon, fighter, Vector2.ZERO, Vector2.ZERO, 0.0)
	var clone := shot.get_node_or_null("Visual/Clone") as FighterArt
	var showing: bool = shot.get_node("Visual").call("is_showing_clone")
	_check(showing and clone != null and clone.character == scientist, "a thrown clone is a mini copy of the thrower")
	shot.free()
	var other := scene.instantiate() as Projectile
	root.add_child(other)
	other.launch(MatchSetup.load_character(1).weapon, fighter, Vector2.ZERO, Vector2.ZERO, 0.0)
	_check(not other.get_node("Visual").call("is_showing_clone"), "other weapons are not drawn as clones")
	other.free()
	fighter.free()


## Blood, dust and stuck weapons, fed straight into the arena's HitFeedback.
func _test_hit_effects() -> void:
	var feedback := _arena.get_node("HitFeedback") as HitFeedback
	var target := _arena.get_node("PlayerTwo") as Fighter
	var weapon := MatchSetup.load_character(3).weapon
	var scene: PackedScene = load("res://scenes/projectiles/projectile.tscn")
	var blood_was := GameSettings.blood_enabled()

	GameSettings.set_blood(false)
	GameSettings.reread()
	_check(not GameSettings.blood_enabled(), "turning blood off is saved")
	_check(feedback.spawn_blood(target.global_position, Vector2.RIGHT, 10) == null, "no blood while it is turned off")
	GameSettings.set_blood(true)
	GameSettings.reread()
	_check(GameSettings.blood_enabled(), "turning blood back on is saved")
	var blood := feedback.spawn_blood(target.global_position, Vector2.RIGHT, 10)
	_check(blood != null and blood.drop_count() == 10, "blood splatters when it is on")

	var before := feedback.stuck_weapon_count()
	var shot := scene.instantiate() as Projectile
	_arena.add_child(shot)
	shot.launch(weapon, _arena.get_node("PlayerOne") as Fighter, Vector2(600, 300), Vector2(500, 200), 0.0)
	var hit := ProjectileHit.new()
	hit.position = target.get_hit_zone_global_position("torso")
	hit.fighter = target
	hit.zone = "torso"
	feedback._on_impacted(shot, hit)
	feedback._on_projectile_resolved(shot)
	var stuck_in_fighter := target.visuals.get_children().filter(func(n: Node) -> bool: return n is StuckWeapon)
	_check(feedback.stuck_weapon_count() == before + 1 and stuck_in_fighter.size() == 1, "a weapon that hits a fighter stays stuck in them")
	if true:
		var stuck := StuckWeapon.new()
		root.add_child(stuck)
		stuck._process(4.0)
		var shown_at_4 := stuck.modulate.a >= 0.99 and not stuck.is_queued_for_deletion()
		stuck._process(1.01)
		_check(shown_at_4 and stuck.is_queued_for_deletion(), "stuck weapons disappear 5 seconds after landing")
	shot.queue_free()

	var ground_shot := scene.instantiate() as Projectile
	_arena.add_child(ground_shot)
	ground_shot.launch(weapon, null, Vector2(640, 300), Vector2(0, 500), 0.0)
	var ground_hit := ProjectileHit.new()
	ground_hit.position = Vector2(640, 560)
	ground_hit.normal = Vector2.UP
	var dust_before := _arena.get_children().filter(func(n: Node) -> bool: return n is DustPuff).size()
	feedback._on_impacted(ground_shot, ground_hit)
	var dust_after := _arena.get_children().filter(func(n: Node) -> bool: return n is DustPuff).size()
	_check(dust_after == dust_before + 1, "dust puffs up where a throw lands on the ground")
	# A contact that did not end the flight (a bounce) must not leave a weapon behind.
	ground_shot.flight_time += 1.0
	feedback._on_projectile_resolved(ground_shot)
	_check(feedback.stuck_weapon_count() == before + 1, "a bounce does not leave a stuck weapon")
	feedback._on_impacted(ground_shot, ground_hit)
	feedback._on_projectile_resolved(ground_shot)
	_check(feedback.stuck_weapon_count() == before + 2, "the final landing leaves the weapon stuck in the ground")
	ground_shot.queue_free()
	GameSettings.set_blood(blood_was)

	var sfx: Variant = load("res://scripts/fx/arena_sfx.gd")
	var sounds_ok := true
	var cue_count: int = (sfx.DURATIONS as Array).size()
	for cue in cue_count:
		var stream: AudioStreamWAV = sfx.synthesize(cue)
		var loudest := 0
		for k in range(0, stream.data.size() - 1, 64):
			loudest = maxi(loudest, absi(stream.data.decode_s16(k)))
		sounds_ok = sounds_ok and stream.data.size() > 2000 and loudest > 3000
	var fanfare := VictoryMusic.new()
	var fanfare_stream := fanfare.finish()
	var fanfare_peak := 0
	for k in range(0, fanfare_stream.data.size() - 1, 2):
		fanfare_peak = maxi(fanfare_peak, absi(fanfare_stream.data.decode_s16(k)))
	_check(absf(fanfare_stream.data.size() / 2.0 / VictoryMusic.RATE - VictoryMusic.LENGTH) < 0.01 and fanfare_peak > 12000 and fanfare_peak < 32700, "the victory fanfare is a full, loud, unclipped %.1f s" % VictoryMusic.LENGTH)
	fanfare.free()
	var menu_loop := load(MenuMusic.PATH) as AudioStreamWAV
	_check(menu_loop != null and menu_loop.loop_mode == AudioStreamWAV.LOOP_FORWARD and absf(menu_loop.get_length() - 32.0 * 60.0 / MenuMusic.BPM) < 0.05, "the menu music is a baked, looping file, ready the moment the game opens (%.2f s)" % (menu_loop.get_length() if menu_loop != null else 0.0))
	var birds_ok := true
	for kind in BirdSong.Kind.size():
		var call := BirdSong.synthesize(kind)
		var call_peak := 0
		for k in range(0, call.data.size() - 1, 2):
			call_peak = maxi(call_peak, absi(call.data.decode_s16(k)))
		birds_ok = birds_ok and call.data.size() > 4000 and call_peak > 8000 and call_peak < 32700
	_check(birds_ok, "every birdsong call (songs, whistle, trill, chirps) is audible and unclipped")
	_check(str(MapTheme.palette(MapTheme.Id.PEAKS)["sky"]) == "birds", "Sunny Peaks has birds in its sky")
	var sky := SkyDecor.new()
	sky.setup("birds", false)
	var flocks := [0]
	sky.flock_started.connect(func(size: int, _right: bool) -> void: flocks[0] += size)
	sky.start_flock()
	var started := sky.birds.size()
	var announced: int = flocks[0]
	var first_x := float(sky.birds[0]["x"])
	for step in 30:
		sky._update_birds(0.1)
	_check(started >= 1 and announced == started and absf(float(sky.birds[0]["x"]) - first_x) > 0.05, "a flock flies across the sky and tells the sound it is passing")
	# No new flocks: everyone in the air flies off the screen and is cleared (the slowest
	# flocks take about 45 s to cross).
	sky.set("_next_flock", 1.0e9)
	for step in 700:
		sky._update_birds(0.1)
	_check(sky.birds.is_empty(), "flocks leave the screen and are cleared (%d birds left)" % sky.birds.size())
	sky.free()
	var hit_voices := {}
	for type in WeaponData.SpecialType.values():
		hit_voices[sfx.hit_cue_for(type)] = true
	_check(not hit_voices.has(-1) and hit_voices.size() == WeaponData.SpecialType.size(), "every weapon sounds different when it hits someone")
	_check(sounds_ok and cue_count == 23 and (sfx.VOLUMES as Array).size() == cue_count, "all 23 arena sounds synthesize and are audible (each weapon has its own)")
	var wind: AudioStreamWAV = sfx.synthesize_wind()
	var seam := absi(wind.data.decode_s16(0) - wind.data.decode_s16(wind.data.size() - 2))
	var ambience_ok := true
	for theme in MapTheme.count():
		var bed: AudioStreamWAV = sfx.synthesize_ambience(theme)
		var loudest := 0
		for k in range(0, bed.data.size() - 1, 64):
			loudest = maxi(loudest, absi(bed.data.decode_s16(k)))
		ambience_ok = ambience_ok and bed.loop_mode == AudioStreamWAV.LOOP_FORWARD and loudest > 1500
	_check(ambience_ok, "every map has its own looping ambience")
	_check(wind.loop_mode == AudioStreamWAV.LOOP_FORWARD and wind.loop_end * 2 == wind.data.size() and seam < 4000, "the wind loops without a click at the seam")


## At high frame rates thrown weapons are drawn between physics ticks (the flight itself
## stays on its fixed 60 ticks a second).
func _test_smooth_projectile() -> void:
	var shot := (load("res://scenes/projectiles/projectile.tscn") as PackedScene).instantiate() as Projectile
	root.add_child(shot)
	var weapon := (load("res://resources/roster/captain_barnaby.tres") as CharacterData).weapon
	shot.launch(weapon, null, Vector2(100, -2000), Vector2(600, 0), 0.0)
	_check(shot.render_position() == shot.global_position, "a new throw is drawn where it is")
	shot._physics_process(1.0 / 60.0)
	var from: Vector2 = shot.get("_tick_from")
	var to := shot.global_position
	var drawn := shot.render_position()
	var on_path := from.distance_to(to) > 1.0 and absf(from.distance_to(drawn) + drawn.distance_to(to) - from.distance_to(to)) < 0.01
	shot._process(1.0 / 120.0)
	var visual := shot.get_node("Visual") as Node2D
	_check(on_path and visual.global_position.distance_to(drawn) < 0.01, "in flight it is drawn between its last two physics ticks, so it glides at 120 FPS")
	shot.queue_free()


func _test_device_profiles() -> void:
	var samples := {
		"iPhone": [{"coarse": true, "ios": true, "mobile_ua": true, "short_side": 390}, DeviceProfile.Kind.PHONE],
		"iPad (iPadOS desktop UA)": [{"coarse": true, "ios": true, "mobile_ua": false, "short_side": 820}, DeviceProfile.Kind.TABLET],
		"Android phone": [{"coarse": true, "android": true, "mobile_ua": true, "short_side": 412}, DeviceProfile.Kind.PHONE],
		"Android tablet": [{"coarse": true, "android": true, "mobile_ua": false, "short_side": 800}, DeviceProfile.Kind.TABLET],
		"desktop": [{"coarse": false, "short_side": 1080}, DeviceProfile.Kind.DESKTOP],
		"touch laptop (fine pointer)": [{"coarse": false, "short_side": 900}, DeviceProfile.Kind.DESKTOP],
		"?device=phone on a desktop": [{"coarse": false, "short_side": 1080, "force": "phone"}, DeviceProfile.Kind.PHONE],
	}
	for label in samples:
		var sample: Array = samples[label]
		_check(DeviceProfile.classify(sample[0]) == sample[1], "%s is detected as a %s" % [label, ["desktop", "tablet", "phone"][sample[1]]])
	_check(not DeviceProfile.touch and DeviceProfile.ui_scale() == 1.0, "headless runs use the desktop profile")
	DeviceProfile.apply_info({"force": "phone", "ios": true})
	_check(WeaponLabels.tap_hint(WeaponData.SpecialType.VERTICAL_DROP).begins_with("Tap anywhere"), "touch devices are told to tap")
	_check(DeviceProfile.suggest_home_screen(), "iPhone without full screen gets the home-screen tip")
	DeviceProfile.reset()
	_check(WeaponLabels.tap_hint(WeaponData.SpecialType.VERTICAL_DROP).begins_with("Click or press Space"), "mouse users are told to click or press Space")


## Builds the select screen and an arena the way a phone sees them: phone profile and
## the 4/3 root content scale, i.e. a 960x540 logical viewport.
func _start_phone_layout() -> void:
	# Headless starts with a square window; a 16:9 landscape window is what phones have.
	_saved_window_size = root.size
	root.size = Vector2i(1280, 720)
	DeviceProfile.apply_info({"force": "phone"})
	root.content_scale_factor = DeviceProfile.ui_scale()
	MatchSetup.apply_on_start = false
	_phone_select = (load(MatchSetup.SELECT_SCENE) as PackedScene).instantiate() as CharacterSelect
	root.add_child(_phone_select)
	_phone_arena = (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	_phone_arena.set("player_one_roster_index", 3)
	_phone_arena.set("player_two_roster_index", 2)
	_phone_arena.set("fair_first_turn", false)
	(_phone_arena.get_node("TurnManager") as TurnManager).turn_start_delay = 0.0
	root.add_child(_phone_arena)


func _check_phone_layout() -> void:
	var view := _phone_select.get_viewport_rect()
	_check(view.size.is_equal_approx(Vector2(960, 540)), "the phone viewport is 960x540 logical px (got %s)" % view.size)
	var cards: Array[FighterCard] = []
	_collect_cards(_phone_select, cards)
	var cards_fit := cards.size() == MatchSetup.ROSTER.size()
	for card in cards:
		cards_fit = cards_fit and view.encloses(card.get_global_rect())
	_check(cards_fit, "all six phone cards are fully on screen")
	var fight := _find_button(_phone_select, "FIGHT!")
	_check(fight != null and view.encloses(fight.get_global_rect()), "FIGHT! is on screen on a phone")
	var no_overlap := fight != null
	for card in cards:
		no_overlap = no_overlap and not card.get_global_rect().intersects(fight.get_global_rect())
	_check(no_overlap, "phone cards do not overlap FIGHT!")
	var human := _find_button(_phone_select, "Human")
	_check(human != null and human.get_global_rect().size.y >= 42.0, "Human/CPU toggles are thumb-sized on phones")
	# The roster toggle: one row of tall cards, or two rows of wide name tags in the
	# same height (the four starters on top). Saved on this device.
	var rows_button := _phone_select.find_child("RosterRowsButton", true, false) as Button
	var one_row_height := (cards[0].custom_minimum_size.y)
	_check(rows_button != null and GameSettings.roster_rows() == 1 and cards[0].get_parent() == cards[5].get_parent(), "the roster starts in one row, with a toggle in the top bar")
	_phone_select.toggle_roster_rows()
	var top_row := cards[0].get_parent()
	var bottom_row := cards[MatchSetup.STARTERS].get_parent()
	var stacked := top_row != bottom_row and top_row.get_child_count() == MatchSetup.STARTERS and cards[3].get_parent() == top_row and cards[5].get_parent() == bottom_row
	var gap := float((top_row.get_parent() as VBoxContainer).get_theme_constant("separation"))
	var tags := cards.all(func(card: FighterCard) -> bool: return card.wide)
	_check(stacked and tags and is_equal_approx(cards[0].custom_minimum_size.y * 2.0 + gap, one_row_height), "the toggle stacks it in two rows of name tags, starters on top, in the same height")
	GameSettings.reread()
	_check(GameSettings.roster_rows() == 2, "the two-row choice is saved")
	_phone_select.toggle_roster_rows()
	_check(cards[0].get_parent() == cards[5].get_parent() and not cards[0].wide and GameSettings.roster_rows() == 1, "and toggles back to one row")

	var hud := _phone_arena.get_node("HUD/BattleHud") as Control
	var wind := (_phone_arena.get_node("HUD/WindIndicator") as Control).get_global_rect()
	var plates_clear := true
	var plates := 0
	for child in hud.get_children():
		if child is PanelContainer and (child as Control).visible:
			plates += 1
			var rect := (child as Control).get_global_rect()
			plates_clear = plates_clear and not rect.intersects(wind) and view.encloses(rect)
	_check(plates == 2 and plates_clear, "phone fighter plates fit beside the wind pill")
	var aim := (_phone_arena.get_node("HUD/AimHud") as Control).get_global_rect()
	_check(view.encloses(aim), "the phone aim HUD is on screen")
	var camera := _phone_arena.get_node("Camera2D") as FollowCamera
	_check_near(camera.zoom_scale(), 0.75, "the camera cancels the phone UI scale")
	var drag := _phone_arena.get_node("DragAim") as DragAimController
	_check_near(drag.max_drag_px, 200.0, "phones get a shorter drag for full power")
	var plate_ui := _phone_arena.get_node("PlayerOne/UI") as Control
	_check_near(plate_ui.scale.x, 4.0 / 3.0, "fighter nameplates grow with the phone UI")

	_phone_select.queue_free()
	_phone_arena.queue_free()
	root.content_scale_factor = 1.0
	root.size = _saved_window_size
	DeviceProfile.reset()


## A real arena with random cliffs (the phone-layout arena, built with terrain_seed -1).
func _check_terrain(arena: Node) -> void:
	var surface: PackedVector2Array = arena.get("terrain_surface")
	var first_seed: int = arena.get("current_terrain_seed")
	_check(first_seed >= 0 and surface.size() > 2, "a new match gets random cliffs (seed %d)" % first_seed)
	_check(_fighters_on_ground(arena), "both fighters stand on the ground")
	# Several test arenas share one physics world, so compare this arena's own collider
	# with its drawn surface rather than ray-casting.
	var collision := arena.get_node("Ground/Collision") as CollisionPolygon2D
	_check(collision.polygon == TerrainGenerator.collision_polygon(surface), "the ground collision matches the drawn cliffs")
	var art_surface: PackedVector2Array = arena.get_node("Ground/TerrainArt").get("surface")
	_check(art_surface == surface, "the ground art draws the same cliffs")
	var turns := arena.get_node("TurnManager") as TurnManager
	var preview := arena.get_node("TrajectoryPreview") as TrajectoryPreview
	# Nearly straight down: the path meets this fighter's own cliff top right away.
	turns.set_aim(1.25, 0.4)
	preview.refresh()
	_check(preview.visible_point_count() > 1 and preview.visible_point_count() < preview.point_count(), "the aim dots stop where the shot meets the ground (%d of %d)" % [preview.visible_point_count(), preview.point_count()])
	arena.call("rematch")
	_check(arena.get("current_terrain_seed") != first_seed and _fighters_on_ground(arena), "a rematch rolls new cliffs and re-places the fighters")


func _fighters_on_ground(arena: Node) -> bool:
	var surface: PackedVector2Array = arena.get("terrain_surface")
	for name in ["PlayerOne", "PlayerTwo"]:
		var fighter := arena.get_node(name) as Fighter
		if absf(fighter.position.y - TerrainGenerator.surface_y(surface, fighter.position.x)) > 0.5:
			return false
	return true


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _test_aim_math() -> void:
	var right := DragAimController.aim_from_drag(Vector2(DragAimController.DEFAULT_MAX_DRAG_PX, 0))
	_check(is_equal_approx(right.x, 0.0), "a drag to the right aims right")
	_check_near(right.y, 1.0, "a full-length drag is full power")
	var half := DragAimController.aim_from_drag(Vector2(DragAimController.DEFAULT_MAX_DRAG_PX * 0.5, 0))
	_check_near(half.y, 0.5, "half a drag is half power")
	var up := DragAimController.aim_from_drag(Vector2(0, -200))
	_check_near(up.x, deg_to_rad(-89.0), "straight up clamps to 89 degrees", 0.02)
	var down := DragAimController.aim_from_drag(Vector2(0, 200))
	_check_near(down.x, deg_to_rad(80.0), "straight down clamps to 80 degrees below horizontal", 0.02)
	var diagonal := DragAimController.aim_from_drag(Vector2(100, -100))
	_check_near(diagonal.x, deg_to_rad(-45.0), "an up-right drag aims at -45 degrees", 0.02)
	var diagonal_power := Vector2(100, -100).length() / DragAimController.DEFAULT_MAX_DRAG_PX
	_check_near(diagonal.y, diagonal_power, "power uses the drag length")
	var left := DragAimController.aim_from_drag(Vector2(-180, 0))
	_check(absf(absf(left.x) - PI) < 0.02, "a drag to the left aims left")
	var tiny := DragAimController.aim_from_drag(Vector2(0.2, 0))
	_check(tiny.y < 0.0, "a negligible drag is not an aim")
	_check(DragAimController.is_commit_drag(Vector2(20, 0)), "a 20px drag is long enough to fire")
	_check(not DragAimController.is_commit_drag(Vector2(10, 0)), "a 10px drag is cancelled")


func _test_roster_resources() -> void:
	_check(MatchSetup.ROSTER.size() == 6, "the roster has six fighters (four starters, Hat Expert and Top Dog)")
	var expected := ["Scientist", "Electric Master", "Beanie Expert", "Beanie Master", "Hat Expert", "Top Dog"]
	for index in expected.size():
		var data := MatchSetup.load_character(index)
		var ok: bool = data != null and data.display_name == expected[index] and data.weapon != null
		_check(ok, "roster %d is %s" % [index, expected[index]])


func _test_throw_colors() -> void:
	var scene: PackedScene = load("res://scenes/projectiles/projectile.tscn")
	var beanie := MatchSetup.load_character(3).weapon
	var flake := MatchSetup.load_character(2).weapon
	_check(beanie.random_color and not flake.random_color, "only the RNG Beanie rolls random colors")
	var hues: Array[float] = []
	for i in 3:
		var shot := scene.instantiate() as Projectile
		root.add_child(shot)
		shot.launch(beanie, null, Vector2.ZERO, Vector2.ZERO, 0.0)
		hues.append(shot.primary_color.h)
		shot.free()
	var spread := true
	for i in range(1, hues.size()):
		if absf(wrapf(hues[i] - hues[i - 1], -0.5, 0.5)) < Projectile.MIN_HUE_STEP - 0.01:
			spread = false
	_check(spread, "back-to-back beanies get clearly different colors")
	var snow := scene.instantiate() as Projectile
	root.add_child(snow)
	snow.launch(flake, null, Vector2.ZERO, Vector2.ZERO, 0.0)
	_check(snow.primary_color == flake.primary_color, "the Snowflake keeps its own colors")
	snow.free()


func _test_debug_aim_removed() -> void:
	_check(not ResourceLoader.exists("res://scripts/systems/input/debug_aim_input.gd"), "debug_aim_input.gd is deleted")
	var still_registered := false
	for entry in ProjectSettings.get_global_class_list():
		if str(entry.get("class", "")) == "DebugAimInput":
			still_registered = true
	_check(not still_registered, "DebugAimInput is no longer a global class")


func _start_knockback_arena() -> void:
	MatchSetup.apply_on_start = false
	_kb_arena = (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	_kb_arena.set("player_one_roster_index", 0)
	_kb_arena.set("player_two_roster_index", 1)
	_kb_arena.set("player_one_is_ai", false)
	_kb_arena.set("player_two_is_ai", false)
	_kb_arena.set("terrain_seed", 5)
	_kb_arena.set("fair_first_turn", false)
	_kb_turns = _kb_arena.get_node("TurnManager") as TurnManager
	_kb_turns.turn_start_delay = 0.0
	_kb_turns.resolve_delay = 0.1
	root.add_child(_kb_arena)
	_kb_turns.state_changed.connect(func(previous: int, _next: int) -> void:
		if previous == TurnManager.State.RESOLVING and not _kb_turns.fighters_settled():
			_kb_waited_for_motion = false)
	_kb_turns.fighter_fell.connect(func(_f: Fighter) -> void:
		_kb_falls += 1
		_kb_fell_popup = _has_popup_text(_kb_arena, "FELL OFF!"))
	_kb_turns.fighter_hit.connect(func(target: Fighter, attacker: Fighter, damage: float, zone: String) -> void:
		if zone == DamageCalculator.ZONE_FALL:
			# Health right after the fall: the CPU may throw again before the check runs.
			_kb_expect["hp_after_fall"] = target.current_hp
			_kb_expect["spot_after_fall"] = target.position
			_kb_fall_hits.append("%s %d %s" % [target.name, roundi(damage), "nobody" if attacker == null else attacker.name]))
	_kb_turns.match_over.connect(func(_w: Fighter) -> void: _kb_settled_at_match_over = _kb_turns.fighters_settled())
	for path in ["PlayerOne", "PlayerTwo"]:
		(_kb_arena.get_node(path) as Fighter).landed.connect(func(f: Fighter, _speed: float) -> void:
			if f == _kb_watch:
				_kb_touchdowns += 1)


## A hit as TurnManager sees one: `damage` to the torso from a throw coming down along
## (`travel_x`, 300), with the wind at `wind_level`. The shot is then over (RESOLVING).
## _kb_expect is the same throw worked out with Knockback directly.
func _kb_hit(attacker: Fighter, target: Fighter, damage: float, travel_x: float, wind_level: int) -> void:
	_kb_turns.wind_system.set_level(wind_level)
	var shot := (load("res://scenes/projectiles/projectile.tscn") as PackedScene).instantiate() as Projectile
	shot.velocity = Vector2(travel_x, 300.0)
	shot.shooter = attacker
	var dealt := target.apply_damage(damage, DamageCalculator.ZONE_TORSO)
	var direction := shot.velocity.normalized()
	var velocity := Knockback.launch_velocity(direction * dealt, dealt)
	var limit := Knockback.limits(target.home_position.x, target.position.x, [attacker.position.x] as Array[float])
	if target.is_defeated():
		velocity = Knockback.knockout_velocity(velocity, signf(direction.x))
		limit = Vector2(maxf(limit.x, target.position.x - Knockback.KO_MAX_DISTANCE), minf(limit.y, target.position.x + Knockback.KO_MAX_DISTANCE))
	var wind := Knockback.WIND_ACCEL * _kb_turns.wind_system.get_normalized()
	_kb_expect = Knockback.simulate(_kb_turns.terrain_surface, target.position, velocity, wind, limit.x, limit.y)
	_kb_expect["from"] = target.position
	_kb_watch = target
	_kb_peak = 0.0
	_kb_drop = 0.0
	_kb_spot_sank = 0.0
	_kb_touchdowns = 0
	_kb_turns._on_projectile_fighter_hit(shot, target, DamageCalculator.ZONE_TORSO, dealt)
	shot.free()
	_kb_turns._enter_resolving()


## Steps through the scenario a turn at a time. True when it is over.
func _knockback_step() -> bool:
	var one := _kb_arena.get_node("PlayerOne") as Fighter
	var two := _kb_arena.get_node("PlayerTwo") as Fighter
	var surface: PackedVector2Array = _kb_turns.terrain_surface
	var aiming := _kb_turns.is_accepting_aim()
	if _kb_watch != null and not _kb_watch.is_settled():
		var feet := _kb_watch.position
		_kb_peak = maxf(_kb_peak, TerrainGenerator.surface_y(surface, feet.x) - feet.y)
		_kb_drop = maxf(_kb_drop, _kb_watch.visuals.position.y)
		_kb_spot_sank = maxf(_kb_spot_sank, feet.y - (_kb_expect["from"] as Vector2).y)
	match _kb_step:
		0:
			if not aiming:
				return false
			# Turn 1: Player One hits Player Two in calm air.
			_kb_hit(one, two, 26.0, 500.0, 0)
			_check(two.get_motion() == Fighter.Motion.KNOCKBACK and not _kb_turns.fighters_settled(), "a hit throws the target once the shot is over")
		1:
			if not aiming:
				return false
			_check(two.position == (_kb_expect["path"] as PackedVector2Array)[-1] and two.position.x > _kb_expect["from"].x + 5.0, "with no wind, the hit knocked them back, away from the blow, exactly along the simulated path (%+.0f px)" % (two.position.x - _kb_expect["from"].x))
			_check(_kb_peak > 5.0 and _kb_touchdowns >= 1, "they flew up off the ground (%.0f px) and came down again (%d touchdowns)" % [_kb_peak, _kb_touchdowns])
			_check(is_equal_approx(two.position.y, TerrainGenerator.surface_y(surface, two.position.x)) and two.is_settled() and is_equal_approx(two.visuals.rotation, 0.0), "they got back up and stay where they stopped when the next turn starts")
			var cam := _kb_arena.get_node("Camera2D") as FollowCamera
			var shown := cam.get_viewport_rect().size.x / (cam.overview_fit_zoom() * cam.zoom_scale())
			_check(shown >= absf(one.position.x - two.position.x) + cam.frame_margin - 0.01, "the camera zooms out to keep both fighters in view as they get pushed apart")
			# Turn 2: Player Two hits Player One while a full wind blows toward One's chasm.
			_kb_hit(two, one, 12.0, -500.0, 10)
		2:
			if not aiming:
				return false
			_check(not _kb_expect["falls"] and one.position.x > _kb_expect["from"].x + 5.0, "a strong wind toward the chasm blew them toward their cliff edge, against the blow (%+.0f px)" % (one.position.x - _kb_expect["from"].x))
			_check_near(one.position.x, _kb_expect["x"], "they stop exactly where the simulation says", 0.0001)
			# Turn 3: the same again, harder: over the edge they go.
			_kb_hit(two, one, 40.0, -500.0, 10)
			_kb_expect["hp"] = one.current_hp
			_check(_kb_expect["falls"], "a harder hit in that wind carries them past the edge")
		3:
			if not aiming:
				return false
			_check(_kb_falls == 1 and _kb_fell_popup, "falling off shows FELL OFF! (and plays the falling whistle)")
			_check(_kb_drop > 300.0 and _kb_spot_sank < 40.0, "only the picture drops into the chasm (%.0f px), so the camera stays up" % _kb_drop)
			_check(_kb_touchdowns >= 1, "they land back on their spot from the sky")
			# Where they were as they landed back (the CPU may throw again before this check).
			var back: Vector2 = _kb_expect.get("spot_after_fall", Vector2.INF)
			_check(is_equal_approx(back.x, one.spawn_x) and is_equal_approx(back.y, TerrainGenerator.surface_y(surface, one.spawn_x)), "after the fall they come back on their starting spot")
			_check_near(float(_kb_expect.get("hp_after_fall", -1.0)), _kb_expect["hp"] - Knockback.FALL_DAMAGE, "coming back costs %d HP" % int(Knockback.FALL_DAMAGE), 0.01)
			_check(_kb_fall_hits == ["PlayerOne 20 nobody"], "the fall shows up as a 20 HP hit from nobody (%s)" % [_kb_fall_hits])
			_check(is_equal_approx(one.visuals.modulate.a, 1.0) and (one.get_node("UI") as CanvasItem).visible, "they are fully visible again, nameplate included, once they land")
			var pancake := Fighter.splat_scale(Fighter.SPLAT_FLATTEN + 0.1)
			var popped := Fighter.splat_scale(Fighter.SPLAT_HOLD + Fighter.SPLAT_POP)
			var rested := Fighter.splat_scale(Fighter.RETURN_SETTLE)
			_check(pancake.x > 1.4 and pancake.y < 0.4 and popped.y > 1.1 and absf(rested.y - 1.0) < 0.02 and is_equal_approx(absf(one.visuals.scale.x), 1.0), "they splat flat, pop up tall and settle back to normal")
			_check(_kb_waited_for_motion, "the next turn never started while someone was still tumbling or falling")
			# Turn 4: a knockout in calm air launches them back.
			_kb_hit(two, one, one.current_hp + 10.0, -500.0, 0)
			_check(one.is_defeated() and one.get_motion() == Fighter.Motion.KNOCKBACK, "a knockout launches the loser")
		4:
			if _kb_turns.state != TurnManager.State.MATCH_OVER:
				return false
			_check(_kb_settled_at_match_over and not _kb_expect["falls"], "the match ends only after the launched fighter lands")
			var flown: float = _kb_expect["from"].x - one.position.x
			_check(flown >= 100.0 and flown <= Knockback.KO_MAX_DISTANCE + 0.01 and _kb_peak > 30.0, "the knockout sent them flying back %.0f px, %.0f px high" % [flown, _kb_peak])
		5:
			_check(one.is_lying() and is_equal_approx(absf(one.visuals.rotation), PI * 0.5), "they end up lying flat and stay down")
			var overlay := _kb_arena.find_child("ResultLayer", true, false) as VictoryOverlay
			var camera := _kb_arena.get_node("Camera2D") as FollowCamera
			_check(two.is_celebrating() and not one.is_celebrating(), "the winner celebrates; the loser stays down")
			_check(camera.get_spotlight() == two, "the camera closes in on the winner")
			_check(overlay != null and overlay.visible and not overlay.is_card_shown(), "KO! plays first, before the victory card")
			_check(overlay != null and overlay.title_label.text == "%s WINS!" % two.character_data.display_name.to_upper(), "the victory card names the winner")
		6:
			var overlay := _kb_arena.find_child("ResultLayer", true, false) as VictoryOverlay
			if not overlay.is_card_shown():
				return false
			_check(true, "the victory card follows the KO")
			_kb_arena.call("rematch")
		7:
			var home := true
			for fighter: Fighter in [one, two]:
				home = home and is_equal_approx(fighter.position.x, fighter.spawn_x) and fighter.is_settled() and is_equal_approx(fighter.visuals.modulate.a, 1.0) and is_equal_approx(fighter.visuals.rotation, 0.0) and is_equal_approx(absf(fighter.visuals.scale.x), 1.0) and not fighter.is_lying()
			_check(home and not one.is_defeated(), "a rematch puts both fighters back on their own spots")
			var camera := _kb_arena.get_node("Camera2D") as FollowCamera
			var overlay := _kb_arena.find_child("ResultLayer", true, false) as VictoryOverlay
			_check(not two.is_celebrating() and camera.get_spotlight() == null and not overlay.visible, "a rematch ends the celebration and the victory screen")
			_kb_arena.queue_free()
			return true
	_kb_step += 1
	return false


func _start_arena() -> void:
	MatchSetup.apply_on_start = false
	var scene: PackedScene = load(MatchSetup.ARENA_SCENE)
	_arena = scene.instantiate()
	_arena.set("player_one_roster_index", 0)
	_arena.set("player_two_roster_index", 1)
	_arena.set("player_one_is_ai", false)
	_arena.set("player_two_is_ai", true)
	_arena.set("terrain_seed", 5)
	_arena.set("fair_first_turn", false)
	_turn_manager = _arena.get_node("TurnManager") as TurnManager
	_turn_manager.turn_start_delay = 0.0
	_turn_manager.rng_seed = 11
	_camera = _arena.get_node("Camera2D") as FollowCamera
	_drag = _arena.get_node("DragAim") as DragAimController
	root.add_child(_arena)


func _check_hud_and_aim() -> void:
	_check(_arena.get_node_or_null("DebugAimInput") == null, "the arena no longer has DebugAimInput")
	_check(_drag != null, "DragAim drives the human turn")
	_check(_camera != null, "the arena camera is a FollowCamera")
	_check(_arena.get_node("HitFeedback") is HitFeedback, "hit feedback is in the arena")
	_check(_turn_manager.is_accepting_aim(), "player one can aim")
	var preview := _arena.get_node("TrajectoryPreview") as TrajectoryPreview
	_check(preview.point_count() > 4, "the trajectory preview samples get_preview_path (%d points)" % preview.point_count())
	var shooter := _turn_manager.current_fighter
	preview.refresh()  # aiming may have begun this frame, before the preview's own _process
	_check(preview.get_marker_weapon() == shooter.get_weapon(), "the aim pointer is the shooter's own weapon")
	var marker := preview.get_node("WeaponMarker") as Node2D
	var reach := TrajectoryPreview.MARKER_BASE + _turn_manager.aim_power * TrajectoryPreview.MARKER_REACH
	_check_near(marker.global_position.distance_to(shooter.get_launch_global_position()), reach, "the weapon pointer sits out along the aim", 0.5)
	_check(marker.call("is_showing_clone"), "the Scientist aims with a mini clone of herself")
	var aim_angle := _turn_manager.aim_angle
	var aim_power := _turn_manager.aim_power
	_turn_manager.set_aim(deg_to_rad(-70.0), aim_power)
	var bonus_label := _arena.get_node("HUD/AimHud").get("_bonus_label") as Label
	_check(bonus_label.visible and bonus_label.text == "+44% DMG", "a steep aim shows its damage bonus (%s)" % bonus_label.text)
	_turn_manager.set_aim(deg_to_rad(-20.0), aim_power)
	_check(not bonus_label.visible, "a flat aim shows no bonus")
	_turn_manager.set_aim(aim_angle, aim_power)
	# Wind is up to the player: the dots show the calm-air path, not where the wind takes it.
	var wind_level := _turn_manager.wind_system.level
	_turn_manager.wind_system.set_level(10)
	preview.refresh()
	var dots := preview.get_dots()
	var calm := _turn_manager.get_preview_path(3.0, 1.0 / 18.0, false)
	var windy := _turn_manager.get_preview_path(3.0, 1.0 / 18.0, true)
	# The final dot may be the ground-contact point; compare the last regular sample.
	var last := mini(dots.size() - 1, calm.size()) - 1
	_check(last > 4 and dots[last].distance_to(calm[last]) < 0.5 and dots[last].distance_to(windy[last]) > 5.0, "the aim dots ignore the wind (strong wind moves the real path %.0f px by the last dot)" % dots[last].distance_to(windy[last]))
	# Only the rising part of the arc is shown: the last dot is still climbing.
	var top := dots[0]
	for dot in dots:
		top = dot if dot.y < top.y else top
	_check(dots[dots.size() - 1] == top, "the dots stop before the top of the arc, so the landing stays hidden")
	# ...but the wind still blows the drawn dots around, more at the far end.
	preview.set("_time", 0.0)
	var blown_a := preview.get_drawn_dots()
	preview.set("_time", 0.35)
	var blown_b := preview.get_drawn_dots()
	var far := blown_a.size() - 2
	_check(far > 4 and blown_a[far].distance_to(dots[far]) > 10.0 and blown_a[far].distance_to(blown_b[far]) > 2.0, "strong wind blows the dots around (far dot moved %.0f px)" % blown_a[far].distance_to(dots[far]))
	_check(blown_a[1].distance_to(dots[1]) < blown_a[far].distance_to(dots[far]), "dots near the thrower move less than far ones")
	var hint := _arena.get_node("HUD/AimHud").get("_hint_label") as Label
	_arena.get_node("HUD/AimHud").call("_refresh_hint")
	_check(hint.text.contains("wind"), "the aim hint warns that the dots leave out the wind")
	var streaks := _arena.get_node("WindLayer/WindStreaks") as WindStreaks
	_check(streaks != null and streaks.wind_system == _turn_manager.wind_system, "wind streaks follow the arena's wind")
	_turn_manager.wind_system.set_level(0)
	preview.refresh()
	_check(preview.get_drawn_dots() == preview.get_dots(), "in calm air the dots hold still")
	_turn_manager.wind_system.set_level(wind_level)
	var name_label := _arena.get_node("PlayerOne/UI/NameLabel") as Label
	_check(name_label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "fighter nameplates ignore the pointer")
	var flash := _arena.get_node("HitFeedback/FlashLayer/HitFlash") as ColorRect
	_check(flash != null and flash.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the hit flash does not swallow taps")
	_check(_arena.get_node("HUD/AimHud") is AimHud, "the aim HUD script is attached")
	_check(_arena.get_node("HUD/WindIndicator") is WindIndicator, "the wind HUD script is attached")
	_check(_arena.get_node("HUD/BattleHud") is BattleHud, "the battle HUD script is attached")
	_check(_pointer_ignored(_arena.get_node("HUD/AimHud")), "the aim HUD ignores the pointer")
	var aim_hud := _arena.get_node("HUD/AimHud") as AimHud
	var stand_in := _arena.get_node("PlayerTwo") as Fighter
	var home_spot := stand_in.global_position
	var under_panel := aim_hud.get_global_transform_with_canvas() * (aim_hud.size * 0.5) + Vector2(0, 60)
	stand_in.global_position = _arena.get_viewport().get_canvas_transform().affine_inverse() * under_panel
	var covered := aim_hud.is_covering_action()
	stand_in.global_position = home_spot
	_check(covered and not aim_hud.is_covering_action(), "the aim panel turns see-through while a fighter is behind it, and solid again after")
	_check(_pointer_ignored(_arena.get_node("HUD/WindIndicator")), "the wind HUD ignores the pointer")
	_check(_pointer_ignored(_arena.get_node("HUD/BattleHud")), "the battle HUD ignores the pointer")
	var slow := _arena.get_node("FinisherSlowMotion") as FinisherSlowMotion
	var target_fighter := _arena.get_node("PlayerTwo") as Fighter
	_check(slow != null and not slow.is_active() and is_equal_approx(Engine.time_scale, 1.0), "the game runs at full speed until a finishing blow")
	_check(FinisherSlowMotion.zone_at(target_fighter, target_fighter.head_hitbox.global_position, 10.0) == "head", "the slow-motion look-ahead knows a throw at the head hits the head")
	_check(FinisherSlowMotion.zone_at(target_fighter, target_fighter.global_position + Vector2(0, -400), 10.0) == "", "and that a throw far overhead misses")
	# Hitboxes trace the picture (PlayerTwo faces left, so its arm points left).
	var base := target_fighter.global_position
	_check(target_fighter.zone_at(base + Vector2(0, -144), 4.0) == "head", "the top of the photo head counts as a headshot")
	_check(target_fighter.zone_at(base + Vector2(25, -112), 4.0) == "head", "so does the side of the face")
	_check(target_fighter.zone_at(base + Vector2(21, -60), 4.0) == "torso", "the side of the body is the body")
	_check(target_fighter.zone_at(base + Vector2(22, -2), 4.0) == "limb", "a shoe is a limb")
	var hand_local := Vector2(6, -78) + Vector2(23, 2).rotated(target_fighter.visuals.arm_angle)
	var hand := base + Vector2(-hand_local.x, hand_local.y)
	var mirrored_hand := base + hand_local
	_check(target_fighter.zone_at(hand, 4.0) == "limb" and target_fighter.zone_at(mirrored_hand + (mirrored_hand - base).normalized() * 6.0, 4.0) != "limb", "the outstretched hand is a limb hit, on the side the arm points to")
	_check(target_fighter.zone_at(base + Vector2(0, -80), 4.0) == "head", "where the head overlaps the body, the head (drawn in front) wins")
	_check(target_fighter.zone_at(base + Vector2(40, -60), 4.0) == "", "a throw just past the body misses")
	var result := _arena.find_child("ResultLayer", true, false) as Control
	_check(result != null and not result.visible, "the match-over overlay starts hidden")
	_check(result.mouse_filter == Control.MOUSE_FILTER_STOP, "the match-over overlay can receive clicks once it is shown")
	var wind_hud := _arena.get_node("HUD/WindIndicator") as WindIndicator
	_check(wind_hud.level == _turn_manager.wind_system.level, "the wind HUD shows this turn's wind")
	if wind_hud.level == 0:
		_check(wind_hud.readout.text == "CALM", "calm wind reads CALM")
	else:
		_check(wind_hud.readout.text == "WIND", "the wind sign shows no numbers (%s)" % wind_hud.readout.text)
	var light: Dictionary = wind_hud.arrow_for(2)
	var strong: Dictionary = wind_hud.arrow_for(10)
	var left: Dictionary = wind_hud.arrow_for(-10)
	_check(strong["length"] > light["length"] and strong["width"] > light["width"], "a stronger wind draws a bigger arrow")
	_check(light["tilt"] > strong["tilt"] and is_zero_approx(strong["tilt"]), "a light wind's arrow droops; a full wind's flies level")
	_check(left["head"].x < left["tail"].x and strong["head"].x > strong["tail"].x, "the arrow points the way the wind blows")

	var nudge := _drag.end_drag(Vector2(140, 200))
	# end_drag without begin is a no-op. A real short gesture must not fire.
	_drag.begin_drag(Vector2(180, 240))
	var tiny_fired := _drag.end_drag(Vector2(188, 244))
	_check(not tiny_fired and not nudge, "a short drag does not fire")
	_check(_turn_manager.is_accepting_aim(), "the turn is still open after a cancelled drag")

	var origin := Vector2(220, 360)
	var drag := Vector2(160, -160)
	_drag.begin_drag(origin)
	_drag.update_drag(origin + drag)
	var expected_power := drag.length() / _drag.max_drag_px
	_check_near(_turn_manager.aim_angle, deg_to_rad(-45.0), "dragging up-right sets the aim angle", 0.02)
	_check_near(_turn_manager.aim_power, expected_power, "dragging sets the power", 0.02)
	var fired := _drag.end_drag(origin + drag)
	_check(fired, "releasing a real drag fires")
	_check(_turn_manager.state == TurnManager.State.IN_FLIGHT, "the shot is in flight")
	_check(_camera.is_following_projectile(), "projectile_spawned makes the camera follow get_focus_projectile")
	var focus := _turn_manager.get_focus_projectile()
	_check(focus != null, "a focus projectile exists after firing")

	var feedback := _arena.get_node("HitFeedback") as HitFeedback
	var before_popups := _count_type(_arena, DamagePopup)
	_turn_manager.fighter_hit.emit(_arena.get_node("PlayerTwo"), _arena.get_node("PlayerOne"), 48.0, "head")
	var popups := _count_type(_arena, DamagePopup)
	_check(popups >= before_popups + 2, "a headshot spawns a damage number and a callout")
	_check(_has_popup_text(_arena, "HEADSHOT!"), "the headshot callout reads HEADSHOT!")
	_check(_has_popup_text(_arena, "-48"), "the damage popup shows the hit amount")
	var callout := _find_popup(_arena, "HEADSHOT!")
	var number := _find_popup(_arena, "-48")
	_check(callout != null and number != null and number.global_position.x - callout.global_position.x >= HitFeedback.headshot_number_gap("-48") - 0.5 and is_equal_approx(number.rise, callout.rise), "the damage number rides beside HEADSHOT! at the same pace, so they never overlap")
	var plate := (_arena.get_node("PlayerTwo/UI") as Control).get_global_rect()
	_check(callout != null and callout.global_position.y <= plate.position.y - 20.0, "HEADSHOT! sits above the fighter's nameplate, not on it")
	_check(_camera.trauma > 0.2, "a headshot shakes the camera")
	var burst := feedback.spawn_impact(Vector2(640, 500), Vector2.UP, Color(1, 0.4, 0.2), 1.0)
	_check(burst != null and is_instance_valid(burst), "impact particles spawn at the hit")


func _check_select_screen() -> void:
	var scene: PackedScene = load(MatchSetup.SELECT_SCENE)
	var select := scene.instantiate() as CharacterSelect
	root.add_child(select)
	var cards: Array[FighterCard] = []
	_collect_cards(select, cards)
	_check(cards.size() == 6, "character select shows six fighters")
	var expected := ["Scientist", "Electric Master", "Beanie Expert", "Beanie Master", "Hat Expert", "Top Dog"]
	var names_match := cards.size() == expected.size()
	for index in mini(cards.size(), expected.size()):
		if cards[index].character == null or cards[index].character.display_name != expected[index]:
			names_match = false
	_check(names_match, "the cards are Scientist, Electric Master, Beanie Expert, Beanie Master, Hat Expert and Top Dog")
	select.assign_roster_index(1)
	_check(select.player_one_index == 1 and select.player_two_index == 0, "picking the other slot's fighter swaps them")
	select.set_player_ai(0, true)
	select.set_player_ai(1, false)
	select.commit_selection()
	_check(MatchSetup.apply_on_start, "committing the select stages the next match")
	_check(MatchSetup.player_one_index == 1 and MatchSetup.player_one_is_ai, "player one is stored as CPU Electric Master")
	_check(MatchSetup.player_two_index == 0 and not MatchSetup.player_two_is_ai, "player two is stored as human Scientist")
	var left := select.get_showcase(0)
	var right := select.get_showcase(1)
	_check(left != null and left.character != null and left.character.display_name == "Electric Master", "player one's showcase shows their pick")
	_check(right != null and right.character != null and right.character.display_name == "Scientist", "player two's showcase shows their pick")
	_check(cards[1].get_slot() == 0 and cards[0].get_slot() == 1 and cards[2].get_slot() == -1, "the roster cards carry the P1 / P2 badges")
	var ratings_ok := true
	var profiles := {}
	for card in cards:
		var rating := FighterStats.ratings(card.character)
		for value in rating:
			ratings_ok = ratings_ok and value >= 1.0 and value <= 5.0
		profiles[str(rating)] = true
	_check(ratings_ok and profiles.size() == cards.size(), "each fighter has its own health / power / range ratings (1-5)")
	var saved_map := GameSettings.map_choice()
	var saved_bots := GameSettings.ai_difficulty()
	GameSettings.set_map_choice(MapTheme.Id.NIGHT)
	GameSettings.set_ai_difficulty(0)
	select.cycle_map()
	select.cycle_difficulty()
	select.commit_selection()
	_check(GameSettings.map_choice() == MapTheme.Id.VOLCANO and MatchSetup.map_theme == MapTheme.Id.VOLCANO, "MAP cycles to the next map and the match uses it")
	_check(GameSettings.ai_difficulty() == 1 and MatchSetup.ai_difficulty == AIProfile.Difficulty.NORMAL, "BOTS cycles Easy -> Normal")
	select.cycle_difficulty()
	select.cycle_difficulty()
	var expert_named := (select.get("_bots_button") as Button).text == "BOTS: EXPERT"
	select.cycle_difficulty()
	_check(expert_named and GameSettings.ai_difficulty() == AIProfile.Difficulty.EASY, "then Hard -> Expert -> back to Easy")
	select.cycle_map()
	select.commit_selection()
	_check(GameSettings.map_choice() == MapTheme.RANDOM and MatchSetup.map_theme >= 0 and MatchSetup.map_theme < MapTheme.count(), "after the last map comes Random, which picks a real map")
	GameSettings.set_map_choice(saved_map)
	GameSettings.set_ai_difficulty(saved_bots)
	MatchSetup.apply_on_start = false
	# A brand-new player's first FIGHT! offers the tutorial; JUST FIGHT goes on to the duel.
	var seen_was := GameSettings.tutorial_seen()
	var matches_was := PlayerStats.value("matches")
	GameSettings.set_tutorial_seen(false)
	PlayerStats.set_value("matches", 0.0)
	var how_to := select.find_child("TutorialButton", true, false) as Button
	_check(how_to != null and how_to.visible and how_to.text == "HOW TO PLAY", "the select screen has a HOW TO PLAY button (the tutorial)")
	select.call("_on_fight_pressed")
	var offer := select.find_child("TutorialOffer", true, false)
	_check(offer != null and _count_type(select, SelectSplash) == 0, "a new player's first FIGHT! offers the tutorial first")
	if offer != null:
		(offer.find_child("JustFightButton", true, false) as Button).pressed.emit()
	_check(GameSettings.tutorial_seen() and not select.call("should_offer_tutorial"), "JUST FIGHT turns the offer down for good")
	PlayerStats.set_value("matches", matches_was)
	GameSettings.set_tutorial_seen(seen_was)
	_check(_count_type(select, SelectSplash) == 1, "FIGHT! plays the face-off splash before the duel")
	select.call("_on_fight_pressed")
	_check(_count_type(select, SelectSplash) == 1, "pressing FIGHT! again during the splash does nothing")
	select.queue_free()
	_check(ProjectSettings.get_setting("application/config/name") == "Beanie Masters", "the game is called Beanie Masters")
	var lobby := (load(MatchSetup.LOBBY_SCENE) as PackedScene).instantiate() as OnlineLobby
	root.add_child(lobby)
	lobby.show_joining()
	for digit in ["4", "8", "2", "1", "7"]:
		lobby.add_digit(digit)
	_check(lobby.shown_code() == "4821", "the join screen's code tiles show the four digits typed")
	lobby.delete_digit()
	_check(lobby.shown_code() == "482", "DEL removes the last digit")
	lobby.queue_free()
	_check_random_and_achievements()
	_check_hat_expert()
	_check_boss_mode()
	_check_brain_freeze()
	_check_finisher_prediction()
	_check_profiles()
	_check_pause_menu()
	_check_tutorial()
	_check_sound_switch()
	var bar := HealthBar.new()
	root.add_child(bar)
	bar.max_value = 100.0
	bar.value = 100.0
	bar.value = 60.0
	_check(is_equal_approx(bar.ratio(), 0.6) and is_equal_approx(bar.trail_ratio(), 1.0), "a hit leaves a damage trail on the health bar")
	_check(HealthBar.color_for(0.9) == HealthBar.HIGH and HealthBar.color_for(0.1) == HealthBar.LOW, "health bars go from green to red")
	bar.queue_free()


func _check_setup_reaches_arena() -> void:
	MatchSetup.player_one_index = 3
	MatchSetup.player_two_index = 2
	MatchSetup.player_one_is_ai = false
	MatchSetup.player_two_is_ai = true
	MatchSetup.map_theme = MapTheme.Id.DESERT
	MatchSetup.ai_difficulty = AIProfile.Difficulty.HARD
	MatchSetup.apply_on_start = true
	var scene: PackedScene = load(MatchSetup.ARENA_SCENE)
	var arena := scene.instantiate()
	root.add_child(arena)
	var first := arena.get_node("PlayerOne") as Fighter
	var second := arena.get_node("PlayerTwo") as Fighter
	_check(first.character_data.display_name == "Beanie Master", "the arena loads player one's selected fighter")
	_check(second.character_data.display_name == "Beanie Expert", "the arena loads player two's selected fighter")
	_check(not first.is_ai_controlled and second.is_ai_controlled, "human and CPU flags survive the scene change")
	_check(not MatchSetup.apply_on_start, "the arena consumes the pending setup")
	_check(int(arena.get("map_theme")) == MapTheme.Id.DESERT, "the arena loads the picked map")
	_check((arena.get_node("TurnManager") as TurnManager).default_ai_difficulty == AIProfile.Difficulty.HARD, "CPU fighters use the picked difficulty")
	var sky := arena.get_node("SkyLayer/Sky") as TextureRect
	_check((sky.texture as GradientTexture2D).gradient.colors[0] == MapTheme.palette(MapTheme.Id.DESERT)["sky_top"], "the sky takes the map's colours")
	_check((arena.get_node("Ground/TerrainArt").get("palette") as Dictionary)["rock"] == MapTheme.palette(MapTheme.Id.DESERT)["rock"], "the cliffs take the map's colours")
	_check(second.scale.x == 1.0 and second.max_hp < 200.0, "on Hard the CPU is an ordinary fighter")
	arena.queue_free()
	# Expert: whichever fighter the CPU plays is a mini boss; the human's is not.
	MatchSetup.player_one_index = 3
	MatchSetup.player_two_index = 1
	MatchSetup.player_one_is_ai = false
	MatchSetup.player_two_is_ai = true
	MatchSetup.ai_difficulty = AIProfile.Difficulty.EXPERT
	MatchSetup.apply_on_start = true
	var expert := scene.instantiate()
	root.add_child(expert)
	var human := expert.get_node("PlayerOne") as Fighter
	var mini := expert.get_node("PlayerTwo") as Fighter
	var aura := mini.get_children().any(func(c: Node) -> bool: return c is BossAura)
	_check(is_equal_approx(mini.max_hp, 250.0) and is_equal_approx(mini.current_hp, 250.0) and is_equal_approx(mini.scale.x, 1.5) and aura, "on Expert the CPU's fighter is a mini boss: 250 HP, 1.5x size, an aura")
	_check(is_equal_approx(human.scale.x, 1.0) and human.max_hp < 200.0, "the player's own fighter stays normal")
	var expert_profile := AIProfile.create_preset(AIProfile.Difficulty.EXPERT)
	var normal_profile := AIProfile.create_preset(AIProfile.Difficulty.NORMAL)
	_check(expert_profile.angle_error_degrees < normal_profile.angle_error_degrees and (expert.get_node("TurnManager") as TurnManager).default_ai_difficulty == AIProfile.Difficulty.EXPERT, "the mini boss aims better than Normal")
	expert.call("rematch")
	_check(is_equal_approx(mini.max_hp, 250.0) and is_equal_approx(mini.scale.x, 1.5), "a rematch keeps the mini boss")
	expert.queue_free()


func _pointer_ignored(node: Node) -> bool:
	if node is Control and (node as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	for child in node.get_children():
		if not _pointer_ignored(child):
			return false
	return true


func _collect_cards(node: Node, cards: Array[FighterCard]) -> void:
	if node is FighterCard:
		cards.append(node as FighterCard)
	for child in node.get_children():
		_collect_cards(child, cards)


func _count_type(node: Node, type: Variant) -> int:
	var count := 0
	if is_instance_of(node, type):
		count += 1
	for child in node.get_children():
		count += _count_type(child, type)
	return count


func _find_popup(node: Node, expected: String) -> DamagePopup:
	if node is DamagePopup and (node as DamagePopup).text == expected:
		return node as DamagePopup
	for child in node.get_children():
		var found := _find_popup(child, expected)
		if found != null:
			return found
	return null


func _has_popup_text(node: Node, expected: String) -> bool:
	if node is DamagePopup and (node as DamagePopup).text == expected:
		return true
	for child in node.get_children():
		if _has_popup_text(child, expected):
			return true
	return false


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  " + label)
	else:
		_failures += 1
		print("  FAIL  " + label)


func _check_near(actual: float, expected: float, label: String, tolerance: float = 0.001) -> void:
	_check(absf(actual - expected) <= tolerance, "%s (got %.4f, want %.4f)" % [label, actual, expected])


## A deadly fall: a fighter with no more health than the fall takes is knocked over a
## cliff edge for real (Knockback.simulate); the game should slow as they go over (the
## camera leaning in), slow again for the fatal landing, and then come back to speed.
func _start_fall_slowmo() -> void:
	MatchSetup.apply_on_start = false
	_fs_arena = (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	_fs_arena.set("player_one_roster_index", 3)
	_fs_arena.set("player_two_roster_index", 0)
	_fs_arena.set("player_one_is_ai", false)
	_fs_arena.set("player_two_is_ai", false)
	_fs_arena.set("terrain_seed", 9)
	_fs_arena.set("fair_first_turn", false)
	root.add_child(_fs_arena)
	_fs_slow = _fs_arena.get_node("FinisherSlowMotion") as FinisherSlowMotion
	_fs_faller = _fs_arena.get("player_two") as Fighter
	var surface: PackedVector2Array = _fs_arena.get("terrain_surface")
	_fs_faller.current_hp = 12.0
	var flight := Knockback.simulate(surface, _fs_faller.position, Vector2(-1400, -420), 0.0, -100000.0, 100000.0)
	_fs_falls = flight["falls"]
	_fs_faller.start_knockback(flight, 3.0, false, surface)
	_fs_faller.returned.connect(func(_f: Fighter) -> void: _fs_landed_defeated = _fs_faller.is_defeated())
	_fs_frames = 0
	_fs_slowest.clear()
	_fs_leaned = false
	_fs_landed_defeated = false


func _fall_slowmo_step() -> bool:
	_fs_frames += 1
	var why := _fs_slow.reason()
	if why != FinisherSlowMotion.Reason.NONE:
		_fs_slowest[why] = minf(float(_fs_slowest.get(why, 1.0)), Engine.time_scale)
		var camera := _fs_arena.get_node("Camera2D") as FollowCamera
		_fs_leaned = _fs_leaned or camera.lean_on == _fs_faller
	var done := _fs_faller.is_settled() and _fs_faller.is_defeated() and not _fs_slow.is_active()
	if not done and _fs_frames < 3000:
		return false
	_check(_fs_falls, "the test knock really carries the fighter over the edge")
	_check(float(_fs_slowest.get(FinisherSlowMotion.Reason.FALL, 1.0)) <= FinisherSlowMotion.FALL_SCALE + 0.05 and _fs_leaned, "a deadly fall goes over the edge in slow motion, the camera leaning in (%.2f)" % float(_fs_slowest.get(FinisherSlowMotion.Reason.FALL, 1.0)))
	_check(float(_fs_slowest.get(FinisherSlowMotion.Reason.LANDING, 1.0)) <= FinisherSlowMotion.LANDING_SCALE + 0.05, "and the fatal landing back on their spot is slow too (%.2f)" % float(_fs_slowest.get(FinisherSlowMotion.Reason.LANDING, 1.0)))
	_check(_fs_landed_defeated, "the fall's damage knocks them out as they land")
	_check(is_equal_approx(Engine.time_scale, 1.0) and (_fs_arena.get_node("Camera2D") as FollowCamera).lean_on == null, "then the game is back to full speed and the camera lets go")
	# A fall someone survives stays at full speed.
	var survivor := _fs_arena.get("player_one") as Fighter
	survivor.current_hp = 100.0
	var surface: PackedVector2Array = _fs_arena.get("terrain_surface")
	var flight := Knockback.simulate(surface, survivor.position, Vector2(900, -300), 0.0, -100000.0, 100000.0)
	survivor.start_knockback(flight, 3.0, false, surface)
	var slowed := false
	for i in 120:
		survivor._process(1.0 / 60.0)
		_fs_slow._process(1.0 / 60.0)
		slowed = slowed or _fs_slow.reason() == FinisherSlowMotion.Reason.FALL
	_check(flight["falls"] and not slowed, "a fall the fighter will survive is not slowed")
	_fs_slow._stop()
	_fs_arena.queue_free()
	return true


## The Tech Visitor: who he aims at, how hard he hits, when he may come, and one visit.
func _start_visitor_arena() -> void:
	MatchSetup.apply_on_start = false
	_tv_arena = (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	_tv_arena.set("player_one_roster_index", 3)
	_tv_arena.set("player_two_roster_index", 0)
	_tv_arena.set("player_one_is_ai", false)
	_tv_arena.set("player_two_is_ai", false)
	_tv_arena.set("terrain_seed", 9)
	_tv_arena.set("fair_first_turn", false)
	root.add_child(_tv_arena)
	_tv_time = 0.0
	var visitor: TechVisitor = _tv_arena.get("tech_visitor")
	var turns := _tv_arena.get_node("TurnManager") as TurnManager
	var one: Fighter = _tv_arena.get("player_one")
	var two: Fighter = _tv_arena.get("player_two")
	_check(visitor != null and turns.interlude.is_valid(), "two-player matches have the Tech Visitor waiting between turns")
	_check(_tv_arena.call("tech_visitor_allowed"), "he may come when two people play each other")
	two.is_ai_controlled = true
	_check(not _tv_arena.call("tech_visitor_allowed"), "but never against the CPU")
	two.is_ai_controlled = false
	# Who he aims at.
	one.current_hp = 90.0
	two.current_hp = 120.0
	var both: Array[Fighter] = [one, two]
	_check(TechVisitor.pick_target(both, one) == two, "he throws at whoever has the most health")
	two.current_hp = 90.0
	_check(TechVisitor.pick_target(both, one) == one and TechVisitor.pick_target(both, two) == two, "a tie goes to whoever just threw")
	_check(is_equal_approx(TechVisitor.damage_for(one), 5.0), "his phone deals 5 damage")
	one.current_hp = 3.0
	two.current_hp = 1.0
	_check(is_equal_approx(TechVisitor.damage_for(one), 2.0) and TechVisitor.pick_target(both, two) == one, "it never knocks anyone out (always leaves 1 HP)")
	one.current_hp = one.max_hp
	two.current_hp = two.max_hp
	# How often: CHANCE of the turns, never in the first turns.
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	var visits := 0
	for i in 4000:
		if TechVisitor.rolls_visit(dice):
			visits += 1
	_check(absf(visits / 4000.0 - TechVisitor.CHANCE) < 0.03, "he comes on about 1 turn in 3 (%d of 4000)" % visits)
	turns.turn_number = 1
	_check(not visitor.maybe_visit(one), "never on the first turns")
	turns.turn_start_delay = 0.0


func _visitor_step(delta: float) -> bool:
	_tv_time += delta
	var turns := _tv_arena.get_node("TurnManager") as TurnManager
	var visitor: TechVisitor = _tv_arena.get("tech_visitor")
	var two: Fighter = _tv_arena.get("player_two")
	if _tv_hp == 0.0:
		if not turns.is_accepting_aim() and _tv_time < 3.0:
			return false
		# Force a visit at the end of this turn: the hook always says yes, aimed at P2.
		_tv_hp = two.current_hp
		_tv_turn = turns.turn_number
		var hook := turns.interlude
		turns.interlude = func(_just_threw: Fighter) -> bool:
			turns.interlude = hook
			visitor.visit(two)
			return true
		turns._finish_resolution()
		_tv_saw_interlude = turns.state == TurnManager.State.INTERLUDE and visitor.visible
		_tv_time = 0.0
		return false
	if _tv_time < 4.6:
		return false
	_check(_tv_saw_interlude, "he floats down between turns (the turn waits for him)")
	_check(is_equal_approx(two.current_hp, _tv_hp - 5.0), "his phone hits for 5 (%.0f -> %.0f)" % [_tv_hp, two.current_hp])
	_check(not visitor.visible and turns.turn_number == _tv_turn + 1, "then he floats away and the next turn starts")
	_tv_arena.queue_free()
	return true


func _finish() -> void:
	_finished = true
	MatchSetup.apply_on_start = false
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check_random_and_achievements() -> void:
	MatchSetup.apply_on_start = false
	var select := (load(MatchSetup.SELECT_SCENE) as PackedScene).instantiate() as CharacterSelect
	root.add_child(select)
	_check(_count_type(select, RandomCard) == 1, "the roster ends with a RANDOM card")
	var other := select.player_two_index
	var picked := {}
	for i in 20:
		select.set_active_slot(0)
		select.pick_random(false)
		picked[select.player_one_index] = true
		other = select.player_two_index if select.player_two_index != select.player_one_index else -1
	_check(other >= 0 and picked.size() >= 2, "RANDOM picks different fighters, never the other player's (%d seen)" % picked.size())
	var panel := select.show_achievements()
	_check(panel != null and _count_type(panel, PanelContainer) >= Achievements.LIST.size(), "the trophy button lists every achievement")
	panel.close()
	select.queue_free()

	Achievements.reset()
	_check(Achievements.unlock("headhunter") and not Achievements.unlock("headhunter"), "an achievement unlocks once")
	_check(not Achievements.add_progress("all_fighters", "a") and not Achievements.add_progress("all_fighters", "a") and Achievements.progress("all_fighters") == 1, "progress counts each key once")
	for key in ["b", "c"]:
		Achievements.add_progress("all_fighters", key)
	_check(Achievements.add_progress("all_fighters", "d") and Achievements.is_unlocked("all_fighters"), "reaching the goal unlocks it")
	Achievements.reread()
	_check(Achievements.is_unlocked("headhunter") and Achievements.unlocked_count() == 2, "achievements are saved and load back")
	Achievements.reset()
	PlayerStats.reset()
	# A real arena: a human Beanie Master against a Hard CPU on Lava Land.
	MatchSetup.apply_on_start = false
	var arena := (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	arena.set("player_one_roster_index", 3)
	arena.set("player_two_roster_index", 1)
	arena.set("player_one_is_ai", false)
	arena.set("player_two_is_ai", true)
	arena.set("map_theme", MapTheme.Id.VOLCANO)
	arena.set("ai_difficulty", AIProfile.Difficulty.HARD)
	arena.set("flat_terrain", true)
	root.add_child(arena)
	var turns := arena.get_node("TurnManager") as TurnManager
	var human := arena.get_node("PlayerOne") as Fighter
	var bot := arena.get_node("PlayerTwo") as Fighter
	_check(Achievements.progress("globetrotter") == 1, "starting a match counts its map for Globetrotter")
	turns.fighter_hit.emit(human, bot, 30.0, "head")
	_check(not Achievements.is_unlocked("headhunter"), "a CPU's headshot earns nothing")
	bot.apply_damage(bot.current_hp)
	turns.fighter_hit.emit(bot, human, 64.0, "head")
	turns.match_over.emit(human)
	var earned := ["headhunter", "big_hitter", "first_win", "flawless", "bot_basher"].all(func(id: String) -> bool: return Achievements.is_unlocked(id))
	_check(earned, "a human's 64-damage headshot win over a Hard bot without a scratch earns Headhunter, Big Hitter, First Victory, Flawless and Bot Basher")
	_check(Achievements.progress("all_fighters") == 1 and Achievements.progress("veteran") == 1, "the win counts toward Master of All and Veteran")
	_check(_count_type(arena, AchievementToast) >= 1, "unlocking pops up a toast")
	_check(PlayerStats.value("matches") == 1.0 and PlayerStats.value("wins") == 1.0 and PlayerStats.value("losses") == 0.0, "stats count the human's match and win, not the bot's loss")
	_check(PlayerStats.value("damage") == 64.0 and PlayerStats.value("biggest_hit") == 64.0 and PlayerStats.value("headshots") == 1.0, "stats count the human's damage, biggest hit and headshots only")
	_check(PlayerStats.value("played:captain_barnaby") == 1.0 and PlayerStats.value("won:captain_barnaby") == 1.0 and PlayerStats.favorite_fighter() == "captain_barnaby", "stats remember who you played and won with")
	_check(PlayerStats.value("streak") == 1.0 and PlayerStats.value("best_streak") == 1.0, "a win starts a streak")
	arena.queue_free()
	PlayerStats.reread()
	_check(PlayerStats.value("wins") == 1.0, "stats are saved and load back")
	var stats_select := (load(MatchSetup.SELECT_SCENE) as PackedScene).instantiate() as CharacterSelect
	root.add_child(stats_select)
	var stats_panel := stats_select.show_achievements()
	stats_panel.show_tab(AchievementsPanel.Tab.STATS)
	var lines := AchievementsPanel.stat_lines()
	_check(lines[1] == ["WINS", "1"] and lines[3] == ["WIN RATE", "100%"] and lines[9] == ["BIGGEST HIT", "64"], "the STATS tab shows them (%s)" % [lines.slice(0, 4)])
	stats_select.queue_free()
	Achievements.reset()
	PlayerStats.reset()


func _check_hat_expert() -> void:
	Achievements.reset()
	var hat := MatchSetup.load_character(MatchSetup.HAT_EXPERT)
	_check(hat.weapon.weapon_name == "Rubber Duck" and SpecialFactory.create(hat.weapon) is HatTrickSpecial, "Hat Expert throws a Rubber Duck with the Hat Trick special")
	var hop := HatTrickSpecial.hop_velocity(Vector2(500, 300), 1.0)
	_check(hop.y < -500.0 and is_equal_approx(hop.x, 400.0), "the Hat Trick hops the duck back up and keeps most of its forward speed")
	var ai := AIController.new()
	ai.rng = RandomNumberGenerator.new()
	var target := (load("res://scenes/fighters/fighter.tscn") as PackedScene).instantiate() as Fighter
	root.add_child(target)
	target.global_position = Vector2(900, 580)
	var plan: AimSolution = ai.call("_plan_hat_trick", Vector2(200, 500), target, hat.weapon, 0.0, AimSolver.Arc.AUTO)
	_check(plan != null and plan.has_special_tap() and plan.strategy == &"hat_trick", "CPU Hat Experts plan a Hat Trick onto the head")
	target.queue_free()
	_check(not MatchSetup.is_unlocked(MatchSetup.HAT_EXPERT) and MatchSetup.is_unlocked(3), "Hat Expert starts locked; the starters do not")
	var select := (load(MatchSetup.SELECT_SCENE) as PackedScene).instantiate() as CharacterSelect
	root.add_child(select)
	select.set_active_slot(0)
	select.assign_roster_index(MatchSetup.HAT_EXPERT)
	var random_ok := true
	for i in 15:
		select.pick_random(false)
		random_ok = random_ok and select.player_one_index != MatchSetup.HAT_EXPERT and select.player_two_index != MatchSetup.HAT_EXPERT
	_check(select.player_one_index != MatchSetup.HAT_EXPERT and random_ok, "a locked Hat Expert cannot be picked, not even by RANDOM")
	var cards: Array[FighterCard] = []
	_collect_cards(select, cards)
	_check(not cards[MatchSetup.HAT_EXPERT].unlocked and cards[0].unlocked, "his card shows as locked")
	_check(not select.shuffle_reel().has(MatchSetup.HAT_EXPERT) and select.shuffle_reel().size() == MatchSetup.STARTERS, "the RANDOM shuffle never flips past the locked Hat Expert")
	select.queue_free()
	var tracker := AchievementTracker.new()
	root.add_child(tracker)
	# Lambdas cannot assign outer locals, so the result goes in an array.
	var unlocked_fighter := [false]
	tracker.unlocked.connect(func(_e: Dictionary) -> void: unlocked_fighter[0] = Achievements.all_unlocked())
	for entry in Achievements.LIST:
		if entry["id"] != "veteran":
			Achievements.unlock(entry["id"])
	tracker.call("_unlock", "veteran")
	var queued: Array = tracker.get("_queue")
	_check(unlocked_fighter[0] and MatchSetup.is_unlocked(MatchSetup.HAT_EXPERT), "earning every achievement unlocks Hat Expert")
	_check(queued.any(func(e: Dictionary) -> bool: return e.get("header", "") == "NEW FIGHTER UNLOCKED"), "and announces him")
	tracker.queue_free()
	var after := (load(MatchSetup.SELECT_SCENE) as PackedScene).instantiate() as CharacterSelect
	root.add_child(after)
	after.set_active_slot(0)
	after.assign_roster_index(MatchSetup.HAT_EXPERT)
	_check(after.player_one_index == MatchSetup.HAT_EXPERT, "once unlocked he can be picked")
	_check(after.shuffle_reel().has(MatchSetup.HAT_EXPERT), "and RANDOM can land on him")
	after.queue_free()
	Achievements.reset()


func _check_boss_mode() -> void:
	Achievements.reset()
	var dog := MatchSetup.load_character(MatchSetup.TOP_DOG)
	var hat := MatchSetup.load_character(MatchSetup.HAT_EXPERT)
	_check(dog.weapon.weapon_name == "Bone" and SpecialFactory.create(dog.weapon) is BoneRainSpecial, "Top Dog throws a Bone with the Bone Rain special")
	_check(dog.max_hp > hat.max_hp and dog.weapon.base_damage > hat.weapon.base_damage and dog.max_hp - hat.max_hp <= 10.0 and dog.weapon.base_damage - hat.weapon.base_damage <= 2.0, "Top Dog is a tiny bit better than Hat Expert (%d HP / %d dmg vs %d / %d)" % [dog.max_hp, dog.weapon.base_damage, hat.max_hp, hat.weapon.base_damage])
	var rain := BoneRainSpecial.bone_velocities(3)
	var thrower := (load("res://scenes/fighters/fighter.tscn") as PackedScene).instantiate() as Fighter
	root.add_child(thrower)
	thrower.apply_character_data(dog)
	var bone := (load("res://scenes/projectiles/projectile.tscn") as PackedScene).instantiate() as Projectile
	root.add_child(bone)
	bone.launch(dog.weapon, thrower, Vector2(0, -2000), Vector2(300, -200), 5.0)
	var copies: Array[Projectile] = []
	bone.fragment_spawned.connect(func(_p: Projectile, copy: Projectile) -> void: copies.append(copy))
	bone.special.activate(bone)
	_check(is_zero_approx(bone.velocity.x) and bone.velocity.y > 400.0 and is_zero_approx(bone.wind_factor) and copies.size() == 2 and copies.all(func(c: Projectile) -> bool: return c.velocity.y > 400.0 and is_zero_approx(c.wind_factor)), "tapping drops the bone straight down (no wind) and two copies fall with it")
	for copy in copies:
		copy.queue_free()
	bone.queue_free()
	thrower.queue_free()
	_check(rain.size() == 3 and is_zero_approx(rain[0].x) and rain[0].y > 400.0 and rain[1].x < 0.0 and rain[2].x > 0.0 and is_equal_approx(rain[1].y, rain[0].y), "Bone Rain drops the bone straight down, then duplicates it into three falling bones (copies fanning out)")
	var sfx_script: Variant = load("res://scripts/fx/arena_sfx.gd")
	_check(sfx_script.hit_cue_for(WeaponData.SpecialType.BONE_RAIN) == sfx_script.Cue.CLACK, "a bone hit clacks")
	var online_dog := MatchSetup.match_character(MatchSetup.TOP_DOG, true)
	var offline_dog := MatchSetup.match_character(MatchSetup.TOP_DOG, false)
	_check(online_dog.max_hp < dog.max_hp and online_dog.weapon.base_damage < dog.weapon.base_damage and online_dog.weapon.special_power < dog.weapon.special_power, "on Two Devices Top Dog is toned down (%d HP / %d dmg / %d bones)" % [online_dog.max_hp, online_dog.weapon.base_damage, online_dog.weapon.special_power])
	_check(offline_dog == dog and dog.max_hp == 145.0 and dog.weapon.base_damage == 31.0, "everywhere else he is unchanged (and the saved fighter is untouched)")
	_check(MatchSetup.match_character(0, true) == MatchSetup.load_character(0), "the other fighters are the same online")
	var online_arena: Node = (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	MatchSetup.apply_on_start = false
	online_arena.set("player_one_roster_index", MatchSetup.TOP_DOG)
	online_arena.set("online_rules", true)
	online_arena.set("fair_first_turn", false)
	root.add_child(online_arena)
	var played: Fighter = online_arena.get_node("PlayerOne")
	_check(played.character_data.max_hp == online_dog.max_hp and played.get_weapon().base_damage == online_dog.weapon.base_damage, "an online match plays the toned-down Top Dog")
	online_arena.queue_free()
	_check(not MatchSetup.boss_mode_open() and not MatchSetup.is_unlocked(MatchSetup.TOP_DOG), "boss mode and Top Dog start locked")
	for entry in Achievements.LIST:
		Achievements.unlock(entry["id"])
	_check(MatchSetup.boss_mode_open() and not MatchSetup.is_unlocked(MatchSetup.TOP_DOG), "every achievement opens boss mode, but Top Dog stays locked until he is beaten")
	var select := (load(MatchSetup.SELECT_SCENE) as PackedScene).instantiate() as CharacterSelect
	root.add_child(select)
	var boss_button := select.find_child("BossButton", true, false) as Button
	_check(boss_button != null and boss_button.visible, "the select screen shows the BOSS button")
	_check(not select.shuffle_reel().has(MatchSetup.TOP_DOG), "RANDOM never lands on a locked Top Dog")
	select.queue_free()
	# A boss match: the boss is a giant with 10x the challenger's health in the middle of
	# the volcano, and every hit he lands takes a quarter of their health.
	MatchSetup.apply_on_start = false
	var arena: Node = (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	arena.set("player_one_roster_index", 0)
	arena.set("terrain_seed", 5)
	arena.set("boss_mode", true)
	root.add_child(arena)
	var challenger: Fighter = arena.get("player_one")
	var boss: Fighter = arena.get("player_two")
	_check(boss.character_data.fighter_id == "top_dog" and boss.is_ai_controlled and int(arena.get("map_theme")) == MapTheme.Id.VOLCANO, "the boss is Top Dog (CPU) on the volcano")
	_check(is_equal_approx(boss.max_hp, challenger.max_hp * 10.0) and is_equal_approx(boss.current_hp, boss.max_hp), "the boss has 10x the challenger's health (%d vs %d)" % [boss.max_hp, challenger.max_hp])
	_check(boss.scale.x > 1.3 and is_equal_approx(boss.position.x, 760.0) and boss.ai_profile.angle_error_degrees > 10.0 and boss.ai_profile.special_use_chance == 0.0, "he is a giant in the middle, with wild aim")
	var surface: PackedVector2Array = arena.get("terrain_surface")
	var pillar := TerrainGenerator.surface_y(surface, 760.0)
	var left_gap := TerrainGenerator.surface_y(surface, 560.0)
	var right_gap := TerrainGenerator.surface_y(surface, 960.0)
	_check(left_gap > pillar + 300.0 and right_gap > pillar + 300.0, "he stands on a pillar with lava chasms on both sides")
	var fair := true
	for zone in [DamageCalculator.ZONE_HEAD, DamageCalculator.ZONE_TORSO, DamageCalculator.ZONE_LIMB]:
		fair = fair and is_equal_approx(DamageCalculator.direct_hit_damage(boss, challenger, 31.0, zone), roundf(challenger.max_hp * 0.25))
	_check(fair, "his hits take a quarter of the challenger's health wherever they land")
	_check(is_equal_approx(DamageCalculator.direct_hit_damage(challenger, boss, 30.0, DamageCalculator.ZONE_TORSO), DamageCalculator.calculate(30.0, DamageCalculator.ZONE_TORSO)), "the challenger's hits do normal damage")
	_check(boss.knockback_scale < 0.5 and is_equal_approx(challenger.knockback_scale, 1.0), "the boss is heavy: blows barely push him")
	# Mini clones: every 300 HP the boss loses, three appear (once the shot is over).
	var turns: TurnManager = arena.get("turn_manager")
	boss.apply_damage(250.0)
	arena.call("_on_boss_turn_ended", boss)
	var minions: Array = arena.get("minions")
	_check(minions.is_empty(), "no clones before he has lost 300 HP")
	boss.apply_damage(60.0)
	arena.call("_on_boss_turn_ended", boss)
	minions = arena.get("minions")
	var clones_ok := minions.size() == 3
	for minion: Fighter in minions:
		clones_ok = clones_ok and minion.visible and is_equal_approx(minion.max_hp, 1.0) and minion.is_minion and minion.is_ally(boss) and turns.fighters.has(minion) and minion.fixed_hit_damage == 15.0 and minion.ai_profile.angle_error_degrees < boss.ai_profile.angle_error_degrees * 0.25
	_check(clones_ok, "losing 300 HP brings three sharp-shooting mini clones (1 HP, 15 damage a hit, on his side)")
	var clone: Fighter = minions[0]
	_check(is_equal_approx(DamageCalculator.direct_hit_damage(clone, challenger, 30.0, DamageCalculator.ZONE_HEAD), 15.0), "a clone's hit does 15 wherever it lands")
	var ai := AIController.new()
	_check(ai.choose_target(clone, turns.fighters) == challenger and ai.choose_target(challenger, turns.fighters) != null, "clones aim at the challenger, never at the boss or each other")
	var picker: Callable = turns.turn_picker
	var order: Array[String] = []
	var at := turns.fighters.find(challenger)
	for step in 8:
		at = picker.call(at)
		order.append(turns.fighters[at].name)
	_check(order == ["PlayerTwo", "PlayerOne", "MiniClone1", "PlayerOne", "PlayerTwo", "PlayerOne", "MiniClone2", "PlayerOne"], "turns alternate sides; his side swaps between the boss and the next clone (%s)" % [order])
	clone.apply_damage(1.0)
	_check(clone.is_defeated() and not turns.get_alive_fighters().filter(func(f: Fighter) -> bool: return not f.is_minion).size() <= 1, "one hit finishes a clone, and the match goes on")
	arena.call("_on_boss_turn_started", challenger, 9)
	_check(not clone.visible and boss.current_hp > 0.0, "the fallen clone leaves the field")
	boss.apply_damage(300.0)
	arena.call("_on_boss_turn_ended", boss)
	_check(clone.visible and not clone.is_defeated() and (arena.get("minions") as Array).size() == 3, "the next 300 HP brings the fallen clones back")
	arena.queue_free()
	# Beating him unlocks him, once, and it is kept in backups.
	var tracker := AchievementTracker.new()
	tracker.boss_mode = true
	root.add_child(tracker)
	_check(Achievements.mark_boss_beaten() and not Achievements.mark_boss_beaten(), "beating the boss is recorded once")
	_check(MatchSetup.is_unlocked(MatchSetup.TOP_DOG), "and unlocks Top Dog")
	var backup := Achievements.snapshot()
	Achievements.reset()
	_check(not MatchSetup.is_unlocked(MatchSetup.TOP_DOG), "(a reset locks him again)")
	Achievements.restore(backup)
	_check(MatchSetup.is_unlocked(MatchSetup.TOP_DOG), "restoring a backup brings him back")
	tracker.queue_free()
	var after := (load(MatchSetup.SELECT_SCENE) as PackedScene).instantiate() as CharacterSelect
	root.add_child(after)
	after.set_active_slot(0)
	after.assign_roster_index(MatchSetup.TOP_DOG)
	_check(after.player_one_index == MatchSetup.TOP_DOG and after.shuffle_reel().has(MatchSetup.TOP_DOG), "once unlocked he can be picked, and RANDOM can land on him")
	after.queue_free()
	Achievements.reset()


## Brain Freeze: five quick taps on the select screen's title freeze the game (a still
## picture eating every click, the music stopped), then it thaws and awards it.
func _check_brain_freeze() -> void:
	Achievements.reset()
	_check(Achievements.find("long_distance").is_empty() and not Achievements.find("brain_freeze").is_empty() and Achievements.LIST.size() == 12, "Long Distance is gone; Brain Freeze takes its place")
	var select := (load(MatchSetup.SELECT_SCENE) as PackedScene).instantiate() as CharacterSelect
	root.add_child(select)
	var logo := select.find_children("*", "GameLogo", true, false)[0] as GameLogo
	_check(logo.clickable and logo.mouse_filter == Control.MOUSE_FILTER_STOP, "the select screen's title takes clicks")
	# Laid out as on screen: a wide strip across the top, with the title in its middle.
	logo.size = Vector2(1224.0, 66.0)
	var middle := logo.size * 0.5
	_check(logo._has_point(middle) and not logo._has_point(Vector2(6.0, middle.y)) and not logo._has_point(Vector2(logo.size.x - 6.0, middle.y)), "only the title itself takes clicks, not the strip beside it (where the top buttons are)")
	var fps_was := GameSettings.show_fps()
	GameSettings.set_show_fps(false)
	select.toggle_fps()
	GameSettings.reread()
	var meter := root.get_node_or_null("FpsMeter")
	_check(GameSettings.show_fps() and select.find_child("FpsButton", true, false) != null, "the FPS button turns the counter on, and it is saved")
	select.toggle_fps()
	_check(not GameSettings.show_fps(), "and off again")
	var lifted := select.find_children("*", "FighterCard", true, false)
	if not lifted.is_empty():
		var card := lifted[0] as FighterCard
		card.set("_lift", FighterCard.MAX_LIFT)
		card._layout_art()
		var picture := card.get("_portrait") as Sprite2D
		var picture_bottom := picture.position.y + (picture.offset.y + picture.region_rect.size.y) * picture.scale.y
		_check(picture.region_enabled and picture_bottom <= card._card_rect().end.y + 0.5, "a lifted (picked or hovered) card's fighter stays inside it: no legs below the card (%.1f <= %.1f)" % [picture_bottom, card._card_rect().end.y])
		card.set("_lift", 0.0)
		card._layout_art()
	var rate_button := select.find_child("Fps60Button", true, false) as Button
	var rate_was := GameSettings.fps_target()
	GameSettings.set_fps_target(30)
	var rate_texts: Array[String] = []
	for i in 3:
		select.toggle_lite()
		rate_texts.append(rate_button.text)
	_check(rate_texts == ["60", "120", "30"], "the select screen's frame-rate button steps 30 -> 60 -> 120 -> 30 (%s)" % [rate_texts])
	GameSettings.set_fps_target(rate_was)
	FrameRate.apply()
	_check(select.find_child("PotatoButton", true, false) != null, "the select screen has the potato button (Potato Mode)")
	GameSettings.set_show_fps(fps_was)
	if meter != null:
		meter.call("refresh")
	for i in 4:
		logo.tapped.emit()
	_check(not select.is_frozen(), "four taps do nothing")
	select.set("_last_title_tap", -100.0)
	logo.tapped.emit()
	_check(not select.is_frozen(), "slow taps start the count over")
	for i in 4:
		logo.tapped.emit()
	var audio := root.get_node_or_null("GameAudio")
	_check(select.is_frozen() and audio != null and audio.get("music_frozen") == true, "the fifth quick tap freezes the game and stops the music")
	_check(not Achievements.is_unlocked("brain_freeze"), "(no achievement until it thaws)")
	select.call("_update_freeze", CharacterSelect.FREEZE_TIME + 0.1)
	_check(not select.is_frozen() and audio.get("music_frozen") == false and Achievements.is_unlocked("brain_freeze"), "then it thaws, the music picks up, and Brain Freeze is earned")
	select.queue_free()
	# An old save with Long Distance in it: it no longer counts.
	var config := ConfigFile.new()
	config.set_value("achievements", "unlocked", {"long_distance": 1.0, "first_win": 2.0})
	config.save(Achievements.path)
	Achievements.reread()
	_check(Achievements.unlocked_count() == 1 and Achievements.is_unlocked("first_win"), "an old Long Distance no longer counts toward the total")
	Achievements.reset()


## The slow-motion look-ahead on level ground: shots frozen in place (no physics), so
## only the prediction is tested.
func _check_finisher_prediction() -> void:
	MatchSetup.apply_on_start = false
	var arena := (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	arena.set("player_one_is_ai", false)
	arena.set("player_two_is_ai", false)
	arena.set("flat_terrain", true)
	arena.set("fair_first_turn", false)
	root.add_child(arena)
	var turns := arena.get_node("TurnManager") as TurnManager
	var slow := arena.get_node("FinisherSlowMotion") as FinisherSlowMotion
	var one := arena.get_node("PlayerOne") as Fighter
	var two := arena.get_node("PlayerTwo") as Fighter
	var weapon := one.get_weapon()
	var shots: Array[Projectile] = []
	var throw := func(from: Vector2, velocity: Vector2, multiplier: float) -> void:
		var shot := (load("res://scenes/projectiles/projectile.tscn") as PackedScene).instantiate() as Projectile
		arena.add_child(shot)
		shot.launch(weapon, one, from, velocity, 0.0)
		shot.damage_multiplier = multiplier
		shot.set_physics_process(false)
		turns.call("_register_projectile", shot)
		shots.append(shot)
	two.apply_damage(two.current_hp - 30.0)
	# A steep shot coming down onto the feet, right by the ground.
	throw.call(two.global_position + Vector2(-70, -90), Vector2(420, 560), 2.0)
	_check(slow.finishing_blow_coming(), "a knockout thrown at the feet still triggers slow motion")
	for shot in shots:
		shot.free()
	shots.clear()
	turns.get_active_projectiles()
	# Two weak bolts that only knock out together.
	var weak := 30.0 / weapon.base_damage * 0.6
	throw.call(two.get_hit_zone_global_position("torso") + Vector2(-120, 0), Vector2(600, 0), weak)
	throw.call(two.get_hit_zone_global_position("torso") + Vector2(-140, 0), Vector2(600, 0), weak)
	_check(slow.finishing_blow_coming(), "bolts that knock out together trigger slow motion")
	shots[1].free()
	shots.remove_at(1)
	turns.get_active_projectiles()
	_check(not slow.finishing_blow_coming(), "one of them alone does not")
	for shot in shots:
		shot.free()
	arena.queue_free()


## Sign-in, separate progress per player, old progress adopted, and backups.
func _check_profiles() -> void:
	var saved_paths := [Achievements.path, PlayerStats.path]
	Profiles.path = "user://test_profiles.cfg"
	Profiles.file_prefix = "user://test_profile_"
	DirAccess.remove_absolute(Profiles.path)
	Profiles.reread()
	Profiles.enabled = true
	_check(not Profiles.has_current(), "nobody is signed in on a new device")
	var first := Profiles.create("  Brendan the Great  ", 1)
	_check(Profiles.current()["name"] == "Brendan the" and Profiles.current()["avatar"] == 1, "a new player is signed in, with the name trimmed to 12 letters")
	Achievements.unlock("first_win")
	PlayerStats.add("wins", 3.0)
	PlayerStats.save()
	var second := Profiles.create("Sis", 2)
	_check(Achievements.unlocked_count() == 0 and PlayerStats.value("wins") == 0.0, "each player has their own trophies and stats")
	Profiles.sign_in(first)
	_check(Achievements.is_unlocked("first_win") and PlayerStats.value("wins") == 3.0, "signing back in brings your progress back")
	Profiles.reread()
	_check(Profiles.current_id() == first and Profiles.players().size() == 2, "the device remembers who signed in last")
	var backup := Profiles.export_backup()
	Profiles.remove(first)
	_check(not Profiles.has_current() and Profiles.players().size() == 1, "a player can be removed")
	_check(Profiles.import_backup(backup) == "Brendan the" and Achievements.is_unlocked("first_win") and PlayerStats.value("wins") == 3.0, "a backup brings a removed player back with their trophies and stats")
	_check(Profiles.import_backup("not a backup") == "", "other files are refused")
	for player: Dictionary in Profiles.players():
		Profiles.remove(player["id"])
	_check(Profiles.import_backup(backup) == "Brendan the" and Profiles.has_current() and PlayerStats.value("wins") == 3.0, "a backup restores straight onto a new device, with nobody signed in")
	PlayerStats.add("wins", 2.0)
	PlayerStats.save()
	Profiles.import_backup(backup)
	_check(PlayerStats.value("wins") == 5.0, "restoring an older backup never lowers anything")
	for player: Dictionary in Profiles.players():
		Profiles.remove(player["id"])
	Profiles.enabled = false
	Achievements.path = saved_paths[0]
	Achievements.reread()
	PlayerStats.path = saved_paths[1]
	PlayerStats.reread()


## The tutorial: the player against a training dummy, and the coach's steps.
func _check_tutorial() -> void:
	var stats_throws := PlayerStats.value("throws")
	MatchSetup.player_one_index = 3
	MatchSetup.player_two_index = 1
	MatchSetup.player_one_is_ai = false
	MatchSetup.tutorial = true
	MatchSetup.apply_on_start = true
	var arena := (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	root.add_child(arena)
	var turns := arena.get_node("TurnManager") as TurnManager
	var player := arena.get("player_one") as Fighter
	var dummy := arena.get("player_two") as Fighter
	var coach := arena.get("tutorial_coach") as TutorialCoach
	_check(arena.get("tutorial_mode") == true and not MatchSetup.tutorial, "the tutorial starts from MatchSetup.tutorial (and clears it)")
	_check(TrainingDummy.is_dummy(dummy) and is_equal_approx(dummy.current_hp, TrainingDummy.HP) and not player.is_ai_controlled, "the player faces a training dummy with plenty of health")
	_check(arena.get("map_theme") == MapTheme.Id.PEAKS and turns.turn_picker.is_valid() and turns.turn_picker.call(1) == 0, "on Sunny Peaks, and every turn is the player's (the dummy never throws back)")
	_check(arena.find_child("AchievementTracker", true, false) == null and not arena.call("tech_visitor_allowed"), "nothing counts towards stats or trophies, and no surprise visitors")
	_check(coach != null and coach.step == 0 and coach.goal() == TutorialCoach.Goal.DRAG and turns.wind_system.level == 0, "the coach starts at step 1 (Aim), in calm air")
	var drag := arena.get_node("DragAim") as DragAimController
	drag.drag_active = true
	drag.drag_screen = Vector2(120, -120)
	coach._process(0.016)
	drag.drag_active = false
	_check(coach.goal() == TutorialCoach.Goal.THROW, "dragging moves on to Throw!")
	coach._on_shot_fired(player, null)
	coach._on_fighter_hit(dummy, player, 24.0, DamageCalculator.ZONE_TORSO)
	_check(coach.get("_goal_met"), "throwing finishes Throw!")
	coach._on_turn_started(player, 2)
	_check(coach.goal() == TutorialCoach.Goal.HEADSHOT, "a first throw that already hit skips Hit the dummy")
	coach._on_shot_fired(player, null)
	coach._on_turn_ended(player)
	var skip := coach.find_child("SkipButton", true, false) as Button
	_check(not coach.get("_goal_met") and skip != null and skip.visible, "a miss keeps the step (with a tip) and it can be skipped")
	coach._on_shot_fired(player, null)
	coach._on_fighter_hit(dummy, player, 40.0, DamageCalculator.ZONE_HEAD)
	coach._on_turn_started(player, 3)
	_check(coach.goal() == TutorialCoach.Goal.SPECIAL, "a headshot finishes Go for the head")
	coach._on_shot_fired(player, null)
	coach._on_special_activated(player, null, player.get_weapon().special_type)
	coach._on_turn_started(player, 4)
	_check(coach.goal() == TutorialCoach.Goal.WIND_HIT and turns.wind_system.level == TutorialCoach.WIND_STEP_LEVEL, "using the special finishes it; then the wind blows for Mind the wind")
	dummy.current_hp = 100.0
	coach.skip_step()
	coach._on_turn_started(player, 5)
	_check(coach.goal() == TutorialCoach.Goal.NEXT and is_equal_approx(dummy.current_hp, TrainingDummy.HP) and turns.wind_system.level == 0, "SKIP moves on, the dummy is topped back up, and the air is calm again")
	(coach.find_child("NextButton", true, false) as Button).pressed.emit()
	var play := coach.find_child("PlayButton", true, false) as Button
	var practise := coach.find_child("PractiseButton", true, false) as Button
	_check(coach.goal() == TutorialCoach.Goal.FINISH and play.visible and practise.visible, "NEXT reaches You're ready!, with PLAY A MATCH and KEEP PRACTISING")
	var seen_was := GameSettings.tutorial_seen()
	GameSettings.set_tutorial_seen(false)
	practise.pressed.emit()
	_check(coach.is_practising() and not (coach.find_child("Card", true, false) as Control).visible and GameSettings.tutorial_seen(), "KEEP PRACTISING hides the coach (the tutorial counts as seen)")
	GameSettings.set_tutorial_seen(seen_was)
	_check(is_equal_approx(PlayerStats.value("throws"), stats_throws), "the tutorial's throws are not counted in the stats")
	var menu := arena.find_child("PauseMenu", true, false) as PauseMenu
	menu.open()
	_check(_has_button_text(menu, "LEAVE TUTORIAL") and _has_button_text(menu, "START OVER"), "the tutorial's pause menu offers START OVER and LEAVE TUTORIAL")
	menu.close()
	arena.queue_free()


func _has_button_text(node: Node, text: String) -> bool:
	if node is Button and (node as Button).text == text:
		return true
	for child in node.get_children():
		if _has_button_text(child, text):
			return true
	return false


func _check_pause_menu() -> void:
	# Against the CPU: a real arena, the game freezes.
	MatchSetup.apply_on_start = false
	var arena := (load(MatchSetup.ARENA_SCENE) as PackedScene).instantiate()
	arena.set("player_two_is_ai", true)
	arena.set("flat_terrain", true)
	root.add_child(arena)
	var menu := arena.find_child("PauseMenu", true, false) as PauseMenu
	_check(menu != null and menu.pause_button.visible and not menu.is_online(), "the arena has a pause button")
	menu.open()
	_check(paused and menu.is_open(), "against the CPU, pausing freezes the game")
	var fps_toggle := menu.find_child("FpsToggle", true, false) as Button
	var fps_mode := menu.find_child("FpsModeToggle", true, false) as Button
	_check(fps_toggle != null and fps_mode != null and fps_toggle.text.begins_with("FPS COUNTER") and fps_mode.text.ends_with("FPS"), "the pause menu has the FPS COUNTER and frame-rate switches")
	var fps_was := GameSettings.fps_target()
	GameSettings.set_fps_target(30)
	FrameRate.apply()
	menu._refresh_fps_mode_button()
	_check(Engine.max_fps == 30 and fps_mode.text == "30 FPS", "by default the game runs at a steady 30 FPS (easy on slower devices)")
	fps_mode.pressed.emit()
	GameSettings.reread()
	_check(GameSettings.fps_target() == 60 and Engine.max_fps == FrameRate.CAP_60 and fps_mode.text == "60 FPS", "60 FPS: a steady 60 (on 120 Hz screens too), saved, at once mid-match")
	fps_mode.pressed.emit()
	GameSettings.reread()
	_check(GameSettings.fps_target() == 120 and Engine.max_fps == 0 and fps_mode.text == "120 FPS", "120 FPS: no cap, one frame per screen refresh (120 on a 120 Hz screen)")
	fps_mode.pressed.emit()
	_check(GameSettings.fps_target() == 30 and Engine.max_fps == 30, "and round again to 30")
	_check(FrameRate.closest_mode(144) == 120 and FrameRate.closest_mode(59) == 60 and FrameRate.closest_mode(0) == 30, "odd values snap to 30 / 60 / 120")
	GameSettings.set_fps_target(fps_was)
	FrameRate.apply()
	# The "?" switch: the Tech Visitor against the CPU (not boss or Expert).
	var visitor_toggle := menu.find_child("VisitorToggle", true, false) as Button
	var visitor_was := GameSettings.visitor_vs_cpu()
	GameSettings.set_visitor_vs_cpu(false)
	menu._refresh_visitor_button()
	_check(visitor_toggle != null and visitor_toggle.visible and visitor_toggle.text == "?", "against the CPU, the pause menu has a \"?\" switch")
	_check(not arena.call("tech_visitor_allowed"), "off: no Tech Visitor against the CPU")
	visitor_toggle.pressed.emit()
	GameSettings.reread()
	_check(GameSettings.visitor_vs_cpu() and arena.call("tech_visitor_allowed"), "\"?\" on: he can drop in on CPU matches (saved)")
	arena.set("boss_mode", true)
	menu._refresh_visitor_button()
	_check(not visitor_toggle.visible and not arena.call("tech_visitor_allowed"), "no \"?\" switch and no visitor in boss mode")
	arena.set("boss_mode", false)
	arena.set("ai_difficulty", AIProfile.Difficulty.EXPERT)
	menu._refresh_visitor_button()
	_check(not visitor_toggle.visible and not arena.call("tech_visitor_allowed"), "nor against Expert's mini boss")
	arena.set("ai_difficulty", AIProfile.Difficulty.NORMAL)
	visitor_toggle.pressed.emit()
	_check(not GameSettings.visitor_vs_cpu() and not arena.call("tech_visitor_allowed"), "and \"?\" off again turns him off")
	GameSettings.set_visitor_vs_cpu(visitor_was)
	# Potato Mode: lighter graphics for lower-powered devices.
	var potato_toggle := menu.find_child("PotatoToggle", true, false) as Button
	var potato_was := GameSettings.potato()
	var fps_before := GameSettings.fps_target()
	GameSettings.set_potato(false)
	GameSettings.set_fps_target(120)
	PotatoMode.apply(self)
	var full := PotatoMode.pieces(20)
	_check(potato_toggle != null and potato_toggle.visible, "the pause menu has the potato button")
	potato_toggle.pressed.emit()
	GameSettings.reread()
	_check(GameSettings.potato() and root.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT, "Potato Mode on: saved, and the game draws at its base size (scaled up to the screen)")
	_check(Engine.max_fps == 30, "Potato Mode holds a steady 30 FPS, even with 120 FPS picked")
	_check(full == 20 and PotatoMode.pieces(20) < 10 and PotatoMode.pieces(7, 3) == 3, "and spawns fewer effect pieces (blood, bursts, dust, wind streaks)")
	var snow := SkyDecor.new()
	root.add_child(snow)
	snow.setup("snow", true)
	snow._process(0.1)
	var birds := SkyDecor.new()
	root.add_child(birds)
	birds.setup("birds", false)
	birds.start_flock()
	birds._process(0.1)
	_check(birds.birds.is_empty(), "no bird flocks in Potato Mode")
	snow.queue_free()
	birds.queue_free()
	potato_toggle.pressed.emit()
	_check(not GameSettings.potato() and root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and Engine.max_fps == 0, "off again: full detail and the 120 FPS choice come back")
	GameSettings.set_fps_target(fps_before)
	GameSettings.set_potato(potato_was)
	PotatoMode.apply(self)
	menu.close()
	_check(not paused and not menu.is_open(), "resume unfreezes it")
	arena.queue_free()
	# Online: a stand-in arena that records messages.
	var fake := Node.new()
	fake.set_script(load("res://tests/fake_online_arena.gd"))
	root.add_child(fake)
	var online := PauseMenu.new()
	online.arena = fake
	fake.add_child(online)
	online.open()
	_check(not paused and online.is_open(), "online the menu opens but the game keeps going")
	online.ask_change()
	_check(fake.sent.back() == {"t": "change_ask"} and fake.left == 0, "asking to change fighters sends a request and waits")
	online.on_reply({"t": "change_reply", "ok": false})
	_check(fake.left == 0 and online.ask_state == PauseMenu.Ask.NONE and online.is_open(), "if the other player says no, both keep playing")
	online.close()
	online.on_ask()
	_check(online.is_open() and online.ask_state == PauseMenu.Ask.ASKED_BY_OTHER, "the other player's request pops up")
	online.answer(false)
	_check(fake.sent.back().get("ok") == false and fake.left == 0, "saying KEEP PLAYING sends no and stays")
	online.on_ask()
	online.answer(true)
	_check(fake.left == 1, "agreeing takes both back to character select")
	online.ask_change()
	online.on_ask()
	_check(fake.left == 2, "both asking at once counts as agreeing")
	online.ask_change()
	online.call("_on_match_started", [])
	_check(online.ask_state == PauseMenu.Ask.NONE and not online.is_open(), "a rematch clears a request that was still waiting")
	fake.queue_free()


func _check_sound_switch() -> void:
	var audio := root.get_node_or_null("GameAudio")
	var saved := GameSettings.sound_level()
	_check(audio != null and AudioServer.bus_count == 1, "the game has a sound manager and adds no audio buses (an extra bus silenced the web build)")
	GameSettings.set_sound_level(2)
	audio.apply_setting()
	_check(not AudioServer.is_bus_mute(0) and audio.music_allowed(), "all sound on: nothing muted")
	audio.cycle_setting()
	_check(not AudioServer.is_bus_mute(0) and not audio.music_allowed() and GameSettings.sound_level() == 1, "first tap: music off, sound effects on")
	audio.cycle_setting()
	_check(AudioServer.is_bus_mute(0) and GameSettings.sound_level() == 0, "second tap: all sound off")
	GameSettings.reread()
	_check(GameSettings.sound_level() == 0, "the sound setting is saved")
	GameSettings.set_sound_level(saved)
	audio.apply_setting()

