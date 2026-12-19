class_name Admin
extends RefCounted
## The admin's tools: free flight, the jump to any level's pylon, and the
## cinematics again (the strip at the bottom of the pause menu). Everything
## that offers one of them asks `allowed()` first, and nothing else.

const OPENING := "res://scenes/opening/opening.tscn"
## The ending cinematic (a scene with a `finished` signal, like the opening):
## the "Replay ending" button plays it, and reaching the top of the climb
## plays it for real (Playground.play_ending).
const ENDING := "res://scenes/ending/ending.tscn"


## Until the server gate is switched on, the tools stay with every player, as
## before online (CLAUDE.md: Right Shift flight for everyone until then). It
## is switched on in the build after Ruben has made his account and it is
## marked admin by hand (docs/YOUR-TODO.md), so he never loses them.
const SERVER_GATE := false


## Who may use the admin tools. In the released game, once SERVER_GATE is on:
## only an account the server marks as admin (`mc_profiles.is_admin`, set by
## hand and writable by no client, D-075). Development runs and tests keep
## them, so levels can be built and checked.
static func allowed() -> bool:
	if OS.is_debug_build() or not SERVER_GATE:
		return true
	var tree := Engine.get_main_loop() as SceneTree
	var online: Node = tree.root.get_node_or_null("Online") if tree != null else null
	return online != null and bool(online.call("is_admin"))
