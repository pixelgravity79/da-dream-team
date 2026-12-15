extends Node2D
## Duel arena. Roster indexes come from the exports (used by tests and the
## standalone scene) unless the character select screen staged a MatchSetup.

@export_range(0, 5) var player_one_roster_index: int = 0
@export_range(0, 5) var player_two_roster_index: int = 1
@export var player_one_is_ai: bool = false
@export var player_two_is_ai: bool = true
## Cliff terrain (TerrainGenerator). -1 rolls a new layout every match and rematch;
## any other value always builds that same layout.
@export var terrain_seed: int = -1
## Level ground instead of cliffs (the systems tests use it for exact AI checks).
@export var flat_terrain: bool = false
## Who throws first: a coin flip for a new match, the loser of the last match for a
## rematch. Off = Player One always starts (tests and the balance report).
@export var fair_first_turn: bool = true
## Extra max HP for the fighter who throws second, offsetting the extra turn the first
## thrower can get. 0 turns it off.
@export_range(0.0, 0.5, 0.01) var second_turn_head_start: float = 0.15
## The map's look (MapTheme.Id). Only the picture changes.
@export var map_theme: int = MapTheme.Id.PEAKS
## How well CPU fighters aim. On Expert, a CPU fighting a human is a mini boss (see
## make_mini_boss).
@export var ai_difficulty: AIProfile.Difficulty = AIProfile.Difficulty.NORMAL

## Expert's mini boss: whichever fighter the CPU plays, with MINI_BOSS_HP and
## MINI_BOSS_SCALE (hitboxes grow with it) and a fiery aura. It aims between Normal and
## Hard; a Normal CPU challenger wins about 8% (a plain Hard bot: 15%).
const MINI_BOSS_HP := 250.0
const MINI_BOSS_SCALE := 1.5
## Two Devices rules (a toned-down Top Dog, see MatchSetup.match_character). On for any
## online match; tests turn it on directly.
@export var online_rules: bool = false
## Secret boss fight: Player One against Top Dog, a giant (BOSS_SCALE) with
## BOSS_HP_FACTOR x their health on a lava pillar in the middle of the volcano. He aims
## badly (AIProfile.create_boss) but every hit takes BOSS_HIT_SHARE of their max health,
## wherever it lands. The challenger always throws first.
## Boss mode: a wave of mini clones just appeared on the pillar.
signal minions_summoned(clones: Array[Fighter])
@export var boss_mode: bool = false

const BOSS_X := 760.0
const BOSS_SCALE := 1.4
const BOSS_HP_FACTOR := 10.0
const BOSS_HIT_SHARE := 0.25
const BOSS_KNOCKBACK := 0.3
## Every BOSS_WAVE_HP the boss loses, he summons MINION_COUNT mini clones of himself
## (MINION_SCALE size) on his pillar, in front of him. They aim really well and every
## hit does MINION_DAMAGE, but one hit of any kind finishes them. His side throws one at
## a time, alternating with the challenger: the boss, then a clone, then the boss...
const BOSS_WAVE_HP := 300.0
const ArenaSfxScript = preload("res://scripts/fx/arena_sfx.gd")
const MINION_COUNT := 3
const MINION_SCALE := 0.6
const MINION_DAMAGE := 15.0
const MINION_X: Array[float] = [652.0, 682.0, 712.0]

var minions: Array[Fighter] = []
var _waves_done := 0
var _wave_pending := false
var _enemy_cursor := -1
var _clone_cursor := -1

## Layouts tried before falling back to level ground (each must leave clear shots).
const TERRAIN_ATTEMPTS := 12
const TERRAIN_SEED_STRIDE := 7919

## The current ground surface (arena space, left to right) and the seed that built it
## (-1 for level ground).
var terrain_surface: PackedVector2Array = TerrainGenerator.flat()
var current_terrain_seed: int = -1

## Online play: the link to the other device (NetSession, or a LoopbackLink in tests),
## which fighter this device plays (0 = PlayerOne, 1 = PlayerTwo) and the shared wind
## seed. Set before the arena enters the tree, or staged through MatchSetup.online.
var net_link: Object
var net_local_slot: int = -1
var net_rng_seed: int = 1
var net_match: NetMatch
## Slot (0 = PlayerOne, 1 = PlayerTwo) that threw first this match, and the last winner.
var first_slot: int = 0
## The pause button and menu (PauseMenu).
var pause_menu: PauseMenu
## The Tech Visitor (two-player matches only): floats down now and then and throws his
## phone at whoever has the most health.
var tech_visitor: TechVisitor
## The tutorial (MatchSetup.tutorial): Player One's pick against a TrainingDummy that
## never throws back, on Sunny Peaks, while a TutorialCoach teaches the controls. The
## player keeps every turn, nothing counts towards stats or trophies, and no surprise
## visitors drop in.
@export var tutorial_mode: bool = false
const TUTORIAL_TERRAIN_SEED := 9
var tutorial_coach: TutorialCoach
var _last_winner_slot: int = -1

var _player_one_facing: bool = true
var _player_two_facing: bool = false

@onready var player_one: Fighter = $PlayerOne
@onready var player_two: Fighter = $PlayerTwo
@onready var turn_manager: TurnManager = $TurnManager
@onready var _ground_art: Node2D = $Ground/TerrainArt
@onready var _ground_collision: CollisionPolygon2D = $Ground/Collision


func _ready() -> void:
	turn_manager.aim_changed.connect(_on_aim_changed)
	turn_manager.shot_fired.connect(_on_shot_fired)
	turn_manager.match_over.connect(_on_match_over)
	if MatchSetup.apply_on_start:
		player_one_roster_index = clampi(MatchSetup.player_one_index, 0, MatchSetup.ROSTER.size() - 1)
		player_two_roster_index = clampi(MatchSetup.player_two_index, 0, MatchSetup.ROSTER.size() - 1)
		player_one_is_ai = MatchSetup.player_one_is_ai
		player_two_is_ai = MatchSetup.player_two_is_ai
		map_theme = MatchSetup.map_theme
		ai_difficulty = MatchSetup.ai_difficulty
		boss_mode = MatchSetup.boss_mode and not MatchSetup.online
		MatchSetup.boss_mode = false
		tutorial_mode = MatchSetup.tutorial and not MatchSetup.online
		MatchSetup.tutorial = false
		if MatchSetup.online and Net.session().is_connected_to_peer():
			net_link = Net.session()
			net_local_slot = Net.session().local_slot()
			terrain_seed = MatchSetup.terrain_seed
			net_rng_seed = MatchSetup.rng_seed
		MatchSetup.apply_on_start = false
	if net_link != null:
		_setup_online()
	if boss_mode:
		_setup_boss_mode()
	if tutorial_mode:
		_setup_tutorial()
	apply_map_theme(map_theme)
	turn_manager.set_ai_difficulty(ai_difficulty)
	var slow_motion := FinisherSlowMotion.new()
	slow_motion.name = "FinisherSlowMotion"
	slow_motion.turn_manager = turn_manager
	slow_motion.camera = get_node_or_null("Camera2D") as FollowCamera
	add_child(slow_motion)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	pause_menu.arena = self
	pause_menu.compact = DeviceProfile.compact_ui()
	var hud := get_node_or_null("HUD")
	(hud if hud != null else self).add_child(pause_menu)
	if not tutorial_mode:
		var tracker := AchievementTracker.new()
		tracker.name = "AchievementTracker"
		tracker.turn_manager = turn_manager
		tracker.map_theme = map_theme
		tracker.ai_difficulty = ai_difficulty
		tracker.online = is_online()
		tracker.boss_mode = boss_mode
		add_child(tracker)
	else:
		_add_tutorial_coach(hud if hud != null else self)
	tech_visitor = TechVisitor.new()
	tech_visitor.name = "TechVisitor"
	tech_visitor.turn_manager = turn_manager
	tech_visitor.allowed = tech_visitor_allowed
	add_child(tech_visitor)
	_player_one_facing = player_one.facing_right
	_player_two_facing = player_two.facing_right
	_prepare_fighter(player_one, player_one_roster_index, _player_one_facing, player_one_is_ai)
	_prepare_fighter(player_two, player_two_roster_index, _player_two_facing, player_two_is_ai)
	build_terrain()
	_start_duel()


## Repaints the sky, clouds, peaks, trees and cliffs in a MapTheme, with its sky extra.
func apply_map_theme(id: int) -> void:
	map_theme = clampi(id, 0, MapTheme.count() - 1)
	var palette := MapTheme.palette(map_theme)
	var sky := get_node_or_null("SkyLayer/Sky") as TextureRect
	if sky != null and sky.texture is GradientTexture2D:
		var texture := (sky.texture as GradientTexture2D).duplicate(true) as GradientTexture2D
		texture.gradient.colors = PackedColorArray([palette["sky_top"], palette["sky_bottom"]])
		sky.texture = texture
	for path in ["Clouds/Artwork", "Peaks/Artwork", "Forest/Artwork", "Ground/TerrainArt"]:
		var art := get_node_or_null(path)
		if art != null:
			art.set("palette", palette)
	for spot in [["SkyLayer", false], ["WindLayer", true]]:
		var layer := get_node_or_null(spot[0])
		if layer == null:
			continue
		var decor := layer.get_node_or_null("SkyDecor") as SkyDecor
		if decor == null:
			decor = SkyDecor.new()
			decor.name = "SkyDecor"
			layer.add_child(decor)
			if not spot[1]:
				# Just in front of the sky gradient.
				layer.move_child(decor, 1)
		decor.setup(str(palette["sky"]), spot[1])


func rematch() -> void:
	if net_link != null:
		# The host picks the new seeds for both devices.
		if net_local_slot == 0:
			_start_online_rematch()
		else:
			net_match.send_control({"t": "rematch_request"})
		return
	_restart()


func _restart() -> void:
	_prepare_fighter(player_one, player_one_roster_index, _player_one_facing, player_one_is_ai)
	_prepare_fighter(player_two, player_two_roster_index, _player_two_facing, player_two_is_ai)
	build_terrain()
	_start_duel()


## Picks who throws first, gives the other fighter its head start, and starts the match.
## Online, both devices make the same choice: the coin flip uses the shared-seed rng.
func _start_duel() -> void:
	first_slot = 0
	if fair_first_turn:
		if _last_winner_slot >= 0:
			first_slot = 1 - _last_winner_slot
		else:
			first_slot = turn_manager.rng.randi_range(0, 1)
	var duel: Array[Fighter] = [player_one, player_two]
	if not boss_mode and _expert_against_human():
		# Expert: the CPU is a mini boss (any head start is folded into its 250 HP).
		for fighter in duel:
			if fighter.is_ai_controlled:
				make_mini_boss(fighter)
	elif boss_mode:
		player_two.set_match_max_hp(player_one.character_data.max_hp * BOSS_HP_FACTOR)
		_reset_minions()
	if not boss_mode and second_turn_head_start > 0.0 and duel[1 - first_slot].scale.x <= 1.0:
		duel[1 - first_slot].grant_head_start(second_turn_head_start)
	if tutorial_mode:
		# The dummy never throws back: every turn is the player's.
		turn_manager.turn_picker = func(_just_threw: int) -> int: return 0
	turn_manager.start_match(duel, first_slot)


# --- Expert: the mini boss ----------------------------------------------------------

## Expert is on and one side is a human (CPU vs CPU stays an ordinary match).
func _expert_against_human() -> bool:
	if tutorial_mode:
		return false
	return ai_difficulty == AIProfile.Difficulty.EXPERT and net_link == null and (player_one.is_ai_controlled != player_two.is_ai_controlled)


## Makes `fighter` Expert's mini boss: MINI_BOSS_HP, MINI_BOSS_SCALE size, a fiery aura.
func make_mini_boss(fighter: Fighter) -> void:
	fighter.scale = Vector2.ONE * MINI_BOSS_SCALE
	fighter.set_match_max_hp(MINI_BOSS_HP)
	var has_aura := fighter.get_children().any(func(child: Node) -> bool: return child is BossAura and not child.is_queued_for_deletion())
	if not has_aura:
		var aura := BossAura.new()
		aura.name = "BossAura"
		fighter.add_child(aura)


# --- Boss mode: mini clones ----------------------------------------------------------

## A new match or rematch: no clones, no waves yet, and the turns alternate sides.
func _reset_minions() -> void:
	_waves_done = 0
	_wave_pending = false
	_enemy_cursor = -1
	_clone_cursor = -1
	for minion in minions:
		_bench(minion)
	turn_manager.turn_picker = _pick_boss_mode_turn
	if not player_two.damaged.is_connected(_on_boss_damaged):
		player_two.damaged.connect(_on_boss_damaged)
	if not turn_manager.turn_ended.is_connected(_on_boss_turn_ended):
		turn_manager.turn_ended.connect(_on_boss_turn_ended)
	if not turn_manager.turn_started.is_connected(_on_boss_turn_started):
		turn_manager.turn_started.connect(_on_boss_turn_started)


## Each BOSS_WAVE_HP lost (falls included) calls a wave, summoned once the shot is over.
func _on_boss_damaged(_fighter: Fighter, _amount: float, _zone: String, hp: float) -> void:
	if hp <= 0.0:
		return
	var due := int((player_two.max_hp - hp) / BOSS_WAVE_HP)
	if due > _waves_done:
		_waves_done = due
		_wave_pending = true


func _on_boss_turn_ended(_fighter: Fighter) -> void:
	if _wave_pending and boss_mode and not player_two.is_defeated() and not player_one.is_defeated():
		_wave_pending = false
		summon_minions()


## Brings up to MINION_COUNT mini clones onto the pillar (fresh ones replace the fallen).
func summon_minions() -> void:
	while minions.size() < MINION_COUNT:
		minions.append(_make_minion())
	for index in minions.size():
		var minion := minions[index]
		if minion.visible and not minion.is_defeated():
			continue
		minion.apply_character_data(_minion_data())
		minion.set_match_max_hp(1.0)
		minion.spawn_x = MINION_X[index]
		minion.place_at_home(terrain_surface)
		minion.set_facing(false)
		minion.visible = true
		minion.scale = Vector2.ONE * MINION_SCALE * 0.2
		create_tween().tween_property(minion, "scale", Vector2.ONE * MINION_SCALE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		turn_manager.add_fighter(minion)
	var sfx := get_node_or_null("SFX")
	if sfx != null and sfx.has_method("_play"):
		sfx.call("_play", ArenaSfxScript.Cue.BARK)
	minions_summoned.emit(minions)


func _make_minion() -> Fighter:
	var minion := (load("res://scenes/fighters/fighter.tscn") as PackedScene).instantiate() as Fighter
	minion.name = "MiniClone%d" % (minions.size() + 1)
	add_child(minion)
	move_child(minion, player_two.get_index())
	minion.is_ai_controlled = true
	minion.is_minion = true
	minion.team = 1
	minion.fixed_hit_damage = MINION_DAMAGE
	minion.ai_profile = AIProfile.create_minion()
	minion.defeated.connect(func(_f: Fighter) -> void:
		# One hit and it fades away (it leaves the field when the next turn starts, once
		# its knockback is over).
		create_tween().tween_property(minion, "modulate:a", 0.0, 0.4).set_delay(0.5))
	# Made off the field: summon_minions brings it on.
	_bench(minion)
	return minion


## Takes a clone off the field: hidden, out of the way of every shot, skipped in turns
## (quietly: no knockout is reported for it).
func _bench(minion: Fighter) -> void:
	minion.current_hp = 0.0
	minion.visible = false
	minion.modulate = Color.WHITE
	minion.position = Vector2(minion.spawn_x, 5000.0)


## Fallen clones leave the field once the shot that got them is over.
func _on_boss_turn_started(_fighter: Fighter, _turn: int) -> void:
	for minion in minions:
		if minion.visible and minion.is_defeated():
			_bench(minion)


func _minion_data() -> CharacterData:
	var data := MatchSetup.load_character(MatchSetup.TOP_DOG).duplicate() as CharacterData
	data.display_name = "Mini Dog"
	return data


## Boss mode turns: the challenger, then the boss's side, then the challenger again.
## The boss's side takes turns between the boss and his clones (boss, a clone, boss, the
## next clone, ...), so the clones throw half as often as they would one after another.
func _pick_boss_mode_turn(just_threw: int) -> int:
	var fighters := turn_manager.fighters
	var challenger := fighters.find(player_one)
	if just_threw != challenger:
		return challenger
	var boss := fighters.find(player_two)
	var clones: Array[int] = []
	for index in fighters.size():
		var fighter := fighters[index]
		if fighter.is_minion and is_instance_valid(fighter) and not fighter.is_defeated():
			clones.append(index)
	if clones.is_empty() or _enemy_cursor < 0 or _enemy_cursor != boss:
		_enemy_cursor = boss
		return boss
	# The boss threw last: the next clone in rotation.
	var next := clones[0]
	for index in clones:
		if index > _clone_cursor:
			next = index
			break
	_clone_cursor = next
	_enemy_cursor = next
	return next


func _on_match_over(winner: Fighter) -> void:
	_last_winner_slot = -1 if winner == null else (0 if winner == player_one else 1)
	if boss_mode and winner == player_one:
		# The boss is beaten: his clones fade away with him.
		for minion in minions:
			if minion.visible:
				create_tween().tween_property(minion, "modulate:a", 0.0, 0.6)


## The Tech Visitor comes when two people play each other (one device or two), and
## against the CPU when the pause menu's "?" switch is on. Never in boss mode or against
## Expert's mini boss.
func tech_visitor_allowed() -> bool:
	if boss_mode or tutorial_mode:
		return false
	if not player_one.is_ai_controlled and not player_two.is_ai_controlled:
		return true
	return visitor_switch_shown() and GameSettings.visitor_vs_cpu()


## The pause menu offers the "?" switch: a match against the CPU (offline), not boss
## mode, not Expert's mini boss.
func visitor_switch_shown() -> bool:
	return not boss_mode and not tutorial_mode and not is_online() and (player_one.is_ai_controlled or player_two.is_ai_controlled) and not _expert_against_human()


func is_online() -> bool:
	return net_link != null


func _setup_online() -> void:
	player_one_is_ai = false
	player_two_is_ai = false
	_seed_randomness(net_rng_seed)
	net_match = NetMatch.new()
	net_match.name = "NetMatch"
	add_child(net_match)
	net_match.setup(net_link, turn_manager)
	net_match.control_received.connect(_on_net_control)
	if net_link.has_signal("peer_disconnected"):
		net_link.peer_disconnected.connect(_on_peer_left)


## Wind (TurnManager.rng) and cosmetic randomness (beanie colours) follow the shared seed.
func _seed_randomness(value: int) -> void:
	turn_manager.rng.seed = value
	seed(value)


func _start_online_rematch() -> void:
	var next := {"t": "rematch", "terrain": randi() % 1000000, "rng": 1 + randi() % 1000000, "epoch": net_match.epoch + 1}
	net_match.send_control(next)
	_apply_online_rematch(next)


func _apply_online_rematch(msg: Dictionary) -> void:
	terrain_seed = int(msg["terrain"])
	net_rng_seed = int(msg["rng"])
	_seed_randomness(net_rng_seed)
	net_match.begin_epoch(int(msg["epoch"]))
	_restart()


func _on_net_control(msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"rematch_request":
			if net_local_slot == 0:
				_start_online_rematch()
		"rematch":
			_apply_online_rematch(msg)
		"to_select":
			_go_to_select()
		"change_ask":
			if pause_menu != null:
				pause_menu.on_ask()
		"change_reply":
			if pause_menu != null:
				pause_menu.on_reply(msg)


func _on_peer_left() -> void:
	MatchSetup.online = false
	turn_manager.stop_match()
	var notice := NoticeOverlay.show_notice(self, "The other player left the game.", "BACK TO FIGHTERS")
	notice.confirmed.connect(_go_to_select)


## Rolls the ground for this match, then stands both fighters on it. A layout is used
## only if each fighter has a clear windless arc onto the other's head.
func build_terrain() -> void:
	var surface := TerrainGenerator.flat()
	current_terrain_seed = -1
	if not flat_terrain:
		var base_seed := terrain_seed if terrain_seed >= 0 else randi() % 1000000
		for attempt in TERRAIN_ATTEMPTS:
			var seed := base_seed + attempt * TERRAIN_SEED_STRIDE
			var candidate := TerrainGenerator.generate_boss(seed, player_one.spawn_x, player_two.spawn_x) if boss_mode else TerrainGenerator.generate(seed, player_one.spawn_x, player_two.spawn_x)
			if has_clear_shots(candidate):
				surface = candidate
				current_terrain_seed = seed
				break
	terrain_surface = surface
	turn_manager.terrain_surface = surface
	_ground_collision.polygon = TerrainGenerator.collision_polygon(surface)
	_ground_art.set("surface", surface)
	# Knockback moved them last match: everyone starts back on their own spot.
	for fighter: Fighter in [player_one, player_two]:
		fighter.place_at_home(surface)


## True if, with no wind, each fighter can arc a shot onto the other's head over `surface`.
func has_clear_shots(surface: PackedVector2Array) -> bool:
	var solver := AimSolver.new()
	solver.obstacle_check = func(from: Vector2, to: Vector2) -> bool:
		return TerrainGenerator.segment_hits(surface, from, to)
	for pair: Array in [[player_one, player_two], [player_two, player_one]]:
		var shooter: Fighter = pair[0]
		var target: Fighter = pair[1]
		var weapon := shooter.get_weapon()
		if weapon == null:
			continue
		var origin := _standing_at(surface, shooter) + shooter.launch_point.position * shooter.scale
		var head := _standing_at(surface, target) + target.head_hitbox.position * target.scale
		if not solver.solve(origin, head, weapon, 0.0).clear_path:
			return false
	return true


func _standing_at(surface: PackedVector2Array, fighter: Fighter) -> Vector2:
	return Vector2(fighter.spawn_x, TerrainGenerator.surface_y(surface, fighter.spawn_x))


func leave_to_select() -> void:
	if net_link != null and net_match != null:
		net_match.send_control({"t": "to_select"})
	_go_to_select()


func _go_to_select() -> void:
	MatchSetup.player_one_index = player_one_roster_index
	MatchSetup.player_two_index = player_two_roster_index
	MatchSetup.player_one_is_ai = player_one_is_ai
	MatchSetup.player_two_is_ai = player_two_is_ai
	MatchSetup.apply_on_start = false
	turn_manager.stop_match()
	get_tree().paused = false
	MatchSetup.go_to(MatchSetup.SELECT_SCENE)


func _prepare_fighter(fighter: Fighter, index: int, facing: bool, ai: bool) -> void:
	var data := MatchSetup.match_character(index, online_rules or net_link != null)
	if tutorial_mode and fighter == player_two:
		data = TrainingDummy.character()
	fighter.apply_character_data(data)
	fighter.set_facing(facing)
	fighter.is_ai_controlled = ai
	var slot := 0 if fighter == player_one else 1
	fighter.is_network_controlled = net_link != null and slot != net_local_slot
	var boss := boss_mode and fighter == player_two
	fighter.scale = Vector2.ONE * (BOSS_SCALE if boss else 1.0)
	if not boss:
		# A mini boss gets its aura back in _start_duel.
		for child in fighter.get_children():
			if child is BossAura:
				child.queue_free()
	fighter.boss_hit_share = BOSS_HIT_SHARE if boss else 0.0
	fighter.knockback_scale = BOSS_KNOCKBACK if boss else 1.0
	fighter.team = (1 if boss else 0) if boss_mode else -1
	if boss:
		fighter.ai_profile = AIProfile.create_boss()
		if not fighter.get_children().any(func(child: Node) -> bool: return child is BossAura and not child.is_queued_for_deletion()):
			var aura := BossAura.new()
			aura.name = "BossAura"
			fighter.add_child(aura)


## The tutorial: the player (Player One) against the training dummy on Sunny Peaks, on a
## known layout, with the first turn and no head start. Set up before the fighters are
## prepared.
func _setup_tutorial() -> void:
	boss_mode = false
	player_one_is_ai = false
	player_two_is_ai = true
	map_theme = MapTheme.Id.PEAKS
	terrain_seed = TUTORIAL_TERRAIN_SEED
	fair_first_turn = false
	second_turn_head_start = 0.0


## The coach goes under the pause menu, so pausing still covers everything.
func _add_tutorial_coach(parent: Node) -> void:
	tutorial_coach = TutorialCoach.new()
	tutorial_coach.name = "TutorialCoach"
	tutorial_coach.arena = self
	tutorial_coach.turn_manager = turn_manager
	tutorial_coach.drag_aim = get_node_or_null("DragAim") as DragAimController
	parent.add_child(tutorial_coach)
	if pause_menu != null and pause_menu.get_parent() == parent:
		parent.move_child(tutorial_coach, pause_menu.get_index())
	var hud := get_node_or_null("HUD/BattleHud")
	if hud != null:
		hud.set("show_turn_banner", false)


## Boss mode: the challenger (Player One, a human) against Top Dog in the middle of the
## volcano. Set up before the fighters are prepared.
func _setup_boss_mode() -> void:
	player_two_roster_index = MatchSetup.TOP_DOG
	player_two_is_ai = true
	map_theme = MapTheme.Id.VOLCANO
	fair_first_turn = false
	second_turn_head_start = 0.0
	player_two.spawn_x = BOSS_X
	player_two.position.x = BOSS_X


func _on_aim_changed(fighter: Fighter, angle: float, _power: float) -> void:
	fighter.pose_aim(angle)


func _on_shot_fired(fighter: Fighter, _projectile: Projectile) -> void:
	fighter.pose_throw()
