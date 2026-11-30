extends Node

# =====================================
# ESCAPE PENALTY SETTINGS
# =====================================

@export_group("Escape Penalty")

@export_range(1, 20, 1)
var missed_enemies_limit: int = 5

@export var penalty_enabled: bool = true

@export_group("HUD Appearance")

@export var hud_width: float = 175.0
@export var hud_height: float = 48.0

@export var warning_duration: float = 1.8


# =====================================
# GAME STATE
# =====================================

const STATE_MENU = 0
const STATE_PLAYING = 1
const STATE_PAUSED = 2
const STATE_GAME_OVER = 3


# =====================================
# COLORS
# =====================================

const CYAN = Color("#9EEAFF")
const MUTED = Color("#8CA7C4")
const AMBER = Color("#FFB454")
const RED = Color("#FF6578")
const WHITE = Color("#EFFAFF")


# =====================================
# GAME REFERENCES
# =====================================

var main
var player
var sfx

var ui: CanvasLayer

var initialized: bool = false


# =====================================
# GAME STATISTICS
# =====================================

var missed_enemies: int = 0

var total_escaped_enemies: int = 0

var lives_lost_from_escapes: int = 0

var previous_state: int = -1


# =====================================
# UI REFERENCES
# =====================================

var escape_panel: PanelContainer

var counter_label: Label

var segments_container: HBoxContainer

var segments: Array[ColorRect] = []

var warning_label: Label

var warning_tween: Tween

var warning_remaining: float = 0.0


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

	ui = main.get_node("UI")

	sfx = main.get_node_or_null(
		"SoundEffects"
	)

	missed_enemies_limit = maxi(
		missed_enemies_limit,
		1
	)

	create_escape_hud()

	create_warning_label()

	# Automatically detect spawned enemies.
	main.child_entered_tree.connect(
		_on_child_entered
	)

	# Connect any enemies already present.
	for enemy in get_tree().get_nodes_in_group(
		"enemy"
	):

		connect_enemy(enemy)

	get_viewport().size_changed.connect(
		layout_hud
	)

	initialized = true

	update_escape_hud()

	layout_hud()

	print("Enemy escape penalty system initialized")

	print(
		"Escape limit: ",
		missed_enemies_limit
	)


# =====================================
# UPDATE
# =====================================

func _process(delta: float):

	if not initialized:
		return

	var state := int(main.state)

	if state != previous_state:

		handle_state_change(state)

		previous_state = state

	if state != STATE_PLAYING:
		return

	# Warning countdown.
	if warning_remaining > 0.0:

		warning_remaining -= delta

		if warning_remaining <= 0.0:

			warning_label.hide()


# =====================================
# GAME STATE CONTROL
# =====================================

func handle_state_change(state: int):

	match state:

		STATE_MENU:

			reset_escape_statistics()

			escape_panel.hide()

			warning_label.hide()

		STATE_PLAYING:

			escape_panel.visible = penalty_enabled

			if previous_state == STATE_MENU:

				reset_escape_statistics()

		STATE_PAUSED:

			escape_panel.visible = penalty_enabled

			warning_label.hide()

		STATE_GAME_OVER:

			escape_panel.hide()

			warning_label.hide()


func reset_escape_statistics():

	missed_enemies = 0

	total_escaped_enemies = 0

	lives_lost_from_escapes = 0

	warning_remaining = 0.0

	update_escape_hud()


# =====================================
# CONNECT NEW ENEMIES
# =====================================

func _on_child_entered(child: Node):

	connect_enemy(child)


func connect_enemy(enemy: Node):

	if not enemy.has_signal("escaped"):
		return

	if not enemy.is_connected(
		"escaped",
		_on_enemy_escaped
	):

		enemy.connect(
			"escaped",
			_on_enemy_escaped
		)


# =====================================
# ENEMY ESCAPED
# =====================================

func _on_enemy_escaped():

	if not initialized:
		return

	if int(main.state) != STATE_PLAYING:
		return

	total_escaped_enemies += 1

	if not penalty_enabled:
		return

	missed_enemies += 1

	print(
		"Enemy escaped: ",
		missed_enemies,
		"/",
		missed_enemies_limit
	)

	update_escape_hud()

	# Maximum missed enemies reached.
	if missed_enemies >= missed_enemies_limit:

		apply_escape_penalty()

		return

	# Warn the player before the penalty.
	if missed_enemies == missed_enemies_limit - 1:

		show_warning(
			"WARNING - ONE ESCAPE LEFT",
			RED
		)

		play_sound("low_ammo")

	else:

		show_warning(
			"ENEMY ESCAPED",
			AMBER
		)

		play_sound("hover")


# =====================================
# APPLY LIFE PENALTY
# =====================================

func apply_escape_penalty():

	if int(main.state) != STATE_PLAYING:
		return

	# Reset the counter for the next cycle.
	missed_enemies = 0

	lives_lost_from_escapes += 1

	# Lose one life.
	main.lives = maxi(
		int(main.lives) - 1,
		0
	)

	# Update the original heart icons.
	main.update_ui()

	update_escape_hud()

	play_sound("player_damage")

	print(
		"Escape penalty applied. Lives: ",
		main.lives
	)

	# End the game if no lives remain.
	if int(main.lives) <= 0:

		main.end_game()

		escape_panel.hide()

		warning_label.hide()

		return

	# Temporary visual damage feedback.
	if player.has_method(
		"activate_damage_protection"
	):

		player.activate_damage_protection()

	show_warning(
		"DEFENSE BREACHED - LIFE LOST",
		RED
	)


# =====================================
# SOUND EFFECTS
# =====================================

func play_sound(effect_name: String):

	if not bool(main.sound_enabled):
		return

	if not is_instance_valid(sfx):
		return

	if sfx.has_method("play_effect"):

		sfx.play_effect(effect_name)


# =====================================
# CREATE ESCAPE HUD
# =====================================

func create_escape_hud():

	escape_panel = PanelContainer.new()

	escape_panel.name = "EscapeCounter"

	escape_panel.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	escape_panel.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	escape_panel.custom_minimum_size = Vector2(
		hud_width,
		hud_height
	)

	# Dark sci-fi panel.
	var style := StyleBoxFlat.new()

	style.bg_color = Color(
		0.035,
		0.065,
		0.115,
		0.94
	)

	style.border_color = Color(
		"#385E7C"
	)

	style.set_border_width_all(1)

	style.set_corner_radius_all(6)

	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0

	escape_panel.add_theme_stylebox_override(
		"panel",
		style
	)

	ui.add_child(escape_panel)

	# Vertical content.
	var content := VBoxContainer.new()

	content.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	content.add_theme_constant_override(
		"separation",
		5
	)

	escape_panel.add_child(content)

	# Counter heading.
	var heading := HBoxContainer.new()

	heading.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	content.add_child(heading)

	var caption := Label.new()

	caption.text = "MISSED ENEMIES"

	caption.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	caption.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	caption.add_theme_font_size_override(
		"font_size",
		11
	)

	caption.add_theme_color_override(
		"font_color",
		MUTED
	)

	heading.add_child(caption)

	counter_label = Label.new()

	counter_label.text = "0/5"

	counter_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	counter_label.add_theme_font_size_override(
		"font_size",
		13
	)

	counter_label.add_theme_color_override(
		"font_color",
		CYAN
	)

	heading.add_child(counter_label)

	# Segmented warning indicator.
	segments_container = HBoxContainer.new()

	segments_container.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	segments_container.add_theme_constant_override(
		"separation",
		4
	)

	content.add_child(
		segments_container
	)

	for i in range(missed_enemies_limit):

		var segment := ColorRect.new()

		segment.custom_minimum_size = Vector2(
			0.0,
			7.0
		)

		segment.size_flags_horizontal = (
			Control.SIZE_EXPAND_FILL
		)

		segment.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE
		)

		segment.color = Color("#29394E")

		segments_container.add_child(
			segment
		)

		segments.append(segment)

	escape_panel.hide()


# =====================================
# UPDATE ESCAPE HUD
# =====================================

func update_escape_hud():

	if counter_label == null:
		return

	counter_label.text = (
		str(missed_enemies)
		+ "/"
		+ str(missed_enemies_limit)
	)

	var active_color := AMBER

	if missed_enemies >= missed_enemies_limit - 1:

		if missed_enemies > 0:

			active_color = RED

	if missed_enemies == 0:

		counter_label.add_theme_color_override(
			"font_color",
			CYAN
		)

	else:

		counter_label.add_theme_color_override(
			"font_color",
			active_color
		)

	for i in range(segments.size()):

		if i < missed_enemies:

			segments[i].color = active_color

		else:

			segments[i].color = Color(
				"#29394E"
			)


# =====================================
# WARNING NOTIFICATION
# =====================================

func create_warning_label():

	warning_label = Label.new()

	warning_label.name = "EscapeWarning"

	warning_label.text = ""

	warning_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	warning_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	warning_label.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	warning_label.add_theme_font_size_override(
		"font_size",
		19
	)

	warning_label.add_theme_color_override(
		"font_outline_color",
		Color("#020611")
	)

	warning_label.add_theme_constant_override(
		"outline_size",
		5
	)

	ui.add_child(warning_label)

	warning_label.hide()


# =====================================
# DISPLAY WARNING
# =====================================

func show_warning(
	message: String,
	color: Color
):

	if int(main.state) != STATE_PLAYING:
		return

	if warning_tween != null and warning_tween.is_valid():

		warning_tween.kill()

	warning_label.text = message

	warning_label.add_theme_color_override(
		"font_color",
		color
	)

	warning_label.modulate.a = 1.0

	warning_label.show()

	warning_remaining = warning_duration

	# Fade away smoothly.
	warning_tween = create_tween()

	warning_tween.set_pause_mode(
		Tween.TWEEN_PAUSE_STOP
	)

	warning_tween.tween_interval(
		maxf(warning_duration - 0.45, 0.0)
	)

	warning_tween.tween_property(
		warning_label,
		"modulate:a",
		0.0,
		0.45
	)

	warning_tween.tween_callback(
		warning_label.hide
	)


# =====================================
# RESPONSIVE HUD POSITION
# =====================================

func layout_hud():

	if escape_panel == null:
		return

	var viewport_size := (
		get_viewport().get_visible_rect().size
	)

	var ui_scale := clampf(
		viewport_size.x / 960.0,
		0.65,
		2.0
	)

	var existing_hud_height := 68.0

	var main_hud_height = main.get("hud_height")

	if main_hud_height != null:

		existing_hud_height = float(
			main_hud_height
		)

	var top_position := (
		existing_hud_height * ui_scale
		+ 10.0
	)

	# Place the missed enemy counter
	# just below the main HUD.
	escape_panel.position = Vector2(

		viewport_size.x
		- hud_width * ui_scale
		- 16.0,

		top_position
	)

	escape_panel.scale = Vector2(
		ui_scale,
		ui_scale
	)

	# Position warning messages below
	# the difficulty notification area.
	warning_label.position = Vector2(
		0.0,
		top_position + 75.0 * ui_scale
	)

	warning_label.size = Vector2(
		viewport_size.x,
		35.0 * ui_scale
	)

	warning_label.add_theme_font_size_override(
		"font_size",
		int(19.0 * ui_scale)
	)
