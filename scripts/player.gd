extends CharacterBody2D

signal shot_fired

# =====================================
# PLAYER CONFIGURATION
# =====================================

@export_group("Movement")

@export var speed: float = 450.0
@export var screen_margin: float = 40.0
@export var mouse_dead_zone: float = 5.0

@export_group("Weapon")

@export var shoot_cooldown: float = 0.25
@export var max_ammo: int = 25
@export var reload_time: float = 2.0

@export_group("Player Protection")

@export var invulnerability_time: float = 1.5


# =====================================
# NODE REFERENCES
# =====================================

@onready var bullet_spawn: Marker2D = $BulletSpawn
@onready var sprite: Sprite2D = $Sprite2D

var bullet_scene = preload(
	"res://scenes/bullet/bullet.tscn"
)


# =====================================
# PLAYER VARIABLES
# =====================================

var screen_size: Vector2

var current_ammo: int

var is_reloading: bool = false
var reload_remaining: float = 0.0

var cooldown_timer: float = 0.0

var can_control: bool = true

var is_invulnerable: bool = false
var invulnerability_timer: float = 0.0

var ammo_label: Label


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	add_to_group("player")

	screen_size = get_viewport_rect().size

	current_ammo = max_ammo

	ammo_label = get_parent().get_node_or_null(
		"UI/AmmoContainer/AmmoLabel"
	)

	update_ammo_display()


# =====================================
# PLAYER UPDATE
# =====================================

func _physics_process(delta: float):

	if not can_control:

		velocity = Vector2.ZERO

		return

	update_invulnerability(delta)

	update_reload(delta)

	cooldown_timer = maxf(
		cooldown_timer - delta,
		0.0
	)

	update_movement(delta)

	keep_inside_screen()

	if Input.is_action_pressed("shoot"):

		shoot()


# =====================================
# IMPROVED PLAYER MOVEMENT
# =====================================

func update_movement(delta: float):

	var input_direction := Vector2(

		Input.get_axis(
			"move_left",
			"move_right"
		),

		Input.get_axis(
			"move_up",
			"move_down"
		)
	)

	# Keyboard movement.
	velocity = (
		input_direction.normalized()
		* speed
	)

	# Mouse movement.
	if Input.is_mouse_button_pressed(
		MOUSE_BUTTON_LEFT
	):

		var mouse_direction := (
			get_global_mouse_position()
			- global_position
		)

		var distance := mouse_direction.length()

		if distance > mouse_dead_zone:

			# Prevent overshooting the cursor.
			var mouse_speed := minf(
				speed,
				distance / maxf(delta, 0.001)
			)

			velocity = (
				mouse_direction.normalized()
				* mouse_speed
			)

		else:

			velocity = Vector2.ZERO

	move_and_slide()


# =====================================
# SCREEN BOUNDARIES
# =====================================

func keep_inside_screen():

	screen_size = get_viewport_rect().size

	position.x = clampf(
		position.x,
		screen_margin,
		screen_size.x - screen_margin
	)

	position.y = clampf(
		position.y,
		screen_margin,
		screen_size.y - screen_margin
	)


# =====================================
# SHOOTING
# =====================================

func shoot():

	if not can_control:
		return

	if is_reloading:
		return

	if cooldown_timer > 0.0:
		return

	if current_ammo <= 0:

		reload()

		return

	var bullet = bullet_scene.instantiate()

	bullet.process_mode = (
		Node.PROCESS_MODE_PAUSABLE
	)

	get_tree().current_scene.add_child(
		bullet
	)

	bullet.global_position = (
		bullet_spawn.global_position
	)

	current_ammo -= 1

	cooldown_timer = shoot_cooldown

	shot_fired.emit()

	update_ammo_display()

	if current_ammo <= 0:

		reload()


# =====================================
# AUTOMATIC RELOAD
# =====================================

func reload():

	if is_reloading:
		return

	if not can_control:
		return

	is_reloading = true

	reload_remaining = maxf(
		reload_time,
		0.001
	)

	update_ammo_display()


func update_reload(delta: float):

	if not is_reloading:
		return

	reload_remaining = maxf(
		reload_remaining - delta,
		0.0
	)

	if reload_remaining <= 0.0:

		current_ammo = max_ammo

		is_reloading = false

		update_ammo_display()


func get_reload_progress() -> float:

	if not is_reloading:
		return 1.0

	return clampf(
		1.0 - reload_remaining
		/ maxf(reload_time, 0.001),
		0.0,
		1.0
	)


# =====================================
# AMMUNITION DISPLAY
# =====================================

func update_ammo_display():

	if ammo_label == null:
		return

	if is_reloading:

		ammo_label.text = "00"

		ammo_label.modulate = Color(
			"#FF6B79"
		)

	else:

		ammo_label.text = str(
			current_ammo
		)

		if current_ammo <= 5:

			ammo_label.modulate = Color(
				"#FFB454"
			)

		else:

			ammo_label.modulate = Color.WHITE


# =====================================
# PLAYER DAMAGE
# =====================================

func try_take_hit() -> bool:

	if not can_control:
		return false

	if is_invulnerable:
		return false

	activate_damage_protection()

	return true


# =====================================
# INVULNERABILITY
# =====================================

func activate_damage_protection():

	is_invulnerable = true

	invulnerability_timer = (
		invulnerability_time
	)

	sprite.modulate.a = 0.3


func update_invulnerability(delta: float):

	if not is_invulnerable:
		return

	invulnerability_timer -= delta

	if fmod(invulnerability_timer, 0.2) < 0.1:

		sprite.modulate.a = 0.3

	else:

		sprite.modulate.a = 1.0

	if invulnerability_timer <= 0.0:

		is_invulnerable = false

		invulnerability_timer = 0.0

		sprite.modulate.a = 1.0


# =====================================
# DISABLE PLAYER CONTROLS
# =====================================

func stop_controls():

	can_control = false

	velocity = Vector2.ZERO

	is_invulnerable = false

	invulnerability_timer = 0.0

	sprite.modulate.a = 1.0
