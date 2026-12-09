extends Node
## Arena sound effects, all synthesized at startup (no audio files).
##
## Everyone: a whoosh when a weapon is thrown, a punchy thump for body hits (each hit,
## headshot and landing has a low sub-thump and a little saturation for weight), a hollow
## "bonk" for headshots, a dull thud for the ground (and bodies landing), a boom-and-crash
## knockout sting and a full victory fanfare (VictoryMusic) when a match ends, and a
## slide whistle for falling off a cliff.
##
## Each weapon has its own voice:
##   Scientist (clone)        rocket burst for the dash, a springy "boing" when it hits
##   Electric Master (orb)    crackling zap for the split and for every bolt that lands
##   Beanie Expert (flake)    frosty shimmer on the throw, an icy chime when armed, and a
##                            glassy ice-shatter on every impact and shockwave
##   Beanie Master (beanie)   a short falling whistle for the drop, a soft woolly thump
##   Hat Expert (duck)        a hen mallard's "quack-quack-quack" for the Hat Trick, a quack on every hit, a rubber squeak
##                            off the ground
##   Top Dog (bone)           a bark for Bone Rain, a hollow wooden clack on every hit
##   Tech Visitor             a "ding-ding" phone notification as he winds up (PHONE)
## Getting hit sounds like the weapon that hit you (hit_cue_for), over a softer thump.
##
## Wind: a looping gust that gets louder and higher as the wind gets stronger, silent in
## calm air, with a slow swell so it never sounds like a steady hiss.
##
## Feel: each map has its own quiet ambience (a breeze and songbirds on Sunny Peaks,
## with chirps as flocks fly over, see BirdSong; a dry breeze in the
## desert, a snowy hush, crickets at night, rumbling and crackling lava). Throws sound
## stronger the harder they are thrown, hits louder the more they hurt, a chime says when
## it's your turn, the slow-motion finisher swooshes in and slows every sound down, and
## the victory card pops in with a sparkle.

enum Cue {
	THROW, SPECIAL, HIT, HEAD, GROUND, WIN, FALL, QUACK,
	ICE_CHIME, ICE_SHATTER, ZAP, DASH, BOING, DROP, SOFT_THUMP, SQUEAK,
	TURN, SLOW, SPARKLE, BARK, CLACK, QUACK_CALL, PHONE,
}
const RATE := 22050
## Seconds per cue, in Cue order.
const DURATIONS := [0.2, 0.27, 0.2, 0.24, 0.22, 0.9, 0.8, 0.26, 0.55, 0.5, 0.28, 0.32, 0.36, 0.42, 0.2, 0.16, 0.32, 0.7, 0.6, 0.34, 0.16, 0.68, 0.42]
## Loudness per cue (dB), in Cue order.
const VOLUMES := [-12.0, -10.0, -9.0, -8.0, -10.0, -8.0, -9.0, -6.0, -9.0, -7.0, -10.0, -9.0, -8.0, -11.0, -8.0, -9.0, -12.0, -9.0, -9.0, -6.0, -7.0, -5.0, -9.0]
## The map's ambience loop: its length (s) and loudness (dB).
const AMBIENCE_LOOP := 4.0
const AMBIENCE_DB := -21.0
## Sounds play this much slower at the slowest moment of the slow-motion finisher.
const SLOW_SOUND := 0.6
## Icy bell partials (Hz): inharmonic, so they ring like glass rather than a note.
const ICE_PARTIALS := [2093.0, 2794.0, 3520.0, 4699.0, 5588.0]
## The wind loop: length (s), and its loudness at no wind / full wind (dB).
const WIND_LOOP := 3.0
const WIND_QUIET_DB := -60.0
const WIND_FULL_DB := -11.0

@export var turn_manager: TurnManager
var voices: Array[AudioStreamPlayer] = []
var wind_voice: AudioStreamPlayer
## 0 (calm) to 1 (full wind) for the wind loop.
var wind_amount := 0.0
var _wind_shown := 0.0
var _time := 0.0
var ambience: AudioStreamPlayer
var _ambience_theme := -1
var _was_slow := false
var victory_music: VictoryMusic
var bird_song: BirdSong


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for cue in Cue.values():
		var voice := AudioStreamPlayer.new()
		voice.stream = synthesize(cue)
		voice.volume_db = VOLUMES[cue]
		voice.max_polyphony = 3
		add_child(voice)
		voices.append(voice)
	wind_voice = AudioStreamPlayer.new()
	wind_voice.stream = synthesize_wind()
	wind_voice.volume_db = WIND_QUIET_DB
	add_child(wind_voice)
	wind_voice.play()
	victory_music = VictoryMusic.new()
	add_child(victory_music)
	bird_song = BirdSong.new()
	add_child(bird_song)
	ambience = AudioStreamPlayer.new()
	ambience.volume_db = AMBIENCE_DB
	add_child(ambience)
	turn_manager.turn_started.connect(_on_turn_started)
	turn_manager.shot_fired.connect(_on_throw)
	turn_manager.special_activated.connect(_on_special)
	turn_manager.fighter_hit.connect(_on_hit)
	turn_manager.projectile_impacted.connect(_on_impact)
	turn_manager.match_over.connect(_on_match_over)
	turn_manager.fighter_fell.connect(_on_fell)
	turn_manager.match_started.connect(_on_match_started)
	if turn_manager.wind_system != null:
		turn_manager.wind_system.wind_changed.connect(_on_wind_changed)
		_on_wind_changed(turn_manager.wind_system.strength, turn_manager.wind_system.level)


func _exit_tree() -> void:
	AudioServer.playback_speed_scale = 1.0


func _process(delta: float) -> void:
	if wind_voice == null:
		return
	_follow_slow_motion()
	# Real time, so slow motion does not stretch the gusts.
	_time += delta / maxf(Engine.time_scale, 0.01)
	_wind_shown = move_toward(_wind_shown, wind_amount, delta * 0.8)
	if _wind_shown <= 0.01:
		wind_voice.volume_db = WIND_QUIET_DB
		return
	var swell := 2.5 * sin(_time * 0.7) + 1.5 * sin(_time * 1.9 + 1.0)
	wind_voice.volume_db = lerpf(-30.0, WIND_FULL_DB, sqrt(_wind_shown)) + swell
	wind_voice.pitch_scale = 0.8 + 0.45 * _wind_shown


## Slow motion: a swoosh as it starts, and every sound slowed down with the game.
func _follow_slow_motion() -> void:
	var slowness := clampf((1.0 - Engine.time_scale) / 0.8, 0.0, 1.0)
	AudioServer.playback_speed_scale = lerpf(1.0, SLOW_SOUND, slowness)
	var slow := Engine.time_scale < 0.9
	if slow and not _was_slow:
		_play(Cue.SLOW)
	_was_slow = slow


## The map's ambience, started when the match starts (the arena has set its map by then).
func _start_ambience() -> void:
	var theme := int(get_parent().get("map_theme")) if get_parent() != null else 0
	_follow_birds(theme)
	if theme == _ambience_theme and ambience.playing:
		return
	_ambience_theme = theme
	ambience.stream = synthesize_ambience(theme)
	ambience.play()


## Sunny Peaks has songbirds, and chirps when a flock flies across its sky.
func _follow_birds(theme: int) -> void:
	bird_song.set_active(theme == MapTheme.Id.PEAKS)
	var decor := get_parent().get_node_or_null("SkyLayer/SkyDecor") as SkyDecor
	if decor != null and not decor.flock_started.is_connected(bird_song.flock_passing):
		decor.flock_started.connect(bird_song.flock_passing)


func _on_turn_started(fighter: Fighter, _turn: int) -> void:
	if is_instance_valid(fighter) and not fighter.is_ai_controlled and not fighter.is_network_controlled:
		_play(Cue.TURN)


func _on_wind_changed(_strength: float, level: int) -> void:
	var levels := 10
	if turn_manager.wind_system != null:
		levels = maxi(turn_manager.wind_system.levels, 1)
	wind_amount = clampf(absf(float(level)) / float(levels), 0.0, 1.0)


func _play(cue: Cue, volume_offset: float = 0.0) -> void:
	if cue >= voices.size():
		return
	voices[cue].volume_db = VOLUMES[cue] + volume_offset
	voices[cue].play()


static func _weapon_type(shot: Projectile) -> int:
	return shot.weapon.special_type if is_instance_valid(shot) and shot.weapon != null else -1


func _on_throw(_fighter: Fighter, shot: Projectile) -> void:
	# Harder throws whoosh louder and higher.
	var speed := shot.velocity.length() if is_instance_valid(shot) else 900.0
	var strength := clampf((speed - 500.0) / 1100.0, 0.0, 1.0)
	voices[Cue.THROW].pitch_scale = lerpf(0.85, 1.25, strength)
	_play(Cue.THROW, lerpf(-5.0, 2.0, strength))
	if _weapon_type(shot) == WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
		# The snowflake leaves with a frosty shimmer.
		_play(Cue.ICE_CHIME, -9.0)


func _on_special(_fighter: Fighter, _shot: Projectile, type: int) -> void:
	match type:
		WeaponData.SpecialType.HAT_TRICK:
			_play(Cue.QUACK_CALL)
		WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
			_play(Cue.ICE_CHIME)
		WeaponData.SpecialType.TRIPLE_SPLIT:
			_play(Cue.ZAP)
		WeaponData.SpecialType.DASH_BOOST:
			_play(Cue.DASH)
		WeaponData.SpecialType.VERTICAL_DROP:
			_play(Cue.DROP)
		WeaponData.SpecialType.BONE_RAIN:
			_play(Cue.BARK)
		_:
			_play(Cue.SPECIAL)


## What a weapon sounds like when it hits someone (-1: no sound of its own).
static func hit_cue_for(special_type: int) -> int:
	match special_type:
		WeaponData.SpecialType.DASH_BOOST:
			return Cue.BOING
		WeaponData.SpecialType.TRIPLE_SPLIT:
			return Cue.ZAP
		WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
			return Cue.ICE_SHATTER
		WeaponData.SpecialType.VERTICAL_DROP:
			return Cue.SOFT_THUMP
		WeaponData.SpecialType.HAT_TRICK:
			return Cue.QUACK
		WeaponData.SpecialType.BONE_RAIN:
			return Cue.CLACK
	return -1


## Getting hit sounds like what hit you: the attacker's weapon leads (ice shattering,
## a quack, a zap...), with a softer body thump (or headshot bonk) underneath. Every kind
## of hit counts: direct hits, split bolts and shockwave splash.
func _on_hit(_target: Fighter, attacker: Fighter, damage: float, zone: String) -> void:
	if damage <= 0.0 or zone == DamageCalculator.ZONE_FALL:
		return
	var head := zone == DamageCalculator.ZONE_HEAD
	var weapon := attacker.get_weapon() if is_instance_valid(attacker) else null
	var cue := hit_cue_for(weapon.special_type) if weapon != null else -1
	# Bigger hits are louder and deeper; splash and chip damage quieter.
	var weight := clampf(damage / 50.0, 0.0, 1.0)
	var loud := lerpf(-5.0, 3.0, weight)
	voices[Cue.HIT].pitch_scale = lerpf(1.1, 0.85, weight)
	if cue < 0:
		_play(Cue.HEAD if head else Cue.HIT, loud)
		return
	_play(cue, (3.0 if head else 1.5) + loud * 0.6)
	_play(Cue.HEAD if head else Cue.HIT, -7.0 + loud)


## The weapon's own sound where it lands on the ground (fighter hits are voiced in
## _on_hit, by the attacker's weapon).
func _on_impact(shot: Projectile, hit: ProjectileHit) -> void:
	if hit == null or hit.is_fighter_hit():
		return
	match _weapon_type(shot):
		WeaponData.SpecialType.SHOCKWAVE_BOUNCE:
			# Louder when the armed flake bursts into its shockwave.
			var burst := shot.special != null and shot.special.activated
			_play(Cue.ICE_SHATTER, 0.0 if burst else -3.0)
			return
		WeaponData.SpecialType.HAT_TRICK:
			_play(Cue.SQUEAK)
			_play(Cue.GROUND, -6.0)
			return
		WeaponData.SpecialType.TRIPLE_SPLIT:
			_play(Cue.ZAP, -5.0)
		WeaponData.SpecialType.BONE_RAIN:
			_play(Cue.CLACK, -4.0)
	_play(Cue.GROUND)


func _on_match_over(_winner: Fighter) -> void:
	_play(Cue.WIN)
	# The victory card pops in a moment later (real time, not slowed).
	get_tree().create_timer(VictoryOverlay.CARD_AT, true, false, true).timeout.connect(func() -> void:
		if is_inside_tree():
			_play(Cue.SPARKLE)
			victory_music.play())


func _on_fell(_fighter: Fighter) -> void:
	_play(Cue.FALL)


func _on_match_started(roster: Array) -> void:
	if victory_music != null and victory_music.player != null:
		victory_music.player.stop()
	if ambience != null:
		_start_ambience()
	for fighter: Fighter in roster:
		if not fighter.landed.is_connected(_on_landed):
			fighter.landed.connect(_on_landed)


## A body hitting the ground: louder the harder they came down.
func _on_landed(_fighter: Fighter, speed: float) -> void:
	_play(Cue.GROUND, lerpf(-8.0, 4.0, clampf(speed / 900.0, 0.0, 1.0)))


## One cue as 16-bit mono PCM.
static func synthesize(cue: Cue) -> AudioStreamWAV:
	var duration: float = DURATIONS[cue]
	var count := roundi(duration * RATE)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 37 + cue
	var filtered := 0.0
	var filtered_2 := 0.0
	var phase := 0.0
	var phase_2 := 0.0
	var hold := 0.0
	var quack := PackedFloat32Array()
	if cue == Cue.QUACK:
		quack = quack_samples(count)
	elif cue == Cue.QUACK_CALL:
		quack = quack_call_samples(count)
	for i in count:
		var t := float(i) / float(count - 1)
		var local := t * duration
		var sample_value := 0.0
		match cue:
			Cue.THROW:
				# Band-passed noise sweeping up and away, with a faint airy tone.
				var white := noise.randf_range(-1, 1)
				filtered = lerpf(filtered, white, lerpf(0.12, 0.7, t))
				filtered_2 = lerpf(filtered_2, filtered, 0.5)
				phase += TAU * lerpf(220.0, 520.0, t) / RATE
				sample_value = (1.3 * (filtered - filtered_2) + 0.08 * sin(phase)) * sin(PI * pow(t, 0.7))
			Cue.SPECIAL:
				phase += TAU * lerpf(340.0, 1120.0, t) / RATE
				sample_value = (0.62 * sin(phase) + 0.18 * sin(phase * 1.5)) * sin(PI * t) * (1.0 - t)
			Cue.HIT:
				# A punchy body hit: a click, a pitch-dropping thump and a little cloth noise.
				phase += TAU * lerpf(160.0, 48.0, sqrt(t)) / RATE
				filtered = lerpf(filtered, noise.randf_range(-1, 1), 0.12)
				filtered_2 = lerpf(filtered_2, filtered, 0.2)
				var click := filtered * exp(-local * 260.0)
				phase_2 += TAU * lerpf(90.0, 38.0, sqrt(t)) / RATE
				var sub := 0.8 * sin(phase_2) * exp(-local * 14.0)
				sample_value = 0.95 * tanh(1.7 * ((0.9 * sin(phase) * pow(1.0 - t, 2.6) + 1.2 * filtered_2 * exp(-local * 30.0) + 0.8 * click + sub) * minf(1.0, t * 90.0)))
			Cue.HEAD:
				# A hollow "bonk": a quick downward pitch bend with a bright overtone.
				phase += TAU * lerpf(680.0, 300.0, sqrt(t)) / RATE
				phase_2 += TAU * lerpf(130.0, 50.0, sqrt(t)) / RATE
				var thud := 0.6 * sin(phase_2) * exp(-local * 18.0)
				sample_value = tanh(1.5 * ((0.7 * sin(phase) + 0.28 * sin(phase * 2.7) + 0.1 * sin(phase * 4.1)) * pow(1.0 - t, 2.2) + thud) * minf(1.0, t * 80.0))
			Cue.GROUND:
				# Low, muffled noise: heavy filtering and a fast decay.
				filtered = lerpf(filtered, noise.randf_range(-1, 1), 0.08)
				phase += TAU * 70.0 / RATE
				phase_2 += TAU * lerpf(85.0, 40.0, t) / RATE
				sample_value = tanh(1.4 * (2.4 * filtered + 0.35 * sin(phase) + 0.6 * sin(phase_2) * exp(-local * 16.0)) * pow(1.0 - t, 2.5) * minf(1.0, t * 60.0))
			Cue.FALL:
				# A cartoon slide whistle, dropping in pitch with a little wobble.
				phase += TAU * (lerpf(1300.0, 260.0, pow(t, 0.8)) + 18.0 * sin(TAU * 7.0 * t * duration)) / RATE
				sample_value = 0.5 * sin(phase) * minf(1.0, t * 30.0) * (1.0 - smoothstep(0.75, 1.0, t))
			Cue.WIN:
				# The knockout sting: a deep boom with a crash (the fanfare follows with the
				# victory card, see VictoryMusic).
				phase += TAU * lerpf(120.0, 36.0, minf(t * 2.5, 1.0)) / RATE
				var white := noise.randf_range(-1, 1)
				filtered = lerpf(filtered, white, 0.3)
				var crash := 0.5 * (white - filtered) * exp(-local * 3.5)
				sample_value = tanh(1.6 * (1.1 * sin(phase) * exp(-local * 3.2) + crash + 0.4 * white * exp(-local * 120.0)))
			Cue.QUACK, Cue.QUACK_CALL:
				sample_value = quack[i]
			Cue.ICE_CHIME:
				# Glassy bells: inharmonic partials, each ringing out at its own rate, with
				# a light frosty sparkle on top.
				for k in ICE_PARTIALS.size():
					var partial: float = ICE_PARTIALS[k]
					var detune := 1.0 + 0.004 * sin(TAU * 5.0 * local + k)
					sample_value += 0.16 * sin(TAU * partial * detune * local) * exp(-local * (5.0 + 3.0 * k))
				sample_value += 0.08 * noise.randf_range(-1, 1) * exp(-local * 14.0) * (0.5 + 0.5 * sin(TAU * 60.0 * local))
				sample_value *= minf(1.0, local * 400.0)
			Cue.ICE_SHATTER:
				# Ice breaking: a sharp crack, crunchy bursts of bright noise, and shards
				# tinkling down.
				var white := noise.randf_range(-1, 1)
				filtered = lerpf(filtered, white, 0.9)
				filtered_2 = lerpf(filtered_2, filtered, 0.25)
				var bright := filtered - filtered_2
				var crunch := 0.0
				for burst in [0.0, 0.035, 0.07, 0.12, 0.18]:
					var since: float = local - burst
					if since >= 0.0:
						crunch += exp(-since * 70.0)
				sample_value = 0.9 * bright * minf(crunch, 1.4) * 0.7
				for k in ICE_PARTIALS.size():
					var partial: float = ICE_PARTIALS[k] * 1.12
					var start_at := 0.05 + 0.04 * k
					if local > start_at:
						sample_value += 0.1 * sin(TAU * partial * (local - start_at)) * exp(-(local - start_at) * 18.0)
			Cue.ZAP:
				# An electric crackle: a buzzing square wave stuttered by random sparks.
				phase += TAU * lerpf(140.0, 90.0, t) / RATE
				var square := 1.0 if sin(phase) > 0.0 else -1.0
				if noise.randf() < 0.004:
					hold = 1.0
				hold = maxf(0.0, hold - 1.0 / (RATE * 0.012))
				var spark := noise.randf_range(-1, 1) * hold
				sample_value = (0.35 * square * (0.6 + 0.4 * sin(TAU * 31.0 * local)) + 0.7 * spark) * pow(1.0 - t, 1.5) * minf(1.0, t * 120.0)
			Cue.DASH:
				# A rocket burst: a rising roar of noise with a climbing tone.
				filtered = lerpf(filtered, noise.randf_range(-1, 1), lerpf(0.1, 0.5, t))
				phase += TAU * lerpf(180.0, 900.0, t * t) / RATE
				sample_value = (1.1 * filtered + 0.25 * sin(phase)) * minf(1.0, t * 12.0) * pow(1.0 - t, 1.2)
			Cue.BOING:
				# A spring: a tone that bends up and wobbles back down.
				var bend := 1.0 + 0.6 * sin(TAU * 9.0 * local) * exp(-local * 6.0)
				phase += TAU * 220.0 * bend / RATE
				sample_value = 0.6 * sin(phase) * pow(1.0 - t, 1.6) * minf(1.0, t * 60.0)
			Cue.DROP:
				# A short falling whistle for the beanie plunging down.
				phase += TAU * lerpf(1600.0, 500.0, t) / RATE
				sample_value = 0.38 * sin(phase) * minf(1.0, t * 25.0) * (1.0 - smoothstep(0.7, 1.0, t))
			Cue.SOFT_THUMP:
				# Wool landing on a head: a soft, low, padded thump.
				filtered = lerpf(filtered, noise.randf_range(-1, 1), 0.05)
				phase += TAU * lerpf(120.0, 60.0, t) / RATE
				sample_value = (0.7 * sin(phase) + 1.6 * filtered) * pow(1.0 - t, 3.0) * minf(1.0, t * 40.0)
			Cue.TURN:
				# "Your turn": two bright bell notes going up.
				var note := 880.0 if local < 0.1 else 1318.5
				var since := local if local < 0.1 else local - 0.1
				phase += TAU * note / RATE
				sample_value = 0.4 * (sin(phase) + 0.25 * sin(phase * 2.0)) * exp(-since * 14.0) * minf(1.0, since * 500.0)
			Cue.SLOW:
				# Time slowing: a deep swoosh dropping in pitch, with a low hum.
				filtered = lerpf(filtered, noise.randf_range(-1, 1), lerpf(0.3, 0.04, t))
				phase += TAU * lerpf(220.0, 55.0, sqrt(t)) / RATE
				sample_value = (1.0 * filtered + 0.35 * sin(phase)) * sin(PI * minf(t * 1.4, 1.0)) * (1.0 - t)
			Cue.SPARKLE:
				# A pop and a shower of tiny bells for the victory card.
				var pop := noise.randf_range(-1, 1) * exp(-local * 90.0) * 0.6
				var bells := 0.0
				for k in 6:
					var start_at := 0.04 + 0.07 * k
					if local > start_at:
						var f := 1568.0 * pow(1.12, k)
						bells += 0.12 * sin(TAU * f * (local - start_at)) * exp(-(local - start_at) * 12.0)
				sample_value = pop + bells
			Cue.BARK:
				# A dog's "woof!": a buzzy voice that jumps up and falls, through a nasal
				# formant, with a breathy edge. Two quick barks.
				var bark_at := 0.0 if local < 0.17 else 0.17
				var since := local - bark_at
				var shape := minf(1.0, since * 90.0) * exp(-since * 14.0)
				var pitch := (260.0 if bark_at == 0.0 else 300.0) * (1.0 + 0.6 * exp(-since * 35.0))
				phase += TAU * pitch / RATE
				var buzz := 2.0 * (phase / TAU - floorf(phase / TAU + 0.5))
				filtered = lerpf(filtered, buzz, 0.32)
				filtered_2 = lerpf(filtered_2, filtered, 0.5)
				var breath := noise.randf_range(-1, 1) * 0.25 * exp(-since * 30.0)
				sample_value = tanh(2.2 * (filtered - 0.6 * filtered_2 + breath) * shape)
			Cue.CLACK:
				# A hollow wooden "tok": two knocking resonances and a click.
				phase += TAU * 820.0 / RATE
				phase_2 += TAU * 1340.0 / RATE
				var knock := 0.7 * sin(phase) * exp(-local * 38.0) + 0.4 * sin(phase_2) * exp(-local * 55.0)
				sample_value = knock + 0.5 * noise.randf_range(-1, 1) * exp(-local * 400.0)
			Cue.PHONE:
				# The Tech Visitor's phone: a bright two-note notification ("ding-ding").
				var second := local >= 0.13
				var since := local - (0.13 if second else 0.0)
				var note := 1568.0 if second else 1175.0
				var chime := sin(TAU * note * since) + 0.35 * sin(TAU * note * 2.0 * since) + 0.12 * sin(TAU * note * 3.0 * since)
				sample_value = 0.5 * chime * minf(1.0, since * 300.0) * exp(-since * 9.0)
			Cue.SQUEAK:
				# A rubber squeak: a quick bright tone bending up.
				phase += TAU * lerpf(900.0, 1500.0, sqrt(t)) / RATE
				sample_value = 0.5 * (sin(phase) + 0.3 * sin(phase * 2.0)) * sin(PI * t)
		pcm.encode_s16(i * 2, roundi(clampf(sample_value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream


## A hen (female) mallard's quack, `count` samples long: the classic loud, harsh
## "QUACK!". Her voice is a rattly buzz: pulses come in uneven pairs (one strong, one
## weak, which gives the rasp), each a little early or late, with breath in it. A nasal
## throat shapes it: strong resonances near 1.1 and 1.9 kHz and a bright one near 3 kHz.
## The first opens from low to high at the start (the "kw"), the pitch jumps up, holds
## and sags, and the end snaps shut on a breathy "ck". `pitch` scales the voice.
static func quack_samples(count: int, pitch: float = 1.0, seed_value: int = 1931) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var duration := float(count) / RATE
	# Formants: centre start / peak / end (Hz), bandwidth (Hz), loudness.
	var formants := [
		[600.0, 1150.0, 950.0, 200.0, 1.0],
		[1350.0, 1900.0, 1700.0, 260.0, 1.25],
		[2700.0, 3100.0, 2900.0, 420.0, 0.75],
	]
	var state := []
	for f in formants:
		state.append([0.0, 0.0, 0.0, 0.0])
	var phase := 0.0
	var period_jitter := 1.0
	var pulse_gain := 1.0
	var strong := true
	var breath := 0.0
	var peak := 0.0
	for i in count:
		var local := float(i) / RATE
		var t := local / duration
		# Pitch: jumps up fast, holds, then sags towards the end.
		var f0 := pitch * (250.0 + 90.0 * smoothstep(0.0, 0.12, t) - 110.0 * smoothstep(0.35, 1.0, t))
		phase += f0 * period_jitter / RATE
		if phase >= 1.0:
			# A new pulse: alternately strong and weak (the rattle), each a little uneven.
			phase -= 1.0
			strong = not strong
			period_jitter = 1.0 + rng.randf_range(-0.09, 0.09)
			pulse_gain = (1.0 if strong else 0.55) * (1.0 + rng.randf_range(-0.25, 0.25))
		# A sharp, buzzy pulse (rich in harmonics) plus breath, breathier at the end.
		var pulse := pow(maxf(0.0, sin(TAU * phase)), 10.0) * pulse_gain - 0.18
		breath = lerpf(breath, rng.randf_range(-1.0, 1.0), 0.7)
		var source := pulse + breath * lerpf(0.18, 0.7, smoothstep(0.75, 1.0, t))
		# The throat: three resonant band-pass filters, the first opening "kw" -> "a".
		var opened := smoothstep(0.0, 0.15, t)
		var value := 0.0
		for k in formants.size():
			var f: Array = formants[k]
			var centre: float = lerpf(f[0], f[1], opened) if t < 0.5 else lerpf(f[1], f[2], (t - 0.5) * 2.0)
			var w0 := TAU * centre / RATE
			var alpha := sin(w0) * sinh(log(2.0) / 2.0 * (f[3] / centre) * w0 / sin(w0))
			var a0 := 1.0 + alpha
			var b0 := alpha / a0
			var a1 := -2.0 * cos(w0) / a0
			var a2 := (1.0 - alpha) / a0
			var st: Array = state[k]
			var y: float = b0 * source - b0 * st[1] - a1 * st[2] - a2 * st[3]
			st[1] = st[0]
			st[0] = source
			st[3] = st[2]
			st[2] = y
			value += y * f[4]
		# Loudness: a sudden start, a held middle, a quick "ck" cut-off.
		var env := minf(1.0, local / 0.008) * (1.0 - smoothstep(0.7, 1.0, t))
		value = tanh(4.0 * value * env)
		out[i] = value
		peak = maxf(peak, absf(value))
	if peak > 0.0:
		for i in count:
			out[i] *= 0.85 / peak
	return out


## The hen's call for the Hat Trick: "QUACK-quack-quack", each quack shorter, softer and
## a little lower than the last, `count` samples long in all.
static func quack_call_samples(count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	# Start (s), length (s), loudness, pitch.
	var quacks := [[0.0, 0.22, 1.0, 1.04], [0.28, 0.17, 0.72, 0.97], [0.5, 0.15, 0.5, 0.92]]
	for q in quacks:
		var from := roundi(float(q[0]) * RATE)
		var one := quack_samples(roundi(float(q[1]) * RATE), q[3], 1931 + from)
		for i in one.size():
			if from + i < count:
				out[from + i] += one[i] * float(q[2])
	return out


## The wind: WIND_LOOP seconds of soft rushing noise that loops without a seam (the end is
## cross-faded into the start), with gusty swells inside it.
static func synthesize_wind() -> AudioStreamWAV:
	var count := roundi(WIND_LOOP * RATE)
	var fade := roundi(0.4 * RATE)
	var noise := RandomNumberGenerator.new()
	noise.seed = 91
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	# Three gentle low-pass stages (a soft rush, no hiss) minus a slower one (no rumble).
	var stage_1 := 0.0
	var stage_2 := 0.0
	var stage_3 := 0.0
	var rumble := 0.0
	for i in raw.size():
		var local := float(i) / RATE
		stage_1 = lerpf(stage_1, noise.randf_range(-1, 1), 0.14)
		stage_2 = lerpf(stage_2, stage_1, 0.14)
		stage_3 = lerpf(stage_3, stage_2, 0.14)
		rumble = lerpf(rumble, stage_3, 0.012)
		var gust := 0.6 + 0.4 * sin(TAU * local / WIND_LOOP * 2.0) * sin(TAU * local / WIND_LOOP * 3.0)
		raw[i] = (stage_3 - rumble) * 4.5 * gust
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var value := raw[i]
		if i < fade:
			var mix := float(i) / float(fade)
			value = raw[i] * mix + raw[count + i] * (1.0 - mix)
		pcm.encode_s16(i * 2, roundi(clampf(value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	return stream


## A map's ambience: AMBIENCE_LOOP seconds that loop without a seam (MapTheme.Id order:
## birds, desert breeze, snowy hush, crickets, lava rumble and crackle).
static func synthesize_ambience(theme: int) -> AudioStreamWAV:
	var count := roundi(AMBIENCE_LOOP * RATE)
	var fade := roundi(0.5 * RATE)
	var noise := RandomNumberGenerator.new()
	noise.seed = 700 + theme
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	var low := 0.0
	var band := 0.0
	var chirp_at := 0.3
	for i in raw.size():
		var local := float(i) / RATE
		var white := noise.randf_range(-1, 1)
		low = lerpf(low, white, 0.04)
		band = lerpf(band, low, 0.3)
		var value := 0.0
		match theme:
			MapTheme.Id.DESERT:
				value = 2.6 * (low - band * 0.4) * (0.7 + 0.3 * sin(TAU * local / AMBIENCE_LOOP * 2.0))
			MapTheme.Id.SNOW:
				value = 1.4 * low * (0.8 + 0.2 * sin(TAU * local / AMBIENCE_LOOP))
				value += 0.15 * lerpf(band, white, 0.5) * 0.3
			MapTheme.Id.NIGHT:
				# Crickets: bursts of a high trill, a few times a second.
				var cycle := fmod(local, 0.42)
				var trill := 0.5 + 0.5 * sin(TAU * 32.0 * local)
				if cycle < 0.16:
					value = 0.22 * sin(TAU * 4400.0 * local) * trill * sin(PI * cycle / 0.16)
				value += 0.6 * low
			MapTheme.Id.VOLCANO:
				# A deep rumble with random crackles.
				value = 1.7 * low * (0.75 + 0.25 * sin(TAU * local / AMBIENCE_LOOP * 3.0))
				if noise.randf() < 0.0009:
					chirp_at = local
				var since := local - chirp_at
				if since >= 0.0 and since < 0.03:
					value += 0.32 * white * exp(-since * 160.0)
			_:
				# Sunny Peaks: a soft breeze through the grass and trees (the birds are
				# BirdSong, so they don't repeat with the loop).
				value = 0.9 * low * (0.8 + 0.2 * sin(TAU * local / AMBIENCE_LOOP * 2.0))
				value += 0.05 * (white - band) * (0.5 + 0.5 * sin(TAU * local / AMBIENCE_LOOP * 3.0))
		raw[i] = value
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var value := raw[i]
		if i < fade:
			var mix := float(i) / float(fade)
			value = raw[i] * mix + raw[count + i] * (1.0 - mix)
		pcm.encode_s16(i * 2, roundi(clampf(value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = count
	return stream

