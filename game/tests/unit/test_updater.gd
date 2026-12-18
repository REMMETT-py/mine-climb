extends GutTest
## The auto-update's version rule (D-069): only a strictly newer release counts.


func test_newer_versions() -> void:
	assert_true(Updater.is_newer("v0.7.5", "0.7.4"))
	assert_true(Updater.is_newer("v0.8.0", "0.7.9"))
	assert_true(Updater.is_newer("1.0.0", "0.99.99"))
	assert_true(Updater.is_newer("v0.7.10", "0.7.9"), "numbers, not text")


func test_same_or_older_is_not_newer() -> void:
	assert_false(Updater.is_newer("v0.7.4", "0.7.4"))
	assert_false(Updater.is_newer("v0.6.1", "0.7.4"))


func test_garbage_is_never_newer() -> void:
	assert_false(Updater.is_newer("", "0.7.4"))
	assert_false(Updater.is_newer("latest", "0.7.4"))
	assert_false(Updater.is_newer("v1.2", "0.7.4"))


func test_development_runs_do_not_update() -> void:
	assert_false(Updater.wanted(), "tests run in a development build")
