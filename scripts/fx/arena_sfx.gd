extends Node
## Arena sound effects, synthesized at startup (no audio files): a whoosh when a weapon
## is thrown, a zap for specials, a thump for body hits, a higher "bonk" for headshots,
## a dull thud when a throw lands on the ground or a knocked-back fighter hits the dirt, a
## short fanfare when a match ends, a falling whistle when someone is knocked off a cliff,
## and a quack for Hat Expert's Hat Trick.

enum Cue { THROW, SPECIAL, HIT, HEAD, GROUND, WIN, FALL, QUACK }
const RATE := 22050
## Seconds per cue, in Cue order.
const DURATIONS := [0.18, 0.27, 0.16, 0.22, 0.2, 0.9, 0.8, 0.24]
## Fanfare notes (Hz) and when each starts (fraction of the cue).
const WIN_NOTES := [523.25, 659.25, 783.99, 1046.5]
const WIN_STARTS := [0.0, 0.14, 0.28, 0.42]

@export var turn_manager: TurnManager
var voices: Array[AudioStreamPlayer] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for cue in Cue.values():
		var voice := AudioStreamPlayer.new()
		voice.stream = synthesize(cue)
		voice.volume_db = -10.0
		voice.max_polyphony = 3
		add_child(voice)
		voices.append(voice)
	turn_manager.shot_fired.connect(_on_throw)
	turn_manager.special_activated.connect(_on_special)
	turn_manager.fighter_hit.connect(_on_hit)
	turn_manager.projectile_impacted.connect(_on_impact)
	turn_manager.match_over.connect(_on_match_over)
	turn_manager.fighter_fell.connect(_on_fell)
	turn_manager.match_started.connect(_on_match_started)


func _on_throw(_fighter: Fighter, _shot: Projectile) -> void:
	voices[Cue.THROW].play()


func _on_special(_fighter: Fighter, _shot: Projectile, type: int) -> void:
	voices[Cue.QUACK if type == WeaponData.SpecialType.HAT_TRICK else Cue.SPECIAL].play()


func _on_hit(_target: Fighter, _attacker: Fighter, damage: float, zone: String) -> void:
	if damage > 0.0:
		voices[Cue.HEAD if zone == DamageCalculator.ZONE_HEAD else Cue.HIT].play()


func _on_impact(_shot: Projectile, hit: ProjectileHit) -> void:
	if hit != null and hit.is_terrain_hit():
		voices[Cue.GROUND].volume_db = -10.0
		voices[Cue.GROUND].play()


func _on_match_over(_winner: Fighter) -> void:
	voices[Cue.WIN].play()


func _on_fell(_fighter: Fighter) -> void:
	voices[Cue.FALL].play()


func _on_match_started(roster: Array) -> void:
	for fighter: Fighter in roster:
		if not fighter.landed.is_connected(_on_landed):
			fighter.landed.connect(_on_landed)


## A body hitting the ground: louder the harder they came down.
func _on_landed(_fighter: Fighter, speed: float) -> void:
	var voice := voices[Cue.GROUND]
	voice.volume_db = lerpf(-18.0, -6.0, clampf(speed / 900.0, 0.0, 1.0))
	voice.play()


## One cue as 16-bit mono PCM.
static func synthesize(cue: Cue) -> AudioStreamWAV:
	var duration: float = DURATIONS[cue]
	var count := roundi(duration * RATE)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 37
	var filtered := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / float(count - 1)
		var sample_value := 0.0
		match cue:
			Cue.THROW:
				filtered = lerpf(filtered, noise.randf_range(-1, 1), lerpf(0.16, 0.86, t))
				sample_value = filtered * sin(PI * t)
			Cue.SPECIAL:
				phase += TAU * lerpf(340.0, 1120.0, t) / RATE
				sample_value = (0.62 * sin(phase) + 0.18 * sin(phase * 1.5)) * sin(PI * t) * (1.0 - t)
			Cue.HIT:
				phase += TAU * lerpf(135.0, 44.0, t) / RATE
				sample_value = (
					(0.78 * sin(phase) + 0.18 * noise.randf_range(-1, 1))
					* pow(1.0 - t, 3)
					* minf(1.0, t * 45.0)
				)
			Cue.HEAD:
				# A hollow "bonk": a quick downward pitch bend with a bright overtone.
				phase += TAU * lerpf(620.0, 300.0, sqrt(t)) / RATE
				sample_value = (0.7 * sin(phase) + 0.25 * sin(phase * 2.7)) * pow(1.0 - t, 2.2) * minf(1.0, t * 80.0)
			Cue.GROUND:
				# Low, muffled noise: heavy filtering and a fast decay.
				filtered = lerpf(filtered, noise.randf_range(-1, 1), 0.08)
				phase += TAU * 70.0 / RATE
				sample_value = (2.4 * filtered + 0.35 * sin(phase)) * pow(1.0 - t, 2.5) * minf(1.0, t * 60.0)
			Cue.FALL:
				# A cartoon slide whistle, dropping in pitch with a little wobble.
				phase += TAU * (lerpf(1300.0, 260.0, pow(t, 0.8)) + 18.0 * sin(TAU * 7.0 * t * duration)) / RATE
				sample_value = 0.5 * sin(phase) * minf(1.0, t * 30.0) * (1.0 - smoothstep(0.75, 1.0, t))
			Cue.QUACK:
				# A nasal "quack": a buzzy tone sliding down, with a quick wobble.
				var pitch := lerpf(520.0, 330.0, t) * (1.0 + 0.06 * sin(TAU * 30.0 * t * duration))
				phase += TAU * pitch / RATE
				var buzz := 2.0 * (phase / TAU - floorf(phase / TAU + 0.5))
				filtered = lerpf(filtered, buzz, 0.35)
				sample_value = 0.7 * filtered * minf(1.0, t * 25.0) * pow(1.0 - t, 1.5)
			Cue.WIN:
				for n in WIN_NOTES.size():
					var start: float = WIN_STARTS[n]
					if t < start:
						continue
					var local := (t - start) * duration
					var length := 0.5 if n == WIN_NOTES.size() - 1 else 0.16
					if local > length:
						continue
					var envelope := minf(1.0, local * 120.0) * (1.0 - local / length)
					var tone := TAU * float(WIN_NOTES[n]) * local
					sample_value += 0.45 * envelope * (sin(tone) + 0.3 * sin(tone * 3.0))
		pcm.encode_s16(i * 2, roundi(clampf(sample_value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream
