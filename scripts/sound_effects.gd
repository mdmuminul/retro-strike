
extends Node

# =====================================
# AUDIO CONFIGURATION
# =====================================

const SAMPLE_RATE: int = 22050
const MAX_VOICES: int = 16
const AUDIO_SAVE_PATH = "user://retro_audio.cfg"

@export_group("Audio Volume")

@export_range(0.0, 1.0, 0.05)
var master_volume: float = 0.80

@export_range(0.0, 1.0, 0.05)
var music_volume: float = 0.30

@export_range(0.0, 1.0, 0.05)
var effects_volume: float = 0.75

@export_range(0.0, 1.0, 0.05)
var interface_volume: float = 0.45


# =====================================
# AUDIO RESOURCE CACHE
# =====================================

# Preserve generated sound effects between
# game scene restarts.
static var cached_sounds: Dictionary = {}

var sounds: Dictionary = {}

var active_voices: Array[AudioStreamPlayer] = []

var rng := RandomNumberGenerator.new()


# =====================================
# AVAILABLE SOUND EFFECTS
# =====================================

var effect_names := [

	"shoot",

	"hit",

	"explosion",

	"player_damage",

	"reload",

	"reload_complete",

	"low_ammo",

	"level_up",

	"game_start",

	"pause",

	"resume",

	"hover",

	"click",

	"game_over",

	"high_score"

]


# =====================================
# INTERFACE SOUND CATEGORY
# =====================================

var interface_effects := [

	"hover",

	"click",

	"pause",

	"resume"

]


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	process_mode = Node.PROCESS_MODE_ALWAYS

	rng.randomize()

	load_audio_settings()

	var generated_count: int = 0

	# Generate sounds only when they are
	# not already available in the cache.
	for effect_name in effect_names:

		if not cached_sounds.has(effect_name):

			cached_sounds[effect_name] = generate_sound(
				effect_name
			)

			generated_count += 1

		sounds[effect_name] = (
			cached_sounds[effect_name]
		)

	print(
		"Retro Strike Milestone 6 SoundEffects initialized"
	)

	print(
		"Available sound effects: ",
		sounds.size()
	)

	print(
		"Newly generated sounds: ",
		generated_count
	)

	print(
		"Reused cached sounds: ",
		sounds.size() - generated_count
	)

	if OS.has_feature("web"):

		print(
			"Web audio stream playback enabled"
		)


# =====================================
# PLAY SOUND EFFECT
# =====================================

func play_effect(effect_name: String):

	# Ignore unknown sound effects.
	if not sounds.has(effect_name):

		return

	# Respect the global sound preference.
	if not is_sound_enabled():

		return

	var category_volume: float = effects_volume

	# Interface sounds have an independent
	# volume category.
	if effect_name in interface_effects:

		category_volume = interface_volume

	var final_volume := clampf(
		master_volume * category_volume,
		0.0,
		1.0
	)

	# Avoid creating inaudible audio players.
	if final_volume <= 0.001:

		return

	clean_voice_list()

	# Limit simultaneous sound effects.
	if active_voices.size() >= MAX_VOICES:

		var oldest_voice = (
			active_voices.pop_front()
		)

		if is_instance_valid(oldest_voice):

			oldest_voice.stop()

			oldest_voice.queue_free()

	# Create the sound-effect player.
	var audio := AudioStreamPlayer.new()

	audio.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	# =================================
	# WEB / IPAD AUDIO COMPATIBILITY
	# =================================

	if OS.has_feature("web"):

		audio.playback_type = (
			AudioServer.PLAYBACK_TYPE_STREAM
		)

	# Use the existing cached sound resource.
	audio.stream = sounds[effect_name]

	audio.volume_db = linear_to_db(
		maxf(final_volume, 0.001)
	)

	# =================================
	# RANDOMIZED PITCH
	# =================================

	# Add subtle variation to frequently
	# repeated gameplay sound effects.
	match effect_name:

		"shoot":

			audio.pitch_scale = rng.randf_range(
				0.92,
				1.08
			)

		"hit":

			audio.pitch_scale = rng.randf_range(
				0.88,
				1.12
			)

		"explosion":

			audio.pitch_scale = rng.randf_range(
				0.85,
				1.05
			)

		"player_damage":

			audio.pitch_scale = rng.randf_range(
				0.95,
				1.05
			)

		_:

			audio.pitch_scale = 1.0

	add_child(audio)

	active_voices.append(audio)

	audio.finished.connect(
		_on_voice_finished.bind(audio)
	)

	audio.play()


# =====================================
# SOUND STATUS
# =====================================

func is_sound_enabled() -> bool:

	var main = get_parent()

	if is_instance_valid(main):

		var enabled = main.get(
			"sound_enabled"
		)

		if enabled != null:

			return bool(enabled)

	return true


# =====================================
# AUDIO CLEANUP
# =====================================

func clean_voice_list():

	for i in range(
		active_voices.size() - 1,
		-1,
		-1
	):

		var voice = active_voices[i]

		if not is_instance_valid(voice):

			active_voices.remove_at(i)

		elif voice.is_queued_for_deletion():

			active_voices.remove_at(i)

		elif not voice.playing:

			active_voices.remove_at(i)

			voice.queue_free()


# =====================================
# COMPLETED AUDIO PLAYBACK
# =====================================

func _on_voice_finished(
	audio: AudioStreamPlayer
):

	active_voices.erase(audio)

	if is_instance_valid(audio):

		if not audio.is_queued_for_deletion():

			audio.queue_free()


# =====================================
# STOP ALL ACTIVE SOUND EFFECTS
# =====================================

func stop_all_effects():

	for audio in active_voices:

		if is_instance_valid(audio):

			audio.stop()

			if not audio.is_queued_for_deletion():

				audio.queue_free()

	active_voices.clear()


# =====================================
# CLEANUP ON SCENE EXIT
# =====================================

func _exit_tree():

	stop_all_effects()

	# Clear scene-specific references only.
	# Static cached_sounds remains available
	# for the next game scene.
	sounds.clear()


# =====================================
# SOUND GENERATION
# =====================================

func generate_sound(
	effect_name: String
) -> AudioStreamWAV:

	var duration: float = 0.2

	# =================================
	# SOUND EFFECT DURATIONS
	# =================================

	match effect_name:

		"shoot":

			duration = 0.18

		"hit":

			duration = 0.13

		"explosion":

			duration = 0.85

		"player_damage":

			duration = 0.42

		"reload":

			duration = 0.65

		"reload_complete":

			duration = 0.35

		"low_ammo":

			duration = 0.24

		"level_up":

			duration = 0.80

		"game_start":

			duration = 0.80

		"pause", "resume":

			duration = 0.23

		"hover":

			duration = 0.045

		"click":

			duration = 0.09

		"game_over":

			duration = 1.40

		"high_score":

			duration = 1.20

	var sample_count := int(
		duration * SAMPLE_RATE
	)

	var data := PackedByteArray()

	data.resize(
		sample_count * 2
	)

	var filtered_noise: float = 0.0

	var previous_noise: float = 0.0


	# =================================
	# GENERATE AUDIO SAMPLES
	# =================================

	for i in range(sample_count):

		var t := float(i) / SAMPLE_RATE

		var progress := t / duration

		var noise := rng.randf_range(
			-1.0,
			1.0
		)

		# Low-frequency noise.
		filtered_noise = lerpf(
			filtered_noise,
			noise,
			0.075
		)

		# High-frequency noise.
		var high_noise := (
			noise - previous_noise
		) * 0.5

		previous_noise = noise

		var sample: float = 0.0

		match effect_name:

			# =================================
			# 1. FUTURISTIC PLASMA LASER
			# =================================

			"shoot":

				var plasma := sweep(
					t,
					duration,
					1850.0,
					220.0
				)

				var harmonic := sweep(
					t,
					duration,
					3700.0,
					480.0
				)

				var bass := sweep(
					t,
					duration,
					260.0,
					90.0
				)

				sample = (
					plasma * 0.48
					+ harmonic * 0.14
					+ bass * 0.18
					+ high_noise * 0.10
				)

				sample *= exp(
					-progress * 5.0
				)


			# =================================
			# 2. METALLIC ENEMY IMPACT
			# =================================

			"hit":

				var metal := (
					sin(TAU * 820.0 * t)
					+ sin(TAU * 1370.0 * t) * 0.4
				)

				var impact := sweep(
					t,
					duration,
					470.0,
					85.0
				)

				sample = (
					metal * 0.20
					+ impact * 0.30
					+ high_noise * 0.30
				)

				sample *= exp(
					-progress * 6.0
				)


			# =================================
			# 3. CINEMATIC EXPLOSION
			# =================================

			"explosion":

				var sub_bass := sweep(
					t,
					duration,
					110.0,
					32.0
				)

				var shockwave := sweep(
					t,
					duration,
					220.0,
					55.0
				)

				var initial_crack := (
					high_noise
					* exp(-t * 35.0)
				)

				var rumble := (
					filtered_noise
					* exp(-t * 4.0)
				)

				sample = (
					sub_bass * 0.38
					* exp(-t * 5.0)

					+ shockwave * 0.20
					* exp(-t * 9.0)

					+ initial_crack * 0.45

					+ rumble * 0.75
				)


			# =================================
			# 4. PLAYER DAMAGE
			# =================================

			"player_damage":

				var phase := TAU * (
					320.0 * t
					- 260.0 * t * t
				)

				var electric := sin(
					phase
					+ sin(TAU * 63.0 * t) * 2.8
				)

				var bass := sweep(
					t,
					duration,
					180.0,
					45.0
				)

				sample = (
					electric * 0.35
					+ bass * 0.24
					+ noise * 0.12
				)

				sample *= exp(
					-progress * 4.0
				)


			# =================================
			# 5. ENERGY RECHARGE
			# =================================

			"reload":

				var charge := sweep(
					t,
					duration,
					140.0,
					1550.0
				)

				var pulse := (
					0.5
					+ 0.5 * sin(TAU * 12.0 * t)
				)

				var mechanical := (
					filtered_noise * pulse
				)

				sample = (
					charge * 0.28
					+ mechanical * 0.32
				)

				sample *= sin(
					PI * progress
				)


			# =================================
			# 6. RELOAD COMPLETED
			# =================================

			"reload_complete":

				sample = melody_sample(
					t,
					[72, 76, 79],
					0.11
				) * 0.42


			# =================================
			# 7. LOW AMMUNITION WARNING
			# =================================

			"low_ammo":

				var pulse := 1.0

				if (
					progress > 0.42
					and progress < 0.55
				):

					pulse = 0.0

				sample = (
					sin(TAU * 880.0 * t) * 0.30
					+ sin(TAU * 1320.0 * t) * 0.10
				)

				sample *= pulse


			# =================================
			# 8. DIFFICULTY INCREASE
			# =================================

			"level_up":

				sample = melody_sample(
					t,
					[60, 64, 67, 72, 76],
					0.15
				) * 0.45


			# =================================
			# 9. MISSION LAUNCH
			# =================================

			"game_start":

				var launch := sweep(
					t,
					duration,
					90.0,
					1200.0
				)

				var notes := melody_sample(
					t,
					[48, 55, 60, 67],
					0.20
				)

				sample = (
					launch * 0.14
					* sin(PI * progress)

					+ notes * 0.35
				)


			# =================================
			# 10. PAUSE GAME
			# =================================

			"pause":

				sample = sweep(
					t,
					duration,
					760.0,
					230.0
				) * 0.32

				sample *= exp(
					-progress * 3.0
				)


			# =================================
			# 11. RESUME GAME
			# =================================

			"resume":

				sample = sweep(
					t,
					duration,
					260.0,
					950.0
				) * 0.32

				sample *= exp(
					-progress * 2.0
				)


			# =================================
			# 12. BUTTON HOVER
			# =================================

			"hover":

				sample = (
					sin(TAU * 1200.0 * t) * 0.18
					+ high_noise * 0.08
				)

				sample *= exp(
					-progress * 7.0
				)


			# =================================
			# 13. BUTTON CLICK
			# =================================

			"click":

				sample = sweep(
					t,
					duration,
					1450.0,
					520.0
				) * 0.30

				sample *= exp(
					-progress * 5.0
				)


			# =================================
			# 14. GAME OVER
			# =================================

			"game_over":

				var melody := melody_sample(
					t,
					[67, 63, 58, 48],
					0.35
				)

				var dark_bass := sweep(
					t,
					duration,
					100.0,
					38.0
				)

				sample = (
					melody * 0.38

					+ dark_bass * 0.16
					* exp(-progress * 3.0)
				)


			# =================================
			# 15. NEW HIGH SCORE
			# =================================

			"high_score":

				sample = melody_sample(
					t,
					[60, 64, 67, 72, 76, 84],
					0.20
				) * 0.48


		# =====================================
		# FINAL AUDIO PROCESSING
		# =====================================

		# Smooth attack to prevent clicks.
		var attack := minf(
			t / 0.004,
			1.0
		)

		# Smooth release.
		var release := clampf(
			(duration - t) / 0.035,
			0.0,
			1.0
		)

		sample *= attack * release

		# Gentle soft clipping to avoid
		# excessive audio peaks.
		sample = tanh(
			sample * 1.10
		)

		# Convert floating-point audio
		# to signed 16-bit PCM.
		var pcm := int(
			clampf(
				sample,
				-1.0,
				1.0
			) * 32767.0
		)

		data.encode_s16(
			i * 2,
			pcm
		)


	# =====================================
	# CREATE WAV AUDIO STREAM
	# =====================================

	var stream := AudioStreamWAV.new()

	stream.format = (
		AudioStreamWAV.FORMAT_16_BITS
	)

	stream.mix_rate = SAMPLE_RATE

	stream.stereo = false

	stream.loop_mode = (
		AudioStreamWAV.LOOP_DISABLED
	)

	stream.data = data

	return stream


# =====================================
# FREQUENCY SWEEP
# =====================================

func sweep(
	t: float,
	duration: float,
	start_frequency: float,
	end_frequency: float
) -> float:

	var frequency_change := (
		(end_frequency - start_frequency)
		/ maxf(duration, 0.001)
	)

	var phase := TAU * (
		start_frequency * t
		+ 0.5 * frequency_change * t * t
	)

	return sin(phase)


# =====================================
# MIDI FREQUENCY CONVERSION
# =====================================

func midi_frequency(
	note: int
) -> float:

	return 440.0 * pow(
		2.0,
		float(note - 69) / 12.0
	)


# =====================================
# SYNTHESIZED MELODY
# =====================================

func melody_sample(
	t: float,
	notes: Array,
	note_duration: float
) -> float:

	if note_duration <= 0.0:

		return 0.0

	var index := floori(
		t / note_duration
	)

	if index < 0 or index >= notes.size():

		return 0.0

	var local_time := fmod(
		t,
		note_duration
	)

	var frequency := midi_frequency(
		int(notes[index])
	)

	var phase := (
		TAU * frequency * local_time
	)

	var waveform := (
		sin(phase) * 0.75

		+ sin(phase * 2.0) * 0.18

		+ sin(phase * 3.0) * 0.07
	)

	var attack := minf(
		local_time / 0.008,
		1.0
	)

	var release := clampf(
		(note_duration - local_time) / 0.025,
		0.0,
		1.0
	)

	var decay := exp(
		-local_time * 2.5
	)

	return (
		waveform
		* attack
		* release
		* decay
	)


# =====================================
# SAVE AUDIO SETTINGS
# =====================================

func save_audio_settings():

	var config := ConfigFile.new()

	config.set_value(
		"audio",
		"master",
		clampf(master_volume, 0.0, 1.0)
	)

	config.set_value(
		"audio",
		"music",
		clampf(music_volume, 0.0, 1.0)
	)

	config.set_value(
		"audio",
		"effects",
		clampf(effects_volume, 0.0, 1.0)
	)

	config.set_value(
		"audio",
		"interface",
		clampf(interface_volume, 0.0, 1.0)
	)

	if config.save(AUDIO_SAVE_PATH) != OK:

		push_warning(
			"Could not save audio settings"
		)


# =====================================
# LOAD AUDIO SETTINGS
# =====================================

func load_audio_settings():

	var config := ConfigFile.new()

	if config.load(AUDIO_SAVE_PATH) != OK:

		return

	master_volume = clampf(

		float(
			config.get_value(
				"audio",
				"master",
				0.80
			)
		),

		0.0,
		1.0
	)

	music_volume = clampf(

		float(
			config.get_value(
				"audio",
				"music",
				0.30
			)
		),

		0.0,
		1.0
	)

	effects_volume = clampf(

		float(
			config.get_value(
				"audio",
				"effects",
				0.75
			)
		),

		0.0,
		1.0
	)

	interface_volume = clampf(

		float(
			config.get_value(
				"audio",
				"interface",
				0.45
			)
		),

		0.0,
		1.0
	)
