class_name Admin
extends RefCounted
## The admin's tools: free flight, the jump to any level's pylon, and the
## cinematics again (the strip at the bottom of the pause menu). Everything
## that offers one of them asks `allowed()` first, and nothing else.

const OPENING := "res://scenes/opening/opening.tscn"
## The ending cinematic does not exist yet. Put its scene here (one with a
## `finished` signal, like the opening) and the "Replay ending" button wakes.
const ENDING := ""


## Who may use the admin tools. In the released game: only an account the
## server marks as admin (`mc_profiles.is_admin`, set by the sign-up trigger
## for the username Ruben and writable by no client, D-075). Development
## runs and tests keep them, so levels can be built and checked.
static func allowed() -> bool:
	if OS.is_debug_build():
		return true
	var tree := Engine.get_main_loop() as SceneTree
	var online: Node = tree.root.get_node_or_null("Online") if tree != null else null
	return online != null and bool(online.call("is_admin"))
