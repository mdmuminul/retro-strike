extends Node2D

# =====================================
# EXISTING ENEMY ASSETS
# =====================================

const ENEMY_TEXTURES = [
	preload("res://assets/enemies/alien_red.png"),
	preload("res://assets/enemies/alien_bug.png"),
	preload("res://assets/enemies/alien_jelly.png"),
	preload("res://assets/enemies/alien_armored.png")
]

# =====================================
# ANIMATION SETTINGS
# =====================================

@export var background_speed: float = 0.20
@export var background_pan: float = 12.0

@export var earth_size: float = 300.0
@export var mars_size: float = 145.0
@export var venus_size: float = 110.0

@export var earth_rotation_speed: float = 2.0
@export var mars_rotation_speed: float = 4.0
@export var venus_rotation_speed: float = 3.0

@export var star_count: int = 100

@export var spaceship_size: float = 85.0
@export var spaceship_float_height: float = 7.0

@export var decorative_enemy_count: int = 4

@export var transition_duration: float = 0.35

# =====================================
# VARIABLES
# =====================================

var main: Node

var menu_overlay: Control
var menu_title: Label
var menu_action_button: Button
var menu_sound_button: Button

var animation_layer: Control

var galaxy_background: TextureRect
var dim_background: ColorRect

var menu_earth: TextureRect
var menu_mars: TextureRect
var menu_venus: TextureRect

var ship_slot: Control
var ship_visual: Control
var ship_image: TextureRect
var engine_glow: Polygon2D

var subtitle: Label

var menu_panel: PanelContainer
var original_panel_style: StyleBox
var animated_panel_style: StyleBoxFlat

var original_dim_color: Color

var star_field: StarField

var decorative_enemies: Array[Dictionary] = []

var elapsed_time: float = 0.0

var initialized: bool = false
var transitioning: bool = false

var fade_tween: Tween

var original_action: Callable

var button_tweens: Dictionary = {}

var rng := RandomNumberGenerator.new()


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	rng.randomize()

	process_mode = Node.PROCESS_MODE_ALWAYS

	# Wait for main.gd to create the menu
	call_deferred("_setup_animation")


func _setup_animation():

	# Main sets child process modes.
	# Restore Always after Main has initialized.
	process_mode = Node.PROCESS_MODE_ALWAYS

	main = get_parent()

	menu_overlay = main.get("menu_overlay") as Control

	menu_title = main.get("menu_title") as Label

	menu_action_button = (
		main.get("menu_action_button") as Button
	)

	menu_sound_button = (
		main.get("menu_sound_button") as Button
	)

	if menu_overlay == null:
		push_error(
			"MenuAnimation: Main menu not found."
		)
		return

	if menu_title == null:
		push_error(
			"MenuAnimation: Menu title not found."
		)
		return

	if menu_action_button == null or menu_sound_button == null:
		push_error(
			"MenuAnimation: Menu buttons not found."
		)
		return

	create_animation_layer()

	create_galaxy_background()

	create_planets()

	create_star_field()

	create_decorative_enemies()

	create_spaceship()

	create_subtitle()

	setup_menu_panel()

	setup_button_animation(menu_action_button)
	setup_button_animation(menu_sound_button)

	setup_start_transition()

	menu_overlay.visibility_changed.connect(
		_sync_menu
	)

	initialized = true

	_sync_menu()

	print(
		"Retro Strike animated menu initialized successfully"
	)


# =====================================
# RETRIEVE EXISTING TEXTURES
# =====================================

func find_texture(node: Node) -> Texture2D:

	if node == null:
		return null

	if node is Sprite2D:
		if node.texture != null:
			return node.texture

	if node is TextureRect:
		if node.texture != null:
			return node.texture

	# Search children if the original node
	# contains a Sprite2D or TextureRect.
	for child in node.get_children():

		var found_texture: Texture2D = find_texture(child)

		if found_texture != null:
			return found_texture

	return null


func get_original_texture(
	node_path: String
) -> Texture2D:

	var source_node := main.get_node_or_null(
		node_path
	)

	var source_texture := find_texture(
		source_node
	)

	if source_texture == null:

		push_warning(
			"MenuAnimation: Texture not found for "
			+ node_path
		)

	return source_texture


# =====================================
# ANIMATION LAYER
# =====================================

func create_animation_layer():

	# Find the original menu dark overlay
	for child in menu_overlay.get_children():

		if child is ColorRect:

			dim_background = child

			original_dim_color = child.color

			break

	# Create a container for menu decorations
	animation_layer = Control.new()

	animation_layer.name = "AnimatedMenuAssets"

	animation_layer.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	animation_layer.clip_contents = true

	menu_overlay.add_child(animation_layer)

	menu_overlay.move_child(
		animation_layer,
		0
	)

	animation_layer.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)


# =====================================
# GALAXY BACKGROUND
# =====================================

func create_galaxy_background():

	var background_texture := get_original_texture(
		"Background"
	)

	galaxy_background = TextureRect.new()

	galaxy_background.name = "MenuGalaxy"

	galaxy_background.texture = background_texture

	galaxy_background.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	galaxy_background.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_COVERED
	)

	galaxy_background.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	animation_layer.add_child(
		galaxy_background
	)

	galaxy_background.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Slightly darken background for readability
	galaxy_background.modulate = Color(
		0.80,
		0.85,
		1.0,
		1.0
	)


func animate_background():

	galaxy_background.pivot_offset = (
		galaxy_background.size / 2.0
	)

	var zoom: float = (
		1.12
		+ sin(elapsed_time * background_speed) * 0.025
	)

	galaxy_background.scale = Vector2(
		zoom,
		zoom
	)

	galaxy_background.position = Vector2(
		sin(elapsed_time * 0.12) * background_pan,
		cos(elapsed_time * 0.10) * background_pan
	)


# =====================================
# PLANETS
# =====================================

func create_planets():

	menu_earth = create_planet(
		"Earth",
		"MenuEarth",
		earth_size
	)

	menu_mars = create_planet(
		"Mars",
		"MenuMars",
		mars_size
	)

	menu_venus = create_planet(
		"Venus",
		"MenuVenus",
		venus_size
	)


func create_planet(
	original_node: String,
	planet_name: String,
	planet_size: float
) -> TextureRect:

	var planet_texture := get_original_texture(
		original_node
	)

	var planet := TextureRect.new()

	planet.name = planet_name

	planet.texture = planet_texture

	planet.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	planet.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	planet.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	animation_layer.add_child(planet)

	planet.size = Vector2(
		planet_size,
		planet_size
	)

	planet.pivot_offset = planet.size / 2.0

	return planet


func animate_planets(delta):

	var screen := animation_layer.size

	# Earth - large planet on the right
	menu_earth.position = (
		Vector2(
			screen.x * 0.86,
			screen.y * 0.78
		)
		- menu_earth.size / 2.0
		+ Vector2(
			sin(elapsed_time * 0.40) * 10.0,
			cos(elapsed_time * 0.35) * 15.0
		)
	)

	menu_earth.rotation_degrees = fposmod(
		menu_earth.rotation_degrees
		+ earth_rotation_speed * delta,
		360.0
	)

	# Mars - upper left
	menu_mars.position = (
		Vector2(
			screen.x * 0.15,
			screen.y * 0.23
		)
		- menu_mars.size / 2.0
		+ Vector2(
			sin(elapsed_time * 0.55) * 12.0,
			cos(elapsed_time * 0.50) * 10.0
		)
	)

	menu_mars.rotation_degrees = fposmod(
		menu_mars.rotation_degrees
		+ mars_rotation_speed * delta,
		360.0
	)

	# Venus - lower left
	menu_venus.position = (
		Vector2(
			screen.x * 0.17,
			screen.y * 0.78
		)
		- menu_venus.size / 2.0
		+ Vector2(
			sin(elapsed_time * 0.45) * 8.0,
			cos(elapsed_time * 0.65) * 12.0
		)
	)

	menu_venus.rotation_degrees = fposmod(
		menu_venus.rotation_degrees
		+ venus_rotation_speed * delta,
		360.0
	)


# =====================================
# MOVING STARFIELD
# =====================================

func create_star_field():

	star_field = StarField.new()

	star_field.name = "MovingStars"

	star_field.amount = star_count

	animation_layer.add_child(
		star_field
	)


# =====================================
# DECORATIVE ALIENS
# =====================================

func create_decorative_enemies():

	var locations := [
		Vector2(0.20, 0.45),
		Vector2(0.80, 0.28),
		Vector2(0.12, 0.55),
		Vector2(0.88, 0.45)
	]

	for i in range(decorative_enemy_count):

		var alien := TextureRect.new()

		alien.name = "DecorativeAlien" + str(i + 1)

		alien.texture = ENEMY_TEXTURES[
			i % ENEMY_TEXTURES.size()
		]

		alien.expand_mode = (
			TextureRect.EXPAND_IGNORE_SIZE
		)

		alien.stretch_mode = (
			TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		)

		alien.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE
		)

		var alien_size := rng.randf_range(
			45.0,
			65.0
		)

		alien.size = Vector2(
			alien_size,
			alien_size
		)

		alien.pivot_offset = alien.size / 2.0

		alien.modulate.a = 0.65

		animation_layer.add_child(alien)

		var enemy_data := {
			"node": alien,
			"location": locations[i % locations.size()],
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.35, 0.80)
		}

		decorative_enemies.append(
			enemy_data
		)


func animate_decorative_enemies():

	var screen := animation_layer.size

	for enemy_data in decorative_enemies:

		var alien: TextureRect = enemy_data["node"]

		var location: Vector2 = enemy_data["location"]

		var phase: float = enemy_data["phase"]

		var speed: float = enemy_data["speed"]

		var animation_time: float = (
			elapsed_time * speed + phase
		)

		alien.position = (
			Vector2(
				screen.x * location.x,
				screen.y * location.y
			)
			- alien.size / 2.0
			+ Vector2(
				sin(animation_time) * 25.0,
				cos(animation_time) * 18.0
			)
		)

		alien.rotation_degrees = (
			sin(animation_time) * 8.0
		)


# =====================================
# FLOATING SPACESHIP
# =====================================

func create_spaceship():

	var player_texture := get_original_texture(
		"Player/Sprite2D"
	)

	if player_texture == null:

		player_texture = get_original_texture(
			"Player"
		)

	if player_texture == null:
		return

	var menu_box := menu_title.get_parent() as VBoxContainer

	if menu_box == null:
		return

	# Space for ship above the title
	ship_slot = Control.new()

	ship_slot.name = "SpaceshipSlot"

	ship_slot.custom_minimum_size = Vector2(
		0.0,
		spaceship_size + 8.0
	)

	ship_slot.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	menu_box.add_child(ship_slot)

	menu_box.move_child(ship_slot, 0)

	# Floating ship container
	ship_visual = Control.new()

	ship_visual.size = Vector2(
		spaceship_size,
		spaceship_size
	)

	ship_visual.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	ship_slot.add_child(ship_visual)

	# Animated engine flame
	engine_glow = Polygon2D.new()

	engine_glow.polygon = PackedVector2Array([
		Vector2(-6.0, 0.0),
		Vector2(0.0, 18.0),
		Vector2(6.0, 0.0)
	])

	engine_glow.color = Color(
		0.2,
		0.85,
		1.0,
		0.85
	)

	engine_glow.position = Vector2(
		spaceship_size / 2.0,
		spaceship_size * 0.75
	)

	ship_visual.add_child(engine_glow)

	# Use existing Player spaceship
	ship_image = TextureRect.new()

	ship_image.texture = player_texture

	ship_image.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	ship_image.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	ship_image.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	ship_visual.add_child(ship_image)

	ship_image.size = Vector2(
		spaceship_size,
		spaceship_size * 0.85
	)


func animate_spaceship():

	if ship_visual == null:
		return

	var float_offset: float = (
		sin(elapsed_time * 2.0)
		* spaceship_float_height
	)

	ship_visual.position = Vector2(
		(ship_slot.size.x - spaceship_size) / 2.0,
		float_offset
	)

	if engine_glow != null:

		var pulse: float = (
			sin(elapsed_time * 14.0) + 1.0
		) * 0.5

		engine_glow.scale = Vector2(
			1.0,
			0.6 + pulse * 0.5
		)

		engine_glow.modulate.a = (
			0.45 + pulse * 0.55
		)


# =====================================
# TITLE AND SUBTITLE
# =====================================

func create_subtitle():

	var menu_box := menu_title.get_parent() as VBoxContainer

	if menu_box == null:
		return

	subtitle = Label.new()

	subtitle.name = "MenuSubtitle"

	subtitle.text = "DEFEND THE GALAXY"

	subtitle.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	subtitle.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	subtitle.add_theme_font_size_override(
		"font_size",
		14
	)

	subtitle.add_theme_color_override(
		"font_color",
		Color("#9FBEDD")
	)

	menu_box.add_child(subtitle)

	menu_box.move_child(
		subtitle,
		menu_title.get_index() + 1
	)


func animate_title():

	var pulse: float = (
		sin(elapsed_time * 2.0) + 1.0
	) * 0.5

	menu_title.modulate = Color(
		0.75 + pulse * 0.25,
		0.85 + pulse * 0.15,
		1.0,
		1.0
	)

	menu_title.add_theme_color_override(
		"font_shadow_color",
		Color(
			0.1,
			0.7,
			1.0,
			0.3 + pulse * 0.6
		)
	)

	menu_title.add_theme_constant_override(
		"shadow_offset_x",
		2
	)

	menu_title.add_theme_constant_override(
		"shadow_offset_y",
		2
	)


# =====================================
# MENU PANEL STYLE
# =====================================

func setup_menu_panel():

	var menu_box := menu_title.get_parent()

	menu_panel = menu_box.get_parent() as PanelContainer

	if menu_panel == null:
		return

	original_panel_style = menu_panel.get_theme_stylebox(
		"panel"
	)

	if original_panel_style is StyleBoxFlat:

		animated_panel_style = (
			original_panel_style.duplicate()
			as StyleBoxFlat
		)

		animated_panel_style.bg_color = Color(
			0.025,
			0.055,
			0.10,
			0.75
		)

		animated_panel_style.border_color = Color(
			0.25,
			0.65,
			0.85,
			0.85
		)

		animated_panel_style.content_margin_top = 12.0

		animated_panel_style.content_margin_bottom = 12.0

	if menu_box is VBoxContainer:

		menu_box.add_theme_constant_override(
			"separation",
			8
		)


# =====================================
# BUTTON ANIMATION
# =====================================

func setup_button_animation(button: Button):

	button.mouse_entered.connect(
		_animate_button.bind(button, true)
	)

	button.mouse_exited.connect(
		_animate_button.bind(button, false)
	)


func _animate_button(
	button: Button,
	hovered: bool
):

	if button_tweens.has(button):

		var old_tween: Tween = button_tweens[button]

		if old_tween.is_valid():
			old_tween.kill()

	button.pivot_offset = button.size / 2.0

	var target_scale := Vector2.ONE

	if hovered:

		target_scale = Vector2(
			1.04,
			1.04
		)

	var tween := create_tween()

	tween.set_pause_mode(
		Tween.TWEEN_PAUSE_PROCESS
	)

	tween.tween_property(
		button,
		"scale",
		target_scale,
		0.15
	).set_trans(
		Tween.TRANS_QUAD
	).set_ease(
		Tween.EASE_OUT
	)

	button_tweens[button] = tween


# =====================================
# START GAME TRANSITION
# =====================================

func setup_start_transition():

	original_action = Callable(
		main,
		"_on_menu_action"
	)

	if menu_action_button.pressed.is_connected(
		original_action
	):

		menu_action_button.pressed.disconnect(
			original_action
		)

		menu_action_button.pressed.connect(
			_on_animated_action
		)

	else:

		push_warning(
			"Original menu button connection not found."
		)


func _on_animated_action():

	if transitioning:
		return

	# Resume game normally
	if not is_main_menu():

		original_action.call()

		return

	transitioning = true

	menu_action_button.disabled = true

	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()

	fade_tween = create_tween()

	fade_tween.set_pause_mode(
		Tween.TWEEN_PAUSE_PROCESS
	)

	fade_tween.tween_property(
		menu_overlay,
		"modulate:a",
		0.0,
		transition_duration
	)

	fade_tween.tween_callback(
		_finish_start_transition
	)


func _finish_start_transition():

	original_action.call()

	menu_overlay.modulate.a = 1.0

	menu_action_button.disabled = false

	transitioning = false


# =====================================
# MENU STATE MANAGEMENT
# =====================================

func is_main_menu() -> bool:

	# MENU = 0 in main.gd
	return int(main.get("state")) == 0


func _sync_menu():

	if not initialized:
		return

	var show_animation: bool = (
		menu_overlay.visible
		and is_main_menu()
	)

	animation_layer.visible = show_animation

	if ship_slot != null:

		ship_slot.visible = show_animation

	if subtitle != null:

		subtitle.visible = show_animation

	# Main menu and pause menu are different
	if dim_background != null:

		if show_animation:

			dim_background.color = Color(
				0.01,
				0.02,
				0.05,
				0.12
			)

		else:

			dim_background.color = original_dim_color

	if menu_panel != null:

		if show_animation and animated_panel_style != null:

			menu_panel.add_theme_stylebox_override(
				"panel",
				animated_panel_style
			)

		elif original_panel_style != null:

			menu_panel.add_theme_stylebox_override(
				"panel",
				original_panel_style
			)

	if not show_animation:

		menu_title.modulate = Color.WHITE

		menu_title.remove_theme_color_override(
			"font_shadow_color"
		)

		menu_title.remove_theme_constant_override(
			"shadow_offset_x"
		)

		menu_title.remove_theme_constant_override(
			"shadow_offset_y"
		)

		return

	# Main menu fade in
	if fade_tween != null and fade_tween.is_valid():

		fade_tween.kill()

	menu_overlay.modulate.a = 0.0

	fade_tween = create_tween()

	fade_tween.set_pause_mode(
		Tween.TWEEN_PAUSE_PROCESS
	)

	fade_tween.tween_property(
		menu_overlay,
		"modulate:a",
		1.0,
		0.6
	)


# =====================================
# FRAME UPDATE
# =====================================

func _process(delta):

	if not initialized:
		return

	if not menu_overlay.visible:
		return

	if not is_main_menu():
		return

	elapsed_time += delta

	animate_background()

	animate_planets(delta)

	animate_decorative_enemies()

	animate_spaceship()

	animate_title()

	star_field.advance(
		delta,
		animation_layer.size
	)


# =====================================
# PROCEDURAL STARFIELD
# =====================================

class StarField:
	extends Node2D

	var amount: int = 100

	var stars: Array[Dictionary] = []

	var meteors: Array[Dictionary] = []

	var bounds: Vector2 = Vector2.ZERO

	var meteor_timer: float = 2.0

	var rng := RandomNumberGenerator.new()


	func _ready():

		rng.randomize()


	func initialize_stars():

		stars.clear()

		for i in range(amount):

			var star := {
				"position": Vector2(
					rng.randf_range(0.0, bounds.x),
					rng.randf_range(0.0, bounds.y)
				),
				"speed": rng.randf_range(10.0, 65.0),
				"size": rng.randf_range(0.5, 1.8),
				"brightness": rng.randf_range(0.3, 0.9),
				"phase": rng.randf_range(0.0, TAU)
			}

			stars.append(star)


	func advance(
		delta: float,
		area_size: Vector2
	):

		if area_size.x <= 0.0 or area_size.y <= 0.0:
			return

		if bounds != area_size or stars.is_empty():

			bounds = area_size

			initialize_stars()

		# Moving stars
		for star in stars:

			var pos: Vector2 = star["position"]

			var speed: float = star["speed"]

			pos.y += speed * delta

			pos.x -= speed * 0.12 * delta

			if pos.y > bounds.y + 5.0:

				pos.y = -5.0

				pos.x = rng.randf_range(
					0.0,
					bounds.x
				)

			if pos.x < -5.0:

				pos.x = bounds.x + 5.0

			star["position"] = pos

			star["phase"] = (
				float(star["phase"]) + delta * 2.0
			)

		# Random shooting stars
		meteor_timer -= delta

		if meteor_timer <= 0.0:

			spawn_meteor()

			meteor_timer = rng.randf_range(
				2.0,
				5.0
			)

		# Update meteor movement
		for i in range(meteors.size() - 1, -1, -1):

			var meteor: Dictionary = meteors[i]

			var pos: Vector2 = meteor["position"]

			var velocity: Vector2 = meteor["velocity"]

			pos += velocity * delta

			meteor["position"] = pos

			meteor["life"] = (
				float(meteor["life"]) - delta
			)

			if float(meteor["life"]) <= 0.0:

				meteors.remove_at(i)

		queue_redraw()


	func spawn_meteor():

		var meteor := {
			"position": Vector2(
				rng.randf_range(
					bounds.x * 0.4,
					bounds.x
				),
				rng.randf_range(
					0.0,
					bounds.y * 0.4
				)
			),
			"velocity": Vector2(
				-340.0,
				220.0
			),
			"life": 1.5
		}

		meteors.append(meteor)


	func _draw():

		# Draw regular stars
		for star in stars:

			var pos: Vector2 = star["position"]

			var radius: float = star["size"]

			var brightness: float = star["brightness"]

			var phase: float = star["phase"]

			var twinkle: float = (
				0.8 + sin(phase) * 0.2
			)

			draw_circle(
				pos,
				radius,
				Color(
					0.75,
					0.9,
					1.0,
					brightness * twinkle
				)
			)

		# Draw shooting stars
		for meteor in meteors:

			var pos: Vector2 = meteor["position"]

			var velocity: Vector2 = meteor["velocity"]

			var life: float = meteor["life"]

			var alpha: float = clampf(
				life * 2.0,
				0.0,
				1.0
			)

			var direction := velocity.normalized()

			draw_line(
				pos,
				pos - direction * 75.0,
				Color(
					0.35,
					0.75,
					1.0,
					alpha * 0.25
				),
				1.0,
				true
			)

			draw_line(
				pos,
				pos - direction * 35.0,
				Color(
					0.75,
					0.9,
					1.0,
					alpha * 0.7
				),
				1.5,
				true
			)

			draw_circle(
				pos,
				2.0,
				Color(
					1.0,
					1.0,
					1.0,
					alpha
				)
			)
