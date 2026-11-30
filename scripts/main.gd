extends Node2D

enum GameState {
	MENU,
	PLAYING,
	PAUSED,
	GAME_OVER
}

const SAVE_PATH = "user://retro_strike.cfg"

static var restart_directly: bool = false

# =====================================
# GAME SETTINGS
# =====================================

@export var points_per_level: int = 150
@export var max_difficulty: int = 5
@export var speed_increase: float = 0.15

@export var hud_height: float = 68.0

# =====================================
# NODE REFERENCES
# =====================================

@onready var enemy_spawn_timer: Timer = $EnemySpawnTimer
@onready var player = $Player
@onready var sound_effects = get_node_or_null("SoundEffects")

@onready var ui = $UI

@onready var score_label: Label = $UI/ScoreLabel

@onready var ammo_container: HBoxContainer = $UI/AmmoContainer
@onready var ammo_label: Label = $UI/AmmoContainer/AmmoLabel

@onready var heart1: TextureRect = $"UI/Heart 1"
@onready var heart2: TextureRect = $"UI/Heart 2"
@onready var heart3: TextureRect = $"UI/Heart 3"

@onready var game_over_panel: Control = $UI/GameOverPanel

@onready var final_score_label: Label = (
	$UI/GameOverPanel/FinalScoreLabel
)

@onready var restart_button: Button = (
	$UI/GameOverPanel/RestartButton
)

var enemy_scene = preload(
	"res://scenes/enemy/enemy.tscn"
)

# =====================================
# GAME VARIABLES
# =====================================

var state: GameState = GameState.MENU

var score: int = 0
var lives: int = 3
var best_score: int = 0

var sound_enabled: bool = true

var previous_difficulty: int = 0
var notification_remaining: float = 0.0

# =====================================
# GENERATED UI
# =====================================

var reload_bar: ProgressBar
var pause_button: Button
var difficulty_label: Label

var menu_overlay: Control
var menu_title: Label
var menu_best_score: Label
var menu_info: Label
var menu_action_button: Button
var menu_sound_button: Button

# Pause and Play icon textures
var pause_icon: ImageTexture
var play_icon: ImageTexture


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	process_mode = Node.PROCESS_MODE_ALWAYS

	# Freeze gameplay objects during pause
	for child in get_children():
		child.process_mode = Node.PROCESS_MODE_PAUSABLE

	# Keep UI interactive while paused
	ui.process_mode = Node.PROCESS_MODE_ALWAYS

	# Sound effects
	if sound_effects != null:

		sound_effects.process_mode = Node.PROCESS_MODE_ALWAYS

		if not sound_effects.has_method("play_effect"):

			push_warning(
				"SoundEffects script is not attached correctly."
			)

	# Configure enemy spawn timer
	enemy_spawn_timer.stop()
	enemy_spawn_timer.one_shot = true
	enemy_spawn_timer.autostart = false

	if not enemy_spawn_timer.timeout.is_connected(_spawn_enemy):

		enemy_spawn_timer.timeout.connect(_spawn_enemy)

	if not restart_button.pressed.is_connected(_restart_game):

		restart_button.pressed.connect(_restart_game)

	player.shot_fired.connect(_on_player_shot)

	# Generate control icons
	pause_icon = create_control_icon(false)
	play_icon = create_control_icon(true)

	# Load saved settings
	load_settings()

	# Generate interface
	create_hud_background()
	create_reload_bar()
	create_pause_button()
	create_difficulty_label()
	create_menu()

	game_over_panel.hide()

	update_ui()

	# Restart directly into gameplay
	if restart_directly:

		restart_directly = false
		_start_game()

	else:

		show_main_menu()


# =====================================
# FRAME UPDATE
# =====================================

func _process(delta):

	if state != GameState.PLAYING:

		reload_bar.hide()
		return

	update_reload_bar()

	# Difficulty notification countdown
	if notification_remaining > 0.0:

		notification_remaining -= delta

		if notification_remaining <= 0.0:

			difficulty_label.hide()


# =====================================
# KEYBOARD INPUT
# =====================================

func _input(event):

	if event is InputEventKey:

		if event.pressed and not event.echo:

			if event.keycode == KEY_ESCAPE:

				if state == GameState.PLAYING:

					pause_game()

				elif state == GameState.PAUSED:

					resume_game()

				else:

					return

				get_viewport().set_input_as_handled()


# =====================================
# MAIN MENU
# =====================================

func show_main_menu():

	state = GameState.MENU

	player.can_control = false

	enemy_spawn_timer.stop()

	menu_title.text = "RETRO STRIKE"

	menu_best_score.text = (
		"BEST SCORE: "
		+ str(best_score).pad_zeros(4)
	)

	menu_info.text = (
		"WASD / ARROW KEYS - Move\n"
		+ "LEFT MOUSE - Steer\n"
		+ "SPACE - Shoot\n"
		+ "ESC - Pause"
	)

	# Keep text on the main menu Start button
	menu_action_button.text = "START GAME"
	menu_action_button.icon = null
	menu_action_button.tooltip_text = "Start Game"

	update_sound_button()

	menu_overlay.show()

	pause_button.hide()
	game_over_panel.hide()

	get_tree().paused = true


# =====================================
# START GAME
# =====================================

func _start_game():

	state = GameState.PLAYING

	player.can_control = true

	menu_overlay.hide()
	game_over_panel.hide()

	pause_button.icon = pause_icon
	pause_button.tooltip_text = "Pause Game (ESC)"
	pause_button.show()

	get_tree().paused = false

	_set_random_spawn_time()


# =====================================
# PAUSE GAME
# =====================================

func pause_game():

	if state != GameState.PLAYING:
		return

	state = GameState.PAUSED

	player.can_control = false

	menu_title.text = "PAUSED"

	menu_best_score.text = (
		"BEST SCORE: "
		+ str(best_score).pad_zeros(4)
	)

	menu_info.text = (
		"Game temporarily paused.\n"
		+ "Press ESC or the Play button to continue."
	)

	# Display Play icon instead of Resume text
	menu_action_button.text = ""
	menu_action_button.icon = play_icon

	menu_action_button.icon_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	menu_action_button.expand_icon = true

	menu_action_button.add_theme_constant_override(
		"icon_max_width",
		28
	)

	menu_action_button.tooltip_text = (
		"Resume Game (ESC)"
	)

	update_sound_button()

	menu_overlay.show()

	pause_button.hide()

	get_tree().paused = true


# =====================================
# RESUME GAME
# =====================================

func resume_game():

	if state != GameState.PAUSED:
		return

	state = GameState.PLAYING

	player.can_control = true

	menu_overlay.hide()

	pause_button.icon = pause_icon
	pause_button.tooltip_text = "Pause Game (ESC)"

	pause_button.show()

	get_tree().paused = false


func _on_menu_action():

	if state == GameState.MENU:

		_start_game()

	elif state == GameState.PAUSED:

		resume_game()


# =====================================
# ENEMY SPAWNING
# =====================================

func _spawn_enemy():

	if state != GameState.PLAYING:
		return

	var enemy = enemy_scene.instantiate()

	enemy.process_mode = Node.PROCESS_MODE_PAUSABLE

	# Apply current difficulty
	enemy.difficulty_multiplier = get_speed_multiplier()

	var random_x := randf_range(
		60.0,
		get_viewport_rect().size.x - 60.0
	)

	enemy.position = Vector2(
		random_x,
		-120.0
	)

	# Connect enemy signals
	enemy.destroyed.connect(
		_on_enemy_destroyed.bind(enemy)
	)

	enemy.hit_player.connect(
		_on_enemy_hit_player
	)

	enemy.damaged.connect(
		_on_enemy_damaged
	)

	add_child(enemy)

	_set_random_spawn_time()


func _set_random_spawn_time():

	if state != GameState.PLAYING:
		return

	var difficulty := get_difficulty()

	var min_interval := maxf(
		0.55,
		1.2 - difficulty * 0.15
	)

	var max_interval := maxf(
		0.85,
		2.0 - difficulty * 0.15
	)

	enemy_spawn_timer.start(
		randf_range(
			min_interval,
			max_interval
		)
	)


# =====================================
# DIFFICULTY SYSTEM
# =====================================

func get_difficulty() -> int:

	var difficulty := floori(
		float(score) / maxi(points_per_level, 1)
	)

	return clampi(
		difficulty,
		0,
		maxi(max_difficulty, 0)
	)


func get_speed_multiplier() -> float:

	return 1.0 + (
		get_difficulty() * speed_increase
	)


func check_difficulty_change():

	var current_difficulty := get_difficulty()

	if current_difficulty > previous_difficulty:

		previous_difficulty = current_difficulty

		difficulty_label.text = (
			"DIFFICULTY "
			+ str(current_difficulty + 1)
			+ "\nGET READY!"
		)

		notification_remaining = 2.0

		difficulty_label.show()


# =====================================
# ENEMY DESTRUCTION AND SCORE
# =====================================

func _on_enemy_destroyed(points, enemy):

	if state != GameState.PLAYING:
		return

	score += points

	# Save new high score
	if score > best_score:

		best_score = score

		save_settings()

	update_ui()

	check_difficulty_change()

	# Create enemy explosion
	create_explosion(
		enemy.global_position,
		points
	)

	play_sound("explosion")


# =====================================
# PLAYER DAMAGE
# =====================================

func _on_enemy_hit_player():

	if state != GameState.PLAYING:
		return

	# Temporary invulnerability
	if not player.try_take_hit():
		return

	lives = maxi(
		lives - 1,
		0
	)

	play_sound("player_damage")

	update_ui()

	if lives <= 0:

		end_game()


# =====================================
# SCORE AND HEART DISPLAY
# =====================================

func update_ui():

	score_label.text = (
		"SCORE "
		+ str(score).pad_zeros(4)
	)

	heart1.visible = lives >= 1
	heart2.visible = lives >= 2
	heart3.visible = lives >= 3


# =====================================
# HUD BACKGROUND
# =====================================

func create_hud_background():

	var background := ColorRect.new()

	background.name = "HUDBackground"

	background.color = Color(
		0.02,
		0.04,
		0.08,
		0.88
	)

	background.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	background.z_index = -1

	ui.add_child(background)

	ui.move_child(background, 0)

	background.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_WIDE
	)

	background.offset_left = 0.0
	background.offset_right = 0.0
	background.offset_top = 0.0
	background.offset_bottom = hud_height

	# Score outline
	score_label.add_theme_color_override(
		"font_outline_color",
		Color.BLACK
	)

	score_label.add_theme_constant_override(
		"outline_size",
		4
	)

	# Ammunition outline
	ammo_label.add_theme_color_override(
		"font_outline_color",
		Color.BLACK
	)

	ammo_label.add_theme_constant_override(
		"outline_size",
		3
	)


# =====================================
# RELOAD PROGRESS BAR
# =====================================

func create_reload_bar():

	reload_bar = ProgressBar.new()

	reload_bar.name = "ReloadProgressBar"

	reload_bar.min_value = 0.0
	reload_bar.max_value = 1.0
	reload_bar.value = 0.0
	reload_bar.step = 0.01

	reload_bar.show_percentage = false

	reload_bar.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	var bar_background := make_style_box(
		Color("#263448"),
		Color("#41566F"),
		1,
		1
	)

	var bar_fill := make_style_box(
		Color("#4BE0FF"),
		Color("#4BE0FF"),
		0,
		1
	)

	reload_bar.add_theme_stylebox_override(
		"background",
		bar_background
	)

	reload_bar.add_theme_stylebox_override(
		"fill",
		bar_fill
	)

	ui.add_child(reload_bar)

	reload_bar.size = Vector2(
		110.0,
		6.0
	)

	reload_bar.hide()


func update_reload_bar():

	if player.is_reloading:

		reload_bar.value = player.get_reload_progress()

		var ammo_rect := ammo_container.get_global_rect()

		# Position below ammunition display
		reload_bar.position = Vector2(
			ammo_rect.position.x,
			ammo_rect.end.y + 4.0
		)

		reload_bar.size = Vector2(
			maxf(ammo_rect.size.x, 110.0),
			6.0
		)

		reload_bar.show()

	else:

		reload_bar.hide()


# =====================================
# PAUSE BUTTON WITH ICON
# =====================================

func create_pause_button():

	pause_button = Button.new()

	pause_button.name = "PauseButton"

	# Icon instead of text
	pause_button.text = ""
	pause_button.icon = pause_icon

	pause_button.icon_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	pause_button.expand_icon = true

	pause_button.focus_mode = Control.FOCUS_NONE

	pause_button.tooltip_text = "Pause Game (ESC)"

	pause_button.add_theme_constant_override(
		"icon_max_width",
		24
	)

	style_button(pause_button, false)

	ui.add_child(pause_button)

	pause_button.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT
	)

	# Square 44 x 44 button
	pause_button.offset_left = -56.0
	pause_button.offset_right = -12.0

	pause_button.offset_top = hud_height + 8.0
	pause_button.offset_bottom = hud_height + 52.0

	pause_button.pressed.connect(pause_game)

	pause_button.hide()


# =====================================
# PAUSE AND PLAY ICON GENERATION
# =====================================

func create_control_icon(is_play: bool) -> ImageTexture:

	var svg: String

	if is_play:

		svg = """
		<svg xmlns="http://www.w3.org/2000/svg"
		width="48" height="48" viewBox="0 0 48 48">

		<path d="M13 8 L39 24 L13 40 Z"
		fill="#9EEAFF"
		stroke="#9EEAFF"
		stroke-width="2"
		stroke-linejoin="round"/>

		</svg>
		"""

	else:

		svg = """
		<svg xmlns="http://www.w3.org/2000/svg"
		width="48" height="48" viewBox="0 0 48 48">

		<rect x="12" y="8"
		width="8" height="32"
		rx="2" fill="#9EEAFF"/>

		<rect x="28" y="8"
		width="8" height="32"
		rx="2" fill="#9EEAFF"/>

		</svg>
		"""

	var image := Image.new()

	var result := image.load_svg_from_string(svg)

	if result != OK:

		push_warning("Could not generate control icon.")

		return null

	return ImageTexture.create_from_image(image)


# =====================================
# DIFFICULTY NOTIFICATION
# =====================================

func create_difficulty_label():

	difficulty_label = Label.new()

	difficulty_label.name = "DifficultyNotification"

	difficulty_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	difficulty_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	difficulty_label.add_theme_font_size_override(
		"font_size",
		18
	)

	difficulty_label.add_theme_color_override(
		"font_color",
		Color("#FFD65C")
	)

	difficulty_label.add_theme_color_override(
		"font_outline_color",
		Color.BLACK
	)

	difficulty_label.add_theme_constant_override(
		"outline_size",
		5
	)

	ui.add_child(difficulty_label)

	difficulty_label.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_WIDE
	)

	difficulty_label.offset_left = 0.0
	difficulty_label.offset_right = 0.0

	difficulty_label.offset_top = hud_height + 8.0
	difficulty_label.offset_bottom = hud_height + 60.0

	difficulty_label.hide()


# =====================================
# MAIN MENU AND PAUSE MENU
# =====================================

func create_menu():

	menu_overlay = Control.new()

	menu_overlay.name = "MenuOverlay"

	menu_overlay.z_index = 100

	ui.add_child(menu_overlay)

	menu_overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Dark background overlay
	var dim_background := ColorRect.new()

	dim_background.color = Color(
		0.01,
		0.02,
		0.05,
		0.70
	)

	dim_background.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	menu_overlay.add_child(dim_background)

	dim_background.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Center menu
	var center := CenterContainer.new()

	menu_overlay.add_child(center)

	center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Menu panel
	var menu_panel := PanelContainer.new()

	menu_panel.custom_minimum_size = Vector2(
		440.0,
		0.0
	)

	var panel_style := make_style_box(
		Color("#081426"),
		Color("#3E9BC0"),
		2,
		6
	)

	panel_style.content_margin_left = 24.0
	panel_style.content_margin_right = 24.0
	panel_style.content_margin_top = 22.0
	panel_style.content_margin_bottom = 22.0

	menu_panel.add_theme_stylebox_override(
		"panel",
		panel_style
	)

	center.add_child(menu_panel)

	# Vertical menu content
	var menu_box := VBoxContainer.new()

	menu_box.add_theme_constant_override(
		"separation",
		14
	)

	menu_panel.add_child(menu_box)

	# Game title
	menu_title = make_menu_label(
		"RETRO STRIKE",
		30,
		Color("#78E6FF")
	)

	# Reuse existing arcade font
	menu_title.add_theme_font_override(
		"font",
		score_label.get_theme_font("font")
	)

	menu_box.add_child(menu_title)

	# Best score
	menu_best_score = make_menu_label(
		"BEST SCORE: 0000",
		18,
		Color("#FFD65C")
	)

	menu_box.add_child(menu_best_score)

	# Instructions
	menu_info = make_menu_label(
		"",
		16,
		Color("#C5D6EB")
	)

	menu_box.add_child(menu_info)

	# Start / Play button
	menu_action_button = Button.new()

	menu_action_button.text = "START GAME"

	menu_action_button.custom_minimum_size = Vector2(
		0.0,
		42.0
	)

	menu_action_button.focus_mode = Control.FOCUS_NONE

	menu_action_button.icon_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	menu_action_button.expand_icon = true

	style_button(menu_action_button, true)

	menu_box.add_child(menu_action_button)

	menu_action_button.pressed.connect(
		_on_menu_action
	)

	# Sound settings button
	menu_sound_button = Button.new()

	menu_sound_button.custom_minimum_size = Vector2(
		0.0,
		36.0
	)

	menu_sound_button.focus_mode = Control.FOCUS_NONE

	style_button(menu_sound_button, false)

	menu_box.add_child(menu_sound_button)

	menu_sound_button.pressed.connect(
		_toggle_sound
	)

	update_sound_button()

	menu_overlay.hide()


# =====================================
# UI DESIGN HELPERS
# =====================================

func make_menu_label(
	label_text: String,
	font_size: int,
	font_color: Color
) -> Label:

	var new_label := Label.new()

	new_label.text = label_text

	new_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	new_label.add_theme_font_size_override(
		"font_size",
		font_size
	)

	new_label.add_theme_color_override(
		"font_color",
		font_color
	)

	return new_label


func make_style_box(
	background_color: Color,
	border_color: Color,
	border_size: int,
	corner_radius: int
) -> StyleBoxFlat:

	var style := StyleBoxFlat.new()

	style.bg_color = background_color
	style.border_color = border_color

	style.set_border_width_all(
		border_size
	)

	style.set_corner_radius_all(
		corner_radius
	)

	return style


func style_button(
	button: Button,
	primary: bool
):

	var normal_color: Color

	if primary:

		normal_color = Color("#176383")

	else:

		normal_color = Color("#172539")

	button.add_theme_font_size_override(
		"font_size",
		16
	)

	button.add_theme_color_override(
		"font_color",
		Color.WHITE
	)

	button.add_theme_stylebox_override(
		"normal",
		make_style_box(
			normal_color,
			Color("#4F9BBB"),
			1,
			4
		)
	)

	button.add_theme_stylebox_override(
		"hover",
		make_style_box(
			Color("#237CA0"),
			Color("#78E6FF"),
			1,
			4
		)
	)

	button.add_theme_stylebox_override(
		"pressed",
		make_style_box(
			Color("#103B53"),
			Color("#78E6FF"),
			1,
			4
		)
	)


# =====================================
# SOUND EFFECTS
# =====================================

func _on_player_shot():

	if state == GameState.PLAYING:

		play_sound("shoot")


func _on_enemy_damaged():

	if state == GameState.PLAYING:

		play_sound("hit")


func play_sound(effect_name: String):

	if not sound_enabled:
		return

	if sound_effects == null:
		return

	if not sound_effects.has_method("play_effect"):
		return

	sound_effects.play_effect(effect_name)


func _toggle_sound():

	sound_enabled = not sound_enabled

	# Stop currently playing effects if muted
	if not sound_enabled and sound_effects != null:

		for audio in sound_effects.get_children():

			if audio is AudioStreamPlayer:

				audio.stop()

				audio.queue_free()

	update_sound_button()

	save_settings()


func update_sound_button():

	if sound_enabled:

		menu_sound_button.text = "SOUND: ON"

	else:

		menu_sound_button.text = "SOUND: OFF"


# =====================================
# HIGH SCORE AND SAVE SETTINGS
# =====================================

func load_settings():

	var config := ConfigFile.new()

	var result := config.load(SAVE_PATH)

	if result == OK:

		best_score = int(
			config.get_value(
				"scores",
				"best_score",
				0
			)
		)

		sound_enabled = bool(
			config.get_value(
				"settings",
				"sound_enabled",
				true
			)
		)


func save_settings():

	var config := ConfigFile.new()

	config.set_value(
		"scores",
		"best_score",
		best_score
	)

	config.set_value(
		"settings",
		"sound_enabled",
		sound_enabled
	)

	var result := config.save(SAVE_PATH)

	if result != OK:

		push_warning(
			"Could not save Retro Strike settings."
		)


# =====================================
# ENEMY EXPLOSION EFFECT
# =====================================

func create_explosion(
	explosion_position: Vector2,
	reward: int
):

	var effect := Node2D.new()

	effect.process_mode = Node.PROCESS_MODE_PAUSABLE

	effect.position = to_local(
		explosion_position
	)

	effect.z_index = 20

	add_child(effect)

	var colors := [
		Color("#FFFFFF"),
		Color("#FFE66D"),
		Color("#FFAA33"),
		Color("#FF6633"),
		Color("#FF3344")
	]

	var tween := effect.create_tween()

	tween.set_parallel(true)

	# Generate explosion particles
	for i in range(24):

		var particle := Polygon2D.new()

		var particle_size := randf_range(
			2.0,
			5.0
		)

		particle.polygon = PackedVector2Array([
			Vector2(-particle_size, -particle_size),
			Vector2(particle_size, -particle_size),
			Vector2(particle_size, particle_size),
			Vector2(-particle_size, particle_size)
		])

		particle.color = colors.pick_random()

		effect.add_child(particle)

		var angle := randf_range(
			0.0,
			TAU
		)

		var direction := Vector2(
			cos(angle),
			sin(angle)
		)

		var distance := randf_range(
			25.0,
			75.0
		)

		var target_position := direction * distance

		var duration := randf_range(
			0.25,
			0.5
		)

		# Move particles outward
		tween.tween_property(
			particle,
			"position",
			target_position,
			duration
		).set_trans(
			Tween.TRANS_QUAD
		).set_ease(
			Tween.EASE_OUT
		)

		# Fade particles
		tween.tween_property(
			particle,
			"modulate:a",
			0.0,
			duration
		)

		# Shrink particles
		tween.tween_property(
			particle,
			"scale",
			Vector2(0.1, 0.1),
			duration
		)

	# Floating score reward
	var reward_label := Label.new()

	reward_label.text = "+" + str(reward)

	reward_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	reward_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	reward_label.add_theme_font_size_override(
		"font_size",
		18
	)

	reward_label.add_theme_color_override(
		"font_color",
		Color("#FFE66D")
	)

	reward_label.add_theme_color_override(
		"font_outline_color",
		Color.BLACK
	)

	reward_label.add_theme_constant_override(
		"outline_size",
		4
	)

	effect.add_child(reward_label)

	reward_label.size = Vector2(
		80.0,
		30.0
	)

	reward_label.position = Vector2(
		-40.0,
		-25.0
	)

	# Move score upward
	tween.tween_property(
		reward_label,
		"position",
		Vector2(-40.0, -65.0),
		0.7
	)

	tween.tween_property(
		reward_label,
		"modulate:a",
		0.0,
		0.7
	)

	# Remove finished explosion
	tween.chain().tween_callback(
		effect.queue_free
	)


# =====================================
# GAME OVER
# =====================================

func end_game():

	state = GameState.GAME_OVER

	enemy_spawn_timer.stop()

	player.stop_controls()

	reload_bar.hide()

	pause_button.hide()

	difficulty_label.hide()

	menu_overlay.hide()

	save_settings()

	final_score_label.text = (
		"FINAL SCORE "
		+ str(score).pad_zeros(4)
		+ "\nBEST SCORE "
		+ str(best_score).pad_zeros(4)
	)

	game_over_panel.show()

	get_tree().paused = true


# =====================================
# RESTART GAME
# =====================================

func _restart_game():

	restart_directly = true

	get_tree().paused = false

	get_tree().reload_current_scene()
