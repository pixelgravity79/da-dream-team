extends Node
## Game-wide audio (autoload "GameAudio"):
##   - the sound setting (GameSettings.sound_level: all on / music off / all off), applied
##     to the Master and Music buses;
##   - menu music: a driving synthesized action loop on the select and lobby screens
##     (punchy drums, a pumping bass, chord stabs and a lead riff), faded out in the arena (made a little at a time over the first frames, so start-up never
##     stalls);
##   - a soft click for every button press that has no sound of its own.

const RATE := 16000
## A driving action loop: 150 bpm, 16 bars, a chord per bar (A minor, F, C, G).
const BPM := 150.0
const BARS := 16
const CHORDS := [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [261.63, 329.63, 392.0], [196.0, 246.94, 293.66]]
## The lead riff, one entry per eighth (0 = rest, -1 = hold the note before), 4 bars
## each: the first riff for bars 1-8, the higher one for bars 9-16.
const RIFF_A := [
	440.0, 0, 440.0, 523.25, 659.25, -1, 587.33, 523.25,
	523.25, -1, 440.0, 0, 349.23, 440.0, 523.25, -1,
	659.25, 0, 659.25, 783.99, 659.25, -1, 587.33, 523.25,
	587.33, -1, 493.88, 0, 392.0, 493.88, 587.33, -1,
]
const RIFF_B := [
	880.0, -1, 783.99, 659.25, 880.0, -1, 783.99, 659.25,
	698.46, -1, 659.25, 523.25, 698.46, -1, 783.99, 880.0,
	783.99, -1, 659.25, 523.25, 783.99, -1, 880.0, 783.99,
	587.33, -1, 659.25, 783.99, 987.77, -1, 880.0, 783.99,
]
const MUSIC_DB := -13.0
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
var _bass_low := 0.0
var _lead_low := 0.0
var _noise_low := 0.0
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
		# without stalling slow ones.
		var until := Time.get_ticks_usec() + MAKE_BUDGET_MS * 1000
		while not _ready_to_play and Time.get_ticks_usec() < until:
			_make_some_music()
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
	var eighth := beat * 0.5
	var sixteenth := beat * 0.25
	var bar := beat * 4.0
	for i in range(_made, end):
		var t := float(i) / RATE
		var bar_index := int(t / bar)
		var in_bar := fmod(t, bar)
		var chord: Array = CHORDS[bar_index % 4]
		var in_beat := fmod(t, beat)
		var in_eighth := fmod(t, eighth)
		var in_sixteenth := fmod(t, sixteenth)
		var eighth_index := int(t / eighth)
		var step := int(in_bar / sixteenth)
		# The last bar of each half builds up into the next (snare roll and a riser).
		var fill_bar := bar_index % 8 == 7
		var white := _noise.randf_range(-1.0, 1.0)
		_noise_low = lerpf(_noise_low, white, 0.35)
		var hiss := white - _noise_low
		var music_part := 0.0
		# Bass: a filtered saw pumping on every eighth, bouncing between octaves.
		var bass_f: float = float(chord[0]) * (0.25 if eighth_index % 2 == 0 else 0.5)
		var saw := 2.0 * fposmod(t * bass_f, 1.0) - 1.0
		_bass_low = lerpf(_bass_low, saw, 0.05 + 0.3 * exp(-in_eighth * 25.0))
		music_part += 0.3 * _bass_low * minf(1.0, in_eighth * 300.0) * (1.0 - 0.5 * in_eighth / eighth)
		# Chord stabs on the off-beat eighths: short and bright.
		if eighth_index % 2 == 1:
			var stab := 0.0
			for note: float in chord:
				var p := fposmod(t * note * 2.0, 1.0)
				stab += 4.0 * absf(p - 0.5) - 1.0
			music_part += 0.05 * stab * exp(-in_eighth * 18.0)
		# Lead: a three-harmonic square riff.
		var riff: Array = RIFF_A if bar_index < 8 else RIFF_B
		var riff_index := eighth_index % riff.size()
		var start := riff_index
		while start > 0 and float(riff[start]) < 0.0:
			start -= 1
		var note_f: float = riff[start]
		if note_f > 0.0:
			var length := 1
			while (start + length) < riff.size() and float(riff[start + length]) < 0.0:
				length += 1
			var since := in_eighth + (riff_index - start) * eighth
			var left := length * eighth - since
			var vibrato := 1.0 + 0.006 * sin(TAU * 6.0 * since) * minf(1.0, since * 4.0)
			var ph := TAU * note_f * vibrato * t
			var square := sin(ph) + sin(ph * 3.0) / 3.0 + sin(ph * 5.0) / 5.0
			var envelope := minf(1.0, since * 200.0) * (0.6 + 0.4 * exp(-since * 10.0)) * minf(1.0, left * 60.0)
			_lead_low = lerpf(_lead_low, square, 0.45)
			music_part += 0.11 * envelope * _lead_low
		# Pump: everything but the drums ducks under each kick.
		var value := music_part * (1.0 - 0.45 * exp(-in_beat * 9.0))
		# Kick on every beat: a pitch-dropping thump with a click on top.
		value += 0.62 * sin(TAU * (45.0 * in_beat + 7.0 * (1.0 - exp(-in_beat * 35.0)))) * exp(-in_beat * 9.0)
		value += 0.25 * white * exp(-in_beat * 400.0)
		# Snare (with a clap) on beats 2 and 4, and a roll through the fill bar.
		var snare_hit := step == 4 or step == 12 or (fill_bar and step >= 8)
		if snare_hit:
			var since_snare := in_sixteenth if (fill_bar and step >= 8) else fmod(in_bar, beat)
			var roll_gain := 0.45 + 0.55 * float(step - 8) / 7.0 if (fill_bar and step >= 8) else 1.0
			var body := sin(TAU * 190.0 * since_snare) * exp(-since_snare * 30.0)
			value += roll_gain * (0.28 * body + 0.4 * hiss * exp(-since_snare * 16.0))
		# Hats: a tick on every sixteenth, an open hiss on the off-beats.
		var accent := 1.0 if step % 2 == 1 else 0.55
		value += 0.11 * accent * hiss * exp(-in_sixteenth * 160.0)
		if step % 4 == 2:
			value += 0.08 * hiss * exp(-in_sixteenth * 22.0)
		# A crash at the top of each half, and a noise riser through the fill bar.
		if bar_index % 8 == 0:
			value += 0.2 * hiss * exp(-in_bar * 2.2)
		if fill_bar:
			var rise := in_bar / bar
			value += 0.16 * hiss * rise * rise
		# Gentle saturation glues the mix and keeps it loud without clipping.
		value = tanh(value * 1.4) * 0.85
		_pcm.encode_s16(i * 2, roundi(clampf(value, -1.0, 1.0) * 32767.0))
	_made = end
	if _made < _total:
		return
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = _pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = _total
	music.stream = stream
	_ready_to_play = true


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
