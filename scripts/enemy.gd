extends Area2D

signal destroyed(points: int)
signal hit_player
signal damaged
signal escaped


# =====================================
# ENEMY MOVEMENT
# =====================================

@export_group("Enemy Movement")

@export var min_speed: float = 70.0
@export var max_speed: float = 110.0
@export var escape_margin: float = 50.0


# =====================================
# FULL BODY COLLISION
# =====================================

@export_group("Full Body Collision")

@export var automatic_hitbox: bool = true

@export_range(0.5, 1.5, 0.05)
var hitbox_width_multiplier: float = 1.10

@export_range(0.5, 1.5, 0.05)
var hitbox_height_multiplier: float = 1.05

@export var hitbox_padding: float = 2.0

@export var ignore_transparent_padding: bool = true


# =====================================
# IMPACT EFFECTS
# =====================================

@export_group("Impact Effects")

@export var enable_hit_particles: bool = true

@export_range(0, 20, 1)
var hit_particle_count: int = 7

@export var hit_flash_duration: float = 0.12


# =====================================
# NODE REFERENCES
# =====================================

@onready var sprite: Sprite2D = $Sprite2D

@onready var health_bar: ProgressBar = $HealthBar

@onready var collision_shape: CollisionShape2D = (
	$CollisionShape2D
)


# =====================================
# ENEMY TEXTURES
# =====================================

var enemy_textures = [
	preload("res://assets/enemies/alien_red.png"),
	preload("res://assets/enemies/alien_bug.png"),
	preload("res://assets/enemies/alien_jelly.png"),
	preload("res://assets/enemies/alien_armored.png")
]

# Cache texture boundaries to avoid
# repeatedly reading image data.
static var texture_bounds_cache: Dictionary = {}


# =====================================
# ENEMY STATE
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

	setup_enemy_type()

	setup_full_body_collision()

	setup_health_bar()

	setup_hit_effect()

	if not body_entered.is_connected(
		_on_body_entered
	):
		body_entered.connect(
			_on_body_entered
		)

	if area_entered.is_connected(
		_on_area_entered
	):
		area_entered.disconnect(
			_on_area_entered
		)


# =====================================
# RANDOM ENEMY TYPE
# =====================================

func setup_enemy_type():

	var enemy_type := randi_range(
		0,
		enemy_textures.size() - 1
	)

	sprite.texture = enemy_textures[enemy_type]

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


# =====================================
# AUTOMATIC FULL BODY COLLISION
# =====================================

func setup_full_body_collision():

	if not automatic_hitbox:
		return

	if sprite.texture == null:
		return

	var sprite_rect: Rect2 = sprite.get_rect()

	# Remove transparent padding from
	# the collision boundary.
	if ignore_transparent_padding:

		sprite_rect = get_visible_sprite_rect()

	# Convert sprite coordinates into
	# enemy root coordinates.
	var corners: Array[Vector2] = [

		sprite_rect.position,

		sprite_rect.position + Vector2(
			sprite_rect.size.x,
			0.0
		),

		sprite_rect.end,

		sprite_rect.position + Vector2(
			0.0,
			sprite_rect.size.y
		)
	]

	var first_corner := to_local(
		sprite.to_global(corners[0])
	)

	var minimum := first_corner
	var maximum := first_corner

	for corner in corners:

		var local_corner := to_local(
			sprite.to_global(corner)
		)

		minimum.x = minf(
			minimum.x,
			local_corner.x
		)

		minimum.y = minf(
			minimum.y,
			local_corner.y
		)

		maximum.x = maxf(
			maximum.x,
			local_corner.x
		)

		maximum.y = maxf(
			maximum.y,
			local_corner.y
		)

	var hitbox_size := maximum - minimum

	var hitbox_center := (
		minimum + maximum
	) / 2.0

	# Make shooting slightly more forgiving.
	hitbox_size.x *= hitbox_width_multiplier
	hitbox_size.y *= hitbox_height_multiplier

	hitbox_size += Vector2.ONE * (
		hitbox_padding * 2.0
	)

	hitbox_size.x = maxf(
		hitbox_size.x,
		4.0
	)

	hitbox_size.y = maxf(
		hitbox_size.y,
		4.0
	)

	# Give each enemy its own shape resource.
	var new_shape := RectangleShape2D.new()

	new_shape.size = hitbox_size

	collision_shape.scale = Vector2.ONE

	collision_shape.rotation = 0.0

	collision_shape.position = hitbox_center

	collision_shape.shape = new_shape

	collision_shape.disabled = false


# =====================================
# DETECT VISIBLE TEXTURE BOUNDARY
# =====================================

func get_visible_sprite_rect() -> Rect2:

	var sprite_rect := sprite.get_rect()

	var texture := sprite.texture

	if texture == null:
		return sprite_rect

	# Use the complete sprite rectangle
	# for atlas regions or animated frames.
	if (
		sprite.region_enabled
		or sprite.hframes != 1
		or sprite.vframes != 1
	):
		return sprite_rect

	var texture_id := texture.get_instance_id()

	var used_rect: Rect2i

	if texture_bounds_cache.has(texture_id):

		used_rect = texture_bounds_cache[texture_id]

	else:

		var image := texture.get_image()

		if image == null or image.is_empty():
			return sprite_rect

		used_rect = image.get_used_rect()

		texture_bounds_cache[texture_id] = (
			used_rect
		)

	if not used_rect.has_area():
		return sprite_rect

	var texture_size := texture.get_size()

	if texture_size.x <= 0.0:
		return sprite_rect

	if texture_size.y <= 0.0:
		return sprite_rect

	var relative_position := (
		Vector2(used_rect.position)
		/ texture_size
	)

	var relative_size := (
		Vector2(used_rect.size)
		/ texture_size
	)

	if sprite.flip_h:

		relative_position.x = (
			1.0
			- relative_position.x
			- relative_size.x
		)

	if sprite.flip_v:

		relative_position.y = (
			1.0
			- relative_position.y
			- relative_size.y
		)

	return Rect2(

		sprite_rect.position
		+ relative_position * sprite_rect.size,

		relative_size * sprite_rect.size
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
# MISSED ENEMY SYSTEM
# =====================================

func check_escape():

	var screen_bottom := (
		get_viewport_rect().size.y
	)

	if position.y > screen_bottom + escape_margin:

		if is_dead:
			return

		is_dead = true

		escaped.emit()

		queue_free()


# =====================================
# DAMAGE HANDLING
# =====================================

func take_damage(
	damage_amount: int = 1,
	hit_position: Vector2 = Vector2.ZERO
) -> bool:

	if is_dead:
		return false

	if is_queued_for_deletion():
		return false

	if not is_physics_processing():
		return false

	if damage_amount <= 0:
		return false

	health = maxi(
		health - damage_amount,
		0
	)

	health_bar.value = health

	if enable_hit_particles:

		create_hit_particles(
			hit_position
		)

	if health <= 0:

		destroy_enemy()

	else:

		play_hit_effect()

		damaged.emit()

	return true


# =====================================
# ENEMY DESTRUCTION
# =====================================

func destroy_enemy():

	if is_dead:
		return

	is_dead = true

	set_physics_process(false)

	if flash_tween != null:

		if flash_tween.is_valid():

			flash_tween.kill()

	destroyed.emit(points)

	queue_free()


# =====================================
# HIT FLASH SHADER
# =====================================

func setup_hit_effect():

	var flash_shader := Shader.new()

	flash_shader.code = """
		shader_type canvas_item;

		uniform float flash_amount = 0.0;

		void fragment(){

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


func play_hit_effect():

	if flash_tween != null:

		if flash_tween.is_valid():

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
		hit_flash_duration
	)


# =====================================
# IMPACT PARTICLES
# =====================================

func create_hit_particles(
	hit_position: Vector2
):

	if hit_particle_count <= 0:
		return

	var world := get_tree().current_scene

	if world == null:
		return

	var effect := Node2D.new()

	effect.name = "BulletImpact"

	effect.z_index = 15

	effect.process_mode = (
		Node.PROCESS_MODE_PAUSABLE
	)

	world.add_child(effect)

	if hit_position == Vector2.ZERO:

		effect.global_position = global_position

	else:

		effect.global_position = hit_position

	var particle_colors: Array[Color] = [
		Color("#FFFFFF"),
		Color("#9EEAFF"),
		Color("#56D6FF"),
		Color("#FFD66A")
	]

	var tween := effect.create_tween()

	tween.set_parallel(true)

	for i in range(hit_particle_count):

		var particle := Polygon2D.new()

		var particle_size := randf_range(
			1.5,
			3.5
		)

		particle.polygon = PackedVector2Array([

			Vector2(
				-particle_size,
				-particle_size
			),

			Vector2(
				particle_size,
				-particle_size
			),

			Vector2(
				particle_size,
				particle_size
			),

			Vector2(
				-particle_size,
				particle_size
			)
		])

		particle.color = (
			particle_colors.pick_random()
		)

		effect.add_child(particle)

		var direction := Vector2.RIGHT.rotated(
			randf_range(0.0, TAU)
		)

		var distance := randf_range(
			10.0,
			30.0
		)

		var duration := randf_range(
			0.12,
			0.25
		)

		tween.tween_property(
			particle,
			"position",
			direction * distance,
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

	tween.chain().tween_callback(
		effect.queue_free
	)


# =====================================
# LEGACY SIGNAL COMPATIBILITY
# =====================================

func _on_area_entered(_area: Area2D):

	pass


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
