extends Node

const SAMPLE_RATE: int = 22050

var sounds: Dictionary = {}


func _ready():
	sounds["shoot"] = generate_sound("shoot")
	sounds["hit"] = generate_sound("hit")
	sounds["explosion"] = generate_sound("explosion")
	sounds["player_damage"] = generate_sound("player_damage")

	print("Sound effects initialized successfully")


func play_effect(effect_name: String):
	if not sounds.has(effect_name):
		return

	var audio := AudioStreamPlayer.new()

	audio.stream = sounds[effect_name]
	audio.volume_db = -12.0

	add_child(audio)

	audio.finished.connect(audio.queue_free)

	audio.play()


func generate_sound(effect_name: String) -> AudioStreamWAV:

	var duration: float = 0.15
	var start_frequency: float = 800.0
	var end_frequency: float = 200.0
	var noise_amount: float = 0.0

	match effect_name:

		"shoot":
			duration = 0.12
			start_frequency = 1400.0
			end_frequency = 300.0
			noise_amount = 0.05

		"hit":
			duration = 0.10
			start_frequency = 450.0
			end_frequency = 100.0
			noise_amount = 0.35

		"explosion":
			duration = 0.35
			start_frequency = 180.0
			end_frequency = 40.0
			noise_amount = 0.85

		"player_damage":
			duration = 0.30
			start_frequency = 300.0
			end_frequency = 70.0
			noise_amount = 0.2

	var sample_count := int(SAMPLE_RATE * duration)

	var data := PackedByteArray()

	data.resize(sample_count * 2)

	var frequency_change: float = (
		end_frequency - start_frequency
	) / duration

	var rng := RandomNumberGenerator.new()

	rng.randomize()

	for i in range(sample_count):

		var time: float = float(i) / SAMPLE_RATE

		var progress: float = time / duration

		var phase: float = TAU * (
			start_frequency * time
			+ 0.5 * frequency_change * time * time
		)

		var tone: float = sin(phase)

		var noise: float = rng.randf_range(-1.0, 1.0)

		var sample: float = lerpf(
			tone,
			noise,
			noise_amount
		)

		var envelope: float = pow(
			1.0 - progress,
			1.5
		)

		var attack: float = minf(
			time / 0.005,
			1.0
		)

		sample *= envelope * attack * 0.7

		var pcm_value: int = int(
			clampf(sample, -1.0, 1.0) * 32767.0
		)

		data.encode_s16(i * 2, pcm_value)

	var stream := AudioStreamWAV.new()

	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data

	return stream
