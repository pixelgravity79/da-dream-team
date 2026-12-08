extends Node
## Game-wide audio (autoload "GameAudio"):
##   - the sound setting (GameSettings.sound_level: all on / music off / all off): "all
##     off" mutes the Master bus, "music off" silences the music player;
##   - menu music: a chill lo-fi hangout loop on the select and lobby screens (jazzy
##     electric-piano chords, a soft bass, a lazy swung beat, a gentle tune and vinyl
##     crackle, see MenuMusic), faded out in the arena. It is a baked sound file, so it
##     plays the moment the game opens;
##   - a soft click for every button press that has no sound of its own.

const MUSIC_DB := -12.0
const MENU_SCENES := [MatchSetup.SELECT_SCENE, MatchSetup.LOBBY_SCENE]

var music: AudioStreamPlayer
var _click: AudioStreamPlayer
var _music_target := 0.0
var _music_level := 0.0
## The select screen's fake crash (Brain Freeze): the music stops dead where it is and
## picks up again from there.
var music_frozen := false:
	set(value):
		music_frozen = value
		if music != null:
			music.stream_paused = value
## Web: whether the browser has let the page make sound yet (it waits for a first tap),
## checked a few times a second.
var _audio_running := true
var _check_in := 0.0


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
	music.stream = load(MenuMusic.PATH)
	music.volume_db = -80.0
	add_child(music)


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
	if music == null or music.stream == null or music_frozen:
		return
	var scene := get_tree().current_scene
	var in_menu := scene != null and MENU_SCENES.has(scene.scene_file_path) and music_allowed()
	_music_target = 1.0 if in_menu else 0.0
	_music_level = move_toward(_music_level, _music_target, delta / (0.6 if in_menu else 1.2))
	if _music_level <= 0.001:
		if music.playing:
			music.stop()
		return
	if not _follow_web_audio(delta):
		return
	if not music.playing:
		music.play()
	music.volume_db = MUSIC_DB + linear_to_db(maxf(_music_level, 0.001))


func _on_node_added(node: Node) -> void:
	# A button can enter the tree again (moved between rows): connect it only once.
	if node is Button and not (node as Button).pressed.is_connected(_on_button_pressed):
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

## The web keeps sound locked until the first tap or click, and phones can suspend it
## again (another app, the screen locking). Music started while locked can stay silent
## after unlocking on some phones, so it only starts once sound is running, and starts
## afresh each time sound comes back. (export_presets.cfg's head script unlocks sound on
## a first tap anywhere on the page, the sign-in card included.)
func _follow_web_audio(delta: float) -> bool:
	if not OS.has_feature("web"):
		return true
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = 0.25
		_audio_running = bool(JavaScriptBridge.eval("window.beanieAudioRunning ? window.beanieAudioRunning() : true", true))
		# While locked, stop: _process plays it afresh once sound runs again.
		if not _audio_running and music.playing:
			music.stop()
	return _audio_running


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
