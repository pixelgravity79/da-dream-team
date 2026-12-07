class_name BirdSong
extends Node
## Birdsong for Sunny Peaks: songbirds singing now and then from different places, and
## flocks chirping as they fly across the sky (SkyDecor.flock_started).
##
## Real birdsong is a near-pure whistled tone that sweeps and warbles quickly, broken
## into short syllables. Each call here is made that way: the pitch is integrated sample
## by sample (smooth sweeps, no clicks), with a fast warble, a faint second harmonic, a
## soft swell on each syllable and a short outdoor echo. Several kinds, played at random
## pitches and loudness, so it never sounds like one loop:
##   SONG (three variations)  a caroling phrase of 5-8 rising and falling syllables
##   WHISTLE                  a clear two-note "tee-yoo"
##   TRILL                    a fast run of falling notes
##   CHIRPS (two variations)  a few sharp "tsip"s, for flocks flying over

enum Kind { SONG_A, SONG_B, SONG_C, WHISTLE, TRILL, CHIRPS_A, CHIRPS_B }
const RATE := 22050
const SINGING := [Kind.SONG_A, Kind.SONG_B, Kind.SONG_C, Kind.WHISTLE, Kind.TRILL]
## Seconds between songs, and their loudness range (dB).
const SONG_GAP := Vector2(2.5, 7.0)
const SONG_DB := Vector2(-19.0, -9.0)
const CHIRP_DB := Vector2(-16.0, -10.0)

## Made once (one call a frame, the first time birds are needed), kept for the session.
static var streams: Array[AudioStreamWAV] = []
var active := false
var _voices: Array[AudioStreamPlayer] = []
var _next_song := 1.5
## Chirps waiting to play as a flock crosses: real seconds until each.
var _pending: Array[float] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func _process(delta: float) -> void:
	if _voices.is_empty() or not active:
		return
	# Made one call per frame, so starting the map never stalls.
	if streams.size() < Kind.size():
		streams.append(synthesize(streams.size()))
		return
	_next_song -= delta
	if _next_song <= 0.0:
		_next_song = _rng.randf_range(SONG_GAP.x, SONG_GAP.y)
		_play(SINGING[_rng.randi() % SINGING.size()], _rng.randf_range(SONG_DB.x, SONG_DB.y))
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i] -= delta
		if _pending[i] <= 0.0:
			_pending.remove_at(i)
			_play(Kind.CHIRPS_A if _rng.randf() < 0.5 else Kind.CHIRPS_B, _rng.randf_range(CHIRP_DB.x, CHIRP_DB.y))


func set_active(on: bool) -> void:
	active = on
	_pending.clear()
	_next_song = _rng.randf_range(0.8, 2.5)
	if not on:
		for voice in _voices:
			voice.stop()


## A flock is crossing the sky: a few chirps while it flies over (more birds, more chirps).
func flock_passing(size: int, _to_right: bool) -> void:
	if not active:
		return
	var at := _rng.randf_range(0.6, 1.5)
	for i in clampi(size, 1, 4):
		_pending.append(at)
		at += _rng.randf_range(0.5, 1.6)


func _play(kind: int, volume_db: float) -> void:
	if kind >= streams.size():
		return
	for voice in _voices:
		if not voice.playing:
			voice.stream = streams[kind]
			voice.volume_db = volume_db
			voice.pitch_scale = _rng.randf_range(0.92, 1.1)
			voice.play()
			return


## One syllable: [start (s), length (s), start pitch, end pitch, how much it arches
## (pitch added in the middle), warble rate (Hz), warble depth (share), loudness].
static func _syllables(kind: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + kind
	var list := []
	match kind:
		Kind.SONG_A, Kind.SONG_B, Kind.SONG_C:
			var at := 0.0
			var count := rng.randi_range(5, 8)
			var base := rng.randf_range(2300.0, 3100.0)
			for i in count:
				var length := rng.randf_range(0.06, 0.14)
				var from := base * rng.randf_range(0.85, 1.25)
				var to := base * rng.randf_range(0.8, 1.35)
				list.append([at, length, from, to, rng.randf_range(-500.0, 700.0), rng.randf_range(40.0, 90.0), rng.randf_range(0.005, 0.03), rng.randf_range(0.7, 1.0)])
				at += length + rng.randf_range(0.035, 0.09)
		Kind.WHISTLE:
			list.append([0.0, 0.26, 3900.0, 3750.0, 80.0, 6.0, 0.006, 1.0])
			list.append([0.31, 0.34, 3150.0, 2850.0, 120.0, 6.0, 0.008, 0.9])
		Kind.TRILL:
			for i in 14:
				var drop := 1.0 - 0.012 * i
				list.append([i * 0.047, 0.034, 5200.0 * drop, 3500.0 * drop, 0.0, 0.0, 0.0, 0.55 + 0.45 * sin(PI * (i + 1) / 15.0)])
		_:
			var at := 0.0
			for i in rng.randi_range(2, 4):
				list.append([at, 0.045, rng.randf_range(5600.0, 6400.0), rng.randf_range(3900.0, 4500.0), 600.0, 0.0, 0.0, rng.randf_range(0.75, 1.0)])
				at += rng.randf_range(0.11, 0.22)
	return list


static func synthesize(kind: int) -> AudioStreamWAV:
	var syllables := _syllables(kind)
	var last: Array = syllables[syllables.size() - 1]
	var length := float(last[0]) + float(last[1]) + 0.15
	var count := roundi(length * RATE)
	var dry := PackedFloat32Array()
	dry.resize(count)
	var noise := RandomNumberGenerator.new()
	noise.seed = 31 + kind
	for syllable: Array in syllables:
		var start := roundi(float(syllable[0]) * RATE)
		var samples := roundi(float(syllable[1]) * RATE)
		var phase := 0.0
		for j in samples:
			var x := float(j) / float(samples)
			var since := float(j) / RATE
			var pitch := lerpf(float(syllable[2]), float(syllable[3]), x) + float(syllable[4]) * sin(PI * x)
			pitch *= 1.0 + float(syllable[6]) * sin(TAU * float(syllable[5]) * since)
			phase += TAU * pitch / RATE
			var swell := pow(sin(PI * x), 1.5)
			var tone := sin(phase) + 0.12 * sin(phase * 2.0) + 0.03 * noise.randf_range(-1.0, 1.0)
			var index := start + j
			if index < count:
				dry[index] += 0.5 * float(syllable[7]) * swell * tone
	# A short outdoor echo, softened.
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var soft := 0.0
	var first := roundi(0.045 * RATE)
	var second := roundi(0.095 * RATE)
	for i in count:
		var echo := 0.0
		if i >= first:
			echo += 0.18 * dry[i - first]
		if i >= second:
			echo += 0.08 * dry[i - second]
		soft = lerpf(soft, echo, 0.35)
		var value := dry[i] + soft
		pcm.encode_s16(i * 2, roundi(clampf(value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream
