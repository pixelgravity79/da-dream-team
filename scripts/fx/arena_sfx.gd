extends Node

enum Cue { THROW, SPECIAL, HIT }
const RATE := 22050
@export var turn_manager: TurnManager
var voices: Array[AudioStreamPlayer] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for cue in [Cue.THROW, Cue.SPECIAL, Cue.HIT]:
		var voice := AudioStreamPlayer.new()
		voice.stream = _synthesize(cue)
		voice.volume_db = -10.0
		voice.max_polyphony = 3
		add_child(voice)
		voices.append(voice)
	turn_manager.shot_fired.connect(_on_throw)
	turn_manager.special_activated.connect(_on_special)
	turn_manager.fighter_hit.connect(_on_hit)


func _on_throw(_fighter: Fighter, _shot: Projectile) -> void:
	voices[Cue.THROW].play()


func _on_special(_fighter: Fighter, _shot: Projectile, _type: int) -> void:
	voices[Cue.SPECIAL].play()


func _on_hit(_target: Fighter, _attacker: Fighter, damage: float, _zone: String) -> void:
	if damage > 0.0:
		voices[Cue.HIT].play()


func _synthesize(cue: Cue) -> AudioStreamWAV:
	var duration: float = [0.18, 0.27, 0.16][cue]
	var count := roundi(duration * RATE)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 37
	var filtered := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / float(count - 1)
		var sample_value := 0.0
		match cue:
			Cue.THROW:
				filtered = lerpf(filtered, noise.randf_range(-1, 1), lerpf(0.16, 0.86, t))
				sample_value = filtered * sin(PI * t)
			Cue.SPECIAL:
				phase += TAU * lerpf(340.0, 1120.0, t) / RATE
				sample_value = (0.62 * sin(phase) + 0.18 * sin(phase * 1.5)) * sin(PI * t) * (1.0 - t)
			Cue.HIT:
				phase += TAU * lerpf(135.0, 44.0, t) / RATE
				sample_value = (
					(0.78 * sin(phase) + 0.18 * noise.randf_range(-1, 1))
					* pow(1.0 - t, 3)
					* minf(1.0, t * 45.0)
				)
		pcm.encode_s16(i * 2, roundi(sample_value * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream
