
extends Node

# =====================================
# SOUND LIBRARY CONFIGURATION
# =====================================

@export_group("Sound Library")

@export var panel_width: float = 700.0
@export var panel_height: float = 440.0

@export_range(0.0, 1.0, 0.05)
var preview_volume: float = 0.45

const STATE_MENU = 0
const STATE_PAUSED = 2

const CYAN = Color("#9EEAFF")
const WHITE = Color("#EFFAFF")
const MUTED = Color("#8CA7C4")
const GOLD = Color("#FFD66A")

const PREVIEW_BUS = "RetroStrikePreview"
const SPECTRUM_INTERVAL = 1.0 / 30.0


# =====================================
# MUSIC TRACKS
# =====================================

const MUSIC_TRACKS = [
	{
		"id": "menu",
		"name": "Deep Space",
		"description": "Atmospheric main menu soundtrack",
		"category": "AMBIENT",
		"bpm": "88 BPM"
	},
	{
		"id": "gameplay",
		"name": "Galactic Assault",
		"description": "Energetic arcade combat soundtrack",
		"category": "SYNTHWAVE",
		"bpm": "132 BPM"
	}
]


# =====================================
# SOUND EFFECTS
# =====================================

const SOUND_TRACKS = [
	["shoot", "Plasma Laser", "Spaceship weapon"],
	["hit", "Enemy Impact", "Successful enemy hit"],
	["explosion", "Cinematic Explosion", "Enemy destruction"],
	["player_damage", "Player Damage", "Spaceship impact"],
	["reload", "Energy Recharge", "Ammunition reloading"],
	["reload_complete", "Reload Complete", "Weapon ready"],
	["low_ammo", "Low Ammo Warning", "Ammunition alert"],
	["level_up", "Difficulty Increase", "Next difficulty level"],
	["game_start", "Mission Launch", "Start of gameplay"],
	["pause", "Pause", "Gameplay paused"],
	["resume", "Resume", "Gameplay resumed"],
	["hover", "Button Hover", "Interface feedback"],
	["click", "Button Click", "Interface selection"],
	["game_over", "Mission Failed", "End of gameplay"],
	["high_score", "New High Score", "Achievement reward"]
]


# =====================================
# GAME REFERENCES
# =====================================

var main
var audio_manager
var sound_effects

var initialized: bool = false
var library_open: bool = false

var previous_music_enabled: bool = true

var selected_category: String = "music"
var selected_track: String = ""
var selected_name: String = ""
var selected_description: String = ""


# =====================================
# AUDIO REFERENCES
# =====================================

var preview_player: AudioStreamPlayer

var spectrum_analyzer: AudioEffectSpectrumAnalyzerInstance

var owns_preview_bus: bool = false

var loop_music: bool = true
var track_duration: float = 0.0
var paused: bool = false

var spectrum_update_timer: float = 0.0

var spectrum_frequency_ranges: Array[Vector2] = []


# =====================================
# INTERFACE REFERENCES
# =====================================

var library_layer: CanvasLayer
var overlay: Control
var library_panel: PanelContainer

var library_button: Button
var music_button: Button
var effects_button: Button

var track_list: VBoxContainer
var track_scroll: ScrollContainer

var now_playing_label: Label
var description_label: Label
var status_label: Label
var time_label: Label

var progress_bar: ProgressBar

var play_button: Button
var stop_button: Button
var loop_button: Button

var volume_slider: HSlider
var volume_label: Label

var spectrum_container: HBoxContainer

var spectrum_bars: Array[ColorRect] = []
var spectrum_values: Array[float] = []

var track_buttons: Dictionary = {}


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	process_mode = Node.PROCESS_MODE_ALWAYS

	call_deferred("_initialize")


func _initialize():

	process_mode = Node.PROCESS_MODE_ALWAYS

	main = get_parent()

	audio_manager = main.get_node_or_null("AudioManager")

	sound_effects = main.get_node_or_null("SoundEffects")

	if not is_instance_valid(audio_manager):

		push_error("SoundLibrary: AudioManager node missing")

		return

	if not is_instance_valid(sound_effects):

		push_error("SoundLibrary: SoundEffects node missing")

		return

	create_preview_audio()

	create_library_interface()

	add_menu_button()

	get_viewport().size_changed.connect(_resize_interface)

	initialized = true

	refresh_track_list()

	update_controls()

	print("Retro Strike Milestone 6 Sound Library initialized")


# =====================================
# PREVIEW AUDIO PLAYER
# =====================================

func create_preview_audio():

	preview_player = AudioStreamPlayer.new()

	preview_player.name = "LibraryPreviewPlayer"

	preview_player.process_mode = Node.PROCESS_MODE_ALWAYS

	# Use Stream playback on Web exports.
	# This allows audio bus processing and
	# improves support for generated WAV audio.
	if OS.has_feature("web"):

		preview_player.playback_type = (
			AudioServer.PLAYBACK_TYPE_STREAM
		)

	add_child(preview_player)

	# Dedicated audio bus for visualization.
	var bus_index := AudioServer.get_bus_index(PREVIEW_BUS)

	if bus_index == -1:

		AudioServer.add_bus()

		bus_index = AudioServer.bus_count - 1

		AudioServer.set_bus_name(bus_index, PREVIEW_BUS)

		AudioServer.set_bus_send(bus_index, "Master")

		owns_preview_bus = true

		var analyzer_effect := AudioEffectSpectrumAnalyzer.new()

		analyzer_effect.fft_size = (
			AudioEffectSpectrumAnalyzer.FFT_SIZE_1024
		)

		AudioServer.add_bus_effect(
			bus_index,
			analyzer_effect
		)

	preview_player.bus = PREVIEW_BUS

	# Find the spectrum analyzer instance.
	for effect_index in range(
		AudioServer.get_bus_effect_count(bus_index)
	):

		var effect_instance = AudioServer.get_bus_effect_instance(
			bus_index,
			effect_index
		)

		if effect_instance is AudioEffectSpectrumAnalyzerInstance:

			spectrum_analyzer = effect_instance

			break

	preview_player.finished.connect(_on_preview_finished)

	update_preview_volume()


# =====================================
# FRAME UPDATE
# =====================================

func _process(delta: float):

	if not initialized or not library_open:

		return

	# The library is only available from
	# the main menu and pause menu.
	if int(main.state) not in [STATE_MENU, STATE_PAUSED]:

		close_library()

		return

	silence_background_music()

	update_preview_volume()

	update_playback_progress()

	# Update the spectrum at approximately 30 FPS
	# instead of every rendered frame.
	spectrum_update_timer += delta

	if spectrum_update_timer >= SPECTRUM_INTERVAL:

		update_spectrum(spectrum_update_timer)

		spectrum_update_timer = 0.0


# =====================================
# KEYBOARD SHORTCUTS
# =====================================

func _input(event):

	if not initialized or not library_open:

		return

	if event is InputEventKey:

		if not event.pressed or event.echo:

			return

		match event.keycode:

			KEY_ESCAPE:

				close_library()

				get_viewport().set_input_as_handled()

			KEY_SPACE:

				toggle_playback()

				get_viewport().set_input_as_handled()


# =====================================
# AUDIO ACTIVATION
# =====================================

func activate_audio():

	if not is_instance_valid(audio_manager):

		return

	if audio_manager.has_method("unlock_audio"):

		audio_manager.unlock_audio()


# =====================================
# ADD SOUND LIBRARY BUTTON
# =====================================

func add_menu_button():

	var sound_button = main.get("menu_sound_button")

	if not is_instance_valid(sound_button):

		push_warning("SoundLibrary: Menu sound button missing")

		return

	var button_parent = sound_button.get_parent()

	if button_parent == null:

		return

	library_button = make_button(
		"SOUND LIBRARY",
		false
	)

	library_button.name = "SoundLibraryButton"

	library_button.custom_minimum_size = Vector2(
		0.0,
		34.0
	)

	library_button.tooltip_text = (
		"Listen to music and sound effects"
	)

	button_parent.add_child(library_button)

	var insert_index: int = sound_button.get_index() + 1

	var settings_button = audio_manager.get("settings_button")

	if is_instance_valid(settings_button):

		insert_index = settings_button.get_index() + 1

	button_parent.move_child(
		library_button,
		insert_index
	)

	library_button.pressed.connect(open_library)

	# Milestone6Controller hides this original
	# button and provides the new Settings entry.


# =====================================
# CREATE SOUND LIBRARY INTERFACE
# =====================================

func create_library_interface():

	# Independent CanvasLayer for the library.
	library_layer = CanvasLayer.new()

	library_layer.name = "SoundLibraryLayer"

	library_layer.layer = 110

	library_layer.process_mode = Node.PROCESS_MODE_ALWAYS

	add_child(library_layer)

	overlay = Control.new()

	overlay.name = "SoundLibraryOverlay"

	overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	overlay.process_mode = Node.PROCESS_MODE_ALWAYS

	library_layer.add_child(overlay)

	overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Darkened background.
	var dim := ColorRect.new()

	dim.color = Color(
		0.005,
		0.01,
		0.035,
		0.92
	)

	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE

	overlay.add_child(dim)

	dim.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Centered main panel.
	var center := CenterContainer.new()

	overlay.add_child(center)

	center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	library_panel = PanelContainer.new()

	library_panel.custom_minimum_size = Vector2(
		panel_width,
		panel_height
	)

	var panel_style := make_style(
		Color("#0B1527"),
		Color("#385E7C"),
		2,
		12
	)

	panel_style.content_margin_left = 20.0
	panel_style.content_margin_right = 20.0
	panel_style.content_margin_top = 16.0
	panel_style.content_margin_bottom = 16.0

	panel_style.shadow_color = Color(
		0.0,
		0.0,
		0.0,
		0.6
	)

	panel_style.shadow_size = 12

	library_panel.add_theme_stylebox_override(
		"panel",
		panel_style
	)

	center.add_child(library_panel)

	var content := VBoxContainer.new()

	content.add_theme_constant_override(
		"separation",
		10
	)

	library_panel.add_child(content)

	create_header(content)

	create_category_buttons(content)

	content.add_child(HSeparator.new())

	create_library_body(content)

	content.add_child(HSeparator.new())

	create_footer(content)

	content.minimum_size_changed.connect(_resize_interface)

	overlay.hide()


# =====================================
# HEADER
# =====================================

func create_header(parent: VBoxContainer):

	var heading := make_label(
		"SOUND LIBRARY",
		30,
		CYAN
	)

	parent.add_child(heading)

	var subtitle := make_label(
		"Explore the sounds of the galaxy",
		14,
		MUTED
	)

	parent.add_child(subtitle)


# =====================================
# CATEGORY BUTTONS
# =====================================

func create_category_buttons(parent: VBoxContainer):

	var row := HBoxContainer.new()

	row.add_theme_constant_override(
		"separation",
		8
	)

	parent.add_child(row)

	music_button = make_button(
		"MUSIC (2)",
		true
	)

	music_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	music_button.custom_minimum_size.y = 40.0

	row.add_child(music_button)

	music_button.pressed.connect(_select_music)

	effects_button = make_button(
		"SOUND EFFECTS (15)",
		false
	)

	effects_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	effects_button.custom_minimum_size.y = 40.0

	row.add_child(effects_button)

	effects_button.pressed.connect(_select_effects)


# =====================================
# MAIN TWO-COLUMN LAYOUT
# =====================================

func create_library_body(parent: VBoxContainer):

	var body := HBoxContainer.new()

	body.add_theme_constant_override(
		"separation",
		14
	)

	body.size_flags_vertical = Control.SIZE_EXPAND_FILL

	parent.add_child(body)

	create_track_list(body)

	create_playback_panel(body)


# =====================================
# SCROLLABLE TRACK LIST
# =====================================

func create_track_list(parent: HBoxContainer):

	var left_panel := PanelContainer.new()

	left_panel.custom_minimum_size = Vector2(
		270.0,
		240.0
	)

	left_panel.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	left_panel.size_flags_stretch_ratio = 1.0

	var style := make_style(
		Color("#0D192B"),
		Color("#29435C"),
		1,
		8
	)

	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0

	left_panel.add_theme_stylebox_override(
		"panel",
		style
	)

	parent.add_child(left_panel)

	var content := VBoxContainer.new()

	left_panel.add_child(content)

	var heading := make_label(
		"TRACK COLLECTION",
		12,
		MUTED
	)

	content.add_child(heading)

	track_scroll = ScrollContainer.new()

	track_scroll.horizontal_scroll_mode = (
		ScrollContainer.SCROLL_MODE_DISABLED
	)

	track_scroll.size_flags_vertical = (
		Control.SIZE_EXPAND_FILL
	)

	track_scroll.follow_focus = true

	content.add_child(track_scroll)

	track_list = VBoxContainer.new()

	track_list.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	track_list.add_theme_constant_override(
		"separation",
		6
	)

	track_scroll.add_child(track_list)


# =====================================
# PLAYBACK PANEL
# =====================================

func create_playback_panel(parent: HBoxContainer):

	var right_panel := PanelContainer.new()

	right_panel.custom_minimum_size = Vector2(
		285.0,
		240.0
	)

	right_panel.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	right_panel.size_flags_stretch_ratio = 1.0

	var style := make_style(
		Color("#101F33"),
		Color("#416582"),
		1,
		8
	)

	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0

	right_panel.add_theme_stylebox_override(
		"panel",
		style
	)

	parent.add_child(right_panel)

	var content := VBoxContainer.new()

	content.add_theme_constant_override(
		"separation",
		8
	)

	right_panel.add_child(content)

	var caption := make_label(
		"NOW PLAYING",
		11,
		MUTED
	)

	content.add_child(caption)

	now_playing_label = make_label(
		"SELECT A TRACK",
		22,
		CYAN
	)

	now_playing_label.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	content.add_child(now_playing_label)

	description_label = make_label(
		"Choose music or a sound effect",
		12,
		MUTED
	)

	description_label.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	content.add_child(description_label)

	create_spectrum(content)

	status_label = make_label(
		"READY",
		12,
		GOLD
	)

	status_label.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	content.add_child(status_label)

	create_progress_bar(content)

	create_playback_buttons(content)

	create_volume_control(content)


# =====================================
# AUDIO SPECTRUM VISUALIZER
# =====================================

func create_spectrum(parent: VBoxContainer):

	var background := PanelContainer.new()

	background.custom_minimum_size.y = 62.0

	var style := make_style(
		Color("#080F1E"),
		Color("#29435C"),
		1,
		6
	)

	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0

	background.add_theme_stylebox_override(
		"panel",
		style
	)

	parent.add_child(background)

	spectrum_container = HBoxContainer.new()

	spectrum_container.alignment = (
		BoxContainer.ALIGNMENT_CENTER
	)

	spectrum_container.add_theme_constant_override(
		"separation",
		3
	)

	background.add_child(spectrum_container)

	var bar_count: int = 24

	for i in range(bar_count):

		var column := Control.new()

		column.custom_minimum_size = Vector2(
			5.0,
			48.0
		)

		column.size_flags_horizontal = (
			Control.SIZE_EXPAND_FILL
		)

		column.mouse_filter = Control.MOUSE_FILTER_IGNORE

		spectrum_container.add_child(column)

		var bar := ColorRect.new()

		bar.color = Color("#45C9E8")

		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

		column.add_child(bar)

		bar.set_anchors_and_offsets_preset(
			Control.PRESET_BOTTOM_WIDE
		)

		bar.offset_top = -3.0
		bar.offset_bottom = 0.0

		spectrum_bars.append(bar)

		spectrum_values.append(0.0)

		# Precompute the frequency range of each bar.
		var frequency_start := 60.0 * pow(
			8000.0 / 60.0,
			float(i) / float(bar_count)
		)

		var frequency_end := 60.0 * pow(
			8000.0 / 60.0,
			float(i + 1) / float(bar_count)
		)

		spectrum_frequency_ranges.append(
			Vector2(
				frequency_start,
				frequency_end
			)
		)


# =====================================
# UPDATE SPECTRUM
# =====================================

func update_spectrum(delta: float):

	if not is_instance_valid(preview_player):

		return

	var active := (
		preview_player.playing
		and not paused
		and bool(main.sound_enabled)
		and preview_volume > 0.0
		and float(sound_effects.master_volume) > 0.0
	)

	var bar_count := spectrum_bars.size()

	if bar_count == 0:

		return

	for i in range(bar_count):

		var intensity: float = 0.0

		if active and is_instance_valid(spectrum_analyzer):

			var frequency_range: Vector2 = (
				spectrum_frequency_ranges[i]
			)

			var magnitude := spectrum_analyzer \
				.get_magnitude_for_frequency_range(
					frequency_range.x,
					frequency_range.y
				).length()

			var db := linear_to_db(
				maxf(magnitude, 0.00001)
			)

			intensity = clampf(
				(db + 65.0) / 65.0,
				0.0,
				1.0
			)

		spectrum_values[i] = lerpf(
			spectrum_values[i],
			intensity,
			minf(delta * 12.0, 1.0)
		)

		var bar_height := (
			3.0 + spectrum_values[i] * 45.0
		)

		spectrum_bars[i].offset_top = -bar_height

		spectrum_bars[i].color = Color("#318CB7").lerp(
			Color("#9EEAFF"),
			spectrum_values[i]
		)


# =====================================
# RESET SPECTRUM
# =====================================

func reset_spectrum():

	for i in range(spectrum_bars.size()):

		spectrum_values[i] = 0.0

		if is_instance_valid(spectrum_bars[i]):

			spectrum_bars[i].offset_top = -3.0

			spectrum_bars[i].color = Color("#318CB7")

	spectrum_update_timer = 0.0


# =====================================
# PLAYBACK PROGRESS
# =====================================

func create_progress_bar(parent: VBoxContainer):

	progress_bar = ProgressBar.new()

	progress_bar.min_value = 0.0
	progress_bar.max_value = 1.0
	progress_bar.step = 0.001

	progress_bar.show_percentage = false

	progress_bar.custom_minimum_size.y = 6.0

	progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var background := make_style(
		Color("#26394E"),
		Color("#26394E"),
		0,
		3
	)

	var fill := make_style(
		Color("#58D4EF"),
		Color("#58D4EF"),
		0,
		3
	)

	progress_bar.add_theme_stylebox_override(
		"background",
		background
	)

	progress_bar.add_theme_stylebox_override(
		"fill",
		fill
	)

	parent.add_child(progress_bar)

	time_label = make_label(
		"00:00 / 00:00",
		11,
		MUTED
	)

	parent.add_child(time_label)


func update_playback_progress():

	if not is_instance_valid(preview_player):

		return

	if track_duration <= 0.0:

		progress_bar.value = 0.0

		time_label.text = "00:00 / 00:00"

		return

	var position: float = 0.0

	if preview_player.playing or paused:

		position = preview_player.get_playback_position()

	elif status_label.text == "FINISHED":

		position = track_duration

	position = clampf(
		position,
		0.0,
		track_duration
	)

	progress_bar.value = position / track_duration

	time_label.text = (
		format_time(position)
		+ " / "
		+ format_time(track_duration)
	)


# =====================================
# PLAYBACK CONTROLS
# =====================================

func create_playback_buttons(parent: VBoxContainer):

	var row := HBoxContainer.new()

	row.add_theme_constant_override(
		"separation",
		6
	)

	parent.add_child(row)

	play_button = make_button(
		"PLAY",
		true
	)

	play_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	play_button.custom_minimum_size.y = 40.0

	row.add_child(play_button)

	play_button.pressed.connect(toggle_playback)

	stop_button = make_button(
		"STOP",
		false
	)

	stop_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	stop_button.custom_minimum_size.y = 40.0

	row.add_child(stop_button)

	stop_button.pressed.connect(stop_preview)

	loop_button = make_button(
		"LOOP: ON",
		false
	)

	loop_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	loop_button.custom_minimum_size.y = 40.0

	row.add_child(loop_button)

	loop_button.pressed.connect(toggle_loop)


# =====================================
# VOLUME CONTROL
# =====================================

func create_volume_control(parent: VBoxContainer):

	var row := HBoxContainer.new()

	parent.add_child(row)

	var caption := make_label(
		"PREVIEW VOLUME",
		12,
		MUTED
	)

	caption.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT
	)

	caption.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	row.add_child(caption)

	volume_label = make_label(
		str(int(preview_volume * 100.0)) + "%",
		12,
		CYAN
	)

	row.add_child(volume_label)

	volume_slider = HSlider.new()

	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.step = 0.05

	volume_slider.value = preview_volume

	# Larger touch area for mobile.
	volume_slider.custom_minimum_size.y = 28.0

	parent.add_child(volume_slider)

	volume_slider.value_changed.connect(
		_on_volume_changed
	)


func _on_volume_changed(value: float):

	preview_volume = clampf(
		value,
		0.0,
		1.0
	)

	volume_label.text = (
		str(int(round(preview_volume * 100.0)))
		+ "%"
	)

	update_preview_volume()


func update_preview_volume():

	if not is_instance_valid(preview_player):

		return

	var master: float = float(
		sound_effects.master_volume
	)

	var final_volume := clampf(
		preview_volume * master,
		0.0,
		1.0
	)

	if not bool(main.sound_enabled):

		final_volume = 0.0

	preview_player.volume_db = linear_to_db(
		maxf(final_volume, 0.0001)
	)


# =====================================
# FOOTER
# =====================================

func create_footer(parent: VBoxContainer):

	var row := HBoxContainer.new()

	row.add_theme_constant_override(
		"separation",
		10
	)

	parent.add_child(row)

	var hint := make_label(
		"Original procedural audio | SPACE - Play/Pause",
		11,
		MUTED
	)

	hint.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT
	)

	hint.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	row.add_child(hint)

	var back_button := make_button(
		"BACK",
		false
	)

	back_button.custom_minimum_size = Vector2(
		100.0,
		40.0
	)

	row.add_child(back_button)

	back_button.pressed.connect(close_library)


# =====================================
# CATEGORY SELECTION
# =====================================

func _select_music():

	if selected_category == "music":

		return

	stop_preview()

	selected_category = "music"

	clear_selection()

	refresh_track_list()


func _select_effects():

	if selected_category == "effects":

		return

	stop_preview()

	selected_category = "effects"

	clear_selection()

	refresh_track_list()


func clear_selection():

	selected_track = ""
	selected_name = ""
	selected_description = ""

	track_duration = 0.0

	preview_player.stream = null

	now_playing_label.text = "SELECT A TRACK"

	description_label.text = (
		"Choose an item from the collection"
	)

	status_label.text = "READY"

	time_label.text = "00:00 / 00:00"

	progress_bar.value = 0.0

	reset_spectrum()

	update_controls()


# =====================================
# BUILD TRACK LIST
# =====================================

func refresh_track_list():

	for child in track_list.get_children():

		track_list.remove_child(child)

		child.queue_free()

	track_buttons.clear()

	if selected_category == "music":

		style_button(music_button, true)

		style_button(effects_button, false)

		for track in MUSIC_TRACKS:

			add_track_item(
				str(track["id"]),
				str(track["name"]),
				str(track["description"])
			)

	else:

		style_button(music_button, false)

		style_button(effects_button, true)

		for track in SOUND_TRACKS:

			add_track_item(
				str(track[0]),
				str(track[1]),
				str(track[2])
			)

	loop_button.disabled = (
		selected_category != "music"
	)

	track_scroll.scroll_vertical = 0

	update_track_highlight()


func add_track_item(
	track_id: String,
	track_name: String,
	track_description: String
):

	var button := make_button(
		track_name,
		false
	)

	button.alignment = HORIZONTAL_ALIGNMENT_LEFT

	button.custom_minimum_size.y = 44.0

	button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	button.tooltip_text = track_description

	button.add_theme_font_size_override(
		"font_size",
		14
	)

	track_list.add_child(button)

	track_buttons[track_id] = button

	button.pressed.connect(
		_select_track.bind(
			track_id,
			track_name,
			track_description
		)
	)


# =====================================
# SELECT AND PLAY TRACK
# =====================================

func _select_track(
	track_id: String,
	track_name: String,
	track_description: String
):

	activate_audio()

	stop_preview()

	selected_track = track_id

	selected_name = track_name

	selected_description = track_description

	now_playing_label.text = selected_name

	description_label.text = selected_description

	update_track_highlight()

	play_selected_track()


# =====================================
# RETRIEVE CACHED AUDIO STREAM
# =====================================

func get_selected_stream() -> AudioStreamWAV:

	var source_stream: AudioStreamWAV

	if selected_category == "music":

		if selected_track == "menu":

			if is_instance_valid(audio_manager.menu_music):

				source_stream = (
					audio_manager.menu_music.stream
					as AudioStreamWAV
				)

		elif selected_track == "gameplay":

			if is_instance_valid(audio_manager.gameplay_music):

				source_stream = (
					audio_manager.gameplay_music.stream
					as AudioStreamWAV
				)

	else:

		if sound_effects.sounds.has(selected_track):

			source_stream = (
				sound_effects.sounds[selected_track]
				as AudioStreamWAV
			)

	if source_stream == null:

		return null

	# Duplicate the resource so changing loop mode
	# does not modify the original cached audio.
	var stream := (
		source_stream.duplicate()
		as AudioStreamWAV
	)

	if stream == null:

		return null

	if selected_category == "music" and loop_music:

		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD

	else:

		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED

	return stream


# =====================================
# PLAY SELECTED AUDIO
# =====================================

func play_selected_track():

	if not library_open:

		return

	if selected_track.is_empty():

		return

	activate_audio()

	if not bool(main.sound_enabled):

		status_label.text = (
			"SOUND IS OFF - ENABLE SOUND FIRST"
		)

		update_controls()

		return

	var stream := get_selected_stream()

	if stream == null:

		status_label.text = "TRACK UNAVAILABLE"

		return

	preview_player.stop()

	preview_player.stream_paused = false

	preview_player.stream = stream

	track_duration = stream.get_length()

	paused = false

	reset_spectrum()

	silence_background_music()

	update_preview_volume()

	preview_player.play()

	status_label.text = "PLAYING"

	update_controls()

	update_playback_progress()


# =====================================
# PLAY / PAUSE / RESUME
# =====================================

func toggle_playback():

	if not library_open:

		return

	if selected_track.is_empty():

		return

	activate_audio()

	if not bool(main.sound_enabled):

		status_label.text = (
			"SOUND IS OFF - ENABLE SOUND FIRST"
		)

		return

	if paused:

		preview_player.stream_paused = false

		paused = false

		status_label.text = "PLAYING"

	elif preview_player.playing:

		preview_player.stream_paused = true

		paused = true

		status_label.text = "PAUSED"

	else:

		play_selected_track()

	update_controls()


# =====================================
# STOP PLAYBACK
# =====================================

func stop_preview():

	if not is_instance_valid(preview_player):

		return

	preview_player.stop()

	preview_player.stream_paused = false

	paused = false

	if is_instance_valid(status_label):

		status_label.text = "STOPPED"

	if is_instance_valid(progress_bar):

		progress_bar.value = 0.0

	if is_instance_valid(time_label):

		time_label.text = (
			"00:00 / "
			+ format_time(track_duration)
		)

	reset_spectrum()

	update_controls()


# =====================================
# PLAYBACK FINISHED
# =====================================

func _on_preview_finished():

	paused = false

	if is_instance_valid(status_label):

		status_label.text = "FINISHED"

	if is_instance_valid(progress_bar):

		progress_bar.value = 1.0

	reset_spectrum()

	update_controls()

	update_playback_progress()


# =====================================
# LOOP MUSIC
# =====================================

func toggle_loop():

	if selected_category != "music":

		return

	activate_audio()

	loop_music = not loop_music

	var stream := (
		preview_player.stream
		as AudioStreamWAV
	)

	if stream != null:

		var playback_position := (
			preview_player.get_playback_position()
		)

		var was_playing := (
			preview_player.playing or paused
		)

		var was_paused := paused

		preview_player.stop()

		preview_player.stream_paused = false

		if loop_music:

			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD

		else:

			stream.loop_mode = AudioStreamWAV.LOOP_DISABLED

		if was_playing:

			preview_player.play(
				clampf(
					playback_position,
					0.0,
					maxf(track_duration - 0.01, 0.0)
				)
			)

			preview_player.stream_paused = was_paused

			paused = was_paused

		else:

			paused = false

	update_controls()


# =====================================
# UPDATE PLAYBACK BUTTONS
# =====================================

func update_controls():

	if not is_instance_valid(play_button):

		return

	if not is_instance_valid(preview_player):

		return

	play_button.disabled = selected_track.is_empty()

	stop_button.disabled = (
		selected_track.is_empty()
		or (
			not preview_player.playing
			and not paused
		)
	)

	if paused:

		play_button.text = "RESUME"

	elif preview_player.playing:

		play_button.text = "PAUSE"

	else:

		play_button.text = "PLAY"

	loop_button.disabled = (
		selected_category != "music"
	)

	if loop_music:

		loop_button.text = "LOOP: ON"

	else:

		loop_button.text = "LOOP: OFF"


# =====================================
# SELECTED TRACK HIGHLIGHT
# =====================================

func update_track_highlight():

	for track_id in track_buttons:

		var button = track_buttons[track_id]

		if is_instance_valid(button):

			style_button(
				button,
				str(track_id) == selected_track
			)


# =====================================
# BACKGROUND MUSIC MANAGEMENT
# =====================================

func silence_background_music():

	if not is_instance_valid(audio_manager):

		return

	audio_manager.music_enabled = false

	if is_instance_valid(audio_manager.menu_music):

		audio_manager.menu_music.volume_db = -80.0

	if is_instance_valid(audio_manager.gameplay_music):

		audio_manager.gameplay_music.volume_db = -80.0

	audio_manager.menu_gain = 0.0

	audio_manager.gameplay_gain = 0.0


func restore_background_music():

	if not is_instance_valid(audio_manager):

		return

	audio_manager.music_enabled = previous_music_enabled

	# AudioManager restores the appropriate
	# soundtrack using its existing fade system.
	if previous_music_enabled:

		activate_audio()


# =====================================
# OPEN SOUND LIBRARY
# =====================================

func open_library():

	if not initialized:

		return

	if library_open:

		return

	if int(main.state) not in [
		STATE_MENU,
		STATE_PAUSED
	]:

		return

	if not bool(audio_manager.initialized):

		return

	if bool(audio_manager.settings_open):

		return

	# Protect the Milestone 6 authentication,
	# countdown and account interfaces.
	if is_instance_valid(main.milestone6):

		if main.milestone6.countdown:

			return

		if is_instance_valid(main.milestone6.modal):

			if main.milestone6.modal.visible:

				return

	activate_audio()

	library_open = true

	previous_music_enabled = bool(
		audio_manager.music_enabled
	)

	# Suspend background music and current effects.
	silence_background_music()

	sound_effects.stop_all_effects()

	reset_spectrum()

	overlay.show()

	_resize_interface()

	update_controls()

	if not bool(main.sound_enabled):

		status_label.text = (
			"SOUND IS OFF - ENABLE SOUND FIRST"
		)

	elif selected_track.is_empty():

		status_label.text = "READY"

	else:

		status_label.text = "STOPPED"

	print("Sound Library opened")


# =====================================
# CLOSE SOUND LIBRARY
# =====================================

func close_library():

	if not library_open:

		return

	stop_preview()

	library_open = false

	overlay.hide()

	restore_background_music()

	# Milestone6Controller detects that the
	# library is closed and restores Settings.

	print("Sound Library closed")


# =====================================
# RESPONSIVE INTERFACE
# =====================================

func _resize_interface():

	if not is_instance_valid(library_panel):

		return

	call_deferred("_apply_panel_scale")


func _apply_panel_scale():

	if not is_instance_valid(library_panel):

		return

	var screen_size := (
		get_viewport().get_visible_rect().size
	)

	var available_width := maxf(
		screen_size.x - 32.0,
		1.0
	)

	var available_height := maxf(
		screen_size.y - 24.0,
		1.0
	)

	var fit_scale := minf(
		1.0,
		minf(
			available_width / maxf(
				library_panel.size.x,
				1.0
			),
			available_height / maxf(
				library_panel.size.y,
				1.0
			)
		)
	)

	library_panel.pivot_offset = (
		library_panel.size / 2.0
	)

	library_panel.scale = Vector2(
		fit_scale,
		fit_scale
	)


# =====================================
# TIME FORMATTING
# =====================================

func format_time(seconds: float) -> String:

	var total_seconds := maxi(
		int(seconds),
		0
	)

	var minutes := floori(
		float(total_seconds) / 60.0
	)

	var remaining_seconds := total_seconds % 60

	return "%02d:%02d" % [
		minutes,
		remaining_seconds
	]


# =====================================
# LABEL DESIGN
# =====================================

func make_label(
	label_text: String,
	font_size: int,
	font_color: Color
) -> Label:

	var new_label := Label.new()

	new_label.text = label_text

	new_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	new_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	new_label.add_theme_font_size_override(
		"font_size",
		font_size
	)

	new_label.add_theme_color_override(
		"font_color",
		font_color
	)

	return new_label


# =====================================
# BUTTON CREATION
# =====================================

func make_button(
	button_text: String,
	primary: bool
) -> Button:

	var button := Button.new()

	button.text = button_text

	button.process_mode = Node.PROCESS_MODE_ALWAYS

	button.mouse_filter = Control.MOUSE_FILTER_STOP

	button.focus_mode = Control.FOCUS_NONE

	button.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND
	)

	button.add_theme_font_size_override(
		"font_size",
		14
	)

	button.add_theme_color_override(
		"font_color",
		WHITE
	)

	button.add_theme_color_override(
		"font_hover_color",
		Color.WHITE
	)

	style_button(button, primary)

	return button


# =====================================
# BUTTON STYLING
# =====================================

func style_button(
	button: Button,
	primary: bool
):

	var background_color := Color("#172539")

	var border_color := Color("#41627F")

	if primary:

		background_color = Color("#176383")

		border_color = Color("#78E6FF")

	button.add_theme_stylebox_override(
		"normal",
		make_style(
			background_color,
			border_color,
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

	button.add_theme_stylebox_override(
		"disabled",
		make_style(
			Color("#111B2B"),
			Color("#29394C"),
			1,
			6
		)
	)


# =====================================
# STYLE BOX
# =====================================

func make_style(
	background_color: Color,
	border_color: Color,
	border_width: int,
	corner_radius: int
) -> StyleBoxFlat:

	var style := StyleBoxFlat.new()

	style.bg_color = background_color

	style.border_color = border_color

	style.set_border_width_all(border_width)

	style.set_corner_radius_all(corner_radius)

	style.content_margin_left = 10.0
	style.content_margin_right = 10.0

	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0

	return style


# =====================================
# CLEANUP
# =====================================

func _exit_tree():

	if is_instance_valid(preview_player):

		preview_player.stop()

		preview_player.stream = null

		# Detach the preview player before
		# removing its dedicated audio bus.
		preview_player.bus = "Master"

	spectrum_analyzer = null

	if owns_preview_bus:

		var bus_index := AudioServer.get_bus_index(
			PREVIEW_BUS
		)

		if bus_index > 0:

			AudioServer.remove_bus(bus_index)

		owns_preview_bus = false

	spectrum_bars.clear()

	spectrum_values.clear()

	spectrum_frequency_ranges.clear()

	track_buttons.clear()

	initialized = false

	library_open = false
