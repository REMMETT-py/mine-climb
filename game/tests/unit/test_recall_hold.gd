extends GutTest
## Recall is a hold (Ruben): a ring fills while the key is held and only a
## full ring takes the miner back. Letting go early does nothing.

const PLAYGROUND := "res://scenes/play/playground.tscn"


func _scene() -> Node2D:
	var scene: Node2D = (load(PLAYGROUND) as PackedScene).instantiate()
	add_child_autofree(scene)
	return scene


func test_a_short_press_does_not_recall() -> void:
	var scene := _scene()
	await wait_process_frames(2)
	scene.set_process(false)
	Input.action_press("recall")
	scene._update_recall_hold(0.3)
	scene._update_recall_hold(0.3)
	Input.action_release("recall")
	assert_false(scene._recalling, "0.6 s of holding is not enough")
	assert_gt(scene._recall_ring.progress, 0.5, "the ring shows how far it got")
	scene._update_recall_hold(0.5)
	assert_eq(scene._recall_ring.progress, 0.0, "let go and the ring empties")
	assert_false(scene._recalling, "and nothing happens")


func test_holding_long_enough_recalls() -> void:
	var scene := _scene()
	await wait_process_frames(2)
	scene.set_process(false)
	Input.action_press("recall")
	for i in 10:
		scene._update_recall_hold(0.1)
	Input.action_release("recall")
	assert_true(scene._recalling, "a full ring takes the miner back")
