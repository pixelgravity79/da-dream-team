class_name VictoryMusic
extends Node
## The victory fanfare, played when the victory card pops in: brass "da-da-da DAAA"
## pickups, a climbing line over C, F and G chords with timpani and a snare roll, then a
## big held C major chord with a crash and a shower of bells.
##
## It is synthesized like the other sounds, but in small slices during the match (a
## couple of milliseconds a frame), and kept for the rest of the session, so making it
## never stalls a frame.

const RATE := 16000
const LENGTH := 4.9
const VOLUME_DB := -5.0
const MAKE_BUDGET_MS := 2
const SLICE := 200

## Brass notes: [start (s), length (s), frequencies (Hz), gain]. The lead line, then the
## chords under it.
const BRASS := [
	[0.00, 0.10, [392.0], 0.3], [0.12, 0.10, [392.0], 0.3], [0.24, 0.10, [392.0], 0.3],
	[0.36, 0.48, [523.25], 0.32], [0.88, 0.16, [659.25], 0.3], [1.06, 0.16, [587.33], 0.3],
	[1.24, 0.16, [659.25], 0.3], [1.42, 0.40, [698.46], 0.32], [1.86, 0.12, [659.25], 0.3],
	[2.00, 0.12, [698.46], 0.3], [2.14, 0.42, [783.99], 0.33], [2.60, 2.1, [1046.5], 0.34],
	[0.36, 0.50, [130.81, 196.0, 261.63, 329.63], 0.09],
	[0.88, 0.52, [130.81, 196.0, 261.63, 329.63], 0.08],
	[1.42, 0.42, [174.61, 220.0, 261.63, 349.23], 0.09],
	[2.14, 0.44, [196.0, 246.94, 293.66, 392.0], 0.09],
	[2.60, 2.1, [65.41, 130.81, 196.0, 261.63, 329.63, 392.0, 523.25], 0.085],
]
## Timpani: [start, pitch (Hz), gain]. A roll builds up into the last chord.
const TIMPANI_ROLL_FROM := 2.14
const TIMPANI_ROLL_TO := 2.56
const TIMPANI := [[0.36, 65.41, 0.8], [1.42, 87.31, 0.7], [2.14, 98.0, 0.6], [2.60, 65.41, 1.0]]
const CRASHES := [[0.36, 0.35, 4.0], [2.60, 0.55, 1.6]]
const BELLS := [1046.5, 1318.51, 1567.98, 2093.0, 2637.02]
const BELLS_AT := 2.72

static var _stream: AudioStreamWAV

var player: AudioStreamPlayer
var _pcm := PackedByteArray()
var _made := 0
var _total := 0
var _lows := PackedFloat64Array()
var _noise := RandomNumberGenerator.new()
var _noise_low := 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	player = AudioStreamPlayer.new()
	player.volume_db = VOLUME_DB
	add_child(player)


func _process(_delta: float) -> void:
	if _stream != null:
		set_process(false)
		return
	var until := Time.get_ticks_usec() + MAKE_BUDGET_MS * 1000
	while _stream == null and Time.get_ticks_usec() < until:
		make_some()


## Plays the fanfare (finishing it first if the match ended very fast).
func play() -> void:
	finish()
	if player != null:
		player.stream = _stream
		player.play()


func finish() -> AudioStreamWAV:
	while _stream == null:
		make_some()
	return _stream


## Makes the next slice; stores the stream once it is all made.
func make_some() -> void:
	if _stream != null:
		return
	if _total == 0:
		_total = roundi(LENGTH * RATE)
		_pcm.resize(_total * 2)
		_lows.resize(BRASS.size())
		_noise.seed = 77
	var end := mini(_made + SLICE, _total)
	for i in range(_made, end):
		var t := float(i) / RATE
		var white := _noise.randf_range(-1.0, 1.0)
		_noise_low = lerpf(_noise_low, white, 0.3)
		var hiss := white - _noise_low
		var value := 0.0
		# Brass: saws through a filter that opens as each note swells ("bwaah").
		for n in BRASS.size():
			var note: Array = BRASS[n]
			var since: float = t - float(note[0])
			var length: float = note[1]
			if since < 0.0 or since > length:
				continue
			var left := length - since
			var vibrato := 1.0
			if length > 0.3:
				vibrato += 0.004 * sin(TAU * 5.5 * since) * clampf((since - 0.15) * 4.0, 0.0, 1.0)
			var saw := 0.0
			var body := 0.0
			for f: float in note[2]:
				saw += 2.0 * fposmod(t * f * vibrato, 1.0) - 1.0
				body += sin(TAU * f * vibrato * t)
			var bright := 0.08 + 0.32 * minf(1.0, since / 0.07) * (0.65 + 0.35 * exp(-since * 4.0))
			_lows[n] = lerpf(_lows[n], saw, bright)
			var envelope := minf(1.0, since / 0.025) * minf(1.0, left / 0.07)
			if length > 1.0:
				envelope *= 1.0 - 0.45 * since / length
			value += float(note[3]) * envelope * (_lows[n] + 0.35 * body)
		# Timpani hits, and a roll that swells into the last chord.
		for hit: Array in TIMPANI:
			var since_hit: float = t - float(hit[0])
			if since_hit >= 0.0 and since_hit < 1.8:
				var f: float = float(hit[1]) * (1.0 + 0.25 * exp(-since_hit * 30.0))
				value += float(hit[2]) * 0.5 * sin(TAU * f * since_hit) * exp(-since_hit * 3.0)
		if t >= TIMPANI_ROLL_FROM and t < TIMPANI_ROLL_TO:
			var in_roll := fmod(t - TIMPANI_ROLL_FROM, 0.05)
			var swell := (t - TIMPANI_ROLL_FROM) / (TIMPANI_ROLL_TO - TIMPANI_ROLL_FROM)
			value += (0.15 + 0.3 * swell) * sin(TAU * 98.0 * in_roll) * exp(-in_roll * 20.0)
			var in_snare := fmod(t - TIMPANI_ROLL_FROM, 0.035)
			value += (0.08 + 0.22 * swell) * hiss * exp(-in_snare * 60.0)
		# Snare ticks on the opening pickups.
		for pickup in 3:
			var since_tick := t - 0.12 * pickup
			if since_tick >= 0.0 and since_tick < 0.1:
				value += 0.22 * hiss * exp(-since_tick * 45.0)
		# Crashes.
		for crash: Array in CRASHES:
			var since_crash: float = t - float(crash[0])
			if since_crash >= 0.0:
				value += float(crash[1]) * hiss * exp(-since_crash * float(crash[2]))
		# Bells sparkling up over the final chord.
		for k in BELLS.size():
			var since_bell := t - (BELLS_AT + 0.09 * k)
			if since_bell >= 0.0:
				var f: float = BELLS[k]
				value += 0.07 * (sin(TAU * f * since_bell) + 0.3 * sin(TAU * f * 2.76 * since_bell)) * exp(-since_bell * 3.0)
		# Fade the tail, then glue it all with a little saturation.
		value *= minf(1.0, (LENGTH - t) / 0.4)
		value = tanh(value * 1.25) * 0.9
		_pcm.encode_s16(i * 2, roundi(clampf(value, -1.0, 1.0) * 32767.0))
	_made = end
	if _made < _total:
		return
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = _pcm
	_stream = stream
	_pcm = PackedByteArray()
