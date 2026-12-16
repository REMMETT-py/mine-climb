extends GutTest
## Smoke tests: the project boots, the main scene builds, the world scale holds.


func test_main_scene_is_set_and_loads() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	assert_ne(path, "", "a main scene is configured")
	var packed := load(path) as PackedScene
	assert_not_null(packed, "main scene loads")


func test_main_scene_runs_a_few_frames() -> void:
	var packed := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	var scene := packed.instantiate()
	add_child_autofree(scene)
	await wait_process_frames(5)
	assert_true(is_instance_valid(scene), "scene survived five frames")


func test_default_view_is_24_by_13_5_metres() -> void:
	assert_almost_eq(Units.to_m(Units.VIEW_W_PX), Units.VIEW_W_M, 0.0001)
	assert_almost_eq(Units.to_m(Units.VIEW_H_PX), Units.VIEW_H_M, 0.0001)
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), Units.VIEW_W_PX)
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), Units.VIEW_H_PX)


func test_version_is_semver() -> void:
	var version: String = ProjectSettings.get_setting("application/config/version", "")
	var regex := RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+([-.][0-9A-Za-z.]+)?$")
	assert_not_null(regex.search(version), "version '%s' looks like 1.2.3" % version)
