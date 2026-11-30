extends Node

# =====================================
# WAVE CONFIGURATION
# =====================================

@export_group("Enemy Waves")

@export var base_max_enemies: int = 4
@export var maximum_enemies: int = 9

@export var formation_spacing: float = 115.0
@export var screen_margin: float = 75.0

@export var base_enemy_speed: float = 85.0
@export var speed_increase: float = 0.12

@export var base_wave_interval: float = 4.5
@export var minimum_wave_interval: float = 2.5


# =====================================
# VISUAL CONFIGURATION
# =====================================

@export_group("Enemy Appearance")

@export_range(0.0, 1.0, 0.05)
var enemy_saturation: float = 0.65

@export_range(0.0, 1.0, 0.05)
var enemy_brightness: float = 0.88

@export var health_bar_width: float = 34.0
@export var health_bar_height: float = 4.0


# =====================================
# GAME REFERENCES
# =====================================

const STATE_PLAYING = 1

const ENEMY_SCENE = preload(
	"res://scenes/enemy/enemy.tscn"
)

var main
var spawn_timer: Timer

var initialized: bool = false

var previous_formation: int = -1

var wave_number: int = 0

var enemy_shader: Shader


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	process_mode = Node.PROCESS_MODE_ALWAYS

	call_deferred("_initialize")


func _initialize():

	process_mode = Node.PROCESS_MODE_ALWAYS

	main = get_parent()

	spawn_timer = main.get_node_or_null(
		"EnemySpawnTimer"
	)

	if spawn_timer == null:

		push_error(
			"EnemyWaveManager: Spawn timer missing"
		)

		return

	if not main.has_method("_spawn_enemy"):

		push_error(
			"EnemyWaveManager: Original spawn method missing"
		)

		return

	# Disconnect the original random spawning system.
	var original_callback := Callable(
		main,
		"_spawn_enemy"
	)

	if spawn_timer.timeout.is_connected(
		original_callback
	):

		spawn_timer.timeout.disconnect(
			original_callback
		)

	# Connect the organized wave system.
	if not spawn_timer.timeout.is_connected(
		_spawn_wave
	):

		spawn_timer.timeout.connect(
			_spawn_wave
		)

	spawn_timer.one_shot = true

	create_enemy_shader()

	initialized = true

	print(
		"Organized enemy wave system initialized"
	)

	print(
		"Health bars enabled for all enemy types"
	)


# =====================================
# DIFFICULTY MANAGEMENT
# =====================================

func get_current_difficulty() -> int:

	return int(
		main.get_difficulty()
	)


func get_enemy_limit() -> int:

	return mini(
		base_max_enemies + get_current_difficulty(),
		maximum_enemies
	)


func get_wave_interval() -> float:

	return maxf(
		minimum_wave_interval,
		base_wave_interval
		- get_current_difficulty() * 0.35
	)


func get_formation_speed() -> float:

	return base_enemy_speed * (
		1.0
		+ get_current_difficulty()
		* speed_increase
	)


func count_active_enemies() -> int:

	var count: int = 0

	for enemy in get_tree().get_nodes_in_group(
		"enemy"
	):

		if is_instance_valid(enemy):

			if not enemy.is_queued_for_deletion():

				count += 1

	return count


# =====================================
# SPAWN ORGANIZED ENEMY WAVES
# =====================================

func _spawn_wave():

	if not initialized:
		return

	if int(main.state) != STATE_PLAYING:
		return

	var active_enemies := count_active_enemies()

	var available_slots := (
		get_enemy_limit() - active_enemies
	)

	# Prevent overcrowding.
	if available_slots <= 0:

		spawn_timer.start(0.85)

		return

	var difficulty := get_current_difficulty()

	var formation_count: int = 2

	match difficulty:

		0:

			formation_count = randi_range(2, 3)

		1:

			formation_count = 3

		2:

			formation_count = randi_range(3, 4)

		3:

			formation_count = 4

		_:

			formation_count = randi_range(4, 5)

	formation_count = mini(
		formation_count,
		available_slots
	)

	var formation := choose_formation()

	var positions := calculate_formation(
		formation,
		formation_count
	)

	var shared_speed := get_formation_speed()

	for spawn_position in positions:

		spawn_enemy(
			spawn_position,
			shared_speed
		)

	wave_number += 1

	# Schedule the next attack group.
	spawn_timer.start(
		get_wave_interval()
	)


# =====================================
# CHOOSE FORMATION
# =====================================

func choose_formation() -> int:

	var difficulty := get_current_difficulty()

	var options: Array[int] = [0, 1, 2]

	if difficulty >= 2:

		options.append(3)

	# Avoid repeating the same formation.
	if options.size() > 1:

		options.erase(
			previous_formation
		)

	var selected: int = options.pick_random()

	previous_formation = selected

	return selected


# =====================================
# FORMATION POSITIONS
# =====================================

func calculate_formation(
	formation: int,
	enemy_count: int
) -> Array[Vector2]:

	var positions: Array[Vector2] = []

	var viewport_width := (
		get_viewport().get_visible_rect().size.x
	)

	var safe_width := maxf(
		viewport_width - screen_margin * 2.0,
		0.0
	)

	var spacing := formation_spacing

	if enemy_count > 1:

		spacing = minf(
			formation_spacing,
			safe_width / float(enemy_count - 1)
		)

	var total_width := (
		float(enemy_count - 1) * spacing
	)

	var minimum_center := (
		screen_margin + total_width / 2.0
	)

	var maximum_center := (
		viewport_width
		- screen_margin
		- total_width / 2.0
	)

	var formation_center := (
		viewport_width / 2.0
	)

	if maximum_center >= minimum_center:

		formation_center = randf_range(
			minimum_center,
			maximum_center
		)

	var start_x := (
		formation_center - total_width / 2.0
	)

	var start_y: float = -90.0

	for i in range(enemy_count):

		var x := (
			start_x + float(i) * spacing
		)

		var y := start_y

		match formation:

			# -----------------------------
			# HORIZONTAL FORMATION
			# -----------------------------

			0:

				y = start_y

			# -----------------------------
			# V FORMATION
			# -----------------------------

			1:

				var center_index := (
					float(enemy_count - 1) / 2.0
				)

				y -= absf(
					float(i) - center_index
				) * 36.0

			# -----------------------------
			# DIAGONAL FORMATION
			# -----------------------------

			2:

				var direction := 1.0

				if wave_number % 2 == 0:

					direction = -1.0

				var diagonal_offset := (
					float(i) * 30.0
				)

				if direction < 0.0:

					diagonal_offset = (
						float(enemy_count - 1 - i)
						* 30.0
					)

				y -= diagonal_offset

			# -----------------------------
			# STAGGERED FORMATION
			# -----------------------------

			3:

				if i % 2 == 1:

					y -= 55.0

		positions.append(
			Vector2(x, y)
		)

	return positions


# =====================================
# CREATE INDIVIDUAL ENEMY
# =====================================

func spawn_enemy(
	spawn_position: Vector2,
	shared_speed: float
):

	var enemy = ENEMY_SCENE.instantiate()

	enemy.process_mode = (
		Node.PROCESS_MODE_PAUSABLE
	)

	enemy.position = spawn_position

	enemy.difficulty_multiplier = 1.0

	# Preserve the existing scoring,
	# damage, explosion and audio systems.

	enemy.destroyed.connect(
		main._on_enemy_destroyed.bind(enemy)
	)

	enemy.hit_player.connect(
		main._on_enemy_hit_player
	)

	enemy.damaged.connect(
		main._on_enemy_damaged
	)

	main.add_child(enemy)

	# Enemies in the same formation
	# move at the same speed.
	enemy.speed = shared_speed

	polish_enemy_appearance(enemy)


# =====================================
# REFINED ENEMY SHADER
# =====================================

func create_enemy_shader():

	enemy_shader = Shader.new()

	enemy_shader.code = """
	shader_type canvas_item;

	uniform float saturation = 0.65;
	uniform float brightness = 0.88;
	uniform float flash_amount = 0.0;

	void fragment() {

		vec4 original = COLOR;

		float luminance = dot(
			original.rgb,
			vec3(0.2126, 0.7152, 0.0722)
		);

		vec3 refined = mix(
			vec3(luminance),
			original.rgb,
			saturation
		);

		refined *= brightness;

		refined = mix(
			refined,
			vec3(1.0),
			flash_amount
		);

		COLOR = vec4(
			refined,
			original.a
		);
	}
	"""


# =====================================
# ENEMY VISUAL POLISH
# =====================================

func polish_enemy_appearance(enemy):

	var sprite = enemy.get_node_or_null(
		"Sprite2D"
	)

	if sprite != null:

		var material := ShaderMaterial.new()

		material.shader = enemy_shader

		material.set_shader_parameter(
			"saturation",
			enemy_saturation
		)

		material.set_shader_parameter(
			"brightness",
			enemy_brightness
		)

		material.set_shader_parameter(
			"flash_amount",
			0.0
		)

		sprite.material = material

		# Preserve the original enemy hit flash.
		enemy.flash_material = material

	polish_health_bar(enemy)


# =====================================
# HEALTH BAR FOR ALL ENEMIES
# =====================================

func polish_health_bar(enemy):

	var health_bar = enemy.get_node_or_null(
		"HealthBar"
	)

	if health_bar == null:
		return

	if not health_bar is ProgressBar:
		return

	# IMPORTANT:
	# All enemies display health bars,
	# including enemies with only 1 HP.

	health_bar.show()

	health_bar.visible = true

	health_bar.show_percentage = false

	health_bar.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	# Set the actual enemy health.
	health_bar.min_value = 0.0

	health_bar.max_value = float(
		enemy.max_health
	)

	health_bar.value = float(
		enemy.health
	)

	health_bar.step = 1.0

	# Dark background.
	var background := StyleBoxFlat.new()

	background.bg_color = Color("#192739")

	background.border_color = Color("#3E5367")

	background.set_border_width_all(1)

	background.set_corner_radius_all(2)

	background.content_margin_left = 0.0
	background.content_margin_right = 0.0
	background.content_margin_top = 0.0
	background.content_margin_bottom = 0.0

	# Refined health indicator.
	var fill := StyleBoxFlat.new()

	fill.bg_color = Color("#78B7A1")

	fill.set_corner_radius_all(2)

	fill.content_margin_left = 0.0
	fill.content_margin_right = 0.0
	fill.content_margin_top = 0.0
	fill.content_margin_bottom = 0.0

	health_bar.add_theme_stylebox_override(
		"background",
		background
	)

	health_bar.add_theme_stylebox_override(
		"fill",
		fill
	)

	# Consistent health bar dimensions.
	health_bar.custom_minimum_size = Vector2(
		health_bar_width,
		health_bar_height
	)

	health_bar.size = Vector2(
		health_bar_width,
		health_bar_height
	)

	# Center the health bar horizontally.
	# Preserve its existing vertical position.
	health_bar.position.x = (
		-health_bar_width / 2.0
	)

	# Update the color whenever health changes.
	var health_callback := (
		_on_health_changed.bind(health_bar)
	)

	if not health_bar.value_changed.is_connected(
		health_callback
	):

		health_bar.value_changed.connect(
			health_callback
		)

	# Initialize the correct health color.
	_on_health_changed(
		health_bar.value,
		health_bar
	)


# =====================================
# DYNAMIC HEALTH COLOR TRANSITION
# =====================================

func _on_health_changed(
	value: float,
	health_bar: ProgressBar
):

	var ratio := clampf(
		value / maxf(
			health_bar.max_value,
			1.0
		),
		0.0,
		1.0
	)

	var fill := (
		health_bar.get_theme_stylebox("fill")
		as StyleBoxFlat
	)

	if fill == null:
		return

	var healthy_color := Color("#78B7A1")

	var warning_color := Color("#DBB16B")

	var critical_color := Color("#D16C7A")

	if ratio > 0.5:

		fill.bg_color = warning_color.lerp(
			healthy_color,
			(ratio - 0.5) * 2.0
		)

	else:

		fill.bg_color = critical_color.lerp(
			warning_color,
			ratio * 2.0
		)
