class_name UiSfx
extends Node
## Menu sounds, synthesized at start like ArenaSfx, with a low thump under each for
## punch: a soft tick when the pointer moves
## onto a fighter, a pop for a pick, a two-note blip for switching players, a
## whoosh-and-boom for FIGHT!, and a crashed game's stuck-audio stutter for the Brain
## Freeze (clicking the title five times).

enum Cue { HOVER, PICK, SWITCH, FIGHT, FREEZE, STEP }

const RATE := 22050
const DURATIONS := [0.05, 0.2, 0.14, 1.1, 0.75, 0.6]
const VOLUMES := [-22.0, -7.0, -12.0, -3.0, -10.0, -9.0]

var voices: Array[AudioStreamPlayer] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for cue in Cue.values():
		var voice := AudioStreamPlayer.new()
		voice.stream = synthesize(cue)
		voice.volume_db = VOLUMES[cue]
		voice.max_polyphony = 2
		add_child(voice)
		voices.append(voice)


## The frame a UiSfx cue last played (GameAudio skips its button click then, so a
## screen's own sound is not doubled).
static var last_frame := -1


func play(cue: Cue) -> void:
	last_frame = Engine.get_process_frames()
	if cue < voices.size():
		voices[cue].play()


## One cue as 16-bit mono PCM.
static func synthesize(cue: Cue) -> AudioStreamWAV:
	var duration: float = DURATIONS[cue]
	var count := roundi(duration * RATE)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 11
	var filtered := 0.0
	var phase := 0.0
	var low_phase := 0.0
	for i in count:
		var t := float(i) / float(count - 1)
		var local := t * duration
		var sample_value := 0.0
		match cue:
			Cue.HOVER:
				phase += TAU * 1900.0 / RATE
				sample_value = 0.6 * sin(phase) * pow(1.0 - t, 3.0)
			Cue.PICK:
				# A rising "bloop" with a bright overtone.
				phase += TAU * lerpf(420.0, 1180.0, sqrt(t)) / RATE
				low_phase += TAU * lerpf(160.0, 55.0, sqrt(t)) / RATE
				var thump := 0.7 * sin(low_phase) * exp(-local * 22.0)
				sample_value = tanh(1.5 * ((0.65 * sin(phase) + 0.2 * sin(phase * 2.0)) * pow(1.0 - t, 1.6) * minf(1.0, t * 60.0) + thump))
			Cue.SWITCH:
				var note := 660.0 if local < 0.06 else 880.0
				phase += TAU * note / RATE
				var since := local if local < 0.06 else local - 0.06
				low_phase += TAU * 110.0 / RATE
				sample_value = 0.45 * (sin(phase) + 0.25 * sin(phase * 3.0)) * exp(-since * 38.0) * minf(1.0, since * 400.0) + 0.3 * sin(low_phase) * exp(-local * 40.0)
			Cue.STEP:
				# A tutorial step done: a bright rising arpeggio (C, E, G, high C) with a
				# little bell shimmer on each note.
				var notes := [523.25, 659.25, 783.99, 1046.5]
				var slot := mini(int(local / 0.09), notes.size() - 1)
				var since := local - slot * 0.09
				var note: float = notes[slot]
				var bell := sin(TAU * note * since) + 0.35 * sin(TAU * note * 2.0 * since) + 0.15 * sin(TAU * note * 3.01 * since)
				var hold := 5.0 if slot == notes.size() - 1 else 14.0
				sample_value = 0.42 * bell * exp(-since * hold) * minf(1.0, since * 300.0)
			Cue.FREEZE:
				# A crashed game's stuck audio: the same 60 ms scrap of buzz repeating,
				# fading, then cut dead.
				var scrap := fmod(local, 0.06)
				phase = TAU * 233.0 * scrap
				var buzz := signf(sin(phase)) * 0.35 + 0.25 * sin(phase * 3.01) + 0.15 * noise.randf_range(-1, 1)
				sample_value = buzz * (1.0 - t) * minf(1.0, scrap * 400.0) * minf(1.0, (0.06 - scrap) * 400.0) if t < 0.92 else 0.0
			Cue.FIGHT:
				# A rising noise whoosh into a big distorted boom, a power-chord stab and a
				# crash ringing out.
				var white := noise.randf_range(-1, 1)
				filtered = lerpf(filtered, white, lerpf(0.05, 0.6, minf(t * 3.5, 1.0)))
				var whoosh := 1.4 * filtered * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.2, 0.27, t))
				var hit := maxf(0.0, local - 0.28)
				var hit_on := 1.0 if local >= 0.28 else 0.0
				low_phase += TAU * lerpf(150.0, 38.0, minf(hit * 3.0, 1.0)) / RATE
				phase += TAU * 220.0 / RATE
				var boom := 1.3 * sin(low_phase) * exp(-hit * 3.5) * hit_on
				var saw_1 := 2.0 * fposmod(phase / TAU, 1.0) - 1.0
				var saw_2 := 2.0 * fposmod(phase * 1.498 / TAU, 1.0) - 1.0
				var stab := 0.3 * (saw_1 + saw_2 + 0.5 * sin(phase * 2.0)) * exp(-hit * 4.0) * hit_on
				var crash := 0.35 * (white - filtered) * exp(-hit * 3.0) * hit_on
				sample_value = tanh(1.6 * (whoosh + boom + stab + crash)) * 0.95
		pcm.encode_s16(i * 2, roundi(clampf(sample_value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream
