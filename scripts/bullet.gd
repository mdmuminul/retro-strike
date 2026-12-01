extends Area2D

# =====================================
# BULLET SETTINGS
# =====================================

@export_group("Bullet Settings")

@export var speed: float = 550.0

@export var damage: int = 1

@export var cleanup_margin: float = 100.0


@export_group("Collision Settings")

@export var hitbox_half_width: float = 3.0

@export var hitbox_half_length: float = 8.0

# Enemy collision layer 2.
@export_flags_2d_physics
var enemy_collision_mask: int = 2


# =====================================
# BULLET STATE
# =====================================

var consumed: bool = false


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	add_to_group("bullet")

	# Bullet damage is handled by swept
	# collision queries instead of Area2D
	# overlap signals.
	monitoring = false

	monitorable = false


# =====================================
# BULLET MOVEMENT
# =====================================

func _physics_process(delta: float):

	if consumed:

		return

	var start_position := global_position

	var next_position := (
		start_position
		+ Vector2.UP * speed * delta
	)

	if check_swept_collision(
		start_position,
		next_position
	):

		return

	global_position = next_position

	check_screen_boundary()


# =====================================
# SWEPT COLLISION DETECTION
# =====================================

func check_swept_collision(
	start_position: Vector2,
	end_position: Vector2
) -> bool:

	var space_state := (
		get_world_2d().direct_space_state
	)

	var nearest_enemy: Area2D = null

	var nearest_position := Vector2.ZERO

	var nearest_distance: float = INF

	# Check the center and both sides
	# of the bullet's collision width.
	var offsets: Array[float] = [

		-hitbox_half_width,

		0.0,

		hitbox_half_width
	]

	for horizontal_offset in offsets:

		var ray_start := (
			start_position
			+ Vector2(
				horizontal_offset,
				hitbox_half_length
			)
		)

		var ray_end := (
			end_position
			+ Vector2(
				horizontal_offset,
				-hitbox_half_length
			)
		)

		var query := (
			PhysicsRayQueryParameters2D.create(
				ray_start,
				ray_end
			)
		)

		query.collision_mask = (
			enemy_collision_mask
		)

		query.collide_with_areas = true

		query.collide_with_bodies = false

		query.hit_from_inside = true

		var excluded: Array[RID] = [
			get_rid()
		]

		# Ignore destroyed or unrelated objects.
		for attempt in range(16):

			query.exclude = excluded

			var result := (
				space_state.intersect_ray(query)
			)

			if result.is_empty():

				break

			var collider = result.get(
				"collider"
			)

			if (
				is_instance_valid(collider)

				and collider.is_in_group("enemy")

				and not collider.is_queued_for_deletion()

				and collider.has_method("take_damage")

				and not bool(collider.is_dead)
			):

				var hit_position: Vector2 = (
					result["position"]
				)

				var hit_distance := (
					ray_start.distance_to(
						hit_position
					)
				)

				if hit_distance < nearest_distance:

					nearest_distance = hit_distance

					nearest_enemy = collider as Area2D

					nearest_position = hit_position

				break

			excluded.append(result["rid"])

	if is_instance_valid(nearest_enemy):

		register_hit(
			nearest_enemy,
			nearest_position
		)

		return true

	return false


# =====================================
# REGISTER BULLET IMPACT
# =====================================

func register_hit(
	enemy: Area2D,
	hit_position: Vector2
):

	if consumed:

		return

	if not is_instance_valid(enemy):

		return

	# Prevent duplicate damage.
	consumed = true

	global_position = hit_position

	enemy.take_damage(
		damage,
		hit_position
	)

	hide()

	queue_free()


# =====================================
# REMOVE OFFSCREEN BULLETS
# =====================================

func check_screen_boundary():

	if global_position.y < -cleanup_margin:

		queue_free()
