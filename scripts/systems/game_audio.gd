extends Node
## Game-wide audio (autoload "GameAudio"):
##   - the sound setting (GameSettings.sound_level: all on / music off / all off): "all
##     off" mutes the Master bus, "music off" silences the music player;
##   - menu music: a chill lo-fi hangout loop on the select and lobby screens (jazzy
##     electric-piano chords, a soft bass, a lazy swung beat, a gentle tune and vinyl
##     crackle), faded out in the arena. It is made a little at a time over the first
##     frames, so start-up never stalls, and its first half starts looping as soon as it
##     is made;
##   - a soft click for every button press that has no sound of its own.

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
const MUSIC_DB := -12.0
const MAKE_BUDGET_MS := 9
const MENU_SCENES := [MatchSetup.SELECT_SCENE, MatchSetup.LOBBY_SCENE]

var music: AudioStreamPlayer
var _click: AudioStreamPlayer
var _pcm := PackedByteArray()
var _made := 0
var _total := 0
var _ready_to_play := false
var _music_target := 0.0
var _music_level := 0.0
# Filter and noise state for the music, carried from one slice to the next.
var _noise_low := 0.0
var _warm := 0.0
var _noise := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	apply_setting()
	get_tree().node_added.connect(_on_node_added)
	if DisplayServer.get_name() == "headless":
		return
	_click = AudioStreamPlayer.new()
	_click.stream = _synth_click()
	_click.volume_db = -11.0
	_click.max_polyphony = 3
	add_child(_click)
	music = AudioStreamPlayer.new()
	music.volume_db = -80.0
	add_child(music)
	_total = roundi(BARS * 4 * 60.0 / BPM * RATE)
	_noise.seed = 150
	_pcm.resize(_total * 2)


## The saved setting: everything muted at 0 (the Master bus); the music player itself
## goes quiet below 2. (No extra audio buses: adding one at start-up silenced all sound
## on the web.)
func apply_setting() -> void:
	var level := GameSettings.sound_level()
	if AudioServer.is_bus_mute(0) != (level == 0):
		AudioServer.set_bus_mute(0, level == 0)


func music_allowed() -> bool:
	return GameSettings.sound_level() >= 2


## Cycles all on -> music off -> all off. Returns the new level.
func cycle_setting() -> int:
	var level := (GameSettings.sound_level() + 2) % 3
	GameSettings.set_sound_level(level)
	apply_setting()
	return level


func _process(delta: float) -> void:
	if music == null:
		return
	if not _ready_to_play:
		# Up to MAKE_BUDGET_MS of music-making a frame, so it starts soon on fast devices
		# without stalling slow ones. The first half (no tune yet) loops on its own as soon
		# as it is made.
		var until := Time.get_ticks_usec() + MAKE_BUDGET_MS * 1000
		while not _ready_to_play and Time.get_ticks_usec() < until:
			_make_some_music()
		if music.stream == null:
			return
	var scene := get_tree().current_scene
	var in_menu := scene != null and MENU_SCENES.has(scene.scene_file_path) and music_allowed()
	_music_target = 1.0 if in_menu else 0.0
	_music_level = move_toward(_music_level, _music_target, delta / (0.6 if in_menu else 1.2))
	if _music_level <= 0.001:
		if music.playing:
			music.stop()
		return
	if not music.playing:
		music.play()
	music.volume_db = MUSIC_DB + linear_to_db(maxf(_music_level, 0.001))


func _on_node_added(node: Node) -> void:
	if node is Button:
		(node as Button).pressed.connect(_on_button_pressed, CONNECT_DEFERRED)


## A soft click, unless the screen already played its own sound for this press.
func _on_button_pressed() -> void:
	if _click == null:
		return
	var frame := Engine.get_process_frames()
	if UiSfx.last_frame >= frame - 1:
		return
	_click.play()


# --- The music ----------------------------------------------------------------------

## Makes the next slice of the loop; plays it once it is all made.
func _make_some_music() -> void:
	var end := mini(_made + 800, _total)
	var beat := 60.0 / BPM
	var bar := beat * 4.0
	var swung := beat * SWING
	for i in range(_made, end):
		var t := float(i) / RATE
		var bar_index := int(t / bar)
		var in_bar := fmod(t, bar)
		var beat_index := int(in_bar / beat)
		var in_beat := fmod(in_bar, beat)
		var chord: Array = CHORDS[bar_index % 4]
		var root: float = BASS[bar_index % 4]
		var white := _noise.randf_range(-1.0, 1.0)
		_noise_low = lerpf(_noise_low, white, 0.2)
		var hiss := white - _noise_low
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
			value += (0.16 * _noise_low * 2.5 + 0.08 * sin(TAU * 185.0 * in_beat)) * exp(-in_beat * 16.0)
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
				value += 0.12 * env * (sin(TAU * note_f * vibrato * t) + 0.04 * _noise_low)
		# Vinyl: a faint hiss and the odd crackle.
		value += 0.012 * hiss
		if _noise.randf() < 0.0005:
			value += _noise.randf_range(-0.15, 0.15)
		# Warm it up (a gentle low-pass) and keep it soft.
		_warm = lerpf(_warm, value, 0.55)
		value = tanh(_warm * 1.2) * 0.85
		_pcm.encode_s16(i * 2, roundi(clampf(value, -1.0, 1.0) * 32767.0))
	_made = end
	var half := _total / 2
	if music.stream == null and _made >= half:
		music.stream = _loop_of(_pcm.slice(0, half * 2), half)
	if _made < _total:
		return
	# The first half of the full loop is the same sound, so it takes over mid-play with
	# no jump.
	var was_playing := music.playing
	var at := music.get_playback_position()
	music.stream = _loop_of(_pcm, _total)
	if was_playing:
		music.play(at)
	_ready_to_play = true


static func _loop_of(pcm: PackedByteArray, samples: int) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples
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
static func _synth_click() -> AudioStreamWAV:
	var count := roundi(0.05 * 22050)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / count
		phase += TAU * lerpf(1400.0, 700.0, t) / 22050.0
		var thump := sin(TAU * lerpf(150.0, 70.0, t) * t * 0.05) * pow(1.0 - t, 2.0)
		pcm.encode_s16(i * 2, roundi(clampf(0.5 * sin(phase) * pow(1.0 - t, 3.0) + 0.5 * thump, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.data = pcm
	return stream
