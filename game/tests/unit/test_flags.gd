extends GutTest
## The permanent flag (D-078, D-090): the rules the game checks before asking
## the server (the same as mc_flag_problem and mc_flag_similar_key, tested in
## SQL in supabase/tests/mc_flag_rules_test.sql), and the client's requests:
## its own flag, the check, the creation, and the cache of everyone's designs.
## Every request goes to a pretend server.

const DIR := "user://test_flags"
const MockHttp := preload("res://tests/support/mock_http.gd")
const ME := "11111111-1111-1111-1111-111111111111"
const OTHER := "22222222-2222-2222-2222-222222222222"
const THIRD := "33333333-3333-3333-3333-333333333333"

var mock: MockHttp
var online: Node
var base := {"v": 1, "pattern": "chevron", "field": 11, "second": 4, "mark": 18, "emblem": "pick", "motto": "Up and out"}


func before_each() -> void:
	SaveGate.reset()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + f))
	mock = MockHttp.new()
	online = _new_online(mock)


func after_each() -> void:
	SaveGate.reset()


func _new_online(transport: MockHttp, signed := true) -> Node:
	var o: Node = load("res://src/online/online.gd").new()
	o.marker = DIR + "/session.json"
	o.pending_path = DIR + "/pending.json"
	o.logs_dir = DIR + "/logs"
	o.account_path = DIR + "/account.json"
	o.flag_cache_path = DIR + "/flags.json"
	add_child_autofree(o)
	add_child_autofree(transport)
	CrashReport.end(o.marker)
	o.start(transport)
	if signed:
		o.access_token = "at"
		o.refresh_token = "rt"
		o.user_id = ME
		o.username = "Climber_7"
		o.expires_at = Time.get_unix_time_from_system() + 3600.0
	return o


func _with(changes: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(changes, true)
	return d


# ------------------------------------------------------------------ the rules

func test_the_choices_are_rich_enough() -> void:
	assert_eq(FlagDesign.palette_size(), 24, "24 colours, two shades of twelve families")
	assert_gte(FlagDesign.patterns().size(), 20)
	assert_gte(FlagDesign.emblems().size(), 25, "24 drawn emblems and none")
	for e: String in FlagDesign.emblems():
		if e != "none":
			assert_gt(FlagArt.emblem_shapes(e).size(), 0, "%s is drawn" % e)
	for p: String in FlagDesign.patterns():
		if p != "plain":
			assert_gt(FlagArt.pattern_shapes(p).size(), 0, "%s is drawn" % p)


func test_the_rules_match_the_server() -> void:
	assert_eq(FlagDesign.problem(base), "")
	var no_motto := base.duplicate()
	no_motto.erase("motto")
	assert_eq(FlagDesign.problem(no_motto), "format")
	assert_eq(FlagDesign.problem(_with({"extra": 1})), "format")
	assert_eq(FlagDesign.problem(_with({"v": 2})), "format")
	assert_eq(FlagDesign.problem(_with({"pattern": "tartan"})), "pattern")
	assert_eq(FlagDesign.problem(_with({"emblem": "skull"})), "emblem")
	assert_eq(FlagDesign.problem(_with({"field": 24})), "colour")
	assert_eq(FlagDesign.problem(_with({"field": 1.5})), "colour")
	assert_eq(FlagDesign.problem(_with({"field": "3"})), "colour")
	assert_eq(FlagDesign.problem(_with({"field": 10, "second": 11})), "contrast", "two blues on the cloth")
	assert_eq(FlagDesign.problem(_with({"mark": 10})), "contrast", "a blue emblem on blue")
	assert_eq(FlagDesign.problem(_with({"mark": 5})), "contrast", "an ochre emblem on yellow")
	assert_eq(FlagDesign.problem(_with({"pattern": "plain", "mark": 5})), "", "a plain field: the unseen second colour does not matter")
	assert_eq(FlagDesign.problem(_with({"emblem": "none", "mark": 10})), "", "no emblem: its colour does not matter")
	assert_eq(FlagDesign.problem(_with({"motto": ""})), "")
	assert_eq(FlagDesign.problem(_with({"motto": "Toujours plus haut !"})), "")
	assert_eq(FlagDesign.problem(_with({"motto": "Élan, cœur"})), "", "French letters")
	assert_eq(FlagDesign.problem(_with({"motto": "This motto is far too long ok"})), "motto")
	assert_eq(FlagDesign.problem(_with({"motto": " up"})), "motto")
	assert_eq(FlagDesign.problem(_with({"motto": "up  up"})), "motto")
	assert_eq(FlagDesign.problem(_with({"motto": "<b>hi</b>"})), "motto")
	assert_eq(FlagDesign.problem(_with({"motto": "sh1t happens"})), "rude")
	assert_eq(FlagDesign.problem(_with({"motto": "quel con"})), "rude")
	assert_eq(FlagDesign.problem(_with({"motto": "Second wind"})), "")
	assert_eq(FlagDesign.problem([1, 2]), "format")


func test_too_similar_means_same_family_emblem_and_colour_families() -> void:
	assert_eq(FlagDesign.similar_key(base), "point:pick:5:2:9", "as the server writes it")
	var near := _with({"pattern": "hoist", "field": 10, "second": 5, "mark": 19, "motto": "Other"})
	assert_eq(FlagDesign.problem(near), "")
	assert_true(FlagDesign.too_similar(base, near), "a mirror pattern, the other shade of each colour and another motto are still the same flag")
	assert_true(FlagDesign.too_similar(_with({"pattern": "plain", "second": 0}), _with({"pattern": "plain", "second": 6})),
		"a colour that does not show is left out")
	assert_false(FlagDesign.too_similar(base, _with({"emblem": "star"})), "another emblem")
	assert_false(FlagDesign.too_similar(base, _with({"pattern": "cross"})), "another pattern family")
	assert_false(FlagDesign.too_similar(base, _with({"mark": 0})), "another emblem colour")
	assert_false(FlagDesign.too_similar(base, _with({"field": 0})), "another cloth colour")


func test_json_numbers_come_back_whole() -> void:
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(base))
	assert_typeof(parsed["field"], TYPE_FLOAT, "Godot reads JSON numbers as floats")
	var clean := FlagDesign.clean(parsed)
	assert_eq(clean, base)
	assert_eq(JSON.stringify(clean), JSON.stringify(base), "so the text sent is the same")


func test_shuffled_flags_are_valid_and_the_same_every_time() -> void:
	var keys := {}
	for i in 200:
		var d := FlagDesign.from_seed(i)
		assert_eq(FlagDesign.problem(d), "", "seed %d" % i)
		assert_eq(d, FlagDesign.from_seed(i))
		keys[FlagDesign.similar_key(d)] = true
	assert_gt(keys.size(), 180, "shuffling rarely lands on the same look")
	assert_eq(FlagDesign.problem(FlagDesign.starter()), "")


# ------------------------------------------------------------------ the client

func test_the_profile_brings_the_own_flag() -> void:
	mock.replies = [[200, [{"username": "Climber_7", "is_admin": false}]], [200, []]]
	online._fetch_profile()
	assert_eq(mock.calls.size(), 2)
	assert_string_contains(str(mock.calls[1]["url"]), "/rest/v1/mc_flags?select=design&user_id=eq." + ME)
	assert_eq(online.flag_state, "none")
	assert_true(online.needs_flag(), "a signed-in player with no flag makes one before the first Start")
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(base))
	mock.replies = [[200, [{"design": parsed}]]]
	online.fetch_my_flag()
	assert_eq(online.flag_state, "have")
	assert_eq(online.my_flag, base)
	assert_false(online.needs_flag())


func test_no_network_never_locks_anyone_out() -> void:
	mock.replies = [[0, null]]
	online.fetch_my_flag()
	assert_eq(online.flag_state, "unknown")
	assert_false(online.needs_flag(), "unknown is not none: the climb goes on")
	var off := _new_online(MockHttp.new(), false)
	assert_false(off.needs_flag(), "nor without an account")


func test_the_check_asks_the_server_only_for_a_valid_design() -> void:
	var got := [null]
	online.check_flag(_with({"mark": 10}), func(p: String) -> void: got[0] = p)
	assert_eq(got[0], "contrast")
	assert_eq(mock.calls.size(), 0, "a design the game already refuses is never sent")
	mock.replies = [[200, "similar"]]
	online.check_flag(base, func(p: String) -> void: got[0] = p)
	assert_eq(got[0], "similar")
	assert_eq(mock.last()["url"], Supa.URL + "/rest/v1/rpc/mc_flag_check")
	assert_eq(FlagDesign.clean(mock.last()["body"]["p_design"]), base)
	assert_string_contains(str(mock.last()["raw"]), "\"field\":11,", "whole numbers in the text sent")
	assert_eq(mock.header(mock.last(), "Authorization"), "Bearer at")
	mock.replies = [[200, null]]
	online.check_flag(base, func(p: String) -> void: got[0] = p)
	assert_eq(got[0], "", "free")
	mock.replies = [[0, null]]
	online.check_flag(base, func(p: String) -> void: got[0] = p)
	assert_eq(got[0], "offline")


func test_making_the_flag() -> void:
	var got := [null, null]
	watch_signals(online)
	mock.replies = [[201, null]]
	online.create_flag(base, func(ok: bool, p: String) -> void: got[0] = ok; got[1] = p)
	assert_eq(got, [true, ""])
	assert_eq(mock.last()["url"], Supa.URL + "/rest/v1/mc_flags")
	assert_eq(mock.last()["method"], HTTPClient.METHOD_POST)
	var body: Dictionary = mock.last()["body"]
	assert_eq(body.keys().size(), 2, "only the player's id and the design: the hash and the similarity key are the server's")
	assert_eq(body["user_id"], ME)
	assert_eq(FlagDesign.clean(body["design"]), base)
	assert_false(str(mock.last()["raw"]).contains(".0"), "whole numbers in the text sent")
	assert_eq(online.flag_state, "have")
	assert_eq(online.my_flag, base)
	assert_eq(online.flag_of(ME), base, "and it is in the cache")
	assert_signal_emitted(online, "flag_changed")


func test_a_refused_flag_says_why() -> void:
	var got := [null, null]
	var cb := func(ok: bool, p: String) -> void: got[0] = ok; got[1] = p
	mock.replies = [[400, {"code": "23505", "message": "mc_flag_similar"}]]
	online.create_flag(base, cb)
	assert_eq(got, [false, "similar"])
	mock.replies = [[400, {"code": "23514", "message": "mc_flag_rude"}]]
	online.create_flag(base, cb)
	assert_eq(got, [false, "rude"])
	mock.replies = [[409, {"code": "23505", "message": "duplicate key value violates unique constraint \"mc_flags_pkey\"", "details": "Key (user_id)"}], [200, [{"design": base}]]]
	online.create_flag(base, cb)
	assert_eq(got, [false, "have"])
	assert_eq(online.flag_state, "have", "it asks for the flag it already has")
	mock.replies = [[403, {"code": "42501", "message": "mc_admin_mode"}]]
	online.create_flag(base, cb)
	assert_eq(got, [false, "admin"])
	mock.replies = [[0, null]]
	online.create_flag(base, cb)
	assert_eq(got, [false, "offline"])
	var calls := mock.calls.size()
	online.create_flag(_with({"motto": "fuck it"}), cb)
	assert_eq(got, [false, "rude"])
	assert_eq(mock.calls.size(), calls, "never sent")


func test_admin_mode_shuts_the_flag_out() -> void:
	SaveGate.admin_mode = true
	var got := [null, null]
	online.create_flag(base, func(ok: bool, p: String) -> void: got[0] = ok; got[1] = p)
	assert_eq(got, [false, "admin"])
	assert_eq(mock.calls.size(), 0, "nothing reaches the server")
	assert_eq(SaveGate.refused_count("flag"), 1)


func test_designs_are_fetched_once_and_kept() -> void:
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(base))
	mock.replies = [[200, [{"user_id": OTHER, "design": parsed}]]]
	var done := [false]
	online.fetch_flags([OTHER, THIRD, "not-an-id"], func() -> void: done[0] = true)
	assert_true(done[0])
	assert_eq(mock.calls.size(), 1, "one request for all of them")
	assert_string_contains(str(mock.last()["url"]), "mc_flags?select=user_id,design&user_id=in.(%s,%s)" % [OTHER, THIRD])
	assert_eq(online.flag_of(OTHER), base)
	assert_eq(online.flag_of(THIRD), {}, "no flag yet")
	online.fetch_flags([OTHER, THIRD])
	assert_eq(mock.calls.size(), 1, "known designs are not asked again, nor (for a while) players with none")
	# Flags never change: the cache on disk serves the next start.
	var again := _new_online(MockHttp.new())
	again.flag_cache_path = DIR + "/flags.json"
	again._load_flag_cache()
	assert_eq(again.flag_of(OTHER), base)
	again.fetch_flags([OTHER])
	assert_eq((again.http as MockHttp).calls.size(), 0, "fetched once, ever")


func test_a_bad_design_from_the_server_is_not_drawn() -> void:
	mock.replies = [[200, [{"user_id": OTHER, "design": {"pattern": "tartan"}}]]]
	online.fetch_flags([OTHER])
	assert_eq(online.flag_of(OTHER), {})


func test_the_rim_gets_the_highest_climbers_flags() -> void:
	mock.replies = [[200, [{"user_id": OTHER}, {"user_id": ME}, {"user_id": THIRD}]],
		[200, [{"user_id": OTHER, "design": base}, {"user_id": THIRD, "design": _with({"emblem": "star"})}]]]
	online.prefetch_rim(12)
	assert_string_contains(str(mock.calls[0]["url"]), "mc_positions?select=user_id&level=eq.12&order=y.desc")
	assert_eq(online.rim_flags.size(), 2, "the player's own flag is planted by the miner, not among the others")
	assert_eq(online.rim_flags[0], base, "highest first")
