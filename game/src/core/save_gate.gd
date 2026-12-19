class_name SaveGate
extends RefCounted
## The one door every save write goes through (bible §7, CLAUDE.md §6).
## While Admin Mode is on it is shut: nothing the admin does is kept, on this
## computer or on the server. Writes that pass through it: the saved climb
## (Progress.store_save and clear_save), the last position sent to the server
## and the flag (Online). Settings (language, volume, keys) are not progress
## and are kept as usual (D-092).
##
## The server shuts its own door as well while the account is marked as in
## Admin Mode (mc_admin_mode), so a write that slipped past this one is still
## refused there.

## True while Admin Mode is on. Off every time the game starts.
static var admin_mode := false
## Writes refused since the game started, by kind ("save", "position", "flag"...).
static var refused := {}


## May this write happen? Every writer asks, and does nothing when told no.
static func allows(kind: String) -> bool:
	if admin_mode:
		refused[kind] = int(refused.get(kind, 0)) + 1
		return false
	return true


static func refused_count(kind := "") -> int:
	if kind != "":
		return int(refused.get(kind, 0))
	var n := 0
	for k: String in refused:
		n += int(refused[k])
	return n


static func reset() -> void:
	admin_mode = false
	refused.clear()
