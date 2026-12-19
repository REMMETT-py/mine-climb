extends GutTest
## Accounts (D-075): username and password through Supabase Auth, a name the
## server checks again, a session kept between starts, sign-out and deletion.
## Every request goes to a pretend server; the real one is tested through SQL.

const DIR := "user://test_accounts"
const MockHttp := preload("res://tests/support/mock_http.gd")

var mock: MockHttp
var online: Node


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + f))
	mock = MockHttp.new()
	online = _new_online(mock)


func _new_online(transport: MockHttp) -> Node:
	var o: Node = load("res://src/online/online.gd").new()
	o.marker = DIR + "/session.json"
	o.pending_path = DIR + "/pending.json"
	o.logs_dir = DIR + "/logs"
	o.account_path = DIR + "/account.json"
	add_child_autofree(o)
	add_child_autofree(transport)
	CrashReport.end(o.marker)          # the last test's session ended cleanly: no crash report here
	o.start(transport)
	return o


func _session(name: String, id := "u-1") -> Dictionary:
	return {"access_token": "at-" + name, "refresh_token": "rt-" + name, "expires_in": 3600,
		"user": {"id": id, "user_metadata": {"username": name}}}


func _result() -> Array:
	return [null, null]


func test_name_rules_match_the_server() -> void:
	assert_eq(AccountRules.name_problem("ab"), "length")
	assert_eq(AccountRules.name_problem("a".repeat(17)), "length")
	assert_eq(AccountRules.name_problem("bad name"), "chars")
	assert_eq(AccountRules.name_problem("Admin"), "reserved")
	assert_eq(AccountRules.name_problem("Sh1tHead"), "rude", "digits read as letters")
	assert_eq(AccountRules.name_problem("c0n"), "rude", "French too")
	assert_eq(AccountRules.name_problem("Technique"), "", "a word inside a word is fine when it is only rude on its own")
	assert_eq(AccountRules.name_problem("Climber_7"), "")
	assert_eq(AccountRules.name_problem("Ruben"), "", "Ruben signs up like anyone; the server makes him admin")
	assert_eq(AccountRules.email_for("Climber_7"), "climber_7@players.mineclimb.invalid", "case-insensitive, never mailed")


func test_sign_up_checks_the_name_then_creates_the_account() -> void:
	var got := _result()
	mock.replies = [[200, null], [200, _session("Climber_7")], [200, [{"username": "Climber_7", "is_admin": false}]]]
	online.sign_up("Climber_7", "longpassword", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [true, ""])
	assert_eq(mock.calls.size(), 4, "the name, the account, the profile, then the player's flag (D-090)")
	assert_string_contains(str(mock.calls[3]["url"]), "/rest/v1/mc_flags?select=design")
	assert_eq(mock.calls[0]["url"], Supa.URL + "/rest/v1/rpc/mc_name_problem")
	assert_eq(mock.calls[0]["body"], {"p_name": "Climber_7"})
	assert_eq(mock.calls[1]["url"], Supa.URL + "/auth/v1/signup")
	assert_eq(mock.calls[1]["body"], {"email": "climber_7@players.mineclimb.invalid", "password": "longpassword", "data": {"username": "Climber_7"}})
	assert_string_starts_with(str(mock.calls[2]["url"]), Supa.URL + "/rest/v1/mc_profiles?")
	assert_eq(mock.header(mock.calls[2], "Authorization"), "Bearer at-Climber_7")
	assert_true(online.signed_in())
	assert_eq(online.username, "Climber_7")
	assert_false(online.is_admin())


func test_a_taken_or_rude_name_never_reaches_auth() -> void:
	var got := _result()
	mock.replies = [[200, "taken"]]
	online.sign_up("Climber_7", "longpassword", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [false, "ACCOUNT_ERR_NAME_TAKEN"])
	assert_eq(mock.calls.size(), 1)
	online.sign_up("fuckit", "longpassword", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [false, "ACCOUNT_ERR_NAME_RUDE"])
	online.sign_up("Climber_8", "short", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [false, "ACCOUNT_ERR_PASSWORD"])
	assert_eq(mock.calls.size(), 1, "nothing sent for names or passwords the game already refuses")


func test_sign_up_while_email_confirmation_is_on_says_so() -> void:
	var got := _result()
	mock.replies = [[200, null], [200, {"id": "u-1", "email": "x@players.mineclimb.invalid"}]]
	online.sign_up("Climber_7", "longpassword", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [false, "ACCOUNT_ERR_SETUP"])
	assert_false(online.signed_in())


func test_sign_in_and_the_admin_comes_from_the_server() -> void:
	var got := _result()
	mock.replies = [[200, _session("Ruben", "u-r")], [200, [{"username": "Ruben", "is_admin": true}]]]
	online.sign_in("ruben", "longpassword", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [true, ""])
	assert_eq(mock.calls[0]["url"], Supa.URL + "/auth/v1/token?grant_type=password")
	assert_eq((mock.calls[0]["body"] as Dictionary)["email"], "ruben@players.mineclimb.invalid")
	assert_eq(online.username, "Ruben", "the name as the server spells it")
	assert_true(online.is_admin())


func test_wrong_password_and_no_network() -> void:
	var got := _result()
	mock.replies = [[400, {"code": 400, "error_code": "invalid_credentials", "msg": "Invalid login credentials"}]]
	online.sign_in("Climber_7", "wrongpassword", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [false, "ACCOUNT_ERR_LOGIN"])
	online.sign_in("Climber_7", "wrongpassword", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [false, "ACCOUNT_ERR_OFFLINE"], "no reply queued: the server cannot be reached")
	assert_false(online.signed_in())


func test_auth_errors_read_plainly() -> void:
	var f: Callable = online.auth_error
	assert_eq(f.call(422, {"error_code": "user_already_exists", "msg": "User already registered"}), "ACCOUNT_ERR_NAME_TAKEN")
	assert_eq(f.call(422, {"error_code": "weak_password", "msg": "Password should be at least 6 characters"}), "ACCOUNT_ERR_PASSWORD")
	assert_eq(f.call(429, {"error_code": "over_request_rate_limit"}), "ACCOUNT_ERR_BUSY")
	assert_eq(f.call(400, {"error_code": "email_address_invalid"}), "ACCOUNT_ERR_SETUP")
	assert_eq(f.call(500, {"msg": "Database error saving new user"}), "ACCOUNT_ERR_SERVER")


func test_the_session_is_kept_between_starts() -> void:
	mock.replies = [[200, _session("Climber_7")], [200, [{"username": "Climber_7", "is_admin": false}]]]
	online.sign_in("Climber_7", "longpassword", func(_ok: bool, _err: String) -> void: pass)
	var file := FileAccess.get_file_as_string(DIR + "/account.json")
	assert_true(file.contains("rt-Climber_7"), "the refresh token is kept")
	assert_false(file.contains("longpassword"), "the password never is")
	assert_false(file.contains("at-Climber_7"), "nor the short-lived access token")
	# Next start: the kept token is swapped for a new session, without asking.
	var next := MockHttp.new()
	next.replies = [[200, {"access_token": "at-2", "refresh_token": "rt-2", "expires_in": 3600, "user": {"id": "u-1"}}],
		[200, [{"username": "Climber_7", "is_admin": false}]]]
	var again := _new_online(next)
	assert_eq(next.calls[0]["url"], Supa.URL + "/auth/v1/token?grant_type=refresh_token")
	assert_eq(next.calls[0]["body"], {"refresh_token": "rt-Climber_7"})
	assert_true(again.signed_in())
	assert_eq(again.username, "Climber_7")
	assert_eq(again.access_token, "at-2")
	assert_true(FileAccess.get_file_as_string(DIR + "/account.json").contains("rt-2"), "the new refresh token replaces the old")


func test_a_refused_refresh_signs_out_but_no_network_keeps_the_account() -> void:
	mock.replies = [[200, _session("Climber_7")], [200, [{"username": "Climber_7", "is_admin": true}]]]
	online.sign_in("Climber_7", "longpassword", func(_ok: bool, _err: String) -> void: pass)
	var offline := MockHttp.new()
	var kept := _new_online(offline)
	assert_true(kept.signed_in(), "offline: still the same player")
	assert_true(kept.is_admin(), "and the last word of the server on admin")
	var refused := MockHttp.new()
	refused.replies = [[400, {"error_code": "refresh_token_not_found"}]]
	var gone := _new_online(refused)
	assert_false(gone.signed_in())
	assert_false(FileAccess.file_exists(DIR + "/account.json"))


func test_sign_out_and_delete() -> void:
	mock.replies = [[200, _session("Climber_7")], [200, [{"username": "Climber_7", "is_admin": false}]]]
	online.sign_in("Climber_7", "longpassword", func(_ok: bool, _err: String) -> void: pass)
	mock.replies = [[204, null]]
	var got := _result()
	online.delete_account(func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [true, ""])
	assert_eq(mock.last()["url"], Supa.URL + "/rest/v1/rpc/mc_delete_account")
	assert_eq(mock.header(mock.last(), "Authorization"), "Bearer at-Climber_7")
	assert_false(online.signed_in())
	assert_false(FileAccess.file_exists(DIR + "/account.json"))
	mock.replies = [[200, _session("Climber_8")], [200, [{"username": "Climber_8", "is_admin": false}]]]
	online.sign_in("Climber_8", "longpassword", func(_ok: bool, _err: String) -> void: pass)
	online.sign_out()
	assert_eq(mock.last()["url"], Supa.URL + "/auth/v1/logout")
	assert_false(online.signed_in())


func test_the_account_screen_opens_from_the_title_corner() -> void:
	var menu := Menu.new()
	add_child_autofree(menu)
	menu.setup(["new", "controls", "quit", "account"])
	var corner: Button = menu._buttons["account"]
	assert_eq(corner.text, tr("ACCOUNT_SIGN_IN"))
	assert_gt(corner.position.x, 1400.0, "top right")
	assert_lt(corner.position.y, 100.0)
	menu._on_pressed("account")
	var screen: AccountScreen = null
	for c in menu.get_children():
		if c is AccountScreen:
			screen = c
	assert_not_null(screen)
	assert_true(screen._form.visible, "signed out: the form shows")
	screen.close()
	await wait_process_frames(2)
	assert_true(menu._column.visible)


func test_the_position_heartbeat_and_the_read_near_the_miner() -> void:
	mock.replies = [[200, _session("Climber_7", "11111111-1111-1111-1111-111111111111")],
		[200, [{"username": "Climber_7", "is_admin": false}]]]
	online.sign_in("Climber_7", "longpassword", func(_ok: bool, _err: String) -> void: pass)
	mock.replies = [[201, null]]
	online.save_position(3.456, 120.5, 2)
	var call: Dictionary = mock.last()
	assert_eq(call["url"], Supa.URL + "/rest/v1/mc_positions?on_conflict=user_id")
	assert_eq(mock.header(call, "Prefer"), "resolution=merge-duplicates,return=minimal", "one row per player, upserted")
	assert_eq(call["body"], {"user_id": "11111111-1111-1111-1111-111111111111", "x": 3.46, "y": 120.5, "level": 2.0})
	var rows := []
	mock.replies = [[200, [{"user_id": "x", "x": 1.0, "y": 100.0}]]]
	online.positions_near(2, 120.5, 120.0, func(r: Array) -> void: rows.append_array(r))
	assert_eq(rows.size(), 1)
	assert_string_contains(str(mock.last()["url"]), "level=eq.2&y=gte.0&y=lte.241")
	online.fetch_names(["0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a11", "bad'id"], Callable())
	assert_string_contains(str(mock.last()["url"]), "id=in.(0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a11)", "only real ids go into a query")


func test_forgot_password_asks_for_a_code_then_sets_the_new_password_and_signs_in() -> void:
	var got := _result()
	mock.replies = [[204, null]]
	online.request_reset("Climber_7", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [true, ""])
	assert_eq(mock.calls[0]["url"], Supa.URL + "/rest/v1/rpc/mc_request_reset")
	assert_false(online.ready_to_play(), "a code alone does not sign in")
	mock.replies = [[200, "wrong"]]
	online.reset_password("Climber_7", "000000", "newpassword1", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [false, "ACCOUNT_ERR_CODE"])
	online.reset_password("Climber_7", "123456", "short", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [false, "ACCOUNT_ERR_PASSWORD"], "too short never reaches the server")
	mock.replies = [[200, "ok"], [200, _session("Climber_7")], [200, [{"username": "Climber_7", "is_admin": false}]]]
	online.reset_password("Climber_7", "123456", "newpassword1", func(ok: bool, err: String) -> void: got[0] = ok; got[1] = err)
	assert_eq(got, [true, ""])
	assert_true(online.ready_to_play(), "signed straight in with the new password")


func test_only_the_admin_sees_the_codes() -> void:
	var rows: Array = [null]
	online.reset_codes(func(r: Array) -> void: rows[0] = r)
	assert_eq(rows[0], [], "not signed in: nothing, and nothing asked")
	assert_eq(mock.calls.size(), 0)
	mock.replies = [[200, _session("Ruben", "u-r")], [200, [{"username": "Ruben", "is_admin": true}]]]
	online.sign_in("Ruben", "longpassword", func(_ok: bool, _err: String) -> void: pass)
	mock.replies = [[200, [{"username": "Climber_7", "code": "123456", "asked_at": "2026-12-19T12:00:00Z"}]]]
	online.reset_codes(func(r: Array) -> void: rows[0] = r)
	assert_eq((rows[0] as Array).size(), 1)
	assert_eq(str((rows[0] as Array)[0]["code"]), "123456")
