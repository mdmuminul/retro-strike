
extends Node

signal identity_changed
signal save_status(match_id: String, message: String, success: bool)

# =====================================
# SUPABASE CONFIGURATION
# =====================================

const URL = "https://szerlmhltrwdaykwtkcb.supabase.co"

const KEY = "sb_publishable_ZMSSZwqhJI5yEFnjpqcX6A_kqKDHJaH"

const LOCAL_PATH = "user://retro_m6.cfg"


# =====================================
# PLAYER INFORMATION
# =====================================

var user_id: String = ""
var player_name: String = ""
var email: String = ""

var guest: bool = false


# =====================================
# AUTHENTICATION TOKENS
# =====================================

var access_token: String = ""
var refresh_token: String = ""
var expires_at: int = 0

var busy: bool = false


# =====================================
# GAME SESSION MANAGEMENT
# =====================================

var pending: Dictionary = {}
var last_status: Dictionary = {}

var local := ConfigFile.new()


# =====================================
# INITIALIZATION
# =====================================

func _ready() -> void:

	process_mode = Node.PROCESS_MODE_ALWAYS

	local.load(LOCAL_PATH)

	print("Supabase Manager initialized")

	print("Supabase URL: ", URL)


# =====================================
# PLAYER IDENTITY
# =====================================

func has_identity() -> bool:

	return not user_id.is_empty()


func pilot_id() -> String:

	if guest:

		return user_id

	if user_id.is_empty():

		return "UNKNOWN"

	return user_id.left(8).to_upper()


# =====================================
# GENERATE UNIQUE SESSION ID
# =====================================

func uuid() -> String:

	var bytes := Crypto.new().generate_random_bytes(16)

	bytes[6] = (bytes[6] & 15) | 64

	bytes[8] = (bytes[8] & 63) | 128

	var h := bytes.hex_encode()

	return "%s-%s-%s-%s-%s" % [
		h.substr(0, 8),
		h.substr(8, 4),
		h.substr(12, 4),
		h.substr(16, 4),
		h.substr(20, 12)
	]


# =====================================
# PERSONAL BEST SCORE
# =====================================

func best() -> int:

	if not has_identity():

		return 0

	return int(
		local.get_value(
			"best",
			"guest" if guest else user_id,
			0
		)
	)


func record_best(value: int) -> void:

	if not has_identity():

		return

	local.set_value(
		"best",
		"guest" if guest else user_id,
		maxi(best(), value)
	)

	var error := local.save(LOCAL_PATH)

	if error != OK:

		push_warning(
			"Could not save local personal best."
		)


# =====================================
# ERROR RESPONSE
# =====================================

func failure(message: String) -> Dictionary:

	return {
		"ok": false,
		"message": message
	}


# =====================================
# SUPABASE HTTP REQUEST
# =====================================

func request_api(
	path: String,
	method: int,
	payload: Dictionary = {},
	token: String = "",
	prefer: String = ""
) -> Dictionary:

	var req := HTTPRequest.new()

	req.process_mode = Node.PROCESS_MODE_ALWAYS

	req.timeout = 20.0

	add_child(req)

	var headers := PackedStringArray([
		"apikey: " + KEY,
		"Content-Type: application/json"
	])

	if not token.is_empty():

		headers.append(
			"Authorization: Bearer " + token
		)

	if not prefer.is_empty():

		headers.append(
			"Prefer: " + prefer
		)

	var body: String = ""

	if method != HTTPClient.METHOD_GET:

		body = JSON.stringify(payload)

	var error := req.request(
		URL.trim_suffix("/") + path,
		headers,
		method,
		body
	)

	if error != OK:

		req.queue_free()

		return failure(
			"Could not start HTTP request."
		)

	var response: Array = await req.request_completed

	req.queue_free()

	var request_result: int = int(response[0])

	var code: int = int(response[1])

	var response_body: PackedByteArray = response[3]

	if request_result != HTTPRequest.RESULT_SUCCESS:

		return failure(
			"Network connection failed. Please retry."
		)

	var response_text := (
		response_body.get_string_from_utf8()
	)

	var data: Variant = null

	if not response_text.is_empty():

		data = JSON.parse_string(response_text)

	if code >= 200 and code < 300:

		return {
			"ok": true,
			"data": data,
			"code": code
		}

	var message := "Request failed (%d)." % code

	if data is Dictionary:

		message = str(
			data.get(
				"msg",
				data.get(
					"message",
					data.get(
						"error_description",
						message
					)
				)
			)
		)

	return {
		"ok": false,
		"message": message,
		"code": code
	}


# =====================================
# APPLY AUTHENTICATION SESSION
# =====================================

func apply_session(data: Dictionary) -> bool:

	var user: Dictionary = data.get(
		"user",
		{}
	)

	var new_id := str(
		user.get("id", "")
	)

	var token := str(
		data.get("access_token", "")
	)

	if new_id.is_empty() or token.is_empty():

		return false

	user_id = new_id

	access_token = token

	refresh_token = str(
		data.get("refresh_token", "")
	)

	expires_at = int(
		Time.get_unix_time_from_system()
	) + int(
		data.get("expires_in", 3600)
	)

	var metadata: Dictionary = user.get(
		"user_metadata",
		{}
	)

	player_name = str(
		metadata.get(
			"player_name",
			"Pilot"
		)
	).left(50)

	if player_name.strip_edges().is_empty():

		player_name = "Pilot"

	email = str(
		user.get("email", "")
	)

	guest = false

	return true


# =====================================
# PLAYER LOGIN
# =====================================

func login(
	address: String,
	password: String
) -> Dictionary:

	if busy or has_identity():

		return failure(
			"Another request or session is active."
		)

	address = address.strip_edges()

	if address.is_empty() or password.is_empty():

		return failure(
			"Enter your email and password."
		)

	busy = true

	var result := await request_api(

		"/auth/v1/token?grant_type=password",

		HTTPClient.METHOD_POST,

		{
			"email": address,
			"password": password
		}
	)

	if result.get("ok", false):

		if not (
			result.get("data") is Dictionary
		):

			result = failure(
				"Invalid authentication response."
			)

		elif not apply_session(result.data):

			result = failure(
				"Could not establish player session."
			)

	busy = false

	if result.get("ok", false):

		print("Player logged in successfully")

		identity_changed.emit()

		flush_pending.call_deferred()

	return result


# =====================================
# PLAYER REGISTRATION
# =====================================

func register_account(
	new_name: String,
	address: String,
	password: String
) -> Dictionary:

	if busy or has_identity():

		return failure(
			"Another request or session is active."
		)

	new_name = new_name.strip_edges()

	address = address.strip_edges()

	if new_name.is_empty():

		return failure(
			"Please enter your player name."
		)

	if new_name.length() > 50:

		return failure(
			"Player name is too long."
		)

	if not address.contains("@"):

		return failure(
			"Please enter a valid email address."
		)

	if password.length() < 8:

		return failure(
			"Password must contain at least 8 characters."
		)

	busy = true

	var result := await request_api(

		"/auth/v1/signup",

		HTTPClient.METHOD_POST,

		{
			"email": address,

			"password": password,

			"data": {

				"player_name": new_name

			}
		}
	)

	var signed_in := false

	if result.get("ok", false):

		if result.get("data") is Dictionary:

			if apply_session(result.data):

				signed_in = true

			else:

				result["verify"] = true

				result["message"] = (
					"Check your email to confirm your account."
				)

		else:

			result = failure(
				"Invalid registration response."
			)

	busy = false

	if signed_in:

		print("Player registered successfully")

		identity_changed.emit()

	return result


# =====================================
# PLAY AS GUEST
# =====================================

func play_guest() -> void:

	if busy or has_identity():

		return

	guest = true

	user_id = (
		"GUEST-"
		+ uuid().left(6).to_upper()
	)

	player_name = "Guest Pilot"

	email = ""

	access_token = ""

	refresh_token = ""

	expires_at = 0

	print("Guest session started: ", user_id)

	identity_changed.emit()


# =====================================
# REFRESH AUTHENTICATION TOKEN
# =====================================

func ensure_token() -> bool:

	if guest:

		return false

	if not has_identity():

		return false

	if access_token.is_empty():

		return false

	var current_time := int(
		Time.get_unix_time_from_system()
	)

	if current_time < expires_at - 60:

		return true

	if refresh_token.is_empty():

		return false

	var original_user := user_id

	var result := await request_api(

		"/auth/v1/token?grant_type=refresh_token",

		HTTPClient.METHOD_POST,

		{
			"refresh_token": refresh_token
		}
	)

	if not result.get("ok", false):

		return false

	if not (
		result.get("data") is Dictionary
	):

		return false

	var user: Dictionary = result.data.get(
		"user",
		{}
	)

	if str(
		user.get("id", "")
	) != original_user:

		return false

	return apply_session(
		result.data
	)


# =====================================
# LOGOUT
# =====================================

func logout() -> Dictionary:

	if busy:

		return failure(
			"Please wait for the current request."
		)

	busy = true

	var result: Dictionary = {
		"ok": true
	}

	if not guest and has_identity():

		if await ensure_token():

			result = await request_api(

				"/auth/v1/logout?scope=local",

				HTTPClient.METHOD_POST,

				{},

				access_token
			)

		else:

			result = failure(
				"Server logout not confirmed. Local session cleared."
			)

	user_id = ""

	player_name = ""

	email = ""

	access_token = ""

	refresh_token = ""

	expires_at = 0

	guest = false

	busy = false

	print("Player logged out")

	identity_changed.emit()

	return result


# =====================================
# QUEUE COMPLETED GAME RESULT
# =====================================

func queue_result(
	match_id: String,
	level: int,
	seconds: int,
	score: int
) -> void:

	if not has_identity():

		return

	record_best(score)

	# Guest scores are stored locally only.

	if guest:

		last_status[match_id] = (
			"GUEST - PERSONAL BEST SAVED LOCALLY"
		)

		save_status.emit(
			match_id,
			last_status[match_id],
			true
		)

		return

	# Prevent duplicate game submissions.

	if pending.has(match_id):

		return

	if last_status.has(match_id):

		return

	pending[match_id] = {

		"id": match_id,

		"user_id": user_id,

		"difficulty_level": level,

		"duration": seconds,

		"total_score": score

	}

	last_status[match_id] = (
		"SAVING RESULTS..."
	)

	flush_pending()


# =====================================
# SUBMIT GAME RESULTS TO SUPABASE
# =====================================

func flush_pending() -> void:

	if busy or guest or not has_identity():

		return

	busy = true

	var attempted: Dictionary = {}

	while true:

		var next_id: String = ""

		for key in pending.keys():

			var entry: Dictionary = pending[key]

			if (
				entry.user_id == user_id
				and not attempted.has(key)
			):

				next_id = str(key)

				break

		if next_id.is_empty():

			break

		attempted[next_id] = true

		var payload: Dictionary = pending[next_id]

		if not await ensure_token():

			last_status[next_id] = (
				"SAVE FAILED - LOG IN AGAIN"
			)

			save_status.emit(
				next_id,
				last_status[next_id],
				false
			)

			break

		var result := await request_api(

			"/rest/v1/game_sessions?on_conflict=id",

			HTTPClient.METHOD_POST,

			payload,

			access_token,

			"resolution=ignore-duplicates,return=minimal"
		)

		if result.get("ok", false):

			pending.erase(next_id)

			last_status[next_id] = (
				"RESULTS SAVED TO CLOUD"
			)

			print("Game result saved successfully")

		else:

			last_status[next_id] = (
				"SAVE FAILED - RETRY"
			)

			print(
				"Result submission failed: ",
				result.get("message", "")
			)

		save_status.emit(
			next_id,

			last_status[next_id],

			result.get("ok", false)
		)

	busy = false


# =====================================
# GLOBAL LEADERBOARD AND GAME HISTORY
# =====================================

func get_records(
	leaderboard: bool
) -> Dictionary:

	if guest or not has_identity():

		return failure(
			"Log in to view online records."
		)

	if busy:

		return failure(
			"Another request is running. Please retry."
		)

	busy = true

	var result := failure(
		"Session expired. Log in again."
	)

	if await ensure_token():

		if leaderboard:

			result = await request_api(

				"/rest/v1/rpc/get_leaderboard",

				HTTPClient.METHOD_POST,

				{},

				access_token
			)

		else:

			result = await request_api(

				"/rest/v1/game_sessions?select=difficulty_level,duration,total_score,created_at&order=created_at.desc&limit=20",

				HTTPClient.METHOD_GET,

				{},

				access_token
			)

	busy = false

	flush_pending.call_deferred()

	return result
