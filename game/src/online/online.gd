extends Node
## The online side of the game, one autoload (D-075): crash reports and
## accounts (sign-up, sign-in, staying signed in, sign-out, deletion).
## Nothing here ever touches the simulation: the climb is the same with or
## without a network, and a server that cannot be reached is never an error
## the player has to deal with.
##
## Off in headless runs (tests, tools) and with `-- --offline`. Tests turn it
## on with a MockHttp transport through `start()`.

signal crash_report_sent
## Signed in, signed out, or the profile arrived.
signal account_changed
## This player's own flag is known now (made, found on the server, or none).
signal flag_changed

const ACCOUNT := "user://account.json"
const REFRESH_EARLY_S := 120.0  # refresh the access token this long before it runs out
const FLAG_CACHE := "user://flags.json"
const FLAG_CACHE_MAX := 5000     # designs kept on disk (flags never change, so they never go stale)
const FLAG_RETRY_S := 300.0      # a player with no flag yet is asked about again after this
const ADMIN_RENEW_S := 60.0      # Admin Mode's mark on the server is renewed this often (it lasts 3 minutes)
const RIM_FLAGS := 44            # flags shown round the Rim in the ending

var http: Node                  # NetHttp, or a MockHttp in tests
var enabled := false
var marker := CrashReport.MARKER
var pending_path := CrashReport.PENDING
var logs_dir := CrashReport.LOGS
var account_path := ACCOUNT
var _sending_crash := false

# The session. Only the refresh token and the profile are kept on disk.
var access_token := ""
var refresh_token := ""
var expires_at := 0.0           # unix seconds
var user_id := ""
var username := ""
var admin := false              # mc_profiles.is_admin, as the server said
var reached := false            # the server gave this game a session this run (see ready_to_play)
var _refreshing := false
var names := {}                 # user id -> username, for the names over other miners

# Flags (D-090). Every design is fetched once, then kept here and on disk.
var flag_cache_path := FLAG_CACHE
var my_flag: Dictionary = {}    # this player's design, once known
var flag_state := "unknown"     # "unknown" (not asked yet or no answer), "none", "have"
var flags := {}                 # user id -> design
var _flag_asked := {}           # user id -> when it was last asked for (no flag yet, or asking)
var rim_flags: Array = []       # designs of the highest climbers, for the ending

# Admin Mode on the server (D-092).
var admin_mode := false         # this game asked the server to mark it as in Admin Mode
var _admin_renew := 0.0


func _ready() -> void:
	var off := DisplayServer.get_name() == "headless"
	for arg in OS.get_cmdline_user_args():
		if arg == "--offline" or arg.begins_with("--shot"):
			off = true
	if off:
		return
	var transport := NetHttp.new()
	add_child(transport)
	start(transport)


## Turns the online side on with this transport (the real one, or a mock).
func start(transport: Node) -> void:
	http = transport
	enabled = true
	_check_last_session()
	_load_account()
	_load_flag_cache()
	if refresh_token != "":
		refresh()


func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Where the player is, kept for the next crash report ("title", "opening",
## "game: Ashfall 312 m"...).
func note_scene(scene: String) -> void:
	if enabled:
		CrashReport.note_scene(scene, marker)
		print("[mc] ", scene)


func _exit_tree() -> void:
	if enabled:
		CrashReport.end(marker)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and enabled:
		CrashReport.end(marker)


# ------------------------------------------------------------------ crash reports

func _check_last_session() -> void:
	var last := CrashReport.begin(version(), marker)
	if bool(last["crashed"]):
		var path := CrashReport.previous_log(logs_dir)
		var text := FileAccess.get_file_as_string(path) if path != "" else ""
		var v := str(last["version"])
		CrashReport.store_pending(CrashReport.build(v if v != "" else version(), str(last["scene"]), text), pending_path)
	send_pending_crash()


## Sends the stored report, if there is one; it stays on disk until the server
## has taken it, so a crash on a machine without network is sent next time.
func send_pending_crash() -> void:
	var report := CrashReport.pending(pending_path)
	if report.is_empty() or _sending_crash or http == null:
		return
	_sending_crash = true
	http.send(HTTPClient.METHOD_POST, Supa.rest("mc_crash_reports"),
		Supa.headers("", PackedStringArray(["Prefer: return=minimal"])), JSON.stringify(report),
		func(code: int, _data: Variant) -> void:
			_sending_crash = false
			# 2xx: stored. 400 or 413: the server will never take this one (malformed, too big): drop it.
			if (code >= 200 and code < 300) or code == 400 or code == 413:
				CrashReport.clear_pending(pending_path)
			if code >= 200 and code < 300:
				crash_report_sent.emit())


# ------------------------------------------------------------------ accounts

## Released builds need an account and the server to play (Ruben, 19 Dec
## 2026). Development runs and tests play without, unless asked to check it.
func required() -> bool:
	return not OS.is_debug_build() or "--require-online" in OS.get_cmdline_user_args()


## Signed in and the server answered this run: the climb may start.
func ready_to_play() -> bool:
	return signed_in() and reached


func signed_in() -> bool:
	return user_id != "" and refresh_token != ""


func is_admin() -> bool:
	return signed_in() and admin


## `done(ok: bool, error: String)`; error is a translation key ("" on success).
func sign_up(name: String, password: String, done: Callable) -> void:
	var problem := AccountRules.name_problem(name)
	if problem != "":
		done.call(false, "ACCOUNT_ERR_NAME_" + problem.to_upper())
		return
	if AccountRules.password_problem(password) != "":
		done.call(false, "ACCOUNT_ERR_PASSWORD")
		return
	if not enabled:
		done.call(false, "ACCOUNT_ERR_OFFLINE")
		return
	# The server's own check first, for a friendly "taken" before any account is made.
	http.send(HTTPClient.METHOD_POST, Supa.rest("rpc/mc_name_problem"), Supa.headers(),
		JSON.stringify({"p_name": name}), func(code: int, data: Variant) -> void:
			if code == 0:
				done.call(false, "ACCOUNT_ERR_OFFLINE")
				return
			if code == 200 and data is String and data != "":
				done.call(false, "ACCOUNT_ERR_NAME_" + str(data).to_upper())
				return
			http.send(HTTPClient.METHOD_POST, Supa.auth("signup"), Supa.headers(),
				JSON.stringify({"email": AccountRules.email_for(name), "password": password, "data": {"username": name}}),
				func(c: int, d: Variant) -> void:
					if c == 200 and d is Dictionary and str(d.get("access_token", "")) != "":
						_take_session(d, name)
						done.call(true, "")
					elif c == 200:
						done.call(false, "ACCOUNT_ERR_SETUP")   # "Confirm email" is still on in the dashboard
					else:
						done.call(false, auth_error(c, d))))


func sign_in(name: String, password: String, done: Callable) -> void:
	if name.strip_edges() == "" or password == "":
		done.call(false, "ACCOUNT_ERR_LOGIN")
		return
	if not enabled:
		done.call(false, "ACCOUNT_ERR_OFFLINE")
		return
	http.send(HTTPClient.METHOD_POST, Supa.auth("token?grant_type=password"), Supa.headers(),
		JSON.stringify({"email": AccountRules.email_for(name.strip_edges()), "password": password}),
		func(c: int, d: Variant) -> void:
			if c == 200 and d is Dictionary and str(d.get("access_token", "")) != "":
				_take_session(d, "")
				done.call(true, "")
			else:
				done.call(false, auth_error(c, d)))


## Swaps the refresh token for a fresh session. A refused token signs out; no
## network keeps the remembered account until the next try.
func refresh() -> void:
	if refresh_token == "" or _refreshing or not enabled:
		return
	_refreshing = true
	http.send(HTTPClient.METHOD_POST, Supa.auth("token?grant_type=refresh_token"), Supa.headers(),
		JSON.stringify({"refresh_token": refresh_token}), func(c: int, d: Variant) -> void:
			_refreshing = false
			if c == 200 and d is Dictionary and str(d.get("access_token", "")) != "":
				_take_session(d, "")
			elif c >= 400 and c < 500:
				_forget()
			else:
				expires_at = _now() + 30.0)   # server out of reach: try again in a while


func sign_out() -> void:
	if access_token != "" and enabled:
		http.send(HTTPClient.METHOD_POST, Supa.auth("logout"), Supa.headers(access_token), "{}", func(_c: int, _d: Variant) -> void: pass)
	_forget()


## Deletes the account on the server (and everything of the player's), then
## forgets it here. `done(ok, error)`.
func delete_account(done: Callable) -> void:
	if not signed_in() or access_token == "":
		done.call(false, "ACCOUNT_ERR_OFFLINE")
		return
	http.send(HTTPClient.METHOD_POST, Supa.rest("rpc/mc_delete_account"), Supa.headers(access_token), "{}",
		func(c: int, _d: Variant) -> void:
			if c >= 200 and c < 300:
				_forget()
				done.call(true, "")
			else:
				done.call(false, "ACCOUNT_ERR_OFFLINE" if c == 0 else "ACCOUNT_ERR_SERVER"))


## Forgot password (D-093): asks the server for a one-time code, which only
## the admin sees and hands on. `done(ok, error)`; ok even for an unknown name.
func request_reset(name: String, done: Callable) -> void:
	if not enabled:
		done.call(false, "ACCOUNT_ERR_OFFLINE")
		return
	if name.strip_edges() == "":
		done.call(false, "ACCOUNT_ERR_NAME_LENGTH")
		return
	http.send(HTTPClient.METHOD_POST, Supa.rest("rpc/mc_request_reset"), Supa.headers(),
		JSON.stringify({"p_name": name.strip_edges()}), func(c: int, _d: Variant) -> void:
			if c >= 200 and c < 300:
				done.call(true, "")
			else:
				done.call(false, "ACCOUNT_ERR_OFFLINE" if c == 0 else ("ACCOUNT_ERR_BUSY" if c == 429 else "ACCOUNT_ERR_SERVER")))


## Spends the code on a new password, then signs in with it. `done(ok, error)`.
func reset_password(name: String, code: String, password: String, done: Callable) -> void:
	if AccountRules.password_problem(password) != "":
		done.call(false, "ACCOUNT_ERR_PASSWORD")
		return
	if not enabled:
		done.call(false, "ACCOUNT_ERR_OFFLINE")
		return
	http.send(HTTPClient.METHOD_POST, Supa.rest("rpc/mc_reset_password"), Supa.headers(),
		JSON.stringify({"p_name": name.strip_edges(), "p_code": code.strip_edges(), "p_password": password}),
		func(c: int, d: Variant) -> void:
			if c == 200 and str(d) == "ok":
				sign_in(name, password, done)
			elif c == 200 and str(d) == "password":
				done.call(false, "ACCOUNT_ERR_PASSWORD")
			elif c == 200:
				done.call(false, "ACCOUNT_ERR_CODE")
			else:
				done.call(false, "ACCOUNT_ERR_OFFLINE" if c == 0 else "ACCOUNT_ERR_SERVER"))


## The admin's list of open reset codes: `done(rows: Array)`, each
## {"username", "code", "asked_at"}; empty if not admin or out of reach.
func reset_codes(done: Callable) -> void:
	if not is_admin() or not enabled:
		done.call([])
		return
	http.send(HTTPClient.METHOD_POST, Supa.rest("rpc/mc_reset_codes"), Supa.headers(access_token), "{}",
		func(c: int, d: Variant) -> void:
			done.call(d if c == 200 and d is Array else []))


## The translation key for a failed Auth answer.
static func auth_error(code: int, data: Variant) -> String:
	if code == 0:
		return "ACCOUNT_ERR_OFFLINE"
	var err := ""
	var msg := ""
	if data is Dictionary:
		err = str(data.get("error_code", data.get("code", data.get("error", ""))))
		msg = str(data.get("msg", data.get("message", data.get("error_description", "")))).to_lower()
	if err == "user_already_exists" or err == "email_exists" or msg.contains("already registered"):
		return "ACCOUNT_ERR_NAME_TAKEN"
	if err == "invalid_credentials" or err == "invalid_grant" or msg.contains("invalid login"):
		return "ACCOUNT_ERR_LOGIN"
	if err == "weak_password" or msg.contains("password"):
		return "ACCOUNT_ERR_PASSWORD"
	if err == "email_not_confirmed" or err == "signup_disabled" or err == "email_provider_disabled" or err == "email_address_invalid":
		return "ACCOUNT_ERR_SETUP"
	if code == 429 or err == "over_request_rate_limit" or err == "over_email_send_rate_limit":
		return "ACCOUNT_ERR_BUSY"
	return "ACCOUNT_ERR_SERVER"


func _take_session(d: Dictionary, name: String) -> void:
	reached = true
	access_token = str(d.get("access_token", ""))
	refresh_token = str(d.get("refresh_token", refresh_token))
	expires_at = _now() + float(d.get("expires_in", 3600))
	var user: Variant = d.get("user")
	if user is Dictionary:
		user_id = str(user.get("id", user_id))
		var meta: Variant = user.get("user_metadata")
		if name == "" and meta is Dictionary:
			name = str(meta.get("username", ""))
	if name != "":
		username = name
	_save_account()
	account_changed.emit()
	_fetch_profile()


## The profile is the server's word on the name and on admin.
func _fetch_profile() -> void:
	if user_id == "":
		return
	http.send(HTTPClient.METHOD_GET, Supa.rest("mc_profiles?select=username,is_admin&id=eq." + user_id.uri_encode()),
		Supa.headers(access_token), "", func(c: int, d: Variant) -> void:
			if c == 200 and d is Array and not d.is_empty() and d[0] is Dictionary:
				username = str(d[0].get("username", username))
				admin = bool(d[0].get("is_admin", false))
				_save_account()
				account_changed.emit()
			fetch_my_flag())


## Asks the server for the names of these players (public in mc_profiles).
func fetch_names(ids: Array, done := Callable()) -> void:
	if ids.is_empty() or http == null:
		if done.is_valid():
			done.call()
		return
	var clean: PackedStringArray = []
	for id in ids:
		var s := str(id)
		if s.length() == 36 and s.replace("-", "").is_valid_hex_number():
			clean.append(s)
	if clean.is_empty():
		if done.is_valid():
			done.call()
		return
	http.send(HTTPClient.METHOD_GET, Supa.rest("mc_profiles?select=id,username&id=in.(" + ",".join(clean) + ")"),
		Supa.headers(access_token), "", func(c: int, d: Variant) -> void:
			if c == 200 and d is Array:
				for row: Variant in d:
					if row is Dictionary:
						names[str(row.get("id", ""))] = str(row.get("username", ""))
			if done.is_valid():
				done.call())


## The 60-second heartbeat: this player's last position (one row, upserted).
func save_position(x: float, y: float, level: int) -> void:
	if not signed_in() or access_token == "" or http == null:
		return
	if not SaveGate.allows("position"):
		return
	http.send(HTTPClient.METHOD_POST, Supa.rest("mc_positions?on_conflict=user_id"),
		Supa.headers(access_token, PackedStringArray(["Prefer: resolution=merge-duplicates,return=minimal"])),
		JSON.stringify({"user_id": user_id, "x": snappedf(x, 0.01), "y": snappedf(y, 0.01), "level": level}),
		func(_c: int, _d: Variant) -> void: pass)


## The last positions of players in this level within `reach` metres of `y`,
## newest first. `done(rows: Array)`, empty when the server cannot be reached.
func positions_near(level: int, y: float, reach: float, done: Callable) -> void:
	if not signed_in() or access_token == "" or http == null:
		done.call([])
		return
	var q := "mc_positions?select=user_id,x,y,updated_at&level=eq.%d&y=gte.%d&y=lte.%d&order=updated_at.desc&limit=60" % [
		level, int(floor(y - reach)), int(ceil(y + reach))]
	http.send(HTTPClient.METHOD_GET, Supa.rest(q), Supa.headers(access_token), "", func(c: int, d: Variant) -> void:
		done.call(d if c == 200 and d is Array else []))


# ------------------------------------------------------------------ flags (D-090)

## Does this player still have to make a flag before the first Start? Only
## when the server said so: no network never locks anyone out of the climb.
func needs_flag() -> bool:
	return signed_in() and flag_state == "none"


## Asks the server for this player's own flag. `done()` when answered.
func fetch_my_flag(done := Callable()) -> void:
	if not signed_in() or http == null:
		if done.is_valid():
			done.call()
		return
	var me := user_id
	http.send(HTTPClient.METHOD_GET, Supa.rest("mc_flags?select=design&user_id=eq." + me.uri_encode()),
		Supa.headers(access_token), "", func(c: int, d: Variant) -> void:
			if me != user_id:
				return
			if c == 200 and d is Array:
				if not d.is_empty() and d[0] is Dictionary and d[0].get("design") is Dictionary:
					my_flag = FlagDesign.clean(d[0]["design"])
					flag_state = "have"
					_remember_flag(user_id, my_flag)
				else:
					my_flag = {}
					flag_state = "none"
				flag_changed.emit()
			if done.is_valid():
				done.call())


## The server's word on a design before the hold-to-confirm: `done(problem)`,
## "" when it can be made now, else a problem ("similar", "have", "contrast",
## "rude"...) or "offline".
func check_flag(design: Dictionary, done: Callable) -> void:
	var local := FlagDesign.problem(design)
	if local != "":
		done.call(local)
		return
	if not signed_in() or http == null:
		done.call("offline")
		return
	http.send(HTTPClient.METHOD_POST, Supa.rest("rpc/mc_flag_check"), Supa.headers(access_token),
		JSON.stringify({"p_design": FlagDesign.clean(design)}), func(c: int, d: Variant) -> void:
			if c == 200:
				done.call(str(d) if d is String else "")
			elif c == 0:
				done.call("offline")
			else:
				done.call("server"))


## Makes this player's flag, for good. `done(ok, problem)`: problem as in
## check_flag, or "admin" while Admin Mode is on (the SaveGate is shut).
func create_flag(design: Dictionary, done: Callable) -> void:
	var clean := FlagDesign.clean(design)
	var local := FlagDesign.problem(clean)
	if local != "":
		done.call(false, local)
		return
	if not signed_in() or http == null or access_token == "":
		done.call(false, "offline")
		return
	if not SaveGate.allows("flag"):
		done.call(false, "admin")
		return
	http.send(HTTPClient.METHOD_POST, Supa.rest("mc_flags"),
		Supa.headers(access_token, PackedStringArray(["Prefer: return=minimal"])),
		JSON.stringify({"user_id": user_id, "design": clean}), func(c: int, d: Variant) -> void:
			if c >= 200 and c < 300:
				my_flag = clean
				flag_state = "have"
				_remember_flag(user_id, clean)
				flag_changed.emit()
				done.call(true, "")
			else:
				var problem := flag_error(c, d)
				if problem == "have":
					fetch_my_flag()
				done.call(false, problem))


## What a refused flag means, from the server's answer.
static func flag_error(code: int, data: Variant) -> String:
	if code == 0:
		return "offline"
	var msg := ""
	var details := ""
	if data is Dictionary:
		msg = str(data.get("message", ""))
		details = str(data.get("details", "")) + " " + msg
	if msg.begins_with("mc_flag_"):
		return msg.trim_prefix("mc_flag_")
	if msg == "mc_admin_mode":
		return "admin"
	if details.contains("mc_flags_pkey"):
		return "have"
	if details.contains("design_hash") or details.contains("similar_key"):
		return "similar"
	if code == 401 or code == 403:
		return "offline"
	return "server"


## The designs of these players, from the cache or fetched once (the ones not
## known yet, in one request). `done()` when the cache holds what there is.
func fetch_flags(ids: Array, done := Callable()) -> void:
	var now := _now()
	var missing: PackedStringArray = []
	for id in ids:
		var s := str(id)
		if flags.has(s) or not _valid_id(s) or missing.has(s):
			continue
		if _flag_asked.has(s) and now - float(_flag_asked[s]) < FLAG_RETRY_S:
			continue
		missing.append(s)
	if missing.is_empty() or http == null or not signed_in():
		if done.is_valid():
			done.call()
		return
	for s in missing:
		_flag_asked[s] = now
	http.send(HTTPClient.METHOD_GET, Supa.rest("mc_flags?select=user_id,design&user_id=in.(" + ",".join(missing) + ")"),
		Supa.headers(access_token), "", func(c: int, d: Variant) -> void:
			var added := false
			if c == 200 and d is Array:
				for row: Variant in d:
					if row is Dictionary and row.get("design") is Dictionary:
						var design := FlagDesign.clean(row["design"])
						if FlagDesign.problem(design) == "":
							flags[str(row.get("user_id", ""))] = design
							_flag_asked.erase(str(row.get("user_id", "")))
							added = true
			elif c == 0:
				for s in missing:
					_flag_asked.erase(s)   # no network: ask again next time
			if added:
				_save_flag_cache()
			if done.is_valid():
				done.call())


func flag_of(id: String) -> Dictionary:
	return flags.get(id, {})


## The ending's flags round the Rim: the highest climbers' flags (the last
## positions highest up in the last level), fetched once near the top.
func prefetch_rim(last_level: int) -> void:
	if not signed_in() or http == null:
		return
	http.send(HTTPClient.METHOD_GET, Supa.rest("mc_positions?select=user_id&level=eq.%d&order=y.desc&limit=%d" % [last_level, RIM_FLAGS]),
		Supa.headers(access_token), "", func(c: int, d: Variant) -> void:
			if c != 200 or not d is Array:
				return
			var ids: Array = []
			for row: Variant in d:
				if row is Dictionary and str(row.get("user_id", "")) != user_id:
					ids.append(str(row.get("user_id", "")))
			fetch_flags(ids, func() -> void:
				rim_flags.clear()
				for id: String in ids:
					if flags.has(id):
						rim_flags.append(flags[id])))


func _valid_id(s: String) -> bool:
	return s.length() == 36 and s.replace("-", "").is_valid_hex_number()


func _remember_flag(id: String, design: Dictionary) -> void:
	if id != "" and flags.get(id) != design:
		flags[id] = design
		_save_flag_cache()


func _load_flag_cache() -> void:
	if not FileAccess.file_exists(flag_cache_path):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(flag_cache_path))
	if d is Dictionary:
		for id: String in d:
			if d[id] is Dictionary:
				var design := FlagDesign.clean(d[id])
				if FlagDesign.problem(design) == "":
					flags[id] = design


func _save_flag_cache() -> void:
	var keep := {}
	for id: String in flags:
		if keep.size() >= FLAG_CACHE_MAX:
			break
		keep[id] = flags[id]
	var f := FileAccess.open(flag_cache_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(keep))
		f.close()


# ------------------------------------------------------------------ Admin Mode (D-092)

## Tells the server that this admin's game is in Admin Mode (on) or not (off).
## While marked, the server refuses every save write of the account; the mark
## is renewed every minute and runs out by itself 3 minutes after the game
## stops renewing it. Only for an account the server calls admin.
## `done(ok)` with true when the server took it (or there was nothing to tell).
func set_admin_mode(on: bool, done := Callable()) -> void:
	admin_mode = on
	_admin_renew = ADMIN_RENEW_S
	if not is_admin() or http == null or access_token == "":
		if done.is_valid():
			done.call(not on)
		return
	http.send(HTTPClient.METHOD_POST, Supa.rest("rpc/mc_admin_mode"), Supa.headers(access_token),
		JSON.stringify({"p_on": on}), func(c: int, _d: Variant) -> void:
			if done.is_valid():
				done.call(c >= 200 and c < 300))


func _renew_admin_mode(delta: float) -> void:
	if not admin_mode or not is_admin():
		return
	_admin_renew -= delta
	if _admin_renew <= 0.0:
		set_admin_mode(true)


func _forget() -> void:
	var was := signed_in()
	access_token = ""
	refresh_token = ""
	expires_at = 0.0
	reached = false
	user_id = ""
	username = ""
	admin = false
	my_flag = {}
	flag_state = "unknown"
	admin_mode = false
	if FileAccess.file_exists(account_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(account_path))
	if was:
		account_changed.emit()


func _save_account() -> void:
	var f := FileAccess.open(account_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"refresh_token": refresh_token, "user_id": user_id,
			"username": username, "is_admin": admin}))
		f.close()


func _load_account() -> void:
	if not FileAccess.file_exists(account_path):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(account_path))
	if d is Dictionary:
		refresh_token = str(d.get("refresh_token", ""))
		user_id = str(d.get("user_id", ""))
		username = str(d.get("username", ""))
		admin = bool(d.get("is_admin", false))


func _process(delta: float) -> void:
	_renew_admin_mode(delta)
	if enabled and refresh_token != "" and not _refreshing and expires_at > 0.0 and _now() > expires_at - REFRESH_EARLY_S:
		refresh()


func _now() -> float:
	return Time.get_unix_time_from_system()
