extends Control

# =====================================
# MOBILE CONTROL SETTINGS
# =====================================

@export_group("Mobile Controls")

@export var force_mobile_controls: bool = false

@export var joystick_radius: float = 76.0
@export var joystick_knob_radius: float = 29.0

@export var fire_button_radius: float = 58.0

@export var bottom_margin: float = 25.0
@export var side_margin: float = 30.0

@export_range(0.0, 0.9, 0.05)
var dead_zone: float = 0.12

@export_range(0.1, 1.0, 0.05)
var control_opacity: float = 0.65


# =====================================
# CONSTANTS
# =====================================

const STATE_PLAYING = 1

const CYAN = Color("#9EEAFF")
const RED = Color("#FF8995")
const WHITE = Color("#EFFAFF")


# =====================================
# REFERENCES
# =====================================

var main

var controls_layer: CanvasLayer

var initialized: bool = false

var mobile_enabled: bool = false

var controls_active: bool = false


# =====================================
# JOYSTICK STATE
# =====================================

var joystick_center: Vector2 = Vector2.ZERO

var joystick_offset: Vector2 = Vector2.ZERO

var movement_vector: Vector2 = Vector2.ZERO

var joystick_touch_index: int = -1


# =====================================
# FIRE BUTTON STATE
# =====================================

var fire_center: Vector2 = Vector2.ZERO

var fire_touch_index: int = -1

var fire_pressed: bool = false


# =====================================
# RESPONSIVE SCALING
# =====================================

var ui_scale: float = 1.0

var scaled_joystick_radius: float = 76.0

var scaled_knob_radius: float = 29.0

var scaled_fire_radius: float = 58.0


# =====================================
# INITIALIZATION
# =====================================

func _ready():

	process_mode = Node.PROCESS_MODE_ALWAYS

	main = get_parent()

	hide()

	call_deferred("_initialize")


func _initialize():

	process_mode = Node.PROCESS_MODE_ALWAYS

	# Render above the gameplay independently
	# of the world and background animations.
	controls_layer = CanvasLayer.new()

	controls_layer.name = "MobileControlLayer"

	controls_layer.layer = 5

	controls_layer.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	main.add_child(controls_layer)

	# Move drawing into a dedicated CanvasLayer
	# while keeping MobileControls under Main.
	var drawing_root := Control.new()

	drawing_root.name = "TouchControlDrawing"

	drawing_root.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	controls_layer.add_child(drawing_root)

	drawing_root.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Render the joystick and fire button.
	drawing_root.draw.connect(
		_draw_controls.bind(drawing_root)
	)

	drawing_root.add_to_group(
		"mobile_control_drawing"
	)

	mobile_enabled = detect_mobile_device()

	get_viewport().size_changed.connect(
		update_layout
	)

	get_window().focus_exited.connect(
		reset_controls
	)

	update_layout()

	initialized = true

	update_control_visibility()

	print(
		"Mobile Controls initialized: ",
		mobile_enabled
	)


# =====================================
# DEVICE DETECTION
# =====================================

func detect_mobile_device() -> bool:

	if force_mobile_controls:

		return true

	if OS.has_feature("android"):

		return true

	if OS.has_feature("ios"):

		return true

	if DisplayServer.is_touchscreen_available():

		return true

	# Additional detection for mobile browsers.
	if OS.has_feature("web"):

		var result = JavaScriptBridge.eval(
			"""
			(function() {
				return /Android|iPhone|iPad|iPod|
				Mobile/i.test(
					navigator.userAgent.replace(
						/\\s/g, ''
					)
				) || navigator.maxTouchPoints > 0;
			})()
			""".replace("\n", "").replace("\t", ""),
			true
		)

		if result == true:

			return true

	return false


# =====================================
# FRAME UPDATE
# =====================================

func _process(_delta: float):

	if not initialized:

		return

	update_control_visibility()

	if controls_active:

		refresh_drawing()


# =====================================
# SHOW / HIDE CONTROLS
# =====================================

func update_control_visibility():

	var should_be_active := (

		mobile_enabled

		and int(main.state) == STATE_PLAYING

		and not get_tree().paused
	)

	if controls_active == should_be_active:

		return

	controls_active = should_be_active

	if controls_active:

		controls_layer.show()

	else:

		controls_layer.hide()

		reset_controls()

	refresh_drawing()


# =====================================
# RESPONSIVE LAYOUT
# =====================================

func update_layout():

	var screen_size := (
		get_viewport().get_visible_rect().size
	)

	ui_scale = clampf(
		minf(
			screen_size.x / 960.0,
			screen_size.y / 540.0
		),
		0.4,
		2.0
	)

	scaled_joystick_radius = (
		joystick_radius * ui_scale
	)

	scaled_knob_radius = (
		joystick_knob_radius * ui_scale
	)

	scaled_fire_radius = (
		fire_button_radius * ui_scale
	)

	joystick_center = Vector2(

		side_margin * ui_scale
		+ scaled_joystick_radius,

		screen_size.y
		- bottom_margin * ui_scale
		- scaled_joystick_radius
	)

	fire_center = Vector2(

		screen_size.x
		- side_margin * ui_scale
		- scaled_fire_radius,

		screen_size.y
		- bottom_margin * ui_scale
		- scaled_joystick_radius
	)

	reset_controls()

	refresh_drawing()


# =====================================
# TOUCH INPUT
# =====================================

func _input(event):

	if not initialized:

		return

	if not controls_active:

		return

	if int(main.state) != STATE_PLAYING:

		reset_controls()

		return

	if event is InputEventScreenTouch:

		handle_touch(event)

	elif event is InputEventScreenDrag:

		handle_drag(event)


# =====================================
# TOUCH PRESS / RELEASE
# =====================================

func handle_touch(event: InputEventScreenTouch):

	if event.pressed and not event.canceled:

		var joystick_distance := (
			event.position.distance_to(
				joystick_center
			)
		)

		var fire_distance := (
			event.position.distance_to(
				fire_center
			)
		)

		# Start controlling the joystick.
		if (
			joystick_touch_index == -1

			and joystick_distance
			<= scaled_joystick_radius * 1.2
		):

			joystick_touch_index = event.index

			update_joystick(event.position)

			get_viewport().set_input_as_handled()

		# Start continuous shooting.
		elif (
			fire_touch_index == -1

			and fire_distance
			<= scaled_fire_radius * 1.2
		):

			fire_touch_index = event.index

			fire_pressed = true

			get_viewport().set_input_as_handled()

	else:

		# Release joystick finger.
		if event.index == joystick_touch_index:

			joystick_touch_index = -1

			joystick_offset = Vector2.ZERO

			movement_vector = Vector2.ZERO

			get_viewport().set_input_as_handled()

		# Release fire finger.
		elif event.index == fire_touch_index:

			fire_touch_index = -1

			fire_pressed = false

			get_viewport().set_input_as_handled()

	refresh_drawing()


# =====================================
# TOUCH DRAGGING
# =====================================

func handle_drag(event: InputEventScreenDrag):

	if event.index == joystick_touch_index:

		update_joystick(event.position)

		get_viewport().set_input_as_handled()

	elif event.index == fire_touch_index:

		# Continue firing until the finger
		# is released, even if it moves.
		get_viewport().set_input_as_handled()

	refresh_drawing()


# =====================================
# JOYSTICK MOVEMENT CALCULATION
# =====================================

func update_joystick(touch_position: Vector2):

	var offset := (
		touch_position - joystick_center
	)

	var movement_radius := maxf(
		scaled_joystick_radius
		- scaled_knob_radius,
		1.0
	)

	joystick_offset = offset.limit_length(
		movement_radius
	)

	var raw_vector := (
		joystick_offset / movement_radius
	)

	var strength := raw_vector.length()

	if strength <= dead_zone:

		movement_vector = Vector2.ZERO

		return

	var adjusted_strength := clampf(

		(strength - dead_zone)
		/ (1.0 - dead_zone),

		0.0,

		1.0
	)

	movement_vector = (
		raw_vector.normalized()
		* adjusted_strength
	)


# =====================================
# PUBLIC PLAYER INPUT METHODS
# =====================================

func is_mobile_mode() -> bool:

	return mobile_enabled


func get_movement_vector() -> Vector2:

	if not controls_active:

		return Vector2.ZERO

	return movement_vector


func is_fire_pressed() -> bool:

	return controls_active and fire_pressed


# =====================================
# RESET TOUCH STATES
# =====================================

func reset_controls():

	joystick_touch_index = -1

	fire_touch_index = -1

	joystick_offset = Vector2.ZERO

	movement_vector = Vector2.ZERO

	fire_pressed = false

	refresh_drawing()


# =====================================
# REFRESH DRAWING
# =====================================

func refresh_drawing():

	if not is_inside_tree():

		return

	var drawing := get_tree().get_first_node_in_group(
		"mobile_control_drawing"
	) as Control

	if drawing != null:

		drawing.queue_redraw()


# =====================================
# DRAW ALL MOBILE CONTROLS
# =====================================

func _draw_controls(canvas: Control):

	if not controls_active:

		return

	draw_joystick(canvas)

	draw_fire_button(canvas)


# =====================================
# DRAW JOYSTICK
# =====================================

func draw_joystick(canvas: Control):

	var radius := scaled_joystick_radius

	var center := joystick_center

	var active := joystick_touch_index != -1

	var opacity := control_opacity

	if active:

		opacity = minf(
			control_opacity + 0.2,
			1.0
		)

	# Outer glow.
	canvas.draw_circle(

		center,

		radius + 5.0 * ui_scale,

		Color(0.15, 0.65, 0.9, 0.08)
	)

	# Dark transparent background.
	canvas.draw_circle(

		center,

		radius,

		Color(0.035, 0.08, 0.15, opacity)
	)

	# Outer border.
	canvas.draw_arc(

		center,

		radius,

		0.0,

		TAU,

		80,

		Color(0.5, 0.85, 1.0, opacity),

		2.0 * ui_scale,

		true
	)

	# Inner ring.
	canvas.draw_arc(

		center,

		radius * 0.72,

		0.0,

		TAU,

		64,

		Color(0.35, 0.65, 0.8, 0.28),

		1.0 * ui_scale,

		true
	)

	# Direction indicators.
	for i in range(4):

		var angle := (
			float(i) * PI / 2.0
		)

		var direction := Vector2(
			cos(angle),
			sin(angle)
		)

		var marker_position := (
			center
			+ direction * radius * 0.84
		)

		var perpendicular := Vector2(
			-direction.y,
			direction.x
		)

		var points := PackedVector2Array([

			marker_position
			+ direction * 5.0 * ui_scale,

			marker_position
			- direction * 4.0 * ui_scale
			+ perpendicular * 4.0 * ui_scale,

			marker_position
			- direction * 4.0 * ui_scale
			- perpendicular * 4.0 * ui_scale
		])

		canvas.draw_colored_polygon(

			points,

			Color(0.6, 0.85, 1.0, 0.6)
		)

	# Joystick handle.
	var knob_position := (
		center + joystick_offset
	)

	var knob_color := Color(
		0.12, 0.35, 0.48, 0.88
	)

	if active:

		knob_color = Color(
			0.15, 0.55, 0.7, 0.95
		)

	canvas.draw_circle(

		knob_position,

		scaled_knob_radius,

		knob_color
	)

	canvas.draw_arc(

		knob_position,

		scaled_knob_radius,

		0.0,

		TAU,

		48,

		CYAN,

		2.0 * ui_scale,

		true
	)

	canvas.draw_circle(

		knob_position,

		scaled_knob_radius * 0.45,

		Color(0.6, 0.9, 1.0, 0.3)
	)


# =====================================
# DRAW FIRE BUTTON
# =====================================

func draw_fire_button(canvas: Control):

	var radius := scaled_fire_radius

	var center := fire_center

	var button_color := Color(
		0.32,
		0.09,
		0.16,
		control_opacity
	)

	var border_color := Color(
		1.0,
		0.5,
		0.58,
		0.8
	)

	if fire_pressed:

		button_color = Color(
			0.75,
			0.14,
			0.2,
			0.95
		)

		border_color = WHITE

		radius *= 0.94

	# Outer glow.
	canvas.draw_circle(

		center,

		radius + 5.0 * ui_scale,

		Color(1.0, 0.2, 0.35, 0.08)
	)

	# Button background.
	canvas.draw_circle(

		center,

		radius,

		button_color
	)

	# Outer ring.
	canvas.draw_arc(

		center,

		radius,

		0.0,

		TAU,

		64,

		border_color,

		2.0 * ui_scale,

		true
	)

	# Inner ring.
	canvas.draw_arc(

		center,

		radius * 0.8,

		0.0,

		TAU,

		64,

		Color(1.0, 0.6, 0.65, 0.3),

		1.0 * ui_scale,

		true
	)

	# Lightning icon.
	var icon_center := (
		center + Vector2(0, -9 * ui_scale)
	)

	var icon_scale := 17.0 * ui_scale

	var lightning := PackedVector2Array([

		icon_center + Vector2(
			0.2, -1.0
		) * icon_scale,

		icon_center + Vector2(
			-0.8, 0.15
		) * icon_scale,

		icon_center + Vector2(
			-0.05, 0.05
		) * icon_scale,

		icon_center + Vector2(
			-0.3, 1.0
		) * icon_scale,

		icon_center + Vector2(
			0.85, -0.25
		) * icon_scale,

		icon_center + Vector2(
			0.1, -0.1
		) * icon_scale
	])

	canvas.draw_colored_polygon(

		lightning,

		WHITE
	)

	# Fire button label.
	var font := ThemeDB.fallback_font

	var font_size := maxi(
		int(15.0 * ui_scale),
		8
	)

	var label_text := "FIRE"

	var text_size := font.get_string_size(

		label_text,

		HORIZONTAL_ALIGNMENT_LEFT,

		-1,

		font_size
	)

	canvas.draw_string(

		font,

		center + Vector2(
			-text_size.x / 2.0,
			radius * 0.55
		),

		label_text,

		HORIZONTAL_ALIGNMENT_LEFT,

		-1,

		font_size,

		WHITE
	)
