
extends Node

# =====================================
# DESIGN SETTINGS
# =====================================

@export_group("Game Over Design")

@export var panel_width: float = 540.0
@export var title_font_size: int = 40
@export var score_font_size: int = 64
@export var animation_duration: float = 0.45
@export var background_darkness: float = 0.72

const COLOR_BACKGROUND = Color("#0B1527")
const COLOR_BORDER = Color("#385E7C")
const COLOR_CYAN = Color("#9EEAFF")
const COLOR_RED = Color("#FF6578")
const COLOR_GOLD = Color("#FFD66A")
const COLOR_MUTED = Color("#8CA7C4")
const COLOR_WHITE = Color("#EFFAFF")

const STATE_MENU = 0
const STATE_PLAYING = 1
const STATE_PAUSED = 2
const STATE_GAME_OVER = 3


# =====================================
# GAME REFERENCES
# =====================================

var main
var ui: CanvasLayer
var arcade_font: Font

var old_game_over_panel: Control

var initialized: bool = false
var screen_displayed: bool = false


# =====================================
# GAMEPLAY STATISTICS
# =====================================

var survival_time: float = 0.0
var enemies_destroyed: int = 0
var shots_fired: int = 0
var starting_best_score: int = 0


# =====================================
# GAME OVER UI
# =====================================

var overlay: Control
var dim_background: ColorRect

var results_center: CenterContainer

var panel: PanelContainer
var content: VBoxContainer

var final_score_label: Label
var best_score_label: Label
var level_label: Label
var enemies_label: Label
var survival_label: Label
var shots_label: Label

var high_score_message: Label

var play_again_button: Button
var main_menu_button: Button
var exit_button: Button


# =====================================
# EXIT CONFIRMATION UI
# =====================================

var confirmation_center: CenterContainer
var confirmation_panel: PanelContainer

var cancel_button: Button
var confirm_exit_button: Button

var confirmation_open: bool = false
var navigation_pending: bool = false


# =====================================
# ANIMATION
# =====================================

var entrance_tween: Tween
var score_tween: Tween

var target_panel_scale: Vector2 = Vector2.ONE


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	process_mode = Node.PROCESS_MODE_ALWAYS

	call_deferred("_initialize")


func _initialize():

	process_mode = Node.PROCESS_MODE_ALWAYS

	main = get_parent()

	ui = main.get_node("UI")

	old_game_over_panel = ui.get_node(
		"GameOverPanel"
	)

	var original_score_label: Label = ui.get_node(
		"ScoreLabel"
	)

	arcade_font = original_score_label.get_theme_font(
		"font"
	)

	starting_best_score = int(
		main.get("best_score")
	)

	# Track fired ammunition.
	var player = main.get_node("Player")

	if not player.shot_fired.is_connected(_on_shot_fired):

		player.shot_fired.connect(
			_on_shot_fired
		)

	# Track destroyed enemies.
	if not main.child_entered_tree.is_connected(_on_child_entered):

		main.child_entered_tree.connect(
			_on_child_entered
		)

	# Create both interfaces.
	create_game_over_screen()
	create_exit_confirmation()

	get_viewport().size_changed.connect(
		_on_viewport_resized
	)

	initialized = true

	print(
		"Milestone 6 Game Over screen initialized successfully"
	)


# =====================================
# FRAME UPDATE
# =====================================

func _process(delta: float):

	if not initialized:
		return

	var current_state := int(
		main.get("state")
	)

	# Count survival time during active gameplay.
	if (
		current_state == STATE_PLAYING
		and not get_tree().paused
	):

		survival_time += delta

	# Detect Game Over.
	if (
		current_state == STATE_GAME_OVER
		and not screen_displayed
	):

		show_game_over()

	# Keep the original panel hidden.
	if current_state == STATE_GAME_OVER:

		old_game_over_panel.hide()


# =====================================
# MILESTONE 6 INPUT PROTECTION
# =====================================

func interface_is_blocked() -> bool:

	if not is_instance_valid(main):

		return false

	if is_instance_valid(main.milestone6):

		return main.milestone6.blocks_game_input()

	return false


# =====================================
# KEYBOARD INPUT
# =====================================

func _input(event):

	if not initialized:
		return

	if not screen_displayed:
		return

	# Prevent conflicts with Milestone 6 interfaces.
	if interface_is_blocked():

		return

	if event is InputEventKey:

		if not event.pressed or event.echo:

			return

		# ESC cancels the confirmation.
		if event.keycode == KEY_ESCAPE:

			if confirmation_open:

				_cancel_exit()

				get_viewport().set_input_as_handled()

		# Enter confirms Exit when the dialog is open.
		elif event.keycode == KEY_ENTER:

			if confirmation_open:

				_confirm_exit()

				get_viewport().set_input_as_handled()


# =====================================
# STATISTICS TRACKING
# =====================================

func _on_shot_fired():

	if int(main.get("state")) == STATE_PLAYING:

		shots_fired += 1


func _on_child_entered(child: Node):

	if child.has_signal("destroyed"):

		if not child.is_connected(
			"destroyed",
			_on_enemy_destroyed
		):

			child.connect(
				"destroyed",
				_on_enemy_destroyed
			)


func _on_enemy_destroyed(_points: int):

	if int(main.get("state")) == STATE_PLAYING:

		enemies_destroyed += 1


# =====================================
# CREATE GAME OVER INTERFACE
# =====================================

func create_game_over_screen():

	overlay = Control.new()

	overlay.name = "PolishedGameOver"

	overlay.z_index = 110

	overlay.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	overlay.mouse_filter = (
		Control.MOUSE_FILTER_STOP
	)

	ui.add_child(overlay)

	overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Cinematic dark background.
	dim_background = ColorRect.new()

	dim_background.color = Color(
		0.005,
		0.01,
		0.035,
		clampf(background_darkness, 0.0, 1.0)
	)

	dim_background.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	overlay.add_child(dim_background)

	dim_background.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Center the complete results panel.
	results_center = CenterContainer.new()

	results_center.name = "ResultsCenter"

	results_center.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	results_center.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	overlay.add_child(results_center)

	results_center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Results panel.
	panel = PanelContainer.new()

	panel.custom_minimum_size = Vector2(
		panel_width,
		0.0
	)

	var panel_style := make_style(
		COLOR_BACKGROUND,
		COLOR_BORDER,
		2,
		12
	)

	panel_style.content_margin_left = 26.0
	panel_style.content_margin_right = 26.0
	panel_style.content_margin_top = 18.0
	panel_style.content_margin_bottom = 18.0

	panel_style.shadow_color = Color(
		0.0,
		0.0,
		0.0,
		0.55
	)

	panel_style.shadow_size = 12

	panel.add_theme_stylebox_override(
		"panel",
		panel_style
	)

	results_center.add_child(panel)

	# Vertical content.
	content = VBoxContainer.new()

	content.add_theme_constant_override(
		"separation",
		10
	)

	panel.add_child(content)

	create_header()
	create_score_panel()
	create_statistics_panel()
	create_action_buttons()
	create_footer()

	# Automatically resize when Milestone 6 adds
	# the cloud status and leaderboard buttons.
	content.minimum_size_changed.connect(
		_on_content_size_changed
	)

	overlay.hide()


# =====================================
# DYNAMIC CONTENT RESIZING
# =====================================

func _on_content_size_changed():

	if not screen_displayed:

		return

	call_deferred("update_panel_scale")


# =====================================
# WARNING HEADER
# =====================================

func create_header():

	var warning_icon := TextureRect.new()

	warning_icon.texture = create_warning_texture()

	warning_icon.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	warning_icon.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	warning_icon.custom_minimum_size = Vector2(
		0.0,
		58.0
	)

	warning_icon.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	content.add_child(warning_icon)

	var game_name := make_label(
		"R E T R O   S T R I K E",
		13,
		COLOR_MUTED
	)

	content.add_child(game_name)

	var title_label := make_label(
		"MISSION FAILED",
		title_font_size,
		COLOR_RED,
		true
	)

	content.add_child(title_label)

	var subtitle := make_label(
		"Your spacecraft has been destroyed.",
		15,
		COLOR_MUTED
	)

	content.add_child(subtitle)


# =====================================
# FINAL SCORE PANEL
# =====================================

func create_score_panel():

	var score_panel := PanelContainer.new()

	var style := make_style(
		Color("#101F33"),
		Color("#416582"),
		1,
		9
	)

	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0

	score_panel.add_theme_stylebox_override(
		"panel",
		style
	)

	content.add_child(score_panel)

	var score_box := VBoxContainer.new()

	score_box.add_theme_constant_override(
		"separation",
		4
	)

	score_panel.add_child(score_box)

	var caption := make_label(
		"F I N A L   S C O R E",
		14,
		COLOR_MUTED
	)

	score_box.add_child(caption)

	final_score_label = make_label(
		"0000",
		score_font_size,
		COLOR_WHITE,
		true
	)

	score_box.add_child(final_score_label)

	high_score_message = make_label(
		"NEW HIGH SCORE",
		18,
		COLOR_GOLD,
		true
	)

	score_box.add_child(high_score_message)

	high_score_message.hide()


# =====================================
# GAMEPLAY STATISTICS
# =====================================

func create_statistics_panel():

	var statistics_grid := GridContainer.new()

	statistics_grid.columns = 2

	statistics_grid.add_theme_constant_override(
		"h_separation",
		10
	)

	statistics_grid.add_theme_constant_override(
		"v_separation",
		10
	)

	content.add_child(statistics_grid)

	best_score_label = create_stat_card(
		statistics_grid,
		"BEST SCORE",
		"0000"
	)

	level_label = create_stat_card(
		statistics_grid,
		"LEVEL REACHED",
		"01"
	)

	enemies_label = create_stat_card(
		statistics_grid,
		"ENEMIES DESTROYED",
		"0"
	)

	survival_label = create_stat_card(
		statistics_grid,
		"SURVIVAL TIME",
		"00:00"
	)

	shots_label = make_label(
		"SHOTS FIRED: 0",
		13,
		COLOR_MUTED
	)

	content.add_child(shots_label)


func create_stat_card(
	parent: Control,
	caption_text: String,
	initial_value: String
) -> Label:

	var stat_panel := PanelContainer.new()

	stat_panel.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	stat_panel.custom_minimum_size = Vector2(
		0.0,
		60.0
	)

	var style := make_style(
		Color("#101C30"),
		Color("#304D66"),
		1,
		8
	)

	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0

	stat_panel.add_theme_stylebox_override(
		"panel",
		style
	)

	parent.add_child(stat_panel)

	var stat_box := VBoxContainer.new()

	stat_box.add_theme_constant_override(
		"separation",
		4
	)

	stat_panel.add_child(stat_box)

	var stat_caption := make_label(
		caption_text,
		12,
		COLOR_MUTED
	)

	stat_box.add_child(stat_caption)

	var value_label := make_label(
		initial_value,
		28,
		COLOR_CYAN
	)

	stat_box.add_child(value_label)

	return value_label


# =====================================
# ACTION BUTTONS
# =====================================

func create_action_buttons():

	# Play Again.
	play_again_button = make_button(
		"PLAY AGAIN",
		Color("#176383"),
		Color("#5ABBD9"),
		Color("#2385A8"),
		COLOR_WHITE
	)

	play_again_button.custom_minimum_size = Vector2(
		0.0,
		46.0
	)

	play_again_button.add_theme_font_size_override(
		"font_size",
		17
	)

	content.add_child(play_again_button)

	play_again_button.pressed.connect(
		_on_play_again
	)

	# Secondary buttons.
	var button_row := HBoxContainer.new()

	button_row.add_theme_constant_override(
		"separation",
		10
	)

	content.add_child(button_row)

	# Main Menu.
	main_menu_button = make_button(
		"MAIN MENU",
		Color("#142239"),
		Color("#41627F"),
		Color("#233E59"),
		COLOR_WHITE
	)

	main_menu_button.custom_minimum_size = Vector2(
		0.0,
		40.0
	)

	main_menu_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	button_row.add_child(main_menu_button)

	main_menu_button.pressed.connect(
		_on_main_menu
	)

	# Exit Game.
	exit_button = make_button(
		"EXIT GAME",
		Color("#321A29"),
		Color("#9E4756"),
		Color("#652D3D"),
		Color("#FF8995")
	)

	exit_button.custom_minimum_size = Vector2(
		0.0,
		40.0
	)

	exit_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	button_row.add_child(exit_button)

	exit_button.pressed.connect(
		_on_exit
	)


# =====================================
# FOOTER
# =====================================

func create_footer():

	var footer := make_label(
		"THE GALAXY NEEDS YOU AGAIN",
		12,
		Color("#7892AC")
	)

	content.add_child(footer)


# =====================================
# EXIT CONFIRMATION
# =====================================

func create_exit_confirmation():

	# Independent confirmation interface.
	confirmation_center = CenterContainer.new()

	confirmation_center.name = "GameOverExitConfirmation"

	confirmation_center.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	confirmation_center.mouse_filter = (
		Control.MOUSE_FILTER_STOP
	)

	confirmation_center.z_index = 10

	overlay.add_child(confirmation_center)

	confirmation_center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Confirmation panel.
	confirmation_panel = PanelContainer.new()

	confirmation_panel.custom_minimum_size = Vector2(
		410.0,
		0.0
	)

	confirmation_panel.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	var style := make_style(
		Color("#101B2D"),
		Color("#B56A7A"),
		2,
		10
	)

	style.content_margin_left = 26.0
	style.content_margin_right = 26.0
	style.content_margin_top = 22.0
	style.content_margin_bottom = 22.0

	style.shadow_color = Color(
		0.0,
		0.0,
		0.0,
		0.6
	)

	style.shadow_size = 15

	confirmation_panel.add_theme_stylebox_override(
		"panel",
		style
	)

	confirmation_center.add_child(
		confirmation_panel
	)

	# Confirmation content.
	var confirmation_content := VBoxContainer.new()

	confirmation_content.add_theme_constant_override(
		"separation",
		16
	)

	confirmation_panel.add_child(
		confirmation_content
	)

	# Warning symbol.
	var warning_icon := TextureRect.new()

	warning_icon.texture = create_warning_texture()

	warning_icon.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	warning_icon.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	warning_icon.custom_minimum_size = Vector2(
		0.0,
		64.0
	)

	warning_icon.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	confirmation_content.add_child(
		warning_icon
	)

	# Confirmation heading.
	var heading := make_label(
		"EXIT GAME?",
		30,
		COLOR_RED,
		true
	)

	confirmation_content.add_child(heading)

	var message_text := (
		"Are you sure you want to exit?\n"
		+ "Your best score will be saved locally."
	)

	if OS.has_feature("web"):

		message_text = (
			"Return to the main menu?\n"
			+ "Your best score will be saved."
		)

	var message := make_label(
		message_text,
		16,
		Color("#C5D6EB")
	)

	confirmation_content.add_child(message)

	# Confirmation action buttons.
	var button_row := HBoxContainer.new()

	button_row.add_theme_constant_override(
		"separation",
		12
	)

	confirmation_content.add_child(
		button_row
	)

	# Cancel button.
	cancel_button = make_button(
		"CANCEL",
		Color("#142239"),
		Color("#4F9BBB"),
		Color("#233E59"),
		COLOR_WHITE
	)

	cancel_button.custom_minimum_size = Vector2(
		0.0,
		44.0
	)

	cancel_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	cancel_button.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	cancel_button.mouse_filter = (
		Control.MOUSE_FILTER_STOP
	)

	button_row.add_child(cancel_button)

	cancel_button.pressed.connect(
		_cancel_exit
	)

	# Confirm Exit button.
	var exit_text := "EXIT"

	if OS.has_feature("web"):

		exit_text = "MAIN MENU"

	confirm_exit_button = make_button(
		exit_text,
		Color("#321A29"),
		Color("#B56A7A"),
		Color("#652D3D"),
		Color("#FF8995")
	)

	confirm_exit_button.custom_minimum_size = Vector2(
		0.0,
		44.0
	)

	confirm_exit_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	confirm_exit_button.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	confirm_exit_button.mouse_filter = (
		Control.MOUSE_FILTER_STOP
	)

	button_row.add_child(confirm_exit_button)

	confirm_exit_button.pressed.connect(
		_confirm_exit
	)

	var keyboard_hint := make_label(
		"ESC - Cancel",
		12,
		COLOR_MUTED
	)

	confirmation_content.add_child(
		keyboard_hint
	)

	confirmation_center.hide()


# =====================================
# DISPLAY GAME OVER SCREEN
# =====================================

func show_game_over():

	# Prevent the screen from being generated twice.
	if screen_displayed:

		return

	screen_displayed = true

	confirmation_open = false

	old_game_over_panel.hide()

	# Hide the gameplay HUD.
	if main.has_method("set_hud_visible"):

		main.set_hud_visible(false)

	var final_score := int(
		main.get("score")
	)

	var best_score := int(
		main.get("best_score")
	)

	var reached_level := int(
		main.get_difficulty()
	) + 1

	# Update gameplay statistics.
	best_score_label.text = str(
		best_score
	).pad_zeros(4)

	level_label.text = str(
		reached_level
	).pad_zeros(2)

	enemies_label.text = str(
		enemies_destroyed
	)

	survival_label.text = format_time(
		survival_time
	)

	shots_label.text = (
		"SHOTS FIRED: "
		+ str(shots_fired)
	)

	high_score_message.visible = (
		final_score > starting_best_score
	)

	final_score_label.text = "0000"

	confirmation_center.hide()
	results_center.show()

	overlay.modulate.a = 0.0

	overlay.show()

	# Milestone6Controller handles cloud submission.
	# Do not submit the same game result here.

	_prepare_entrance(final_score)


# =====================================
# RESPONSIVE LAYOUT
# =====================================

func _prepare_entrance(final_score: int):

	await get_tree().process_frame
	await get_tree().process_frame

	if not is_inside_tree():

		return

	if confirmation_open:

		final_score_label.text = str(
			final_score
		).pad_zeros(4)

		return

	update_panel_scale()

	play_entrance_animation()

	animate_final_score(final_score)


func update_panel_scale():

	if not is_instance_valid(panel):

		return

	var screen_size := (
		get_viewport().get_visible_rect().size
	)

	var panel_size := panel.size

	var available_width := maxf(
		screen_size.x - 60.0,
		1.0
	)

	var available_height := maxf(
		screen_size.y - 44.0,
		1.0
	)

	var horizontal_scale := (
		available_width / maxf(panel_size.x, 1.0)
	)

	var vertical_scale := (
		available_height / maxf(panel_size.y, 1.0)
	)

	var fit_scale := minf(
		1.0,
		minf(
			horizontal_scale,
			vertical_scale
		)
	)

	target_panel_scale = Vector2(
		fit_scale,
		fit_scale
	)

	panel.pivot_offset = panel.size / 2.0

	panel.scale = target_panel_scale


func _on_viewport_resized():

	if not initialized:

		return

	if not screen_displayed:

		return

	if (
		entrance_tween != null
		and entrance_tween.is_valid()
	):

		entrance_tween.kill()

	overlay.modulate.a = 1.0

	call_deferred("update_panel_scale")

	if confirmation_open:

		call_deferred(
			"update_confirmation_scale"
		)


func update_confirmation_scale():

	if not confirmation_open:

		return

	var screen_size := (
		get_viewport().get_visible_rect().size
	)

	var available_width := maxf(
		screen_size.x - 40.0,
		1.0
	)

	var available_height := maxf(
		screen_size.y - 40.0,
		1.0
	)

	var panel_size := confirmation_panel.size

	var fit_scale := minf(
		1.0,
		minf(
			available_width / maxf(panel_size.x, 1.0),
			available_height / maxf(panel_size.y, 1.0)
		)
	)

	confirmation_panel.pivot_offset = (
		confirmation_panel.size / 2.0
	)

	confirmation_panel.scale = Vector2(
		fit_scale,
		fit_scale
	)


# =====================================
# ENTRANCE ANIMATION
# =====================================

func play_entrance_animation():

	if (
		entrance_tween != null
		and entrance_tween.is_valid()
	):

		entrance_tween.kill()

	overlay.modulate.a = 0.0

	panel.pivot_offset = panel.size / 2.0

	panel.scale = target_panel_scale * 0.94

	entrance_tween = create_tween()

	entrance_tween.set_pause_mode(
		Tween.TWEEN_PAUSE_PROCESS
	)

	entrance_tween.set_parallel(true)

	entrance_tween.tween_property(
		overlay,
		"modulate:a",
		1.0,
		animation_duration
	).set_trans(
		Tween.TRANS_CUBIC
	).set_ease(
		Tween.EASE_OUT
	)

	entrance_tween.tween_property(
		panel,
		"scale",
		target_panel_scale,
		animation_duration
	).set_trans(
		Tween.TRANS_CUBIC
	).set_ease(
		Tween.EASE_OUT
	)


# =====================================
# ANIMATED SCORE COUNTER
# =====================================

func animate_final_score(final_score: int):

	if (
		score_tween != null
		and score_tween.is_valid()
	):

		score_tween.kill()

	score_tween = create_tween()

	score_tween.set_pause_mode(
		Tween.TWEEN_PAUSE_PROCESS
	)

	score_tween.tween_method(
		_set_displayed_score,
		0.0,
		float(final_score),
		1.0
	).set_trans(
		Tween.TRANS_CUBIC
	).set_ease(
		Tween.EASE_OUT
	)


func _set_displayed_score(value: float):

	final_score_label.text = str(
		int(round(value))
	).pad_zeros(4)


# =====================================
# PLAY AGAIN
# =====================================

func _on_play_again():

	if confirmation_open or navigation_pending:

		return

	if interface_is_blocked():

		return

	navigation_pending = true

	main.save_settings()

	# The updated Main script handles the
	# new mission countdown after restarting.
	main._restart_game()


# =====================================
# RETURN TO MAIN MENU
# =====================================

func _on_main_menu():

	if confirmation_open or navigation_pending:

		return

	if interface_is_blocked():

		return

	navigation_pending = true

	main.save_settings()

	# SupabaseManager Autoload preserves
	# the player's current authenticated session.

	get_tree().paused = false

	get_tree().reload_current_scene()


# =====================================
# OPEN EXIT CONFIRMATION
# =====================================

func _on_exit():

	if confirmation_open or navigation_pending:

		return

	if interface_is_blocked():

		return

	confirmation_open = true

	# Stop any unfinished entrance animation.
	if (
		entrance_tween != null
		and entrance_tween.is_valid()
	):

		entrance_tween.kill()

	overlay.modulate.a = 1.0

	# Completely hide the results panel.
	results_center.hide()

	# Darken the background slightly.
	dim_background.color.a = 0.82

	# Show the independent confirmation.
	confirmation_center.show()

	cancel_button.disabled = false
	confirm_exit_button.disabled = false

	# Keep the game paused.
	get_tree().paused = true

	_prepare_confirmation()

	print("Game Over exit confirmation opened")


func _prepare_confirmation():

	await get_tree().process_frame

	if not is_inside_tree():

		return

	if not confirmation_open:

		return

	update_confirmation_scale()

	cancel_button.grab_focus()


# =====================================
# CANCEL EXIT
# =====================================

func _cancel_exit():

	if not confirmation_open or navigation_pending:

		return

	if interface_is_blocked():

		return

	confirmation_open = false

	# Hide confirmation.
	confirmation_center.hide()

	# Restore the complete results screen.
	results_center.show()

	overlay.modulate.a = 1.0

	panel.scale = target_panel_scale

	dim_background.color.a = clampf(
		background_darkness,
		0.0,
		1.0
	)

	# Restore mouse interaction.
	play_again_button.disabled = false
	main_menu_button.disabled = false
	exit_button.disabled = false

	# Gameplay remains paused because the run ended.
	get_tree().paused = true

	call_deferred("update_panel_scale")

	print("Exit cancelled - Game Over screen restored")


# =====================================
# CONFIRM EXIT
# =====================================

func _confirm_exit():

	if not confirmation_open or navigation_pending:

		return

	if interface_is_blocked():

		return

	navigation_pending = true

	confirmation_open = false

	cancel_button.disabled = true

	confirm_exit_button.disabled = true

	main.save_settings()

	print("Exit confirmed")

	# Browser games cannot normally close the tab.
	if OS.has_feature("web"):

		get_tree().paused = false

		get_tree().reload_current_scene()

	else:

		# Desktop version closes completely.
		get_tree().quit()


# =====================================
# COMPATIBILITY HELPER
# =====================================

func restore_game_over_screen():

	if int(main.get("state")) != STATE_GAME_OVER:

		return

	confirmation_open = false

	confirmation_center.hide()

	results_center.show()

	overlay.show()

	overlay.modulate.a = 1.0

	dim_background.color.a = clampf(
		background_darkness,
		0.0,
		1.0
	)

	call_deferred("update_panel_scale")


# =====================================
# TIME FORMATTING
# =====================================

func format_time(seconds: float) -> String:

	var total_seconds := int(seconds)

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
	font_color: Color,
	use_arcade_font: bool = false
) -> Label:

	var new_label := Label.new()

	new_label.text = label_text

	new_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	new_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	new_label.add_theme_font_size_override(
		"font_size",
		font_size
	)

	new_label.add_theme_color_override(
		"font_color",
		font_color
	)

	if use_arcade_font and arcade_font != null:

		new_label.add_theme_font_override(
			"font",
			arcade_font
		)

	return new_label


# =====================================
# BUTTON DESIGN
# =====================================

func make_button(
	button_text: String,
	background_color: Color,
	border_color: Color,
	hover_color: Color,
	font_color: Color
) -> Button:

	var button := Button.new()

	button.text = button_text

	# Buttons remain interactive while paused.
	button.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	button.mouse_filter = (
		Control.MOUSE_FILTER_STOP
	)

	button.focus_mode = Control.FOCUS_ALL

	button.alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	button.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND
	)

	button.add_theme_font_size_override(
		"font_size",
		15
	)

	button.add_theme_color_override(
		"font_color",
		font_color
	)

	button.add_theme_color_override(
		"font_hover_color",
		Color.WHITE
	)

	button.add_theme_color_override(
		"font_pressed_color",
		Color.WHITE
	)

	button.add_theme_stylebox_override(
		"normal",

		make_style(
			background_color,
			border_color,
			1,
			7
		)
	)

	button.add_theme_stylebox_override(
		"hover",

		make_style(
			hover_color,
			border_color.lightened(0.25),
			1,
			7
		)
	)

	button.add_theme_stylebox_override(
		"pressed",

		make_style(
			background_color.darkened(0.25),
			border_color,
			1,
			7
		)
	)

	# Visible keyboard focus.
	var focus_style := make_style(
		Color.TRANSPARENT,
		COLOR_CYAN,
		2,
		7
	)

	button.add_theme_stylebox_override(
		"focus",
		focus_style
	)

	return button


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

	style.set_border_width_all(
		border_width
	)

	style.set_corner_radius_all(
		corner_radius
	)

	return style


# =====================================
# WARNING ICON GENERATION
# =====================================

func create_warning_texture() -> ImageTexture:

	var svg := """
	<svg xmlns="http://www.w3.org/2000/svg"
	width="96" height="96"
	viewBox="0 0 96 96">

	<circle cx="48" cy="48" r="44"
	fill="#FF6578" opacity="0.07"/>

	<circle cx="48" cy="48" r="42"
	fill="none" stroke="#FF6578"
	stroke-width="1"
	stroke-dasharray="4 5"
	opacity="0.6"/>

	<circle cx="48" cy="48" r="35"
	fill="none" stroke="#FF6578"
	stroke-width="1"
	opacity="0.35"/>

	<path d="M48 18 L80 75 H16 Z"
	fill="#351B29"
	stroke="#FF6578"
	stroke-width="3"
	stroke-linejoin="round"/>

	<path d="M48 36 V52"
	stroke="#FF8995"
	stroke-width="5"
	stroke-linecap="round"/>

	<circle cx="48" cy="62" r="3"
	fill="#FF8995"/>

	</svg>
	"""

	var image := Image.new()

	if image.load_svg_from_string(svg) != OK:

		return null

	return ImageTexture.create_from_image(
		image
	)
