class_name MenuMusic
extends RefCounted
## The menu music: a chill lo-fi hangout loop (jazzy electric-piano chords, a soft bass,
## a lazy swung boom-bap beat, a breathy tune in the second half and vinyl crackle).
##
## It ships as a baked sound file (PATH), so it is ready the moment the game opens: made
## on the fly, it took several seconds on phones, and anyone who picked their fighters
## quickly never heard it on their first visit. To change it, edit the recipe here and
## re-bake: godot --headless -s tools/bake_menu_music.gd

const PATH := "res://resources/audio/menu_loop.wav"
const RATE := 16000
## A chill lo-fi loop: 84 bpm with a lazy swing, 8 bars, one jazzy chord per bar
## (Dm9, G13, Cmaj9, Am9, twice).
const BPM := 84.0
const BARS := 8
## Where the off-beat eighth lands, as a share of the beat (0.5 would be straight).
const SWING := 0.6
## Electric-piano voicings (Hz) and the bass root under each.
const CHORDS := [
	[174.61, 220.0, 261.63, 329.63], [174.61, 246.94, 329.63, 440.0],
	[164.81, 196.0, 246.94, 293.66], [196.0, 246.94, 261.63, 329.63],
]
const BASS := [73.42, 98.0, 65.41, 110.0]
## The tune for the second half, one entry per (swung) eighth: 0 = rest, -1 = hold.
const TUNE := [
	0, 0, 440.0, 523.25, 587.33, -1, -1, 0,
	0, 587.33, -1, 523.25, 440.0, -1, 392.0, -1,
	329.63, 392.0, 440.0, 523.25, -1, -1, -1, 0,
	0, 0, 659.25, 587.33, 523.25, -1, 440.0, -1,
]


## The whole loop as 16-bit mono PCM (a few seconds of work: for baking, not for play).
static func render() -> AudioStreamWAV:
	var total := roundi(BARS * 4 * 60.0 / BPM * RATE)
	var pcm := PackedByteArray()
	pcm.resize(total * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 150
	var noise_low := 0.0
	var warm := 0.0
	var beat := 60.0 / BPM
	var bar := beat * 4.0
	var swung := beat * SWING
	for i in total:
		var t := float(i) / RATE
		var bar_index := int(t / bar)
		var in_bar := fmod(t, bar)
		var beat_index := int(in_bar / beat)
		var in_beat := fmod(in_bar, beat)
		var chord: Array = CHORDS[bar_index % 4]
		var root: float = BASS[bar_index % 4]
		var white := noise.randf_range(-1.0, 1.0)
		noise_low = lerpf(noise_low, white, 0.2)
		var hiss := white - noise_low
		var value := 0.0
		# Electric piano: the chord on the one, pushed again softly on the swung "and" of
		# three. Sine tones with a bell-like overtone on the attack and a slow tremolo.
		var keys_since := in_bar
		var keys_gain := 1.0
		if in_bar >= 2.0 * beat + swung:
			keys_since = in_bar - (2.0 * beat + swung)
			keys_gain = 0.6
		var keys := 0.0
		# (The overtones are only worked out while they can still be heard.)
		var second := 0.22 * exp(-keys_since * 4.0) if keys_since < 1.0 else 0.0
		var bell := 0.1 * exp(-keys_since * 14.0) if keys_since < 0.3 else 0.0
		for note: float in chord:
			var ph := TAU * note * t
			keys += sin(ph)
			if second > 0.0:
				keys += second * sin(ph * 2.0)
			if bell > 0.0:
				keys += bell * sin(ph * 7.0)
		var keys_env := minf(1.0, keys_since / 0.006) * exp(-keys_since * 0.9) * minf(1.0, (bar - in_bar) / 0.03)
		value += 0.065 * keys_gain * keys_env * keys * (0.88 + 0.12 * sin(TAU * 4.0 * t))
		# Bass: a round sine on the one, and the fifth on the swung "and" of three.
		var bass_since := in_bar
		var bass_f := root
		if in_bar >= 2.0 * beat + swung:
			bass_since = in_bar - (2.0 * beat + swung)
			bass_f = root * 1.5
		var bass_env := minf(1.0, bass_since / 0.012) * exp(-bass_since * 1.6) * minf(1.0, (bar - in_bar) / 0.02)
		value += 0.3 * bass_env * (sin(TAU * bass_f * t) + 0.2 * sin(TAU * bass_f * 2.0 * t))
		# Lazy boom-bap drums: a soft kick on the one and the swung "and" of three, a
		# muffled snare on two and four, swung hats.
		var kick_since := in_bar if in_bar < 2.0 * beat + swung else in_bar - (2.0 * beat + swung)
		if kick_since < 0.4:
			value += 0.42 * sin(TAU * (52.0 * kick_since + 2.0 * (1.0 - exp(-kick_since * 22.0)))) * exp(-kick_since * 9.0)
		if beat_index % 2 == 1:
			value += (0.16 * noise_low * 2.5 + 0.08 * sin(TAU * 185.0 * in_beat)) * exp(-in_beat * 16.0)
		var hat_since := in_beat if in_beat < swung else in_beat - swung
		value += (0.035 if in_beat < swung else 0.025) * hiss * exp(-hat_since * 90.0)
		# The tune in the second half: a soft, breathy sine with a slow vibrato.
		if bar_index >= 4:
			var eighth_index := (bar_index - 4) * 8 + beat_index * 2 + (1 if in_beat >= swung else 0)
			var start := eighth_index
			while start > 0 and float(TUNE[start]) < 0.0:
				start -= 1
			var note_f: float = TUNE[start]
			if note_f > 0.0:
				var since := _eighth_start_offset(in_beat, swung) + _eighths_between(start, eighth_index, beat, swung)
				var length := 1
				while start + length < TUNE.size() and float(TUNE[start + length]) < 0.0:
					length += 1
				var left := _eighths_between(start, start + length, beat, swung) - since
				var vibrato := 1.0 + 0.004 * sin(TAU * 5.0 * since) * minf(1.0, since * 2.0)
				var env := minf(1.0, since / 0.03) * exp(-since * 1.2) * clampf(left / 0.06, 0.0, 1.0)
				value += 0.12 * env * (sin(TAU * note_f * vibrato * t) + 0.04 * noise_low)
		# Vinyl: a faint hiss and the odd crackle.
		value += 0.012 * hiss
		if noise.randf() < 0.0005:
			value += noise.randf_range(-0.15, 0.15)
		# Warm it up (a gentle low-pass) and keep it soft.
		warm = lerpf(warm, value, 0.55)
		value = tanh(warm * 1.2) * 0.85
		pcm.encode_s16(i * 2, roundi(clampf(value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = total
	return stream


## Seconds since the current swung eighth began.
static func _eighth_start_offset(in_beat: float, swung: float) -> float:
	return in_beat - swung if in_beat >= swung else in_beat


## Seconds from the start of swung eighth `from` to the start of eighth `to`.
static func _eighths_between(from: int, to: int, beat: float, swung: float) -> float:
	return _eighth_time(to, beat, swung) - _eighth_time(from, beat, swung)


static func _eighth_time(index: int, beat: float, swung: float) -> float:
	return float(index >> 1) * beat + (swung if index % 2 == 1 else 0.0)


## A punchy click: a bright tick over a little low thump.
