extends Node

# Attached programmatically by Main after its existing managers initialize.
var main
var db
var layer: CanvasLayer
var modal: Control
var modal_scroll: ScrollContainer
var modal_panel: PanelContainer
var original_menu_panel: Control
var password_row: BoxContainer
var body: VBoxContainer
var notice: Label
var mode: String = ""
var account: Button
var settings: Button
var leaderboard_button: Button
var history_button: Button
var pilot: Label
var countdown: bool = false
var allow_start: bool = false
var allow_resume: bool = false
var match_id: String = ""
var submitted: bool = false
var result_label: Label
var retry_cloud_button: Button
var retry_in_progress: bool = false
var previous_state: int = -1
var time_played: float = 0.0
var auth_name: LineEdit
var auth_email: LineEdit
var auth_password: LineEdit
var auth_confirm: LineEdit
var audio_manager
var library
var results
var auth_buttons: Array[Button] = []
var previous_hidden: bool = false
var visibility_poll: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	main = get_parent()
	db = get_node("/root/SupabaseManager")
	audio_manager = main.get_node("AudioManager")
	library = main.get_node("SoundLibrary")
	results = main.get_node("GameOverScreen")
	layer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	modal = Control.new()
	layer.add_child(modal)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.hide()
	var menu_box: Node = main.menu_action_button.get_parent()
	original_menu_panel = menu_box.get_parent() as Control
	account = make_button("PILOT", false)
	menu_box.add_child(account)
	menu_box.move_child(account, main.menu_best_score.get_index() + 1)
	account.pressed.connect(show_account)
	settings = make_button("SETTINGS", false)
	menu_box.add_child(settings)
	menu_box.move_child(settings, main.menu_action_button.get_index() + 1)
	settings.pressed.connect(show_settings)
	leaderboard_button = make_button("GLOBAL LEADERBOARD")
	menu_box.add_child(leaderboard_button)
	menu_box.move_child(leaderboard_button, main.menu_action_button.get_index() + 1)
	leaderboard_button.pressed.connect(show_leaderboard)
	history_button = make_button("GAME HISTORY")
	menu_box.add_child(history_button)
	menu_box.move_child(history_button, leaderboard_button.get_index() + 1)
	history_button.pressed.connect(show_history)
	main.menu_sound_button.hide()
	if is_instance_valid(audio_manager.settings_button):
		audio_manager.settings_button.hide()
	if is_instance_valid(library.library_button):
		library.library_button.hide()
	pilot = Label.new()
	pilot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pilot.add_theme_color_override("font_color", Color("#D7F2FF"))
	pilot.add_theme_color_override("font_shadow_color", Color("#020611"))
	pilot.add_theme_constant_override("shadow_offset_x", 2)
	pilot.add_theme_constant_override("shadow_offset_y", 2)
	pilot.z_index = 20
	main.ui.add_child(pilot)
	pilot.hide()
	get_viewport().size_changed.connect(layout_pilot)
	get_window().focus_exited.connect(on_focus_lost)
	db.identity_changed.connect(sync_identity)
	db.save_status.connect(on_save_status)
	# A restart can arrive before this controller; Main's guarded start handles it.
	sync_identity()
	if main.state == 0 and db.has_identity():
		main.menu_action_button.text = "PLAY GAME"

func layout_pilot() -> void:
	var s := clampf(get_viewport().get_visible_rect().size.x / 960.0, 0.65, 2.0)
	pilot.position = Vector2(16.0*s, (float(main.hud_height)+4.0)*s)
	pilot.add_theme_font_size_override("font_size", int(13*s))
	if is_instance_valid(modal_scroll):
		resize_modal()

func sync_identity() -> void:
	main.best_score = db.best()
	leaderboard_button.visible = main.state == 0
	history_button.visible = main.state == 0 and db.has_identity() and not db.guest
	if is_instance_valid(results):
		results.starting_best_score = main.best_score
	if is_instance_valid(audio_manager):
		audio_manager.starting_best_score = main.best_score
	account.text = "%s  |  %s" % [db.player_name.left(20), db.pilot_id()] if db.has_identity() else "PILOT LOGIN"
	main.menu_best_score.text = "BEST SCORE: " + str(main.best_score).pad_zeros(4)
	main.menu_action_button.text = "PLAY GAME" if main.state == 0 else main.menu_action_button.text
	if db.has_identity() and mode == "auth":
		close_modal()
		main.menu_overlay.show()
	elif not db.has_identity():
		show_auth(false)

func _process(delta: float) -> void:
	if not is_instance_valid(main):
		return
	var state := int(main.state)
	if state != previous_state:
		if state == 1 and previous_state != 2 and not countdown:
			match_id = db.uuid()
			submitted = false
			time_played = 0.0
		if state == 0:
			main.menu_action_button.text = "PLAY GAME"
			account.show()
			leaderboard_button.show()
			history_button.visible = db.has_identity() and not db.guest
			main.menu_info.text = "HOW TO PLAY — PC\nWASD / Arrow Keys — Move\nHold Left Mouse — Steer\nSPACE — Shoot\nESC — Pause"
			main.menu_info.add_theme_font_size_override("font_size", 16)
			main.menu_info.add_theme_color_override("font_color", Color("#B5D3E5"))
			main.menu_info.add_theme_constant_override("line_spacing", 5)
			main.menu_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			main.menu_info.show()
		elif state == 2:
			account.hide()
			leaderboard_button.hide()
			history_button.hide()
			main.menu_info.show()
		previous_state = state
	if state == 1 and not get_tree().paused:
		time_played += delta
	pilot.visible = state == 1 or state == 2
	if pilot.visible:
		layout_pilot()
		pilot.text = "PILOT ID: %s   |   %02d:%02d" % [db.pilot_id(), int(time_played / 60.0), int(time_played)%60]
	if state == 3 and not submitted and not match_id.is_empty():
		submitted = true
		db.queue_result(match_id,int(main.get_difficulty())+1,int(time_played),int(main.score))
	if state == 3 and is_instance_valid(results.content):
		if not is_instance_valid(result_label):
			result_label = make_label("", 14)
			results.content.add_child(result_label)
			retry_cloud_button = make_button("RETRY CLOUD SAVE", false)
			results.content.add_child(retry_cloud_button)
			retry_cloud_button.hide()
			retry_cloud_button.pressed.connect(retry_cloud_save)
			var result_leaderboard := make_button("GLOBAL LEADERBOARD", false)
			results.content.add_child(result_leaderboard)
			result_leaderboard.pressed.connect(show_leaderboard)
			results.update_panel_scale()
		update_cloud_save_ui()
	# Keep legacy entry points hidden, even if a manager updates them.
	main.menu_sound_button.hide()
	if is_instance_valid(audio_manager.settings_button):
		audio_manager.settings_button.hide()
	if is_instance_valid(library.library_button):
		library.library_button.hide()
	# Closing existing audio panels returns to Settings.
	if mode == "audio" and not audio_manager.settings_open and not library.library_open:
		show_settings()
	visibility_poll += delta
	if OS.has_feature("web") and state == 1 and not countdown and visibility_poll >= 0.25:
		visibility_poll = 0.0
		var hidden = JavaScriptBridge.eval("document.hidden || (matchMedia('(pointer: coarse)').matches && innerHeight > innerWidth)", true)
		if hidden == true:
			on_focus_lost()
		previous_hidden = hidden == true

func on_save_status(id: String, _message: String, _success: bool) -> void:
	if id == match_id:
		update_cloud_save_ui()

func update_cloud_save_ui() -> void:
	if not is_instance_valid(result_label) or not is_instance_valid(retry_cloud_button):
		return
	var status := str(db.last_status.get(match_id, "SAVING RESULTS..."))
	var failed: bool = status.begins_with("SAVE FAILED") and db.pending.has(match_id)
	var can_retry: bool = failed and db.has_identity() and not db.guest
	var show_retry: bool = can_retry and not retry_in_progress
	result_label.text = "RETRYING CLOUD SAVE..." if retry_in_progress else status
	var status_color := Color("#D7F2FF")
	if not retry_in_progress:
		if failed:
			status_color = Color("#FF8995")
		elif not db.pending.has(match_id) and db.last_status.has(match_id):
			status_color = Color("#63DBA5")
	result_label.add_theme_color_override("font_color", status_color)
	retry_cloud_button.disabled = db.busy or retry_in_progress
	if retry_cloud_button.visible != show_retry:
		retry_cloud_button.visible = show_retry
		results.call_deferred("update_panel_scale")

func retry_cloud_save() -> void:
	if retry_in_progress or db.busy or db.guest or not db.has_identity():
		return
	if not db.pending.has(match_id):
		return
	retry_in_progress = true
	update_cloud_save_ui()
	await db.flush_pending()
	retry_in_progress = false
	update_cloud_save_ui()

func on_focus_lost() -> void:
	if main.state == 1:
		var mobile = main.get_node_or_null("MobileControls")
		if is_instance_valid(mobile):
			mobile.reset_controls()
		main.pause_game()

func blocks_game_input() -> bool:
	return countdown or modal.visible or audio_manager.settings_open or library.library_open

func exit_to_entry() -> void:
	if db.busy:
		show_account()
		set_notice("Please wait for the current cloud request to finish.", true)
		return
	await db.logout()
	get_tree().paused = false
	get_tree().reload_current_scene()

func request_start() -> void:
	if not db.has_identity():
		show_auth(false)
		return
	if countdown or blocks_game_input():
		return
	await run_countdown(false)
	allow_start = true
	main._start_game()
	allow_start = false

func request_resume() -> void:
	if countdown or blocks_game_input():
		return
	await run_countdown(true)
	allow_resume = true
	main.resume_game()
	allow_resume = false

func run_countdown(resume: bool) -> void:
	countdown = true
	get_tree().paused = true
	open_modal("countdown", "MISSION RESUME" if resume else "MISSION LAUNCH")
	var number := make_label("3", 64)
	body.add_child(number)
	for n in range(3 if not resume else 2,0,-1):
		number.text = str(n)
		main.play_sound("hover")
		await get_tree().create_timer(1.0,true).timeout
	number.text = "GO!"
	main.play_sound("game_start")
	await get_tree().create_timer(0.35,true).timeout
	close_modal()
	countdown = false

func style(color: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 9
	s.content_margin_bottom = 9
	return s

func make_label(value: String, size: int = 18) -> Label:
	var l := Label.new()
	l.text = value
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color",Color("#BEEBFF"))
	l.add_theme_font_size_override("font_size",size)
	return l

func make_button(value: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = value
	b.custom_minimum_size = Vector2(0,42)
	b.add_theme_font_size_override("font_size",18)
	b.add_theme_stylebox_override("normal",style(Color("#15506B") if primary else Color("#14243A"),Color("#4C9EBE")))
	b.add_theme_stylebox_override("hover",style(Color("#245F7A"),Color("#86E7FF")))
	b.add_theme_stylebox_override("pressed",style(Color("#0D354C"),Color("#86E7FF")))
	var focus := style(Color.TRANSPARENT, Color("#9EEAFF"))
	focus.set_border_width_all(2)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_color_override("font_color", Color("#EFFAFF"))
	return b

# Keep the existing animated menu alive behind our interface.
# Only hide its central button panel, not AnimatedMenuAssets.
func show_menu_backdrop() -> void:
	if int(main.state) in [0, 2]:
		if is_instance_valid(original_menu_panel):
			original_menu_panel.hide()
		main.menu_overlay.show()

func restore_menu_panel() -> void:
	if is_instance_valid(original_menu_panel):
		original_menu_panel.show()

func open_modal(kind: String, title: String) -> void:
	show_menu_backdrop()
	password_row = null
	modal_panel = null
	modal_scroll = null
	for child in modal.get_children():
		modal.remove_child(child)
		child.queue_free()
	mode = kind
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.025, 0.055, 0.18) if int(main.state) == 0 else Color(0.02, 0.04, 0.09, 0.65)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	modal.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	modal_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	center.add_child(scroll)
	var area := get_viewport().get_visible_rect().size
	scroll.custom_minimum_size = Vector2(minf(680.0,area.x*0.94),1.0)
	var panel := PanelContainer.new()
	modal_panel = panel
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var frame := style(Color(0.035, 0.075, 0.135, 0.94), Color("#58CBEA"))
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(12)
	frame.content_margin_left = 24
	frame.content_margin_right = 24
	frame.content_margin_top = 18
	frame.content_margin_bottom = 18
	frame.shadow_color = Color(0.04, 0.45, 0.65, 0.28)
	frame.shadow_size = 12
	panel.add_theme_stylebox_override("panel", frame)
	scroll.add_child(panel)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation",8)
	panel.add_child(body)
	var brand := make_label("RETRO STRIKE", 36)
	brand.add_theme_color_override("font_color", Color("#9EEAFF"))
	brand.add_theme_color_override("font_shadow_color", Color("#236C91"))
	brand.add_theme_constant_override("shadow_offset_y", 2)
	body.add_child(brand)
	body.add_child(make_label("D E F E N D  T H E  G A L A X Y", 12))
	body.add_child(HSeparator.new())
	body.add_child(make_label(title,20))
	notice = make_label("",14)
	body.add_child(notice)
	notice.hide()
	modal.show()
	panel.minimum_size_changed.connect(resize_modal)
	resize_modal.call_deferred()

func close_modal() -> void:
	restore_menu_panel()
	modal_scroll = null
	modal_panel = null
	password_row = null
	mode = ""
	modal.hide()
	for child in modal.get_children():
		modal.remove_child(child)
		child.queue_free()

func add_action(value: String, callback: Callable, primary: bool = false) -> Button:
	var b := make_button(value,primary)
	body.add_child(b)
	b.pressed.connect(callback)
	return b

func field(placeholder: String, secret: bool = false, parent: Container = null) -> LineEdit:
	var input := LineEdit.new()
	input.placeholder_text = placeholder
	input.secret = secret
	input.custom_minimum_size = Vector2(0,44)
	input.add_theme_font_size_override("font_size",18)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_stylebox_override("normal",style(Color("#091423"),Color("#34556F")))
	input.add_theme_stylebox_override("focus",style(Color("#091423"),Color("#9EEAFF")))
	if parent == null:
		body.add_child(input)
	else:
		parent.add_child(input)
	return input

func resize_modal() -> void:
	if not is_instance_valid(modal_scroll) or not is_instance_valid(modal_panel):
		return
	var area := get_viewport().get_visible_rect().size
	if is_instance_valid(password_row):
		password_row.vertical = area.x < 690.0
	var width := minf(680.0 if mode in ["auth", "records"] else 560.0, area.x * 0.94)
	var height := minf(modal_panel.get_combined_minimum_size().y, area.y * 0.94)
	modal_scroll.custom_minimum_size = Vector2(width, maxf(height, 1.0))

func set_notice(message: String, error: bool = false) -> void:
	if not is_instance_valid(notice):
		return
	notice.text = message
	notice.visible = not message.is_empty()
	notice.add_theme_color_override("font_color", Color("#FF8995") if error else Color("#9EEAFF"))
	resize_modal.call_deferred()

func friendly_auth_error(message: String) -> String:
	var error := message.to_lower()
	if "rate limit" in error:
		return "Too many requests. Please try again later."
	if "invalid login credentials" in error:
		return "Incorrect email or password."
	if "email not confirmed" in error:
		return "This account is unconfirmed. Contact the game administrator."
	if "already registered" in error or "already exists" in error:
		return "Account already exists. Please log in."
	return message

func show_auth(register: bool) -> void:
	if db.busy and mode == "auth":
		return
	open_modal("auth", "CREATE PILOT ACCOUNT" if register else "PILOT LOGIN")
	auth_buttons.clear()
	var welcome := make_label("JOIN THE MISSION" if register else "WELCOME BACK, PILOT", 26)
	welcome.add_theme_color_override("font_color", Color("#9EEAFF"))
	welcome.add_theme_color_override("font_shadow_color", Color("#236C91"))
	welcome.add_theme_constant_override("shadow_offset_y", 2)
	body.add_child(welcome)
	var welcome_spacing := Control.new()
	welcome_spacing.custom_minimum_size = Vector2(0, 6)
	body.add_child(welcome_spacing)
	if register:
		auth_name = field("Pilot name (public display name)")
		auth_name.max_length = 50
	auth_email = field("Email address")
	auth_email.max_length = 254
	auth_email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	if register:
		password_row = HBoxContainer.new()
		password_row.add_theme_constant_override("separation", 8)
		body.add_child(password_row)
		auth_password = field("Password (8+ characters)", true, password_row)
		auth_confirm = field("Confirm password", true, password_row)
	else:
		auth_password = field("Password", true)
	var reveal := CheckButton.new()
	reveal.text = "Show password"
	body.add_child(reveal)
	reveal.toggled.connect(func(on: bool):
		auth_password.secret = not on
		if register:
			auth_confirm.secret = not on)
	body.move_child(notice, body.get_child_count()-1)
	auth_buttons.append(add_action("CREATE ACCOUNT" if register else "LOG IN", submit_auth.bind(register), true))
	auth_buttons.append(add_action("BACK TO LOGIN" if register else "CREATE ACCOUNT", show_auth.bind(not register)))
	body.add_child(HSeparator.new())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)
	var guest_button := make_button("PLAY AS GUEST")
	guest_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(guest_button)
	guest_button.pressed.connect(db.play_guest)
	auth_buttons.append(guest_button)
	var exit_button := make_button("EXIT GAME")
	main.style_exit_button(exit_button)
	exit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(exit_button)
	exit_button.pressed.connect(show_auth_exit.bind(register))
	auth_buttons.append(exit_button)
	auth_buttons.append(add_action("GLOBAL LEADERBOARD", show_leaderboard.bind(show_auth.bind(register))))
	if register:
		body.add_child(make_label("Pilot names and scores are public.", 12))
	resize_modal.call_deferred()

func show_auth_exit(register: bool) -> void:
	if db.busy:
		return
	open_modal("auth_exit", "EXIT GAME?")
	body.add_child(make_label("Are you sure you want to leave the mission?", 16))
	add_action("CANCEL", show_auth.bind(register))
	var exit_button := add_action("EXIT GAME", confirm_auth_exit)
	main.style_exit_button(exit_button)

func confirm_auth_exit() -> void:
	if OS.has_feature("web"):
		open_modal("exit", "MISSION TERMINATED")
		body.add_child(make_label("Thank you for playing Retro Strike! You may close this browser tab.", 16))
		add_action("RETURN TO LOGIN", func():
			main.menu_overlay.show()
			show_auth(false))
	else:
		get_tree().quit()

func submit_auth(register: bool) -> void:
	if db.busy:
		return
	var email := auth_email.text.strip_edges()
	if email.is_empty() or not email.contains("@") or auth_password.text.is_empty():
		set_notice("Enter a valid email and password.", true)
		return
	if register:
		if auth_name.text.strip_edges().is_empty():
			set_notice("Enter your pilot name.", true)
			return
		if auth_password.text.length() < 8:
			set_notice("Use at least 8 password characters.", true)
			return
		if auth_password.text != auth_confirm.text:
			set_notice("Passwords do not match.", true)
			return
	for b in auth_buttons:
		b.disabled = true
	set_notice("CONNECTING...")
	var r: Dictionary
	if register:
		r = await db.register_account(auth_name.text, email, auth_password.text)
	else:
		r = await db.login(email, auth_password.text)
	if mode != "auth":
		return
	for b in auth_buttons:
		b.disabled = false
	if db.has_identity():
		sync_identity()
	elif r.get("verify", false):
		set_notice("Email confirmation is still enabled on the server. Contact the administrator.", true)
	elif not r.get("ok", false):
		set_notice(friendly_auth_error(str(r.get("message", "Authentication failed."))), true)
	else:
		set_notice("Account created. Please log in.")

func show_settings() -> void:
	if not db.has_identity():
		return
	open_modal("settings","SETTINGS")
	add_action("SOUND: ON" if main.sound_enabled else "SOUND: OFF",func():
		main._toggle_sound()
		show_settings())
	add_action("AUDIO MANAGER",func():
		modal.hide()
		mode = "audio"
		audio_manager.open_settings())
	add_action("SOUND LIBRARY",func():
		modal.hide()
		mode = "audio"
		library.open_library())
	add_action("BACK",close_modal)

func show_account() -> void:
	if not db.has_identity():
		show_auth(false)
		return
	open_modal("account","PILOT ACCOUNT")
	body.add_child(make_label(db.player_name + "\n" + db.pilot_id()))
	if not db.guest:
		body.add_child(make_label(db.email,15))
		add_action("GLOBAL LEADERBOARD",show_leaderboard.bind(show_account))
		add_action("GAME HISTORY",show_history.bind(show_account))
		add_action("RETRY PENDING RESULTS",db.flush_pending)
	add_action("LEAVE GUEST MODE" if db.guest else "LOG OUT",logout_account)
	add_action("BACK",close_modal)

func logout_account() -> void:
	if db.busy:
		set_notice("A request is running. Please retry.", true)
		return
	main.save_settings()
	var r: Dictionary = await db.logout()
	if not r.get("ok",false) and mode == "auth":
		set_notice("Local session cleared; server logout not confirmed.", true)

# Leaderboard and history use the same structured table layout.
func show_leaderboard(back: Callable = Callable()) -> void:
	await show_records(true, back)

func show_history(back: Callable = Callable()) -> void:
	await show_records(false, back)

func record_cell(value: String, width: float, expand: bool, color: Color, right: bool = false) -> Label:
	var label := make_label(value, 15)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size.x = width
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if expand else Control.SIZE_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_color_override("font_color", color)
	return label

func record_row(parent: VBoxContainer, values: Array, widths: Array, expand_index: int, color: Color, header: bool = false, rank: int = 0) -> void:
	var panel := PanelContainer.new()
	var bg := Color("#172D45") if header else Color("#101F33")
	if rank == 1:
		bg = Color("#302B1F")
	var border := Color("#B7984B") if rank == 1 else Color("#29435C")
	var row_style := style(bg, border)
	row_style.content_margin_left = 10
	row_style.content_margin_right = 10
	row_style.content_margin_top = 7
	row_style.content_margin_bottom = 7
	panel.add_theme_stylebox_override("panel", row_style)
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	for i in range(values.size()):
		var tint := color if i == 0 or header else Color("#D7F2FF")
		var cell := record_cell(str(values[i]), float(widths[i]), i == expand_index, tint, i == values.size() - 1)
		row.add_child(cell)

func show_records(ranking: bool, back: Callable = Callable()) -> void:
	if not ranking and (not db.has_identity() or db.guest):
		return
	var go_back := back if back.is_valid() else Callable(self, "close_modal")
	if not db.has_identity() and not back.is_valid():
		go_back = show_auth.bind(false)
	open_modal("records", "GLOBAL LEADERBOARD" if ranking else "RECENT GAME HISTORY")
	body.add_child(make_label("TOP 10 PILOTS | PERSONAL BEST SCORES" if ranking else "YOUR LAST 20 MISSIONS", 13))
	set_notice("LOADING...")
	var table := VBoxContainer.new()
	table.add_theme_constant_override("separation", 4)
	body.add_child(table)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)
	var refresh := make_button("REFRESH")
	refresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh.disabled = true
	actions.add_child(refresh)
	refresh.pressed.connect(show_records.bind(ranking, go_back))
	var back_button := make_button("BACK")
	back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(back_button)
	back_button.pressed.connect(go_back)
	var active_body := body
	var r: Dictionary
	if ranking and (not db.has_identity() or db.guest):
		# Requires the optional public RPC grant in Supabase.
		r = await db.request_api("/rest/v1/rpc/get_leaderboard", HTTPClient.METHOD_POST, {})
	else:
		r = await db.get_records(ranking)
	if not is_instance_valid(active_body) or body != active_body or mode != "records":
		return
	refresh.disabled = false
	if not r.get("ok", false):
		set_notice("Unable to load records. " + str(r.get("message", "Please retry.")), true)
		return
	var rows = r.get("data", [])
	if not rows is Array or rows.is_empty():
		set_notice("No scores yet. Complete a registered mission to join the rankings." if ranking else "No missions recorded yet.")
		return
	set_notice("")
	if ranking:
		record_row(table, ["RANK", "PILOT", "SCORE"], [52, 70, 72], 1, Color("#8CA7C4"), true)
		for entry in rows:
			var rank := int(entry.get("ranking", 0))
			var tint := Color("#FFD66A") if rank == 1 else Color("#C5D6EB") if rank == 2 else Color("#CD9464") if rank == 3 else Color("#8CA7C4")
			record_row(table, [str(rank).pad_zeros(2), str(entry.get("player_name", "Pilot")), str(int(entry.get("best_score", 0))).pad_zeros(4)], [52, 70, 72], 1, tint, false, rank)
	else:
		record_row(table, ["DATE", "LEVEL", "TIME", "SCORE"], [92, 48, 48, 58], 0, Color("#8CA7C4"), true)
		for entry in rows:
			var seconds := int(entry.get("duration", 0))
			record_row(table, [str(entry.get("created_at", "")).left(10), str(entry.get("difficulty_level", 1)), "%02d:%02d" % [int(seconds / 60.0), seconds % 60], str(entry.get("total_score", 0))], [92, 48, 48, 58], 0, Color("#8CA7C4"))
	resize_modal.call_deferred()
