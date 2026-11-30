extends Node2D

# =====================================
# GRAPHICS SETTINGS
# =====================================

@export_group("Background")
@export var background_brightness: float = 0.60
@export var background_pan: float = 12.0
@export var vignette_strength: float = 0.38

@export_group("Planets")
@export var earth_size: float = 290.0
@export var mars_size: float = 145.0
@export var venus_size: float = 100.0
@export var planet_brightness: float = 0.65
@export var atmosphere_strength: float = 0.22

@export_group("Starfield")
@export var distant_star_count: int = 70
@export var middle_star_count: int = 45
@export var near_star_count: int = 25

@export_group("Spaceship")
@export var engine_enabled: bool = true
@export var engine_offset: Vector2 = Vector2(0, 25)
@export var engine_particle_rate: float = 45.0

@export_group("Combat Effects")
@export var bullet_glow_enabled: bool = true
@export var bullet_glow_size: float = 7.0
@export var shockwave_enabled: bool = true

@export_group("Damage Effects")
@export var damage_flash_enabled: bool = true
@export var damage_flash_strength: float = 0.60
@export var screen_shake_enabled: bool = true
@export var screen_shake_strength: float = 4.0

# =====================================
# GAME REFERENCES
# =====================================

var main: Node2D
var player: Node2D
var ui: CanvasLayer

var scenery: SpaceScenery
var scenery_canvas: CanvasLayer
var vignette_rect: ColorRect

var damage_rect: ColorRect
var damage_material: ShaderMaterial

var level_label: Label

var initialized: bool = false

var previous_lives: int = 3

var elapsed_time: float = 0.0
var damage_remaining: float = 0.0
var shake_remaining: float = 0.0

var engine_accumulator: float = 0.0

var engine_particles: Array[Dictionary] = []
var shockwaves: Array[Dictionary] = []

var rng := RandomNumberGenerator.new()

var original_canvas_transform: Transform2D
var shaking: bool = false


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	process_mode = Node.PROCESS_MODE_ALWAYS

	rng.randomize()

	# Wait until the existing game has initialized
	call_deferred("_setup_visuals")


func _setup_visuals():

	process_mode = Node.PROCESS_MODE_ALWAYS

	main = get_parent() as Node2D

	if main == null:
		push_error("GameplayVisuals: Main not found.")
		return

	player = main.get_node_or_null("Player") as Node2D

	ui = main.get_node_or_null("UI") as CanvasLayer

	if player == null or ui == null:
		push_error("GameplayVisuals: Player or UI not found.")
		return

	previous_lives = int(main.get("lives"))

	original_canvas_transform = get_viewport().canvas_transform

	create_scenery()
	create_damage_overlay()
	improve_hud()

	# Observe newly spawned enemies
	main.child_entered_tree.connect(
		_on_main_child_entered
	)

	# Also support any enemies already present
	for child in main.get_children():
		connect_enemy(child)

	# Visual effects use additive blending
	var additive_material := CanvasItemMaterial.new()

	additive_material.blend_mode = (
		CanvasItemMaterial.BLEND_MODE_ADD
	)

	material = additive_material

	# Draw effects behind the player and enemies
	z_index = -1

	initialized = true

	update_visibility()

	print("Gameplay visual effects initialized successfully")


# =====================================
# EXISTING ASSET RETRIEVAL
# =====================================

func find_texture(node: Node) -> Texture2D:

	if node == null:
		return null

	if node is Sprite2D:

		var sprite := node as Sprite2D

		if sprite.texture != null:
			return sprite.texture

	if node is TextureRect:

		var texture_rect := node as TextureRect

		if texture_rect.texture != null:
			return texture_rect.texture

	for child in node.get_children():

		var texture: Texture2D = find_texture(child)

		if texture != null:
			return texture

	return null


func get_original_texture(
	node_name: String
) -> Texture2D:

	var source := main.get_node_or_null(node_name)

	var texture: Texture2D = find_texture(source)

	if texture == null:

		push_warning(
			"GameplayVisuals: Texture not found for "
			+ node_name
		)

	return texture


func hide_original_visual(node_name: String):

	var original := main.get_node_or_null(node_name)

	if original is CanvasItem:

		original.hide()

	elif original is CanvasLayer:

		original.hide()


# =====================================
# BACKGROUND AND SCENERY
# =====================================

func create_scenery():

	# Retrieve the existing original textures
	var galaxy_texture := get_original_texture("Background")
	var earth_texture := get_original_texture("Earth")
	var mars_texture := get_original_texture("Mars")
	var venus_texture := get_original_texture("Venus")

	# Render scenery beneath gameplay objects
	scenery_canvas = CanvasLayer.new()

	scenery_canvas.name = "GameplaySceneryCanvas"

	scenery_canvas.layer = -1

	add_child(scenery_canvas)

	scenery = SpaceScenery.new()

	scenery.name = "AnimatedSpaceScenery"

	scenery.galaxy_texture = galaxy_texture
	scenery.earth_texture = earth_texture
	scenery.mars_texture = mars_texture
	scenery.venus_texture = venus_texture

	scenery.background_brightness = background_brightness
	scenery.background_pan = background_pan

	scenery.earth_size = earth_size
	scenery.mars_size = mars_size
	scenery.venus_size = venus_size

	scenery.planet_brightness = planet_brightness
	scenery.atmosphere_strength = atmosphere_strength

	scenery.distant_count = distant_star_count
	scenery.middle_count = middle_star_count
	scenery.near_count = near_star_count

	scenery_canvas.add_child(scenery)

	# Hide the original rendered objects.
	# Their textures are still available to MenuAnimation.
	if galaxy_texture != null:
		hide_original_visual("Background")

	if earth_texture != null:
		hide_original_visual("Earth")

	if mars_texture != null:
		hide_original_visual("Mars")

	if venus_texture != null:
		hide_original_visual("Venus")

	create_vignette()


# =====================================
# CINEMATIC VIGNETTE
# =====================================

func create_vignette():

	vignette_rect = ColorRect.new()

	vignette_rect.name = "BackgroundVignette"

	vignette_rect.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	var shader := Shader.new()

	shader.code = """
	shader_type canvas_item;

	uniform float strength = 0.38;

	void fragment() {

		vec2 uv = UV - vec2(0.5);

		float distance_from_center = length(
			uv * vec2(1.2, 1.0)
		);

		float vignette = smoothstep(
			0.25,
			0.75,
			distance_from_center
		);

		COLOR = vec4(
			0.005,
			0.012,
			0.035,
			vignette * strength
		);
	}
	"""

	var shader_material := ShaderMaterial.new()

	shader_material.shader = shader

	shader_material.set_shader_parameter(
		"strength",
		vignette_strength
	)

	vignette_rect.material = shader_material

	scenery_canvas.add_child(vignette_rect)

	vignette_rect.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)


# =====================================
# HUD IMPROVEMENTS
# =====================================

func improve_hud():

	var hud_background := ui.get_node_or_null(
		"HUDBackground"
	) as ColorRect

	if hud_background != null:

		hud_background.color = Color(
			0.025,
			0.045,
			0.085,
			0.94
		)

	var score_label := ui.get_node_or_null(
		"ScoreLabel"
	) as Label

	if score_label != null:

		score_label.add_theme_color_override(
			"font_color",
			Color("#E8F7FF")
		)

		score_label.add_theme_color_override(
			"font_outline_color",
			Color("#020611")
		)

		score_label.add_theme_constant_override(
			"outline_size",
			4
		)

	var hud_height_value = main.get("hud_height")

	var hud_height: float = 68.0

	if hud_height_value != null:
		hud_height = float(hud_height_value)

	# Thin cyan separator beneath the existing HUD
	var separator := ColorRect.new()

	separator.name = "HUDSeparator"

	separator.color = Color(
		0.24,
		0.65,
		0.88,
		0.65
	)

	separator.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	ui.add_child(separator)

	separator.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_WIDE
	)

	separator.offset_top = hud_height
	separator.offset_bottom = hud_height + 1.0

	# Permanent difficulty indicator
	level_label = Label.new()

	level_label.name = "GameplayLevelLabel"

	level_label.text = "LEVEL 01"

	level_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	level_label.add_theme_font_size_override(
		"font_size",
		15
	)

	level_label.add_theme_color_override(
		"font_color",
		Color("#94BBD8")
	)

	level_label.add_theme_color_override(
		"font_outline_color",
		Color.BLACK
	)

	level_label.add_theme_constant_override(
		"outline_size",
		4
	)

	ui.add_child(level_label)

	level_label.position = Vector2(
		15.0,
		hud_height + 8.0
	)


func update_level_label():

	if level_label == null:
		return

	if main.has_method("get_difficulty"):

		var level := int(
			main.call("get_difficulty")
		) + 1

		level_label.text = (
			"LEVEL "
			+ str(level).pad_zeros(2)
		)


# =====================================
# ENGINE EXHAUST PARTICLES
# =====================================

func update_engine(delta: float):

	if not engine_enabled:

		engine_particles.clear()

		return

	engine_accumulator += (
		delta * engine_particle_rate
	)

	while engine_accumulator >= 1.0:

		engine_accumulator -= 1.0

		spawn_engine_particle()

	for i in range(
		engine_particles.size() - 1,
		-1,
		-1
	):

		var particle: Dictionary = engine_particles[i]

		var pos: Vector2 = particle["position"]
		var velocity: Vector2 = particle["velocity"]

		pos += velocity * delta

		particle["position"] = pos

		particle["life"] = (
			float(particle["life"]) - delta
		)

		if float(particle["life"]) <= 0.0:

			engine_particles.remove_at(i)


func spawn_engine_particle():

	var origin := to_local(
		player.to_global(engine_offset)
	)

	origin.x += rng.randf_range(
		-4.0,
		4.0
	)

	var life := rng.randf_range(
		0.15,
		0.35
	)

	var particle := {

		"position": origin,

		"velocity": Vector2(
			rng.randf_range(-18.0, 18.0),
			rng.randf_range(70.0, 145.0)
		),

		"life": life,

		"max_life": life,

		"radius": rng.randf_range(
			2.0,
			4.0
		)
	}

	engine_particles.append(particle)


func draw_engine():

	if not engine_enabled:
		return

	for particle in engine_particles:

		var pos: Vector2 = particle["position"]

		var life: float = particle["life"]
		var max_life: float = particle["max_life"]

		var alpha := clampf(
			life / max_life,
			0.0,
			1.0
		)

		var radius: float = particle["radius"]

		draw_circle(
			pos,
			radius * 2.5,
			Color(
				0.03,
				0.35,
				1.0,
				alpha * 0.10
			)
		)

		draw_circle(
			pos,
			radius,
			Color(
				0.15,
				0.85,
				1.0,
				alpha * 0.50
			)
		)

		draw_circle(
			pos,
			radius * 0.4,
			Color(
				0.75,
				0.95,
				1.0,
				alpha * 0.65
			)
		)

	# Small pulsing engine core
	var origin := to_local(
		player.to_global(engine_offset)
	)

	var pulse := (
		sin(elapsed_time * 22.0) + 1.0
	) * 0.5

	draw_circle(
		origin,
		7.0 + pulse * 3.0,
		Color(
			0.05,
			0.55,
			1.0,
			0.16
		)
	)

	draw_circle(
		origin,
		3.0 + pulse,
		Color(
			0.45,
			0.9,
			1.0,
			0.75
		)
	)


# =====================================
# GLOWING BULLETS
# =====================================

func draw_bullet_glows():

	if not bullet_glow_enabled:
		return

	for bullet in get_tree().get_nodes_in_group("bullet"):

		if not is_instance_valid(bullet):
			continue

		if not bullet is Node2D:
			continue

		if bullet.is_queued_for_deletion():
			continue

		var bullet_node := bullet as Node2D

		var pos := to_local(
			bullet_node.global_position
		)

		# Outer soft glow
		draw_circle(
			pos,
			bullet_glow_size * 1.8,
			Color(
				0.05,
				0.45,
				1.0,
				0.08
			)
		)

		# Inner cyan glow
		draw_circle(
			pos,
			bullet_glow_size,
			Color(
				0.12,
				0.75,
				1.0,
				0.20
			)
		)

		# Fading laser trail
		draw_line(
			pos,
			pos + Vector2(0.0, 26.0),
			Color(
				0.1,
				0.65,
				1.0,
				0.15
			),
			6.0,
			true
		)

		draw_line(
			pos,
			pos + Vector2(0.0, 18.0),
			Color(
				0.4,
				0.9,
				1.0,
				0.55
			),
			2.0,
			true
		)


# =====================================
# ENEMY EXPLOSION SHOCKWAVES
# =====================================

func _on_main_child_entered(child: Node):

	connect_enemy(child)


func connect_enemy(child: Node):

	if not child is Node2D:
		return

	if not child.has_signal("destroyed"):
		return

	var callback := Callable(
		self,
		"_on_enemy_destroyed"
	).bind(child)

	if not child.is_connected(
		"destroyed",
		callback
	):

		child.connect(
			"destroyed",
			callback
		)


func _on_enemy_destroyed(
	_points: int,
	enemy: Node2D
):

	if not initialized:
		return

	if not shockwave_enabled:
		return

	if int(main.get("state")) != 1:
		return

	var wave := {

		"position": to_local(
			enemy.global_position
		),

		"life": 0.45,

		"max_life": 0.45
	}

	shockwaves.append(wave)


func update_shockwaves(delta: float):

	for i in range(
		shockwaves.size() - 1,
		-1,
		-1
	):

		var wave: Dictionary = shockwaves[i]

		wave["life"] = (
			float(wave["life"]) - delta
		)

		if float(wave["life"]) <= 0.0:

			shockwaves.remove_at(i)


func draw_shockwaves():

	if not shockwave_enabled:
		return

	for wave in shockwaves:

		var pos: Vector2 = wave["position"]

		var life: float = wave["life"]
		var max_life: float = wave["max_life"]

		var progress := clampf(
			1.0 - life / max_life,
			0.0,
			1.0
		)

		var radius := lerpf(
			8.0,
			75.0,
			progress
		)

		var alpha := 1.0 - progress

		# Outer expanding shockwave
		draw_arc(
			pos,
			radius,
			0.0,
			TAU,
			48,
			Color(
				1.0,
				0.55,
				0.15,
				alpha * 0.65
			),
			2.0,
			true
		)

		# Secondary inner ring
		draw_arc(
			pos,
			radius * 0.70,
			0.0,
			TAU,
			48,
			Color(
				1.0,
				0.85,
				0.40,
				alpha * 0.40
			),
			1.0,
			true
		)

		# Brief bright central flash
		if progress < 0.30:

			draw_circle(
				pos,
				14.0 * (1.0 - progress),
				Color(
					1.0,
					0.78,
					0.38,
					alpha * 0.30
				)
			)


# =====================================
# PLAYER DAMAGE OVERLAY
# =====================================

func create_damage_overlay():

	damage_rect = ColorRect.new()

	damage_rect.name = "DamageVignette"

	damage_rect.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	damage_rect.z_index = -2

	var shader := Shader.new()

	shader.code = """
	shader_type canvas_item;

	uniform float damage_amount = 0.0;

	void fragment() {

		vec2 centered_uv = UV - vec2(0.5);

		float distance_from_center = length(
			centered_uv * vec2(1.2, 1.0)
		);

		float edge = smoothstep(
			0.28,
			0.72,
			distance_from_center
		);

		COLOR = vec4(
			0.9,
			0.015,
			0.05,
			edge * damage_amount
		);
	}
	"""

	damage_material = ShaderMaterial.new()

	damage_material.shader = shader

	damage_material.set_shader_parameter(
		"damage_amount",
		0.0
	)

	damage_rect.material = damage_material

	ui.add_child(damage_rect)

	damage_rect.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	damage_rect.hide()


func check_player_damage():

	var current_lives := int(
		main.get("lives")
	)

	if current_lives < previous_lives:

		if damage_flash_enabled:
			damage_remaining = 0.35

		if screen_shake_enabled:
			shake_remaining = 0.18

	previous_lives = current_lives


func update_damage_effect(delta: float):

	if damage_remaining > 0.0:

		damage_remaining = maxf(
			damage_remaining - delta,
			0.0
		)

		var intensity := (
			damage_remaining / 0.35
			* damage_flash_strength
		)

		damage_material.set_shader_parameter(
			"damage_amount",
			intensity
		)

		damage_rect.show()

	else:

		damage_rect.hide()

	update_screen_shake(delta)


func update_screen_shake(delta: float):

	# Avoid interfering with an existing Camera2D
	if get_viewport().get_camera_2d() != null:

		reset_screen_shake()

		shake_remaining = 0.0

		return

	if shake_remaining <= 0.0:

		reset_screen_shake()

		return

	shake_remaining = maxf(
		shake_remaining - delta,
		0.0
	)

	if not shaking:

		original_canvas_transform = (
			get_viewport().canvas_transform
		)

		shaking = true

	var intensity := (
		shake_remaining / 0.18
		* screen_shake_strength
	)

	var offset := Vector2(
		rng.randf_range(-intensity, intensity),
		rng.randf_range(-intensity, intensity)
	)

	var transform_copy := original_canvas_transform

	transform_copy.origin += offset

	get_viewport().canvas_transform = transform_copy


func reset_screen_shake():

	if shaking:

		get_viewport().canvas_transform = (
			original_canvas_transform
		)

		shaking = false


# =====================================
# GAME STATE AND UPDATE
# =====================================

func update_visibility():

	var game_state := int(main.get("state"))

	# Existing enum:
	# MENU = 0
	# PLAYING = 1
	# PAUSED = 2
	# GAME_OVER = 3

	var show_gameplay := game_state != 0

	scenery_canvas.visible = show_gameplay

	visible = show_gameplay

	level_label.visible = (
		game_state == 1
		or game_state == 2
	)

	if game_state != 1:

		damage_rect.hide()

		reset_screen_shake()


func _process(delta: float):

	if not initialized:
		return

	update_visibility()

	var game_state := int(
		main.get("state")
	)

	if game_state != 1:

		# Freeze animation during menu,
		# pause and Game Over
		if game_state == 3:

			damage_remaining = 0.0
			shake_remaining = 0.0

		queue_redraw()

		return

	elapsed_time += delta

	scenery.advance(
		delta,
		get_viewport_rect().size
	)

	update_engine(delta)

	update_shockwaves(delta)

	check_player_damage()

	update_damage_effect(delta)

	update_level_label()

	queue_redraw()


func _draw():

	if not initialized:
		return

	if int(main.get("state")) == 0:
		return

	draw_engine()

	draw_bullet_glows()

	draw_shockwaves()


func _exit_tree():

	reset_screen_shake()


# =====================================
# PROCEDURAL SPACE SCENERY
# =====================================

class SpaceScenery:
	extends Node2D

	var galaxy_texture: Texture2D
	var earth_texture: Texture2D
	var mars_texture: Texture2D
	var venus_texture: Texture2D

	var glow_texture: GradientTexture2D

	var background_brightness: float = 0.60
	var background_pan: float = 12.0

	var earth_size: float = 290.0
	var mars_size: float = 145.0
	var venus_size: float = 100.0

	var planet_brightness: float = 0.65
	var atmosphere_strength: float = 0.22

	var distant_count: int = 70
	var middle_count: int = 45
	var near_count: int = 25

	var screen_size: Vector2 = Vector2.ZERO

	var elapsed: float = 0.0

	var stars: Array[Dictionary] = []

	var random := RandomNumberGenerator.new()


	func _ready():

		random.randomize()

		create_glow_texture()

		screen_size = get_viewport_rect().size

		initialize_stars()

		queue_redraw()


	# =================================
	# PROCEDURAL ATMOSPHERE TEXTURE
	# =================================

	func create_glow_texture():

		var gradient := Gradient.new()

		gradient.offsets = PackedFloat32Array([
			0.0,
			0.65,
			0.82,
			1.0
		])

		gradient.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 0.0),
			Color(1.0, 1.0, 1.0, 0.10),
			Color(1.0, 1.0, 1.0, 0.65),
			Color(1.0, 1.0, 1.0, 0.0)
		])

		glow_texture = GradientTexture2D.new()

		glow_texture.gradient = gradient

		glow_texture.width = 256
		glow_texture.height = 256

		glow_texture.fill = (
			GradientTexture2D.FILL_RADIAL
		)

		glow_texture.fill_from = Vector2(
			0.5,
			0.5
		)

		glow_texture.fill_to = Vector2(
			1.0,
			0.5
		)


	# =================================
	# STAR INITIALIZATION
	# =================================

	func initialize_stars():

		stars.clear()

		add_star_layer(
			distant_count,
			0,
			8.0,
			16.0,
			0.4,
			0.8
		)

		add_star_layer(
			middle_count,
			1,
			20.0,
			38.0,
			0.7,
			1.2
		)

		add_star_layer(
			near_count,
			2,
			45.0,
			85.0,
			1.0,
			1.8
		)


	func add_star_layer(
		count: int,
		layer: int,
		min_speed: float,
		max_speed: float,
		min_radius: float,
		max_radius: float
	):

		for i in range(count):

			var star := {

				"position": Vector2(
					random.randf_range(
						0.0,
						screen_size.x
					),
					random.randf_range(
						0.0,
						screen_size.y
					)
				),

				"speed": random.randf_range(
					min_speed,
					max_speed
				),

				"radius": random.randf_range(
					min_radius,
					max_radius
				),

				"phase": random.randf_range(
					0.0,
					TAU
				),

				"brightness": random.randf_range(
					0.2,
					0.65
				),

				"layer": layer
			}

			stars.append(star)


	# =================================
	# ANIMATION UPDATE
	# =================================

	func advance(
		delta: float,
		area_size: Vector2
	):

		if area_size.x <= 0.0 or area_size.y <= 0.0:
			return

		if screen_size != area_size:

			screen_size = area_size

			initialize_stars()

		elapsed += delta

		for star in stars:

			var pos: Vector2 = star["position"]

			var speed: float = star["speed"]

			pos.y += speed * delta

			pos.x -= speed * 0.06 * delta

			if pos.y > screen_size.y + 5.0:

				pos.y = -5.0

				pos.x = random.randf_range(
					0.0,
					screen_size.x
				)

			if pos.x < -5.0:

				pos.x = screen_size.x + 5.0

			star["position"] = pos

		queue_redraw()


	# =================================
	# BACKGROUND DRAWING
	# =================================

	func draw_galaxy():

		# Dark space base
		draw_rect(
			Rect2(
				Vector2.ZERO,
				screen_size
			),
			Color("#030714")
		)

		if galaxy_texture == null:
			return

		var texture_size := galaxy_texture.get_size()

		if texture_size.x <= 0.0 or texture_size.y <= 0.0:
			return

		# Preserve the original image aspect ratio
		var cover_scale := maxf(
			screen_size.x / texture_size.x,
			screen_size.y / texture_size.y
		)

		var zoom := (
			1.10
			+ sin(elapsed * 0.12) * 0.025
		)

		var final_size := (
			texture_size * cover_scale * zoom
		)

		var pan := Vector2(
			sin(elapsed * 0.10) * background_pan,
			cos(elapsed * 0.08) * background_pan
		)

		var position_offset := (
			(screen_size - final_size) / 2.0
			+ pan
		)

		draw_texture_rect(
			galaxy_texture,
			Rect2(
				position_offset,
				final_size
			),
			false,
			Color(
				background_brightness,
				background_brightness,
				background_brightness,
				1.0
			)
		)


	# =================================
	# STAR LAYER DRAWING
	# =================================

	func draw_stars(layer: int):

		for star in stars:

			if int(star["layer"]) != layer:
				continue

			var pos: Vector2 = star["position"]

			var radius: float = star["radius"]

			var brightness: float = star["brightness"]

			var phase: float = star["phase"]

			var twinkle := (
				0.80
				+ sin(elapsed * 1.6 + phase)
				* 0.20
			)

			var alpha := brightness * twinkle

			if layer == 2:

				# Small trails for closer stars
				draw_line(
					pos,
					pos - Vector2(
						0.0,
						radius * 3.0
					),
					Color(
						0.55,
						0.75,
						1.0,
						alpha * 0.30
					),
					1.0,
					true
				)

			draw_circle(
				pos,
				radius,
				Color(
					0.78,
					0.9,
					1.0,
					alpha
				)
			)


	# =================================
	# PLANET RENDERING
	# =================================

	func draw_planet(
		texture: Texture2D,
		center: Vector2,
		diameter: float,
		angle: float,
		atmosphere_color: Color
	):

		if texture == null:
			return

		var texture_size := texture.get_size()

		if texture_size.x <= 0.0 or texture_size.y <= 0.0:
			return

		var scale_factor := (
			diameter
			/ maxf(
				texture_size.x,
				texture_size.y
			)
		)

		var final_size := (
			texture_size * scale_factor
		)

		# Position and rotate around the planet center
		draw_set_transform(
			center,
			angle,
			Vector2.ONE
		)

		# Render atmospheric halo
		if glow_texture != null:

			var halo_size := Vector2.ONE * (
				diameter * 1.20
			)

			draw_texture_rect(
				glow_texture,
				Rect2(
					-halo_size / 2.0,
					halo_size
				),
				false,
				Color(
					atmosphere_color.r,
					atmosphere_color.g,
					atmosphere_color.b,
					atmosphere_strength
				)
			)

		# Render original planet asset
		draw_texture_rect(
			texture,
			Rect2(
				-final_size / 2.0,
				final_size
			),
			false,
			Color(
				planet_brightness,
				planet_brightness,
				planet_brightness,
				0.95
			)
		)

		# Reset drawing transformation
		draw_set_transform(
			Vector2.ZERO,
			0.0,
			Vector2.ONE
		)


	func draw_planets():

		# Earth follows a slow right-side orbit
		var earth_position := Vector2(
			screen_size.x * 0.88
			+ sin(elapsed * 0.15) * 28.0,

			screen_size.y * 0.64
			+ cos(elapsed * 0.22) * 70.0
		)

		draw_planet(
			earth_texture,
			earth_position,
			earth_size,
			elapsed * 0.035,
			Color("#5EC5FF")
		)

		# Mars stays mainly on the upper-left
		var mars_position := Vector2(
			screen_size.x * 0.13
			+ cos(elapsed * 0.20) * 18.0,

			screen_size.y * 0.29
			+ sin(elapsed * 0.24) * 45.0
		)

		draw_planet(
			mars_texture,
			mars_position,
			mars_size,
			elapsed * 0.055,
			Color("#FF8254")
		)

		# Venus stays mainly on the lower-left
		var venus_position := Vector2(
			screen_size.x * 0.18
			+ sin(elapsed * 0.28) * 16.0,

			screen_size.y * 0.81
			+ cos(elapsed * 0.30) * 35.0
		)

		draw_planet(
			venus_texture,
			venus_position,
			venus_size,
			-elapsed * 0.045,
			Color("#FFD18A")
		)


	# =================================
	# RENDER ALL SCENERY LAYERS
	# =================================

	func _draw():

		if screen_size == Vector2.ZERO:
			return

		# Layer 1: Galaxy image
		draw_galaxy()

		# Layer 2: Distant stars
		draw_stars(0)

		# Layer 3: Medium-distance stars
		draw_stars(1)

		# Layer 4: Planets
		draw_planets()

		# Layer 5: Close stars
		draw_stars(2)
