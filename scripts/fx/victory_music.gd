class_name VictoryMusic
extends Node
## The victory fanfare, played when the victory card pops in: just a trumpet and drums.
## The trumpet plays "da-da-da DAAA" pickups and a climbing line up to a long high C, over
## a bass drum, snare hits, a snare roll into the last note and a crash.
##
## It is synthesized like the other sounds, but in small slices during the match (a
## couple of milliseconds a frame), and kept for the rest of the session, so making it
## never stalls a frame.

const RATE := 16000
const LENGTH := 4.3
const VOLUME_DB := -5.0
const MAKE_BUDGET_MS := 2
const SLICE := 200

## Trumpet notes: [start (s), length (s), pitch (Hz), loudness].
const TRUMPET := [
	[0.00, 0.10, 392.0, 0.75], [0.12, 0.10, 392.0, 0.75], [0.24, 0.10, 392.0, 0.8],
	[0.36, 0.48, 523.25, 1.0], [0.88, 0.16, 659.25, 0.85], [1.06, 0.16, 587.33, 0.8],
	[1.24, 0.16, 659.25, 0.85], [1.42, 0.40, 698.46, 0.95], [1.86, 0.12, 659.25, 0.8],
	[2.00, 0.12, 698.46, 0.85], [2.14, 0.42, 783.99, 0.95], [2.60, 1.6, 1046.5, 1.0],
]
## Drums: bass drum and snare hit times (s), a snare roll swelling into the last note,
## and crashes [time, loudness, how fast it fades].
const BASS_DRUM := [0.36, 0.88, 1.42, 2.14, 2.60]
const SNARE := [0.0, 0.12, 0.24, 1.06, 1.24, 1.86, 2.00]
const ROLL_FROM := 2.14
const ROLL_TO := 2.58
const CRASHES := [[0.36, 0.25, 4.0], [2.60, 0.5, 1.5]]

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
		_lows.resize(TRUMPET.size() * 2)
		_noise.seed = 77
	var end := mini(_made + SLICE, _total)
	for i in range(_made, end):
		var t := float(i) / RATE
		var white := _noise.randf_range(-1.0, 1.0)
		_noise_low = lerpf(_noise_low, white, 0.3)
		var hiss := white - _noise_low
		var value := 0.0
		# Trumpet: a saw that scoops up into each note, through two filters that open up
		# as it gets louder (brass gets brighter the harder it is blown), with vibrato on
		# long notes and a puff of breath on each attack.
		for n in TRUMPET.size():
			var note: Array = TRUMPET[n]
			var since: float = t - float(note[0])
			var length: float = note[1]
			if since < 0.0 or since > length + 0.08:
				continue
			var left := length - since
			var level := minf(1.0, since / 0.03) * (0.75 + 0.25 * exp(-since * 8.0))
			if length > 1.0:
				level *= 1.0 - 0.3 * since / length
			level *= clampf(left / 0.08 + 1.0, 0.0, 1.0) if left < 0.0 else 1.0
			var f: float = float(note[2]) * (1.0 - 0.025 * exp(-since * 45.0))
			if length > 0.3:
				f *= 1.0 + 0.005 * sin(TAU * 5.5 * since) * clampf((since - 0.2) * 3.0, 0.0, 1.0)
			var saw := 2.0 * fposmod(t * f, 1.0) - 1.0 + 0.15 * hiss * exp(-since * 40.0)
			var open := 0.1 + 0.5 * level
			_lows[n * 2] = lerpf(_lows[n * 2], saw, open)
			_lows[n * 2 + 1] = lerpf(_lows[n * 2 + 1], _lows[n * 2], open)
			value += 0.42 * float(note[3]) * level * _lows[n * 2 + 1]
		# Bass drum: a deep thump with a pitch drop.
		for hit: float in BASS_DRUM:
			var since_hit := t - hit
			if since_hit >= 0.0 and since_hit < 0.6:
				var boom := 0.75 * sin(TAU * (50.0 * since_hit + 3.0 * (1.0 - exp(-since_hit * 25.0)))) * exp(-since_hit * 7.0)
				value += boom * (1.4 if hit >= 2.6 else 1.0)
		# Snare hits, and a roll that swells into the last note.
		for hit: float in SNARE:
			var since_snare := t - hit
			if since_snare >= 0.0 and since_snare < 0.25:
				value += (0.35 * hiss + 0.2 * sin(TAU * 200.0 * since_snare)) * exp(-since_snare * 22.0)
		if t >= ROLL_FROM and t < ROLL_TO:
			var in_roll := fmod(t - ROLL_FROM, 0.04)
			var swell := (t - ROLL_FROM) / (ROLL_TO - ROLL_FROM)
			value += (0.12 + 0.3 * swell) * (hiss + 0.4 * sin(TAU * 200.0 * in_roll)) * exp(-in_roll * 45.0)
		for crash: Array in CRASHES:
			var since_crash: float = t - float(crash[0])
			if since_crash >= 0.0:
				value += float(crash[1]) * hiss * exp(-since_crash * float(crash[2]))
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
