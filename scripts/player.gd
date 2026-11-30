extends CharacterBody2D

signal shot_fired

# =====================================
# PLAYER SETTINGS
# =====================================

@export var speed: float = 300.0
@export var shoot_cooldown: float = 0.25
@export var max_ammo: int = 25
@export var reload_time: float = 2.0
@export var invulnerability_time: float = 1.5

@onready var bullet_spawn: Marker2D = $BulletSpawn
@onready var sprite: Sprite2D = $Sprite2D

# =====================================
# VARIABLES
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

var bullet_scene = preload(
	"res://scenes/bullet/bullet.tscn"
)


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
# PLAYER MOVEMENT
# =====================================

func _physics_process(delta):

	if not can_control:
		velocity = Vector2.ZERO
		return

	# Update damage protection
	update_invulnerability(delta)

	# Update reload progress
	update_reload(delta)

	# Shooting cooldown
	cooldown_timer = maxf(
		cooldown_timer - delta,
		0.0
	)

	# Keyboard movement
	var input_direction := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)

	# Mouse movement
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):

		var mouse_direction := (
			get_global_mouse_position() - global_position
		)

		if mouse_direction.length() > 10.0:

			input_direction = mouse_direction.normalized()

	velocity = input_direction.normalized() * speed

	move_and_slide()

	# Keep player inside the screen
	screen_size = get_viewport_rect().size

	var margin: float = 40.0

	position.x = clampf(
		position.x,
		margin,
		screen_size.x - margin
	)

	position.y = clampf(
		position.y,
		margin,
		screen_size.y - margin
	)

	# Shooting
	if Input.is_action_pressed("shoot"):
		shoot()


# =====================================
# SHOOTING SYSTEM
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

	# Stop bullets when the game is paused
	bullet.process_mode = Node.PROCESS_MODE_PAUSABLE

	get_tree().current_scene.add_child(bullet)

	bullet.global_position = bullet_spawn.global_position

	# Reduce ammunition
	current_ammo -= 1

	cooldown_timer = shoot_cooldown

	# Trigger shooting sound
	shot_fired.emit()

	update_ammo_display()

	# Automatically reload when ammunition is empty
	if current_ammo <= 0:
		reload()


# =====================================
# AMMUNITION AND RELOADING
# =====================================

func reload():

	if is_reloading or not can_control:
		return

	is_reloading = true

	reload_remaining = maxf(
		reload_time,
		0.001
	)

	update_ammo_display()


func update_reload(delta):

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
		1.0 - reload_remaining / maxf(reload_time, 0.001),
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

		ammo_label.text = "RELOADING..."

		ammo_label.modulate = Color.RED

	else:

		# Display only remaining ammunition
		ammo_label.text = str(current_ammo)

		ammo_label.modulate = Color.WHITE


# =====================================
# PLAYER DAMAGE AND PROTECTION
# =====================================

func try_take_hit() -> bool:

	if not can_control or is_invulnerable:
		return false

	is_invulnerable = true

	invulnerability_timer = invulnerability_time

	sprite.modulate.a = 0.3

	return true


func update_invulnerability(delta):

	if not is_invulnerable:
		return

	invulnerability_timer -= delta

	# Flash the spaceship
	if fmod(invulnerability_timer, 0.2) < 0.1:

		sprite.modulate.a = 0.3

	else:

		sprite.modulate.a = 1.0

	# Finish damage protection
	if invulnerability_timer <= 0.0:

		is_invulnerable = false

		invulnerability_timer = 0.0

		sprite.modulate.a = 1.0


# =====================================
# STOP PLAYER CONTROLS
# =====================================

func stop_controls():

	can_control = false

	velocity = Vector2.ZERO

	is_invulnerable = false

	invulnerability_timer = 0.0

	sprite.modulate.a = 1.0
