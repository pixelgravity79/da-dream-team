extends Node
## Game-wide audio (autoload "GameAudio"):
##   - the sound setting (GameSettings.sound_level: all on / music off / all off), applied
##     to the Master and Music buses;
##   - menu music: a cheerful synthesized loop on the select and lobby screens, faded out
##     in the arena (made a little at a time over the first frames, so start-up never
##     stalls);
##   - a soft click for every button press that has no sound of its own.

const RATE := 16000
const BPM := 124.0
const BARS := 8
## C, G, A minor, F: two bars each (root notes, Hz, one octave down for the bass).
const CHORDS := [[261.63, 329.63, 392.0], [196.0, 246.94, 293.66], [220.0, 261.63, 329.63], [174.61, 220.0, 261.63]]
## A pentatonic bell tune, one note per eighth (0 = rest), 64 eighths = 8 bars.
const MELODY := [
	659.25, 0, 783.99, 659.25, 587.33, 0, 523.25, 0, 587.33, 659.25, 0, 783.99, 0, 659.25, 587.33, 0,
	587.33, 0, 493.88, 587.33, 783.99, 0, 587.33, 0, 493.88, 0, 392.0, 440.0, 493.88, 0, 587.33, 0,
	523.25, 0, 659.25, 523.25, 440.0, 0, 523.25, 0, 659.25, 783.99, 0, 659.25, 0, 523.25, 440.0, 0,
	440.0, 0, 523.25, 587.33, 659.25, 0, 523.25, 0, 440.0, 0, 349.23, 392.0, 440.0, 0, 523.25, 0,
]
const MUSIC_DB := -17.0
const MENU_SCENES := [MatchSetup.SELECT_SCENE, MatchSetup.LOBBY_SCENE]

var music: AudioStreamPlayer
var _click: AudioStreamPlayer
var _pcm := PackedByteArray()
var _made := 0
var _total := 0
var _ready_to_play := false
var _music_target := 0.0
var _music_level := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	apply_setting()
	get_tree().node_added.connect(_on_node_added)
	if DisplayServer.get_name() == "headless":
		return
	_click = AudioStreamPlayer.new()
	_click.stream = _synth_click()
	_click.volume_db = -14.0
	_click.max_polyphony = 3
	add_child(_click)
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	music.volume_db = -80.0
	add_child(music)
	_total = roundi(BARS * 4 * 60.0 / BPM * RATE)
	_pcm.resize(_total * 2)


## Music and sound-effect buses follow the saved setting.
func apply_setting() -> void:
	var level := GameSettings.sound_level()
	AudioServer.set_bus_mute(0, level == 0)
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus >= 0:
		AudioServer.set_bus_mute(music_bus, level < 2)


## Cycles all on -> music off -> all off. Returns the new level.
func cycle_setting() -> int:
	var level := (GameSettings.sound_level() + 2) % 3
	GameSettings.set_sound_level(level)
	apply_setting()
	return level


func _ensure_buses() -> void:
	if AudioServer.get_bus_index("Music") < 0:
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, "Music")
		AudioServer.set_bus_send(index, "Master")


func _process(delta: float) -> void:
	if music == null:
		return
	if not _ready_to_play:
		_make_some_music()
		return
	var scene := get_tree().current_scene
	var in_menu := scene != null and MENU_SCENES.has(scene.scene_file_path)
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
	var end := mini(_made + 6000, _total)
	var beat := 60.0 / BPM
	var eighth := beat * 0.5
	var bar := beat * 4.0
	for i in range(_made, end):
		var t := float(i) / RATE
		var chord: Array = CHORDS[int(t / (bar * 2.0)) % 4]
		var in_eighth := fmod(t, eighth)
		var eighth_index := int(t / eighth)
		var value := 0.0
		# Bass: the root an octave down, a soft triangle on every eighth.
		var bass_f: float = float(chord[0]) * 0.5
		var bass_phase := fposmod(t * bass_f, 1.0)
		value += 0.22 * (4.0 * absf(bass_phase - 0.5) - 1.0) * exp(-in_eighth * 6.0)
		# Arpeggio: the chord's notes one per sixteenth, a gentle pluck.
		var sixteenth := eighth * 0.5
		var arp_f: float = float(chord[int(t / sixteenth) % 3]) * 2.0
		var in_sixteenth := fmod(t, sixteenth)
		value += 0.06 * sin(TAU * arp_f * t) * exp(-in_sixteenth * 22.0)
		# Melody: bell notes (a sine and a bright partial, ringing out).
		var note: float = MELODY[eighth_index % MELODY.size()]
		if note > 0.0:
			var ring := exp(-in_eighth * 5.0)
			value += 0.13 * ring * (sin(TAU * note * t) + 0.3 * sin(TAU * note * 3.0 * t) * exp(-in_eighth * 14.0))
		# Drums: a soft kick on each beat, a shaker tick on the off-beats.
		var in_beat := fmod(t, beat)
		value += 0.35 * sin(TAU * (50.0 + 90.0 * exp(-in_beat * 30.0)) * in_beat) * exp(-in_beat * 14.0)
		if eighth_index % 2 == 1:
			value += 0.05 * randf_range(-1.0, 1.0) * exp(-in_eighth * 60.0)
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


static func _synth_click() -> AudioStreamWAV:
	var count := roundi(0.05 * 22050)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / count
		phase += TAU * lerpf(1400.0, 700.0, t) / 22050.0
		pcm.encode_s16(i * 2, roundi(0.55 * sin(phase) * pow(1.0 - t, 3.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.data = pcm
	return stream
