extends Area2D

# =====================================
# ENEMY SIGNALS
# =====================================

signal destroyed(points: int)
signal hit_player
signal damaged
signal escaped


# =====================================
# ENEMY CONFIGURATION
# =====================================

@export var min_speed: float = 70.0
@export var max_speed: float = 110.0

@export var escape_margin: float = 50.0


# =====================================
# NODE REFERENCES
# =====================================

@onready var sprite: Sprite2D = $Sprite2D

@onready var health_bar: ProgressBar = $HealthBar


# =====================================
# ENEMY TEXTURES
# =====================================

var enemy_textures = [

	preload(
		"res://assets/enemies/alien_red.png"
	),

	preload(
		"res://assets/enemies/alien_bug.png"
	),

	preload(
		"res://assets/enemies/alien_jelly.png"
	),

	preload(
		"res://assets/enemies/alien_armored.png"
	)
]


# =====================================
# ENEMY VARIABLES
# =====================================

var speed: float

var max_health: int = 1
var health: int = 1

var points: int = 10

var difficulty_multiplier: float = 1.0

var is_dead: bool = false

var flash_material: ShaderMaterial
var flash_tween: Tween


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	add_to_group("enemy")

	var enemy_type := randi_range(
		0,
		enemy_textures.size() - 1
	)

	sprite.texture = enemy_textures[
		enemy_type
	]

	match enemy_type:

		0:

			max_health = 1
			points = 10

		1:

			max_health = 2
			points = 20

		2:

			max_health = 3
			points = 30

		3:

			max_health = 5
			points = 50

	health = max_health

	speed = (
		randf_range(min_speed, max_speed)
		* difficulty_multiplier
	)

	setup_health_bar()

	setup_hit_effect()

	if not area_entered.is_connected(
		_on_area_entered
	):

		area_entered.connect(
			_on_area_entered
		)

	if not body_entered.is_connected(
		_on_body_entered
	):

		body_entered.connect(
			_on_body_entered
		)


# =====================================
# HEALTH BAR
# =====================================

func setup_health_bar():

	health_bar.min_value = 0

	health_bar.max_value = max_health

	health_bar.value = health

	health_bar.step = 1

	health_bar.show_percentage = false

	# All enemies have a visible health bar.
	health_bar.show()


# =====================================
# ENEMY MOVEMENT
# =====================================

func _physics_process(delta: float):

	if is_dead:
		return

	position.y += speed * delta

	check_escape()


# =====================================
# ENEMY ESCAPE DETECTION
# =====================================

func check_escape():

	var screen_bottom := (
		get_viewport_rect().size.y
	)

	# Wait until the enemy passes
	# beyond the bottom of the screen.
	if position.y > screen_bottom + escape_margin:

		if is_dead:
			return

		# Prevent duplicate escape events.
		is_dead = true

		# Notify EscapeManager.
		escaped.emit()

		queue_free()


# =====================================
# HIT EFFECT SHADER
# =====================================

func setup_hit_effect():

	var flash_shader := Shader.new()

	flash_shader.code = """
	shader_type canvas_item;

	uniform float flash_amount = 0.0;

	void fragment() {

		vec4 original = COLOR;

		original.rgb = mix(
			original.rgb,
			vec3(1.0),
			flash_amount
		);

		COLOR = original;
	}
	"""

	flash_material = ShaderMaterial.new()

	flash_material.shader = flash_shader

	sprite.material = flash_material


# =====================================
# ENEMY HIT FLASH
# =====================================

func play_hit_effect():

	if flash_tween != null and flash_tween.is_valid():

		flash_tween.kill()

	if flash_material == null:
		return

	flash_material.set_shader_parameter(
		"flash_amount",
		1.0
	)

	flash_tween = create_tween()

	flash_tween.tween_property(
		flash_material,
		"shader_parameter/flash_amount",
		0.0,
		0.12
	)


# =====================================
# BULLET COLLISION
# =====================================

func _on_area_entered(area: Area2D):

	if is_dead:
		return

	if not is_physics_processing():
		return

	if not area.is_in_group("bullet"):
		return

	if area.is_queued_for_deletion():
		return

	area.queue_free()

	health = maxi(
		health - 1,
		0
	)

	health_bar.value = health

	if health <= 0:

		is_dead = true

		destroyed.emit(points)

		queue_free()

	else:

		play_hit_effect()

		damaged.emit()


# =====================================
# PLAYER COLLISION
# =====================================

func _on_body_entered(body: Node2D):

	if is_dead:
		return

	if not is_physics_processing():
		return

	if body.is_in_group("player"):

		is_dead = true

		hit_player.emit()

		queue_free()
