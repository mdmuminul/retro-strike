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

@export_group("Player Spawn")
@export var player_bottom_margin: float = 80.0

@export_group("HUD")
@export var hud_height: float = 68.0
@export var hud_padding: float = 16.0
@export var hud_button_size: float = 40.0
@export var heart_size: float = 26.0
@export var ammo_icon_width: float = 54.0
@export var ammo_icon_height: float = 32.0
@export var hud_font_size: int = 24


# =====================================
# NODE REFERENCES
# =====================================

@onready var player = $Player
@onready var ui: CanvasLayer = $UI

@onready var enemy_spawn_timer: Timer = $EnemySpawnTimer

@onready var sound_effects = get_node_or_null(
	"SoundEffects"
)

@onready var score_label: Label = $UI/ScoreLabel

@onready var ammo_container: HBoxContainer = (
	$UI/AmmoContainer
)

@onready var ammo_label: Label = (
	$UI/AmmoContainer/AmmoLabel
)

@onready var ammo_icon: TextureRect = (
	$UI/AmmoContainer/AmmoIcon
)

@onready var heart1: TextureRect = $"UI/Heart 1"
@onready var heart2: TextureRect = $"UI/Heart 2"
@onready var heart3: TextureRect = $"UI/Heart 3"

@onready var game_over_panel: Control = (
	$UI/GameOverPanel
)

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
# HUD ELEMENTS
# =====================================

var hud_background: ColorRect
var hud_separator: ColorRect

var lives_caption: Label
var ammo_caption: Label
var level_caption: Label
var score_caption: Label

var level_value: Label
var reload_bar: ProgressBar

var hud_dividers: Array[ColorRect] = []

var pause_button: Button
var exit_button: Button
var difficulty_label: Label


# =====================================
# MENU ELEMENTS
# =====================================

var menu_overlay: Control
var menu_title: Label
var menu_best_score: Label
var menu_info: Label
var menu_action_button: Button
var menu_sound_button: Button
var menu_exit_button: Button

var game_over_exit_button: Button


# =====================================
# EXIT CONFIRMATION
# =====================================

var exit_overlay: Control
var exit_confirm_button: Button

var exit_confirmation_open: bool = false
var resume_after_cancel: bool = false


# =====================================
# ICONS
# =====================================

var pause_icon: ImageTexture
var play_icon: ImageTexture
var exit_icon: ImageTexture


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	process_mode = Node.PROCESS_MODE_ALWAYS

	# Freeze gameplay objects when paused.
	for child in get_children():
		child.process_mode = Node.PROCESS_MODE_PAUSABLE

	# Keep UI interactive during pause.
	ui.process_mode = Node.PROCESS_MODE_ALWAYS

	if sound_effects != null:
		sound_effects.process_mode = Node.PROCESS_MODE_ALWAYS

	# Configure enemy spawn timer.
	enemy_spawn_timer.stop()
	enemy_spawn_timer.one_shot = true
	enemy_spawn_timer.autostart = false

	if not enemy_spawn_timer.timeout.is_connected(_spawn_enemy):
		enemy_spawn_timer.timeout.connect(_spawn_enemy)

	if not restart_button.pressed.is_connected(_restart_game):
		restart_button.pressed.connect(_restart_game)

	if not player.shot_fired.is_connected(_on_player_shot):
		player.shot_fired.connect(_on_player_shot)

	# Generate graphical control icons.
	pause_icon = create_control_icon("pause")
	play_icon = create_control_icon("play")
	exit_icon = create_control_icon("exit")

	load_settings()

	# Generate interface.
	create_hud_background()
	create_hud_labels()
	create_reload_bar()
	create_pause_button()
	create_exit_button()
	create_difficulty_label()
	create_menu()
	create_exit_confirmation()
	create_game_over_exit_button()

	game_over_panel.hide()

	update_ui()
	layout_hud()

	get_viewport().size_changed.connect(layout_hud)

	# Set the initial player position.
	reset_player_position()

	# Remove duplicate HUD elements.
	call_deferred("_finalize_hud")

	if restart_directly:

		restart_directly = false
		_start_game()

	else:

		show_main_menu()


func _finalize_hud():

	var old_level := ui.get_node_or_null(
		"GameplayLevelLabel"
	) as CanvasItem

	if old_level != null:
		old_level.self_modulate.a = 0.0

	var old_separator := ui.get_node_or_null(
		"HUDSeparator"
	) as CanvasItem

	if old_separator != null:
		old_separator.hide()

	layout_hud()

	print("Retro Strike HUD initialized successfully")


# =====================================
# PLAYER STARTING POSITION
# =====================================

func reset_player_position():

	var screen_size := get_viewport_rect().size

	# Horizontal center of the screen.
	var spawn_x := screen_size.x / 2.0

	# Position above the bottom edge.
	var spawn_y := (
		screen_size.y - maxf(player_bottom_margin, 40.0)
	)

	player.position = Vector2(
		spawn_x,
		spawn_y
	)

	player.velocity = Vector2.ZERO


# =====================================
# FRAME UPDATE
# =====================================

func _process(delta: float):

	if state != GameState.PLAYING:
		return

	update_reload_bar()

	if notification_remaining > 0.0:

		notification_remaining -= delta

		if notification_remaining <= 0.0:
			difficulty_label.hide()


# =====================================
# KEYBOARD INPUT
# =====================================

func _input(event):

	if event is InputEventKey:

		if not event.pressed or event.echo:
			return

		if event.keycode == KEY_ESCAPE:

			if exit_confirmation_open:

				_cancel_exit()

			elif state == GameState.PLAYING:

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

	menu_action_button.text = "START GAME"
	menu_action_button.icon = null
	menu_action_button.tooltip_text = "Start Game"

	update_sound_button()

	set_hud_visible(false)

	game_over_panel.hide()
	menu_overlay.show()

	get_tree().paused = true


# =====================================
# START GAME
# =====================================

func _start_game():

	state = GameState.PLAYING

	# Always start from the bottom-center.
	reset_player_position()

	player.can_control = true

	menu_overlay.hide()
	game_over_panel.hide()

	pause_button.icon = pause_icon
	pause_button.tooltip_text = "Pause Game (ESC)"

	set_hud_visible(true)

	get_tree().paused = false

	_set_random_spawn_time()


# =====================================
# PAUSE AND RESUME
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
		+ "Press ESC or Play to continue."
	)

	menu_action_button.text = ""
	menu_action_button.icon = play_icon
	menu_action_button.expand_icon = true

	menu_action_button.add_theme_constant_override(
		"icon_max_width",
		28
	)

	menu_action_button.tooltip_text = (
		"Resume Game (ESC)"
	)

	pause_button.icon = play_icon
	pause_button.tooltip_text = "Resume Game (ESC)"

	update_sound_button()

	menu_overlay.show()

	get_tree().paused = true


func resume_game():

	if state != GameState.PAUSED:
		return

	if exit_confirmation_open:
		return

	state = GameState.PLAYING

	# Resume without resetting player position.
	player.can_control = true

	menu_overlay.hide()

	pause_button.icon = pause_icon
	pause_button.tooltip_text = "Pause Game (ESC)"

	get_tree().paused = false

	update_reload_bar()


func toggle_pause():

	if state == GameState.PLAYING:

		pause_game()

	elif state == GameState.PAUSED:

		resume_game()


func _on_menu_action():

	if exit_confirmation_open:
		return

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

	enemy.difficulty_multiplier = (
		get_speed_multiplier()
	)

	var random_x := randf_range(
		60.0,
		get_viewport_rect().size.x - 60.0
	)

	enemy.position = Vector2(
		random_x,
		-120.0
	)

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

	return clampi(
		floori(float(score) / maxi(points_per_level, 1)),
		0,
		maxi(max_difficulty, 0)
	)


func get_speed_multiplier() -> float:

	return 1.0 + get_difficulty() * speed_increase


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
# SCORING AND DAMAGE
# =====================================

func _on_enemy_destroyed(points, enemy):

	if state != GameState.PLAYING:
		return

	score += points

	if score > best_score:

		best_score = score

		save_settings()

	update_ui()
	check_difficulty_change()

	create_explosion(
		enemy.global_position,
		points
	)

	play_sound("explosion")


func _on_enemy_hit_player():

	if state != GameState.PLAYING:
		return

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


func update_ui():

	score_label.text = str(score).pad_zeros(4)

	heart1.visible = lives >= 1
	heart2.visible = lives >= 2
	heart3.visible = lives >= 3

	if level_value != null:

		level_value.text = str(
			get_difficulty() + 1
		).pad_zeros(2)


# =====================================
# HUD BACKGROUND
# =====================================

func create_hud_background():

	hud_background = ColorRect.new()

	hud_background.name = "HUDBackground"

	hud_background.color = Color(
		0.025,
		0.045,
		0.085,
		0.96
	)

	hud_background.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	hud_background.z_index = -1

	ui.add_child(hud_background)

	ui.move_child(hud_background, 0)

	hud_background.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_WIDE
	)

	hud_background.offset_bottom = hud_height

	# Cyan bottom border.
	hud_separator = ColorRect.new()

	hud_separator.name = "MainHUDSeparator"

	hud_separator.color = Color("#347D9F")

	hud_separator.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	ui.add_child(hud_separator)

	hud_separator.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_WIDE
	)

	hud_separator.offset_top = hud_height - 1.0
	hud_separator.offset_bottom = hud_height


# =====================================
# HUD LABELS
# =====================================

func create_hud_labels():

	lives_caption = make_hud_caption("LIVES")
	ammo_caption = make_hud_caption("AMMO")
	level_caption = make_hud_caption("LEVEL")
	score_caption = make_hud_caption("SCORE")

	level_value = Label.new()

	level_value.name = "HUDLevelValue"

	level_value.text = "01"

	level_value.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	level_value.add_theme_font_override(
		"font",
		score_label.get_theme_font("font")
	)

	level_value.add_theme_color_override(
		"font_color",
		Color("#6FE0FF")
	)

	ui.add_child(level_value)

	score_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT
	)

	score_label.vertical_alignment = (
		VERTICAL_ALIGNMENT_CENTER
	)

	score_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	ammo_label.vertical_alignment = (
		VERTICAL_ALIGNMENT_CENTER
	)

	ammo_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	# Preserve existing bullet texture.
	ammo_icon.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	ammo_icon.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	ammo_icon.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	ammo_container.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	ammo_container.alignment = (
		BoxContainer.ALIGNMENT_BEGIN
	)

	ammo_container.add_theme_constant_override(
		"separation",
		5
	)

	# Configure heart icons.
	for heart in [heart1, heart2, heart3]:

		heart.expand_mode = (
			TextureRect.EXPAND_IGNORE_SIZE
		)

		heart.stretch_mode = (
			TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		)

		heart.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE
		)

	# HUD text outlines.
	for value_label in [
		score_label,
		ammo_label,
		level_value
	]:

		value_label.add_theme_color_override(
			"font_outline_color",
			Color("#020611")
		)

		value_label.add_theme_constant_override(
			"outline_size",
			3
		)

	# Vertical HUD dividers.
	for i in range(4):

		var divider := ColorRect.new()

		divider.color = Color("#29465E")

		divider.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE
		)

		ui.add_child(divider)

		hud_dividers.append(divider)


func make_hud_caption(
	caption_text: String
) -> Label:

	var new_label := Label.new()

	new_label.text = caption_text

	new_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	new_label.add_theme_font_size_override(
		"font_size",
		11
	)

	new_label.add_theme_color_override(
		"font_color",
		Color("#8CA7C4")
	)

	ui.add_child(new_label)

	return new_label


# =====================================
# RESPONSIVE HUD POSITIONING
# =====================================

func place_control(
	control: Control,
	new_position: Vector2,
	new_size: Vector2
):

	control.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_LEFT
	)

	control.position = new_position
	control.size = new_size


func layout_hud():

	if hud_background == null:
		return

	var width := get_viewport_rect().size.x

	var s := clampf(
		width / 960.0,
		0.65,
		2.0
	)

	var height := hud_height * s
	var padding := hud_padding * s

	var button_size := hud_button_size * s

	var gap := 8.0 * s

	var caption_y := 5.0 * s
	var value_y := 22.0 * s

	var value_height := 32.0 * s

	var exit_x := (
		width - padding - button_size
	)

	var pause_x := (
		exit_x - gap - button_size
	)

	var available_width := (
		pause_x - padding - 12.0 * s
	)

	var lives_x := padding

	var ammo_x := (
		padding + available_width * 0.23
	)

	var level_x := (
		padding + available_width * 0.51
	)

	var score_x := (
		padding + available_width * 0.72
	)

	# HUD background.
	hud_background.offset_bottom = height

	hud_separator.offset_top = height - 1.0 * s
	hud_separator.offset_bottom = height

	# Caption sizes.
	for caption_label in [
		lives_caption,
		ammo_caption,
		level_caption,
		score_caption
	]:

		caption_label.add_theme_font_size_override(
			"font_size",
			int(11.0 * s)
		)

	# Main HUD font sizes.
	for value_label in [
		ammo_label,
		level_value,
		score_label
	]:

		value_label.add_theme_font_size_override(
			"font_size",
			int(hud_font_size * s)
		)

	# LIVES.
	place_control(
		lives_caption,
		Vector2(lives_x, caption_y),
		Vector2(100.0 * s, 15.0 * s)
	)

	var hearts := [heart1, heart2, heart3]

	for i in range(hearts.size()):

		var size_value := heart_size * s

		place_control(
			hearts[i],
			Vector2(
				lives_x + i * (size_value + 6.0 * s),
				value_y + 3.0 * s
			),
			Vector2(size_value, size_value)
		)

	# AMMO.
	place_control(
		ammo_caption,
		Vector2(ammo_x, caption_y),
		Vector2(100.0 * s, 15.0 * s)
	)

	ammo_icon.custom_minimum_size = Vector2(
		ammo_icon_width * s,
		ammo_icon_height * s
	)

	place_control(
		ammo_container,
		Vector2(ammo_x, value_y),
		Vector2(
			maxf(
				level_x - ammo_x - 20.0 * s,
				0.0
			),
			value_height
		)
	)

	ammo_container.add_theme_constant_override(
		"separation",
		int(5.0 * s)
	)

	# LEVEL.
	place_control(
		level_caption,
		Vector2(level_x, caption_y),
		Vector2(100.0 * s, 15.0 * s)
	)

	place_control(
		level_value,
		Vector2(level_x, value_y),
		Vector2(80.0 * s, value_height)
	)

	# SCORE.
	place_control(
		score_caption,
		Vector2(score_x, caption_y),
		Vector2(100.0 * s, 15.0 * s)
	)

	place_control(
		score_label,
		Vector2(score_x, value_y),
		Vector2(
			maxf(
				pause_x - score_x - 15.0 * s,
				0.0
			),
			value_height
		)
	)

	# PAUSE and EXIT.
	var button_y := (
		(height - button_size) / 2.0
	)

	place_control(
		pause_button,
		Vector2(pause_x, button_y),
		Vector2(button_size, button_size)
	)

	place_control(
		exit_button,
		Vector2(exit_x, button_y),
		Vector2(button_size, button_size)
	)

	for control_button in [
		pause_button,
		exit_button
	]:

		control_button.add_theme_constant_override(
			"icon_max_width",
			int(24.0 * s)
		)

	# HUD dividers.
	var divider_positions := [
		ammo_x - 12.0 * s,
		level_x - 12.0 * s,
		score_x - 12.0 * s,
		pause_x - 12.0 * s
	]

	for i in range(hud_dividers.size()):

		place_control(
			hud_dividers[i],
			Vector2(
				divider_positions[i],
				10.0 * s
			),
			Vector2(
				1.0,
				height - 20.0 * s
			)
		)

	# Reload progress bar.
	place_control(
		reload_bar,
		Vector2(
			ammo_x,
			height - 10.0 * s
		),
		Vector2(
			maxf(
				level_x - ammo_x - 24.0 * s,
				0.0
			),
			5.0 * s
		)
	)

	# Difficulty notification below HUD.
	difficulty_label.offset_top = (
		height + 12.0 * s
	)

	difficulty_label.offset_bottom = (
		height + 65.0 * s
	)


# =====================================
# SHOW AND HIDE HUD
# =====================================

func set_hud_visible(show_hud: bool):

	var controls := [
		hud_background,
		hud_separator,
		lives_caption,
		ammo_caption,
		level_caption,
		score_caption,
		level_value,
		score_label,
		ammo_container,
		pause_button,
		exit_button
	]

	for control in controls:

		control.visible = show_hud

	for divider in hud_dividers:

		divider.visible = show_hud

	heart1.visible = show_hud and lives >= 1
	heart2.visible = show_hud and lives >= 2
	heart3.visible = show_hud and lives >= 3

	if not show_hud:

		reload_bar.hide()
		difficulty_label.hide()


# =====================================
# RELOAD PROGRESS BAR
# =====================================

func create_reload_bar():

	reload_bar = ProgressBar.new()

	reload_bar.name = "ReloadProgressBar"

	reload_bar.min_value = 0.0
	reload_bar.max_value = 1.0
	reload_bar.step = 0.01
	reload_bar.value = 0.0

	reload_bar.show_percentage = false

	reload_bar.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	reload_bar.add_theme_stylebox_override(
		"background",
		make_style_box(
			Color("#263448"),
			Color("#41566F"),
			0,
			2
		)
	)

	reload_bar.add_theme_stylebox_override(
		"fill",
		make_style_box(
			Color("#4BE0FF"),
			Color("#4BE0FF"),
			0,
			2
		)
	)

	ui.add_child(reload_bar)

	reload_bar.hide()


func update_reload_bar():

	if player.is_reloading:

		reload_bar.value = (
			player.get_reload_progress()
		)

		reload_bar.show()

		ammo_label.text = "00"

		ammo_label.modulate = Color("#FF6B79")

	else:

		reload_bar.hide()

		ammo_label.text = str(
			player.current_ammo
		)

		if player.current_ammo <= 5:

			ammo_label.modulate = Color("#FFB454")

		else:

			ammo_label.modulate = Color.WHITE


# =====================================
# PAUSE AND EXIT BUTTONS
# =====================================

func create_pause_button():

	pause_button = Button.new()

	pause_button.name = "PauseButton"

	pause_button.icon = pause_icon

	pause_button.tooltip_text = "Pause Game (ESC)"

	configure_icon_button(pause_button)

	style_button(pause_button, false)

	ui.add_child(pause_button)

	pause_button.pressed.connect(toggle_pause)


func create_exit_button():

	exit_button = Button.new()

	exit_button.name = "ExitButton"

	exit_button.icon = exit_icon

	exit_button.tooltip_text = "Exit Game"

	configure_icon_button(exit_button)

	style_exit_button(exit_button)

	ui.add_child(exit_button)

	exit_button.pressed.connect(_request_exit)


func configure_icon_button(button: Button):

	button.text = ""

	button.icon_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	button.vertical_icon_alignment = (
		VERTICAL_ALIGNMENT_CENTER
	)

	button.expand_icon = true

	button.focus_mode = Control.FOCUS_NONE

	button.add_theme_constant_override(
		"icon_max_width",
		24
	)


# =====================================
# SVG ICON GENERATION
# =====================================

func create_control_icon(
	icon_type: String
) -> ImageTexture:

	var shape: String = ""

	match icon_type:

		"pause":

			shape = """
			<rect x="12" y="8" width="8"
			height="32" rx="2" fill="#9EEAFF"/>
			<rect x="28" y="8" width="8"
			height="32" rx="2" fill="#9EEAFF"/>
			"""

		"play":

			shape = """
			<path d="M13 8 L39 24 L13 40 Z"
			fill="#9EEAFF"
			stroke="#9EEAFF"
			stroke-width="2"
			stroke-linejoin="round"/>
			"""

		"exit":

			shape = """
			<path d="M12 12 L36 36 M36 12 L12 36"
			fill="none"
			stroke="#FF8995"
			stroke-width="5"
			stroke-linecap="round"/>
			"""

	var svg := (
		'<svg xmlns="http://www.w3.org/2000/svg" '
		+ 'width="48" height="48" '
		+ 'viewBox="0 0 48 48">'
		+ shape
		+ '</svg>'
	)

	var image := Image.new()

	var result := image.load_svg_from_string(svg)

	if result != OK:

		push_warning(
			"Could not generate icon: " + icon_type
		)

		return null

	return ImageTexture.create_from_image(image)


# =====================================
# DIFFICULTY NOTIFICATION
# =====================================

func create_difficulty_label():

	difficulty_label = make_menu_label(
		"",
		18,
		Color("#FFD65C")
	)

	difficulty_label.name = "DifficultyNotification"

	difficulty_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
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

	difficulty_label.offset_top = hud_height + 12.0
	difficulty_label.offset_bottom = hud_height + 65.0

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

	# Dark screen overlay.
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

	var center := CenterContainer.new()

	menu_overlay.add_child(center)

	center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	center.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	menu_overlay.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	# Main menu panel.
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
	panel_style.content_margin_top = 18.0
	panel_style.content_margin_bottom = 18.0

	menu_panel.add_theme_stylebox_override(
		"panel",
		panel_style
	)

	center.add_child(menu_panel)

	var menu_box := VBoxContainer.new()

	menu_box.add_theme_constant_override(
		"separation",
		8
	)

	menu_panel.add_child(menu_box)

	# Game title.
	menu_title = make_menu_label(
		"RETRO STRIKE",
		30,
		Color("#78E6FF")
	)

	menu_title.add_theme_font_override(
		"font",
		score_label.get_theme_font("font")
	)

	menu_box.add_child(menu_title)

	# Best score.
	menu_best_score = make_menu_label(
		"BEST SCORE: 0000",
		18,
		Color("#FFD65C")
	)

	menu_box.add_child(menu_best_score)

	# Instructions.
	menu_info = make_menu_label(
		"",
		16,
		Color("#C5D6EB")
	)

	menu_box.add_child(menu_info)

	# Start and Resume button.
	menu_action_button = Button.new()

	menu_action_button.text = "START GAME"

	menu_action_button.custom_minimum_size = Vector2(
		0.0,
		42.0
	)

	menu_action_button.focus_mode = (
		Control.FOCUS_NONE
	)

	menu_action_button.icon_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	style_button(
		menu_action_button,
		true
	)

	menu_box.add_child(menu_action_button)

	menu_action_button.pressed.connect(
		_on_menu_action
	)

	# Sound button.
	menu_sound_button = Button.new()

	menu_sound_button.custom_minimum_size = Vector2(
		0.0,
		34.0
	)

	menu_sound_button.focus_mode = (
		Control.FOCUS_NONE
	)

	style_button(
		menu_sound_button,
		false
	)

	menu_box.add_child(menu_sound_button)

	menu_sound_button.pressed.connect(
		_toggle_sound
	)

	# Exit button.
	menu_exit_button = Button.new()

	menu_exit_button.text = "EXIT GAME"

	menu_exit_button.custom_minimum_size = Vector2(
		0.0,
		34.0
	)

	menu_exit_button.focus_mode = (
		Control.FOCUS_NONE
	)

	style_exit_button(menu_exit_button)

	menu_box.add_child(menu_exit_button)

	menu_exit_button.pressed.connect(
		_request_exit
	)

	update_sound_button()

	menu_overlay.hide()


# =====================================
# EXIT CONFIRMATION WINDOW
# =====================================

func create_exit_confirmation():

	exit_overlay = Control.new()

	exit_overlay.name = "ExitConfirmation"

	exit_overlay.z_index = 200

	exit_overlay.mouse_filter = (
		Control.MOUSE_FILTER_STOP
	)

	ui.add_child(exit_overlay)

	exit_overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Dark overlay.
	var dim := ColorRect.new()

	dim.color = Color(
		0.0,
		0.0,
		0.02,
		0.80
	)

	dim.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	exit_overlay.add_child(dim)

	dim.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Center confirmation.
	var center := CenterContainer.new()

	exit_overlay.add_child(center)

	center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	var panel := PanelContainer.new()

	panel.custom_minimum_size = Vector2(
		390.0,
		0.0
	)

	var style := make_style_box(
		Color("#101B2D"),
		Color("#98616C"),
		2,
		8
	)

	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 24.0
	style.content_margin_bottom = 24.0

	panel.add_theme_stylebox_override(
		"panel",
		style
	)

	center.add_child(panel)

	var content := VBoxContainer.new()

	content.add_theme_constant_override(
		"separation",
		16
	)

	panel.add_child(content)

	# Confirmation title.
	var heading := make_menu_label(
		"EXIT GAME?",
		28,
		Color("#FF8995")
	)

	content.add_child(heading)

	var message_text := (
		"Are you sure you want to exit?\n"
		+ "Your best score will be saved."
	)

	if OS.has_feature("web"):

		message_text = (
			"Return to the main menu?\n"
			+ "Your best score will be saved."
		)

	var message := make_menu_label(
		message_text,
		16,
		Color("#C5D6EB")
	)

	content.add_child(message)

	var buttons := HBoxContainer.new()

	buttons.add_theme_constant_override(
		"separation",
		12
	)

	content.add_child(buttons)

	# Cancel button.
	var cancel := Button.new()

	cancel.text = "CANCEL"

	cancel.custom_minimum_size = Vector2(
		0.0,
		42.0
	)

	cancel.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	style_button(cancel, false)

	buttons.add_child(cancel)

	cancel.pressed.connect(_cancel_exit)

	# Confirm Exit button.
	exit_confirm_button = Button.new()

	exit_confirm_button.text = "EXIT"

	if OS.has_feature("web"):

		exit_confirm_button.text = "MAIN MENU"

	exit_confirm_button.custom_minimum_size = Vector2(
		0.0,
		42.0
	)

	exit_confirm_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	style_exit_button(exit_confirm_button)

	buttons.add_child(exit_confirm_button)

	exit_confirm_button.pressed.connect(
		_confirm_exit
	)

	exit_overlay.hide()


func _request_exit():

	if exit_confirmation_open:
		return

	resume_after_cancel = (
		state == GameState.PLAYING
	)

	if resume_after_cancel:

		pause_game()

	exit_confirmation_open = true

	exit_overlay.show()

	get_tree().paused = true


func _cancel_exit():

	exit_confirmation_open = false

	exit_overlay.hide()

	if resume_after_cancel:

		resume_after_cancel = false

		resume_game()


func _confirm_exit():

	save_settings()

	exit_confirmation_open = false

	get_tree().paused = false

	# Web version returns to main menu.
	if OS.has_feature("web"):

		restart_directly = false

		get_tree().reload_current_scene()

	else:

		# Close the fullscreen desktop game.
		get_tree().quit()


# =====================================
# GAME OVER EXIT BUTTON
# =====================================

func create_game_over_exit_button():

	game_over_exit_button = Button.new()

	game_over_exit_button.name = (
		"GameOverExitButton"
	)

	game_over_exit_button.icon = exit_icon

	game_over_exit_button.tooltip_text = (
		"Exit Game"
	)

	configure_icon_button(
		game_over_exit_button
	)

	style_exit_button(
		game_over_exit_button
	)

	game_over_panel.add_child(
		game_over_exit_button
	)

	game_over_exit_button.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT
	)

	game_over_exit_button.offset_left = -44.0
	game_over_exit_button.offset_right = -8.0

	game_over_exit_button.offset_top = 8.0
	game_over_exit_button.offset_bottom = 44.0

	game_over_exit_button.pressed.connect(
		_request_exit
	)


# =====================================
# DESIGN HELPERS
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

	var normal_color := Color("#172539")

	if primary:

		normal_color = Color("#176383")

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
			5
		)
	)

	button.add_theme_stylebox_override(
		"hover",
		make_style_box(
			Color("#237CA0"),
			Color("#78E6FF"),
			1,
			5
		)
	)

	button.add_theme_stylebox_override(
		"pressed",
		make_style_box(
			Color("#103B53"),
			Color("#78E6FF"),
			1,
			5
		)
	)


func style_exit_button(button: Button):

	button.add_theme_font_size_override(
		"font_size",
		16
	)

	button.add_theme_color_override(
		"font_color",
		Color("#FF8995")
	)

	button.add_theme_color_override(
		"font_hover_color",
		Color.WHITE
	)

	button.add_theme_stylebox_override(
		"normal",
		make_style_box(
			Color("#321A29"),
			Color("#9E4756"),
			1,
			5
		)
	)

	button.add_theme_stylebox_override(
		"hover",
		make_style_box(
			Color("#652D3D"),
			Color("#FF8995"),
			1,
			5
		)
	)

	button.add_theme_stylebox_override(
		"pressed",
		make_style_box(
			Color("#491D2D"),
			Color("#FF8995"),
			1,
			5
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

	if config.load(SAVE_PATH) == OK:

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

	if config.save(SAVE_PATH) != OK:

		push_warning(
			"Could not save Retro Strike settings."
		)


# =====================================
# ENEMY EXPLOSION
# =====================================

func create_explosion(
	explosion_position: Vector2,
	reward: int
):

	var effect := Node2D.new()

	effect.process_mode = (
		Node.PROCESS_MODE_PAUSABLE
	)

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

	# Explosion particles.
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

		var target_position := (
			direction * randf_range(25.0, 75.0)
		)

		var duration := randf_range(
			0.25,
			0.5
		)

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

		tween.tween_property(
			particle,
			"modulate:a",
			0.0,
			duration
		)

		tween.tween_property(
			particle,
			"scale",
			Vector2(0.1, 0.1),
			duration
		)

	# Floating score reward.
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
	difficulty_label.hide()

	pause_button.hide()
	exit_button.hide()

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
# RESTART
# =====================================

func _restart_game():

	restart_directly = true

	get_tree().paused = false

	get_tree().reload_current_scene()
