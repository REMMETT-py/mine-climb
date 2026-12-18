class_name Admin
extends RefCounted
## The admin's tools: free flight, the jump to any level's pylon, and the
## cinematics again (the strip at the bottom of the pause menu). Everything
## that offers one of them asks `allowed()` first, and nothing else.

const OPENING := "res://scenes/opening/opening.tscn"
## The ending cinematic does not exist yet. Put its scene here (one with a
## `finished` signal, like the opening) and the "Replay ending" button wakes.
const ENDING := ""


## Who may use the admin tools. Today: everyone, because the game has no
## accounts yet (Ruben, D-040: online comes at the very end). When online mode
## is built this becomes "admin accounts only" (`profiles.is_admin`, decided
## by the server), and no caller has to change.
static func allowed() -> bool:
	return true
