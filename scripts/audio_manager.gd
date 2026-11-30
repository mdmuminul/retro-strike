extends Node

# =====================================
# AUDIO MANAGER CONFIGURATION
# =====================================

const STATE_MENU = 0
const STATE_PLAYING = 1
const STATE_PAUSED = 2
const STATE_GAME_OVER = 3

const SAMPLE_RATE = 22050

const CYAN = Color("#9EEAFF")
const WHITE = Color("#EFFAFF")
const MUTED = Color("#8CA7C4")

@export_group("Music")
@export var music_enabled: bool = true
@export var music_fade_speed: float = 2.0

@export_group("Interface")
@export var button_sounds_enabled: bool = true

# Cache generated music between game restarts.
static var music_cache: Dictionary = {}

# Remember whether the user has interacted
# with the game during this application session.
static var audio_unlocked: bool = false


# =====================================
# GAME REFERENCES
# =====================================

var main
var player
var sfx

var ui: CanvasLayer

var initialized: bool = false

var previous_state: int = -1
var previous_level: int = 0
var previous_ammo: int = 25

var previous_reloading: bool = false
var previous_sound_enabled: bool = true

var starting_best_score: int = 0

var achievement_delay: float = -1.0


# =====================================
# MUSIC REFERENCES
# =====================================

var menu_music: AudioStreamPlayer
var gameplay_music: AudioStreamPlayer

var menu_gain: float = 0.0
var gameplay_gain: float = 0.0

var music_started: bool = false

var last_hover_time: int = -1000


# =====================================
# SETTINGS INTERFACE
# =====================================

var settings_layer: CanvasLayer

var settings_overlay: Control

var settings_button: Button

var volume_sliders: Dictionary = {}
var volume_labels: Dictionary = {}

var settings_open: bool = false


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	process_mode = Node.PROCESS_MODE_ALWAYS

	call_deferred("_initialize")


func _initialize():

	process_mode = Node.PROCESS_MODE_ALWAYS

	main = get_parent()

	player = main.get_node("Player")

	sfx = main.get_node_or_null("SoundEffects")

	ui = main.get_node("UI")

	if sfx == null:

		push_error("AudioManager: SoundEffects node missing")

		return

	previous_ammo = int(player.current_ammo)

	previous_reloading = bool(player.is_reloading)

	previous_level = int(main.get_difficulty())

	previous_sound_enabled = bool(
		main.sound_enabled
	)

	starting_best_score = int(
		main.best_score
	)

	create_music_players()

	create_settings_interface()

	add_settings_menu_button()

	# Automatically detect existing and future buttons.
	connect_existing_buttons(ui)

	connect_existing_buttons(settings_layer)

	get_tree().node_added.connect(
		_on_node_added
	)

	initialized = true

	if audio_unlocked:
		start_music()

	print("Retro Strike AudioManager initialized")


# =====================================
# FRAME UPDATE
# =====================================

func _process(delta: float):

	if not initialized:
		return

	var current_state := int(main.state)

	check_state_change(current_state)

	check_sound_toggle()

	if current_state == STATE_PLAYING:

		check_ammunition()

		check_difficulty()

	if achievement_delay >= 0.0:

		if current_state != STATE_GAME_OVER:

			achievement_delay = -1.0

		else:

			achievement_delay -= delta

			if achievement_delay <= 0.0:

				achievement_delay = -1.0

				play_sound("high_score")

	update_music(delta, current_state)

	# Settings are only intended for the
	# main menu and pause menu.
	if settings_open:

		if current_state != STATE_MENU \
		and current_state != STATE_PAUSED:

			close_settings()


# =====================================
# USER INPUT
# =====================================

func _input(event):

	if not initialized:
		return

	# Browsers normally require user interaction
	# before allowing audio playback.
	var interaction: bool = false

	if event is InputEventMouseButton:

		interaction = event.pressed

	elif event is InputEventKey:

		interaction = event.pressed and not event.echo

	elif event is InputEventScreenTouch:

		interaction = event.pressed

	if interaction and not audio_unlocked:

		audio_unlocked = true

		start_music()

	if event is InputEventKey:

		if not event.pressed or event.echo:
			return

		if event.keycode == KEY_F10:

			if settings_open:

				close_settings()

			elif int(main.state) in [
				STATE_MENU,
				STATE_PAUSED
			]:

				open_settings()

			get_viewport().set_input_as_handled()

		elif event.keycode == KEY_ESCAPE:

			if settings_open:

				close_settings()

				get_viewport().set_input_as_handled()


# =====================================
# GAME STATE SOUND EFFECTS
# =====================================

func check_state_change(current_state: int):

	if current_state == previous_state:
		return

	var old_state := previous_state

	previous_state = current_state

	match current_state:

		STATE_MENU:

			previous_ammo = int(
				player.current_ammo
			)

			previous_reloading = bool(
				player.is_reloading
			)

			previous_level = int(
				main.get_difficulty()
			)

			starting_best_score = int(
				main.best_score
			)

		STATE_PLAYING:

			if old_state == STATE_MENU \
			or old_state == -1:

				previous_ammo = int(
					player.current_ammo
				)

				previous_reloading = bool(
					player.is_reloading
				)

				previous_level = int(
					main.get_difficulty()
				)

				starting_best_score = int(
					main.best_score
				)

				play_sound("game_start")

			elif old_state == STATE_PAUSED:

				play_sound("resume")

		STATE_PAUSED:

			if old_state == STATE_PLAYING:

				play_sound("pause")

		STATE_GAME_OVER:

			play_sound("game_over")

			# Play achievement sound after the
			# Game Over melody finishes.
			if int(main.score) > starting_best_score:

				achievement_delay = 1.50


# =====================================
# AMMUNITION SOUND EFFECTS
# =====================================

func check_ammunition():

	var current_ammo := int(
		player.current_ammo
	)

	var is_reloading := bool(
		player.is_reloading
	)

	# Warn once when ammunition reaches 5.
	if previous_ammo > 5 and current_ammo <= 5:

		if current_ammo > 0:

			play_sound("low_ammo")

	# Reload begins.
	if is_reloading and not previous_reloading:

		play_sound("reload")

	# Reload completes.
	elif previous_reloading and not is_reloading:

		play_sound("reload_complete")

	previous_ammo = current_ammo

	previous_reloading = is_reloading


# =====================================
# DIFFICULTY SOUND
# =====================================

func check_difficulty():

	var current_level := int(
		main.get_difficulty()
	)

	if current_level > previous_level:

		play_sound("level_up")

	previous_level = current_level


# =====================================
# SOUND ON / OFF
# =====================================

func check_sound_toggle():

	var enabled := bool(
		main.sound_enabled
	)

	if enabled == previous_sound_enabled:
		return

	previous_sound_enabled = enabled

	if not enabled:

		sfx.stop_all_effects()

		menu_music.volume_db = -80.0
		gameplay_music.volume_db = -80.0

		menu_gain = 0.0
		gameplay_gain = 0.0

	else:

		play_sound("click")


func play_sound(effect_name: String):

	if not initialized:
		return

	if not audio_unlocked:
		return

	if not bool(main.sound_enabled):
		return

	if is_instance_valid(sfx):

		sfx.play_effect(effect_name)


# =====================================
# AUTOMATIC BUTTON SOUND EFFECTS
# =====================================

func connect_existing_buttons(node: Node):

	if node is Button:

		connect_button(node)

	for child in node.get_children():

		connect_existing_buttons(child)


func _on_node_added(node: Node):

	if not initialized:
		return

	if node is Button:

		if main.is_ancestor_of(node):

			call_deferred(
				"connect_button",
				node
			)


func connect_button(button: Button):

	if not is_instance_valid(button):
		return

	if button.is_queued_for_deletion():
		return

	if button.has_meta("retro_audio_connected"):
		return

	button.set_meta(
		"retro_audio_connected",
		true
	)

	button.mouse_entered.connect(
		_on_button_hover.bind(button)
	)

	button.button_down.connect(
		_on_button_click.bind(button)
	)


func _on_button_hover(button: Button):

	if not button_sounds_enabled:
		return

	if button.disabled:
		return

	var current_time := Time.get_ticks_msec()

	# Prevent excessive hover sounds.
	if current_time - last_hover_time < 90:
		return

	last_hover_time = current_time

	play_sound("hover")


func _on_button_click(button: Button):

	if not button_sounds_enabled:
		return

	if button.disabled:
		return

	play_sound("click")


# =====================================
# BACKGROUND MUSIC PLAYERS
# =====================================

func create_music_players():

	menu_music = AudioStreamPlayer.new()

	menu_music.name = "MenuMusic"

	menu_music.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	menu_music.volume_db = -80.0

	add_child(menu_music)

	gameplay_music = AudioStreamPlayer.new()

	gameplay_music.name = "GameplayMusic"

	gameplay_music.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	gameplay_music.volume_db = -80.0

	add_child(gameplay_music)

	# Generate original looping music.
	# Reuse it when the scene restarts.
	if not music_cache.has("menu"):

		music_cache["menu"] = generate_music(
			false
		)

	if not music_cache.has("gameplay"):

		music_cache["gameplay"] = generate_music(
			true
		)

	menu_music.stream = music_cache["menu"]

	gameplay_music.stream = music_cache["gameplay"]


func start_music():

	if music_started:
		return

	if not music_enabled:
		return

	music_started = true

	menu_music.play()

	gameplay_music.play()


# =====================================
# MUSIC TRANSITIONS
# =====================================

func update_music(
	delta: float,
	current_state: int
):

	if not audio_unlocked:
		return

	if not music_started and music_enabled:

		start_music()

	var menu_target: float = 0.0

	var gameplay_target: float = 0.0

	var enabled := (
		bool(main.sound_enabled)
		and music_enabled
	)

	var base_volume: float = (
		float(sfx.master_volume)
		* float(sfx.music_volume)
	)

	if enabled:

		match current_state:

			STATE_MENU:

				menu_target = base_volume

			STATE_PLAYING:

				gameplay_target = base_volume

			STATE_PAUSED:

				# Softer music during pause.
				gameplay_target = (
					base_volume * 0.35
				)

			STATE_GAME_OVER:

				# Leave room for the Game Over
				# and high-score sound effects.
				menu_target = (
					base_volume * 0.18
				)

	menu_gain = move_toward(
		menu_gain,
		menu_target,
		delta * music_fade_speed
	)

	gameplay_gain = move_toward(
		gameplay_gain,
		gameplay_target,
		delta * music_fade_speed
	)

	menu_music.volume_db = linear_to_db(
		maxf(menu_gain, 0.0001)
	)

	gameplay_music.volume_db = linear_to_db(
		maxf(gameplay_gain, 0.0001)
	)


# =====================================
# ORIGINAL PROCEDURAL MUSIC
# =====================================

func generate_music(
	is_gameplay: bool
) -> AudioStreamWAV:

	var bpm: float = 88.0

	if is_gameplay:
		bpm = 132.0

	var beat_duration := 60.0 / bpm

	var total_beats: int = 16

	var duration := (
		beat_duration * total_beats
	)

	var sample_count := int(
		duration * SAMPLE_RATE
	)

	var data := PackedByteArray()

	data.resize(sample_count * 2)

	# Original minor-key chord progression.
	var chords := [
		[57, 60, 64, 69],
		[53, 57, 60, 65],
		[60, 64, 67, 72],
		[55, 59, 62, 67]
	]

	var bass_notes := [
		33, 29, 36, 31
	]

	# Precompute frequencies.
	var chord_frequencies: Array = []

	var bass_frequencies: Array = []

	for chord in chords:

		var frequencies: Array[float] = []

		for note in chord:

			frequencies.append(
				midi_frequency(int(note))
			)

		chord_frequencies.append(frequencies)

	for note in bass_notes:

		bass_frequencies.append(
			midi_frequency(int(note))
		)

	var music_rng := RandomNumberGenerator.new()

	if is_gameplay:

		music_rng.seed = 7261

	else:

		music_rng.seed = 4197

	var noise_filtered: float = 0.0

	for i in range(sample_count):

		var t := float(i) / SAMPLE_RATE

		var beat := t / beat_duration

		var bar_index := (
			floori(beat / 4.0) % 4
		)

		var local_beat := fmod(
			t,
			beat_duration
		)

		var local_bar := fmod(
			t,
			beat_duration * 4.0
		)

		var beat_index := floori(beat)

		var sample: float = 0.0

		var frequencies: Array = (
			chord_frequencies[bar_index]
		)

		# -----------------------------
		# ATMOSPHERIC SYNTH PAD
		# -----------------------------

		var pad: float = 0.0

		for frequency in frequencies:

			var f: float = float(frequency)

			var phase := TAU * f * local_bar

			pad += (
				sin(phase)
				+ sin(phase * 1.003) * 0.35
				+ sin(phase * 2.0) * 0.08
			)

		pad /= 4.0

		var pad_attack := minf(
			local_bar / 0.25,
			1.0
		)

		var pad_release := minf(
			(beat_duration * 4.0 - local_bar) / 0.30,
			1.0
		)

		pad *= pad_attack * pad_release

		# -----------------------------
		# RETRO SYNTH BASS
		# -----------------------------

		var bass_frequency: float = float(
			bass_frequencies[bar_index]
		)

		var bass_phase := (
			TAU * bass_frequency * local_beat
		)

		var bass := (
			sin(bass_phase) * 0.75
			+ sin(bass_phase * 2.0) * 0.18
			+ sin(bass_phase * 3.0) * 0.07
		)

		var bass_envelope := (
			minf(local_beat / 0.015, 1.0)
			* exp(-local_beat * 5.0)
			* minf(
				(beat_duration - local_beat) / 0.04,
				1.0
			)
		)

		bass *= bass_envelope

		# -----------------------------
		# ARPEGGIATOR
		# -----------------------------

		var arp_duration := (
			beat_duration / 2.0
		)

		if is_gameplay:

			arp_duration = beat_duration / 4.0

		var arp_index := (
			floori(t / arp_duration) % 4
		)

		var arp_time := fmod(
			t,
			arp_duration
		)

		var arp_frequency: float = (
			float(frequencies[arp_index]) * 2.0
		)

		var arp_phase := (
			TAU * arp_frequency * arp_time
		)

		var arp := (
			sin(arp_phase) * 0.8
			+ sin(arp_phase * 2.0) * 0.2
		)

		arp *= (
			minf(arp_time / 0.008, 1.0)
			* exp(-arp_time * 8.0)
			* minf(
				(arp_duration - arp_time) / 0.02,
				1.0
			)
		)

		# -----------------------------
		# ELECTRONIC PERCUSSION
		# -----------------------------

		var kick: float = 0.0

		var snare: float = 0.0

		var hi_hat: float = 0.0

		var noise := music_rng.randf_range(
			-1.0, 1.0
		)

		noise_filtered = lerpf(
			noise_filtered,
			noise,
			0.12
		)

		if is_gameplay:

			# Bass drum.
			if local_beat < 0.20:

				var kick_phase := (
					TAU * (
						95.0 * local_beat
						- 140.0 * local_beat * local_beat
					)
				)

				kick = (
					sin(kick_phase)
					* exp(-local_beat * 20.0)
				)

			# Snare on alternating beats.
			if beat_index % 2 == 1:

				snare = (
					noise * exp(-local_beat * 22.0)
				)

			var hat_time := fmod(
				t,
				beat_duration / 2.0
			)

			hi_hat = (
				(noise - noise_filtered)
				* exp(-hat_time * 45.0)
			)

		# -----------------------------
		# FINAL MUSIC MIX
		# -----------------------------

		if is_gameplay:

			sample = (
				pad * 0.16
				+ bass * 0.23
				+ arp * 0.14
				+ kick * 0.28
				+ snare * 0.09
				+ hi_hat * 0.055
			)

		else:

			sample = (
				pad * 0.30
				+ bass * 0.12
				+ arp * 0.09
			)

		# Smooth loop boundaries.
		var loop_attack := minf(
			t / 0.025,
			1.0
		)

		var loop_release := minf(
			(duration - t) / 0.025,
			1.0
		)

		sample *= (
			loop_attack * loop_release
		)

		sample = tanh(sample)

		var pcm := int(
			clampf(sample, -1.0, 1.0)
			* 32767.0
		)

		data.encode_s16(
			i * 2,
			pcm
		)

	var stream := AudioStreamWAV.new()

	stream.format = (
		AudioStreamWAV.FORMAT_16_BITS
	)

	stream.mix_rate = SAMPLE_RATE

	stream.stereo = false

	stream.data = data

	stream.loop_mode = (
		AudioStreamWAV.LOOP_FORWARD
	)

	stream.loop_begin = 0

	stream.loop_end = sample_count

	return stream


func midi_frequency(note: int) -> float:

	return 440.0 * pow(
		2.0,
		float(note - 69) / 12.0
	)


# =====================================
# AUDIO SETTINGS MENU BUTTON
# =====================================

func add_settings_menu_button():

	var sound_button = main.get(
		"menu_sound_button"
	)

	if sound_button == null:
		return

	var parent = sound_button.get_parent()

	if parent == null:
		return

	settings_button = make_button(
		"AUDIO SETTINGS",
		false
	)

	settings_button.custom_minimum_size = (
		Vector2(0.0, 34.0)
	)

	settings_button.tooltip_text = (
		"Audio Settings (F10)"
	)

	parent.add_child(settings_button)

	parent.move_child(
		settings_button,
		sound_button.get_index() + 1
	)

	settings_button.pressed.connect(
		open_settings
	)


# =====================================
# CREATE AUDIO SETTINGS INTERFACE
# =====================================

func create_settings_interface():

	# Separate CanvasLayer avoids conflicts
	# with the existing Game Over and menu UI.
	settings_layer = CanvasLayer.new()

	settings_layer.name = "AudioSettingsLayer"

	settings_layer.layer = 100

	settings_layer.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	add_child(settings_layer)

	settings_overlay = Control.new()

	settings_overlay.mouse_filter = (
		Control.MOUSE_FILTER_STOP
	)

	settings_overlay.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	settings_layer.add_child(
		settings_overlay
	)

	settings_overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Dark background.
	var dim := ColorRect.new()

	dim.color = Color(
		0.0, 0.0, 0.025, 0.88
	)

	dim.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	settings_overlay.add_child(dim)

	dim.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	var center := CenterContainer.new()

	settings_overlay.add_child(center)

	center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Settings panel.
	var panel := PanelContainer.new()

	panel.custom_minimum_size = Vector2(
		450.0, 0.0
	)

	var style := make_style(
		Color("#0B1527"),
		Color("#385E7C"),
		2,
		10
	)

	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 20.0
	style.content_margin_bottom = 20.0

	panel.add_theme_stylebox_override(
		"panel",
		style
	)

	center.add_child(panel)

	var content := VBoxContainer.new()

	content.add_theme_constant_override(
		"separation",
		12
	)

	panel.add_child(content)

	var heading := make_label(
		"AUDIO SETTINGS",
		28,
		CYAN
	)

	content.add_child(heading)

	var subtitle := make_label(
		"Customize your arcade experience",
		13,
		MUTED
	)

	content.add_child(subtitle)

	content.add_child(HSeparator.new())

	# Volume sliders.
	create_volume_row(
		content,
		"Master Volume",
		"master"
	)

	create_volume_row(
		content,
		"Background Music",
		"music"
	)

	create_volume_row(
		content,
		"Sound Effects",
		"effects"
	)

	create_volume_row(
		content,
		"Interface Sounds",
		"interface"
	)

	content.add_child(HSeparator.new())

	# Preview button.
	var preview := make_button(
		"TEST SOUND",
		false
	)

	preview.custom_minimum_size = (
		Vector2(0.0, 34.0)
	)

	content.add_child(preview)

	preview.pressed.connect(
		_test_sound
	)

	# Reset and Apply buttons.
	var buttons := HBoxContainer.new()

	buttons.add_theme_constant_override(
		"separation",
		10
	)

	content.add_child(buttons)

	var reset := make_button(
		"RESET DEFAULTS",
		false
	)

	reset.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	reset.custom_minimum_size = (
		Vector2(0.0, 40.0)
	)

	buttons.add_child(reset)

	reset.pressed.connect(
		reset_audio_settings
	)

	var apply := make_button(
		"SAVE & CLOSE",
		true
	)

	apply.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	apply.custom_minimum_size = (
		Vector2(0.0, 40.0)
	)

	buttons.add_child(apply)

	apply.pressed.connect(
		close_settings
	)

	var hint := make_label(
		"F10 - Close Settings",
		11,
		MUTED
	)

	content.add_child(hint)

	settings_overlay.hide()


# =====================================
# CREATE VOLUME SLIDERS
# =====================================

func create_volume_row(
	parent: VBoxContainer,
	title_text: String,
	category: String
):

	var row := VBoxContainer.new()

	row.add_theme_constant_override(
		"separation",
		4
	)

	parent.add_child(row)

	var heading := HBoxContainer.new()

	row.add_child(heading)

	var label := make_label(
		title_text,
		15,
		WHITE
	)

	label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT
	)

	label.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	heading.add_child(label)

	var value_label := make_label(
		"0%",
		15,
		CYAN
	)

	value_label.custom_minimum_size.x = 45.0

	value_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_RIGHT
	)

	heading.add_child(value_label)

	volume_labels[category] = value_label

	var slider := HSlider.new()

	slider.min_value = 0.0

	slider.max_value = 1.0

	slider.step = 0.05

	slider.custom_minimum_size.y = 20.0

	slider.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	row.add_child(slider)

	volume_sliders[category] = slider

	slider.value_changed.connect(
		_on_volume_changed.bind(category)
	)


# =====================================
# OPEN / CLOSE SETTINGS
# =====================================

func open_settings():

	if settings_open:
		return

	if int(main.state) not in [
		STATE_MENU,
		STATE_PAUSED
	]:
		return

	settings_open = true

	refresh_sliders()

	settings_overlay.show()


func close_settings():

	if not settings_open:
		return

	settings_open = false

	settings_overlay.hide()

	sfx.save_audio_settings()


# =====================================
# VOLUME UPDATE
# =====================================

func _on_volume_changed(
	value: float,
	category: String
):

	match category:

		"master":

			sfx.master_volume = value

		"music":

			sfx.music_volume = value

		"effects":

			sfx.effects_volume = value

		"interface":

			sfx.interface_volume = value

	if volume_labels.has(category):

		volume_labels[category].text = (
			str(int(round(value * 100.0)))
			+ "%"
		)


func refresh_sliders():

	var values := {
		"master": float(sfx.master_volume),
		"music": float(sfx.music_volume),
		"effects": float(sfx.effects_volume),
		"interface": float(sfx.interface_volume)
	}

	for category in values:

		if volume_sliders.has(category):

			var value: float = float(
				values[category]
			)

			volume_sliders[category].set_value_no_signal(
				value
			)

			volume_labels[category].text = (
				str(int(round(value * 100.0)))
				+ "%"
			)


func reset_audio_settings():

	sfx.master_volume = 0.80

	sfx.music_volume = 0.30

	sfx.effects_volume = 0.75

	sfx.interface_volume = 0.45

	refresh_sliders()

	play_sound("click")


func _test_sound():

	play_sound("shoot")


# =====================================
# UI DESIGN HELPERS
# =====================================

func make_label(
	label_text: String,
	font_size: int,
	font_color: Color
) -> Label:

	var label := Label.new()

	label.text = label_text

	label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	label.add_theme_font_size_override(
		"font_size",
		font_size
	)

	label.add_theme_color_override(
		"font_color",
		font_color
	)

	return label


func make_button(
	button_text: String,
	primary: bool
) -> Button:

	var button := Button.new()

	button.text = button_text

	button.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	button.focus_mode = Control.FOCUS_NONE

	button.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND
	)

	button.add_theme_font_size_override(
		"font_size",
		15
	)

	button.add_theme_color_override(
		"font_color",
		WHITE
	)

	var normal_color := Color("#172539")

	if primary:

		normal_color = Color("#176383")

	button.add_theme_stylebox_override(
		"normal",
		make_style(
			normal_color,
			Color("#4F9BBB"),
			1,
			6
		)
	)

	button.add_theme_stylebox_override(
		"hover",
		make_style(
			Color("#237CA0"),
			Color("#78E6FF"),
			1,
			6
		)
	)

	button.add_theme_stylebox_override(
		"pressed",
		make_style(
			Color("#103B53"),
			Color("#78E6FF"),
			1,
			6
		)
	)

	return button


func make_style(
	background_color: Color,
	border_color: Color,
	border_width: int,
	corner_radius: int
) -> StyleBoxFlat:

	var style := StyleBoxFlat.new()

	style.bg_color = background_color

	style.border_color = border_color

	style.set_border_width_all(
		border_width
	)

	style.set_corner_radius_all(
		corner_radius
	)

	return style
