class_name UiSfx
extends Node
## Menu sounds, synthesized at start like ArenaSfx: a soft tick when the pointer moves
## onto a fighter, a pop for a pick, a two-note blip for switching players, and a
## whoosh-and-boom for FIGHT!

enum Cue { HOVER, PICK, SWITCH, FIGHT }

const RATE := 22050
const DURATIONS := [0.05, 0.18, 0.14, 0.75]
const VOLUMES := [-24.0, -9.0, -14.0, -5.0]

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
				sample_value = (0.65 * sin(phase) + 0.2 * sin(phase * 2.0)) * pow(1.0 - t, 1.6) * minf(1.0, t * 60.0)
			Cue.SWITCH:
				var note := 660.0 if local < 0.06 else 880.0
				phase += TAU * note / RATE
				var since := local if local < 0.06 else local - 0.06
				sample_value = 0.45 * (sin(phase) + 0.25 * sin(phase * 3.0)) * exp(-since * 38.0) * minf(1.0, since * 400.0)
			Cue.FIGHT:
				# A rising noise whoosh into a low boom with a bright stab on top.
				filtered = lerpf(filtered, noise.randf_range(-1, 1), lerpf(0.05, 0.5, minf(t * 3.0, 1.0)))
				var whoosh := 1.4 * filtered * smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.25, 0.4, t))
				var hit := maxf(0.0, local - 0.28)
				low_phase += TAU * lerpf(110.0, 42.0, minf(hit * 2.0, 1.0)) / RATE
				phase += TAU * 523.25 / RATE
				var boom := 0.9 * sin(low_phase) * exp(-hit * 5.0) if local >= 0.28 else 0.0
				var stab := 0.25 * (sin(phase) + sin(phase * 1.26) + sin(phase * 1.5)) * exp(-hit * 7.0) if local >= 0.28 else 0.0
				sample_value = whoosh + boom + stab
		pcm.encode_s16(i * 2, roundi(clampf(sample_value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream
